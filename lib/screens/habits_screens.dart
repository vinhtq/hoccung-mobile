import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../api/habits.dart';
import '../api/models.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/games.dart';
import '../widgets/habits.dart';
import '../widgets/mascot.dart';
import '../widgets/rich_text.dart';

const _h1 = TextStyle(fontSize: 28, fontWeight: FontWeight.w800);
const _sub = TextStyle(color: C.sub);

Widget _page(List<Widget> children) => SingleChildScrollView(
  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
  child: Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1000),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    ),
  ),
);

Widget _backTo(String label, VoidCallback onTap) => Align(
  alignment: Alignment.centerLeft,
  child: TextButton.icon(onPressed: onTap, icon: const Icon(Icons.arrow_back), label: Text(label)),
);

String _when(DateTime d) {
  const days = ['Thứ hai', 'Thứ ba', 'Thứ tư', 'Thứ năm', 'Thứ sáu', 'Thứ bảy', 'Chủ nhật'];
  final l = d.toLocal();
  return '${days[l.weekday - 1]} ${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

String _day(DateTime d) => '${d.day}/${d.month}';

// ---------------------------------------------------------------- Sổ tay lỗi sai

/// Every topic with a wrong first try, its questions and the solution; a day later new questions of
/// it, right twice in a row clears it. Same as the web app's /so-tay.
class MistakesScreen extends ConsumerStatefulWidget {
  const MistakesScreen({super.key});

  @override
  ConsumerState<MistakesScreen> createState() => _MistakesScreenState();
}

class _MistakesScreenState extends ConsumerState<MistakesScreen> {
  MistakeBook? _book;
  String? _error;

  /// null: the notebook; '': every ready topic; an id: that one.
  String? _playing;
  GameEnd? _end;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => ref.read(apiProvider).mistakes().then((b) {
    if (mounted) setState(() => _book = b);
  }, onError: (Object e) => mounted ? setState(() => _error = errorText(e)) : null);

  void _back() => setState(() {
    _playing = null;
    _end = null;
    _load();
  });

  @override
  Widget build(BuildContext context) {
    final learner = ref.watch(sessionProvider).learner;
    final fun = learner?.funEffects ?? false;
    final b = _book;
    if (_playing != null) {
      final id = _playing!;
      return _page([
        _backTo('Về sổ tay', _back),
        const SizedBox(height: 8),
        if (_end != null)
          GameOver(end: _end!, fun: fun, onBack: _back, onAgain: _back)
        else
          RoundPlayer(
            start: (api) => api.startMistakes(id.isEmpty ? null : id),
            title: '📒 Làm lại lỗi sai',
            fun: fun,
            onEnd: (e) => setState(() => _end = e),
          ),
      ]);
    }
    return _page([
      Row(
        children: [
          const Expanded(child: Text('Sổ tay lỗi sai 📒', style: _h1)),
          if (b != null && b.ready > 0)
            BrandButton(
              label: 'Làm lại ${b.ready} chủ đề đã đến lúc',
              onPressed: () => setState(() => _playing = ''),
            ),
        ],
      ),
      const SizedBox(height: 6),
      Text(
        'Câu nào sai ở lần đầu sẽ vào đây. Sau một ngày, làm lại câu mới cùng dạng: đúng ${b?.need ?? 2} lần '
        'liên tiếp là xoá được lỗi, +${b?.stars ?? 2} ⭐.',
        style: _sub,
      ),
      if (_error != null) ...[const SizedBox(height: 12), Notice(_error!)],
      if (b != null && b.fixedWeek > 0) ...[
        const SizedBox(height: 12),
        Notice('🎉 Tuần này bạn đã sửa được ${b.fixedWeek} lỗi sai!', tone: Tone.ok),
      ],
      const SizedBox(height: 16),
      if (b == null)
        const Padding(
          padding: EdgeInsets.all(40),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (b.open.isEmpty)
        const AppCard(
          child: Text(
            'Sổ tay đang trống. Không sao nếu làm sai: sai là cách để học, câu sai sẽ được ghi lại ở đây.',
            textAlign: TextAlign.center,
            style: _sub,
          ),
        )
      else
        for (final m in b.open) ...[
          _Entry(m: m, learner: learner, onRedo: () => setState(() => _playing = m.id)),
          const SizedBox(height: 10),
        ],
      if (b != null && b.fixed.isNotEmpty) ...[
        const SizedBox(height: 24),
        const Text('Đã sửa xong ✅', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final m in b.fixed) Chip2(m.name, fg: C.ok, bg: C.okBg)],
        ),
      ],
    ]);
  }
}

class _Entry extends StatefulWidget {
  const _Entry({required this.m, required this.learner, required this.onRedo});
  final MistakeEntry m;
  final Profile? learner;
  final VoidCallback onRedo;

  @override
  State<_Entry> createState() => _EntryState();
}

