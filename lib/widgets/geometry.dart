import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// A figure: the tutor's {"type":"geometry"} visual (system prompt, "Visuals") and the figure under
/// a practice or homework question (item.figure). The data gives coordinates; this code draws them,
/// y pointing up, both axes on the same scale so a square stays square.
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
      segments = _pairs(j['segments']),
      dashed = _pairs(j['dashed']),
      arrows = _pairs(j['arrows']),
      polygons = [
        for (final p in ((j['polygons'] as List?) ?? const []).take(8))
          if (p is List && p.length >= 3) p.map((v) => v.toString()).toList(),
      ],
      circles = [
        for (final c in ((j['circles'] as List?) ?? const []).take(4))
          if (c is Map && c['center'] is String && c['r'] is num)
            (center: c['center'] as String, r: (c['r'] as num).toDouble()),
      ],
      rightAngles = [
        for (final r in ((j['right_angles'] as List?) ?? const []).take(8))
          if (r is List && r.length == 3) (r[0].toString(), r[1].toString(), r[2].toString()),
      ],
      segLabels = [
        for (final s in ((j['seg_labels'] as List?) ?? const []).take(12))
          if (s is List && s.length == 3) (s[0].toString(), s[1].toString(), s[2].toString()),
      ],
      hidden = {for (final h in (j['hide'] as List?) ?? const []) h.toString()},
      names = {
        for (final e in ((j['names'] as Map?) ?? const {}).entries) e.key.toString(): e.value.toString(),
      },
      showLabels = j['labels'] != false;

  static List<(String, String)> _pairs(Object? v) => [
    for (final s in ((v as List?) ?? const []).take(60))
      if (s is List && s.length == 2) (s[0].toString(), s[1].toString()),
  ];

  final Map<String, Offset> points;
  final List<(String, String)> segments;
  final List<(String, String)> dashed;
  final List<(String, String)> arrows;
  final List<List<String>> polygons;
  final List<({String center, double r})> circles;
  final List<(String, String, String)> rightAngles;
  final List<(String, String, String)> segLabels;
  final Set<String> hidden;
  final Map<String, String> names;
  final bool showLabels;
}

/// {"type":"clock","hour":3,"minute":30}: a clock face with two hands.
class ClockSpec {
  ClockSpec.fromJson(Map<String, dynamic> j)
    : hour = ((j['hour'] as num?) ?? 12).toInt() % 12,
      minute = ((j['minute'] as num?) ?? 0).toInt().clamp(0, 59);

  final int hour;
  final int minute;
}

/// A figure spec from JSON, or null when the type is unknown.
Object? figureFromJson(Object? j) {
  if (j is! Map<String, dynamic>) return null;
  return switch (j['type']) {
    'geometry' => GeometrySpec.fromJson(j),
    'clock' => ClockSpec.fromJson(j),
    _ => null,
  };
}

CustomPainter figurePainter(Object spec) =>
    spec is ClockSpec ? _ClockPainter(spec) : _GeometryPainter(spec as GeometrySpec);

/// The figure as a PNG, for the printed worksheet.
Future<Uint8List> figurePng(Object spec, {double width = 520, double height = 360}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(2); // twice the pixels: sharp on paper
  canvas.drawRect(Offset.zero & Size(width, height), Paint()..color = Colors.white);
  figurePainter(spec).paint(canvas, Size(width, height));
  final image = await recorder.endRecording().toImage(width.round() * 2, height.round() * 2);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

class Geometry extends StatelessWidget {
  const Geometry({super.key, required this.spec});

  final Object spec; // GeometrySpec or ClockSpec

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: C.line),
    ),
    child: Semantics(
      label: spec is ClockSpec ? 'Hình đồng hồ' : 'Hình vẽ',
      child: AspectRatio(
        aspectRatio: spec is ClockSpec ? 1 : 520 / 360,
        child: CustomPaint(painter: figurePainter(spec)),
      ),
    ),
  );
}

