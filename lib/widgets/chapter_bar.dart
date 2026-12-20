import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../api/models.dart';
import '../state/session.dart';
import '../theme.dart';
import 'common.dart';

/// "Trên lớp đang học": the chapter and lesson of the learner's textbook this week, with a way
/// to say where the class really is. Practice and suggestions start from that lesson.
class ChapterBar extends ConsumerStatefulWidget {
  const ChapterBar({super.key});

  @override
  ConsumerState<ChapterBar> createState() => _ChapterBarState();
}

class _ChapterBarState extends ConsumerState<ChapterBar> {
  Book? _book;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final book = await ref.read(apiProvider).book();
      if (mounted) setState(() => _book = book);
    } catch (_) {
      // No book data (an older server or a grade without a book): the bar stays hidden.
    }
  }

  Future<void> _pick() async {
    final book = _book!;
    final picked = await showDialog<_Choice>(
      context: context,
      builder: (_) => _ChapterDialog(book: book),
    );
    if (picked == null || !mounted) return;
    try {
      final next = await ref.read(apiProvider).setChapter(picked.code);
      if (mounted) setState(() => _book = next);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    if (book == null || book.chapters.isEmpty) return const SizedBox.shrink();
    final chapter = book.chapter;
    final lesson = book.lesson;
    final skill = lesson?.skills.firstOrNull;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      color: C.violet50,
      child: Row(
        children: [
          const Icon(Icons.menu_book_rounded, color: C.violet, size: 30),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Trên lớp đang học · ${book.seriesName} · lớp ${book.grade}',
                  style: const TextStyle(color: C.sub, fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  chapter == null ? 'Chưa bắt đầu năm học' : 'Chương ${chapter.n}. ${chapter.name}',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (lesson != null)
                  Text(
                    'Bài ${lesson.n}. ${lesson.name}',
                    style: const TextStyle(fontSize: 14),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (skill != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: SoftButton(
                label: 'Luyện bài này',
                icon: Icons.play_arrow_rounded,
                onPressed: () => context.go('/luyen-tap?skill=${skill.code}'),
              ),
            ),
          TextButton(onPressed: _pick, child: const Text('Đổi chương')),
        ],
      ),
    );
  }
}

class _Choice {
  const _Choice(this.code);
  final String? code; // null: follow the school calendar
}

class _ChapterDialog extends StatelessWidget {
  const _ChapterDialog({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Trên lớp con đang học chương nào?'),
    content: SizedBox(
      width: 560,
      child: ListView(
        shrinkWrap: true,
        children: [
          Text(
            'Học cùng tự tính theo lịch năm học (tuần ${book.week}). Nếu lớp học nhanh hay chậm hơn, '
            'chọn đúng chương để luyện tập đúng bài đang học.',
            style: const TextStyle(color: C.sub, fontSize: 14),
          ),
          const SizedBox(height: 8),
          for (final c in book.chapters)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                c.status == 'done'
                    ? Icons.check_circle_rounded
                    : c.status == 'current'
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: c.status == 'upcoming' ? C.line : (c.status == 'done' ? C.ok : C.violet),
              ),
              title: Text(
                'Chương ${c.n}. ${c.name}',
                style: TextStyle(
                  fontWeight: c.code == book.currentChapter ? FontWeight.w800 : FontWeight.w500,
                ),
              ),
              subtitle: Text('${c.lessons.length} bài', style: const TextStyle(color: C.sub)),
              onTap: () => Navigator.pop(context, _Choice(c.code)),
            ),
        ],
      ),
    ),
    actions: [
      if (book.picked)
        TextButton(
          onPressed: () => Navigator.pop(context, const _Choice(null)),
          child: const Text('Theo lịch năm học'),
        ),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Đóng')),
    ],
  );
}
