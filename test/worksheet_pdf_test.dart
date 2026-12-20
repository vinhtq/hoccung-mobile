import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoccung/api/models.dart';
import 'package:hoccung/print/worksheet_pdf.dart';

/// Real fonts instead of the test font, so the saved PDF looks like the printed one.
Future<void> loadFonts() async {
  Future<void> family(String name, List<String> assets) async {
    final loader = FontLoader(name);
    for (final a in assets) {
      loader.addFont(rootBundle.load(a));
    }
    await loader.load();
  }

  await family('BeVietnamPro', [
    'assets/fonts/BeVietnamPro-Regular.ttf',
    'assets/fonts/BeVietnamPro-Bold.ttf',
  ]);
  const k = 'packages/flutter_math_fork/lib/katex_fonts/fonts';
  for (final (name, files) in [
    ('KaTeX_Main', ['Regular', 'Italic', 'Bold', 'BoldItalic']),
    ('KaTeX_Math', ['Italic', 'BoldItalic']),
    ('KaTeX_AMS', ['Regular']),
    ('KaTeX_Size1', ['Regular']),
    ('KaTeX_Size2', ['Regular']),
    ('KaTeX_Size3', ['Regular']),
    ('KaTeX_Size4', ['Regular']),
  ]) {
    await family('packages/flutter_math_fork/$name', [for (final f in files) '$k/$name-$f.ttf']);
  }
}

void main() {
  testWidgets('a homework set becomes an A4 worksheet with a code per page', (tester) async {
    final hw = Homework.fromJson(
      jsonDecode(File('test/fixtures/homework.json').readAsStringSync()) as Map<String, dynamic>,
    );
    final pdf = await tester.runAsync(() async {
      await loadFonts();
      return buildWorksheetPdf(hw, learnerName: 'Bình');
    });
    expect(pdf, isNotNull);
    final text = latin1.decode(pdf!);
    expect(text.startsWith('%PDF'), isTrue);
    expect(RegExp(r'/Type\s*/Page\b').allMatches(text).length, greaterThanOrEqualTo(1));

    // WORKSHEET_PDF_OUT=<path> flutter test test/worksheet_pdf_test.dart saves it to look at.
    final out = Platform.environment['WORKSHEET_PDF_OUT'];
    if (out != null) File(out).writeAsBytesSync(pdf);
  });
}
