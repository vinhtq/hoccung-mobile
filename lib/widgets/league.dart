import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/fun.dart';
import '../state/session.dart';
import '../theme.dart';
import 'common.dart';
import 'mascot.dart';

String _left(DateTime close) {
  final d = close.difference(DateTime.now());
  if (d.isNegative) return 'đã chốt';
  return d.inHours >= 24
      ? 'còn ${d.inDays} ngày ${d.inHours % 24} giờ'
      : 'còn ${d.inHours} giờ ${d.inMinutes % 60} phút';
}

/// Giải đấu tuần on the games page: the group of the same grade (nicknames only), the learner's place,
/// and last week's result once. Lớp 1–5 see the board; from lớp 6 the place and top %, board folded.
class LeaguePanel extends ConsumerStatefulWidget {
  const LeaguePanel({super.key});

  @override
  ConsumerState<LeaguePanel> createState() => _LeaguePanelState();
}

class _LeaguePanelState extends ConsumerState<LeaguePanel> {
  League? _league;
  bool _open = false;

  @override
  void initState() {
    super.initState();
    ref.read(apiProvider).league().then((l) {
      if (!mounted) return;
      setState(() => _league = l);
      if (l.last != null) WidgetsBinding.instance.addPostFrameCallback((_) => _showLast(l));
    }, onError: (_) {});
  }

  Future<void> _showLast(League l) async {
    final r = l.last!;
    final up = r.after.n > r.before.n;
    final down = r.after.n < r.before.n;
    final beat = r.self && r.stars > 1;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (l.fun)
              Mascot(mood: (!r.self && r.rank <= 3) || up || beat ? Mood.vuiMung : Mood.dongVien, size: 110),
            const Text(
              'KẾT QUẢ TUẦN TRƯỚC',
              style: TextStyle(color: C.violet, fontWeight: FontWeight.w800, fontSize: 13),
            ),
            const SizedBox(height: 8),
            if (r.self) ...[
              Text('${r.points} điểm', style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w800)),
              Text(
                beat
                    ? 'Bạn đã vượt điểm của chính mình tuần trước! 🎉'
                    : 'Tuần này thử vượt điểm tuần trước nhé!',
                textAlign: TextAlign.center,
                style: const TextStyle(color: C.sub),
              ),
            ] else ...[
              Text(
                r.rank <= 3 ? ['🥇', '🥈', '🥉'][r.rank - 1] : '#${r.rank}',
                style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800),
              ),
              Text('${r.points} điểm · ${r.size} bạn', style: const TextStyle(color: C.sub)),
            ],
            const SizedBox(height: 8),
            Text(
              up
                  ? 'Lên hạng ${r.after.emoji} ${r.after.name}!'
                  : down
                  ? 'Tuần này học thêm một chút để lên lại hạng ${r.before.emoji} ${r.before.name} nhé!'
                  : 'Giữ hạng ${r.after.emoji} ${r.after.name}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (r.stars > 0)
              Text(
                '+${r.stars} ⭐',
                style: const TextStyle(color: C.warn, fontWeight: FontWeight.w800),
              ),
          ],
        ),
        actions: [BrandButton(label: 'Tuần mới, cố lên!', onPressed: () => Navigator.pop(ctx))],
      ),
    );
    ref.read(apiProvider).leagueSeen(r.week).ignore();
  }

  @override
  Widget build(BuildContext context) {
    final l = _league;
    if (l == null) return const SizedBox.shrink();
    if (!l.on) {
      return AppCard(
        child: Row(
          children: [
            const Text('🏆', style: TextStyle(fontSize: 36)),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                'Giải đấu tuần: thi điểm luyện tập với các bạn lớp ${l.grade} (chỉ hiện biệt danh). '
                'Nhờ bố mẹ bật trong hồ sơ của bạn để tham gia nhé!',
                style: const TextStyle(color: C.sub),
              ),
            ),
          ],
        ),
      );
    }
    final tier = l.myTier;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [C.violet50, Color(0xFFFFFBEB)]),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: C.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text('🏆', style: TextStyle(fontSize: 36)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Giải đấu tuần · Bảng ${l.bracket ?? 'lớp ${l.grade}'}',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                    ),
                    Text(
                      'Bạn là ${l.myName} · hạng ${tier?.emoji ?? ''} ${tier?.name ?? ''} · ${_left(l.closesAt)}',
                      style: const TextStyle(color: C.sub, fontSize: 13),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '#${l.myRank}',
                    style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: C.violet),
                  ),
                  Text(
                    l.small
                        ? '${l.myPoints} điểm · tuần trước ${l.lastWeekPoints}'
                        : '${l.myPoints} điểm · top ${l.topPercent}% của ${l.size} bạn',
                    style: const TextStyle(color: C.sub, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ],
          ),
          if (l.small) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                '🙂 Bảng tuần này còn ít bạn: hãy vượt điểm của chính mình tuần trước (${l.lastWeekPoints} điểm) '
                'để được +${l.beatStars} ⭐ và lên hạng. Các bạn 🤖 là bạn ảo cùng chạy cho vui, không nhận sao.',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'Mỗi câu đúng ngay lần đầu được điểm, câu khó nhiều điểm hơn, tối đa ${l.dailyCap} điểm một ngày. '
            'Chốt lúc ${l.closeHour} giờ tối Chủ nhật. '
            '${l.small ? 'Từ ${l.minReal} bạn thật trở lên, top 3 được ${l.prizes.join(', ')} ⭐.' : 'Top 3 được ${l.prizes.join(', ')} ⭐; nhóm đầu lên hạng.'} '
            'Lên hạng cần luyện ít nhất ${l.promoteDays} ngày trong tuần (đã luyện ${l.myDays} ngày).',
            style: const TextStyle(color: C.sub, fontSize: 12),
          ),
          if (!l.fun)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _open = !_open),
                child: Text(_open ? 'Ẩn bảng xếp hạng' : 'Xem bảng xếp hạng'),
              ),
            ),
          if (l.fun || _open) ...[
            const SizedBox(height: 8),
            Container(
              constraints: const BoxConstraints(maxHeight: 360),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: C.line),
              ),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final r in l.board)
                    Container(
                      color: r.me ? const Color(0xFFFFFBEB) : null,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 36,
                            child: Text(
                              l.fun && r.real && !l.small && r.rank <= 3
                                  ? ['🥇', '🥈', '🥉'][r.rank - 1]
                                  : '${r.rank}',
                              style: const TextStyle(fontWeight: FontWeight.w800, color: C.sub),
                            ),
                          ),
                          Text(r.emoji),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              r.me ? '${r.name} (bạn)' : r.name,
                              style: TextStyle(
                                fontWeight: r.me ? FontWeight.w800 : FontWeight.w500,
                                fontStyle: r.real ? null : FontStyle.italic,
                                color: r.real ? null : C.sub,
                              ),
                            ),
                          ),
                          Text(r.tier),
                          SizedBox(
                            width: 60,
                            child: Text(
                              '${r.points}',
                              textAlign: TextAlign.right,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
