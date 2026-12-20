import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../api/models.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/mascot.dart';
import '../widgets/rich_text.dart';

const _letters = 'ABCDEF';

class _Row {
  _Row(this.read, this.item)
    : answer = TextEditingController(text: item.kind == 'choice' ? '' : read.answer),
      steps = TextEditingController(text: read.steps.join('\n')),
      choice = item.kind == 'choice' ? int.tryParse(read.answer) : null,
      include = !read.blank && !(item.state?.done ?? false);

  final SheetAnswer read;
  final Item item;
  final TextEditingController answer;
  final TextEditingController steps;
  int? choice;
  bool include;
  AttemptResult? result;
  String? error;

  bool get alreadyDone => item.state?.done ?? false;
  String get value => item.kind == 'choice' ? (choice == null ? '' : '$choice') : answer.text.trim();
}

/// After a worksheet photo is read: every answer the AI read, for the learner to check against
/// the paper and fix, then "Chấm bài" grades each as a normal homework answer (SymPy, the same as
/// typing it). A question already finished on the tablet, or left blank, is skipped.
class ScanReviewScreen extends ConsumerStatefulWidget {
  const ScanReviewScreen({super.key, required this.homework, required this.answers});

  final Homework homework;
  final List<SheetAnswer> answers;

  @override
  ConsumerState<ScanReviewScreen> createState() => _ScanReviewScreenState();
}

class _ScanReviewScreenState extends ConsumerState<ScanReviewScreen> {
  late final List<_Row> _rows;
  bool _grading = false;
  bool _graded = false;

  @override
  void initState() {
    super.initState();
    final items = {for (final it in widget.homework.items) it.id: it};
    _rows = [
      for (final a in widget.answers)
        if (items[a.itemId] != null) _Row(a, items[a.itemId]!),
    ];
    preloadMascot(const [Mood.vuiMung, Mood.dongVien]);
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.answer.dispose();
      r.steps.dispose();
    }
    super.dispose();
  }

  int _number(_Row r) => widget.homework.items.indexOf(r.item) + 1;

  Future<void> _grade() async {
    setState(() => _grading = true);
    final api = ref.read(apiProvider);
    for (final r in _rows) {
      if (!r.include || r.value.isEmpty) continue;
      final steps = r.item.steps
          ? r.steps.text.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).take(20).toList()
          : <String>[];
      try {
        final res = await api.answer(r.item.id, r.value, steps, 0, homeworkId: widget.homework.id);
        if (mounted) setState(() => r.result = res);
      } catch (e) {
        if (mounted) setState(() => r.error = errorText(e));
      }
    }
    if (mounted) {
      setState(() {
        _grading = false;
        _graded = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final toGrade = _rows.where((r) => r.include && r.value.isNotEmpty).length;
    final right = _rows.where((r) => r.result?.correct ?? false).length;
    final gradedCount = _rows.where((r) => r.result != null && !r.result!.invalid).length;
    return Scaffold(
      appBar: AppBar(
        title: Text(_graded ? 'Kết quả bài làm trên giấy' : 'Kiểm tra bài đã đọc'),
        leading: IconButton(
          tooltip: 'Quay lại',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context, _graded),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(
                  color: _graded ? (right == gradedCount ? C.okBg : C.violet50) : C.violet50,
                  child: Row(
                    children: [
                      Mascot(
                        mood: _graded ? (right == gradedCount ? Mood.vuiMung : Mood.dongVien) : Mood.idle,
                        size: 84,
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Text(
                          _graded
                              ? 'Đúng $right/$gradedCount câu. Câu chưa đúng, bạn mở lại trong bài tập để xem '
                                    'sai ở bước nào và thử lại nhé.'
                              : 'Mình đã đọc ${_rows.length} câu trên ảnh. So với bài trên giấy: chỗ nào mình đọc '
                                    'sai, bạn sửa lại cho đúng với chữ của bạn (đừng sửa thành đáp án khác nhé), rồi '
                                    'bấm «Chấm bài».',
                          style: const TextStyle(fontSize: 16, height: 1.5),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                for (final r in _rows) ...[_rowCard(r), const SizedBox(height: 14)],
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: _graded
                      ? BrandButton(label: 'Xong', onPressed: () => Navigator.pop(context, true))
                      : BrandButton(
                          label: _grading ? 'Đang chấm…' : 'Chấm bài ($toGrade câu)',
                          onPressed: _grading || toGrade == 0 ? null : _grade,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _rowCard(_Row r) {
    final res = r.result;
    final locked = _graded || _grading || !r.include;
    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('Câu ${_number(r)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
              const SizedBox(width: 10),
              if (r.alreadyDone)
                const Chip2('Đã làm trên máy · bỏ qua', fg: C.sub, bg: C.bg)
              else if (r.read.blank)
                const Chip2('Bỏ trống', fg: C.sub, bg: C.bg)
              else if (res != null && !res.invalid)
                Chip2(
                  res.correct ? 'Đúng' : 'Chưa đúng',
                  fg: res.correct ? C.ok : C.bad,
                  bg: res.correct ? C.okBg : C.badBg,
                ),
              const Spacer(),
              if (!r.alreadyDone && !_graded)
                Row(
                  children: [
                    const Text('Chấm câu này', style: TextStyle(color: C.sub, fontSize: 13)),
                    Switch(
                      value: r.include,
                      activeThumbColor: C.violet,
                      onChanged: _grading ? null : (v) => setState(() => r.include = v),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 8),
          RichMath(r.item.prompt, fontSize: 16),
          const SizedBox(height: 12),
          if (r.item.kind == 'choice')
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Đã chọn:', style: TextStyle(color: C.sub)),
                for (final (i, c) in (r.item.choices ?? const <String>[]).indexed)
                  ChoiceChip(
                    label: RichMath('${_letters[i]}. $c', fontSize: 15),
                    selected: r.choice == i,
                    onSelected: locked ? null : (_) => setState(() => r.choice = i),
                  ),
              ],
            )
          else ...[
            if (r.item.steps)
              TextField(
                controller: r.steps,
                enabled: !locked,
                minLines: 1,
                maxLines: 8,
                decoration: const InputDecoration(labelText: 'Bài làm (mỗi dòng một bước)'),
              ),
            if (r.item.steps) const SizedBox(height: 10),
            TextField(
              controller: r.answer,
              enabled: !locked,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              decoration: const InputDecoration(labelText: 'Đáp số'),
            ),
          ],
          if (res != null) ...[
            const SizedBox(height: 12),
            Notice(
              res.invalid
                  ? res.feedback
                  : res.errorStep != null && !res.correct
                  ? 'Sai từ bước ${res.errorStep}. ${res.feedback}'
                  : res.feedback,
              tone: res.invalid
                  ? Tone.warn
                  : res.correct
                  ? Tone.ok
                  : Tone.bad,
            ),
          ],
          if (r.error != null) ...[const SizedBox(height: 12), Notice(r.error!)],
        ],
      ),
    );
  }
}
