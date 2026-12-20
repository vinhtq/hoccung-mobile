import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../api/models.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';

const _levels = ['strong', 'learning', 'weak', 'new'];

String _dueLabel(DateTime d) {
  final days = d.difference(DateTime.now()).inHours / 24;
  if (days <= 0.5) return 'Hôm nay';
  if (days <= 1.5) return 'Mai';
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
}

/// Tiến độ Toán (Penpot "Tiến độ · Bản đồ kỹ năng"): numbers at the top, the skill map, and on the
/// right what is due for review (spaced repetition) and what to practise next.
class ProgressScreen extends ConsumerStatefulWidget {
  const ProgressScreen({super.key});

  @override
  ConsumerState<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends ConsumerState<ProgressScreen> {
  Progress? _p;
  String? _error;
  bool _all = false;

  @override
  void initState() {
    super.initState();
    ref
        .read(apiProvider)
        .progress()
        .then(
          (p) => mounted ? setState(() => _p = p) : null,
          onError: (Object e) => mounted ? setState(() => _error = errorText(e)) : null,
        );
  }

  void _practise(String skill) => context.go('/luyen-tap?skill=${Uri.encodeComponent(skill)}');

  @override
  Widget build(BuildContext context) {
    final learner = ref.watch(sessionProvider).learner;
    final p = _p;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Tiến độ của mình', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
          Text('Toán · lớp ${p?.grade ?? learner?.grade ?? '…'}', style: const TextStyle(color: C.sub)),
          const SizedBox(height: 20),
          if (_error != null) Notice(_error!),
          if (p == null && _error == null)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator(color: C.violet)),
            ),
          if (p != null) ..._body(p),
        ],
      ),
    );
  }

  List<Widget> _body(Progress p) {
    final attempts = p.skills.fold(0, (n, s) => n + s.attempts);
    final correct = p.skills.fold(0, (n, s) => n + s.correct);
    final due = p.skills.where((s) => s.dueAt != null).toList()..sort((a, b) => a.dueAt!.compareTo(b.dueAt!));
    final dueToday = due.where((s) => _dueLabel(s.dueAt!) == 'Hôm nay').length;
    final wide = MediaQuery.sizeOf(context).width >= 1100;

    final map = AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Bản đồ kỹ năng · Toán', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          const SizedBox(height: 14),
          _LevelBar(p.levels),
          const SizedBox(height: 18),
          ..._skillMap(p),
        ],
      ),
    );
    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Đến hạn ôn lại', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
              const Text(
                'Lặp lại ngắt quãng · vài phút mỗi mục',
                style: TextStyle(color: C.sub, fontSize: 12),
              ),
              const SizedBox(height: 12),
              if (due.isEmpty) const Text('Chưa có kỹ năng nào cần ôn.', style: TextStyle(color: C.sub)),
              for (final s in due.take(6))
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                  decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(12)),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            Text(
                              'Toán · ${_dueLabel(s.dueAt!)}',
                              style: const TextStyle(color: C.sub, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      SoftButton(label: 'Ôn ngay', onPressed: () => _practise(s.code)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        AppCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Nên luyện tiếp', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
              const SizedBox(height: 12),
              if (p.nextSteps.isEmpty)
                const Text('Bạn đã luyện hết các kỹ năng gợi ý.', style: TextStyle(color: C.sub)),
              for (final n in p.nextSteps)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: C.violet50,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _practise(n.skill),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(n.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  Text(
                                    reasonText[n.reason] ?? '',
                                    style: const TextStyle(color: C.violet, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.arrow_forward, color: C.violet, size: 18),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );

    return [
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          _Stat('✓', 'Đúng ngay lần đầu', attempts == 0 ? '–' : '${(correct * 100 / attempts).round()}%'),
          _Stat('✎', 'Câu đã làm', '$attempts'),
          _Stat('★', 'Kỹ năng đã vững', '${p.levels['strong'] ?? 0} / ${p.skills.length}'),
          _Stat('↺', 'Đến hạn ôn hôm nay', '$dueToday'),
        ],
      ),
      const SizedBox(height: 20),
      if (wide)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: map),
            const SizedBox(width: 20),
            SizedBox(width: 360, child: side),
          ],
        )
      else ...[
        side,
        const SizedBox(height: 20),
        map,
      ],
    ];
  }

  /// One block per grade, the learner's grade first. Folded until asked for: grades above the
  /// learner's, and lower grades more than two below that the learner hasn't practised.
  List<Widget> _skillMap(Progress p) {
    final grades = p.skills.map((s) => s.grade).toSet().toList()..sort((a, b) => b.compareTo(a));
    final practised = p.skills.where((s) => s.level != 'new').map((s) => s.grade).toSet();
    final near = grades.where((g) => g <= p.grade && (g >= p.grade - 2 || practised.contains(g))).toList();
    final visible = _all ? grades : (near.isNotEmpty ? near : grades.reversed.take(1).toList());
    return [
      for (final g in visible) ...[
        Text(
          'LỚP $g${g == p.grade ? ' · LỚP HIỆN TẠI' : ''}',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
            color: g == p.grade ? C.violet : C.sub,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in p.skills.where((s) => s.grade == g))
              _SkillTile(s, onTap: () => _practise(s.code)),
          ],
        ),
        const SizedBox(height: 18),
      ],
      if (visible.length < grades.length || _all)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() => _all = !_all),
            child: Text(_all ? 'Thu gọn' : 'Xem tất cả ${grades.length} lớp'),
          ),
        ),
    ];
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.icon, this.label, this.value);
  final String icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 230,
    child: AppCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: C.violet50, borderRadius: BorderRadius.circular(12)),
            child: Text(icon, style: const TextStyle(color: C.violet, fontSize: 18)),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
              Text(label, style: const TextStyle(color: C.sub, fontSize: 12)),
            ],
          ),
        ],
      ),
    ),
  );
}

class _LevelBar extends StatelessWidget {
  const _LevelBar(this.levels);
  final Map<String, int> levels;

  @override
  Widget build(BuildContext context) {
    final total = _levels.fold(0, (n, l) => n + (levels[l] ?? 0));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 12,
            child: Row(
              children: [
                for (final l in _levels)
                  if ((levels[l] ?? 0) > 0)
                    Expanded(
                      flex: levels[l]!,
                      child: ColoredBox(
                        color: l == 'new' ? const Color(0xFFE4E1EC) : Color(levelStyle[l]!.$2),
                      ),
                    ),
                if (total == 0) const Expanded(child: ColoredBox(color: Color(0xFFE4E1EC))),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          children: [
            for (final l in _levels)
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '${levelStyle[l]!.$1}: '),
                    TextSpan(
                      text: '${levels[l] ?? 0}',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink),
                    ),
                  ],
                ),
                style: const TextStyle(color: C.sub, fontSize: 13),
              ),
          ],
        ),
      ],
    );
  }
}

class _SkillTile extends StatelessWidget {
  const _SkillTile(this.s, {required this.onTap});
  final SkillProgress s;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (name, fg, bg) = levelStyle[s.level] ?? levelStyle['new']!;
    return SizedBox(
      width: 240,
      child: Material(
        color: Color(bg),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                const SizedBox(height: 2),
                Text(
                  s.attempts > 0 ? '$name · ${s.correct}/${s.attempts}' : name,
                  style: TextStyle(color: Color(fg), fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
