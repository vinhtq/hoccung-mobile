import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../api/models.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/mascot.dart';
import '../widgets/rich_text.dart';

/// Hỏi bài (Penpot "App · Học sinh", iPad): subjects and recent sessions on the left, the
/// conversation on the right, the live character beside the message box and the daily AI-turn
/// meter at the top.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, this.openConversationId});

  /// "Hỏi Học cùng" from a practice question opens its chat here.
  final String? openConversationId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  Budget? _budget;
  List<Conversation> _conversations = [];
  Conversation? _active;
  List<ChatMessage> _messages = [];
  bool _sending = false;
  String? _error;

  // The character: waves when a session opens, thinks while the answer is on its way, talks
  // while it streams in, dozes off after 2 idle minutes or when out of turns.
  Mood _mood = Mood.idle;
  int _cue = 0;
  Timer? _sleepTimer;

  ApiClient get _api => ref.read(apiProvider);

  void _act(Mood m) => setState(() {
    _mood = m;
    _cue++;
  });

  @override
  void initState() {
    super.initState();
    preloadMascot(const [Mood.idle, Mood.chao, Mood.dangNghi, Mood.dangNoi]);
    _load();
  }

  Future<void> _load() async {
    try {
      final (b, list) = await (_api.budget(), _api.conversations()).wait;
      if (!mounted) return;
      setState(() {
        _budget = b;
        _conversations = list;
      });
      if (b.tier == null) _act(Mood.buonNgu);
      final id = widget.openConversationId;
      if (id != null) {
        final (conv, msgs) = await _api.conversation(id);
        if (!mounted) return;
        setState(() {
          _active = conv;
          _messages = msgs;
          if (!_conversations.any((c) => c.id == conv.id)) _conversations = [conv, ..._conversations];
        });
        _toBottom();
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  void _restartSleepTimer() {
    _sleepTimer?.cancel();
    if (_active == null || _sending || _mood.asleep) return;
    _sleepTimer = Timer(const Duration(minutes: 2), () {
      if (mounted) _act(Mood.buonNgu);
    });
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _open(Conversation c) async {
    setState(() {
      _error = null;
      _active = c;
      _messages = [];
    });
    _act(Mood.chao);
    try {
      final (_, msgs) = await _api.conversation(c.id);
      if (mounted) setState(() => _messages = msgs);
      _toBottom();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<void> _start(Subject s) async {
    setState(() => _error = null);
    try {
      final c = await _api.createConversation(s);
      setState(() {
        _active = c;
        _messages = [];
        _conversations = [c, ..._conversations];
      });
      _act(Mood.chao);
      _focus.requestFocus();
    } catch (e) {
      setState(() => _error = errorText(e));
    }
  }

  Future<void> _send() async {
    final value = _text.text.trim();
    final active = _active;
    if (value.isEmpty || active == null || _sending) return;
    _text.clear();
    final now = DateTime.now().microsecondsSinceEpoch;
    final reply = ChatMessage(id: 'live-$now', role: 'assistant', content: '', live: true);
    final tools = <ToolState>[];
    setState(() {
      _sending = true;
      _error = null;
      _messages = [..._messages, ChatMessage(id: 'local-$now', role: 'user', content: value), reply];
    });
    _act(Mood.dangNghi);
    _toBottom();
    DateTime? talkingSince;
    try {
      await for (final ev in _api.streamMessage(active.id, value)) {
        if (!mounted) return;
        switch (ev['type']) {
          case 'delta':
            if (talkingSince == null) {
              talkingSince = DateTime.now();
              _act(Mood.dangNoi);
            }
            setState(() => reply.content += ev['text'] as String);
            _toBottom();
          case 'tool':
            tools.removeWhere((t) => t.name == ev['name'] && t.status == 'running');
            tools.add(
              ToolState(
                ev['name'] as String,
                ev['label'] as String? ?? '',
                ev['status'] as String,
                ev['output'] as String?,
              ),
            );
            setState(() => reply.tools = [...tools]);
          case 'done':
            setState(() {
              reply
                ..id = ev['message_id'] as String
                ..live = false
                ..tools = tools.where((t) => t.status == 'done').toList();
              _budget = Budget.fromJson(ev['budget'] as Json);
              if (active.title == null) {
                _conversations = [for (final c in _conversations) c.id == active.id ? c.withTitle(value) : c];
              }
            });
            // Short answers arrive at once: let him talk for a moment before going quiet.
            final talked = talkingSince == null ? 0 : DateTime.now().difference(talkingSince).inMilliseconds;
            if (talked < 1500 && talkingSince != null) {
              Timer(Duration(milliseconds: 1500 - talked), () {
                if (mounted && _mood == Mood.dangNoi) _act(Mood.idle);
              });
            } else {
              _act(Mood.idle);
            }
          case 'error':
            _act(Mood.idle);
            setState(() {
              _error = errorText(ApiError(503, ev['code'] as String? ?? 'ai_unavailable'));
              _messages = _messages.where((m) => !m.live).toList();
            });
        }
      }
    } catch (e) {
      if (!mounted) return;
      _act(Mood.idle);
      setState(() {
        _error = errorText(e);
        _messages = _messages.where((m) => !m.live).toList();
      });
      if (e is ApiError && e.code == 'out_of_ai_turns') {
        final b = await _api.budget();
        if (mounted) setState(() => _budget = b);
        if (b.tier == null) _act(Mood.buonNgu);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
      _restartSleepTimer();
    }
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _text.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final learner = ref.watch(sessionProvider).learner;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Row(
      children: [
        if (wide) SizedBox(width: 290, child: _sidePanel()),
        Expanded(
          child: Column(
            children: [
              _header(),
              Expanded(
                child: _active == null
                    ? _PickSubject(name: learner?.displayName ?? '', onPick: _start, compact: !wide)
                    : _conversation(learner?.displayName ?? ''),
              ),
              if (_active != null) _composer(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _header() {
    final s = _active?.subject;
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: C.line)),
      ),
      child: Row(
        children: [
          Text(
            s == null ? 'Hỏi bài' : 'Hỏi bài · ${s.label}',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const Spacer(),
          if (_budget != null) _TurnMeter(_budget!),
        ],
      ),
    );
  }

  Widget _sidePanel() => Container(
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(right: BorderSide(color: C.line)),
    ),
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _Caption('BẮT ĐẦU PHIÊN MỚI'),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2.4,
          children: [
            for (final s in Subject.values)
              Material(
                color: Color(s.bg),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _start(s),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${s.icon}  ${s.label}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Color(s.color), fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 20),
        const _Caption('PHIÊN GẦN ĐÂY'),
        if (_conversations.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text('Chưa có phiên học nào.', style: TextStyle(color: C.sub)),
          ),
        for (final c in _conversations)
          Material(
            color: _active?.id == c.id ? C.violet50 : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _open(c),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${c.subject.icon} ',
                        style: TextStyle(color: Color(c.subject.color)),
                      ),
                      TextSpan(text: c.title ?? '${c.subject.label} · phiên mới'),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: _active?.id == c.id ? FontWeight.w700 : FontWeight.w500,
                    color: _active?.id == c.id ? C.violet : C.ink,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _conversation(String name) {
    final intro = _active!.itemId != null
        ? 'Mình đã xem câu bạn vừa làm và các câu trả lời của bạn. Bạn chưa hiểu chỗ nào? Ví dụ: "Bước đầu tiên làm thế nào?"'
        : 'Chào $name! Hôm nay mình học gì môn ${_active!.subject.label}? Bạn có thể gửi một bài tập, hoặc hỏi điều bạn chưa hiểu.';
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      children: [
        if (_messages.isEmpty)
          AppCard(
            child: Text(intro, style: const TextStyle(color: C.sub, fontSize: 16)),
          ),
        for (final m in _messages) _Bubble(m, key: ObjectKey(m)),
      ],
    );
  }

  Widget _composer() {
    final out = _budget?.tier == null && _budget != null;
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: C.line)),
      ),
      child: Column(
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Notice(_error!, tone: _error!.contains('hết lượt') ? Tone.warn : Tone.bad),
            ),
          if (_budget?.tier == 'saver' && _error == null)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                'Đã dùng hết lượt AI đầy đủ hôm nay. Học cùng vẫn giúp bạn, câu trả lời sẽ ngắn hơn.',
                style: TextStyle(fontSize: 12, color: C.sub),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Mascot(mood: _mood, cue: _cue, size: 88),
              const SizedBox(width: 12),
              Expanded(
                child: CallbackShortcuts(
                  bindings: {const SingleActivator(LogicalKeyboardKey.enter): _send},
                  child: TextField(
                    controller: _text,
                    focusNode: _focus,
                    enabled: !out,
                    minLines: 1,
                    maxLines: 6,
                    maxLength: 4000,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    onChanged: (_) {
                      if (_mood.asleep && !out) _act(Mood.chao);
                      _restartSleepTimer();
                    },
                    decoration: const InputDecoration(
                      hintText: 'Hỏi Học cùng…',
                      counterText: '',
                      fillColor: C.bg,
                    ),
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: ListenableBuilder(
                  listenable: _text,
                  builder: (_, _) => BrandButton(
                    label: _sending ? '…' : 'Gửi',
                    onPressed: _sending || out || _text.text.trim().isEmpty ? null : _send,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Học cùng là AI và có thể sai. Phép tính được kiểm tra bằng SymPy.',
            style: TextStyle(fontSize: 11, color: C.sub),
          ),
        ],
      ),
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.sub, letterSpacing: 0.5),
    ),
  );
}

class _TurnMeter extends StatelessWidget {
  const _TurnMeter(this.b);
  final Budget b;

  @override
  Widget build(BuildContext context) {
    final saver = b.tier == 'saver';
    final out = b.tier == null;
    final used = saver ? b.saverUsed : b.fullUsed;
    final limit = saver ? b.saverLimit : b.fullLimit;
    final (fg, bg) = out
        ? (C.bad, C.badBg)
        : saver
        ? (C.warn, C.warnBg)
        : (C.violet, C.violet50);
    return Tooltip(
      message: 'Lượt hỏi Học cùng hôm nay, mở lại lúc 6:00 sáng',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              out
                  ? '✦ Hết lượt AI hôm nay'
                  : saver
                  ? '✦ Tiết kiệm $used/$limit'
                  : '✦ AI hôm nay $used/$limit',
              style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 13),
            ),
            if (!out) ...[
              const SizedBox(width: 8),
              SizedBox(
                width: 56,
                height: 6,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: (used / (limit == 0 ? 1 : limit)).clamp(0, 1).toDouble(),
                    backgroundColor: Colors.white,
                    color: C.violet,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Bubble extends ConsumerStatefulWidget {
  const _Bubble(this.m, {super.key});
  final ChatMessage m;

  @override
  ConsumerState<_Bubble> createState() => _BubbleState();
}

class _BubbleState extends ConsumerState<_Bubble> {
  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    if (m.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(bottom: 18, left: 120),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: const BoxDecoration(
            gradient: C.brand,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(18),
              bottomRight: Radius.circular(6),
            ),
          ),
          child: Text(m.content, style: const TextStyle(color: Colors.white, fontSize: 16)),
        ),
      );
    }
    final running = m.tools.where((t) => t.status == 'running');
    final checked = m.tools.where((t) => t.name == 'sympy_tool' && t.status == 'done');
    return Padding(
      padding: const EdgeInsets.only(bottom: 18, right: 40),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The still 3D character; the animated one lives beside the message box.
          Image.asset('assets/mascot/avatar.png', width: 40, height: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: C.line),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(6),
                      topRight: Radius.circular(18),
                      bottomLeft: Radius.circular(18),
                      bottomRight: Radius.circular(18),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final t in running)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              const SizedBox.square(
                                dimension: 12,
                                child: CircularProgressIndicator(strokeWidth: 2, color: C.violet),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${t.label}…',
                                style: const TextStyle(
                                  color: C.violet,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (m.content.isNotEmpty)
                        RichMath(m.content)
                      else if (m.live)
                        const Text('Đang trả lời…', style: TextStyle(color: C.sub)),
                      if (checked.isNotEmpty && !m.live)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Theme(
                            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                            child: ExpansionTile(
                              tilePadding: EdgeInsets.zero,
                              dense: true,
                              title: const Align(
                                alignment: Alignment.centerLeft,
                                child: Chip2('✓ Đã kiểm tra bằng SymPy', fg: C.ok, bg: C.okBg),
                              ),
                              children: [
                                for (final t in checked)
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      t.output ?? '',
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 12,
                                        color: C.sub,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (!m.live && !m.id.startsWith('live-'))
                  TextButton(
                    onPressed: m.reportedWrong
                        ? null
                        : () async {
                            await ref.read(apiProvider).reportMessage(m.id);
                            setState(() => m.reportedWrong = true);
                          },
                    child: Text(
                      m.reportedWrong ? 'Đã báo sai · cảm ơn bạn' : 'Báo sai',
                      style: TextStyle(fontSize: 12, color: m.reportedWrong ? C.ok : C.sub),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PickSubject extends StatelessWidget {
  const _PickSubject({required this.name, required this.onPick, required this.compact});

  final String name;
  final void Function(Subject) onPick;
  final bool compact;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(40),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Mascot(mood: Mood.chao, size: 128),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Chào $name! Hôm nay học gì nào?',
                        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Chọn một môn để bắt đầu phiên học mới.',
                        style: TextStyle(color: C.sub, fontSize: 16),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            GridView.count(
              crossAxisCount: compact ? 2 : 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              childAspectRatio: 2.1,
              children: [
                for (final s in Subject.values)
                  Material(
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: const BorderSide(color: C.line),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => onPick(s),
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Color(s.bg),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(
                                s.icon,
                                style: TextStyle(
                                  color: Color(s.color),
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.label,
                                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    s.hint,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13, color: C.sub),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
