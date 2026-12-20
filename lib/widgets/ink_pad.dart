import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// The strokes on a writing pad. Points are in the pad's own coordinates.
class InkController extends ChangeNotifier {
  final List<List<Offset>> _strokes = [];

  List<List<Offset>> get strokes => _strokes;
  bool get isEmpty => _strokes.every((s) => s.isEmpty);

  void _start(Offset p) {
    _strokes.add([p]);
    notifyListeners();
  }

  void _extend(Offset p) {
    if (_strokes.isEmpty) return;
    final s = _strokes.last;
    if (s.isNotEmpty && (s.last - p).distance < 1.2) return;
    s.add(p);
    notifyListeners();
  }

  /// The pen's eraser end: remove every stroke that passes near `p`.
  void _eraseAt(Offset p, double radius) {
    final before = _strokes.length;
    _strokes.removeWhere((s) => s.any((q) => (q - p).distance <= radius));
    if (_strokes.length != before) notifyListeners();
  }

  void undo() {
    if (_strokes.isEmpty) return;
    _strokes.removeLast();
    notifyListeners();
  }

  void clear() {
    _strokes.clear();
    notifyListeners();
  }

  /// The writing as a PNG: cropped to the strokes with a margin, dark ink on transparent,
  /// scaled so the reader gets enough pixels. Null when nothing is written.
  Future<Uint8List?> toPng({double targetHeight = 360}) async {
    final points = [for (final s in _strokes) ...s];
    if (points.isEmpty) return null;
    var box = Rect.fromPoints(points.first, points.first);
    for (final p in points) {
      box = box.expandToInclude(Rect.fromPoints(p, p));
    }
    box = box.inflate(24);
    final scale = (targetHeight / box.height).clamp(1.0, 4.0);
    final w = (box.width * scale).ceil(), h = (box.height * scale).ceil();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(scale)
      ..translate(-box.left, -box.top);
    _paintStrokes(canvas, _strokes, const Color(0xFF111827), 3.2);
    final image = await recorder.endRecording().toImage(w, h);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List();
  }
}

void _paintStrokes(Canvas canvas, List<List<Offset>> strokes, Color color, double width) {
  final paint = Paint()
    ..color = color
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;
  for (final s in strokes) {
    if (s.isEmpty) continue;
    if (s.length == 1) {
      canvas.drawCircle(s.first, width / 2, paint..style = PaintingStyle.fill);
      paint.style = PaintingStyle.stroke;
      continue;
    }
    // Smooth through the midpoints of consecutive points.
    final path = Path()..moveTo(s.first.dx, s.first.dy);
    for (var i = 1; i < s.length - 1; i++) {
      final mid = Offset((s[i].dx + s[i + 1].dx) / 2, (s[i].dy + s[i + 1].dy) / 2);
      path.quadraticBezierTo(s[i].dx, s[i].dy, mid.dx, mid.dy);
    }
    path.lineTo(s.last.dx, s.last.dy);
    canvas.drawPath(path, paint);
  }
}

/// A pad to write one line with a pen (Apple Pencil, an Android stylus) or a finger.
///
/// Palm rejection: once a pen has touched the pad, finger touches are ignored, so a hand resting
/// on the screen draws nothing. The pen's eraser end (or the inverted stylus) erases strokes.
/// The pad claims every touch on it, so writing never scrolls the page.
class InkPad extends StatefulWidget {
  const InkPad({super.key, required this.controller, this.height = 240, this.enabled = true});

  final InkController controller;
  final double height;
  final bool enabled;

  @override
  State<InkPad> createState() => _InkPadState();
}

class _InkPadState extends State<InkPad> {
  bool _sawPen = false;
  int? _pointer;
  bool _erasing = false;

  bool _accept(PointerDownEvent e) {
    if (!widget.enabled || _pointer != null) return false;
    final pen = e.kind == PointerDeviceKind.stylus || e.kind == PointerDeviceKind.invertedStylus;
    if (pen) _sawPen = true;
    if (_sawPen && e.kind == PointerDeviceKind.touch) return false;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'Khung viết tay',
      hint: 'Viết đáp án bằng bút hoặc ngón tay',
      child: RawGestureDetector(
        gestures: {EagerGestureRecognizer: _EagerFactory()},
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            if (!_accept(e)) return;
            _pointer = e.pointer;
            _erasing = e.kind == PointerDeviceKind.invertedStylus || e.buttons & kSecondaryStylusButton != 0;
            if (_erasing) {
              widget.controller._eraseAt(e.localPosition, 14);
            } else {
              widget.controller._start(e.localPosition);
            }
          },
          onPointerMove: (e) {
            if (e.pointer != _pointer) return;
            if (_erasing) {
              widget.controller._eraseAt(e.localPosition, 14);
            } else {
              widget.controller._extend(e.localPosition);
            }
          },
          onPointerUp: (e) {
            if (e.pointer == _pointer) _pointer = null;
          },
          onPointerCancel: (e) {
            if (e.pointer == _pointer) _pointer = null;
          },
          child: Container(
            height: widget.height,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: C.violet100, width: 2),
            ),
            clipBehavior: Clip.antiAlias,
            child: ListenableBuilder(
              listenable: widget.controller,
              builder: (_, _) => CustomPaint(
                painter: _PadPainter(widget.controller.strokes),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Claims the pointer at once (so an enclosing scroll view never takes a stroke).
class _EagerFactory extends GestureRecognizerFactory<EagerGestureRecognizer> {
  @override
  EagerGestureRecognizer constructor() => EagerGestureRecognizer();

  @override
  void initializer(EagerGestureRecognizer instance) {}
}

class _PadPainter extends CustomPainter {
  _PadPainter(this.strokes);

  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    // Two faint guide lines, like an exercise book, and a stronger base line.
    final guide = Paint()
      ..color = const Color(0xFFEDE9FE)
      ..strokeWidth = 1;
    final base = size.height * 0.68;
    for (final y in [base - size.height * 0.36, base - size.height * 0.18]) {
      canvas.drawLine(Offset(16, y), Offset(size.width - 16, y), guide);
    }
    guide
      ..color = const Color(0xFFDDD6FE)
      ..strokeWidth = 1.5;
    canvas.drawLine(Offset(16, base), Offset(size.width - 16, base), guide);
    _paintStrokes(canvas, strokes, C.ink, 3.2);
  }

  // The strokes are changed in place, and this painter is rebuilt on every change.
  @override
  bool shouldRepaint(_PadPainter old) => true;
}
