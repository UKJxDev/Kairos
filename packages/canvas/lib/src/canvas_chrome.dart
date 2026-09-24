import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_widgets/kairos_widgets.dart';

import 'canvas_style.dart';

/// What a one-finger gesture on the canvas does.
enum CanvasTool {
  select('Select'),
  rectangle('Rectangle'),
  diamond('Diamond'),
  ellipse('Ellipse'),
  arrow('Arrow'),
  line('Line'),
  pencil('Draw'),
  text('Text'),
  image('Insert image'),
  eraser('Eraser');

  const CanvasTool(this.tooltip);

  final String tooltip;

  /// The element type this tool creates by dragging, if any.
  ElementType? get creates => switch (this) {
    rectangle => ElementType.rectangle,
    diamond => ElementType.diamond,
    ellipse => ElementType.ellipse,
    arrow => ElementType.arrow,
    line => ElementType.line,
    _ => null,
  };

  Widget icon({double size = 22, Color? color}) => switch (this) {
    select => _PaintedIcon(_cursor, size: size, color: color),
    rectangle => Icon(Icons.crop_square, size: size, color: color),
    diamond => _PaintedIcon(_diamond, size: size, color: color),
    ellipse => Icon(Icons.circle_outlined, size: size, color: color),
    arrow => Icon(Icons.east, size: size, color: color),
    line => Icon(Icons.horizontal_rule, size: size, color: color),
    pencil => Icon(Icons.edit_outlined, size: size, color: color),
    text => Icon(Icons.text_fields, size: size, color: color),
    image => Icon(Icons.image_outlined, size: size, color: color),
    eraser => _PaintedIcon(_eraser, size: size, color: color),
  };
}

/// A round tool button; [selected] fills it with the accent.
class ToolButton extends StatelessWidget {
  const ToolButton({
    super.key,
    required this.tooltip,
    required this.child,
    required this.onPressed,
    this.selected = false,
    this.size = 40,
  });

  final String tooltip;
  final Widget child;
  final VoidCallback? onPressed;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? KairosColors.accent : Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: SizedBox.square(
              dimension: size,
              child: Center(
                child: IconTheme.merge(
                  data: IconThemeData(
                    color: onPressed == null
                        ? KairosColors.textMuted
                        : selected
                        ? KairosColors.onAccent
                        : KairosColors.textPrimary,
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A floating white pill with the soft shadow, holding tool buttons.
class FloatingBar extends StatelessWidget {
  const FloatingBar({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: KairosShadows.soft,
      ),
      child: Material(
        color: KairosColors.surface,
        borderRadius: BorderRadius.circular(28),
        child: Padding(
          padding: padding ?? const EdgeInsets.all(6),
          child: child,
        ),
      ),
    );
  }
}

class _PaintedIcon extends StatelessWidget {
  const _PaintedIcon(this.draw, {required this.size, this.color});

  final void Function(Canvas canvas, double unit, Paint paint) draw;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? IconTheme.of(context).color ?? Colors.white;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _IconPainter(draw, color)),
    );
  }
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.draw, this.color);

  final void Function(Canvas canvas, double unit, Paint paint) draw;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    draw(
      canvas,
      size.shortestSide / 24,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.shortestSide / 13
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_IconPainter oldDelegate) => oldDelegate.color != color;
}

void _cursor(Canvas canvas, double u, Paint paint) {
  final path = Path()
    ..moveTo(6 * u, 4 * u)
    ..lineTo(18 * u, 13 * u)
    ..lineTo(12.5 * u, 14 * u)
    ..lineTo(15.5 * u, 20 * u)
    ..lineTo(13 * u, 21 * u)
    ..lineTo(10 * u, 15.5 * u)
    ..lineTo(6 * u, 19 * u)
    ..close();
  canvas.drawPath(path, paint..style = PaintingStyle.fill);
}

void _diamond(Canvas canvas, double u, Paint paint) {
  // A rounded square turned an eighth about the center.
  canvas
    ..save()
    ..translate(12 * u, 12 * u)
    ..rotate(math.pi / 4)
    ..drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: 13 * u, height: 13 * u),
        Radius.circular(2 * u),
      ),
      paint,
    )
    ..restore();
}

void _eraser(Canvas canvas, double u, Paint paint) {
  canvas
    ..save()
    ..translate(12 * u, 12 * u)
    ..rotate(-math.pi / 4)
    ..translate(-12 * u, -12 * u);
  final body = RRect.fromRectAndRadius(
    Rect.fromLTWH(4 * u, 8 * u, 16 * u, 8 * u),
    Radius.circular(2 * u),
  );
  canvas
    ..drawRRect(body, paint)
    ..drawLine(Offset(11 * u, 8 * u), Offset(11 * u, 16 * u), paint)
    ..restore()
    ..drawLine(Offset(9 * u, 20.5 * u), Offset(20 * u, 20.5 * u), paint);
}

/// The style panel: colours, fill, stroke, corners, arrowheads, text size,
/// and opacity. Shows [style] and reports each change through [onChanged].
/// [types] are the kinds of element it applies to, so only the relevant
/// sections show (all of them when empty, i.e. for the next element drawn).
class StylePanel extends StatelessWidget {
  const StylePanel({
    super.key,
    required this.style,
    required this.types,
    required this.onChanged,
  });

  final CanvasStyle style;
  final Set<ElementType> types;
  final ValueChanged<CanvasStyle> onChanged;

  static Key strokeColorKey(int index) => ValueKey('stroke-color-$index');
  static Key backgroundColorKey(int index) =>
      ValueKey('background-color-$index');

  bool _any(bool Function(ElementType type) test) =>
      types.isEmpty || types.any(test);

