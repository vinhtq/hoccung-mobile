import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../api/fun.dart';
import '../api/habits.dart';
import '../state/rewards.dart';
import '../state/session.dart';
import '../theme.dart';
import 'common.dart';
import 'exercise_player.dart';
import 'games.dart';
import 'mascot.dart';

const _bg = {
  'nen_troi': [Color(0xFFE0F2FE), Color(0xFF7DD3FC)],
  'nen_bien': [Color(0xFFCFFAFE), Color(0xFF93C5FD)],
  'nen_rung': [Color(0xFFECFCCB), Color(0xFF6EE7B7)],
  'nen_vu_tru': [Color(0xFF312E81), Color(0xFF6D28D9)],
};

/// The mascot with what the learner bought in the shop (emoji around the animated character).
class DressedMascot extends StatelessWidget {
  const DressedMascot({super.key, required this.wear, this.mood = Mood.idle, this.size = 120});
  final Wear wear;
  final Mood mood;
  final double size;

  @override
  Widget build(BuildContext context) {
    final bg = _bg[wear['bg']?.id];
    Widget em(String slot, double f) =>
        Text(wear[slot]!.emoji, style: TextStyle(fontSize: size * f, height: 1));
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (bg != null)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: bg,
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
            ),
          Mascot(mood: mood, size: size, tappable: false),
          if (wear['hat'] != null)
            Positioned(
              top: -size * 0.12,
              left: 0,
              right: 0,
              child: Center(child: em('hat', 0.3)),
            ),
          if (wear['glasses'] != null)
            Positioned(
              top: size * 0.3,
              left: 0,
              right: 0,
              child: Center(child: em('glasses', 0.22)),
            ),
          if (wear['thing'] != null)
            Positioned(top: size * 0.05, right: -size * 0.12, child: em('thing', 0.26)),
          if (wear['pet'] != null) Positioned(bottom: 0, right: -size * 0.15, child: em('pet', 0.3)),
        ],
      ),
    );
  }
}

GameEnd _endOf(RunResult r, bool fun) {
  switch (r.kind) {
    case 'review':
      final ok = r.hits * 2 >= r.total;
      return r.reward != null
          ? (
              title: fun ? 'Ôn xong rồi! 🧠✨' : 'Đã ôn xong hôm nay',
              detail: 'Đúng ${r.hits}/${r.total} câu. +${r.reward!.added} ⭐ — ôn đều đặn giúp nhớ lâu hơn.',
              win: true,
            )
          : (
              title: 'Đã ôn xong',
              detail: 'Đúng ${r.hits}/${r.total} câu.${ok ? '' : ' Ngày mai mình ôn lại nhé!'}',
              win: ok,
            );
    case 'mistakes':
      return r.fixed.isNotEmpty
          ? (
              title: fun ? 'Xoá được lỗi sai rồi! 📒✨' : 'Đã sửa được lỗi sai',
              detail: 'Đã xoá khỏi sổ tay: ${r.fixed.join(', ')}.',
              win: true,
            )
          : (
              title: 'Đã làm lại',
              detail: 'Đúng ${r.hits}/${r.total} câu. Đúng 2 lần liên tiếp là xoá được lỗi khỏi sổ tay.',
              win: r.hits == r.total,
            );
    case 'mock':
      return (
        title: 'Điểm: ${_mark(r.mark)} / 10',
        detail:
            'Đúng ${r.right}/${r.total} câu (tính câu đúng ngay lần đầu, trong giờ). '
            'Cao nhất: ${_mark(r.bestMark)}.${r.reward != null ? ' +${r.reward!.added} ⭐' : ''}',
        win: true,
      );
    default:
      return (title: 'Xong', detail: '', win: true);
  }
}

String _mark(double m) => (m == m.roundToDouble() ? m.toInt().toString() : m.toString()).replaceAll('.', ',');

/// A round of practice items (Ôn 5 phút, Sổ tay lỗi sai, Đề thi thử), finished on the server. A mock
/// test has a clock and lets the learner skip.
class RoundPlayer extends ConsumerStatefulWidget {
  const RoundPlayer({
    super.key,
    required this.start,
    required this.title,
    required this.fun,
    required this.onEnd,
  });
  final Future<RoundRun> Function(ApiClient api) start;
  final String title;
  final bool fun;
  final void Function(GameEnd) onEnd;

  @override
  ConsumerState<RoundPlayer> createState() => _RoundPlayerState();
}

