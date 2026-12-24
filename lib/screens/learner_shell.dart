import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../state/session.dart';
import '../theme.dart';
import '../widgets/reward_layer.dart';

const _tabs = [
  ('/hoc', 'Hỏi bài', Icons.chat_bubble_outline, Icons.chat_bubble),
  ('/luyen-tap', 'Luyện tập', Icons.edit_note_outlined, Icons.edit_note),
  ('/bai-tap', 'Bài tập', Icons.assignment_outlined, Icons.assignment),
  ('/tien-do', 'Tiến độ', Icons.insights_outlined, Icons.insights),
  ('/vui-choi', 'Vui chơi', Icons.celebration_outlined, Icons.celebration),
];

/// The learner area on a tablet: a rail on the left (Hỏi bài, Luyện tập, Bài tập, Tiến độ), the learner
/// and "Đổi người học" at its foot.
class LearnerShell extends ConsumerWidget {
  const LearnerShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final learner = ref.watch(sessionProvider).learner;
    // From lớp 6 the games tab is "Thử thách" (the calmer version of the same page).
    final tabs = [
      for (final t in _tabs)
        t.$1 == '/vui-choi' && !(learner?.funEffects ?? false) ? (t.$1, 'Thử thách', t.$3, t.$4) : t,
    ];
    final index = tabs.indexWhere((t) => location.startsWith(t.$1));
    // With the keyboard up the rail is short: only the tabs stay (and scroll if they must).
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            Container(
              width: 104,
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(right: BorderSide(color: C.line)),
              ),
              child: typing
                  ? ListView(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      children: [
                        for (final (i, t) in tabs.indexed)
                          _RailButton(
                            label: t.$2,
                            icon: i == index ? t.$4 : t.$3,
                            selected: i == index,
                            onTap: () => context.go(t.$1),
                          ),
                      ],
                    )
                  : Column(
                      children: [
                        const SizedBox(height: 16),
                        Image.asset('assets/mascot/avatar.png', width: 52, height: 52),
                        const SizedBox(height: 4),
                        const Text('Học cùng', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                        const SizedBox(height: 20),
                        for (final (i, t) in tabs.indexed)
                          _RailButton(
                            label: t.$2,
                            icon: i == index ? t.$4 : t.$3,
                            selected: i == index,
                            onTap: () => context.go(t.$1),
                          ),
                        const Spacer(),
                        if (learner != null && learner.funEffects) ...[
                          const StarBadge(),
                          const SizedBox(height: 12),
                        ],
                        if (learner != null) ...[
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: const Color(0xFFFB923C),
                            child: Text(
                              learner.displayName.characters.first.toUpperCase(),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              learner.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                            ),
                          ),
                        ],
                        TextButton(
                          onPressed: () => ref.read(sessionProvider.notifier).leaveLearner(),
                          child: const Text(
                            'Đổi người học',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: C.sub, fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
            ),
            Expanded(child: RewardLayer(child: child)),
          ],
        ),
      ),
    );
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton({required this.label, required this.icon, required this.selected, required this.onTap});

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    child: Material(
      color: selected ? C.violet50 : Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            children: [
              Icon(icon, color: selected ? C.violet : C.sub, size: 26),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? C.violet : C.sub,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
