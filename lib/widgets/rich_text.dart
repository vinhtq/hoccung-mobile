import 'dart:convert';

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'geometry.dart';
import 'graph.dart';
import 'motion.dart';

final _visual = RegExp(r'```visual\s*\n([\s\S]*?)```');
final _suggest = RegExp(r'```suggest\s*\n([\s\S]*?)```');
final _goal = RegExp(r'```goal\s*\n([\s\S]*?)```');
final _summary = RegExp(r'```summary\s*\n([\s\S]*?)```');

/// The session goal the tutor set (system prompt, "A goal for the session").
typedef Goal = ({String title, int steps, int done});
typedef Summary = ({List<String> learned, List<String> review, String next});

List<String> _strings(Object? v, int n) => [
  if (v is List)
    for (final x in v)
      if (x is String && x.trim().isNotEmpty) x.trim(),
].take(n).toList();

/// The last goal block of a message, or null.
Goal? goalOf(String text) {
  Goal? goal;
  for (final m in _goal.allMatches(text)) {
    try {
      final g = jsonDecode(m[1]!);
      final steps = (g['steps'] as num?)?.round() ?? 0;
      if (g['title'] is String && steps >= 1 && steps <= 8) {
        final title = g['title'] as String;
        goal = (
          title: title.length > 60 ? title.substring(0, 60) : title,
          steps: steps,
          done: ((g['done'] as num?)?.round() ?? 0).clamp(0, steps),
        );
      }
    } catch (_) {} // half-streamed
  }
  return goal;
}

Summary? summaryOf(String text) {
  for (final m in _summary.allMatches(text)) {
    try {
      final j = jsonDecode(m[1]!);
      final learned = _strings(j['learned'], 3);
      if (learned.isNotEmpty) {
        return (
          learned: learned,
          review: _strings(j['review'], 2),
          next: j['next'] is String ? j['next'] as String : '',
        );
      }
    } catch (_) {}
  }
  return null;
}

/// A drawn visual: a graph, a figure, a clock or a motion animation.
Widget visualWidget(Object v) => switch (v) {
  GraphSpec() => Graph(spec: v),
  MotionSpec() => Motion(spec: v),
  _ => Geometry(spec: v),
};

/// The replies the tutor suggests the learner could tap next (system prompt, "Suggested replies").
List<String> suggestionsOf(String text) {
  final m = _suggest.firstMatch(text);
  if (m == null) return const [];
  try {
    final list = jsonDecode(m[1]!);
    if (list is! List) return const [];
    return [
      for (final s in list)
        if (s is String && s.trim().isNotEmpty) s.trim().length > 80 ? s.trim().substring(0, 80) : s.trim(),
    ].take(4).toList();
  } catch (_) {
    return const [];
  }
}

/// The model sometimes writes maths as \( … \) or \[ … \]; the renderer reads $ … $ and $$ … $$.
String texDollars(String text) => text
    .replaceAllMapped(RegExp(r'\\\[([\s\S]+?)\\\]'), (m) => '\$\$${m[1]}\$\$')
    .replaceAllMapped(RegExp(r'\\\(([\s\S]+?)\\\)'), (m) => '\$${m[1]}\$');

/// Splits a reply into text and the `visual` blocks the tutor appends (system prompt, "Visuals").
/// A visual is a [GraphSpec], a [GeometrySpec] or a [ClockSpec].
({String body, List<Object> visuals}) splitVisuals(String text) {
  final visuals = <Object>[];
  var body = texDollars(text).replaceAllMapped(_visual, (m) {
    try {
      final spec = jsonDecode(m[1]!);
      if (spec is Map<String, dynamic>) {
        if (spec['type'] == 'graph') visuals.add(GraphSpec.fromJson(spec));
        final figure = figureFromJson(spec);
        if (figure != null) visuals.add(figure);
        final motion = MotionSpec.tryParse(spec);
        if (motion != null) visuals.add(motion);
      }
    } catch (_) {
      // half-streamed or invalid JSON: hide it
    }
    return '';
  });
  body = body.replaceAll(_suggest, '').replaceAll(_goal, '').replaceAll(_summary, '');
  // While streaming, hide an unfinished visual or suggestions block, or the start of its fence.
  for (final fence in ['```visual', '```suggest', '```goal', '```summary']) {
    final open = body.indexOf(fence);
    if (open >= 0) body = body.substring(0, open);
  }
  body = body.replaceFirst(RegExp(r'\n`{1,3}[a-z]*\s*$'), '');
  return (body: body, visuals: visuals);
}

