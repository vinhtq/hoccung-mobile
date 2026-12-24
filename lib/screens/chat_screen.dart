import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../api/models.dart';
import '../state/rewards.dart';
import '../state/session.dart';
import '../theme.dart';
import '../util/voice.dart';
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

class _ChatScreenState extends ConsumerState<ChatScreen> with WidgetsBindingObserver {
  // The build method watches the session, so this is current whenever the screen draws.
  Profile? get learner => ref.read(sessionProvider).learner;

  final _text = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  Budget? _budget;
  Today? _today;
  List<Conversation> _conversations = [];
  // A message that could not be sent: «Gửi lại» sends it again.
  String? _retryText;
  static const _unsentCodes = {'network', 'timeout', 'server_unreachable'};
  bool _moreChats = false;
  bool _loadingMore = false;
  Conversation? _active;
  List<ChatMessage> _messages = [];
  bool _sending = false;
  String? _error;

  // Speaking instead of typing: the words heard so far go after what was already in the box.
  bool _listening = false;
  String _beforeVoice = '';
  // Which listening run may still write into the box: sending a message ends the run, so words the
  // recognizer delivers late (after the box was cleared) do not come back into the next message.
  int _voiceRun = 0;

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

  // Primary learners: the character says a few words (a cheer for a right answer, the streak).
  String? _say;
  Timer? _sayTimer;
  static const _cheers = [
    'Giỏi quá! 🎉',
    'Chính xác luôn! ⭐',
    'Tuyệt vời! 👏',
    'Bạn làm được rồi! 💪',
    'Hay lắm! 🌟',
  ];

  void _speak(String text) {
    if (!(ref.read(sessionProvider).learner?.funEffects ?? false)) return;
    _sayTimer?.cancel();
    setState(() => _say = text);
    _sayTimer = Timer(const Duration(milliseconds: 3500), () => mounted ? setState(() => _say = null) : null);
  }

