import 'dart:ui' show Color;

import 'package:kairos_core/kairos_core.dart';

/// The ink palette (ARGB): default ink first, then five hues.
///
/// These are the values saved in notes. They date from the old dark canvas,
/// so they're drawn through [inkColor] as their light-canvas equivalents;
/// keeping the saved values means existing notes need no migration.
const strokeColors = [
  CanvasElement.defaultStrokeColor,
  0xFFFF6B6B,
  0xFF69DB7C,
  0xFF4DABF7,
  0xFFFFD43B,
  0xFFDA77F2,
];

/// How each saved [strokeColors] value is drawn on the light canvas.
const _lightInk = {
  CanvasElement.defaultStrokeColor: Color(0xFF1E2033),
  0xFFFF6B6B: Color(0xFFE03131),
  0xFF69DB7C: Color(0xFF2F9E44),
  0xFF4DABF7: Color(0xFF1971C2),
  0xFFFFD43B: Color(0xFFF08C00),
  0xFFDA77F2: Color(0xFF9C36B5),
};

/// The colour to draw a saved ARGB colour with: palette inks as their
/// light-canvas shade, anything else as is.
Color inkColor(int argb) => _lightInk[argb] ?? Color(argb);

/// Fill colours (ARGB): none first, then soft tints of the ink hues.
const backgroundColors = [
  CanvasElement.transparent,
  0xFFFFA8A8,
  0xFFB2F2BB,
  0xFFA5D8FF,
  0xFFFFEC99,
  0xFFEEBEFA,
];

/// Stroke widths offered: thin, bold, extra bold.
const strokeWidths = [1.5, 3.0, 5.0];

/// Text sizes offered: small, medium, large, extra large.
const fontSizes = [16.0, 22.0, 32.0, 48.0];

/// The look given to new elements, and changed together with the selection
/// from the style panel.
final class CanvasStyle {
  const CanvasStyle({
    this.strokeColor = CanvasElement.defaultStrokeColor,
    this.backgroundColor = CanvasElement.transparent,
    this.fillStyle = FillStyle.hachure,
    this.strokeWidth = 3,
    this.strokeStyle = StrokeStyle.solid,
    this.opacity = 100,
    this.rounded = true,
    this.startArrowhead = Arrowhead.none,
    this.endArrowhead = Arrowhead.arrow,
    this.fontSize = 22,
  });

  final int strokeColor;
  final int backgroundColor;
  final FillStyle fillStyle;
  final double strokeWidth;
  final StrokeStyle strokeStyle;
  final int opacity;
  final bool rounded;
  final Arrowhead startArrowhead;
  final Arrowhead endArrowhead;
  final double fontSize;

  /// The style of [element], e.g. to show in the style panel.
  factory CanvasStyle.of(CanvasElement element, CanvasStyle defaults) =>
      CanvasStyle(
        strokeColor: element.strokeColor,
        backgroundColor: element.backgroundColor,
        fillStyle: element.fillStyle,
        strokeWidth: element.strokeWidth,
        strokeStyle: element.strokeStyle,
        opacity: element.opacity,
        rounded: element.rounded,
        startArrowhead: element.type == ElementType.arrow
            ? element.startArrowhead
            : defaults.startArrowhead,
        endArrowhead: element.type == ElementType.arrow
            ? element.endArrowhead
            : defaults.endArrowhead,
        fontSize: element.type == ElementType.text
            ? element.fontSize
            : defaults.fontSize,
      );

  CanvasStyle copyWith({
    int? strokeColor,
    int? backgroundColor,
    FillStyle? fillStyle,
    double? strokeWidth,
    StrokeStyle? strokeStyle,
    int? opacity,
    bool? rounded,
    Arrowhead? startArrowhead,
    Arrowhead? endArrowhead,
    double? fontSize,
  }) => CanvasStyle(
    strokeColor: strokeColor ?? this.strokeColor,
    backgroundColor: backgroundColor ?? this.backgroundColor,
    fillStyle: fillStyle ?? this.fillStyle,
    strokeWidth: strokeWidth ?? this.strokeWidth,
    strokeStyle: strokeStyle ?? this.strokeStyle,
    opacity: opacity ?? this.opacity,
    rounded: rounded ?? this.rounded,
    startArrowhead: startArrowhead ?? this.startArrowhead,
    endArrowhead: endArrowhead ?? this.endArrowhead,
    fontSize: fontSize ?? this.fontSize,
  );

  /// [element] given this style, as far as it applies to its type.
  CanvasElement applyTo(CanvasElement element) => element.copyWith(
    strokeColor: strokeColor,
    backgroundColor: element.isShape ? backgroundColor : null,
    fillStyle: element.isShape ? fillStyle : null,
    strokeWidth: element.type == ElementType.text ? null : strokeWidth,
    strokeStyle: strokeStyle,
    opacity: opacity,
    rounded: rounded,
    startArrowhead: element.type == ElementType.arrow ? startArrowhead : null,
    endArrowhead: element.type == ElementType.arrow ? endArrowhead : null,
    fontSize: element.type == ElementType.text ? fontSize : null,
  );
}
