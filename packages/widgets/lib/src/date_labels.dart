/// Short English labels for days, shared by the date pill and agenda chips.
library;

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// E.g. "Fri, Aug 28", with the year added outside [today]'s year.
String dayHeading(DateTime date, DateTime today) {
  final base =
      '${_weekdays[date.weekday - 1]}, ${_months[date.month - 1]} ${date.day}';
  return date.year == today.year ? base : '$base, ${date.year}';
}

/// "Today", "Yesterday", "Tomorrow", or e.g. "Oct 20" (with the year added
/// outside [today]'s year).
String relativeDayLabel(DateTime date, DateTime today) {
  // Calendar days between the dates, in UTC so DST can't skew the count.
  final days = DateTime.utc(
    date.year,
    date.month,
    date.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  switch (days) {
    case 0:
      return 'Today';
    case -1:
      return 'Yesterday';
    case 1:
      return 'Tomorrow';
  }
  final base = '${_months[date.month - 1]} ${date.day}';
  return date.year == today.year ? base : '$base, ${date.year}';
}

const _fullMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// E.g. "November", with the year added outside [today]'s year
/// ("January 2027").
String monthHeading(DateTime month, DateTime today) {
  final name = _fullMonths[month.month - 1];
  return month.year == today.year ? name : '$name ${month.year}';
}