TextPainter _text(String s, {double size = 17, Color color = C.ink, FontWeight weight = FontWeight.w700}) =>
    TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(fontSize: size, fontWeight: weight, color: color, fontFamily: 'BeVietnamPro'),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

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
    final pad = spec.segLabels.isEmpty ? 30.0 : 48.0;
    final scale = math.min((size.width - 2 * pad) / w, (size.height - 2 * pad) / h);
    final ox = (size.width - w * scale) / 2, oy = (size.height - h * scale) / 2;
    Offset at(Offset p) => Offset(ox + (p.dx - x0) * scale, size.height - oy - (p.dy - y0) * scale);
    // The centre labels are pushed away from: the points' centroid, which is inside a triangle
    // (the bounding box's centre lies on a right triangle's hypotenuse).
    final mid = at(pts.values.reduce((a, b) => a + b) / pts.length.toDouble());
    // Text centred on [c], kept inside the canvas.
    void put(TextPainter tp, Offset c) => tp.paint(
      canvas,
      Offset(
        (c.dx - tp.width / 2).clamp(2, math.max(2, size.width - tp.width - 2)),
        (c.dy - tp.height / 2).clamp(2, math.max(2, size.height - tp.height - 2)),
      ),
    );

    final fill = Paint()..color = C.violet.withValues(alpha: 0.07);
    final line = Paint()
      ..color = C.violet
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final thin = Paint()
      ..color = C.violet
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;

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
    for (final (a, b) in spec.dashed) {
      final pa = pts[a], pb = pts[b];
      if (pa == null || pb == null) continue;
      final s = at(pa), e = at(pb), len = (e - s).distance;
      final dir = (e - s) / math.max(len, 1e-6);
      for (var t = 0.0; t < len; t += 12) {
        canvas.drawLine(s + dir * t, s + dir * math.min(t + 6, len), thin);
      }
    }
    for (final (a, b) in spec.arrows) {
      final pa = pts[a], pb = pts[b];
      if (pa == null || pb == null) continue;
      final s = at(pa), e = at(pb), len = (e - s).distance;
      if (len < 1) continue;
      final dir = (e - s) / len, normal = Offset(-dir.dy, dir.dx);
      canvas.drawLine(s, e, line);
      final head = Path()
        ..moveTo(e.dx, e.dy)
        ..lineTo((e - dir * 14 + normal * 7).dx, (e - dir * 14 + normal * 7).dy)
        ..lineTo((e - dir * 14 - normal * 7).dx, (e - dir * 14 - normal * 7).dy)
        ..close();
      canvas.drawPath(head, Paint()..color = C.violet);
    }
    for (final c in spec.circles) {
      final o = pts[c.center];
      if (o != null) canvas.drawCircle(at(o), c.r * scale, line);
    }
    for (final (p, v, q) in spec.rightAngles) {
      final pp = pts[p], pv = pts[v], pq = pts[q];
      if (pp == null || pv == null || pq == null) continue;
      final o = at(pv);
      Offset unit(Offset x) => (x - o) / math.max((x - o).distance, 1e-6);
      final u1 = unit(at(pp)) * 12, u2 = unit(at(pq)) * 12;
      final mark = Path()
        ..moveTo((o + u1).dx, (o + u1).dy)
        ..lineTo((o + u1 + u2).dx, (o + u1 + u2).dy)
        ..lineTo((o + u2).dx, (o + u2).dy);
      canvas.drawPath(mark, thin);
    }

    // Side lengths: beside the middle of the side, on the side away from the figure's centre.
    final dashed = {
      for (final (a, b) in spec.dashed) ...[(a, b), (b, a)],
    };
    for (final (a, b, text) in spec.segLabels) {
      final pa = pts[a], pb = pts[b];
      if (pa == null || pb == null) continue;
      final s = at(pa), e = at(pb), m = (s + e) / 2;
      final d = e - s, len = math.max(d.distance, 1e-6);
      var normal = Offset(-d.dy / len, d.dx / len);
      final side = (m.dx - mid.dx) * normal.dx + (m.dy - mid.dy) * normal.dy;
      if (side.abs() < 4) {
        // A side through the centre (a beam, an axis): below it, or right of it.
        if (normal.dy < -0.1 || (normal.dy.abs() <= 0.1 && normal.dx < 0)) normal = -normal;
      } else if ((side < 0) != dashed.contains((a, b))) {
        // Outside the figure; a dashed line (a height) is labelled on its inner side.
        normal = -normal;
      }
      final tp = _text(text, size: 15, color: C.magenta);
      final off = Offset(normal.dx * (tp.width / 2 + 8), normal.dy * (tp.height / 2 + 6));
      bool fits(Offset c) =>
          c.dx - tp.width / 2 >= 2 &&
          c.dx + tp.width / 2 <= size.width - 2 &&
          c.dy - tp.height / 2 >= 2 &&
          c.dy + tp.height / 2 <= size.height - 2;
      // No room beside it (a force at the edge of the picture): past its end, else the other side.
      final past =
          e + d / len * ((d.dx / len).abs() * tp.width / 2 + (d.dy / len).abs() * tp.height / 2 + 10);
      put(
        tp,
        fits(m + off)
            ? m + off
            : fits(past)
            ? past
            : m - off,
      );
    }

    // Points and their names, pushed away from the figure's centre so they don't sit on a line.
    for (final e in pts.entries) {
      if (spec.hidden.contains(e.key)) continue;
      final p = at(e.value);
      canvas.drawCircle(p, 4.5, Paint()..color = C.magenta);
      if (!spec.showLabels) continue;
      final tp = _text(spec.names[e.key] ?? e.key);
      var dir = p - mid;
      dir = dir.distance < 1 ? const Offset(0, -1) : dir / dir.distance;
      // On a level line through the centre the name would sit on the line: lift it.
      if (dir.dy.abs() < 0.3) dir = Offset(dir.dx.sign * 0.6, -0.8);
      put(tp, p + dir * 16);
    }
  }

  @override
  bool shouldRepaint(_GeometryPainter old) => old.spec != spec;
}

