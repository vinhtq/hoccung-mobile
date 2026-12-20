import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../api/client.dart';
import '../api/models.dart';
import '../print/worksheet_pdf.dart';
import '../state/session.dart';
import '../theme.dart';
import '../util/scan_pages.dart';
import '../widgets/common.dart';
import '../widgets/exercise_player.dart';
import 'scan_review_screen.dart';

String _day(DateTime? d) =>
    d == null ? '' : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

const _statusText = {'done': 'Đã xong', 'overdue': 'Quá hạn', 'open': 'Đang làm'};

/// Bài tập: homework sets from a parent or made by the learner. Each can be done on the tablet,
/// or printed, done on paper and photographed for Học cùng to read and grade.
class HomeworkListScreen extends ConsumerStatefulWidget {
  const HomeworkListScreen({super.key});

  @override
  ConsumerState<HomeworkListScreen> createState() => _HomeworkListScreenState();
}

class _HomeworkListScreenState extends ConsumerState<HomeworkListScreen> {
  List<HomeworkSummary>? _list;
  String? _error;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await ref.read(apiProvider).homeworkList();
      if (mounted) setState(() => _list = list);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<void> _create() async {
    final count = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Tạo phiếu bài tập Toán'),
        contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
        children: [
          const Text(
            'Học cùng chọn câu theo chỗ bạn còn yếu và bài đang học. Bạn làm trên máy, hoặc in ra giấy.',
            style: TextStyle(color: C.sub, height: 1.5),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            children: [
              for (final n in const [4, 6, 8, 10])
                OutlinedButton(onPressed: () => Navigator.pop(ctx, n), child: Text('$n câu')),
            ],
          ),
        ],
      ),
    );
    if (count == null || !mounted) return;
    setState(() => _creating = true);
    try {
      final hw = await ref.read(apiProvider).createHomework(count: count);
      if (mounted) context.go('/bai-tap/${hw.id}');
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Bài tập', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
                        SizedBox(height: 6),
                        Text(
                          'Làm trên máy, hoặc in phiếu ra giấy rồi chụp lại để Học cùng chấm.',
                          style: TextStyle(color: C.sub, fontSize: 16),
                        ),
                      ],
                    ),
                  ),
                  BrandButton(
                    label: _creating ? 'Đang tạo…' : 'Tạo phiếu bài tập',
                    icon: Icons.add,
                    onPressed: _creating ? null : _create,
                  ),
                ],
              ),
              const SizedBox(height: 24),
              if (_error != null) ...[Notice(_error!), const SizedBox(height: 16)],
              if (list == null && _error == null)
                const Padding(
                  padding: EdgeInsets.all(48),
                  child: Center(child: CircularProgressIndicator(color: C.violet)),
                )
              else if (list != null && list.isEmpty)
                const AppCard(
                  child: Text(
                    'Chưa có bài tập nào. Bấm «Tạo phiếu bài tập», hoặc chờ bố mẹ giao bài trên hoccung.com.',
                    style: TextStyle(color: C.sub, fontSize: 16),
                  ),
                )
              else if (list != null)
                Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    for (final hw in list) _HomeworkCard(hw, learner: ref.watch(sessionProvider).learner),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeworkCard extends StatelessWidget {
  const _HomeworkCard(this.hw, {this.learner});

  final HomeworkSummary hw;
  final Profile? learner;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = switch (hw.status) {
      'done' => (C.ok, C.okBg),
      'overdue' => (C.bad, C.badBg),
      _ => (C.violet, C.violet50),
    };
    return SizedBox(
      width: 320,
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: C.line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => context.go('/bai-tap/${hw.id}'),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    Chip2(_statusText[hw.status] ?? hw.status, fg: fg, bg: bg),
                    if (hw.createdBy == 'parent')
                      const Chip2('Bố mẹ giao', fg: C.magenta, bg: Color(0xFFFDF2F8)),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  hw.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  '${hw.subject.labelFor(learner)} · ${hw.total} câu · hạn ${_day(hw.dueAt)}',
                  style: const TextStyle(color: C.sub),
                ),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: hw.total == 0 ? 0 : hw.done / hw.total,
                    minHeight: 8,
                    color: C.violet,
                    backgroundColor: C.violet50,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Đã làm ${hw.done}/${hw.total} · đúng ${hw.solved}',
                  style: const TextStyle(color: C.sub, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One homework set: the questions on the left, the selected one on the right; "In phiếu" and
/// "Chụp bài làm" at the top.
class HomeworkDetailScreen extends ConsumerStatefulWidget {
  const HomeworkDetailScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<HomeworkDetailScreen> createState() => _HomeworkDetailScreenState();
}

class _HomeworkDetailScreenState extends ConsumerState<HomeworkDetailScreen> {
  Homework? _hw;
  String? _selected;
  String? _error;
  String? _busy; // what is running: "print" | "scan"
  String? _scanNote;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final hw = await ref.read(apiProvider).homework(widget.id);
      if (!mounted) return;
      setState(() {
        _hw = hw;
        _selected ??=
            (hw.items.where((i) => !(i.state?.done ?? false)).firstOrNull ?? hw.items.firstOrNull)?.id;
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  void _nextOpen() {
    final hw = _hw;
    if (hw == null) return;
    final i = hw.items.indexWhere((it) => it.id == _selected);
    final rest = [...hw.items.skip(i + 1), ...hw.items.take(i + 1)];
    final next = rest.where((it) => !(it.state?.done ?? false) && it.id != _selected).firstOrNull;
    setState(() => _selected = next?.id ?? _selected);
  }

  Future<void> _print() async {
    final hw = _hw;
    if (hw == null) return;
    setState(() {
      _busy = 'print';
      _error = null;
    });
    try {
      final name = ref.read(sessionProvider).learner?.displayName ?? '';
      final pdf = await buildWorksheetPdf(hw, learnerName: name);
      await Printing.layoutPdf(onLayout: (_) async => pdf, name: 'Phieu bai tap - ${hw.title}');
    } catch (e) {
      if (mounted) setState(() => _error = 'Chưa tạo được phiếu để in. Bạn thử lại nhé.');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _scan() async {
    final hw = _hw;
    final me = ref.read(sessionProvider).me;
    if (hw == null || me == null) return;
    if (!await ensureScanConsent(context, me.userId)) return;
    setState(() {
      _error = null;
      _scanNote = null;
    });
    final pages = await pickWorksheetPages();
    if (pages.isEmpty || !mounted) return;
    setState(() => _busy = 'scan');

    // Read every page; a later page wins for a question photographed twice.
    final read = <int, SheetAnswer>{};
    final problems = <String>[];
    for (final (i, page) in pages.indexed) {
      if (mounted) setState(() => _scanNote = 'Đang đọc trang ${i + 1}/${pages.length}…');
      try {
        final r = await ref.read(apiProvider).scanSheet(hw.id, page);
        if (!r.sheetVisible) {
          problems.add('Ảnh ${i + 1}: không thấy phiếu bài tập Học cùng.');
        } else if (r.answers.isEmpty) {
          problems.add('Ảnh ${i + 1}: chưa đọc được câu nào.');
        }
        for (final a in r.answers) {
          read[a.number] = a;
        }
      } catch (e) {
        problems.add('Ảnh ${i + 1}: ${errorText(e)}');
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = null;
      _scanNote = problems.isEmpty ? null : problems.join('\n');
    });
    if (read.isEmpty) return;
    final graded = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ScanReviewScreen(
          homework: hw,
          answers: read.values.toList()..sort((a, b) => a.number - b.number),
        ),
      ),
    );
    if (graded == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final hw = _hw;
    if (hw == null) {
      return Center(
        child: _error != null
            ? Padding(padding: const EdgeInsets.all(32), child: Notice(_error!))
            : const CircularProgressIndicator(color: C.violet),
      );
    }
    final selected = hw.items.where((i) => i.id == _selected).firstOrNull;
    final number = selected == null ? 0 : hw.items.indexOf(selected) + 1;
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 900;
        final list = _QuestionList(
          items: hw.items,
          selected: _selected,
          onSelect: (id) => setState(() => _selected = id),
        );
        final player = selected == null
            ? const SizedBox()
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Câu $number', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                  const SizedBox(height: 10),
                  ExercisePlayer(
                    key: ValueKey(selected.id),
                    item: selected,
                    homeworkId: hw.id,
                    onAnswered: (_) => _load(),
                    onNext: _nextOpen,
                  ),
                ],
              );
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(hw),
              if (_error != null) ...[const SizedBox(height: 14), Notice(_error!)],
              if (_scanNote != null) ...[
                const SizedBox(height: 14),
                Notice(_scanNote!, tone: _busy == 'scan' ? Tone.ok : Tone.warn),
              ],
              const SizedBox(height: 20),
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 260, child: list),
                    const SizedBox(width: 24),
                    Expanded(child: player),
                  ],
                )
              else ...[
                list,
                const SizedBox(height: 20),
                player,
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _header(Homework hw) => Wrap(
    spacing: 16,
    runSpacing: 12,
    crossAxisAlignment: WrapCrossAlignment.center,
    alignment: WrapAlignment.spaceBetween,
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Về danh sách bài tập',
            onPressed: () => context.go('/bai-tap'),
            icon: const Icon(Icons.arrow_back),
          ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(hw.title, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
              Text(
                'Đã làm ${hw.done}/${hw.total} · đúng ${hw.solved} · hạn ${_day(hw.dueAt)}',
                style: const TextStyle(color: C.sub),
              ),
            ],
          ),
        ],
      ),
      Wrap(
        spacing: 10,
        children: [
          SoftButton(
            label: _busy == 'print' ? 'Đang tạo phiếu…' : 'In phiếu',
            icon: Icons.print_outlined,
            onPressed: _busy != null ? null : _print,
          ),
          BrandButton(
            label: _busy == 'scan' ? 'Đang đọc bài…' : 'Chụp bài làm',
            icon: Icons.document_scanner_outlined,
            onPressed: _busy != null ? null : _scan,
          ),
        ],
      ),
    ],
  );
}