  @override
  Widget build(BuildContext context) {
    final shapes = _any(
      (t) =>
          t == ElementType.rectangle ||
          t == ElementType.diamond ||
          t == ElementType.ellipse,
    );
    final stroked = _any(
      (t) => t != ElementType.text && t != ElementType.image,
    );
    final cornered = _any(
      (t) => t == ElementType.rectangle || t == ElementType.diamond,
    );
    final arrows = _any((t) => t == ElementType.arrow);
    final text = _any((t) => t == ElementType.text);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Label('Stroke'),
            _Swatches(
              colors: strokeColors,
              selected: style.strokeColor,
              keyFor: strokeColorKey,
              onSelected: (c) => onChanged(style.copyWith(strokeColor: c)),
            ),
            if (shapes) ...[
              _Label('Background'),
              _Swatches(
                colors: backgroundColors,
                selected: style.backgroundColor,
                keyFor: backgroundColorKey,
                onSelected: (c) =>
                    onChanged(style.copyWith(backgroundColor: c)),
              ),
              _Label('Fill'),
              _Choices<FillStyle>(
                values: FillStyle.values,
                selected: style.fillStyle,
                label: (v) => switch (v) {
                  FillStyle.hachure => 'Hachure',
                  FillStyle.crossHatch => 'Cross-hatch',
                  FillStyle.solid => 'Solid',
                },
                onSelected: (v) => onChanged(style.copyWith(fillStyle: v)),
              ),
            ],
            if (stroked) ...[
              _Label('Stroke width'),
              _Choices<double>(
                values: strokeWidths,
                selected: style.strokeWidth,
                label: (v) => switch (strokeWidths.indexOf(v)) {
                  0 => 'Thin',
                  1 => 'Bold',
                  _ => 'Extra bold',
                },
                onSelected: (v) => onChanged(style.copyWith(strokeWidth: v)),
              ),
              _Label('Stroke style'),
              _Choices<StrokeStyle>(
                values: StrokeStyle.values,
                selected: style.strokeStyle,
                label: (v) => switch (v) {
                  StrokeStyle.solid => 'Solid',
                  StrokeStyle.dashed => 'Dashed',
                  StrokeStyle.dotted => 'Dotted',
                },
                onSelected: (v) => onChanged(style.copyWith(strokeStyle: v)),
              ),
            ],
            if (cornered) ...[
              _Label('Corners'),
              _Choices<bool>(
                values: const [false, true],
                selected: style.rounded,
                label: (v) => v ? 'Round' : 'Sharp',
                onSelected: (v) => onChanged(style.copyWith(rounded: v)),
              ),
            ],
            if (arrows) ...[
              _Label('Arrow start'),
              _Choices<Arrowhead>(
                values: Arrowhead.values,
                selected: style.startArrowhead,
                label: _arrowheadLabel,
                onSelected: (v) => onChanged(style.copyWith(startArrowhead: v)),
              ),
              _Label('Arrow end'),
              _Choices<Arrowhead>(
                values: Arrowhead.values,
                selected: style.endArrowhead,
                label: _arrowheadLabel,
                onSelected: (v) => onChanged(style.copyWith(endArrowhead: v)),
              ),
            ],
            if (text) ...[
              _Label('Text size'),
              _Choices<double>(
                values: fontSizes,
                selected: style.fontSize,
                label: (v) => ['S', 'M', 'L', 'XL'][fontSizes.indexOf(v)],
                onSelected: (v) => onChanged(style.copyWith(fontSize: v)),
              ),
            ],
            _Label('Opacity ${style.opacity}%'),
            Slider(
              value: style.opacity.toDouble(),
              min: 10,
              max: 100,
              divisions: 9,
              activeColor: KairosColors.accent,
              onChanged: (v) => onChanged(style.copyWith(opacity: v.round())),
            ),
          ],
        ),
      ),
    );
  }

  static String _arrowheadLabel(Arrowhead value) => switch (value) {
    Arrowhead.none => 'None',
    Arrowhead.arrow => 'Arrow',
    Arrowhead.triangle => 'Triangle',
    Arrowhead.dot => 'Dot',
  };
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 8),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
        color: KairosColors.textSecondary,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _Swatches extends StatelessWidget {
  const _Swatches({
    required this.colors,
    required this.selected,
    required this.keyFor,
    required this.onSelected,
  });

  final List<int> colors;
  final int selected;
  final Key Function(int index) keyFor;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final (index, color) in colors.indexed)
          InkResponse(
            key: keyFor(index),
            onTap: () => onSelected(color),
            radius: 22,
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: inkColor(color),
                shape: BoxShape.circle,
                border: Border.all(
                  color: color == selected
                      ? KairosColors.accent
                      : KairosColors.outline,
                  width: color == selected ? 3 : 1,
                ),
              ),
              // "No fill" shows as a slashed circle.
              child: color == CanvasElement.transparent
                  ? const Icon(
                      Icons.block,
                      size: 20,
                      color: KairosColors.textMuted,
                    )
                  : null,
            ),
          ),
      ],
    );
  }
}

class _Choices<T> extends StatelessWidget {
  const _Choices({
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelected,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) label;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final value in values)
          ChoiceChip(
            label: Text(label(value)),
            selected: value == selected,
            selectedColor: KairosColors.accent,
            backgroundColor: KairosColors.surfaceRaised,
            shape: const StadiumBorder(),
            side: BorderSide.none,
            labelStyle: TextStyle(
              fontWeight: FontWeight.w600,
              color: value == selected
                  ? Colors.white
                  : KairosColors.textPrimary,
            ),
            showCheckmark: false,
            onSelected: (_) => onSelected(value),
          ),
      ],
    );
  }
}
