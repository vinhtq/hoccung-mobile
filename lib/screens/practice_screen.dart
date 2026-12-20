import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../api/models.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/chapter_bar.dart';
import '../widgets/common.dart';
import '../widgets/exercise_player.dart';
import '../widgets/mascot.dart';

/// Luyện tập Toán: one question at a time, picked from the learner's skill map (or one skill,
/// opened from Tiến độ). Graded by SymPy on the backend, so it never uses AI turns.
class PracticeScreen extends ConsumerStatefulWidget {
  const PracticeScreen({super.key, this.skill});

  final String? skill;

  @override
  ConsumerState<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends ConsumerState<PracticeScreen> {
  Item? _item;
  String? _error;
  bool _loading = false;
  int _done = 0;
  int _right = 0;

  @override
  void initState() {
    super.initState();
    preloadMascot(const [Mood.vuiMung, Mood.dongVien, Mood.idle]);
    _next();
  }

  Future<void> _next() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final item = await ref.read(apiProvider).nextItem(skill: widget.skill);
      if (mounted) setState(() => _item = item);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Luyện tập Toán', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                  if (widget.skill != null && _item != null) Chip2('Chỉ luyện: ${_item!.skillName}'),
                  if (widget.skill != null)
                    TextButton(onPressed: () => context.go('/luyen-tap'), child: const Text('Luyện tất cả')),
                  if (_done > 0)
                    Text('Phiên này: đúng $_right/$_done câu', style: const TextStyle(color: C.sub)),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Luyện tập không dùng lượt hỏi AI. Học cùng chọn câu theo chỗ bạn còn yếu, bài đang học và bài cần ôn lại.',
                style: TextStyle(color: C.sub, fontSize: 14),
              ),
              const SizedBox(height: 20),
              if (widget.skill == null) ...[const ChapterBar(), const SizedBox(height: 20)],
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Notice(
                    _error!,
                    tone: _error!.contains('tạm dừng') ? Tone.warn : Tone.bad,
                    action: TextButton(onPressed: _next, child: const Text('Thử lại')),
                  ),
                ),
              if (_loading && _item == null)
                Container(
                  height: 260,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                ),
              if (_item != null)
                AbsorbPointer(
                  absorbing: _loading,
                  child: Opacity(
                    opacity: _loading ? 0.6 : 1,
                    child: ExercisePlayer(
                      key: ValueKey(_item!.id),
                      item: _item!,
                      onAnswered: (r) {
                        if (r.tries == 1) {
                          setState(() {
                            _done++;
                            if (r.correct) _right++;
                          });
                        }
                      },
                      onNext: _next,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