class _QuestionList extends StatelessWidget {
  const _QuestionList({required this.items, required this.selected, required this.onSelect});

  final List<Item> items;
  final String? selected;
  final void Function(String) onSelect;

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.all(10),
    child: Column(
      children: [
        for (final (i, it) in items.indexed)
          Material(
            color: it.id == selected ? C.violet50 : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              onTap: () => onSelect(it.id),
              leading: _StateDot(it.state, i + 1),
              title: Text(it.skillName, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                it.state == null || it.state!.tries == 0
                    ? 'Chưa làm'
                    : it.state!.solved
                    ? 'Đúng'
                    : it.state!.done
                    ? 'Chưa đúng · hết lượt'
                    : 'Chưa đúng · thử lại được',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
      ],
    ),
  );
}

class _StateDot extends StatelessWidget {
  const _StateDot(this.state, this.number);

  final ItemState? state;
  final int number;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final (fg, bg) = s == null || s.tries == 0
        ? (C.sub, C.bg)
        : s.solved
        ? (Colors.white, C.ok)
        : (Colors.white, C.bad);
    return CircleAvatar(
      radius: 15,
      backgroundColor: bg,
      child: Text(
        '$number',
        style: TextStyle(color: fg, fontSize: 13, fontWeight: FontWeight.w700),
      ),
    );
  }
}
