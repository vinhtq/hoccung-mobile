import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../theme.dart';

const maxTopics = 6;

/// What the learner asked for: no skills = Học cùng picks by progress.
typedef WorksheetRequest = ({int count, List<String> skills, String difficulty});

const _levels = {
  'auto': 'Theo tiến độ',
  'easy': 'Dễ',
  'medium': 'Vừa',
  'hard': 'Khó',
  'mixed': 'Từ dễ đến khó',
};

class TopicGroup {
  TopicGroup(this.key, this.title, this.topics, {this.status});
  final String key;
  final String title;
  final List<({String code, String name})> topics;
  final String? status; // current | upcoming | done (textbook chapters only)
}

/// Chapters of the learner's textbook, or, without book data, the skills of the learner's own grade
/// (of the nearest grade below when the subject has none for it yet).
List<TopicGroup> topicGroups(Book? book, List<({String code, String name, int grade})> skills, {int? grade}) {
  if (book != null && book.chapters.isNotEmpty) {
    return [
      for (final c in book.chapters)
        TopicGroup(c.code, 'Chương ${c.n}. ${c.name}', [
          for (final code in {
            for (final l in c.lessons)
              for (final s in l.skills) s.code,
          })
            (code: code, name: c.lessons.expand((l) => l.skills).firstWhere((s) => s.code == code).name),
        ], status: c.status),
    ];
  }
  final mine = grade ?? book?.grade ?? 12;
  final below = {for (final s in skills) s.grade}.where((g) => g <= mine);
  if (below.isEmpty) return [];
  final g = below.reduce((a, b) => a > b ? a : b);
  return [
    TopicGroup('grade-$g', 'Lớp $g', [
      for (final s in skills)
        if (s.grade == g) (code: s.code, name: s.name),
    ]),
  ];
}

/// Phiếu bài tập: Học cùng picks the questions, or the learner picks up to six topics (a whole
/// chapter, one or two lessons), how many questions and how hard.
class WorksheetDialog extends StatefulWidget {
  const WorksheetDialog({super.key, required this.groups, this.subject = 'Toán'});

  final List<TopicGroup> groups;
  final String subject;

  @override
  State<WorksheetDialog> createState() => _WorksheetDialogState();
}

class _WorksheetDialogState extends State<WorksheetDialog> {
  bool _topics = false;
  int _count = 10;
  String _difficulty = 'auto';
  String? _open;
  String? _note;

  @override
  void initState() {
    super.initState();
    final groups = widget.groups;
    _open = (groups.where((g) => g.status == 'current').firstOrNull ?? groups.firstOrNull)?.key;
  }

  /// Picks are kept per chapter: the "Ôn tập" chapters repeat earlier chapters' topics, and dropping
  /// one chapter must not drop what was picked in another.
  final List<(String, String)> _sel = []; // (chapter key, topic code)

  /// The topics to send, each once, in the order they were picked.
  List<String> get _picked => [
    for (final (i, (_, c)) in _sel.indexed)
      if (_sel.indexWhere((p) => p.$2 == c) == i) c,
  ];

  void _toggle(String group, List<String> codes) {
    setState(() {
      _note = null;
      if (codes.every((c) => _sel.contains((group, c)))) {
        _sel.removeWhere((p) => p.$1 == group && codes.contains(p.$2));
        return;
      }
      for (final c in codes) {
        if (_sel.contains((group, c))) continue;
        if (!_picked.contains(c) && _picked.length >= maxTopics) {
          _note = 'Một phiếu có tối đa $maxTopics chủ đề.';
          break;
        }
        _sel.add((group, c));
      }
    });
  }

  void _drop(String code) => setState(() {
    _note = null;
    _sel.removeWhere((p) => p.$2 == code);
  });

  String _name(String code) =>
      widget.groups.expand((g) => g.topics).where((t) => t.code == code).firstOrNull?.name ?? code;

  Widget _chip(String label, bool on, VoidCallback onTap) => ChoiceChip(
    label: Text(label),
    selected: on,
    onSelected: (_) => onTap(),
    selectedColor: C.violet,
    labelStyle: TextStyle(color: on ? Colors.white : C.ink, fontWeight: FontWeight.w600),
    showCheckmark: false,
  );

