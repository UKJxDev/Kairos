import 'package:flutter/material.dart';

import 'kairos_theme.dart';

/// A soft white card holding one section of the day, headed by an icon in a
/// tinted circle, a bold title, and optional [actions] on the right of the same line.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
    this.expandChild = false,
    this.actions = const [],
  });

  final IconData icon;
  final String title;
  final Widget child;

  /// Whether [child] fills the card's remaining height (the card must then
  /// have a bounded height).
  final bool expandChild;

  /// Buttons shown at the right end of the title line.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: KairosColors.surface,
        borderRadius: BorderRadius.circular(28),
        boxShadow: KairosShadows.soft,
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: expandChild ? MainAxisSize.max : MainAxisSize.min,
          children: [
            Row(
              children: [
                DecoratedBox(
                  decoration: const BoxDecoration(
                    color: KairosColors.surfaceRaised,
                    shape: BoxShape.circle,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(9),
                    child: Icon(icon, size: 20, color: KairosColors.accent),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: KairosText.heading(20),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                for (final (index, action) in actions.indexed) ...[
                  if (index > 0) const SizedBox(width: 8),
                  action,
                ],
              ],
            ),
            const SizedBox(height: 14),
            if (expandChild) Expanded(child: child) else child,
          ],
        ),
      ),
    );
  }
}
