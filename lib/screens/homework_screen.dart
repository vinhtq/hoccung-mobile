import 'dart:async';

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
import '../widgets/worksheet_dialog.dart';
import 'scan_review_screen.dart';

String _day(DateTime? d) =>
    d == null ? '' : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

const _statusText = {'done': 'Đã xong', 'overdue': 'Quá hạn', 'open': 'Đang làm'};
const _views = [
  ('all', 'Tất cả'),
  ('open', 'Cần làm'),
  ('overdue', 'Quá hạn'),
  ('done', 'Đã xong'),
  ('archived', 'Lưu trữ'),
];

/// The time group a set falls in: by when it was finished under "Đã xong" / "Lưu trữ", by when it
/// was made elsewhere. "Cần làm" and "Quá hạn" come by due date, without groups.
String? homeworkGroup(HomeworkSummary h, String view, [DateTime? today]) {
  if (view == 'open' || view == 'overdue') return null;
  final at = ((view == 'done' || view == 'archived') ? h.finishedAt : null) ?? h.createdAt;
  if (at == null) return null;
  final now = today ?? DateTime.now();
  final d = DateTime(now.year, now.month, now.day);
  final monday = d.subtract(Duration(days: d.weekday - 1));
  final local = at.toLocal();
  if (!local.isBefore(monday)) return 'Tuần này';
  if (!local.isBefore(monday.subtract(const Duration(days: 7)))) return 'Tuần trước';
  if (local.month == now.month && local.year == now.year) return 'Đầu tháng này';
  return 'Tháng ${local.month}/${local.year}';
}

/// Bài tập: homework sets from a parent or made by the learner. Each can be done on the tablet,
/// or printed, done on paper and photographed for Học cùng to read and grade.
class HomeworkListScreen extends ConsumerStatefulWidget {
  const HomeworkListScreen({super.key});

  @override
  ConsumerState<HomeworkListScreen> createState() => _HomeworkListScreenState();
}

