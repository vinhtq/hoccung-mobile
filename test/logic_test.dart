import 'package:flutter_test/flutter_test.dart';
import 'package:hoccung/util/expr.dart';
import 'package:hoccung/widgets/math_keyboard.dart';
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
    expect(r.visuals.first.exprs, ['x^2']);
    expect(r.body, isNot(contains('visual')));
    expect(splitVisuals('A ```visual\n{"type":').body, 'A ');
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
}