/// $$…$$ (display) and $…$ (inline) maths, read before Markdown escapes so TeX backslashes survive.
class _MathSyntax extends md.InlineSyntax {
  _MathSyntax() : super(r'\$\$([\s\S]+?)\$\$|\$([^\$\n]+?)\$');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final display = match[1] != null;
    final el = md.Element.text('math', (match[1] ?? match[2])!.trim());
    if (display) el.attributes['display'] = '1';
    parser.addNode(el);
    return true;
  }
}

class _MathBuilder extends MarkdownElementBuilder {
  _MathBuilder(this.fontSize);
  final double fontSize;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final display = element.attributes['display'] == '1';
    final math = Math.tex(
      element.textContent,
      mathStyle: display ? MathStyle.display : MathStyle.text,
      textStyle: (parentStyle ?? const TextStyle()).copyWith(fontSize: fontSize),
      onErrorFallback: (e) => Text(element.textContent, style: parentStyle),
    );
    if (!display) return math;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: math),
    );
  }
}

/// Tutor replies and question prompts: Markdown with KaTeX-style maths and drawn graphs.
class RichMath extends StatelessWidget {
  const RichMath(this.text, {super.key, this.fontSize = 16, this.bold = false});

  final String text;
  final double fontSize;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final (:body, :visuals) = splitVisuals(text);
    final base = TextStyle(
      fontSize: fontSize,
      height: 1.55,
      color: C.ink,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
      fontFamily: 'BeVietnamPro',
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MarkdownBody(
          data: body,
          selectable: false,
          extensionSet: md.ExtensionSet(md.ExtensionSet.gitHubFlavored.blockSyntaxes, [
            _MathSyntax(),
            ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          ]),
          builders: {'math': _MathBuilder(fontSize)},
          styleSheet: MarkdownStyleSheet(
            p: base,
            listBullet: base,
            strong: const TextStyle(fontWeight: FontWeight.w700),
            code: TextStyle(
              fontSize: fontSize * 0.92,
              backgroundColor: C.violet50,
              fontFamily: 'monospace',
              color: C.ink,
            ),
            // light: code blocks share the inline `code` text colour
            codeblockDecoration: BoxDecoration(
              color: C.violet50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: C.violet100),
            ),
            codeblockPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            blockSpacing: 8,
          ),
        ),
        for (final v in visuals) Padding(padding: const EdgeInsets.only(top: 12), child: visualWidget(v)),
        if (summaryOf(text) case final summary?) SummaryCard(summary),
      ],
    );
  }
}

/// The end-of-session card (system prompt, "A goal for the session, and a summary at the end").
class SummaryCard extends StatelessWidget {
  const SummaryCard(this.summary, {super.key});

  final Summary summary;

  @override
  Widget build(BuildContext context) {
    Widget list(List<String> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final x in items)
          Padding(
            padding: const EdgeInsets.only(left: 8, top: 2),
            child: Text('•  $x', style: const TextStyle(fontSize: 15, height: 1.4)),
          ),
      ],
    );
    const head = TextStyle(fontSize: 15, fontWeight: FontWeight.w700);
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: C.violet50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: C.violet100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '🎯 Tổng kết hôm nay',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: C.violet),
          ),
          const SizedBox(height: 8),
          const Text('Hôm nay bạn đã:', style: head),
          list(summary.learned),
          if (summary.review.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text('Ôn thêm một chút:', style: head),
            list(summary.review),
          ],
          if (summary.next.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('➡️ ${summary.next}', style: const TextStyle(fontSize: 14, color: C.sub)),
          ],
        ],
      ),
    );
  }
}
