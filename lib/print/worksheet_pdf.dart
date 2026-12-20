import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart'
    show Column, CrossAxisAlignment, MainAxisSize, Widget, SizedBox, Text, TextStyle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../api/models.dart';
import '../util/render_widget.dart';
import '../widgets/geometry.dart';
import '../widgets/rich_text.dart';

/// A homework set as an A4 worksheet to do on paper: every question in a numbered box with room
/// for working and an "Đáp số" line, and on every page a QR code
/// `hoccung:hw:<homework id>:<first>-<last>` naming the set and the question numbers on that
/// page, so a photo of the page can be matched to its questions (see the backend's
/// app/learning/handwriting.py).
Future<Uint8List> buildWorksheetPdf(Homework hw, {required String learnerName}) async {
  final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/BeVietnamPro-Regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/BeVietnamPro-Bold.ttf'));
  final theme = pw.ThemeData.withFont(base: regular, bold: bold);

  const pageFormat = PdfPageFormat.a4;
  const margin = 36.0;
  const contentWidth = 595.28 - 2 * margin;
  const headerHeight = 96.0;
  const footerHeight = 34.0;
  const available = 841.89 - 2 * margin - headerHeight - footerHeight;

  // Each question drawn as the app draws it (TeX, choices, graphs), as a sharp picture.
  final blocks = <_Block>[];
  for (final (i, item) in hw.items.indexed) {
    final (png, size) = await renderWidgetToPng(_questionWidget(item), width: contentWidth - 16);
    var imgH = size.height;
    var imgW = size.width;
    final box = item.kind == 'choice'
        ? 0.0
        : item.steps
        ? 150.0
        : item.kind == 'text'
        ? 0.0
        : 70.0;
    const fixed = 18 + 8 + 30 + 16; // label, gaps, "Đáp số" line, space after
    if (imgH + box + fixed > available) {
      final k = (available - box - fixed) / imgH;
      imgH *= k;
      imgW *= k;
    }
    blocks.add(_Block(i + 1, item, png, imgW, imgH, box, imgH + box + fixed));
  }

  // Fill pages in order; a question never splits across pages.
  final pages = <List<_Block>>[];
  var used = available + 1;
  for (final b in blocks) {
    if (used + b.height > available) {
      pages.add([]);
      used = 0;
    }
    pages.last.add(b);
    used += b.height;
  }

  final doc = pw.Document(title: hw.title, author: 'Học cùng', theme: theme);
  for (final (p, page) in pages.indexed) {
    final code = 'hoccung:hw:${hw.id}:${page.first.number}-${page.last.number}';
    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        margin: const pw.EdgeInsets.all(margin),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            _header(hw, learnerName, code, p + 1, pages.length),
            for (final b in page) _question(b),
            pw.Spacer(),
            _footer(p + 1, pages.length),
          ],
        ),
      ),
    );
  }
  return doc.save();
}

class _Block {
  _Block(this.number, this.item, this.png, this.width, this.imageHeight, this.box, this.height);

  final int number;
  final Item item;
  final Uint8List png;
  final double width;
  final double imageHeight;
  final double box;
  final double height;
}

const _violet = PdfColor.fromInt(0xFF7C3AED);
const _line = PdfColor.fromInt(0xFFD4D4D8);
const _sub = PdfColor.fromInt(0xFF52525B);

Widget _questionWidget(Item item) => Column(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    RichMath(item.prompt, fontSize: 15),
    if (item.figure != null) ...[
      const SizedBox(height: 6),
      SizedBox(width: 340, child: Geometry(spec: item.figure!)),
    ],
    if (item.choices != null)
      for (final (i, c) in item.choices!.indexed) ...[
        const SizedBox(height: 4),
        RichMath('**${'ABCDEF'[i]}.** $c', fontSize: 15),
      ],
    if (item.answerFormat != null && item.kind != 'choice') ...[
      const SizedBox(height: 4),
      Text(
        'Gợi ý định dạng: ${item.answerFormat}',
        style: const TextStyle(fontSize: 12, color: Color(0xFF52525B)),
      ),
    ],
  ],
);

pw.Widget _header(Homework hw, String learnerName, String code, int page, int pages) => pw.SizedBox(
  height: 96,
  child: pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'HỌC CÙNG · PHIẾU BÀI TẬP',
              style: pw.TextStyle(
                color: _violet,
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 1,
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Text(hw.title, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold), maxLines: 2),
            pw.SizedBox(height: 8),
            pw.Text(
              'Họ tên: $learnerName        Ngày làm: ......./......./...........',
              style: const pw.TextStyle(fontSize: 11),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              'Làm vào khung của từng câu, ghi kết quả cuối ở dòng "Đáp số".',
              style: const pw.TextStyle(fontSize: 9, color: _sub),
            ),
          ],
        ),
      ),
      pw.SizedBox(width: 12),
      pw.Column(
        children: [
          pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: code, width: 70, height: 70, drawText: false),
          pw.SizedBox(height: 3),
          pw.Text('Trang $page/$pages', style: const pw.TextStyle(fontSize: 8, color: _sub)),
        ],
      ),
    ],
  ),
);

pw.Widget _question(_Block b) {
  final choice = b.item.kind == 'choice';
  return pw.Container(
    margin: const pw.EdgeInsets.only(bottom: 16),
    padding: const pw.EdgeInsets.all(8),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: _line, width: 0.8),
      borderRadius: pw.BorderRadius.circular(6),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text('Câu ${b.number}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
        pw.SizedBox(height: 4),
        pw.Image(pw.MemoryImage(b.png), width: b.width, height: b.imageHeight),
        if (b.box > 0) ...[
          pw.SizedBox(height: 6),
          pw.Container(
            width: double.infinity,
            height: b.box,
            padding: const pw.EdgeInsets.all(4),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: _line, width: 0.6, style: pw.BorderStyle.dashed),
            ),
            child: pw.Text('Bài làm', style: const pw.TextStyle(fontSize: 8, color: _sub)),
          ),
        ],
        pw.SizedBox(height: 10),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text(
              choice ? 'Đáp số (viết chữ cái): ' : 'Đáp số: ',
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
            ),
            pw.Expanded(
              child: pw.Container(
                height: 14,
                decoration: const pw.BoxDecoration(
                  border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey600, width: 0.8)),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

pw.Widget _footer(int page, int pages) => pw.Container(
  height: 34,
  padding: const pw.EdgeInsets.only(top: 8),
  decoration: const pw.BoxDecoration(
    border: pw.Border(top: pw.BorderSide(color: _line, width: 0.6)),
  ),
  child: pw.Row(
    children: [
      pw.Expanded(
        child: pw.Text(
          'Làm xong: mở Học cùng › Bài tập › Chụp bài làm. Chụp thẳng cả trang, thấy rõ mã QR ở góc.',
          style: const pw.TextStyle(fontSize: 8.5, color: _sub),
        ),
      ),
      pw.Text('$page/$pages', style: const pw.TextStyle(fontSize: 8.5, color: _sub)),
    ],
  ),
);