class _HomeworkListScreenState extends ConsumerState<HomeworkListScreen> {
  List<HomeworkSummary>? _list;
  Map<String, int>? _counts;
  int? _next; // where the next page starts; null: no more
  String _view = 'all';
  String _q = '';
  Timer? _typing;
  int _run = 0; // a newer tab or search wins over a late answer
  bool _loadingMore = false;
  String? _error;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _typing?.cancel();
    super.dispose();
  }

  /// The first page of the tab and search.
  Future<void> _load() async {
    final run = ++_run;
    setState(() => _list = null);
    try {
      final p = await ref.read(apiProvider).browseHomework(view: _view, q: _q);
      if (!mounted || run != _run) return;
      setState(() {
        _list = p.items;
        _counts = p.counts;
        _next = p.next;
        _error = null;
      });
    } catch (e) {
      if (mounted && run == _run) setState(() => _error = errorText(e));
    }
  }

  Future<void> _more() async {
    final from = _next;
    if (from == null) return;
    final run = _run;
    setState(() => _loadingMore = true);
    try {
      final p = await ref.read(apiProvider).browseHomework(view: _view, q: _q, offset: from);
      if (!mounted || run != _run) return;
      final have = {for (final h in _list ?? const <HomeworkSummary>[]) h.id};
      setState(() {
        _list = [...?_list, ...p.items.where((h) => !have.contains(h.id))];
        _next = p.next;
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _search(String text) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 350), () {
      if (text.trim() == _q) return;
      _q = text.trim();
      _load();
    });
  }

  /// Subjects with practice questions, among the learner's (programming has none yet).
  static const _practice = [
    Subject.math,
    Subject.physics,
    Subject.chemistry,
    Subject.literature,
    Subject.english,
  ];

  Future<void> _create() async {
    final api = ref.read(apiProvider);
    final learner = ref.read(sessionProvider).learner;
    final subjects = [
      for (final s in _practice)
        if (learner == null || learner.subjects.contains(s)) s,
    ];
    final subject = subjects.length <= 1
        ? (subjects.firstOrNull ?? Subject.math)
        : await showDialog<Subject>(
            context: context,
            builder: (ctx) => SimpleDialog(
              title: const Text('Phiếu bài tập môn nào?'),
              children: [
                for (final s in subjects)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(ctx, s),
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: Color(s.bg),
                          child: Text(
                            s.icon,
                            style: TextStyle(color: Color(s.color), fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Text(
                          s.labelFor(learner),
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          );
    if (subject == null || !mounted) return;
    setState(() => _creating = true);
    // Topics to pick from: the textbook's chapters, or the skills of the learner's grade.
    final (book, skills) = await (
      api.book(subject: subject).then<Book?>((b) => b, onError: (_) => null),
      api.skills(subject: subject).catchError((_) => <({String code, String name, int grade})>[]),
    ).wait;
    if (!mounted) return;
    setState(() => _creating = false);
    final req = await showDialog<WorksheetRequest>(
      context: context,
      builder: (_) => WorksheetDialog(
        groups: topicGroups(book, skills, grade: learner?.grade),
        subject: subject.labelFor(learner),
      ),
    );
    if (req == null || !mounted) return;
    setState(() => _creating = true);
    try {
      final hw = await api.createHomework(
        count: req.count,
        skills: req.skills,
        difficulty: req.difficulty,
        subject: subject,
      );
      if (mounted) context.go('/bai-tap/${hw.id}');
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  /// Soft delete of a set made by mistake; answers already given stay in the progress.
  Future<void> _delete(HomeworkSummary hw) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá phiếu bài tập này?'),
        content: Text(hw.title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Thôi')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: C.bad),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(apiProvider).deleteHomework(hw.id);
      if (!mounted) return;
      setState(() {
        _list = [...?_list?.where((h) => h.id != hw.id)];
        final c = _counts;
        if (c != null) {
          final tab = hw.archived ? 'archived' : hw.status;
          _counts = {...c, tab: (c[tab] ?? 1) - 1, if (!hw.archived) 'all': (c['all'] ?? 1) - 1};
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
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
              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 300,
                    child: TextField(
                      onChanged: _search,
                      textInputAction: TextInputAction.search,
                      decoration: const InputDecoration(
                        isDense: true,
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Tìm theo tên phiếu hoặc chủ đề…',
                      ),
                    ),
                  ),
                  for (final (id, label) in _views)
                    ChoiceChip(
                      label: Text(_counts == null ? label : '$label · ${_counts![id] ?? 0}'),
                      selected: _view == id,
                      onSelected: (_) {
                        if (_view == id) return;
                        setState(() => _view = id);
                        _load();
                      },
                    ),
                ],
              ),
              const SizedBox(height: 20),
              if (_error != null) ...[Notice(_error!), const SizedBox(height: 16)],
              if (list == null && _error == null)
                const Padding(
                  padding: EdgeInsets.all(48),
                  child: Center(child: CircularProgressIndicator(color: C.violet)),
                )
              else if (list != null && list.isEmpty)
                AppCard(
                  child: Text(
                    _q.isNotEmpty
                        ? 'Không tìm thấy phiếu nào với «$_q».'
                        : _view == 'archived'
                        ? 'Phiếu đã xong quá 30 ngày sẽ tự chuyển vào đây.'
                        : _view == 'all'
                        ? 'Chưa có bài tập nào. Bấm «Tạo phiếu bài tập», hoặc chờ bố mẹ giao bài trên hoccung.com.'
                        : 'Không có phiếu nào ở đây.',
                    style: const TextStyle(color: C.sub, fontSize: 16),
                  ),
                )
              else if (list != null) ...[
                for (final group in _grouped(list)) ...[
                  if (group.$1 != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 10),
                      child: Text(
                        group.$1!.toUpperCase(),
                        style: const TextStyle(color: C.sub, fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                    ),
                  Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      for (final hw in group.$2)
                        _HomeworkCard(
                          hw,
                          learner: ref.watch(sessionProvider).learner,
                          onDelete: hw.createdBy == 'parent' ? null : () => _delete(hw),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
                if (_next != null)
                  Center(
                    child: SoftButton(
                      label: _loadingMore ? 'Đang tải…' : 'Xem thêm',
                      onPressed: _loadingMore ? null : _more,
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

extension on _HomeworkListScreenState {
  /// Consecutive sets of the same time group, in the server's order.
  List<(String?, List<HomeworkSummary>)> _grouped(List<HomeworkSummary> list) {
    final out = <(String?, List<HomeworkSummary>)>[];
    for (final h in list) {
      final g = homeworkGroup(h, _view);
      if (out.isNotEmpty && out.last.$1 == g) {
        out.last.$2.add(h);
      } else {
        out.add((g, [h]));
      }
    }
    return out;
  }
}

class _HomeworkCard extends StatelessWidget {
  const _HomeworkCard(this.hw, {this.learner, this.onDelete});

  final HomeworkSummary hw;
  final Profile? learner;
  final VoidCallback? onDelete; // null: a parent's set, only a parent removes it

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
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        children: [
                          Chip2(_statusText[hw.status] ?? hw.status, fg: fg, bg: bg),
                          if (hw.createdBy == 'parent')
                            const Chip2('Bố mẹ giao', fg: C.magenta, bg: Color(0xFFFDF2F8)),
                        ],
                      ),
                    ),
                    if (onDelete != null)
                      IconButton(
                        tooltip: 'Xoá phiếu',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.delete_outline, color: C.sub),
                        onPressed: onDelete,
                      ),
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
  final _scroll = ScrollController();
  final _playerKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Opens a question and brings its start into view (the page stayed where the last one ended).
  void _select(String? id) {
    if (id == null || id == _selected) return;
    setState(() => _selected = id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = _playerKey.currentContext;
      if (!mounted || at == null || !_scroll.hasClients) return;
      Scrollable.ensureVisible(
        at,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    });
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
    _select(next?.id);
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
        final list = _QuestionList(items: hw.items, selected: _selected, onSelect: _select);
        final player = selected == null
            ? const SizedBox()
            : Column(
                key: _playerKey,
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
          controller: _scroll,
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
              if (hw.challenge != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Chip2(
                    hw.challengeDone
                        ? '🏆 Đã hoàn thành thử thách: ${hw.challenge}'
                        : '🏆 Thử thách của bố mẹ: làm xong để nhận «${hw.challenge}»',
                    fg: C.warn,
                    bg: C.warnBg,
                  ),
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
