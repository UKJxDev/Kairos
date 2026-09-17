/// What kind of thing a [CanvasElement] is.
enum ElementType {
  rectangle,
  diamond,
  ellipse,
  line,
  arrow,

  /// A freehand stroke.
  freedraw,
  text,
  image,
}

/// How a shape's background is filled.
enum FillStyle {
  /// Thin diagonal hatching.
  hachure,
  crossHatch,
  solid,
}

/// How an element's outline is drawn.
enum StrokeStyle { solid, dashed, dotted }

/// What an end of a line or arrow looks like.
enum Arrowhead { none, arrow, triangle, dot }

/// A point on the canvas, in logical canvas units.
final class CanvasPoint {
  const CanvasPoint(this.x, this.y);

  static const zero = CanvasPoint(0, 0);

  final double x;
  final double y;

  CanvasPoint operator +(CanvasPoint other) =>
      CanvasPoint(x + other.x, y + other.y);
  CanvasPoint operator -(CanvasPoint other) =>
      CanvasPoint(x - other.x, y - other.y);
  CanvasPoint operator *(double factor) => CanvasPoint(x * factor, y * factor);

  @override
  bool operator ==(Object other) =>
      other is CanvasPoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => '($x, $y)';
}

/// One thing placed on a Daily Note canvas: a shape, line, arrow, freehand
/// stroke, piece of text, or image.
///
/// Immutable. Geometry is in canvas units: ([x], [y]) is the top-left of the
/// element's unrotated box of [width] × [height], and [angle] (radians,
/// clockwise) turns it about the box's center. Lines, arrows, and strokes
/// keep their [points] relative to ([x], [y]), with the box enclosing them.
final class CanvasElement {
  const CanvasElement({
    required this.id,
    required this.type,
    required this.x,
    required this.y,
    this.width = 0,
    this.height = 0,
    this.angle = 0,
    this.strokeColor = defaultStrokeColor,
    this.backgroundColor = transparent,
    this.fillStyle = FillStyle.hachure,
    this.strokeWidth = 2,
    this.strokeStyle = StrokeStyle.solid,
    this.opacity = 100,
    this.rounded = true,
    this.locked = false,
    this.seed = 1,
    this.points = const [],
    this.startArrowhead = Arrowhead.none,
    this.endArrowhead = Arrowhead.none,
    this.text = '',
    this.fontSize = 20,
    this.imagePath,
  });

  /// Near-white, the default ink on the dark canvas.
  static const defaultStrokeColor = 0xFFE6E6E6;
  static const transparent = 0x00000000;

  /// Identifies the element within its canvas. Stable across edits.
  final String id;
  final ElementType type;

  final double x;
  final double y;
  final double width;
  final double height;
  final double angle;

  /// ARGB colours.
  final int strokeColor;
  final int backgroundColor;
  final FillStyle fillStyle;
  final double strokeWidth;
  final StrokeStyle strokeStyle;

  /// 0 (invisible) to 100 (opaque).
  final int opacity;

  /// Whether corners are rounded (rectangles and diamonds).
  final bool rounded;

  /// Whether the element is protected from being moved, edited, or erased.
  final bool locked;

  /// Fixes the element's hand-drawn wobble, so it looks the same on every
  /// redraw.
  final int seed;

  /// The path of a line, arrow, or freehand stroke, relative to ([x], [y]).
  final List<CanvasPoint> points;

  final Arrowhead startArrowhead;
  final Arrowhead endArrowhead;

  final String text;
  final double fontSize;

  /// The stored file of an image element.
  final String? imagePath;

  bool get hasPoints =>
      type == ElementType.line ||
      type == ElementType.arrow ||
      type == ElementType.freedraw;

  /// Whether the element has an inside that [backgroundColor] fills.
  bool get isShape =>
      type == ElementType.rectangle ||
      type == ElementType.diamond ||
      type == ElementType.ellipse;

  CanvasPoint get center => CanvasPoint(x + width / 2, y + height / 2);

  CanvasElement copyWith({
    String? id,
    double? x,
    double? y,
    double? width,
    double? height,
    double? angle,
    int? strokeColor,
    int? backgroundColor,
    FillStyle? fillStyle,
    double? strokeWidth,
    StrokeStyle? strokeStyle,
    int? opacity,
    bool? rounded,
    bool? locked,
    int? seed,
    List<CanvasPoint>? points,
    Arrowhead? startArrowhead,
    Arrowhead? endArrowhead,
    String? text,
    double? fontSize,
    String? imagePath,
  }) => CanvasElement(
    id: id ?? this.id,
    type: type,
    x: x ?? this.x,
    y: y ?? this.y,
    width: width ?? this.width,
    height: height ?? this.height,
    angle: angle ?? this.angle,
    strokeColor: strokeColor ?? this.strokeColor,
    backgroundColor: backgroundColor ?? this.backgroundColor,
    fillStyle: fillStyle ?? this.fillStyle,
    strokeWidth: strokeWidth ?? this.strokeWidth,
    strokeStyle: strokeStyle ?? this.strokeStyle,
    opacity: opacity ?? this.opacity,
    rounded: rounded ?? this.rounded,
    locked: locked ?? this.locked,
    seed: seed ?? this.seed,
    points: points ?? this.points,
    startArrowhead: startArrowhead ?? this.startArrowhead,
    endArrowhead: endArrowhead ?? this.endArrowhead,
    text: text ?? this.text,
    fontSize: fontSize ?? this.fontSize,
    imagePath: imagePath ?? this.imagePath,
  );

