import 'package:flutter/material.dart';

import 'kairos_theme.dart';

/// A compact round royal-blue button with a white icon, for a section's primary
/// actions (e.g. in a [SectionCard] header).
///
/// Stays blue even without [onPressed], so a not-yet-built action keeps its
/// look until it is wired up.
class AccentIconButton extends StatelessWidget {
  const AccentIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final Widget icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton.filled(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: icon,
      iconSize: 20,
      style: IconButton.styleFrom(
        backgroundColor: KairosColors.accent,
        foregroundColor: Colors.white,
        disabledBackgroundColor: KairosColors.accent,
        disabledForegroundColor: Colors.white,
        fixedSize: const Size(40, 40),
        minimumSize: const Size(40, 40),
        padding: EdgeInsets.zero,
        shape: const CircleBorder(),
      ),
    );
  }
}
