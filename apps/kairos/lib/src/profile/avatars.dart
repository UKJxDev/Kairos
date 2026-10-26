import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The drawn avatars a profile can use, by their stored id.
enum Avatar {
  fox,
  cat,
  bear,
  owl,
  frog,
  rabbit,
  panda,
  penguin,
  ghost,
  sun,
  cactus,
  moon;

  static Avatar? byName(String? name) {
    for (final avatar in values) {
      if (avatar.name == name) return avatar;
    }
    return null;
  }
}

const _ink = Color(0xFF3A2A22);
const _cream = Color(0xFFFBF3E4);

/// [avatar] drawn in a circle of [size].
class AvatarPicture extends StatelessWidget {
  const AvatarPicture(this.avatar, {super.key, this.size = 56});

  final Avatar avatar;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: ClipOval(child: CustomPaint(painter: _AvatarPainter(avatar))),
  );
}

class _AvatarPainter extends CustomPainter {
  const _AvatarPainter(this.avatar);

  final Avatar avatar;

  @override
  void paint(Canvas canvas, Size size) {
    // Draw in a 100 × 100 box.
    canvas.scale(size.width / 100, size.height / 100);
    final (background, draw) = switch (avatar) {
      Avatar.fox => (const Color(0xFFF4E3CF), _fox),
      Avatar.cat => (const Color(0xFFE3E7F4), _cat),
      Avatar.bear => (const Color(0xFFEFE2D2), _bear),
      Avatar.owl => (const Color(0xFFDDEBDD), _owl),
      Avatar.frog => (const Color(0xFFF6EBC8), _frog),
      Avatar.rabbit => (const Color(0xFFF3DDE3), _rabbit),
      Avatar.panda => (const Color(0xFFDCEBE6), _panda),
      Avatar.penguin => (const Color(0xFFDDE7F2), _penguin),
      Avatar.ghost => (const Color(0xFFE6E0F3), _ghost),
      Avatar.sun => (const Color(0xFFF8E3C8), _sun),
      Avatar.cactus => (const Color(0xFFF4E9D6), _cactus),
      Avatar.moon => (const Color(0xFF2E3A55), _moon),
    };
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 100, 100),
      Paint()..color = background,
    );
    draw(canvas);
  }

  @override
  bool shouldRepaint(_AvatarPainter old) => old.avatar != avatar;
}

Paint _fill(Color color) => Paint()..color = color;
final _line = Paint()
  ..color = _ink
  ..style = PaintingStyle.stroke
  ..strokeWidth = 2.6
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// Fills [path] with [color] and outlines it in ink.
void _shape(Canvas canvas, Path path, Color color) {
  canvas
    ..drawPath(path, _fill(color))
    ..drawPath(path, _line);
}

void _eye(Canvas canvas, double x, double y, [double r = 3.2]) =>
    canvas.drawCircle(Offset(x, y), r, _fill(_ink));

void _smile(Canvas canvas, double x, double y, double w) => canvas.drawArc(
  Rect.fromCenter(center: Offset(x, y), width: w, height: w * 0.7),
  0.3,
  math.pi - 0.6,
  false,
  _line,
);

void _cheeks(Canvas canvas, double y, double left, double right) {
  final blush = _fill(const Color(0x55E06B6B));
  canvas
    ..drawCircle(Offset(left, y), 5, blush)
    ..drawCircle(Offset(right, y), 5, blush);
}

