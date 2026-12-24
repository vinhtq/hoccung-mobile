import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../api/fun.dart';
import '../api/models.dart';
import '../state/rewards.dart';
import '../state/session.dart';
import '../theme.dart';
import 'common.dart';
import 'exercise_player.dart';
import 'mascot.dart';
import 'rich_text.dart';

/// What a finished game shows: a title, a line, and whether it was a win (the character cheers).
typedef GameEnd = ({String title, String detail, bool win});

final _rng = math.Random();

class _Timer extends StatelessWidget {
  const _Timer(this.left, this.total);
  final int left;
  final int total;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Text(
        '⏱ ${left}s',
        style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: left <= 10 ? C.bad : C.violet),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : left / total,
            minHeight: 10,
            backgroundColor: C.violet50,
            color: C.violet,
          ),
        ),
      ),
    ],
  );
}

/// Counts down from [seconds] and calls [onEnd] once at 0.
mixin _Countdown<T extends StatefulWidget> on State<T> {
  Timer? _tick;
  int left = 60;

  void startCountdown(int seconds, VoidCallback onEnd) {
    left = seconds;
    final started = DateTime.now();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (t) {
      final l = math.max(0, seconds - DateTime.now().difference(started).inSeconds);
      if (mounted) setState(() => left = l);
      if (l == 0) {
        t.cancel();
        onEnd();
      }
    });
  }

  void stopCountdown() => _tick?.cancel();

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }
}

// ---------------------------------------------------------------- Giải nhanh 60 giây

class SpeedRound extends ConsumerStatefulWidget {
  const SpeedRound({super.key, required this.subject, required this.onEnd});
  final Subject subject;
  final void Function(GameEnd) onEnd;

  @override
  ConsumerState<SpeedRound> createState() => _SpeedRoundState();
}

