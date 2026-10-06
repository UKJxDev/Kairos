import 'package:flutter/material.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_widgets/kairos_widgets.dart';

import 'profile/profile_avatar.dart';

/// The top of the Daily View: day navigation, then the selected day's date.
///
/// The navigation bar has the profile picture at the left (opening the
/// profile), then a pill with previous day, the selected day, and next
/// day. The middle names the selected day relative to today ("Today",
/// "Yesterday", "Tomorrow", or a short date) and opens a date picker. A
/// button at the top right, showing today's day of the month, returns to
/// today.
class DayHeader extends StatelessWidget {
  const DayHeader({
    super.key,
    required this.date,
    required this.today,
    required this.onPreviousDay,
    required this.onNextDay,
    required this.onPickDate,
    required this.onToday,
    this.profile,
    this.onProfile,
  });

  final DateTime date;
  final DateTime today;
  final VoidCallback onPreviousDay;
  final VoidCallback onNextDay;
  final VoidCallback onPickDate;
  final VoidCallback onToday;

  /// Shown at the left, opening the profile with [onProfile].
  final Profile? profile;
  final VoidCallback? onProfile;

  static const profileTooltip = 'Profile';

  /// Identifies the middle of the pill, which opens the date picker.
  static const dateButtonKey = ValueKey('day-header-date');

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // As wide as the today button, so the pill stays centered.
              SizedBox(
                width: 48,
                child: profile == null
                    ? null
                    : IconButton(
                        tooltip: profileTooltip,
                        padding: EdgeInsets.zero,
                        onPressed: onProfile,
                        icon: DecoratedBox(
                          decoration: const BoxDecoration(
                            color: KairosColors.surface,
                            shape: BoxShape.circle,
                            boxShadow: KairosShadows.soft,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(2.5),
                            child: Hero(
                              tag: profileHeroTag,
                              child: ProfileAvatar(profile: profile!, size: 38),
                            ),
                          ),
                        ),
                      ),
              ),
              // Scales down rather than overflowing on very narrow screens.
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: KairosColors.surface,
                        borderRadius: BorderRadius.circular(28),
                        boxShadow: KairosShadows.soft,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Previous day',
                              icon: const Icon(Icons.chevron_left),
                              color: KairosColors.textPrimary,
                              onPressed: onPreviousDay,
                            ),
                            Tooltip(
                              message: 'Pick a date',
                              child: TextButton(
                                key: dateButtonKey,
                                onPressed: onPickDate,
                                style: TextButton.styleFrom(
                                  backgroundColor: KairosColors.accent,
                                  foregroundColor: KairosColors.onAccent,
                                  shape: const StadiumBorder(),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  // A fixed width keeps the pill from changing
                                  // size as the label changes from day to day.
                                  fixedSize: const Size(136, 44),
                                  textStyle: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    // Long labels (e.g. "Sep 30, 2027") shrink to
                                    // fit rather than widening the pill.
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          relativeDayLabel(date, today),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 2),
                                    const Icon(Icons.expand_more, size: 18),
                                  ],
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Next day',
                              icon: const Icon(Icons.chevron_right),
                              color: KairosColors.textPrimary,
                              onPressed: onNextDay,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // A white circle, like the profile picture opposite.
              DecoratedBox(
                decoration: const BoxDecoration(
                  color: KairosColors.surface,
                  shape: BoxShape.circle,
                  boxShadow: KairosShadows.soft,
                ),
                child: IconButton(
                  tooltip: 'Go to today',
                  color: KairosColors.textPrimary,
                  icon: _TodayIcon(day: today.day),
                  onPressed: onToday,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            // Cross-fades as the day changes.
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.centerLeft,
                children: [...previous, ?current],
              ),
              child: Text(
                dayHeading(date, today),
                key: ValueKey(date),
                style: KairosText.heading(34),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A small calendar-page outline with [day] in the middle: the "go to today"
/// icon. Drawn in the surrounding icon color.
class _TodayIcon extends StatelessWidget {
  const _TodayIcon({required this.day});

  final int day;

  @override
  Widget build(BuildContext context) {
    final color = IconTheme.of(context).color ?? KairosColors.textSecondary;
    return SizedBox.square(
      dimension: 24,
      child: CustomPaint(
        painter: _TodayOutlinePainter(color),
        child: Center(
          child: Text(
            '$day',
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              height: 1,
            ),
          ),
        ),
      ),
    );
  }
}

/// A rounded square whose sides bow slightly inward.
class _TodayOutlinePainter extends CustomPainter {
  const _TodayOutlinePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 2.0;
    const corner = 4.0;
    const bow = 1.5;
    final l = inset, t = inset;
    final r = size.width - inset, b = size.height - inset;
    final midY = size.height / 2, midX = size.width / 2;
    final path = Path()
      ..moveTo(l + corner, t)
      ..quadraticBezierTo(midX, t + bow, r - corner, t)
      ..quadraticBezierTo(r, t, r, t + corner)
      ..quadraticBezierTo(r - bow, midY, r, b - corner)
      ..quadraticBezierTo(r, b, r - corner, b)
      ..quadraticBezierTo(midX, b - bow, l + corner, b)
      ..quadraticBezierTo(l, b, l, b - corner)
      ..quadraticBezierTo(l + bow, midY, l, t + corner)
      ..quadraticBezierTo(l, t, l + corner, t)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TodayOutlinePainter oldDelegate) =>
      oldDelegate.color != color;
}
