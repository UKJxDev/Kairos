import 'dart:math' as math;

import 'canvas_element.dart';

/// An axis-aligned rectangle on the canvas.
final class CanvasRect {
  const CanvasRect(this.left, this.top, this.right, this.bottom);

  /// The smallest rectangle containing [a] and [b].
  factory CanvasRect.fromPoints(CanvasPoint a, CanvasPoint b) => CanvasRect(
    math.min(a.x, b.x),
    math.min(a.y, b.y),
    math.max(a.x, b.x),
    math.max(a.y, b.y),
  );

  final double left;
  final double top;
  final double right;
  final double bottom;

  double get width => right - left;
  double get height => bottom - top;
  CanvasPoint get center => CanvasPoint((left + right) / 2, (top + bottom) / 2);

  bool contains(CanvasPoint point) =>
      point.x >= left &&
      point.x <= right &&
      point.y >= top &&
      point.y <= bottom;

  bool containsRect(CanvasRect other) =>
      other.left >= left &&
      other.right <= right &&
      other.top >= top &&
      other.bottom <= bottom;

  CanvasRect union(CanvasRect other) => CanvasRect(
    math.min(left, other.left),
    math.min(top, other.top),
    math.max(right, other.right),
    math.max(bottom, other.bottom),
  );

  @override
  bool operator ==(Object other) =>
      other is CanvasRect &&
      other.left == left &&
      other.top == top &&
      other.right == right &&
      other.bottom == bottom;

  @override
  int get hashCode => Object.hash(left, top, right, bottom);

  @override
  String toString() => 'CanvasRect($left, $top, $right, $bottom)';
}

/// [point] turned by [angle] radians (clockwise on screen) about [center].
CanvasPoint rotatePoint(CanvasPoint point, CanvasPoint center, double angle) {
  if (angle == 0) return point;
  final cos = math.cos(angle), sin = math.sin(angle);
  final dx = point.x - center.x, dy = point.y - center.y;
  return CanvasPoint(
    center.x + dx * cos - dy * sin,
    center.y + dx * sin + dy * cos,
  );
}

/// The canvas rectangle enclosing [element] as drawn, rotation included.
CanvasRect elementBounds(CanvasElement element) {
  final center = element.center;
  final corners = [
    CanvasPoint(element.x, element.y),
    CanvasPoint(element.x + element.width, element.y),
    CanvasPoint(element.x + element.width, element.y + element.height),
    CanvasPoint(element.x, element.y + element.height),
  ].map((corner) => rotatePoint(corner, center, element.angle));
  var bounds = CanvasRect.fromPoints(corners.first, corners.first);
  for (final corner in corners) {
    bounds = bounds.union(CanvasRect.fromPoints(corner, corner));
  }
  return bounds;
}

/// The rectangle enclosing all of [elements], or null for none.
CanvasRect? boundsOf(Iterable<CanvasElement> elements) {
  CanvasRect? bounds;
  for (final element in elements) {
    final box = elementBounds(element);
    bounds = bounds == null ? box : bounds.union(box);
  }
  return bounds;
}

double _distanceToSegment(CanvasPoint p, CanvasPoint a, CanvasPoint b) {
  final dx = b.x - a.x, dy = b.y - a.y;
  final lengthSquared = dx * dx + dy * dy;
  var t = lengthSquared == 0
      ? 0.0
      : ((p.x - a.x) * dx + (p.y - a.y) * dy) / lengthSquared;
  t = t.clamp(0.0, 1.0);
  final nearX = a.x + t * dx, nearY = a.y + t * dy;
  return math.sqrt(math.pow(p.x - nearX, 2) + math.pow(p.y - nearY, 2));
}

/// Whether [point] (on the canvas) touches [element], within [tolerance]
/// canvas units. Shapes, text, and images are hit anywhere inside; lines,
/// arrows, and strokes only near their path.
bool hitsElement(CanvasElement element, CanvasPoint point, double tolerance) {
  // Work in the element's own unrotated frame.
  final local = rotatePoint(point, element.center, -element.angle);
  final x = local.x - element.x, y = local.y - element.y;
  final w = element.width, h = element.height;
  switch (element.type) {
    case ElementType.line || ElementType.arrow || ElementType.freedraw:
      final reach = tolerance + element.strokeWidth / 2;
      final points = element.points;
      final relative = CanvasPoint(x, y);
      if (points.length == 1) {
        return _distanceToSegment(relative, points[0], points[0]) <= reach;
      }
      for (var i = 1; i < points.length; i++) {
        if (_distanceToSegment(relative, points[i - 1], points[i]) <= reach) {
          return true;
        }
      }
      return false;
    case ElementType.ellipse:
      final rx = w / 2 + tolerance, ry = h / 2 + tolerance;
      if (rx <= 0 || ry <= 0) return false;
      final nx = (x - w / 2) / rx, ny = (y - h / 2) / ry;
      return nx * nx + ny * ny <= 1;
    case ElementType.diamond:
      final hw = w / 2 + tolerance, hh = h / 2 + tolerance;
      if (hw <= 0 || hh <= 0) return false;
      return (x - w / 2).abs() / hw + (y - h / 2).abs() / hh <= 1;
    case ElementType.rectangle || ElementType.text || ElementType.image:
      return x >= -tolerance &&
          x <= w + tolerance &&
          y >= -tolerance &&
          y <= h + tolerance;
  }
}

/// The front-most element of [elements] that [point] touches, or null.
CanvasElement? elementAt(
  List<CanvasElement> elements,
  CanvasPoint point,
  double tolerance,
) {
  for (final element in elements.reversed) {
    if (hitsElement(element, point, tolerance)) return element;
  }
  return null;
}