class _ClockPainter extends CustomPainter {
  _ClockPainter(this.spec);

  final ClockSpec spec;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width, size.height) / 2 - 6;
    final o = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(o, r, Paint()..color = Colors.white);
    canvas.drawCircle(
      o,
      r,
      Paint()
        ..color = C.violet
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
    Offset at(double turns, double len) =>
        o + Offset(math.sin(turns * 2 * math.pi), -math.cos(turns * 2 * math.pi)) * len;
    for (var i = 0; i < 60; i++) {
      final big = i % 5 == 0;
      canvas.drawLine(
        at(i / 60, r * (big ? 0.86 : 0.92)),
        at(i / 60, r * 0.97),
        Paint()
          ..color = C.ink
          ..strokeWidth = big ? 3 : 1.2,
      );
    }
    for (var n = 1; n <= 12; n++) {
      final tp = _text('$n', size: r * 0.16);
      tp.paint(canvas, at(n / 12, r * 0.7) - Offset(tp.width / 2, tp.height / 2));
    }
    Paint hand(double width, Color color) => Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    // Kim ngắn moves on between the numbers as the minutes pass, as on a real clock.
    final hourTurns = (spec.hour + spec.minute / 60) / 12;
    canvas.drawLine(o, at(hourTurns, r * 0.48), hand(r * 0.07, C.ink));
    canvas.drawLine(o, at(spec.minute / 60, r * 0.78), hand(r * 0.035, C.magenta));
    canvas.drawCircle(o, r * 0.05, Paint()..color = C.ink);
  }

  @override
  bool shouldRepaint(_ClockPainter old) => old.spec.hour != spec.hour || old.spec.minute != spec.minute;
}