class _RoundPlayerState extends ConsumerState<RoundPlayer> {
  RoundRun? _run;
  int _at = 0;
  int _right = 0;
  int _left = 0;
  String? _error;
  bool _finished = false;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    widget.start(ref.read(apiProvider)).then((r) {
      if (!mounted) return;
      setState(() {
        _run = r;
        _left = (r.minutes ?? 0) * 60;
      });
      if (r.minutes != null) {
        final started = DateTime.now();
        _clock = Timer.periodic(const Duration(milliseconds: 500), (_) {
          final l = r.minutes! * 60 - DateTime.now().difference(started).inSeconds;
          if (mounted) setState(() => _left = l < 0 ? 0 : l);
          if (l <= 0) _finish();
        });
      }
    }, onError: (Object e) => mounted ? setState(() => _error = errorText(e)) : null);
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_run == null || _finished) return;
    _finished = true;
    _clock?.cancel();
    try {
      final r = await ref.read(apiProvider).finishRun(_run!.run);
      Rewards.show(r.reward);
      widget.onEnd(_endOf(r, widget.fun));
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return Notice(_error!);
    final run = _run;
    if (run == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(
          child: Text('Đang chuẩn bị câu hỏi…', style: TextStyle(color: C.sub)),
        ),
      );
    }
    final item = run.items[_at];
    final last = _at + 1 >= run.items.length;
    final timed = run.minutes != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                    ),
                  ),
                  Text(
                    timed ? '⏱ ${_left ~/ 60}:${(_left % 60).toString().padLeft(2, '0')}' : '✅ $_right',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: timed ? 20 : 14,
                      color: timed && _left < 300 ? C.bad : C.violet,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: _at / run.items.length,
                  minHeight: 8,
                  backgroundColor: C.violet50,
                  color: C.violet,
                ),
              ),
              if (run.note != null) ...[
                const SizedBox(height: 8),
                Text(run.note!, style: const TextStyle(color: C.sub, fontSize: 12)),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        ExercisePlayer(
          key: ValueKey(item.id),
          item: item,
          onAnswered: (r) {
            if (r.correct) setState(() => _right++);
          },
          onNext: () => last ? _finish() : setState(() => _at++),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (timed && !last)
              TextButton(onPressed: () => setState(() => _at++), child: const Text('Bỏ qua câu này')),
            TextButton(onPressed: _finish, child: Text(timed ? 'Nộp bài' : 'Kết thúc')),
          ],
        ),
      ],
    );
  }
}

/// The parent's goal ("Đủ 150 ⭐ → đi công viên") as a progress bar.
class GoalBar extends StatelessWidget {
  const GoalBar({super.key, required this.goal, required this.fun});
  final Goal goal;
  final bool fun;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      gradient: const LinearGradient(colors: [Color(0xFFFFFBEB), Color(0xFFFFF1F2)]),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: const Color(0xFFFDE68A)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(goal.done ? '🎉' : '🎯', style: const TextStyle(fontSize: 30)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'MỤC TIÊU CỦA BỐ MẸ',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: C.warn),
                  ),
                  Text(goal.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                ],
              ),
            ),
            Text(
              '${goal.have}/${goal.target} ⭐',
              style: const TextStyle(fontWeight: FontWeight.w800, color: C.warn),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: goal.have / goal.target,
            minHeight: 12,
            backgroundColor: Colors.white,
            color: const Color(0xFFFBBF24),
          ),
        ),
        if (goal.done) ...[
          const SizedBox(height: 8),
          Text(
            fun ? 'Bạn làm được rồi! Bố mẹ đã nhận được thông báo 🎁' : 'Đã đạt mục tiêu, bố mẹ đã được báo.',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ],
    ),
  );
}

/// The cards at the top of the games screen: review, the mistake notebook, the shop, the exam plan.
class HabitCards extends StatelessWidget {
  const HabitCards({super.key, required this.today, required this.onReview});
  final FunToday today;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final rv = today.review;
    Widget card({required Widget child, VoidCallback? onTap, Color? color}) => SizedBox(
      width: 250,
      child: Material(
        color: color ?? Colors.white,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: C.line),
            ),
            child: child,
          ),
        ),
      ),
    );
    const h = TextStyle(fontWeight: FontWeight.w800, fontSize: 16);
    const sub = TextStyle(color: C.sub, fontSize: 13);
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        if (rv != null)
          card(
            color: C.violet50,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('🧠', style: TextStyle(fontSize: 28)),
                const Text('Ôn 5 phút', style: h),
                Text(
                  rv.doneToday
                      ? 'Hôm nay đã ôn xong, giỏi lắm! Ngày mai ôn tiếp nhé.'
                      : rv.due > 0
                      ? '${rv.due} chủ đề đến lúc ôn lại để nhớ lâu hơn.'
                      : rv.canStart
                      ? 'Hôm nay chưa có gì đến hạn, ôn thêm những bài lâu chưa gặp nhé.'
                      : 'Luyện vài bài trước, rồi Học cùng nhắc bạn ôn đúng lúc.',
                  style: sub,
                ),
                if (rv.canStart) ...[
                  const SizedBox(height: 10),
                  BrandButton(
                    label: rv.doneToday ? 'Ôn thêm' : 'Ôn ngay (+${rv.stars} ⭐)',
                    onPressed: onReview,
                  ),
                ],
              ],
            ),
          ),
        card(
          onTap: () => context.go('/so-tay'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('📒', style: TextStyle(fontSize: 28)),
              const Text('Sổ tay lỗi sai', style: h),
              Text(
                today.mistakesOpen > 0
                    ? '${today.mistakesOpen} chủ đề cần sửa'
                          '${today.mistakesReady > 0 ? ', ${today.mistakesReady} chủ đề làm lại được ngay' : ''}.'
                    : 'Chưa có lỗi nào. Câu sai sẽ vào đây để làm lại sau.',
                style: sub,
              ),
              const SizedBox(height: 8),
              const Text(
                'Mở sổ tay →',
                style: TextStyle(color: C.violet, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        card(
          onTap: () => context.go('/cua-hang'),
          child: Row(
            children: [
              DressedMascot(wear: today.wear, size: 64),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Cửa hàng sao', style: h),
                    Text('Có ${today.balance} ⭐ để mua đồ cho Học cùng.', style: sub),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (today.examPlan)
          card(
            onTap: () => context.go('/on-thi'),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('🗓️', style: TextStyle(fontSize: 28)),
                Text('Lộ trình ôn thi', style: h),
                Text('Kế hoạch từng tuần đến ngày thi và đề thi thử có bấm giờ.', style: sub),
                SizedBox(height: 8),
                Text(
                  'Xem lộ trình →',
                  style: TextStyle(color: C.violet, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
