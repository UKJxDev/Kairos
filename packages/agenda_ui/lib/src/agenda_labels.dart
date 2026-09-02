import 'package:flutter/material.dart';
import 'package:kairos_core/kairos_core.dart';

/// E.g. "9:00 AM" (or "09:00" where the phone uses a 24-hour clock).
String formatMinuteOfDay(BuildContext context, int minuteOfDay) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay(hour: minuteOfDay ~/ 60, minute: minuteOfDay % 60),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );

/// E.g. "Weekly".
String repeatLabel(RepeatRule rule) => switch (rule) {
  RepeatRule.never => 'Never',
  RepeatRule.daily => 'Daily',
  RepeatRule.weekly => 'Weekly',
  RepeatRule.monthly => 'Monthly',
  RepeatRule.yearly => 'Yearly',
};

/// [items] split into those with no set time (untimed or undated) and those
/// at a time of day, each keeping its order.
({List<AgendaItem> anytime, List<AgendaItem> scheduled}) splitByTime(
  List<AgendaItem> items,
) {
  bool isScheduled(AgendaItem item) =>
      item.date != null && item.minuteOfDay != null;
  return (
    anytime: [
      for (final item in items)
        if (!isScheduled(item)) item,
    ],
    scheduled: [
      for (final item in items)
        if (isScheduled(item)) item,
    ],
  );
}
