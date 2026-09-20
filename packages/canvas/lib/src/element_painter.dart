import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_widgets/kairos_widgets.dart';

import 'canvas_style.dart';

/// How far a hand-drawn line strays from true; 1 is a light pencil wobble.
const _roughness = 1.4;

/// The text style of a text element at [fontSize] in [color].
TextStyle canvasTextStyle(double fontSize, Color color) =>
    KairosText.hand(fontSize, color: color);

/// The size [text] takes at [fontSize] (at least one line high, and a
/// little wider than its widest line, for the caret).
Size measureCanvasText(String text, double fontSize) {
  final painter = TextPainter(
    text: TextSpan(
      text: text.isEmpty ? ' ' : text,
      style: canvasTextStyle(fontSize, Colors.white),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final size = Size(painter.width + fontSize * 0.3, painter.height);
  painter.dispose();
  return size;
}

/// The hand-drawn outlines of one element, worked out once per element
/// value (elements are immutable) and reused on every repaint.
final class _Drawing {
  _Drawing(this.outline, this.fillArea, this.hachure, this.heads);

  /// The wobbly outline strokes.
  final Path outline;

  /// The area a fill colour covers (the true, smooth shape), if any.
  final Path? fillArea;

  /// Hatching lines for hachure / cross-hatch fills, if any.
  final Path? hachure;

  /// Filled arrowheads (triangles, dots), if any.
  final Path? heads;
}

final _drawings = Expando<_Drawing>('drawing');

/// Paints canvas elements in the hand-drawn style. Images come from
/// [images] by path (null while loading).
final class ElementPainter {
  const ElementPainter(this.images);

  final ui.Image? Function(String path) images;

  /// Paints [element] in canvas coordinates; [faded] draws it dimmed (e.g.
  /// about to be erased), and [hideText] leaves out text being edited.
  void paint(
    Canvas canvas,
    CanvasElement element, {
    bool faded = false,
    bool hideText = false,
  }) {
    final opacity = (element.opacity / 100) * (faded ? 0.3 : 1);
    if (opacity <= 0) return;
    canvas.save();
    final center = Offset(element.center.x, element.center.y);
    canvas
      ..translate(center.dx, center.dy)
      ..rotate(element.angle)
      ..translate(-center.dx + element.x, -center.dy + element.y);
    final layered = opacity < 1;
    if (layered) {
      canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
    }

    switch (element.type) {
      case ElementType.text:
        if (!hideText) _paintText(canvas, element);
      case ElementType.image:
        _paintImage(canvas, element);
      case ElementType.freedraw:
        _paintStroke(canvas, element);
      default:
        _paintRough(canvas, element);
    }

    if (layered) canvas.restore();
    canvas.restore();
  }

  void _paintText(Canvas canvas, CanvasElement element) {
    final painter = TextPainter(
      text: TextSpan(
        text: element.text,
        style: canvasTextStyle(element.fontSize, inkColor(element.strokeColor)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, Offset.zero);
    painter.dispose();
  }

  void _paintImage(Canvas canvas, CanvasElement element) {
    final rect = Offset.zero & Size(element.width, element.height);
    final image = element.imagePath == null ? null : images(element.imagePath!);
    if (image == null) {
      // Still loading, or the file is gone.
      canvas.drawRect(rect, Paint()..color = KairosColors.surfaceRaised);
      return;
    }
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      rect,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  void _paintStroke(Canvas canvas, CanvasElement element) {
    final points = element.points;
    final paint = Paint()
      ..color = inkColor(element.strokeColor)
      ..strokeWidth = element.strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    if (points.length == 1) {
      canvas.drawCircle(
        Offset(points[0].x, points[0].y),
        element.strokeWidth / 2,
        paint..style = PaintingStyle.fill,
      );
      return;
    }
    canvas.drawPath(_dashed(smoothPath(points), element), paint);
  }

  void _paintRough(Canvas canvas, CanvasElement element) {
    final drawing = _drawings[element] ??= _draw(element);
    final stroke = Paint()
      ..color = inkColor(element.strokeColor)
      ..strokeWidth = element.strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final fill = drawing.fillArea;
    if (fill != null && element.backgroundColor != CanvasElement.transparent) {
      final color = Color(element.backgroundColor);
      if (element.fillStyle == FillStyle.solid) {
        canvas.drawPath(fill, Paint()..color = color);
      } else if (drawing.hachure != null) {
        canvas
          ..save()
          ..clipPath(fill);
        canvas.drawPath(
          drawing.hachure!,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1, element.strokeWidth / 2)
            ..strokeCap = StrokeCap.round,
        );
        canvas.restore();
      }
    }
    canvas.drawPath(_dashed(drawing.outline, element), stroke);
    if (drawing.heads != null) {
      canvas.drawPath(
        drawing.heads!,
        Paint()..color = inkColor(element.strokeColor),
      );
    }
  }
}

/// [path] broken into dashes or dots for [element]'s stroke style.
Path _dashed(Path path, CanvasElement element) {
  if (element.strokeStyle == StrokeStyle.solid) return path;
  final width = element.strokeWidth;
  final (dash, gap) = element.strokeStyle == StrokeStyle.dashed
      ? (width * 4 + 6, width * 3 + 6)
      : (0.1, width * 2 + 4);
  final result = Path();
  for (final metric in path.computeMetrics()) {
    var distance = 0.0;
    while (distance < metric.length) {
      result.addPath(
        metric.extractPath(distance, math.min(distance + dash, metric.length)),
        Offset.zero,
      );
      distance += dash + gap;
    }
  }
  return result;
}

/// A smooth path through [points] (curving through the midpoints), as for
/// a freehand stroke.
Path smoothPath(List<CanvasPoint> points) {
  final path = Path()..moveTo(points.first.x, points.first.y);
  if (points.length == 2) {
    return path..lineTo(points[1].x, points[1].y);
  }
  for (var i = 1; i < points.length - 1; i++) {
    final p = points[i], next = points[i + 1];
    path.quadraticBezierTo(p.x, p.y, (p.x + next.x) / 2, (p.y + next.y) / 2);
  }
  return path..lineTo(points.last.x, points.last.y);
}

/// The hand-drawn outline (and fill area) of a shape, line, or arrow, in
/// the element's own frame. Uses the element's seed, so the wobble is the
/// same every time.
_Drawing _draw(CanvasElement element) {
  final random = math.Random(element.seed);
  final w = element.width, h = element.height;
  final outline = Path();
  Path? fillArea;
  Path? heads;

  switch (element.type) {
    case ElementType.rectangle:
      final radius = element.rounded
          ? math.min(math.min(w, h) * 0.25, 32.0)
          : 0.0;
      final corners = [Offset.zero, Offset(w, 0), Offset(w, h), Offset(0, h)];
      fillArea = Path()
        ..addRRect(RRect.fromLTRBR(0, 0, w, h, Radius.circular(radius)));
      _roughPolygon(outline, corners, radius, random);
    case ElementType.diamond:
      final corners = [
        Offset(w / 2, 0),
        Offset(w, h / 2),
        Offset(w / 2, h),
        Offset(0, h / 2),
      ];
      final radius = element.rounded ? math.min(w, h) * 0.12 : 0.0;
      fillArea = Path()..addPolygon(corners, true);
      _roughPolygon(outline, corners, radius, random);
    case ElementType.ellipse:
      fillArea = Path()..addOval(Rect.fromLTWH(0, 0, w, h));
      _roughEllipse(outline, Offset(w / 2, h / 2), w / 2, h / 2, random);
    case ElementType.line || ElementType.arrow:
      final points = [for (final p in element.points) Offset(p.x, p.y)];
      for (var i = 1; i < points.length; i++) {
        _roughLine(outline, points[i - 1], points[i], random);
      }
      if (element.type == ElementType.arrow && points.length >= 2) {
        heads = Path();
        _arrowhead(
          outline,
          heads,
          points[points.length - 2],
          points.last,
          element.endArrowhead,
          element.strokeWidth,
          random,
        );
        _arrowhead(
          outline,
          heads,
          points[1],
          points.first,
          element.startArrowhead,
          element.strokeWidth,
          random,
        );
      }
    default:
      break;
  }

  Path? hachure;
  if (fillArea != null && element.fillStyle != FillStyle.solid) {
    hachure = Path();
    final gap = math.max(6.0, element.strokeWidth * 4);
    _hatch(hachure, w, h, gap, -math.pi / 4.6, random);
    if (element.fillStyle == FillStyle.crossHatch) {
      _hatch(hachure, w, h, gap, math.pi / 4.6, random);
    }
  }
  return _Drawing(outline, fillArea, hachure, heads);
}

double _jitter(math.Random random, double amount) =>
    (random.nextDouble() * 2 - 1) * amount;

/// One hand-drawn line from [a] to [b]: drawn twice, each a slightly bowed
/// curve with jittered ends, like a quick pencil stroke.
void _roughLine(Path path, Offset a, Offset b, math.Random random) {
  final length = (b - a).distance;
  if (length == 0) return;
  final offset = math.min(_roughness * 1.5, length / 10);
  final direction = (b - a) / length;
  final normal = Offset(-direction.dy, direction.dx);
  for (var pass = 0; pass < 2; pass++) {
    final bow = _jitter(random, _roughness * math.min(length / 40, 3));
    Offset wobble() => Offset(_jitter(random, offset), _jitter(random, offset));
    final start = a + wobble();
    final end = b + wobble();
    final c1 =
        Offset.lerp(a, b, 0.25 + _jitter(random, 0.05))! +
        normal * bow +
        wobble();
    final c2 =
        Offset.lerp(a, b, 0.75 + _jitter(random, 0.05))! +
        normal * bow +
        wobble();
    path
      ..moveTo(start.dx, start.dy)
      ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);
  }
}

/// A closed hand-drawn outline through [corners], with corners rounded by
/// [radius] (0 for sharp).
void _roughPolygon(
  Path path,
  List<Offset> corners,
  double radius,
  math.Random random,
) {
  final count = corners.length;
  if (radius <= 0) {
    for (var i = 0; i < count; i++) {
      _roughLine(path, corners[i], corners[(i + 1) % count], random);
    }
    return;
  }
  for (var pass = 0; pass < 2; pass++) {
    for (var i = 0; i < count; i++) {
      final previous = corners[(i - 1 + count) % count];
      final corner = corners[i];
      final next = corners[(i + 1) % count];
      Offset toward(Offset from, Offset to) {
        final d = to - from;
        final length = d.distance;
        return length == 0
            ? from
            : from + d / length * math.min(radius, length / 2);
      }

      final cornerStart = toward(corner, previous);
      final cornerEnd = toward(corner, next);
      final edgeEnd = toward(next, corner);
      Offset wobble() =>
          Offset(_jitter(random, _roughness), _jitter(random, _roughness));
      final s = cornerStart + wobble();
      final c = corner + wobble() * 0.5;
      final e = cornerEnd + wobble();
      path
        ..moveTo(s.dx, s.dy)
        ..quadraticBezierTo(c.dx, c.dy, e.dx, e.dy);
      // The straight edge, slightly bowed.
      final length = (edgeEnd - cornerEnd).distance;
      if (length > 0) {
        final direction = (edgeEnd - cornerEnd) / length;
        final normal = Offset(-direction.dy, direction.dx);
        final bow = _jitter(random, _roughness * math.min(length / 50, 2.5));
        final m1 = Offset.lerp(cornerEnd, edgeEnd, 0.3)! + normal * bow;
        final m2 = Offset.lerp(cornerEnd, edgeEnd, 0.7)! + normal * bow;
        final end = edgeEnd + wobble();
        path.cubicTo(m1.dx, m1.dy, m2.dx, m2.dy, end.dx, end.dy);
      }
    }
  }
}

/// A hand-drawn ellipse: two loops through slightly uneven points, each
/// overshooting its start a little, as when sketching a circle.
void _roughEllipse(
  Path path,
  Offset center,
  double rx,
  double ry,
  math.Random random,
) {
  if (rx <= 0 || ry <= 0) return;
  const steps = 14;
  for (var pass = 0; pass < 2; pass++) {
    final start = random.nextDouble() * 2 * math.pi;
    final points = <Offset>[];
    for (var i = 0; i <= steps + 2; i++) {
      final angle = start + i * 2 * math.pi / steps + _jitter(random, 0.06);
      final scale = 1 + _jitter(random, 0.02 * _roughness);
      points.add(
        center +
            Offset(math.cos(angle) * rx * scale, math.sin(angle) * ry * scale),
      );
    }
    // A Catmull-Rom curve through the points, as cubic Béziers.
    path.moveTo(points[1].dx, points[1].dy);
    for (var i = 1; i < points.length - 2; i++) {
      final p0 = points[i - 1], p1 = points[i];
      final p2 = points[i + 1], p3 = points[i + 2];
      final c1 = p1 + (p2 - p0) / 6;
      final c2 = p2 - (p3 - p1) / 6;
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
    }
  }
}

/// An arrowhead of [kind] at [tip], for a line arriving from [from]: open
/// arrows go into [outline]; triangles and dots into [filled].
void _arrowhead(
  Path outline,
  Path filled,
  Offset from,
  Offset tip,
  Arrowhead kind,
  double strokeWidth,
  math.Random random,
) {
  final d = tip - from;
  final length = d.distance;
  if (kind == Arrowhead.none || length == 0) return;
  final size = math.min(14 + strokeWidth * 3, length * 0.4);
  final back = -d / length;
  Offset turned(double angle) => Offset(
    back.dx * math.cos(angle) - back.dy * math.sin(angle),
    back.dx * math.sin(angle) + back.dy * math.cos(angle),
  );
  switch (kind) {
    case Arrowhead.arrow:
      _roughLine(outline, tip, tip + turned(0.45) * size, random);
      _roughLine(outline, tip, tip + turned(-0.45) * size, random);
    case Arrowhead.triangle:
      filled.addPolygon([
        tip,
        tip + turned(0.4) * size,
        tip + turned(-0.4) * size,
      ], true);
    case Arrowhead.dot:
      filled.addOval(Rect.fromCircle(center: tip, radius: 3 + strokeWidth));
    case Arrowhead.none:
      break;
  }
}

/// Parallel slightly-wobbly lines at [angle] across a [w] × [h] box,
/// [gap] apart (the caller clips them to the shape).
void _hatch(
  Path path,
  double w,
  double h,
  double gap,
  double angle,
  math.Random random,
) {
  final diagonal = math.sqrt(w * w + h * h);
  final center = Offset(w / 2, h / 2);
  final along = Offset(math.cos(angle), math.sin(angle));
  final across = Offset(-along.dy, along.dx);
  for (var offset = -diagonal / 2; offset <= diagonal / 2; offset += gap) {
    final base = center + across * offset;
    final a = base - along * (diagonal / 2);
    final b = base + along * (diagonal / 2);
    final mid =
        Offset.lerp(a, b, 0.5)! +
        Offset(_jitter(random, 1), _jitter(random, 1));
    path
      ..moveTo(a.dx, a.dy)
      ..quadraticBezierTo(mid.dx, mid.dy, b.dx, b.dy);
  }
}