void _fox(Canvas canvas) {
  const orange = Color(0xFFE08A4F);
  // Ears.
  _shape(
    canvas,
    Path()
      ..moveTo(26, 46)
      ..lineTo(30, 14)
      ..lineTo(48, 34)
      ..close(),
    orange,
  );
  _shape(
    canvas,
    Path()
      ..moveTo(74, 46)
      ..lineTo(70, 14)
      ..lineTo(52, 34)
      ..close(),
    orange,
  );
  // Neck and chest.
  _shape(
    canvas,
    Path()
      ..moveTo(36, 70)
      ..lineTo(32, 104)
      ..lineTo(68, 104)
      ..lineTo(64, 70)
      ..close(),
    orange,
  );
  // Head: a wide triangle with the cream muzzle.
  final head = Path()
    ..moveTo(18, 42)
    ..quadraticBezierTo(50, 26, 82, 42)
    ..lineTo(50, 80)
    ..close();
  _shape(canvas, head, orange);
  _shape(
    canvas,
    Path()
      ..moveTo(36, 58)
      ..quadraticBezierTo(50, 54, 64, 58)
      ..lineTo(50, 80)
      ..close(),
    _cream,
  );
  _eye(canvas, 40, 50);
  _eye(canvas, 60, 50);
  _eye(canvas, 50, 77, 3.6);
}

void _cat(Canvas canvas) {
  const gray = Color(0xFF9AA3B5);
  _shape(
    canvas,
    Path()
      ..moveTo(24, 46)
      ..lineTo(28, 16)
      ..lineTo(46, 32)
      ..close(),
    gray,
  );
  _shape(
    canvas,
    Path()
      ..moveTo(76, 46)
      ..lineTo(72, 16)
      ..lineTo(54, 32)
      ..close(),
    gray,
  );
  _shape(canvas, Path()..addOval(const Rect.fromLTWH(30, 74, 40, 40)), gray);
  _shape(canvas, Path()..addOval(const Rect.fromLTWH(20, 26, 60, 52)), gray);
  _eye(canvas, 39, 50);
  _eye(canvas, 61, 50);
  canvas.drawPath(
    Path()
      ..moveTo(47, 58)
      ..lineTo(53, 58)
      ..lineTo(50, 62)
      ..close(),
    _fill(const Color(0xFFE07A86)),
  );
  _smile(canvas, 46, 63, 8);
  _smile(canvas, 54, 63, 8);
  for (final dy in [-3.0, 3.0]) {
    canvas
      ..drawLine(Offset(16, 60 + dy), Offset(34, 61 + dy / 2), _line)
      ..drawLine(Offset(84, 60 + dy), Offset(66, 61 + dy / 2), _line);
  }
}

void _bear(Canvas canvas) {
  const brown = Color(0xFFB07A52);
  for (final x in [26.0, 74.0]) {
    _shape(
      canvas,
      Path()..addOval(Rect.fromCircle(center: Offset(x, 30), radius: 11)),
      brown,
    );
  }
  _shape(canvas, Path()..addOval(const Rect.fromLTWH(26, 74, 48, 40)), brown);
  _shape(canvas, Path()..addOval(const Rect.fromLTWH(20, 24, 60, 56)), brown);
  _shape(canvas, Path()..addOval(const Rect.fromLTWH(37, 52, 26, 20)), _cream);
  _eye(canvas, 39, 47);
  _eye(canvas, 61, 47);
  canvas.drawOval(const Rect.fromLTWH(45, 55, 10, 7), _fill(_ink));
  _smile(canvas, 50, 63, 10);
}

void _owl(Canvas canvas) {
  const green = Color(0xFF7FA37A);
  final body = Path()
    ..moveTo(24, 104)
    ..lineTo(24, 40)
    ..quadraticBezierTo(24, 22, 36, 18)
    ..lineTo(50, 28)
    ..lineTo(64, 18)
    ..quadraticBezierTo(76, 22, 76, 40)
    ..lineTo(76, 104)
    ..close();
  _shape(canvas, body, green);
  _shape(canvas, Path()..addOval(const Rect.fromLTWH(34, 64, 32, 40)), _cream);
  for (final x in [39.0, 61.0]) {
    _shape(
      canvas,
      Path()..addOval(Rect.fromCircle(center: Offset(x, 44), radius: 11)),
      _cream,
    );
    _eye(canvas, x, 44, 4.5);
  }
  _shape(
    canvas,
    Path()
      ..moveTo(46, 54)
      ..lineTo(54, 54)
      ..lineTo(50, 62)
      ..close(),
    const Color(0xFFE6A23C),
  );
}