class _SpeedRoundState extends ConsumerState<SpeedRound> with _Countdown {
  GameRun? _run;
  int _at = 0;
  int _right = 0;
  String? _error;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    ref.read(apiProvider).startSpeed(widget.subject).then((r) {
      if (!mounted) return;
      setState(() => _run = r);
      startCountdown(r.seconds, _finish);
    }, onError: (Object e) => mounted ? setState(() => _error = errorText(e)) : null);
  }

  Future<void> _finish() async {
    if (_run == null || _finished) return;
    _finished = true;
    stopCountdown();
    try {
      final r = await ref.read(apiProvider).finishRun(_run!.run);
      Rewards.show(r.reward);
      widget.onEnd((
        title: r.newBest && r.score > 0 ? 'Kỷ lục mới: ${r.score} câu! 🏆' : 'Bạn làm đúng ${r.score} câu',
        detail: 'Kỷ lục của bạn: ${r.best} câu trong 60 giây.',
        win: r.newBest,
      ));
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return Notice(_error!);
    final run = _run;
    if (run == null) return const _Loading('Đang chuẩn bị câu hỏi…');
    final item = _at < run.items.length ? run.items[_at] : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Timer(left, run.seconds),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Câu ${_at + 1}/${run.items.length}',
              style: const TextStyle(color: C.sub, fontWeight: FontWeight.w700),
            ),
            Text(
              '✓ $_right',
              style: const TextStyle(color: C.ok, fontWeight: FontWeight.w800),
            ),
            Text(
              'Kỷ lục: ${run.best}',
              style: const TextStyle(color: C.sub, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (item != null)
          ExercisePlayer(
            key: ValueKey(item.id),
            item: item,
            onAnswered: (r) {
              if (r.correct && r.tries == 1) setState(() => _right++);
              // One try per question: on to the next one at once.
              Future.delayed(Duration(milliseconds: r.correct ? 350 : 900), () {
                if (!mounted || _finished) return;
                if (_at + 1 < run.items.length) {
                  setState(() => _at++);
                } else {
                  _finish();
                }
              });
            },
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Đấu trùm cuối chặng

class BossBattle extends ConsumerStatefulWidget {
  const BossBattle({
    super.key,
    required this.subject,
    required this.stage,
    required this.fun,
    required this.onEnd,
  });
  final Subject subject;
  final Stage stage;
  final bool fun;
  final void Function(GameEnd) onEnd;

  @override
  ConsumerState<BossBattle> createState() => _BossBattleState();
}

class _BossBattleState extends ConsumerState<BossBattle> {
  GameRun? _run;
  int _at = 0;
  int _hits = 0;
  int _lives = 3;
  int _shake = 0;
  String? _error;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    ref.read(apiProvider).startBoss(widget.subject, widget.stage.code).then((r) {
      if (mounted) {
        setState(() {
          _run = r;
          _lives = r.lives;
        });
      }
    }, onError: (Object e) => mounted ? setState(() => _error = errorText(e)) : null);
  }

  Future<void> _finish(bool lost) async {
    if (_run == null || _finished) return;
    _finished = true;
    final s = widget.stage;
    try {
      final r = await ref.read(apiProvider).finishRun(_run!.run);
      Rewards.show(r.reward);
      widget.onEnd(
        r.won
            ? (
                title: widget.fun
                    ? 'Bạn đã hạ ${s.bossName}! ${s.bossEmoji}💥'
                    : 'Hoàn thành thử thách cuối chương',
                detail: 'Chặng «${s.name}» đã chinh phục.${r.reward != null ? ' +${r.reward!.added} ⭐' : ''}',
                win: true,
              )
            : (
                title: lost
                    ? (widget.fun ? '${s.bossName} còn ${r.hp - r.hits} máu' : 'Chưa qua thử thách')
                    : 'Dừng giữa chừng',
                detail: 'Ôn lại các phần còn yếu rồi thử lại nhé, bạn sắp làm được rồi!',
                win: false,
              ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return Notice(_error!);
    final run = _run;
    final s = widget.stage;
    if (run == null) return _Loading(widget.fun ? 'Trùm đang xuất hiện…' : 'Đang chuẩn bị…');
    final hp = run.hp - _hits;
    final item = run.items[_at];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFFFF1F2), Color(0xFFF5F3FF)]),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: C.line),
          ),
          child: Row(
            children: [
              TweenAnimationBuilder<double>(
                key: ValueKey(_shake),
                tween: Tween(begin: _shake == 0 ? 0 : 1, end: 0),
                duration: const Duration(milliseconds: 450),
                builder: (_, v, child) =>
                    Transform.translate(offset: Offset(math.sin(v * math.pi * 6) * 10, 0), child: child),
                child: Text(widget.fun ? s.bossEmoji : '🎯', style: const TextStyle(fontSize: 56)),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.fun ? s.bossName : 'Thử thách: ${s.name}',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        for (var i = 0; i < run.hp; i++)
                          Container(
                            width: 32,
                            height: 12,
                            margin: const EdgeInsets.only(right: 4),
                            decoration: BoxDecoration(
                              color: i < hp ? const Color(0xFFF43F5E) : const Color(0xFFE2E8F0),
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Text(
                '❤️' * _lives + '🤍' * math.max(0, run.lives - _lives),
                style: const TextStyle(fontSize: 20),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ExercisePlayer(
          key: ValueKey(item.id),
          item: item,
          onAnswered: (r) {
            if (r.correct) {
              Rewards.ding();
              setState(() {
                _shake++;
                _hits++;
              });
              if (_hits >= run.hp) Future.delayed(const Duration(milliseconds: 900), () => _finish(false));
            } else {
              setState(() => _lives--);
              if (_lives <= 0) Future.delayed(const Duration(milliseconds: 900), () => _finish(true));
            }
          },
          onNext: () {
            if (_hits >= run.hp) {
              _finish(false);
            } else if (_at + 1 < run.items.length) {
              setState(() => _at++);
            }
          },
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Đua tính nhẩm (on the device)

typedef Sum = ({String text, int answer});

Sum makeSum(int grade) {
  int r(int a, int b) => a + _rng.nextInt(b - a + 1);
  final kind = r(0, 3);
  if (grade <= 1) {
    final a = r(1, 10), b = r(1, 10);
    return kind.isOdd ? (text: '${a + b} − $b', answer: a) : (text: '$a + $b', answer: a + b);
  }
  if (grade == 2) {
    if (kind == 3) {
      final x = r(2, 5), y = r(1, 10);
      return (text: '$x × $y', answer: x * y);
    }
    final a = r(10, 60), b = r(2, 39);
    return kind.isOdd ? (text: '${a + b} − $b', answer: a) : (text: '$a + $b', answer: a + b);
  }
  if (grade <= 5) {
    final x = r(2, 9), y = r(2, 10);
    if (kind == 0) return (text: '$x × $y', answer: x * y);
    if (kind == 1) return (text: '${x * y} : $x', answer: y);
    final a = r(100, 900), b = r(10, 99);
    return kind == 2 ? (text: '$a + $b', answer: a + b) : (text: '$a − $b', answer: a - b);
  }
  final a = r(-20, 20), b = r(-20, 20);
  String p(int v) => v < 0 ? '($v)' : '$v';
  if (kind == 0) return (text: '$a + ${p(b)}', answer: a + b);
  if (kind == 1) return (text: '$a − ${p(b)}', answer: a - b);
  final n = r(2, 15);
  if (kind == 2) return (text: '$n²', answer: n * n);
  final x = r(2, 12), y = r(-9, 9);
  return (text: '$x × ${p(y)}', answer: x * y);
}

class MathRace extends ConsumerStatefulWidget {
  const MathRace({super.key, required this.grade, required this.onEnd});
  final int grade;
  final void Function(GameEnd) onEnd;

  @override
  ConsumerState<MathRace> createState() => _MathRaceState();
}

class _MathRaceState extends ConsumerState<MathRace> with _Countdown {
  late Sum _q = makeSum(widget.grade);
  String _value = '';
  int _score = 0;
  bool? _flash;

  @override
  void initState() {
    super.initState();
    startCountdown(60, _finish);
  }

  Future<void> _finish() async {
    try {
      final r = await ref.read(apiProvider).played('math_race', _score);
      Rewards.show(r.reward);
      widget.onEnd((
        title: r.newBest ? 'Kỷ lục mới: $_score phép tính! 🏆' : 'Bạn tính đúng $_score phép',
        detail: 'Kỷ lục: ${r.best} phép trong 60 giây.',
        win: r.newBest,
      ));
    } catch (e) {
      widget.onEnd((title: 'Bạn tính đúng $_score phép', detail: errorText(e), win: true));
    }
  }

  void _check() {
    if (_value.isEmpty || _value == '-') return;
    final ok = int.tryParse(_value) == _q.answer;
    setState(() {
      _flash = ok;
      if (ok) _score++;
      _value = '';
      _q = makeSum(widget.grade);
    });
    Future.delayed(const Duration(milliseconds: 300), () => mounted ? setState(() => _flash = null) : null);
  }

  void _key(String k) => setState(() {
    if (k == '⌫') {
      if (_value.isNotEmpty) _value = _value.substring(0, _value.length - 1);
    } else if (k == '±') {
      _value = _value.startsWith('-') ? _value.substring(1) : '-$_value';
    } else if (_value.replaceAll('-', '').length < 5) {
      _value += k;
    }
  });

  @override
  Widget build(BuildContext context) {
    const keys = ['7', '8', '9', '4', '5', '6', '1', '2', '3', '±', '0', '⌫'];
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Timer(left, 60),
            const SizedBox(height: 8),
            Text(
              '✓ $_score',
              textAlign: TextAlign.center,
              style: const TextStyle(color: C.ok, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(vertical: 28),
              decoration: BoxDecoration(
                color: _flash == null ? Colors.white : (_flash! ? C.okBg : C.badBg),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: _flash == null ? C.line : (_flash! ? C.ok : C.bad), width: 2),
              ),
              child: Column(
                children: [
                  Text('${_q.text} = ?', style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Text(
                    _value.isEmpty ? ' ' : _value,
                    style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700, color: C.violet),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.2,
              children: [
                for (final k in keys)
                  Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _key(k),
                      child: Center(
                        child: Text(k, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            BrandButton(label: 'OK', large: true, onPressed: _check),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- pairs: word match, flip cards

/// words (English), formulas (lớp 6+) or sums made on the device.
Future<List<CardPair>> loadPairs(ApiClient api, String kind, Subject subject, int grade, int n) async {
  if (kind != 'sums') return api.cards(kind, subject: subject, n: n);
  final seen = <int>{};
  final out = <CardPair>[];
  while (out.length < n) {
    final s = makeSum(grade);
    if (seen.add(s.answer)) out.add(CardPair(s.text, '${s.answer}'));
  }
  return out;
}

Widget _cardText(String text, {double size = 16, bool bold = true}) => text.contains(r'$')
    ? RichMath(text, fontSize: size, bold: bold)
    : Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: size, fontWeight: bold ? FontWeight.w700 : FontWeight.w600),
      );

class WordMatch extends ConsumerStatefulWidget {
  const WordMatch({
    super.key,
    required this.kind,
    required this.subject,
    required this.grade,
    required this.onEnd,
  });
  final String kind;
  final Subject subject;
  final int grade;
  final void Function(GameEnd) onEnd;

  @override
  ConsumerState<WordMatch> createState() => _WordMatchState();
}

class _WordMatchState extends ConsumerState<WordMatch> {
  List<CardPair>? _pairs;
  List<int> _right = [];
  int? _left;
  int? _wrong;
  final _matched = <int>{};
  int _misses = 0;
  String? _error;
  final _clock = Stopwatch()..start();

  @override
  void initState() {
    super.initState();
    loadPairs(ref.read(apiProvider), widget.kind, widget.subject, widget.grade, 6).then((p) {
      if (mounted) {
        setState(() {
          _pairs = p;
          _right = List.generate(p.length, (i) => i)..shuffle(_rng);
        });
      }
    }, onError: (Object e) => mounted ? setState(() => _error = errorText(e)) : null);
  }

  Future<void> _done() async {
    final seconds = _clock.elapsed.inSeconds;
    final score = math.max(1, _pairs!.length * 10 - _misses * 3 - seconds ~/ 5);
    try {
      final r = await ref.read(apiProvider).played('word_match', score);
      Rewards.show(r.reward);
      widget.onEnd((
        title: _misses == 0 ? 'Hoàn hảo, không sai cặp nào! 🎉' : 'Xong! Bạn ghép sai $_misses lần',
        detail: '$seconds giây · $score điểm${r.newBest ? ' · kỷ lục mới 🏆' : ' · kỷ lục ${r.best}'}',
        win: r.newBest,
      ));
    } catch (_) {
      widget.onEnd((title: 'Xong!', detail: '$seconds giây', win: true));
    }
  }

  Widget _tile(String text, {required Color bg, required Color border, VoidCallback? onTap}) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: bg,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border, width: 2),
          ),
          alignment: Alignment.centerLeft,
          child: _cardText(text),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_error != null) return Notice(_error!);
    final pairs = _pairs;
    if (pairs == null) return const _Loading('Đang chuẩn bị…');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            children: [
              for (var i = 0; i < pairs.length; i++)
                _tile(
                  pairs[i].front,
                  bg: _matched.contains(i) ? C.okBg : (_left == i ? C.violet50 : Colors.white),
                  border: _matched.contains(i) ? C.ok : (_left == i ? C.violet : C.line),
                  onTap: _matched.contains(i) ? null : () => setState(() => _left = i),
                ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            children: [
              for (final i in _right)
                _tile(
                  pairs[i].back,
                  bg: _matched.contains(i) ? C.okBg : (_wrong == i ? C.badBg : Colors.white),
                  border: _matched.contains(i) ? C.ok : (_wrong == i ? C.bad : C.line),
                  onTap: _matched.contains(i) || _left == null
                      ? null
                      : () {
                          if (_left == i) {
                            Rewards.ding();
                            setState(() => _matched.add(i));
                            if (_matched.length == pairs.length) _done();
                          } else {
                            setState(() {
                              _wrong = i;
                              _misses++;
                            });
                            Future.delayed(
                              const Duration(milliseconds: 450),
                              () => mounted ? setState(() => _wrong = null) : null,
                            );
                          }
                          setState(() => _left = null);
                        },
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class FlipCards extends ConsumerStatefulWidget {
  const FlipCards({
    super.key,
    required this.kind,
    required this.subject,
    required this.grade,
    required this.onEnd,
  });
  final String kind;
  final Subject subject;
  final int grade;
  final void Function(GameEnd) onEnd;

  @override
  ConsumerState<FlipCards> createState() => _FlipCardsState();
}

class _FlipCardsState extends ConsumerState<FlipCards> {
  List<({int pair, String text})>? _deck;
  final _open = <int>[];
  final _kept = <int>{};
  int _turns = 0;
  int _pairs = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    loadPairs(ref.read(apiProvider), widget.kind, widget.subject, widget.grade, 6).then((p) {
      if (!mounted) return;
      setState(() {
        _pairs = p.length;
        _deck = [
          for (final (i, c) in p.indexed) ...[(pair: i, text: c.front), (pair: i, text: c.back)],
        ]..shuffle(_rng);
      });
    }, onError: (Object e) => mounted ? setState(() => _error = errorText(e)) : null);
  }

  Future<void> _done() async {
    final score = math.max(1, 100 - (_turns - _pairs) * 5);
    try {
      final r = await ref.read(apiProvider).played('flip_cards', score);
      Rewards.show(r.reward);
      widget.onEnd((
        title: 'Lật hết sau $_turns lượt! 🃏',
        detail: '$score điểm${r.newBest ? ' · kỷ lục mới 🏆' : ' · kỷ lục ${r.best}'}',
        win: r.newBest,
      ));
    } catch (_) {
      widget.onEnd((title: 'Lật hết sau $_turns lượt!', detail: '', win: true));
    }
  }

  void _tap(int i) {
    final deck = _deck!;
    if (_open.length == 2 || _open.contains(i) || _kept.contains(deck[i].pair)) return;
    setState(() => _open.add(i));
    if (_open.length < 2) return;
    _turns++;
    final [a, b] = _open;
    if (deck[a].pair == deck[b].pair) {
      Rewards.ding();
      setState(() {
        _kept.add(deck[a].pair);
        _open.clear();
      });
      if (_kept.length == _pairs) _done();
    } else {
      Future.delayed(const Duration(milliseconds: 900), () => mounted ? setState(_open.clear) : null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return Notice(_error!);
    final deck = _deck;
    if (deck == null) return const _Loading('Đang xáo bài…');
    return Column(
      children: [
        Text(
          'Lượt: $_turns',
          style: const TextStyle(color: C.sub, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.3,
          children: [
            for (final (i, c) in deck.indexed)
              GestureDetector(
                onTap: () => _tap(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.all(8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: _open.contains(i) || _kept.contains(c.pair) ? null : C.brand,
                    color: _kept.contains(c.pair) ? C.okBg : Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: _kept.contains(c.pair)
                          ? C.ok
                          : (_open.contains(i) ? C.violet : Colors.transparent),
                      width: 2,
                    ),
                  ),
                  child: _open.contains(i) || _kept.contains(c.pair)
                      ? _cardText(c.text, size: 15)
                      : const Text(
                          '?',
                          style: TextStyle(fontSize: 34, color: Colors.white, fontWeight: FontWeight.w800),
                        ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Formula flashcards (lớp 6+): the name, tap to see the formula, then "Nhớ rồi" or "Chưa nhớ".
class FormulaCards extends ConsumerStatefulWidget {
  const FormulaCards({super.key, required this.subject, required this.grade, required this.onEnd});
  final Subject subject;
  final int grade;
  final void Function(GameEnd) onEnd;

  @override
  ConsumerState<FormulaCards> createState() => _FormulaCardsState();
}

class _FormulaCardsState extends ConsumerState<FormulaCards> {
  List<CardPair>? _cards;
  int _at = 0;
  bool _shown = false;
  int _known = 0;
  final _again = <CardPair>[];
  String? _error;

  @override
  void initState() {
    super.initState();
    loadPairs(ref.read(apiProvider), 'formulas', widget.subject, widget.grade, 10).then(
      (p) => mounted ? setState(() => _cards = p) : null,
      onError: (Object e) => mounted ? setState(() => _error = errorText(e)) : null,
    );
  }

  Future<void> _next(bool knew) async {
    final cards = _cards!;
    setState(() {
      if (knew) {
        _known++;
      } else {
        _again.add(cards[_at]);
      }
      _shown = false;
    });
    if (_at + 1 < cards.length) {
      setState(() => _at++);
      return;
    }
    try {
      final r = await ref.read(apiProvider).played('formula_cards', _known);
      Rewards.show(r.reward);
    } catch (_) {}
    widget.onEnd((
      title: 'Bạn nhớ $_known/${cards.length} công thức',
      detail: _again.isEmpty
          ? 'Nhớ hết rồi, giỏi quá!'
          : 'Ôn lại: ${_again.map((c) => c.front.replaceAll(r'$', '')).join('; ')}',
      win: _again.isEmpty,
    ));
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return Notice(_error!);
    final cards = _cards;
    if (cards == null) return const _Loading('Đang chuẩn bị…');
    final c = cards[_at];
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          children: [
            Text(
              'Thẻ ${_at + 1}/${cards.length} · lớp ${c.grade ?? ''}',
              style: const TextStyle(color: C.sub, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () => setState(() => _shown = true),
              child: Container(
                constraints: const BoxConstraints(minHeight: 220),
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: C.line),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _cardText(c.front, size: 20),
                    const SizedBox(height: 20),
                    if (_shown)
                      _cardText(c.back, size: 22, bold: false)
                    else
                      const Text('Nhớ thử công thức rồi chạm để xem', style: TextStyle(color: C.sub)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_shown)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SoftButton(label: 'Chưa nhớ', onPressed: () => _next(false)),
                  const SizedBox(width: 12),
                  BrandButton(label: 'Nhớ rồi ✓', onPressed: () => _next(true)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// The end of any game: the result, the character cheering, and "Chơi lại".
class GameOver extends StatelessWidget {
  const GameOver({
    super.key,
    required this.end,
    required this.fun,
    required this.onAgain,
    required this.onBack,
  });
  final GameEnd end;
  final bool fun;
  final VoidCallback onAgain;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Center(
    child: AppCard(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (fun) Mascot(mood: end.win ? Mood.vuiMung : Mood.dongVien, size: 120),
            Text(
              end.title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              end.detail,
              textAlign: TextAlign.center,
              style: const TextStyle(color: C.sub),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 12,
              children: [
                SoftButton(label: 'Về trang trò chơi', onPressed: onBack),
                BrandButton(label: 'Chơi lại', onPressed: onAgain),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _Loading extends StatelessWidget {
  const _Loading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(color: C.sub),
    ),
  );
}

/// The learner's grade for games made on the device.
int learnerGrade(WidgetRef ref, int fallback) => ref.read(sessionProvider).learner?.grade ?? fallback;
