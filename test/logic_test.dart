import 'package:flutter_test/flutter_test.dart';
import 'package:hoccung/api/models.dart';
import 'package:hoccung/screens/homework_screen.dart';
import 'package:hoccung/util/expr.dart';
import 'package:hoccung/util/voice.dart';
import 'package:hoccung/widgets/geometry.dart';
import 'package:hoccung/widgets/graph.dart';
import 'package:hoccung/widgets/math_keyboard.dart';
import 'package:hoccung/widgets/motion.dart';
import 'package:hoccung/widgets/rich_text.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('compileExpr', () {
    test('powers, implicit multiplication, functions', () {
      expect(compileExpr('x^2 - 4')(3), 5);
      expect(compileExpr('2x + 1')(2), 5);
      expect(compileExpr('3(x+1)')(1), 6);
      expect(compileExpr('x**3')(2), 8);
      expect(compileExpr('sqrt(x)')(9), 3);
      expect(compileExpr('-x^2')(3), -9);
      expect(compileExpr('2 pi')(0), closeTo(6.2832, 1e-4));
      expect(compileExpr('sin x')(0), 0);
    });

    test('rejects what it does not understand', () {
      expect(() => compileExpr('x; drop'), throwsFormatException);
      expect(() => compileExpr('(x+1'), throwsFormatException);
      expect(() => compileExpr('foo(x)'), throwsFormatException);
    });
  });

  test('splitVisuals takes graphs out of the text and hides half-streamed ones', () {
    final r = splitVisuals('Xem đồ thị:\n```visual\n{"type":"graph","expr":"x^2"}\n```\nHết.');
    expect(r.visuals, hasLength(1));
    expect((r.visuals.first as GraphSpec).exprs, ['x^2']);
    expect(r.body, isNot(contains('visual')));
    expect(splitVisuals('A ```visual\n{"type":').body, 'A ');
  });

  test('maths written as \\( \\) or \\[ \\] is read as dollars', () {
    expect(texDollars(r'Tính \(47+28=\ ?\) nhé'), r'Tính $47+28=\ ?$ nhé');
    expect(texDollars(r'\[x^2\]'), r'$$x^2$$');
    expect(texDollars(r'giá $5 và \(a\)'), r'giá $5 và $a$');
  });

  testWidgets('a geometry visual becomes a drawn figure', (tester) async {
    const reply =
        'Đếm xem nhé:\n```visual\n{"type":"geometry","points":{"A":[0,0],"B":[4,0],"C":[4,4],"D":[0,4]},'
        '"polygons":[["A","B","C","D"]],"segments":[["A","C"],["X","A"]]}\n```';
    final r = splitVisuals(reply);
    final g = r.visuals.single as GeometrySpec;
    expect(g.points.keys, ['A', 'B', 'C', 'D']);
    expect(g.segments, [('A', 'C'), ('X', 'A')]); // an unknown point is skipped when drawing
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(width: 520, child: Geometry(spec: g)),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Hình vẽ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('figures of questions: side labels, right angles and clocks', (tester) async {
    final tri =
        figureFromJson({
              'type': 'geometry',
              'points': {
                'A': [0, 3],
                'B': [0, 0],
                'C': [4, 0],
                'H': [2, 0],
              },
              'polygons': [
                ['A', 'B', 'C'],
              ],
              'dashed': [
                ['A', 'H'],
              ],
              'right_angles': [
                ['A', 'H', 'C'],
              ],
              'seg_labels': [
                ['B', 'C', '4 cm'],
              ],
              'hide': ['H'],
            })!
            as GeometrySpec;
    expect(tri.dashed, [('A', 'H')]);
    expect(tri.hidden, contains('H'));
    final clock = figureFromJson({'type': 'clock', 'hour': 3, 'minute': 30})! as ClockSpec;
    expect((clock.hour, clock.minute), (3, 30));
    expect(figureFromJson({'type': 'graph'}), isNull);
    expect(figureFromJson(null), isNull);
    for (final spec in [tri, clock]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(width: 400, child: Geometry(spec: spec)),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    }
  });

  group('applyKey', () {
    TextEditingController at(String text, int caret) =>
        TextEditingController(text: text)..selection = TextSelection.collapsed(offset: caret);

    test('inserts at the caret', () {
      final c = at('2x=6', 1);
      applyKey(c, const MKey('3'));
      expect(c.text, '23x=6');
      expect(c.selection.baseOffset, 2);
    });

    test('|x| puts the caret inside', () {
      final c = at('', 0);
      applyKey(c, const MKey('|x|', insert: '||'));
      expect(c.text, '||');
      expect(c.selection.baseOffset, 1);
    });

    test('backspace and arrows', () {
      final c = at('12', 2);
      applyKey(c, const MKey('xóa', action: 'back'));
      expect(c.text, '1');
      applyKey(c, const MKey('←', action: 'left'));
      expect(c.selection.baseOffset, 0);
      applyKey(c, const MKey('xóa', action: 'back'));
      expect(c.text, '1');
    });
  });

  group('suggested replies', () {
    const reply = 'Đúng rồi! Bạn thử bài này nhé?\n\n```suggest\n["Cho mình gợi ý", "Một bài khác"]\n```';
    test('become buttons and leave the text', () {
      expect(suggestionsOf(reply), ['Cho mình gợi ý', 'Một bài khác']);
      expect(splitVisuals(reply).body.trim(), 'Đúng rồi! Bạn thử bài này nhé?');
    });
    test('a half-streamed block is hidden and gives no buttons', () {
      const half = 'Đúng rồi!\n\n```sugg';
      expect(splitVisuals(half).body.trim(), 'Đúng rồi!');
      expect(suggestionsOf('Đúng rồi!\n\n```suggest\n["Cho mì'), isEmpty);
    });
  });

  test('read aloud: maths in words, no drawing specs or Markdown', () {
    final s = speakableText(
      '**Đúng rồi!** \$54 + 7 = 61\$ và \$\\frac{1}{2}\$.\n\n```visual\n{"type":"graph"}\n```\n```suggest\n["a"]\n```',
    );
    expect(s, 'Đúng rồi! 54 cộng 7 = 61 và 1 phần 2 .');
  });

  test('read aloud: English words go to an English voice', () {
    expect(speechParts('Nào mình cùng bắt đầu xem green là màu gì? The grass is ...'), [
      ('vi', 'Nào mình cùng bắt đầu xem'),
      ('en', 'green'),
      ('vi', 'là màu gì?'),
      ('en', 'The grass is ...'),
    ]);
    expect(speechParts('Đúng rồi! The cat is on the mat. Số to hơn là 8.'), [
      ('vi', 'Đúng rồi!'),
      ('en', 'The cat is on the mat.'),
      ('vi', 'Số to hơn là 8.'),
    ]);
    expect(speechParts('Con mèo tên Duy'), [('vi', 'Con mèo tên Duy')]);
  });

  test('read aloud: the best voice installed', () {
    final voices = [
      {'name': 'Linh', 'locale': 'vi-VN', 'quality': 'default'},
      {'name': 'Linh+', 'locale': 'vi-VN', 'quality': 'enhanced'},
      {'name': 'Daniel', 'locale': 'en-GB', 'quality': 'enhanced'},
      {'name': 'Samantha', 'locale': 'en-US', 'quality': 'enhanced'},
    ];
    expect(bestVoice(voices, 'vi')!['name'], 'Linh+');
    expect(bestVoice(voices, 'en')!['name'], 'Samantha');
    expect(bestVoice(voices, 'fr'), isNull);
  });

  test('keypad: a clock answer gets the number pad, extra keys only when the pad lacks them', () {
    expect(MathPad.forItem(skill: 'm2.clock', kind: 'time'), MathPad.number);
    final have = MathPad.number.types(2);
    expect(have.contains('5') && !have.contains(':') && !have.contains(','), isTrue);
    expect(MathPad.full.types(9).containsAll({'^2', '√(', '≠'}), isTrue);
  });

  test('homework list: time groups by when a set was made or finished', () {
    HomeworkSummary hw(String created, {String? finished}) => HomeworkSummary.fromJson({
      'id': 'h',
      'title': 't',
      'subject': 'math',
      'due_at': created,
      'created_at': created,
      'finished_at': finished,
      'total': 3,
      'done': 0,
      'solved': 0,
      'status': 'open',
    });
    final today = DateTime(2026, 12, 23); // a Wednesday
    expect(homeworkGroup(hw('2026-12-21T09:00:00'), 'all', today), 'Tuần này');
    expect(homeworkGroup(hw('2026-12-15T09:00:00'), 'all', today), 'Tuần trước');
    expect(homeworkGroup(hw('2026-12-02T09:00:00'), 'all', today), 'Đầu tháng này');
    expect(homeworkGroup(hw('2026-10-02T09:00:00'), 'all', today), 'Tháng 10/2026');
    final finished = hw('2026-10-02T09:00:00', finished: '2026-12-22T09:00:00');
    expect(homeworkGroup(finished, 'done', today), 'Tuần này');
    expect(homeworkGroup(finished, 'open', today), isNull);
  });

  test('read aloud: emoji are not read', () {
    expect(speakableText('Hôm nay bạn vui phải không? ⭐😊👍🏽 ✨'), 'Hôm nay bạn vui phải không?');
    expect(speakableText('Chào Duy! 👋 Mình học nhé ❤️'), 'Chào Duy! Mình học nhé');
  });

  test('session goal, summary and motion blocks', () {
    const reply =
        'Mình bắt đầu nhé.\n\n```goal\n{"title": "Chu kì và tần số", "steps": 3, "done": 1}\n```\n\n'
        '```summary\n{"learned": ["f = 1/T"], "review": ["Pha"], "next": "Tần số góc"}\n```\n\n'
        '```visual\n{"type": "motion", "kind": "pendulum", "period": 0.4}\n```\n\n'
        '```suggest\n["Bắt đầu thôi!", "Cho mình bài tập luôn"]\n```';
    expect(goalOf(reply), (title: 'Chu kì và tần số', steps: 3, done: 1));
    expect(summaryOf(reply)?.learned, ['f = 1/T']);
    final split = splitVisuals(reply);
    expect(split.body.trim(), 'Mình bắt đầu nhé.');
    final motion = split.visuals.single as MotionSpec;
    expect(motion.kind, 'pendulum');
    expect(motion.shownPeriod, 1.5); // a fast swing is slowed down to be seen
    expect(suggestionsOf(reply), ['Bắt đầu thôi!', 'Cho mình bài tập luôn']);
    expect(goalOf('```goal\n{"title": "x", "steps": 0}\n```'), isNull);
    expect(MotionSpec.tryParse({'type': 'motion', 'kind': 'rocket'}), isNull);
  });

  testWidgets('every motion kind draws', (tester) async {
    for (final kind in MotionSpec.kinds) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Motion(spec: MotionSpec.tryParse({'type': 'motion', 'kind': kind})!)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    }
  });
}