  Future<void> _greetStreak() async {
    if (!(ref.read(sessionProvider).learner?.funEffects ?? false)) return;
    try {
      final t = await _api.funToday();
      final left = t.quests.where((q) => !q.done).length;
      if (t.streak > 1) {
        _speak('🔥 ${t.streak} ngày liên tiếp rồi! Cố lên nhé!');
      } else if (left > 0) {
        _speak('Hôm nay còn $left nhiệm vụ nho nhỏ đó!');
      }
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    preloadMascot(const [Mood.idle, Mood.chao, Mood.dangNghi, Mood.dangNoi, Mood.vuiMung]);
    _load();
    _greetStreak();
  }

  Future<void> _load() async {
    try {
      final (b, list) = await (_api.budget(), _api.conversations()).wait;
      if (!mounted) return;
      setState(() {
        _budget = b;
        _conversations = list;
        _moreChats = list.length >= ApiClient.conversationPage;
      });
      if (b.tier == null) _act(Mood.buonNgu);
      // What to do today: nice to have, so a failure here is not shown.
      _api.today().then((t) {
        if (mounted) setState(() => _today = t);
      }, onError: (_) {});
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
        // Opened from a question: the tutor starts from the learner's own attempt.
        if (msgs.isEmpty) await _opening(conv);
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

  // The keyboard's height, read from the window: inside the shell's Scaffold, MediaQuery reports
  // no keyboard (the Scaffold has already made room for it), so the screen listens for it here.
  double _keyboard = 0;

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final view = View.of(context);
    final keyboard = view.viewInsets.bottom / view.devicePixelRatio;
    if (keyboard == _keyboard) return;
    final rising = keyboard > _keyboard;
    setState(() => _keyboard = keyboard);
    if (rising) {
      // The keyboard is sliding up, a little each frame: follow it, or the newest message ends up
      // hidden under it and the learner has to scroll down after every tap on the text box.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    }
  }

  /// `follow`: a reply is streaming in; keep the newest line in view without stacking animations,
  /// and leave the learner alone if they scrolled up to read.
  void _toBottom({bool follow = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final pos = _scroll.position;
      if (follow) {
        if (pos.maxScrollExtent - pos.pixels < 400) _scroll.jumpTo(pos.maxScrollExtent);
        return;
      }
      _scroll.animateTo(
        pos.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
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

  /// A "today" suggestion: open the homework, or start a session that opens with the request.
  Future<void> _takeSuggestion(TodaySuggestion s) async {
    if (s.homeworkId != null) {
      context.go('/bai-tap/${s.homeworkId}');
      return;
    }
    await _start(s.subject, open: s.prompt == null);
    if (_active != null && s.prompt != null) _sendText(s.prompt!);
  }

  /// The next page of recent chats, older than the last one shown.
  Future<void> _loadMoreChats() async {
    final last = _conversations.isEmpty ? null : _conversations.last.updatedAt;
    if (last == null || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final more = await _api.conversations(before: last);
      if (!mounted) return;
      final seen = {for (final c in _conversations) c.id};
      setState(() {
        _conversations = [..._conversations, ...more.where((c) => !seen.contains(c.id))];
        _moreChats = more.length >= ApiClient.conversationPage;
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _deleteChat(Conversation c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá phiên trò chuyện này?'),
        content: Text(c.title ?? 'Phiên ${c.subject.labelFor(learner)}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Thôi')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: C.bad),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _api.deleteConversation(c.id);
      if (!mounted) return;
      setState(() {
        _conversations = [
          for (final x in _conversations)
            if (x.id != c.id) x,
        ];
        if (_active?.id == c.id) {
          _active = null;
          _messages = [];
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  /// A new session; `open`: the tutor speaks first (otherwise the caller sends the first message).
  Future<void> _start(Subject s, {bool open = true}) async {
    setState(() => _error = null);
    try {
      final c = await _api.createConversation(s);
      setState(() {
        _active = c;
        _messages = [];
        _conversations = [c, ..._conversations];
      });
      _act(Mood.chao);
      if (open) await _opening(c);
    } catch (e) {
      setState(() => _error = errorText(e));
    }
  }

  Future<void> _send() async {
    final value = _text.text.trim();
    final active = _active;
    if (value.isEmpty || active == null || _sending) return;
    _voiceRun++;
    _beforeVoice = '';
    if (_listening) {
      _listening = false;
      Voice.instance.stopListening();
    }
    _text.clear();
    final now = DateTime.now().microsecondsSinceEpoch;
    final reply = ChatMessage(id: 'live-$now', role: 'assistant', content: '', live: true);
    setState(() {
      _sending = true;
      _error = null;
      _retryText = null;
      _messages = [..._messages, ChatMessage(id: 'local-$now', role: 'user', content: value), reply];
    });
    _act(Mood.dangNghi);
    _toBottom();
    await _stream(_api.streamMessage(active.id, value), reply, active, title: value);
  }

  /// The tutor speaks first in a new session (backend coach.py): no turn of the learner's is used.
  Future<void> _opening(Conversation active) async {
    if (_sending) return;
    final reply = ChatMessage(id: 'live-opening', role: 'assistant', content: '', live: true);
    setState(() {
      _sending = true;
      _messages = [..._messages, reply];
    });
    _act(Mood.dangNghi);
    await _stream(_api.streamOpening(active.id), reply, active);
  }

  /// Shows a streamed tutor reply as it arrives.
  Future<void> _stream(Stream<Json> events, ChatMessage reply, Conversation active, {String? title}) async {
    _nudgeTimer?.cancel();
    if (_nudge) setState(() => _nudge = false);
    DateTime? talkingSince;
    Timer? flush;
    var done = false;
    var rewarded = false;
    try {
      await for (final ev in events) {
        if (!mounted) return;
        switch (ev['type']) {
          case 'delta':
            if (talkingSince == null) {
              talkingSince = DateTime.now();
              _act(Mood.dangNoi);
            }
            // Words arrive dozens a second: repaint at most every 80 ms, not once per word.
            reply.content += ev['text'] as String;
            flush ??= Timer(const Duration(milliseconds: 80), () {
              flush = null;
              if (!mounted) return;
              setState(() {});
              _toBottom(follow: true);
            });
          case 'tool':
            final tools = [...reply.tools];
            tools.removeWhere((t) => t.name == ev['name'] && t.status == 'running');
            tools.add(
              ToolState(
                ev['name'] as String,
                ev['label'] as String? ?? '',
                ev['status'] as String,
                ev['output'] as String?,
              ),
            );
            setState(() => reply.tools = tools);
          case 'reward':
            final reward = Reward.fromJson(ev);
            rewarded = reward.fun;
            Rewards.show(reward);
          case 'done':
            done = true;
            flush?.cancel();
            setState(() {
              reply
                ..id = ev['message_id'] as String
                ..live = false
                ..tools = reply.tools.where((t) => t.status == 'done').toList();
              _budget = Budget.fromJson(ev['budget'] as Json);
              if (active.title == null && title != null) {
                _conversations = [for (final c in _conversations) c.id == active.id ? c.withTitle(title) : c];
              }
            });
            _startNudgeTimer();
            // Short answers arrive at once: let him talk for a moment before going quiet.
            final talked = talkingSince == null ? 0 : DateTime.now().difference(talkingSince).inMilliseconds;
            if (rewarded) {
              _act(Mood.vuiMung); // a right answer: he cheers
              _speak(_cheers[DateTime.now().millisecond % _cheers.length]);
            } else if (talked < 1500 && talkingSince != null) {
              Timer(Duration(milliseconds: 1500 - talked), () {
                if (mounted && _mood == Mood.dangNoi) _act(Mood.idle);
              });
            } else {
              _act(Mood.idle);
            }
          case 'error':
            done = true;
            _act(Mood.idle);
            setState(() {
              _retryText = title;
              _error = errorText(ApiError(503, ev['code'] as String? ?? 'ai_unavailable'));
              _messages = _messages.where((m) => !m.live).toList();
            });
        }
      }
      if (!done && mounted) {
        // Nothing came (the session had already started, or no AI turns are left).
        _act(Mood.idle);
        setState(() => _messages = _messages.where((m) => !m.live).toList());
      }
    } catch (e) {
      if (!mounted) return;
      _act(Mood.idle);
      final unsent = title != null && e is ApiError && _unsentCodes.contains(e.code);
      setState(() {
        _error = errorText(e);
        _messages = _messages.where((m) => !m.live).toList();
        if (unsent) {
          // It never reached the server (already tried 3 times): take the bubble back, keep the
          // words, and offer «Gửi lại».
          if (_messages.isNotEmpty && _messages.last.isUser && _messages.last.content == title) {
            _messages = _messages.sublist(0, _messages.length - 1);
          }
          _retryText = title;
        }
      });
      if (e is ApiError && e.code == 'out_of_ai_turns') {
        final b = await _api.budget();
        if (mounted) setState(() => _budget = b);
        if (b.tier == null) _act(Mood.buonNgu);
      }
    } finally {
      flush?.cancel();
      if (mounted) setState(() => _sending = false);
      _toBottom(follow: true); // the suggested replies appear under the answer
      _restartSleepTimer();
    }
  }

  // The learner has not answered the tutor for a while: the mascot offers help (no AI call).
  Timer? _nudgeTimer;
  bool _nudge = false;

  void _startNudgeTimer() {
    _nudgeTimer?.cancel();
    _nudgeTimer = Timer(const Duration(seconds: 40), () {
      if (!mounted || _sending || _text.text.trim().isNotEmpty || _listening || _active == null) return;
      final last = _messages.isEmpty ? null : _messages.last;
      if (last == null || last.isUser || last.live) return;
      setState(() => _nudge = true);
      _toBottom();
    });
  }

  /// A tapped suggestion is sent as if the learner had typed it.
  void _sendText(String text) {
    _text.text = text;
    _send();
  }

  Future<void> _toggleMic() async {
    final voice = Voice.instance;
    if (_listening) {
      await voice.stopListening();
      return;
    }
    if (!await voice.canListen()) {
      setState(
        () => _error =
            'Chưa dùng được micro. Nhờ phụ huynh cho phép Học cùng dùng micro và nhận dạng giọng nói '
            'trong Cài đặt nhé.',
      );
      return;
    }
    _beforeVoice = _text.text.trim();
    final run = ++_voiceRun;
    setState(() {
      _listening = true;
      _error = null;
    });
    if (_mood.asleep) _act(Mood.chao);
    _restartSleepTimer();
    await voice.listen(
      onWords: (words, _) {
        if (run != _voiceRun || !mounted) return; // already sent
        final text = [_beforeVoice, words].where((s) => s.isNotEmpty).join(' ');
        _text.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
      },
      onDone: () {
        if (mounted && _listening) setState(() => _listening = false);
      },
    );
  }

  @override
  void dispose() {
    Voice.instance.stopListening();
    Voice.instance.stopSpeaking();
    _sleepTimer?.cancel();
    _sayTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _nudgeTimer?.cancel();
    _text.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(sessionProvider);
    final wide = MediaQuery.sizeOf(context).width >= 900;
    // With the on-screen keyboard up, little height is left: drop the header and shrink the
    // composer so the conversation stays visible (didChangeMetrics keeps the newest message in view).
    final typing = _keyboard > 0;
    return Row(
      children: [
        if (wide) SizedBox(width: 290, child: _sidePanel()),
        Expanded(
          child: Column(
            children: [
              if (!typing || _active == null) _header(),
              if (_active != null && !typing) _goalBar(),
              Expanded(
                child: _active == null
                    ? _PickSubject(
                        learner: learner,
                        onPick: _start,
                        compact: !wide,
                        today: _today,
                        onSuggestion: _takeSuggestion,
                      )
                    : _conversation(learner?.displayName ?? ''),
              ),
              if (_active != null) _composer(compact: typing),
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
            s == null ? 'Hỏi bài' : 'Hỏi bài · ${s.labelFor(learner)}',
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
            for (final s in learner?.subjects ?? Subject.values)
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
                        '${s.icon}  ${s.labelFor(learner)}',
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
              onLongPress: () => _deleteChat(c),
              child: Padding(
                padding: const EdgeInsets.only(left: 10, top: 2, bottom: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '${c.subject.icon} ',
                              style: TextStyle(color: Color(c.subject.color)),
                            ),
                            TextSpan(text: c.title ?? '${c.subject.labelFor(learner)} · phiên mới'),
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
                    IconButton(
                      tooltip: 'Xoá phiên này',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.delete_outline, size: 20, color: C.sub),
                      onPressed: () => _deleteChat(c),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_moreChats)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _loadingMore ? null : _loadMoreChats,
              icon: _loadingMore
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.expand_more),
              label: const Text('Xem thêm'),
            ),
          ),
      ],
    ),
  );

  static const _endSession = 'Mình muốn dừng ở đây, tổng kết giúp mình nhé.';

  /// The session goal as a progress bar (the latest `goal` block), and "Dừng và tổng kết".
  Widget _goalBar() {
    Goal? goal;
    for (final m in _messages.reversed) {
      if (m.isUser) continue;
      goal = goalOf(m.content);
      if (goal != null) break;
    }
    final canEnd = !_sending && _messages.any((m) => m.isUser);
    if (goal == null && !canEnd) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 8),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: C.line)),
      ),
      child: Row(
        children: [
          if (goal != null) ...[
            const Text('🎯', style: TextStyle(fontSize: 18)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    goal.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      for (var i = 0; i < goal.steps; i++)
                        Expanded(
                          child: Container(
                            height: 8,
                            margin: const EdgeInsets.only(right: 4),
                            decoration: BoxDecoration(
                              color: i < goal.done ? C.violet : C.violet100,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '${goal.done}/${goal.steps}',
              style: const TextStyle(fontSize: 13, color: C.sub, fontWeight: FontWeight.w700),
            ),
          ] else
            const Spacer(),
          if (canEnd) ...[
            const SizedBox(width: 12),
            OutlinedButton(onPressed: () => _sendText(_endSession), child: const Text('Dừng và tổng kết')),
          ],
        ],
      ),
    );
  }

  Widget _conversation(String name) {
    final intro = _active!.itemId != null
        ? 'Mình đã xem câu bạn vừa làm và các câu trả lời của bạn. Bạn chưa hiểu chỗ nào? Ví dụ: "Bước đầu tiên làm thế nào?"'
        : 'Chào $name! Hôm nay mình học gì môn ${_active!.subject.labelFor(learner)}? Bạn có thể gửi một bài tập, hoặc hỏi điều bạn chưa hiểu.';
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      children: [
        if (_messages.isEmpty)
          AppCard(
            child: Text(intro, style: const TextStyle(color: C.sub, fontSize: 16)),
          ),
        for (final m in _messages) _Bubble(m, key: ObjectKey(m)),
        if (!_sending && _messages.isNotEmpty && !_messages.last.isUser && !_messages.last.live)
          _Suggestions(suggestionsOf(_messages.last.content), onTap: _sendText),
        if (_nudge && !_sending) _Nudge(onTap: _sendText),
      ],
    );
  }

  Widget _composer({bool compact = false}) {
    final out = _budget?.tier == null && _budget != null;
    return Container(
      padding: EdgeInsets.fromLTRB(24, compact ? 8 : 10, 24, compact ? 8 : 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: C.line)),
      ),
      child: Column(
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(child: Notice(_error!, tone: _error!.contains('hết lượt') ? Tone.warn : Tone.bad)),
                  if (_retryText != null && !_sending) ...[
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: C.violet),
                      onPressed: () {
                        final t = _retryText!;
                        setState(() => _retryText = null);
                        _sendText(t);
                      },
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Gửi lại'),
                    ),
                  ],
                ],
              ),
            ),
          if (_budget?.tier == 'saver' && _error == null && !compact)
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
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Mascot(mood: _mood, cue: _cue, size: compact ? 52 : 88),
                  if (_say != null)
                    Positioned(
                      left: 4,
                      bottom: (compact ? 52 : 88) + 4,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 260),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: C.warnBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: Text(
                          _say!,
                          style: const TextStyle(fontWeight: FontWeight.w700, color: C.warn, fontSize: 14),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: CallbackShortcuts(
                  bindings: {const SingleActivator(LogicalKeyboardKey.enter): _send},
                  child: TextField(
                    controller: _text,
                    focusNode: _focus,
                    enabled: !out,
                    minLines: 1,
                    maxLines: compact ? 3 : 6,
                    maxLength: 4000,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    onChanged: (_) {
                      _nudgeTimer?.cancel();
                      if (_nudge) setState(() => _nudge = false);
                      if (_mood.asleep && !out) _act(Mood.chao);
                      _restartSleepTimer();
                    },
                    decoration: InputDecoration(
                      hintText: _listening
                          ? 'Học cùng đang nghe bạn nói…'
                          : 'Hỏi Học cùng… hoặc bấm micro để nói',
                      counterText: '',
                      fillColor: C.bg,
                    ),
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Tooltip(
                  message: _listening ? 'Dừng nghe' : 'Nói thay vì gõ',
                  child: IconButton.filled(
                    onPressed: out || _sending ? null : _toggleMic,
                    iconSize: 28,
                    style: IconButton.styleFrom(
                      backgroundColor: _listening ? C.magenta : C.bg,
                      foregroundColor: _listening ? Colors.white : C.violet,
                      minimumSize: const Size(52, 52),
                    ),
                    icon: Icon(_listening ? Icons.stop_rounded : Icons.mic_rounded),
                  ),
                ),
              ),
              const SizedBox(width: 8),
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
          if (!compact) ...[
            const SizedBox(height: 6),
            const Text(
              'Học cùng là AI và có thể sai. Phép tính được kiểm tra bằng SymPy.',
              style: TextStyle(fontSize: 11, color: C.sub),
            ),
          ],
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
    final unlimited = limit >= 100000; // a test account (backend Family.unlimited)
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
                  : unlimited
                  ? '✦ AI không giới hạn'
                  : saver
                  ? '✦ Tiết kiệm $used/$limit'
                  : '✦ AI hôm nay $used/$limit',
              style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 13),
            ),
            if (!out && !unlimited) ...[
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
  // Markdown and maths are costly to lay out: reuse the same widget while the text is the same,
  // so a new word in the live reply does not redo every earlier message.
  Widget? _rich;
  String? _richFor;

  Widget _richText(String content) {
    if (_richFor != content) {
      _richFor = content;
      _rich = RichMath(content);
    }
    return _rich!;
  }

  @override
  void initState() {
    super.initState();
    Voice.instance.onSpeakingChanged = _refreshAll;
  }

  // One listener for every bubble: whichever is speaking shows "stop", the rest "read aloud".
  static final _live = <_BubbleState>{};
  static void _refreshAll() {
    for (final b in _live) {
      if (b.mounted) b.setState(() {});
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _live.add(this);
  }

  @override
  void dispose() {
    _live.remove(this);
    super.dispose();
  }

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
                        _richText(m.content)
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
                Wrap(
                  children: [
                    if (!m.live && m.content.isNotEmpty)
                      Builder(
                        builder: (_) {
                          final on = Voice.instance.speaking == m.content;
                          return TextButton.icon(
                            onPressed: () =>
                                Voice.instance.toggleSpeak(m.content, fetch: ref.read(apiProvider).speech),
                            icon: Icon(on ? Icons.stop_rounded : Icons.volume_up_rounded, size: 20),
                            label: Text(on ? 'Dừng đọc' : 'Đọc to', style: const TextStyle(fontSize: 13)),
                            style: TextButton.styleFrom(foregroundColor: C.violet),
                          );
                        },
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
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The tutor's suggested next replies, as buttons under its last answer: one tap sends it.
class _Suggestions extends StatelessWidget {
  const _Suggestions(this.items, {required this.onTap});

  final List<String> items;
  final void Function(String) onTap;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: 52, bottom: 18),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final s in items)
            ActionChip(
              onPressed: () => onTap(s),
              avatar: const Icon(Icons.chat_bubble_outline_rounded, size: 18, color: C.violet),
              label: Text(
                s,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: C.violet),
              ),
              backgroundColor: const Color(0xFFF5F3FF),
              side: const BorderSide(color: Color(0xFFDDD6FE)),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              shape: const StadiumBorder(),
            ),
        ],
      ),
    );
  }
}

class _TodayTile extends StatelessWidget {
  const _TodayTile(this.s, {required this.learner, required this.onTap});

  final TodaySuggestion s;
  final Profile? learner;
  final VoidCallback onTap;

  static const _icons = {
    'homework': Icons.assignment_outlined,
    'weak': Icons.fitness_center_rounded,
    'review': Icons.replay_rounded,
    'current': Icons.arrow_forward_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final color = s.overdue ? C.magenta : Color(s.subject.color);
    return Material(
      color: s.overdue ? const Color(0xFFFDF2F8) : Color(s.subject.bg),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Row(
            children: [
              Icon(_icons[s.kind] ?? Icons.lightbulb_outline_rounded, color: color, size: 26),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  s.label,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: color),
                ),
              ),
              Text(
                s.subject.labelFor(learner),
                style: const TextStyle(color: C.sub, fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

class _PickSubject extends StatelessWidget {
  const _PickSubject({
    required this.learner,
    required this.onPick,
    required this.compact,
    required this.today,
    required this.onSuggestion,
  });

  final Profile? learner;
  final Today? today;
  final void Function(TodaySuggestion) onSuggestion;
  String get name => learner?.displayName ?? '';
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
                        today?.returning ?? false
                            ? 'Chào $name, vui quá bạn quay lại! 👋'
                            : 'Chào $name! Hôm nay học gì nào?',
                        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        (today?.suggestions.isNotEmpty ?? false)
                            ? 'Hôm nay mình gợi ý bạn làm thế này nhé:'
                            : 'Chọn một môn để bắt đầu phiên học mới.',
                        style: const TextStyle(color: C.sub, fontSize: 16),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (today?.suggestions.isNotEmpty ?? false) ...[
              const SizedBox(height: 20),
              for (final s in today!.suggestions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _TodayTile(s, learner: learner, onTap: () => onSuggestion(s)),
                ),
              const SizedBox(height: 14),
              const Text(
                'Hoặc chọn một môn:',
                style: TextStyle(color: C.sub, fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ],
            const SizedBox(height: 24),
            GridView.count(
              crossAxisCount: compact ? 2 : 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              childAspectRatio: 2.1,
              children: [
                for (final s in learner?.subjects ?? Subject.values)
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
                                    s.labelFor(learner),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    s.hintFor(learner),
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

/// Shown when the learner has not answered the tutor for a while: help is one tap away. No AI call
/// until they tap; the tapped words go to the tutor like typed ones.
class _Nudge extends StatelessWidget {
  const _Nudge({required this.onTap});

  final void Function(String) onTap;

  static const _asks = ['Gợi ý cho mình một chút', 'Mình chưa hiểu đề', 'Giải thích cách khác giúp mình'];

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: C.violet50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: C.violet100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Bạn đang suy nghĩ à? Cứ từ từ nhé. Nếu thấy khó, bấm một nút để Học cùng giúp tiếp.',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in _asks)
                ActionChip(
                  label: Text(a),
                  onPressed: () => onTap(a),
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: C.violet100),
                  labelStyle: const TextStyle(color: C.violet, fontWeight: FontWeight.w700),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
