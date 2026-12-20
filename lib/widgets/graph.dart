import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../util/expr.dart';

/// The tutor's {"type":"graph"} visual (plan rule 3: the AI describes, our code draws).
class GraphSpec {
  GraphSpec.fromJson(Map<String, dynamic> j)
    : exprs = [
        ...((j['exprs'] as List?)?.cast<String>() ??
            (j['expr'] is String ? [j['expr'] as String] : <String>[])),
      ].take(4).toList(),
      xRange = _range(j['x_range']),
      marks = ((j['marks'] as List?) ?? const [])
          .take(8)
          .map(
            (m) =>
                (x: (m['x'] as num).toDouble(), y: (m['y'] as num).toDouble(), label: m['label'] as String?),
          )
          .toList();

  final List<String> exprs;
  final (double, double) xRange;
  final List<({double x, double y, String? label})> marks;

  static (double, double) _range(Object? v) {
    if (v is List && v.length == 2 && v[0] is num && v[1] is num && (v[1] as num) > (v[0] as num)) {
      return ((v[0] as num).toDouble(), (v[1] as num).toDouble());
    }
    return (-5, 5);
  }
}

const _colors = [C.violet, C.magenta, Color(0xFF0E7490), Color(0xFFC2410C)];

class Graph extends StatelessWidget {
  const Graph({super.key, required this.spec});

  final GraphSpec spec;

  @override
  Widget build(BuildContext context) {
    final (x0, x1) = spec.xRange;
    final series = <(String, List<Offset>)>[];
    final errors = <String>[];
    for (final src in spec.exprs) {
      try {
        final f = compileExpr(src);
        final pts = <Offset>[];
        for (var i = 0; i <= 400; i++) {
          final x = x0 + (x1 - x0) * i / 400;
          final y = f(x);
          if (y.isFinite) pts.add(Offset(x, y));
        }
        series.add((src, pts));
      } on FormatException catch (e) {
        errors.add('$src: ${e.message}');
      }
    }
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: C.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            label: 'Đồ thị hàm số',
            child: AspectRatio(
              aspectRatio: 520 / 340,
              child: CustomPaint(painter: _GraphPainter(series.map((s) => s.$2).toList(), spec, x0, x1)),
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 12,
            children: [
              for (final (i, s) in series.indexed)
                Text(
                  'y = ${s.$1}',
                  style: TextStyle(color: _colors[i % 4], fontSize: 12, fontWeight: FontWeight.w600),
                ),
              for (final e in errors)
                Text('Không vẽ được $e', style: const TextStyle(color: C.bad, fontSize: 12)),
            ],
          ),
        ],
      ),
    );
  }
}

double _niceStep(double span) {
  final raw = span / 8;
  final pow = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final n = raw / pow;
  return (n < 1.5
          ? 1
          : n < 3.5
          ? 2
          : n < 7.5
          ? 5
          : 10) *
      pow;
}

String _fmt(double v) {
  final r = double.parse(v.toStringAsFixed(4));
  return r == r.roundToDouble() ? r.toInt().toString() : r.toString();
}

class _GraphPainter extends CustomPainter {
  _GraphPainter(this.series, this.spec, this.x0, this.x1);

  final List<List<Offset>> series;
  final GraphSpec spec;
  final double x0;
  final double x1;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 32.0;
    final ys = [for (final s in series) ...s.map((p) => p.dy), ...spec.marks.map((m) => m.y)];
    var y0 = ys.isEmpty ? -5.0 : ys.reduce(math.min);
    var y1 = ys.isEmpty ? 5.0 : ys.reduce(math.max);
    // Keep steep curves readable: clip to a window around the middle of the values.
    final sorted = [...ys]..sort();
    if (sorted.length > 20) {
      y0 = math.max(y0, sorted[(sorted.length * 0.02).floor()] - 1);
      y1 = math.min(y1, sorted[(sorted.length * 0.98).floor()] + 1);
    }
    if (y1 - y0 < 1e-9) {
      y0 -= 1;
      y1 += 1;
    }
    final padY = (y1 - y0) * 0.08;
    y0 -= padY;
    y1 += padY;

    double sx(double x) => pad + (x - x0) / (x1 - x0) * (size.width - 2 * pad);
    double sy(double y) => size.height - pad - (y - y0) / (y1 - y0) * (size.height - 2 * pad);

    final grid = Paint()..color = const Color(0xFFEFEDF5);
    final axis = Paint()..color = const Color(0xFF9A97AD);
    void label(String t, Offset at, TextAlign align) {
      final tp = TextPainter(
        text: TextSpan(
          text: t,
          style: const TextStyle(fontSize: 10, color: C.sub, fontFamily: 'BeVietnamPro'),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final dx = align == TextAlign.center ? -tp.width / 2 : -tp.width;
      tp.paint(canvas, at + Offset(dx, -tp.height / 2));
    }

    final xs = _niceStep(x1 - x0);
    for (var v = (x0 / xs).ceil() * xs; v <= x1 + 1e-9; v += xs) {
      canvas.drawLine(Offset(sx(v), pad), Offset(sx(v), size.height - pad), grid);
      label(_fmt(v), Offset(sx(v), size.height - pad + 12), TextAlign.center);
    }
    final yst = _niceStep(y1 - y0);
    for (var v = (y0 / yst).ceil() * yst; v <= y1 + 1e-9; v += yst) {
      canvas.drawLine(Offset(pad, sy(v)), Offset(size.width - pad, sy(v)), grid);
      label(_fmt(v), Offset(pad - 6, sy(v)), TextAlign.right);
    }
    if (y0 <= 0 && y1 >= 0) canvas.drawLine(Offset(pad, sy(0)), Offset(size.width - pad, sy(0)), axis);
    if (x0 <= 0 && x1 >= 0) canvas.drawLine(Offset(sx(0), pad), Offset(sx(0), size.height - pad), axis);

    canvas.save();
    canvas.clipRect(Rect.fromLTRB(pad, pad, size.width - pad, size.height - pad));
    for (final (i, pts) in series.indexed) {
      if (pts.isEmpty) continue;
      final path = Path()..moveTo(sx(pts.first.dx), sy(pts.first.dy));
      for (final p in pts.skip(1)) {
        path.lineTo(sx(p.dx), sy(p.dy));
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = _colors[i % 4]
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round,
      );
    }
    canvas.restore();

    for (final m in spec.marks) {
      final c = Offset(sx(m.x), sy(m.y));
      canvas.drawCircle(c, 6, Paint()..color = Colors.white);
      canvas.drawCircle(c, 5, Paint()..color = C.magenta);
      if (m.label != null) {
        final tp = TextPainter(
          text: TextSpan(
            text: '${m.label} (${_fmt(m.x)}; ${_fmt(m.y)})',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.magenta),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, c + Offset(8, -8 - tp.height));
      }
    }
  }

  @override
  bool shouldRepaint(_GraphPainter old) => old.series != series || old.spec != spec;
}
