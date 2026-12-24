import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// {"type":"motion","kind":"pendulum"|"spring"|"wave"|"circle"|"projectile", ...}: motion in
/// physics as a small animation (system prompt, "Visuals"). Same drawing as the web app
/// (hoccung-frontend/src/components/visuals/motion.tsx).
class MotionSpec {
  MotionSpec._(
    this.kind,
    this.period,
    this.amplitude,
    this.wavelength,
    this.phase,
    this.speed,
    this.height,
    this.labels,
  );

  static const kinds = {'pendulum', 'spring', 'wave', 'circle', 'projectile'};

  static MotionSpec? tryParse(Map<String, dynamic> j) {
    final kind = j['kind'];
    if (j['type'] != 'motion' || kind is! String || !kinds.contains(kind)) return null;
    double n(String k, double d, double lo, double hi) => ((j[k] as num?)?.toDouble() ?? d).clamp(lo, hi);
    return MotionSpec._(
      kind,
      n('period', 2, 0.01, 100),
      n('amplitude', 0.3, 0.05, 0.5),
      n('wavelength', 0.5, 0.1, 1),
      (j['phase'] as num?)?.toDouble() ?? 0,
      n('speed', 5, 0.5, 50),
      n('height', 5, 0.5, 100),
      j['labels'] != false,
    );
  }

  final String kind;
  final double period, amplitude, wavelength, phase, speed, height;
  final bool labels;

  /// Seconds on screen for one period: 1.5–6 s, whatever the real period.
  double get shownPeriod => period.clamp(1.5, 6);
}

class Motion extends StatefulWidget {
  const Motion({super.key, required this.spec});

  final MotionSpec spec;

  @override
  State<Motion> createState() => _MotionState();
}

class _MotionState extends State<Motion> with SingleTickerProviderStateMixin {
  late final _ticker = createTicker(_tick)..start();
  Duration _last = Duration.zero;
  double _t = 0;
  bool _playing = true;

  void _tick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    if (_playing) setState(() => _t += dt);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  String _fmt(double v) => ((v * 100).round() / 100).toString().replaceAll('.', ',');

  @override
  Widget build(BuildContext context) {
    final s = widget.spec;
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
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: AspectRatio(
              aspectRatio: 360 / 220,
              child: CustomPaint(painter: _MotionPainter(s, _t)),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton(
                onPressed: () => setState(() => _playing = !_playing),
                child: Text(_playing ? '⏸ Dừng' : '▶ Chạy'),
              ),
              OutlinedButton(onPressed: () => setState(() => _t = 0), child: const Text('↺ Từ đầu')),
              if (s.kind != 'projectile')
                Text(
                  'Chu kì thật: ${_fmt(s.period)} s'
                  '${s.shownPeriod != s.period ? ' · hình chạy ${s.shownPeriod > s.period ? 'chậm' : 'nhanh'} lại cho dễ nhìn' : ''}',
                  style: const TextStyle(fontSize: 12, color: C.sub),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MotionPainter extends CustomPainter {
  _MotionPainter(this.s, this.t);

  final MotionSpec s;
  final double t;

  static const ink = Color(0xFF334155);
  static const accent = Color(0xFF4F46E5);
  static const soft = Color(0xFF94A3B8);
  static const orange = Color(0xFFF97316);

  Paint _line(Color c, [double w = 1]) => Paint()
    ..color = c
    ..strokeWidth = w
    ..style = PaintingStyle.stroke;

  Paint _fill(Color c) => Paint()..color = c;

  void _text(Canvas c, String text, Offset at, {Color color = soft, bool center = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: 11, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, center ? at - Offset(tp.width / 2, 0) : at);
  }

  void _dashed(Canvas c, Offset a, Offset b, Paint p) {
    final d = (b - a).distance;
    final dir = (b - a) / d;
    for (var x = 0.0; x < d; x += 8) {
      c.drawLine(a + dir * x, a + dir * math.min(x + 4, d), p);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 360, size.height / 220);
    final angle = 2 * math.pi * t / s.shownPeriod + s.phase;
    switch (s.kind) {
      case 'pendulum':
        _pendulum(canvas, angle);
      case 'spring':
        _spring(canvas, angle);
      case 'wave':
        _wave(canvas, angle);
      case 'circle':
        _circle(canvas, angle);
      default:
        _projectile(canvas);
    }
  }

  void _pendulum(Canvas c, double angle) {
    final max = s.amplitude * 1.4;
    final a = max * math.cos(angle);
    const p = Offset(180, 20);
    const l = 160.0;
    Offset at(double r) => p + Offset(l * math.sin(r), l * math.cos(r));
    c.drawLine(p - const Offset(50, 0), p + const Offset(50, 0), _line(ink, 3));
    _dashed(c, p, p + const Offset(0, l + 14), _line(soft));
    c.drawLine(p, at(a), _line(ink, 2));
    c.drawCircle(at(a), 13, _fill(accent));
    if (s.labels) {
      for (final side in [-1.0, 1.0]) {
        c.drawCircle(at(side * max), 3, _fill(soft));
        _text(c, 'Biên', at(side * max) + const Offset(0, 12), center: true);
      }
      _text(c, 'Vị trí cân bằng', p + const Offset(0, l + 18), center: true);
    }
  }

  void _spring(Canvas c, double angle) {
    const wall = 30.0;
    const rest = 200.0;
    final amp = s.amplitude * 200;
    final x = rest + amp * math.cos(angle);
    const y = 110.0;
    c.drawLine(const Offset(wall, 60), const Offset(wall, 150), _line(ink, 4));
    c.drawLine(const Offset(wall, 136), const Offset(350, 136), _line(soft));
    final path = Path()..moveTo(wall, y);
    const coils = 12;
    for (var i = 1; i <= coils * 2; i++) {
      final px = wall + (x - 22 - wall) * i / (coils * 2);
      path.lineTo(px, i == coils * 2 ? y : y + (i.isOdd ? -12 : 12));
    }
    c.drawPath(path, _line(ink, 2));
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, y), width: 44, height: 44),
        const Radius.circular(6),
      ),
      _fill(accent),
    );
    if (s.labels) {
      for (final side in [-1, 0, 1]) {
        final px = rest + side * amp;
        c.drawLine(Offset(px, 150), Offset(px, 158), _line(soft));
        _text(c, side == 0 ? 'O (cân bằng)' : (side < 0 ? '−A' : '+A'), Offset(px, 162), center: true);
      }
    }
  }

