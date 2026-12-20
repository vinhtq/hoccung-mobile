import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The Học cùng character's moods: transparent animated WebP clips in assets/mascot, rendered in
/// Blender (ai-tutor/mascot/hoccung-mascot.blend), 240×240, 30 fps. Same clips and rules as the
/// web app's components/mascot.tsx.
enum Mood {
  idle('idle', 'Học cùng'),
  chao('chao', 'Học cùng vẫy tay chào'),
  dangNghi('dang-nghi', 'Học cùng đang suy nghĩ'),
  dangNoi('dang-noi', 'Học cùng đang trả lời'),
  vuiMung('vui-mung', 'Học cùng vui mừng'),
  dongVien('dong-vien', 'Học cùng động viên bạn'),
  buonNgu('buon-ngu', 'Học cùng buồn ngủ'),
  ngu('ngu', 'Học cùng đang ngủ');

  const Mood(this.file, this.label);
  final String file;
  final String label;

  /// Clips that play once, and what comes after. The rest loop.
  Mood? get then => switch (this) {
    chao || vuiMung || dongVien => idle,
    buonNgu => ngu,
    _ => null,
  };

  bool get asleep => this == buonNgu || this == ngu;
}

final _clips = <Mood, Future<Uint8List>>{};

Future<Uint8List> _load(Mood m) =>
    _clips[m] ??= rootBundle.load('assets/mascot/${m.file}.webp').then((b) => b.buffer.asUint8List());

/// Load clips ahead of time so the switch is instant (e.g. "đang nghĩ" before sending).
void preloadMascot(List<Mood> moods) {
  for (final m in moods) {
    _load(m).ignore();
  }
}

/// The live Học cùng character. [mood] says what he should be doing; bump [cue] to replay a
/// one-shot mood. One-shots fall back to their `then`, or to [mood] when that is a loop. Tapping
/// him makes him cheer (or wakes him up). With "reduce motion" on, the still picture is shown.
class Mascot extends StatefulWidget {
  const Mascot({super.key, this.mood = Mood.idle, this.cue = 0, this.size = 88, this.tappable = true});

  final Mood mood;
  final int cue;
  final double size;
  final bool tappable;

  @override
  State<Mascot> createState() => _MascotState();
}

class _MascotState extends State<Mascot> {
  ui.Image? _frame;
  Mood _playing = Mood.idle;
  Mood? _tap;
  int _taps = 0;
  int _run = 0; // bumps on every play; stale frame loops stop themselves
  Timer? _timer;
  ui.Codec? _codec;

  @override
  void initState() {
    super.initState();
    _playing = widget.mood;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_codec == null && !_reduced) _play(widget.mood);
  }

  @override
  void didUpdateWidget(Mascot old) {
    super.didUpdateWidget(old);
    if (old.mood != widget.mood || old.cue != widget.cue) {
      _tap = null; // a new mood from the screen wins over a tap
      if (!_reduced) _play(widget.mood);
    }
  }

  bool get _reduced => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  Future<void> _play(Mood m) async {
    final run = ++_run;
    _timer?.cancel();
    final bytes = await _load(m);
    final codec = await ui.instantiateImageCodec(bytes);
    if (!mounted || run != _run) {
      codec.dispose();
      return;
    }
    _codec?.dispose();
    _codec = codec;
    _playing = m;
    var shown = 0;
    final total = codec.frameCount;

    Future<void> step() async {
      if (!mounted || run != _run) return;
      final f = await codec.getNextFrame();
      if (!mounted || run != _run) {
        f.image.dispose();
        return;
      }
      final old = _frame;
      setState(() => _frame = f.image);
      old?.dispose();
      shown++;
      final then = m.then;
      if (then != null && shown >= total) {
        // A one-shot ended: back to the screen's mood if that is a loop, else its `then`.
        final wanted = widget.mood;
        final back = wanted != m && wanted.then == null ? wanted : then;
        _timer = Timer(f.duration, () => _play(back));
        return;
      }
      final d = f.duration == Duration.zero ? const Duration(milliseconds: 33) : f.duration;
      _timer = Timer(d, step);
    }

    await step();
  }

  void _onTap() {
    final m = _playing.asleep ? Mood.chao : (_taps.isOdd ? Mood.chao : Mood.vuiMung);
    _taps++;
    _tap = m;
    if (!_reduced) _play(m);
  }

  @override
  void dispose() {
    _run++;
    _timer?.cancel();
    _codec?.dispose();
    _frame?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = (_reduced ? widget.mood : (_tap ?? _playing)).label;
    final img = _reduced || _frame == null
        ? Image.asset('assets/mascot/poster.png', width: widget.size, height: widget.size)
        : RawImage(image: _frame, width: widget.size, height: widget.size, fit: BoxFit.contain);
    final box = Semantics(
      label: label,
      image: true,
      child: SizedBox.square(dimension: widget.size, child: img),
    );
    if (!widget.tappable) return box;
    return Tooltip(
      message: 'Chạm vào Học cùng',
      child: GestureDetector(onTap: _onTap, behavior: HitTestBehavior.opaque, child: box),
    );
  }
}