  /// A copy with its [points] shifted so the smallest x and y are 0, and its
  /// position and box adjusted so it stays in the same place on the canvas.
  CanvasElement normalized() {
    if (points.isEmpty) return this;
    var minX = points.first.x, minY = points.first.y;
    var maxX = minX, maxY = minY;
    for (final point in points) {
      if (point.x < minX) minX = point.x;
      if (point.y < minY) minY = point.y;
      if (point.x > maxX) maxX = point.x;
      if (point.y > maxY) maxY = point.y;
    }
    final offset = CanvasPoint(minX, minY);
    return copyWith(
      x: x + minX,
      y: y + minY,
      width: maxX - minX,
      height: maxY - minY,
      points: [for (final point in points) point - offset],
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'type': type.name,
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    'angle': angle,
    'strokeColor': strokeColor,
    'backgroundColor': backgroundColor,
    'fillStyle': fillStyle.name,
    'strokeWidth': strokeWidth,
    'strokeStyle': strokeStyle.name,
    'opacity': opacity,
    'rounded': rounded,
    'locked': locked,
    'seed': seed,
    if (points.isNotEmpty)
      'points': [
        for (final point in points) [point.x, point.y],
      ],
    'startArrowhead': startArrowhead.name,
    'endArrowhead': endArrowhead.name,
    if (text.isNotEmpty) 'text': text,
    'fontSize': fontSize,
    'imagePath': ?imagePath,
  };

  /// Reads an element written by [toJson]. Missing optional fields take
  /// their defaults.
  factory CanvasElement.fromJson(Map<String, Object?> json) {
    double number(String key, double fallback) =>
        (json[key] as num?)?.toDouble() ?? fallback;
    T byName<T extends Enum>(List<T> values, String key, T fallback) {
      final name = json[key] as String?;
      return values.firstWhere(
        (value) => value.name == name,
        orElse: () => fallback,
      );
    }

    return CanvasElement(
      id: json['id']! as String,
      type: byName(ElementType.values, 'type', ElementType.rectangle),
      x: number('x', 0),
      y: number('y', 0),
      width: number('width', 0),
      height: number('height', 0),
      angle: number('angle', 0),
      strokeColor: json['strokeColor'] as int? ?? defaultStrokeColor,
      backgroundColor: json['backgroundColor'] as int? ?? transparent,
      fillStyle: byName(FillStyle.values, 'fillStyle', FillStyle.hachure),
      strokeWidth: number('strokeWidth', 2),
      strokeStyle: byName(StrokeStyle.values, 'strokeStyle', StrokeStyle.solid),
      opacity: json['opacity'] as int? ?? 100,
      rounded: json['rounded'] as bool? ?? true,
      locked: json['locked'] as bool? ?? false,
      seed: json['seed'] as int? ?? 1,
      points: [
        for (final point in (json['points'] as List?) ?? const [])
          CanvasPoint(
            ((point as List)[0] as num).toDouble(),
            (point[1] as num).toDouble(),
          ),
      ],
      startArrowhead: byName(
        Arrowhead.values,
        'startArrowhead',
        Arrowhead.none,
      ),
      endArrowhead: byName(Arrowhead.values, 'endArrowhead', Arrowhead.none),
      text: json['text'] as String? ?? '',
      fontSize: number('fontSize', 20),
      imagePath: json['imagePath'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CanvasElement &&
      other.id == id &&
      other.type == type &&
      other.x == x &&
      other.y == y &&
      other.width == width &&
      other.height == height &&
      other.angle == angle &&
      other.strokeColor == strokeColor &&
      other.backgroundColor == backgroundColor &&
      other.fillStyle == fillStyle &&
      other.strokeWidth == strokeWidth &&
      other.strokeStyle == strokeStyle &&
      other.opacity == opacity &&
      other.rounded == rounded &&
      other.locked == locked &&
      other.seed == seed &&
      _samePoints(other.points, points) &&
      other.startArrowhead == startArrowhead &&
      other.endArrowhead == endArrowhead &&
      other.text == text &&
      other.fontSize == fontSize &&
      other.imagePath == imagePath;

  static bool _samePoints(List<CanvasPoint> a, List<CanvasPoint> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    type,
    x,
    y,
    width,
    height,
    angle,
    strokeColor,
    backgroundColor,
    fillStyle,
    strokeWidth,
    strokeStyle,
    opacity,
    rounded,
    locked,
    seed,
    points.length,
    text,
    fontSize,
    imagePath,
  ]);

  @override
  String toString() =>
      'CanvasElement($id, ${type.name}, ($x, $y), ${width}x$height)';
}
