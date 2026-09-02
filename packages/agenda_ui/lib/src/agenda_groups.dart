import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_widgets/kairos_widgets.dart';

/// A titled run of items on a list page, e.g. "Tomorrow" or "November".
final class AgendaGroup {
  const AgendaGroup(this.title, this.items);

  final String title;
  final List<AgendaItem> items;
}

DateTime _addDays(DateTime day, int days) =>
    DateTime(day.year, day.month, day.day + days);

/// [items] (in date order) grouped by when they're due, as in a planner:
/// "No date" and "Overdue" first when there are any, then Today, Tomorrow,
/// and each of the next five days (shown even when empty), then "Rest of
/// October" (this month) and each later month that has items.
List<AgendaGroup> groupByDueDate(List<AgendaItem> items, DateTime today) {
  final weekEnd = _addDays(today, 7);
  final undated = <AgendaItem>[];
  final overdue = <AgendaItem>[];
  final week = [for (var i = 0; i < 7; i++) <AgendaItem>[]];
  // Later items by month (first of the month), in order.
  final later = <DateTime, List<AgendaItem>>{};
  for (final item in items) {
    final date = item.date;
    if (date == null) {
      undated.add(item);
    } else if (date.isBefore(today)) {
      overdue.add(item);
    } else if (date.isBefore(weekEnd)) {
      week[DateTime.utc(
            date.year,
            date.month,
            date.day,
          ).difference(DateTime.utc(today.year, today.month, today.day)).inDays]
          .add(item);
    } else {
      later.putIfAbsent(DateTime(date.year, date.month), () => []).add(item);
    }
  }

  return [
    if (undated.isNotEmpty) AgendaGroup('No date', undated),
    if (overdue.isNotEmpty) AgendaGroup('Overdue', overdue),
    for (final (offset, dayItems) in week.indexed)
      AgendaGroup(switch (offset) {
        0 => 'Today',
        1 => 'Tomorrow',
        _ => dayHeading(_addDays(today, offset), today),
      }, dayItems),
    for (final MapEntry(key: month, value: monthItems) in later.entries)
      AgendaGroup(
        month.year == today.year && month.month == today.month
            ? 'Rest of ${monthHeading(month, today)}'
            : monthHeading(month, today),
        monthItems,
      ),
  ];
}

/// Finished [items] grouped by day, most recent first ("Today",
/// "Yesterday", "Oct 3").
List<AgendaGroup> groupByDayDescending(List<AgendaItem> items, DateTime today) {
  final byDay = <DateTime?, List<AgendaItem>>{};
  for (final item in items.reversed) {
    byDay.putIfAbsent(item.date, () => []).add(item);
  }
  return [
    for (final MapEntry(key: day, value: dayItems) in byDay.entries)
      AgendaGroup(
        day == null ? 'No date' : relativeDayLabel(day, today),
        dayItems,
      ),
  ];
}
