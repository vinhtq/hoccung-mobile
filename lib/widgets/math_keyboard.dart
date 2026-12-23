import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// A key: what it shows, what it types, or an action.
class MKey {
  const MKey(this.label, {this.insert, this.action, this.wide = false});
  final String label;
  final String? insert;

  /// back | left | right
  final String? action;
  final bool wide;
}

// Penpot "Làm bài · Biểu thức toán": a number pad on the left, maths symbols on the right. Every
// symbol is read by the grader's normalize() (−, ×, ÷, √, π, ≤, ≥, ≠, the decimal comma).
const _numbers = [
  [MKey('7'), MKey('8'), MKey('9'), MKey('÷')],
  [MKey('4'), MKey('5'), MKey('6'), MKey('×')],
  [MKey('1'), MKey('2'), MKey('3'), MKey('−')],
  [MKey('0'), MKey(','), MKey('='), MKey('+')],
];
const _symbols = [
  [MKey('('), MKey(')'), MKey('x'), MKey('y')],
  [MKey('x²', insert: '^2'), MKey('xⁿ', insert: '^'), MKey('√', insert: '√('), MKey('|x|', insert: '||')],
  [MKey('<'), MKey('>'), MKey('≤'), MKey('≥')],
  [MKey('π'), MKey('xóa', action: 'back'), MKey('←', action: 'left'), MKey('→', action: 'right')],
];
const _extra = [
  MKey(';'),
  MKey(':'),
  MKey('/'),
  MKey('≠'),
  MKey('vô nghiệm', insert: 'vô nghiệm', wide: true),
  MKey('hoặc', insert: ' hoặc ', wide: true),
];

/// Applies a key to a text field's value at its caret.
void applyKey(TextEditingController c, MKey k) {
  final v = c.text;
  var sel = c.selection;
  if (!sel.isValid) sel = TextSelection.collapsed(offset: v.length);
  final start = sel.start;
  final end = sel.end;
  if (k.action == null) {
    final ins = k.insert ?? k.label;
    // "||" puts the caret inside
    final back = ins == '||' ? 1 : 0;
    c.value = TextEditingValue(
      text: v.replaceRange(start, end, ins),
      selection: TextSelection.collapsed(offset: start + ins.length - back),
    );
  } else if (k.action == 'left') {
    c.selection = TextSelection.collapsed(offset: (start - 1).clamp(0, v.length));
  } else if (k.action == 'right') {
    c.selection = TextSelection.collapsed(offset: (end + 1).clamp(0, v.length));
  } else if (start != end) {
    c.value = TextEditingValue(
      text: v.replaceRange(start, end, ''),
      selection: TextSelection.collapsed(offset: start),
    );
  } else if (start > 0) {
    c.value = TextEditingValue(
      text: v.replaceRange(start - 1, start, ''),
      selection: TextSelection.collapsed(offset: start - 1),
    );
  }
}

/// Which keys a question needs. Young learners get only what the question can use (no π or xⁿ for
/// "54 + 7").
enum MathPad {
  /// Primary school, the answer is a number: digits only ("/" from lớp 4, comma from lớp 5).
  number,

  /// Primary school, other answers (comparisons, expressions): digits and + − × ÷ = < > ( ).
  primary,

  /// Lớp 6 and up: every key.
  full;

  /// From the question: its skill code starts with the subject letter and the grade ("m2.").
  static MathPad forItem({required String skill, required String kind}) {
    final grade = int.tryParse(RegExp(r'^m(\d+)\.').firstMatch(skill)?.group(1) ?? '');
    if (grade == null || grade >= 6) return full;
    return kind == 'number' || kind == 'time' ? number : primary;
  }

  /// What the pad already types, so an extra key is only added when the pad lacks it.
  Set<String> types(int grade) => switch (this) {
    number => {for (var d = 0; d < 10; d++) '$d', if (grade >= 5) ',', if (grade >= 4) '/'},
    primary => {
      for (final r in _numbers)
        for (final k in r) k.insert ?? k.label,
      '(',
      ')',
      '<',
      '>',
      '/',
    },
    full => {
      for (final r in [..._numbers, ..._symbols, _extra])
        for (final k in r) k.insert ?? k.label,
    },
  };