void _frog(Canvas canvas) {
  const green = Color(0xFF8CC269);
  _shape(canvas, Path()..addOval(const Rect.fromLTWH(18, 44, 64, 48)), green);
  _shape(canvas, Path()..addOval(const Rect.fromLTWH(14, 92, 72, 30)), green);
  for (final x in [33.0, 67.0]) {
    _shape(
      canvas,
      Path()..addOval(Rect.fromCircle(center: Offset(x, 42), radius: 12)),
      green,
    );
    canvas.drawCircle(Offset(x, 42), 6.5, _fill(Colors.white));
    _eye(canvas, x, 43, 3.6);
  }
  canvas.drawArc(
    const Rect.fromLTWH(32, 56, 36, 20),
    0.2,
    math.pi - 0.4,
    false,
    _line,
  );
  _cheeks(canvas, 70, 28, 72);
}

void _rabbit(Canvas canvas) {
  const white = Color(0xFFFFFBF6);
  const pink = Color(0xFFF2B6C4);
  for (final x in [38.0, 62.0]) {
    _shape(
      canvas,
      Path()..addOval(
        Rect.fromCenter(center: Offset(x, 26), width: 16, height: 42),
      ),
      white,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(x, 28), width: 7, height: 28),
      _fill(pink),
    );
  }
  _shape(canvas, Path()..addOval(const Rect.fromLTWH(28, 82, 44, 36)), white);
  _shape(canvas, Path()..addOval(const Rect.fromLTWH(24, 42, 52, 46)), white);
  _eye(canvas, 40, 62);
  _eye(canvas, 60, 62);
  canvas.drawOval(
    const Rect.fromLTWH(46, 68, 8, 5),
    _fill(const Color(0xFFE07A86)),
  );
  _smile(canvas, 50, 74, 9);
  _cheeks(canvas, 72, 33, 67);
}

void _panda(Canvas canvas) {
  const white = Color(0xFFFFFDF8);
  for (final x in [27.0, 73.0]) {
    _shape(
      canvas,
      Path()..addOval(Rect.fromCircle(center: Offset(x, 30), radius: 10)),
      _ink,
    );
  }
  _shape(canvas, Path()..addOval(const Rect.fromLTWH(26, 76, 48, 40)), _ink);
  _shape(canvas, Path()..addOval(const Rect.fromLTWH(20, 24, 60, 56)), white);
  for (final (x, tilt) in [(38.0, -0.5), (62.0, 0.5)]) {
    canvas
      ..save()
      ..translate(x, 49)
      ..rotate(tilt)
      ..drawOval(
        Rect.fromCenter(center: Offset.zero, width: 13, height: 17),
        _fill(_ink),
      )
      ..restore();
    canvas.drawCircle(Offset(x, 48), 2.4, _fill(Colors.white));
  }
  canvas.drawOval(const Rect.fromLTWH(45, 58, 10, 7), _fill(_ink));
  _smile(canvas, 50, 66, 10);
}

void _penguin(Canvas canvas) {
  const navy = Color(0xFF34435E);
  final body = Path()
    ..addRRect(RRect.fromLTRBR(22, 20, 78, 120, const Radius.circular(28)));
  _shape(canvas, body, navy);
  final face = Path()
    ..moveTo(50, 40)
    ..cubicTo(30, 26, 28, 60, 34, 70)
    ..lineTo(34, 120)
    ..lineTo(66, 120)
    ..lineTo(66, 70)
    ..cubicTo(72, 60, 70, 26, 50, 40)
    ..close();
  _shape(canvas, face, _cream);
  _eye(canvas, 41, 50);
  _eye(canvas, 59, 50);
  _shape(
    canvas,
    Path()
      ..moveTo(44, 57)
      ..lineTo(56, 57)
      ..lineTo(50, 65)
      ..close(),
    const Color(0xFFE6A23C),
  );
  _cheeks(canvas, 62, 36, 64);
}