  @override
  Widget build(BuildContext context) {
    final groups = widget.groups;
    final current = groups.where((g) => g.status == 'current').firstOrNull;
    final before = current == null ? groups : groups.sublist(0, groups.indexOf(current));
    final previous = before.where((g) => g.status == 'done').lastOrNull;
    final ready = !_topics || _picked.isNotEmpty;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 48, vertical: 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tạo phiếu bài tập ${widget.subject}',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                children: [
                  _chip('Học cùng tự chọn', !_topics, () => setState(() => _topics = false)),
                  if (groups.isNotEmpty)
                    _chip('Tự chọn chủ đề', _topics, () => setState(() => _topics = true)),
                ],
              ),
              const SizedBox(height: 8),
              if (!_topics)
                const Text(
                  'Trộn chỗ bạn còn yếu, bài trên lớp tuần này và một ít ôn lại.',
                  style: TextStyle(color: C.sub),
                )
              else
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text('Đã chọn ${_picked.length}/$maxTopics', style: const TextStyle(color: C.sub)),
                          if (current != null)
                            TextButton(
                              onPressed: () => _toggle(current.key, [for (final t in current.topics) t.code]),
                              child: const Text('+ Chương đang học'),
                            ),
                          if (previous != null)
                            TextButton(
                              onPressed: () =>
                                  _toggle(previous.key, [for (final t in previous.topics) t.code]),
                              child: const Text('+ Ôn chương trước'),
                            ),
                        ],
                      ),
                      if (_picked.isNotEmpty)
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final c in _picked)
                              InputChip(
                                label: Text(_name(c)),
                                onDeleted: () => _drop(c),
                                backgroundColor: C.violet50,
                              ),
                          ],
                        ),
                      if (_note != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(_note!, style: const TextStyle(color: C.warn)),
                        ),
                      const SizedBox(height: 8),
                      Flexible(
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border.all(color: C.line),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: ListView(shrinkWrap: true, children: [for (final g in groups) ..._group(g)]),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              const Text('Số câu', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final n in const [5, 10, 15, 20])
                    _chip('$n câu', _count == n, () => setState(() => _count = n)),
                ],
              ),
              const SizedBox(height: 12),
              const Text('Độ khó', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final e in _levels.entries)
                    _chip(e.value, _difficulty == e.key, () => setState(() => _difficulty = e.key)),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Thôi')),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: C.violet),
                    onPressed: ready
                        ? () => Navigator.pop<WorksheetRequest>(context, (
                            count: _count,
                            skills: _topics ? _picked : <String>[],
                            difficulty: _difficulty,
                          ))
                        : null,
                    child: const Text('Tạo phiếu'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _group(TopicGroup g) {
    final all = g.topics.isNotEmpty && g.topics.every((t) => _sel.contains((g.key, t.code)));
    return [
      ListTile(
        dense: true,
        title: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: g.title),
              if (g.status == 'current')
                const TextSpan(
                  text: '  · Đang học',
                  style: TextStyle(color: C.violet, fontWeight: FontWeight.w700),
                ),
              if (g.status == 'upcoming')
                const TextSpan(
                  text: '  · Chưa học',
                  style: TextStyle(color: C.sub),
                ),
            ],
          ),
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
        onTap: () => setState(() => _open = _open == g.key ? null : g.key),
        trailing: TextButton(
          onPressed: () => _toggle(g.key, [for (final t in g.topics) t.code]),
          child: Text(all ? 'Bỏ cả chương' : 'Chọn cả chương'),
        ),
      ),
      if (_open == g.key)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final t in g.topics)
                FilterChip(
                  label: Text(t.name),
                  selected: _sel.contains((g.key, t.code)),
                  onSelected: (_) => _toggle(g.key, [t.code]),
                  selectedColor: C.violet50,
                  checkmarkColor: C.violet,
                ),
            ],
          ),
        ),
      const Divider(height: 1, color: C.line),
    ];
  }
}
