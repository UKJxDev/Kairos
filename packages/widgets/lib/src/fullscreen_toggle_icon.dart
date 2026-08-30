import 'package:flutter/material.dart';

/// Kairos's "enter / exit full screen" icon: a rounded square with two
/// triangles on its diagonal — in the corners pointing outward to enter
/// ([expanded] false), near the center pointing inward to exit.
///
/// Drawn in the surrounding icon color and size.
class FullscreenToggleIcon extends StatelessWidget {
  const FullscreenToggleIcon({super.key, required this.expanded});

  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    return SizedBox.square(
      dimension: theme.size ?? 24,
      child: CustomPaint(
        painter: _FullscreenTogglePainter(
          expanded: expanded,
          color: theme.color ?? Colors.white,
        ),
      ),
    );
  }
}

class _FullscreenTogglePainter extends CustomPainter {
  const _FullscreenTogglePainter({required this.expanded, required this.color});

  final bool expanded;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide / 20;
    final frame = (Offset.zero & size).deflate(2 * unit);
    canvas.drawRRect(
      RRect.fromRectAndRadius(frame, Radius.circular(3.5 * unit)),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8 * unit,
    );

    // Each triangle is a right angle at [corner] with legs of length [leg]
    // running along x and y in the direction given (+1 or -1 per axis).
    void triangle(Offset corner, double dx, double dy, double leg) {
      canvas.drawPath(
        Path()
          ..moveTo(corner.dx, corner.dy)
          ..lineTo(corner.dx + dx * leg, corner.dy)
          ..lineTo(corner.dx, corner.dy + dy * leg)
          ..close(),
        Paint()..color = color,
      );
    }

    final inset = 2.5 * unit;
    final center = frame.center;
    final gap = 0.8 * unit;
    if (expanded) {
      // Exit: right angles face the center, triangles point inward.
      triangle(center.translate(-gap, -gap), -1, -1, 6.2 * unit);
      triangle(center.translate(gap, gap), 1, 1, 6.2 * unit);
    } else {
      // Enter: right angles sit in the corners, triangles point outward.
      triangle(frame.topLeft.translate(inset, inset), 1, 1, 7 * unit);
      triangle(frame.bottomRight.translate(-inset, -inset), -1, -1, 7 * unit);
    }
  }

  @override
  bool shouldRepaint(_FullscreenTogglePainter oldDelegate) =>
      oldDelegate.expanded != expanded || oldDelegate.color != color;
}