void _ghost(Canvas canvas) {
  final body = Path()
    ..moveTo(26, 96)
    ..lineTo(26, 46)
    ..cubicTo(26, 14, 74, 14, 74, 46)
    ..lineTo(74, 96)
    ..quadraticBezierTo(68, 88, 62, 96)
    ..quadraticBezierTo(56, 88, 50, 96)
    ..quadraticBezierTo(44, 88, 38, 96)
    ..quadraticBezierTo(32, 88, 26, 96)
    ..close();
  _shape(canvas, body, const Color(0xFFFFFEFB));
  _eye(canvas, 41, 46, 3.8);
  _eye(canvas, 59, 46, 3.8);
  canvas.drawOval(const Rect.fromLTWH(46, 54, 8, 9), _fill(_ink));
  _cheeks(canvas, 56, 34, 66);
}

void _sun(Canvas canvas) {
  const yellow = Color(0xFFF2B33D);
  for (var i = 0; i < 12; i++) {
    final angle = i * math.pi / 6;
    canvas.drawLine(
      Offset(50 + 30 * math.cos(angle), 50 + 30 * math.sin(angle)),
      Offset(50 + 42 * math.cos(angle), 50 + 42 * math.sin(angle)),
      _line,
    );
  }
  _shape(
    canvas,
    Path()..addOval(Rect.fromCircle(center: const Offset(50, 50), radius: 24)),
    yellow,
  );
  _eye(canvas, 42, 46);
  _eye(canvas, 58, 46);
  _smile(canvas, 50, 55, 14);
  _cheeks(canvas, 56, 36, 64);
}

void _cactus(Canvas canvas) {
  const green = Color(0xFF6FA36C);
  const pot = Color(0xFFC96F4A);
  _shape(
    canvas,
    Path()..addRRect(RRect.fromLTRBR(16, 38, 30, 64, const Radius.circular(7))),
    green,
  );
  _shape(
    canvas,
    Path()..addRRect(RRect.fromLTRBR(70, 30, 84, 58, const Radius.circular(7))),
    green,
  );
  _shape(
    canvas,
    Path()
      ..addRRect(RRect.fromLTRBR(32, 18, 68, 84, const Radius.circular(18))),
    green,
  );
  _shape(
    canvas,
    Path()
      ..moveTo(26, 78)
      ..lineTo(74, 78)
      ..lineTo(68, 104)
      ..lineTo(32, 104)
      ..close(),
    pot,
  );
  _eye(canvas, 43, 46);
  _eye(canvas, 57, 46);
  _smile(canvas, 50, 54, 10);
  canvas.drawCircle(const Offset(50, 16), 5, _fill(const Color(0xFFE07A86)));
}

void _moon(Canvas canvas) {
  final stars = _fill(const Color(0xFFF5E6B8));
  for (final (x, y) in [
    (20.0, 24.0),
    (80.0, 20.0),
    (84.0, 72.0),
    (16.0, 76.0),
  ]) {
    canvas.drawCircle(Offset(x, y), 2.4, stars);
  }
  final moon = Path()
    ..addOval(Rect.fromCircle(center: const Offset(50, 52), radius: 30));
  _shape(canvas, moon, const Color(0xFFF5E6B8));
  // Sleeping eyes.
  for (final x in [40.0, 60.0]) {
    canvas.drawArc(
      Rect.fromCenter(center: Offset(x, 48), width: 10, height: 7),
      0.2,
      math.pi - 0.4,
      false,
      _line,
    );
  }
  _smile(canvas, 50, 60, 10);
  _cheeks(canvas, 58, 34, 66);
}
