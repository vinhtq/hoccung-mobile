import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../api/fun.dart';
import '../api/models.dart';
import '../state/rewards.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/games.dart';
import '../widgets/habits.dart';
import '../widgets/league.dart';

const _speedSubjects = [Subject.math, Subject.physics, Subject.chemistry, Subject.english];
const _formulaSubjects = [Subject.math, Subject.physics, Subject.chemistry];
const _practiceSubjects = [
  Subject.math,
  Subject.physics,
  Subject.chemistry,
  Subject.literature,
  Subject.english,
];

/// The game being played, with what it needs.
sealed class _Playing {
  const _Playing();
}

class _Speed extends _Playing {
  const _Speed();
}

class _Boss extends _Playing {
  const _Boss(this.stage);
  final Stage stage;
}

class _Race extends _Playing {
  const _Race();
}

class _Match extends _Playing {
  const _Match(this.kind);
  final String kind;
}

class _Flip extends _Playing {
  const _Flip(this.kind);
  final String kind;
}

class _Formulas extends _Playing {
  const _Formulas();
}

class _Review extends _Playing {
  const _Review();
}

/// Vui chơi (lớp 1–5) / Thử thách (lớp 6+): today's quests, the streak, the weekly chest, the map of the
/// year with a boss per stage, "Giải nhanh 60 giây" and mini-games. Same as the web app's /vui-choi.
class GamesScreen extends ConsumerStatefulWidget {
  const GamesScreen({super.key});

  @override
  ConsumerState<GamesScreen> createState() => _GamesScreenState();
}

class _GamesScreenState extends ConsumerState<GamesScreen> {
  Subject _subject = Subject.math;
  FunToday? _today;
  FunMap? _map;
  _Playing? _playing;
  GameEnd? _end;
  int _round = 0;
  String? _error;
  bool _busy = false;

  ApiClient get _api => ref.read(apiProvider);

  @override
  void initState() {
    super.initState();
    _reload();
    _loadMap();
  }

