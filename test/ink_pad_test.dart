import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoccung/widgets/ink_pad.dart';
import 'package:material_ui/material_ui.dart';

Future<void> stroke(
  WidgetTester tester,
  Offset from,
  PointerDeviceKind kind, {
  int buttons = kPrimaryButton,
}) async {
  final g = await tester.startGesture(from, kind: kind, buttons: buttons);
  for (var i = 1; i <= 5; i++) {
    await g.moveTo(from + Offset(i * 12.0, i * 4.0));
  }
  await g.up();
  await tester.pump();
}

void main() {
  testWidgets('pen draws, then fingers are ignored; eraser, undo and clear work', (tester) async {
    final ink = InkController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              Padding(
                padding: const EdgeInsets.all(20),
                child: InkPad(controller: ink),
              ),
              const SizedBox(height: 2000),
            ],
          ),
        ),
      ),
    );
    final pad = tester.getTopLeft(find.byType(InkPad));

    // A finger draws while no pen has been used (and the page does not scroll).
    await stroke(tester, pad + const Offset(30, 60), PointerDeviceKind.touch);
    expect(ink.strokes, hasLength(1));
    expect(tester.getTopLeft(find.byType(InkPad)), pad);

    await stroke(tester, pad + const Offset(30, 140), PointerDeviceKind.stylus);
    expect(ink.strokes, hasLength(2));

    // After the pen, a resting hand draws nothing.
    await stroke(tester, pad + const Offset(200, 100), PointerDeviceKind.touch);
    expect(ink.strokes, hasLength(2));

    // The eraser end removes the stroke it touches.
    await stroke(tester, pad + const Offset(30, 140), PointerDeviceKind.invertedStylus);
    expect(ink.strokes, hasLength(1));

    final png = await tester.runAsync(() => ink.toPng());
    expect(png, isNotNull);
    expect(png!.sublist(1, 4), 'PNG'.codeUnits);

    ink.undo();
    expect(ink.isEmpty, isTrue);
    expect(await tester.runAsync(() => ink.toPng()), isNull);

    await stroke(tester, pad + const Offset(30, 60), PointerDeviceKind.stylus);
    ink.clear();
    expect(ink.isEmpty, isTrue);
  });
}
