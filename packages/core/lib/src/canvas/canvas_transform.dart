import 'dart:math' as math;

import 'canvas_element.dart';
import 'canvas_geometry.dart';

/// Smallest width or height a resize leaves (lines may be flat: 0).
const minElementSize = 8.0;

/// [element] shifted by [delta].
CanvasElement movedBy(CanvasElement element, CanvasPoint delta) =>
    element.copyWith(x: element.x + delta.x, y: element.y + delta.y);

/// The corners of an element's box, in the order the resize handles use.
enum BoxCorner { topLeft, topRight, bottomRight, bottomLeft }

/// [element] resized by dragging its [corner] to [pointer] (canvas
/// coordinates), with the opposite corner staying put. Works in the
/// element's own rotated frame. Text keeps its proportions (its font
/// grows); everything else stretches freely.
CanvasElement resizedByCorner(
  CanvasElement element,
  BoxCorner corner,
  CanvasPoint pointer,
) {
  final center = element.center;
  final w = element.width, h = element.height;
  // Corners in the unrotated frame.
  final corners = [
    CanvasPoint(element.x, element.y),
    CanvasPoint(element.x + w, element.y),
    CanvasPoint(element.x + w, element.y + h),
    CanvasPoint(element.x, element.y + h),
  ];
  final fixed = corners[(corner.index + 2) % 4];
  final local = rotatePoint(pointer, center, -element.angle);
  // Which way the dragged corner lies from the fixed one.
  final signX = corner == BoxCorner.topLeft || corner == BoxCorner.bottomLeft
      ? -1.0
      : 1.0;
  final signY = corner == BoxCorner.topLeft || corner == BoxCorner.topRight
      ? -1.0
      : 1.0;
  final minSize = element.hasPoints ? 0.0 : minElementSize;
  var newW = math.max(minSize, (local.x - fixed.x) * signX);
  var newH = math.max(minSize, (local.y - fixed.y) * signY);
  if (element.type == ElementType.text || element.type == ElementType.image) {
    // Keep proportions, following whichever side moved further.
    final scale = math.max(newW / math.max(w, 1), newH / math.max(h, 1));
    newW = w * scale;
    newH = h * scale;
  }

  // The new box in the unrotated frame, then moved so the fixed corner
  // stays where it is on screen once rotated.
  final left = signX > 0 ? fixed.x : fixed.x - newW;
  final top = signY > 0 ? fixed.y : fixed.y - newH;
  final newCenterLocal = CanvasPoint(left + newW / 2, top + newH / 2);
  final fixedOnScreen = rotatePoint(fixed, center, element.angle);
  final fixedFromNewCenter = rotatePoint(fixed, newCenterLocal, element.angle);
  final shift = fixedOnScreen - fixedFromNewCenter;
  final newCenter = newCenterLocal + shift;
  return _withBox(element, newCenter, newW, newH);
}

/// [element] scaled by [factor] about [anchor] (both size and position), as
/// when resizing several elements together.
CanvasElement scaledAbout(
  CanvasElement element,
  CanvasPoint anchor,
  double factor,
) {
  final center = anchor + (element.center - anchor) * factor;
  return _withBox(
    element,
    center,
    element.width * factor,
    element.height * factor,
  );
}

/// [element] turned by [delta] radians about [pivot].
CanvasElement rotatedAbout(
  CanvasElement element,
  CanvasPoint pivot,
  double delta,
) {
  final center = rotatePoint(element.center, pivot, delta);
  return element.copyWith(
    x: center.x - element.width / 2,
    y: center.y - element.height / 2,
    angle: _normalizedAngle(element.angle + delta),
  );
}

double _normalizedAngle(double angle) {
  const full = 2 * math.pi;
  final normalized = angle % full;
  return normalized < 0 ? normalized + full : normalized;
}

/// [element] centered on [center] with a [width] × [height] box; its path
/// points and font scale with the box.
CanvasElement _withBox(
  CanvasElement element,
  CanvasPoint center,
  double width,
  double height,
) {
  final sx = element.width == 0 ? 1.0 : width / element.width;
  final sy = element.height == 0 ? 1.0 : height / element.height;
  return element.copyWith(
    x: center.x - width / 2,
    y: center.y - height / 2,
    width: width,
    height: height,
    points: element.points.isEmpty
        ? null
        : [
            for (final point in element.points)
              CanvasPoint(point.x * sx, point.y * sy),
          ],
    fontSize: element.type == ElementType.text ? element.fontSize * sy : null,
  );
}