  static int gradeOf(String skill) =>
      int.tryParse(RegExp(r'^m(\d+)\.').firstMatch(skill)?.group(1) ?? '') ?? 12;
}

const _back = MKey('xóa', action: 'back');
const _left = MKey('←', action: 'left');
const _right = MKey('→', action: 'right');

/// On-screen maths keys for tablets (the system keyboard stays hidden for maths answers).
class MathKeyboard extends StatelessWidget {
  const MathKeyboard({
    super.key,
    required this.onKey,
    this.enabled = true,
    this.pad = MathPad.full,
    this.grade = 12,
    this.extra = const [],
  });

  final void Function(MKey) onKey;
  final bool enabled;
  final MathPad pad;

  /// Keys this question needs that the pad may lack ("giờ", "phút", "cm²"): a row above the pad.
  final List<MKey> extra;

  /// The question's grade, for the small differences inside a pad (decimal comma, fractions).
  final int grade;

  @override
  Widget build(BuildContext context) {
    Widget row(List<MKey> keys, Color bg) => Row(
      children: [
        for (final (i, k) in keys.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            flex: k.wide ? 2 : 1,
            child: _Key(k, bg: bg, onKey: enabled ? onKey : null),
          ),
        ],
      ],
    );
    Widget block(List<List<MKey>> rows, Color bg) => Column(
      children: [
        for (final (i, r) in rows.indexed) ...[if (i > 0) const SizedBox(height: 8), row(r, bg)],
      ],
    );
    final have = pad.types(grade);
    final more = [
      for (final k in extra)
        if (!have.contains(k.insert ?? k.label)) k,
    ];
    final Widget pads = switch (pad) {
      MathPad.number => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: block([
              const [MKey('7'), MKey('8'), MKey('9')],
              const [MKey('4'), MKey('5'), MKey('6')],
              const [MKey('1'), MKey('2'), MKey('3')],
              [const MKey('0', wide: true), if (grade >= 5) const MKey(',') else const MKey('')],
            ], Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: block([
              const [_back],
              const [_left],
              const [_right],
              [if (grade >= 4) const MKey('/') else const MKey('')],
            ], C.keySoft),
          ),
        ],
      ),
      MathPad.primary => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: block(_numbers, Colors.white)),
          const SizedBox(width: 12),
          Expanded(
            child: block(const [
              [MKey('('), MKey(')')],
              [MKey('<'), MKey('>')],
              [_back, MKey('/')],
              [_left, _right],
            ], C.keySoft),
          ),
        ],
      ),
      MathPad.full => Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: block(_numbers, Colors.white)),
              const SizedBox(width: 12),
              Expanded(child: block(_symbols, C.keySoft)),
            ],
          ),
          const SizedBox(height: 12),
          row(_extra, C.keySoft),
        ],
      ),
    };
    final Widget keys = more.isEmpty
        ? pads
        : Column(children: [row(more.take(6).toList(), C.violet50), const SizedBox(height: 12), pads]);
    return Semantics(
      label: 'Bàn phím toán',
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: C.keyPad, borderRadius: BorderRadius.circular(20)),
        // The small pads stay a comfortable size on a wide tablet.
        child: pad == MathPad.full
            ? keys
            : Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: pad == MathPad.number ? 520 : 760),
                  child: keys,
                ),
              ),
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key(this.k, {required this.bg, required this.onKey});

  final MKey k;
  final Color bg;
  final void Function(MKey)? onKey;

  @override
  Widget build(BuildContext context) => k.label.isEmpty && k.action == null
      // An empty slot keeps the grid even.
      ? const SizedBox(height: 52)
      : Material(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          elevation: 0,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            canRequestFocus: false, // keep focus (and the caret) in the answer field
            onTap: onKey == null ? null : () => onKey!(k),
            child: SizedBox(
              height: 52,
              child: Center(
                child: k.action == 'back'
                    ? const Icon(Icons.backspace_outlined, color: C.bad, semanticLabel: 'Xóa')
                    : Text(
                        k.label,
                        style: TextStyle(
                          fontSize: k.label.length > 2 ? 14 : 20,
                          fontWeight: FontWeight.w600,
                          color: C.ink,
                        ),
                      ),
              ),
            ),
          ),
        );
}