class _EntryState extends State<_Entry> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      Subject.parse(m.subject).labelFor(widget.learner),
                      style: const TextStyle(color: C.sub, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    Text(m.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        for (var i = 0; i < m.need; i++)
                          Container(
                            width: 12,
                            height: 12,
                            margin: const EdgeInsets.only(right: 4),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: i < m.streak ? const Color(0xFF10B981) : const Color(0xFFE2E8F0),
                            ),
                          ),
                        const SizedBox(width: 6),
                        Text('Sai ${m.times} lần', style: const TextStyle(color: C.sub, fontSize: 13)),
                      ],
                    ),
                  ],
                ),
              ),
              if (m.ready)
                BrandButton(label: 'Làm lại', onPressed: widget.onRedo)
              else
                Text(
                  'Làm lại được từ ${_when(m.readyAt)}',
                  style: const TextStyle(color: C.sub, fontSize: 13),
                ),
              TextButton(
                onPressed: () => setState(() => _open = !_open),
                child: Text(_open ? 'Ẩn câu sai' : 'Xem câu sai'),
              ),
            ],
          ),
          if (_open)
            for (final e in m.examples)
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(16)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RichMath(e.prompt, fontSize: 15),
                    if (e.answer != null)
                      Text.rich(
                        TextSpan(
                          text: 'Bạn đã trả lời: ',
                          children: [
                            TextSpan(
                              text: e.answer,
                              style: const TextStyle(color: C.bad, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ),
                    if (e.solution.display != null)
                      Text.rich(
                        TextSpan(
                          text: 'Đáp án: ',
                          children: [
                            TextSpan(
                              text: e.solution.display,
                              style: const TextStyle(color: C.ok, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ),
                    if (e.solution.explain != null) Text(e.solution.explain!, style: _sub),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Cửa hàng sao

const _slotNames = {
  'hat': 'Mũ và nơ',
  'glasses': 'Kính',
  'pet': 'Bạn đồng hành',
  'thing': 'Đồ chơi',
  'bg': 'Phông nền',
};

/// Things for the mascot, bought with stars. Same as the web app's /cua-hang.
class ShopScreen extends ConsumerStatefulWidget {
  const ShopScreen({super.key});

  @override
  ConsumerState<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends ConsumerState<ShopScreen> {
  Shop? _shop;
  String _slot = 'hat';
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    ref.read(apiProvider).shop().then((s) {
      if (mounted) setState(() => _shop = s);
    }, onError: (Object e) => mounted ? setState(() => _error = errorText(e)) : null);
  }

  Future<void> _act(Future<Shop> Function(ApiClient api) fn) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final s = await fn(ref.read(apiProvider));
      if (mounted) setState(() => _shop = s);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ApiError && e.code == 'not_enough_stars'
              ? 'Chưa đủ sao, luyện thêm một chút nhé!'
              : errorText(e),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _shop;
    return _page([
      const Text('Cửa hàng sao 🛍️', style: _h1),
      const SizedBox(height: 6),
      const Text(
        'Dùng sao để mua đồ cho Học cùng. Sao đã tiêu vẫn được tính cho sticker và mục tiêu của bố mẹ.',
        style: _sub,
      ),
      if (_error != null) ...[const SizedBox(height: 12), Notice(_error!, tone: Tone.warn)],
      const SizedBox(height: 20),
      if (s == null)
        const Padding(
          padding: EdgeInsets.all(40),
          child: Center(child: CircularProgressIndicator()),
        )
      else
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 250,
              child: AppCard(
                child: Column(
                  children: [
                    DressedMascot(wear: s.wear, mood: Mood.vuiMung, size: 170),
                    const SizedBox(height: 12),
                    Text(
                      '${s.balance} ⭐',
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: C.warn),
                    ),
                    Text('đã nhận tất cả ${s.stars} ⭐', style: const TextStyle(color: C.sub, fontSize: 12)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final slot in s.slots)
                        ChoiceChip(
                          label: Text(_slotNames[slot] ?? slot),
                          selected: _slot == slot,
                          onSelected: (_) => setState(() => _slot = slot),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final i in s.items.where((i) => i.slot == _slot))
                        Container(
                          width: 170,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: i.worn ? C.violet : C.line, width: i.worn ? 2 : 1),
                          ),
                          child: Column(
                            children: [
                              Text(i.emoji, style: const TextStyle(fontSize: 44)),
                              const SizedBox(height: 6),
                              Text(
                                i.name,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 8),
                              if (i.owned)
                                OutlinedButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _act((api) => api.wear(i.slot, i.worn ? null : i.id)),
                                  child: Text(i.worn ? 'Cởi ra' : 'Đeo vào'),
                                )
                              else
                                BrandButton(
                                  label: '${i.price} ⭐',
                                  onPressed: _busy || s.balance < i.price
                                      ? null
                                      : () => _act((api) => api.buy(i.id)),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
    ]);
  }
}

// ---------------------------------------------------------------- Lộ trình ôn thi

/// The weeks to the exam (lớp 9, lớp 12) and timed practice tests. Same as the web app's /on-thi.
class ExamScreen extends ConsumerStatefulWidget {
  const ExamScreen({super.key});

  @override
  ConsumerState<ExamScreen> createState() => _ExamScreenState();
}

class _ExamScreenState extends ConsumerState<ExamScreen> {
  String _subject = 'math';
  ExamPlan? _plan;
  bool _none = false;
  bool _mock = false;
  GameEnd? _end;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    ref
        .read(apiProvider)
        .examPlan(_subject)
        .then(
          (p) {
            if (mounted) setState(() => _plan = p);
          },
          onError: (Object e) {
            if (!mounted) return;
            setState(() => e is ApiError && e.status == 404 ? _none = true : _error = errorText(e));
          },
        );
  }

  void _back() => setState(() {
    _mock = false;
    _end = null;
    _load();
  });

  @override
  Widget build(BuildContext context) {
    final learner = ref.watch(sessionProvider).learner;
    final fun = learner?.funEffects ?? false;
    final p = _plan;
    if (_none) {
      return _page([
        const AppCard(
          child: Text(
            'Lộ trình ôn thi dành cho lớp 9 (thi vào lớp 10) và lớp 12 (thi tốt nghiệp THPT).',
            textAlign: TextAlign.center,
            style: _sub,
          ),
        ),
      ]);
    }
    if (_mock) {
      return _page([
        _backTo('Về lộ trình', _back),
        const SizedBox(height: 8),
        if (_end != null)
          GameOver(end: _end!, fun: fun, onBack: _back, onAgain: () => setState(() => _end = null))
        else
          RoundPlayer(
            start: (api) => api.startMock(_subject),
            title: '📝 Đề thi thử ${Subject.parse(_subject).labelFor(learner)}',
            fun: fun,
            onEnd: (e) => setState(() => _end = e),
          ),
      ]);
    }
    if (p == null) {
      return _page([
        if (_error != null) Notice(_error!),
        const Padding(
          padding: EdgeInsets.all(40),
          child: Center(child: CircularProgressIndicator()),
        ),
      ]);
    }
    return _page([
      const Text('Lộ trình ôn thi 🗓️', style: _h1),
      const SizedBox(height: 6),
      Text(
        '${p.examName}: còn khoảng ${p.days} ngày (ngày thi dự kiến ${_day(p.examDate)}, mỗi năm có thể khác).',
        style: _sub,
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        children: [
          for (final s in p.subjects)
            ChoiceChip(
              label: Text(Subject.parse(s).labelFor(learner)),
              selected: _subject == s,
              onSelected: (_) => setState(() {
                _subject = s;
                _plan = null;
                _load();
              }),
            ),
        ],
      ),
      const SizedBox(height: 16),
      AppCard(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Phạm vi thi: lớp ${p.grades.join(' và ')} · ${p.total} chủ đề',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: SizedBox(
                height: 14,
                child: Row(
                  children: [
                    for (final (n, l) in [
                      (p.strong, 'strong'),
                      (p.learning, 'learning'),
                      (p.weak, 'weak'),
                      (p.fresh, 'new'),
                    ])
                      if (n > 0)
                        Expanded(
                          flex: n,
                          child: ColoredBox(
                            color: l == 'new' ? const Color(0xFFE4E1EC) : Color(levelStyle[l]!.$2),
                          ),
                        ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Vững ${p.strong} · Đang tiến bộ ${p.learning} · Cần luyện ${p.weak} · Chưa học ${p.fresh}',
              style: const TextStyle(color: C.sub, fontSize: 13),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              children: [
                for (final w in p.weeks)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: w.kind == 'final' ? const Color(0xFFFFF1F2) : Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: w.current ? C.violet : C.line, width: w.current ? 2 : 1),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Tuần ${w.n} · ${_day(w.start)}–${_day(w.end)}',
                              style: const TextStyle(color: C.sub, fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                            if (w.current) ...[const SizedBox(width: 8), const Chip2('Tuần này')],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(w.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                        if (w.current && w.skills.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final s in w.skills)
                                ActionChip(
                                  label: Text('Luyện: ${s.name} →'),
                                  onPressed: () =>
                                      context.go('/luyen-tap?skill=${Uri.encodeComponent(s.code)}'),
                                ),
                            ],
                          ),
                        ],
                        if (w.current && w.kind == 'final')
                          TextButton(
                            onPressed: () => context.go('/so-tay'),
                            child: const Text('Mở sổ tay lỗi sai →'),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          SizedBox(
            width: 290,
            child: Column(
              children: [
                AppCard(
                  color: C.violet50,
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        '📝 Đề thi thử',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${p.mockQuestions} câu · ${p.mockMinutes} phút · chấm thang điểm 10. +${p.mockStars} ⭐ mỗi ngày.',
                        style: const TextStyle(color: C.sub, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      Text(p.note, style: const TextStyle(color: C.sub, fontSize: 12)),
                      const SizedBox(height: 10),
                      BrandButton(label: 'Làm đề thi thử', onPressed: () => setState(() => _mock = true)),
                    ],
                  ),
                ),
                if (p.mocks.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  AppCard(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('Các lần thi thử', style: TextStyle(fontWeight: FontWeight.w800)),
                        for (final m in p.mocks)
                          Row(
                            children: [
                              Expanded(child: Text(_day(m.day), style: _sub)),
                              Text(
                                '${m.score.toString().replaceAll('.', ',')} điểm',
                                style: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    ]);
  }
}