  void _wave(Canvas c, double angle) {
    final lam = s.wavelength * 320;
    final amp = s.amplitude * 160;
    _dashed(c, const Offset(20, 110), const Offset(340, 110), _line(soft));
    final path = Path();
    for (var i = 0; i <= 120; i++) {
      final x = 20 + 320 * i / 120;
      final y = 110 - amp * math.sin(2 * math.pi * (x - 20) / lam - angle);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    c.drawPath(path, _line(accent, 3));
    final mx = 20 + lam / 4;
    final my = 110 - amp * math.sin(math.pi / 2 - angle);
    c.drawCircle(Offset(mx, my), 6, _fill(orange));
    _text(c, 'một điểm trên dây', Offset(mx + 10, math.min(196, my - 6)));
    c.drawLine(const Offset(20, 196), Offset(20 + lam, 196), _line(soft));
    _text(c, 'λ (bước sóng)', Offset(20 + lam / 2, 200), center: true);
  }

  void _circle(Canvas c, double angle) {
    const o = Offset(120, 105);
    const r = 75.0;
    final p = o + Offset(r * math.cos(angle), -r * math.sin(angle));
    c.drawCircle(o, r, _line(soft));
    c.drawLine(const Offset(25, 105), const Offset(340, 105), _line(soft));
    c.drawLine(o, p, _line(ink, 2));
    _dashed(c, p, Offset(p.dx, o.dy), _line(orange));
    c.drawCircle(p, 9, _fill(accent));
    c.drawCircle(Offset(p.dx, o.dy), 6, _fill(orange));
    if (s.labels) {
      _text(c, 'O', o + const Offset(6, 4));
      _text(c, 'Điểm tròn: chuyển động tròn đều', const Offset(205, 30));
      _text(c, 'Bóng trên trục x: dao động điều hòa', const Offset(205, 46), color: orange);
    }
  }

  void _projectile(Canvas c) {
    const g = 9.8;
    final fall = math.sqrt(2 * s.height / g);
    final range = s.speed * fall;
    final scale = math.min(300 / math.max(range, 0.1), 150 / s.height);
    const shown = 2.5;
    final tt = math.min((t % (shown + 0.8)) / shown * fall, fall);
    Offset at(double x, double y) => Offset(30 + x * scale, 30 + (s.height - y) * scale);
    c.drawLine(at(0, 0) - const Offset(10, 0), Offset(350, at(0, 0).dy), _line(ink, 2));
    _dashed(c, at(0, s.height), at(0, 0), _line(soft));
    final path = Path();
    for (var i = 0; i <= 40; i++) {
      final q = fall * i / 40;
      final p = at(s.speed * q, s.height - g * q * q / 2);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    c.drawPath(path, _line(soft));
    c.drawCircle(at(s.speed * tt, s.height - g * tt * tt / 2), 8, _fill(accent));
    String f(double v) => ((v * 100).round() / 100).toString().replaceAll('.', ',');
    _text(c, 'h = ${f(s.height)} m', at(0, s.height / 2) + const Offset(6, 0));
    _text(c, 'L ≈ ${f(range)} m', at(range, 0) + const Offset(-40, 4));
    _text(c, 'v₀ = ${f(s.speed)} m/s', at(0, s.height) + const Offset(6, -16));
  }

  @override
  bool shouldRepaint(_MotionPainter old) => old.t != t || old.s != s;
}
