import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'kairos_theme.dart';

/// The on-screen rectangle of the widget [context] belongs to, e.g. a card
/// about to open as [ExpandPageRoute].
Rect globalRectOf(BuildContext context) {
  final box = context.findRenderObject()! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// A page that grows out of a card: the card's rounded rectangle [from]
/// expands to fill the screen, its colour going from the card's
/// ([cardColor]) to the page's ([color]), while the page fades in over it;
/// on the way back it shrinks into the card again.
class ExpandPageRoute<T> extends PageRouteBuilder<T> {
  ExpandPageRoute({
    required WidgetBuilder builder,
    required Rect from,
    double fromRadius = 20,
    Color cardColor = KairosColors.surface,
    Color color = KairosColors.background,
  }) : super(
         transitionDuration: const Duration(milliseconds: 460),
         reverseTransitionDuration: const Duration(milliseconds: 380),
         pageBuilder: (context, _, _) => builder(context),
         transitionsBuilder: (context, animation, _, child) => _Expanding(
           animation: animation,
           from: from,
           fromRadius: fromRadius,
           cardColor: cardColor,
           color: color,
           child: child,
         ),
       );
}

class _Expanding extends StatelessWidget {
  const _Expanding({
    required this.animation,
    required this.from,
    required this.fromRadius,
    required this.cardColor,
    required this.color,
    required this.child,
  });

  final Animation<double> animation;
  final Rect from;
  final double fromRadius;
  final Color cardColor;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final grow = CurvedAnimation(
      parent: animation,
      curve: Curves.easeInOutCubic,
      reverseCurve: Curves.easeInOutCubic,
    );
    // The page shows once the card has mostly grown, and goes first on the
    // way back.
    final reveal = CurvedAnimation(
      parent: animation,
      curve: const Interval(0.35, 1, curve: Curves.easeOut),
      reverseCurve: const Interval(0.45, 1, curve: Curves.easeIn),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final screen = Offset.zero & constraints.biggest;
        return AnimatedBuilder(
          animation: grow,
          child: FadeTransition(opacity: reveal, child: child),
          builder: (context, page) {
            final t = grow.value;
            final rect = Rect.lerp(from, screen, t)!;
            final radius = Radius.circular(lerpDouble(fromRadius, 0, t)!);
            final shape = RRect.fromRectAndRadius(rect, radius);
            return ClipPath(
              clipper: _RRectClipper(shape),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Clear at the very start and end, so the real card shows
                  // through instead of snapping in.
                  ColoredBox(
                    color: Color.lerp(cardColor, color, t)!.withValues(
                      alpha: Curves.easeOut.transform((t / 0.2).clamp(0, 1)),
                    ),
                  ),
                  page!,
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _RRectClipper extends CustomClipper<Path> {
  const _RRectClipper(this.shape);

  final RRect shape;

  @override
  Path getClip(Size size) => Path()..addRRect(shape);

  @override
  bool shouldReclip(_RRectClipper oldClipper) => oldClipper.shape != shape;
}

/// A page that slides in a little from the left while fading in, as for
/// something opened from the top-left corner.
class SlideFromLeftRoute<T> extends PageRouteBuilder<T> {
  SlideFromLeftRoute({required WidgetBuilder builder})
    : super(
        transitionDuration: const Duration(milliseconds: 420),
        reverseTransitionDuration: const Duration(milliseconds: 340),
        pageBuilder: (context, _, _) => builder(context),
        transitionsBuilder: (context, animation, _, child) {
          final eased = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          // The page turns opaque within the first half, so the page
          // beneath doesn't show through for long.
          final fade = CurvedAnimation(
            parent: animation,
            curve: const Interval(0, 0.5, curve: Curves.easeOut),
            reverseCurve: const Interval(0.3, 1, curve: Curves.easeIn),
          );
          return FadeTransition(
            opacity: fade,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(-0.12, 0),
                end: Offset.zero,
              ).animate(eased),
              child: child,
            ),
          );
        },
      );
}

/// [child] arriving with its page: it fades in and drifts into place by
/// [offset] (a fraction of its size), starting a little after the page
/// does — the later the [index], the later it comes, so a page's parts
/// arrive one after another. Leaves the same way. Shows plainly outside a
/// route's transition.
class RouteStagger extends StatelessWidget {
  const RouteStagger({
    super.key,
    required this.index,
    required this.child,
    this.offset = const Offset(0, 0.08),
  });

  final int index;
  final Offset offset;
  final Widget child;

  /// How far into the page's transition each step starts.
  static const _step = 0.08;

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context)?.animation;
    if (route == null) return child;
    final start = (0.25 + index * _step).clamp(0.0, 0.8);
    final eased = CurvedAnimation(
      parent: route,
      curve: Interval(start, 1, curve: Curves.easeOutCubic),
      reverseCurve: Interval(start, 1, curve: Curves.easeIn),
    );
    return FadeTransition(
      opacity: eased,
      child: SlideTransition(
        position: Tween(begin: offset, end: Offset.zero).animate(eased),
        child: child,
      ),
    );
  }
}
