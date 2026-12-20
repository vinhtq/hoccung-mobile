import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// The tutor's {"type":"geometry"} visual: named points, segments, polygons and circles (system
/// prompt, "Visuals"). The AI gives coordinates; this code draws them, y pointing up, both axes on
/// the same scale so a square stays square.
class GeometrySpec {
  GeometrySpec.fromJson(Map<String, dynamic> j)
    : points = {
        for (final e in ((j['points'] as Map?) ?? const {}).entries.take(26))
          if (e.value is List && (e.value as List).length == 2 && (e.value as List).every((v) => v is num))
            e.key.toString(): Offset(
              ((e.value as List)[0] as num).toDouble(),
              ((e.value as List)[1] as num).toDouble(),
            ),
      },
      segments = [
        for (final s in ((j['segments'] as List?) ?? const []).take(60))
          if (s is List && s.length == 2) (s[0].toString(), s[1].toString()),
      ],
      polygons = [
        for (final p in ((j['polygons'] as List?) ?? const []).take(8))
          if (p is List && p.length >= 3) p.map((v) => v.toString()).toList(),
      ],
      circles = [
        for (final c in ((j['circles'] as List?) ?? const []).take(4))
          if (c is Map && c['center'] is String && c['r'] is num)
            (center: c['center'] as String, r: (c['r'] as num).toDouble()),
      ],
      showLabels = j['labels'] != false;

  final Map<String, Offset> points;
  final List<(String, String)> segments;
  final List<List<String>> polygons;
  final List<({String center, double r})> circles;
  final bool showLabels;
}

class Geometry extends StatelessWidget {
  const Geometry({super.key, required this.spec});

  final GeometrySpec spec;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: C.line),
    ),
    child: Semantics(
      label: 'Hình vẽ',
      child: AspectRatio(
        aspectRatio: 520 / 360,
        child: CustomPaint(painter: _GeometryPainter(spec)),
      ),
    ),
  );
}

class _GeometryPainter extends CustomPainter {
  _GeometryPainter(this.spec);

  final GeometrySpec spec;

  @override
  void paint(Canvas canvas, Size size) {
    final pts = spec.points;
    if (pts.isEmpty) return;
    // Bounds: every point, plus the circles' extents.
    var x0 = double.infinity, y0 = double.infinity, x1 = -double.infinity, y1 = -double.infinity;
    void grow(double x, double y) {
      x0 = math.min(x0, x);
      y0 = math.min(y0, y);
      x1 = math.max(x1, x);
      y1 = math.max(y1, y);
    }

    for (final p in pts.values) {
      grow(p.dx, p.dy);
    }
    for (final c in spec.circles) {
      final o = pts[c.center];
      if (o != null) {
        grow(o.dx - c.r, o.dy - c.r);
        grow(o.dx + c.r, o.dy + c.r);
      }
    }
    final w = math.max(x1 - x0, 1e-6), h = math.max(y1 - y0, 1e-6);
    const pad = 30.0;
    final scale = math.min((size.width - 2 * pad) / w, (size.height - 2 * pad) / h);
    final ox = (size.width - w * scale) / 2, oy = (size.height - h * scale) / 2;
    Offset at(Offset p) => Offset(ox + (p.dx - x0) * scale, size.height - oy - (p.dy - y0) * scale);

    final fill = Paint()..color = C.violet.withValues(alpha: 0.07);
    final line = Paint()
      ..color = C.violet
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final poly in spec.polygons) {
      final ps = [for (final n in poly) ?pts[n]];
      if (ps.length < 3) continue;
      final path = Path()..moveTo(at(ps.first).dx, at(ps.first).dy);
      for (final p in ps.skip(1)) {
        path.lineTo(at(p).dx, at(p).dy);
      }
      path.close();
      canvas.drawPath(path, fill);
      canvas.drawPath(path, line);
    }
    for (final (a, b) in spec.segments) {
      final pa = pts[a], pb = pts[b];
      if (pa != null && pb != null) canvas.drawLine(at(pa), at(pb), line);
    }
    for (final c in spec.circles) {
      final o = pts[c.center];
      if (o != null) canvas.drawCircle(at(o), c.r * scale, line);
    }

    // Points and their names, pushed away from the figure's centre so they don't sit on a line.
    final mid = at(Offset((x0 + x1) / 2, (y0 + y1) / 2));
    for (final e in pts.entries) {
      final p = at(e.value);
      canvas.drawCircle(p, 4.5, Paint()..color = C.magenta);
      if (!spec.showLabels) continue;
      final tp = TextPainter(
        text: TextSpan(
          text: e.key,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: C.ink,
            fontFamily: 'BeVietnamPro',
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      var dir = p - mid;
      dir = dir.distance < 1 ? const Offset(0, -1) : dir / dir.distance;
      final c = p + dir * 16;
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_GeometryPainter old) => old.spec != spec;
}
