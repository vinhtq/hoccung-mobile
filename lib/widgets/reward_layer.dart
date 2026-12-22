import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../state/rewards.dart';
import '../theme.dart';

const _confettiColors = [
  Color(0xFF7C3AED),
  Color(0xFFFF8A3D),
  Color(0xFF22C55E),
  Color(0xFFFACC15),
  Color(0xFFEC4899),
  Color(0xFF38BDF8),
];

/// Confetti, "+1 ⭐" and new stickers over the learner area (see state/rewards.dart).
class RewardLayer extends StatefulWidget {
  const RewardLayer({super.key, required this.child});

  final Widget child;

  @override
  State<RewardLayer> createState() => _RewardLayerState();
}

class _RewardLayerState extends State<RewardLayer> with SingleTickerProviderStateMixin {
  late final _fall = AnimationController(vsync: this, duration: const Duration(milliseconds: 2000));
  List<_Piece> _pieces = const [];
  Reward? _toast;
  int _toastKey = 0;

  @override
  void initState() {
    super.initState();
    Rewards.latest.addListener(_onReward);
  }

  @override
  void dispose() {
    Rewards.latest.removeListener(_onReward);
    _fall.dispose();
    super.dispose();
  }

  void _onReward() {
    final r = Rewards.latest.value;
    if (r == null || !mounted) return;
    Rewards.latest.value = null;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    setState(() {
      _toast = r;
      _toastKey++;
      if (!reduced) {
        final rng = math.Random();
        _pieces = [
          for (var i = 0; i < (r.sticker != null ? 80 : 40); i++)
            _Piece(
              x: rng.nextDouble(),
              delay: rng.nextDouble() * 0.15,
              drift: (rng.nextDouble() - 0.5) * 0.25,
              spin: (rng.nextDouble() - 0.5) * 12,
              size: 7 + rng.nextDouble() * 7,
              round: rng.nextDouble() < 0.35,
              color: _confettiColors[i % _confettiColors.length],
            ),
        ];
      }
    });
    if (!reduced) _fall.forward(from: 0);
    final key = _toastKey;
    Future.delayed(const Duration(milliseconds: 2400), () {
      if (mounted && key == _toastKey) setState(() => _toast = null);
    });
    final sticker = r.sticker;
    if (sticker != null) {
      Future.delayed(const Duration(milliseconds: 600), () {
        if (mounted) _showSticker(sticker);
      });
    }
  }

  void _showSticker(Sticker s) => showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'STICKER MỚI!',
                style: TextStyle(color: C.violet, fontWeight: FontWeight.w800, letterSpacing: 1),
              ),
              const SizedBox(height: 8),
              _Wiggle(child: Text(s.emoji, style: const TextStyle(fontSize: 96))),
              Text(s.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              const Text('Đã cất vào bộ sưu tập của bạn.', style: TextStyle(color: C.sub)),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      context.go('/album');
                    },
                    child: const Text('Xem bộ sưu tập'),
                  ),
                  FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Học tiếp')),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final toast = _toast;
    return Stack(
      children: [
        widget.child,
        if (_pieces.isNotEmpty)
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _fall,
                builder: (_, _) => _fall.isAnimating
                    ? CustomPaint(painter: _ConfettiPainter(_pieces, _fall.value))
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        if (toast != null)
          Positioned(
            top: 16,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: TweenAnimationBuilder<double>(
                  key: ValueKey(_toastKey),
                  tween: Tween(begin: 0.6, end: 1),
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeOutBack,
                  builder: (_, v, child) => Transform.scale(scale: v, child: child),
                  child: Material(
                    color: Colors.white,
                    elevation: 6,
                    shadowColor: Colors.black26,
                    shape: const StadiumBorder(side: BorderSide(color: Color(0xFFFDE68A))),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '+${toast.added} ⭐  ',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFD97706),
                              ),
                            ),
                            TextSpan(
                              text: toast.sticker != null
                                  ? 'Bạn nhận được sticker mới!'
                                  : 'Thêm ${toast.nextStickerIn} sao nữa là có sticker',
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: C.sub),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Piece {
  const _Piece({
    required this.x,
    required this.delay,
    required this.drift,
    required this.spin,
    required this.size,
    required this.round,
    required this.color,
  });
  final double x, delay, drift, spin, size;
  final bool round;
  final Color color;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.pieces, this.t);
  final List<_Piece> pieces;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final p in pieces) {
      final k = ((t - p.delay) / (1 - p.delay)).clamp(0.0, 1.0);
      if (k <= 0) continue;
      final fall = Curves.easeIn.transform(k);
      final dx = (p.x + p.drift * k) * size.width;
      final dy = -20 + fall * (size.height + 40);
      paint.color = p.color.withValues(alpha: k > 0.85 ? (1 - k) / 0.15 : 1);
      canvas.save();
      canvas.translate(dx, dy);
      canvas.rotate(p.spin * k);
      if (p.round) {
        canvas.drawCircle(Offset.zero, p.size / 2, paint);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.45),
            const Radius.circular(2),
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t || old.pieces != pieces;
}

class _Wiggle extends StatefulWidget {
  const _Wiggle({required this.child});
  final Widget child;

  @override
  State<_Wiggle> createState() => _WiggleState();
}

class _WiggleState extends State<_Wiggle> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    _c.repeat(count: 2);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, child) {
      final a = math.sin(_c.value * 2 * math.pi);
      return Transform.rotate(
        angle: a * 0.17,
        child: Transform.scale(scale: 1 + a.abs() * 0.1, child: child),
      );
    },
    child: widget.child,
  );
}

/// The star counter in the rail; opens the sticker album.
class StarBadge extends StatelessWidget {
  const StarBadge({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: Rewards.stars,
    builder: (_, stars, _) => Material(
      color: const Color(0xFFFFFBEB),
      shape: const StadiumBorder(side: BorderSide(color: Color(0xFFFDE68A))),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => context.go('/album'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Text(
            '⭐ $stars',
            semanticsLabel: '$stars sao, mở bộ sưu tập sticker',
            style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFB45309)),
          ),
        ),
      ),
    ),
  );
}
