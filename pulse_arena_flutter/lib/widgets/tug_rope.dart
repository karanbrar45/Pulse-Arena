import 'dart:math';

import '../core/constants.dart';
import '../core/ui.dart';

/// Where the knot sits: -1 is fully on red's side, 1 fully on blue's.
double tugPosition(int red, int blue) {
  final total = red + blue;
  if (total == 0) return 0;
  // Damped so the rope moves a lot early and stays tense later.
  return ((blue - red) / max(total, 30)).clamp(-1.0, 1.0).toDouble();
}

/// The tug-of-war rope. Red pulls left, blue pulls right.
class TugRope extends StatelessWidget {
  const TugRope({
    super.key,
    required this.red,
    required this.blue,
    this.height = 120,
  });

  final int red;
  final int blue;
  final double height;

  @override
  Widget build(BuildContext context) {
    final position = tugPosition(red, blue);
    return Semantics(
      label: 'Team Red $red pulls, Team Blue $blue pulls',
      child: SizedBox(
        height: height,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: position),
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          builder: (context, value, _) => CustomPaint(
            painter: _RopePainter(position: value),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _RopePainter extends CustomPainter {
  _RopePainter({required this.position});

  final double position;

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    final center = size.width / 2;
    final knotX = center + position * (size.width / 2 - 40);

    // Win zones at each end.
    final zone = Paint()..color = AppColors.teamRed.withValues(alpha: 0.18);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, 60, size.height), const Radius.circular(16)),
      zone,
    );
    zone.color = AppColors.teamBlue.withValues(alpha: 0.18);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width - 60, 0, 60, size.height),
        const Radius.circular(16),
      ),
      zone,
    );

    // Center line.
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = 2;
    for (var y = 0.0; y < size.height; y += 12) {
      canvas.drawLine(Offset(center, y), Offset(center, y + 6), line);
    }

    // Rope halves in team colors, with a twisted texture.
    final ropeWidth = size.height * 0.12;
    final red = Paint()
      ..color = AppColors.teamRed
      ..strokeWidth = ropeWidth
      ..strokeCap = StrokeCap.round;
    final blue = Paint()
      ..color = AppColors.teamBlue
      ..strokeWidth = ropeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(20, midY), Offset(knotX, midY), red);
    canvas.drawLine(Offset(knotX, midY), Offset(size.width - 20, midY), blue);

    final twist = Paint()
      ..color = Colors.black.withValues(alpha: 0.18)
      ..strokeWidth = 2;
    for (var x = 24.0; x < size.width - 24; x += 14) {
      canvas.drawLine(
        Offset(x, midY - ropeWidth / 2),
        Offset(x + 8, midY + ropeWidth / 2),
        twist,
      );
    }

    // The knot.
    final knot = Paint()..color = Colors.white;
    canvas.drawCircle(Offset(knotX, midY), ropeWidth * 1.3, knot);
    final ring = Paint()
      ..color = AppColors.gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    canvas.drawCircle(Offset(knotX, midY), ropeWidth * 1.3, ring);
  }

  @override
  bool shouldRepaint(_RopePainter old) => old.position != position;
}
