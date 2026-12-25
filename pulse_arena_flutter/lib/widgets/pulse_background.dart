import 'dart:math';

import '../core/constants.dart';
import '../core/ui.dart';

/// A slow, glowing "heartbeat" behind every screen.
class PulseBackground extends StatefulWidget {
  const PulseBackground({super.key, required this.child, this.tint});

  final Widget child;

  /// Optional color the glow leans toward (a team color, for example).
  final Color? tint;

  @override
  State<PulseBackground> createState() => _PulseBackgroundState();
}

class _PulseBackgroundState extends State<PulseBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: AppColors.background),
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => CustomPaint(
              painter: _GlowPainter(
                t: reduceMotion ? 0 : _controller.value,
                tint: widget.tint,
              ),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _GlowPainter extends CustomPainter {
  _GlowPainter({required this.t, this.tint});

  final double t;
  final Color? tint;

  @override
  void paint(Canvas canvas, Size size) {
    final a = t * 2 * pi;
    _glow(
      canvas,
      Offset(size.width * (0.2 + 0.05 * sin(a)), size.height * (0.25 + 0.04 * cos(a))),
      size.shortestSide * 0.7,
      (tint ?? AppColors.accent).withValues(alpha: 0.22),
    );
    _glow(
      canvas,
      Offset(size.width * (0.85 + 0.04 * cos(a)), size.height * (0.8 + 0.05 * sin(a))),
      size.shortestSide * 0.8,
      (tint ?? AppColors.accentHot).withValues(alpha: 0.14),
    );

    // Expanding heartbeat ring.
    final ring = (t * 2) % 1;
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = AppColors.accent.withValues(alpha: 0.10 * (1 - ring));
    canvas.drawCircle(center, size.shortestSide * (0.15 + ring * 0.6), paint);
  }

  void _glow(Canvas canvas, Offset center, double radius, Color color) {
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [color, color.withValues(alpha: 0)],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.t != t || old.tint != tint;
}