  Future<void> _reload() async {
    try {
      final t = await _api.funToday();
      if (mounted) setState(() => _today = t);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<void> _loadMap() async {
    setState(() => _map = null);
    try {
      final m = await _api.funMap(_subject);
      if (mounted) setState(() => _map = m);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<void> _claim(String what) async {
    setState(() => _busy = true);
    try {
      final (reward, today) = await _api.funClaim(what);
      Rewards.show(reward);
      if (mounted) setState(() => _today = today);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onEnd(GameEnd e) {
    setState(() => _end = e);
    _reload();
  }

  void _back() {
    setState(() {
      _playing = null;
      _end = null;
    });
    _loadMap();
  }

  @override
  Widget build(BuildContext context) {
    final learner = ref.watch(sessionProvider).learner;
    final fun = learner?.funEffects ?? false;
    final grade = _map?.grade ?? learner?.grade ?? 6;
    final subjects = [
      for (final s in _practiceSubjects)
        if (learner == null || learner.subjects.contains(s)) s,
    ];
    final english = subjects.contains(Subject.english);
    final pairsKind = _subject == Subject.english || (english && grade <= 5)
        ? 'words'
        : grade >= 6 && _formulaSubjects.contains(_subject)
        ? 'formulas'
        : 'sums';

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: _playing != null
              ? _game(fun, grade)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      fun ? 'Vui học mỗi ngày 🎈' : 'Thử thách và tiến độ',
                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
                    ),
                    if (_error != null) ...[const SizedBox(height: 12), Notice(_error!)],
                    if (_today != null) ...[
                      const SizedBox(height: 16),
                      HabitCards(today: _today!, onReview: () => setState(() => _playing = const _Review())),
                      if (_today!.goal != null) ...[
                        const SizedBox(height: 12),
                        GoalBar(goal: _today!.goal!, fun: fun),
                      ],
                      const SizedBox(height: 16),
                      _todayPanel(_today!, fun),
                    ],
                    const SizedBox(height: 16),
                    const LeaguePanel(),
                    const SizedBox(height: 28),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          fun ? 'Bản đồ đảo kho báu 🗺️' : 'Bản đồ kiến thức',
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                        ),
                        for (final s in subjects)
                          ChoiceChip(
                            label: Text('${s.icon}  ${s.labelFor(learner)}'),
                            selected: s == _subject,
                            onSelected: (_) {
                              setState(() => _subject = s);
                              _loadMap();
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_map == null)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Đang mở bản đồ…',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: C.sub),
                        ),
                      )
                    else if (_map!.stages.isEmpty)
                      const Text('Môn này chưa có bản đồ.', style: TextStyle(color: C.sub))
                    else if (fun)
                      _islands(_map!)
                    else
                      _mastery(_map!),
                    const SizedBox(height: 28),
                    Text(
                      fun ? 'Trò chơi 🎮' : 'Luyện nhanh',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        if (_speedSubjects.contains(_subject))
                          _gameCard(
                            '⚡',
                            'Giải nhanh 60 giây',
                            'Đúng ngay lần đầu được tính điểm. Phá kỷ lục của chính mình!',
                            _today?.best['speed:${_subject.name}'],
                            'câu',
                            const _Speed(),
                          ),
                        _gameCard(
                          '🏎️',
                          'Đua tính nhẩm',
                          'Tính nhẩm thật nhanh trong 60 giây.',
                          _today?.best['math_race'],
                          'phép',
                          const _Race(),
                        ),
                        _gameCard(
                          '🧩',
                          pairsKind == 'words'
                              ? 'Ghép từ tiếng Anh'
                              : pairsKind == 'formulas'
                              ? 'Ghép công thức'
                              : 'Ghép phép tính',
                          pairsKind == 'words'
                              ? 'Nối từ tiếng Anh với nghĩa tiếng Việt.'
                              : pairsKind == 'formulas'
                              ? 'Nối tên với công thức đúng.'
                              : 'Nối phép tính với kết quả.',
                          _today?.best['word_match'],
                          'điểm',
                          _Match(pairsKind),
                        ),
                        _gameCard(
                          '🃏',
                          'Lật thẻ trí nhớ',
                          'Lật hai thẻ, tìm cặp đi cùng nhau. Càng ít lượt càng giỏi.',
                          _today?.best['flip_cards'],
                          'điểm',
                          _Flip(pairsKind),
                        ),
                        if (grade >= 6 && _formulaSubjects.contains(_subject))
                          _gameCard(
                            '📇',
                            'Thẻ công thức',
                            'Nhớ thử công thức rồi lật thẻ để kiểm tra.',
                            _today?.best['formula_cards'],
                            'thẻ',
                            const _Formulas(),
                          ),
                      ],
                    ),
                    const SizedBox(height: 28),
                    _InterestsPanel(fun: fun),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _game(bool fun, int grade) {
    final p = _playing!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _back,
            icon: const Icon(Icons.arrow_back),
            label: Text('Về trang ${fun ? 'trò chơi' : 'thử thách'}'),
          ),
        ),
        const SizedBox(height: 8),
        if (_end != null)
          GameOver(
            end: _end!,
            fun: fun,
            onBack: _back,
            onAgain: () => setState(() {
              _end = null;
              _round++;
            }),
          )
        else
          KeyedSubtree(
            key: ValueKey(_round),
            child: switch (p) {
              _Speed() => SpeedRound(subject: _subject, onEnd: _onEnd),
              _Boss(:final stage) => BossBattle(subject: _subject, stage: stage, fun: fun, onEnd: _onEnd),
              _Race() => MathRace(grade: grade, onEnd: _onEnd),
              _Match(:final kind) => WordMatch(kind: kind, subject: _subject, grade: grade, onEnd: _onEnd),
              _Flip(:final kind) => FlipCards(kind: kind, subject: _subject, grade: grade, onEnd: _onEnd),
              _Formulas() => FormulaCards(subject: _subject, grade: grade, onEnd: _onEnd),
              _Review() => RoundPlayer(
                start: (api) => api.startReview(),
                title: '🧠 Ôn 5 phút',
                fun: fun,
                onEnd: _onEnd,
              ),
            },
          ),
      ],
    );
  }

  Widget _box({required Widget child, Color color = Colors.white, Color border = C.line}) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: border),
    ),
    child: child,
  );

  Widget _todayPanel(FunToday t, bool fun) {
    const amber = Color(0xFFFDE68A);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _box(
              color: const Color(0xFFFFF7ED),
              border: amber,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Chuỗi ngày học',
                    style: TextStyle(fontWeight: FontWeight.w700, color: C.warn),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '🔥 ${t.streak} ngày',
                    style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFEA580C),
                    ),
                  ),
                  Text(
                    t.streak > 0
                        ? 'Học mỗi ngày một chút để giữ lửa nhé!'
                        : 'Hôm nay học một chút để bắt đầu chuỗi nhé!',
                    style: const TextStyle(color: C.warn, fontSize: 13),
                  ),
                  if (t.exam != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      '📅 ${t.exam!.name}: còn khoảng ${t.exam!.days} ngày (ngày dự kiến)',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: _box(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Nhiệm vụ hôm nay',
                    style: TextStyle(fontWeight: FontWeight.w700, color: C.sub),
                  ),
                  const SizedBox(height: 8),
                  for (final q in t.quests)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Text(q.done ? '✅' : q.emoji, style: const TextStyle(fontSize: 20)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  q.title,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                    color: q.done ? C.ok : C.ink,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                LinearProgressIndicator(
                                  value: q.progress / q.goal,
                                  minHeight: 6,
                                  borderRadius: BorderRadius.circular(9),
                                  backgroundColor: C.violet50,
                                  color: C.violet,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text('${q.progress}/${q.goal}', style: const TextStyle(color: C.sub, fontSize: 12)),
                        ],
                      ),
                    ),
                  const Spacer(),
                  BrandButton(
                    label: t.bonusClaimed
                        ? 'Đã nhận thưởng hôm nay ✓'
                        : 'Nhận ${t.bonusStars} ⭐ khi xong cả 3',
                    onPressed: t.bonusReady && !t.bonusClaimed && !_busy ? () => _claim('quests') : null,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: _box(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    fun ? 'Rương báu tuần này' : 'Thưởng tuần',
                    style: const TextStyle(fontWeight: FontWeight.w700, color: C.sub),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        t.chestClaimed
                            ? '🎁'
                            : t.chestReady
                            ? '🧰'
                            : '🔒',
                        style: const TextStyle(fontSize: 44),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Học đủ ${t.chestNeed} ngày trong tuần để mở rương (${t.chestHave}/${t.chestNeed}).',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final (i, on) in t.chestDays.indexed)
                        Column(
                          children: [
                            CircleAvatar(
                              radius: 13,
                              backgroundColor: on ? const Color(0xFFFBBF24) : const Color(0xFFF1F5F9),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              const ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'][i],
                              style: const TextStyle(fontSize: 11, color: C.sub, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                    ],
                  ),
                  const Spacer(),
                  const SizedBox(height: 10),
                  BrandButton(
                    label: t.chestClaimed ? 'Đã mở rương tuần này ✓' : 'Mở rương: ${t.chestStars} ⭐',
                    onPressed: t.chestReady && !t.chestClaimed && !_busy ? () => _claim('chest') : null,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _islands(FunMap m) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFE0F2FE), Color(0xFFECFEFF)],
      ),
      borderRadius: BorderRadius.circular(24),
    ),
    child: Wrap(
      spacing: 14,
      runSpacing: 14,
      children: [
        for (final s in m.stages)
          Opacity(
            opacity: s.status == 'upcoming' ? 0.7 : 1,
            child: Container(
              width: 215,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: s.status == 'current' ? const Color(0xFFFCD34D) : Colors.white,
                  width: s.status == 'current' ? 4 : 1,
                ),
              ),
              child: Column(
                children: [
                  if (s.status == 'current') const Chip2('Bạn đang ở đây', fg: C.warn, bg: C.warnBg),
                  Text(s.status == 'done' ? '🏁' : s.island, style: const TextStyle(fontSize: 44)),
                  const SizedBox(height: 4),
                  Text(
                    '${s.n}. ${s.name}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                  Text(
                    '⭐ ${s.strong}/${s.total} phần vững',
                    style: const TextStyle(color: C.sub, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: s.bossWon ? C.okBg : const Color(0xFFF43F5E),
                      foregroundColor: s.bossWon ? C.ok : Colors.white,
                    ),
                    onPressed: () => setState(() => _playing = _Boss(s)),
                    child: Text(s.bossWon ? 'Đã hạ ${s.bossEmoji} · đấu lại' : 'Đấu trùm ${s.bossEmoji}'),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  Widget _mastery(FunMap m) => Column(
    children: [
      for (final s in m.stages)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _box(
            child: Row(
              children: [
                SizedBox(
                  width: 32,
                  child: Text(
                    '${s.n}',
                    style: const TextStyle(fontWeight: FontWeight.w800, color: C.sub),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          ),
                          if (s.status == 'current') ...[const SizedBox(width: 8), const Chip2('Đang học')],
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          SizedBox(
                            width: 160,
                            child: LinearProgressIndicator(
                              value: s.percent / 100,
                              minHeight: 8,
                              borderRadius: BorderRadius.circular(9),
                              backgroundColor: C.violet50,
                              color: C.ok,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text('${s.percent}% vững', style: const TextStyle(color: C.sub, fontSize: 12)),
                        ],
                      ),
                    ],
                  ),
                ),
                SoftButton(
                  label: s.bossWon ? 'Đã qua ✓ · làm lại' : 'Thử thách cuối chương',
                  onPressed: () => setState(() => _playing = _Boss(s)),
                ),
              ],
            ),
          ),
        ),
    ],
  );

  Widget _gameCard(String emoji, String title, String text, int? best, String unit, _Playing game) =>
      SizedBox(
        width: 310,
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => setState(() {
              _playing = game;
              _end = null;
              _round++;
            }),
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: C.line),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(emoji, style: const TextStyle(fontSize: 36)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        const SizedBox(height: 4),
                        Text(text, style: const TextStyle(color: C.sub, fontSize: 13)),
                        if (best != null && best > 0) ...[
                          const SizedBox(height: 6),
                          Text(
                            '🏆 Kỷ lục: $best $unit',
                            style: const TextStyle(color: C.warn, fontWeight: FontWeight.w700, fontSize: 12),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _InterestsPanel extends ConsumerStatefulWidget {
  const _InterestsPanel({required this.fun});
  final bool fun;

  @override
  ConsumerState<_InterestsPanel> createState() => _InterestsPanelState();
}

class _InterestsPanelState extends ConsumerState<_InterestsPanel> {
  List<Interest> _all = [];
  List<String> _mine = [];
  int _max = 5;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    ref.read(apiProvider).interests().then((r) {
      if (mounted) {
        setState(() {
          _all = r.all;
          _mine = r.mine;
          _max = r.max;
        });
      }
    }, onError: (_) {});
  }

  Future<void> _toggle(String id) async {
    final next = _mine.contains(id)
        ? [..._mine.where((x) => x != id)]
        : _mine.length < _max
        ? [..._mine, id]
        : _mine;
    setState(() {
      _mine = next;
      _saved = false;
    });
    try {
      final mine = await ref.read(apiProvider).setInterests(next);
      if (mounted) {
        setState(() {
          _mine = mine;
          _saved = true;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_all.isEmpty) return const SizedBox.shrink();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.fun ? 'Bạn thích gì? 💖' : 'Sở thích của bạn',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Học cùng sẽ lấy những thứ bạn thích làm ví dụ và bài toán (chọn tối đa $_max).'
            '${_saved ? '  Đã lưu ✓' : ''}',
            style: const TextStyle(color: C.sub),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final i in _all)
                FilterChip(
                  label: Text('${i.emoji} ${i.name}'),
                  selected: _mine.contains(i.id),
                  onSelected: (_) => _toggle(i.id),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
