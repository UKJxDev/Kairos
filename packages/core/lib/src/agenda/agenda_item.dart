import 'place.dart';

/// How an agenda item repeats.
enum RepeatRule { never, daily, weekly, monthly, yearly }

/// One thing on the Agenda: a task, optionally dated and timed, with notes,
/// a repeat rule, an alarm, a place, and a photo.
///
/// Immutable. [id] is null until the item has been saved.
final class AgendaItem {
  const AgendaItem({
    this.id,
    required this.title,
    this.date,
    this.minuteOfDay,
    this.notes = '',
    this.completed = false,
    this.repeat = RepeatRule.never,
    this.alarm = false,
    this.location,
    this.locationPoint,
    this.photoPath,
    this.listId,
    this.position,
  });

  final int? id;
  final String title;

  /// The calendar day the item is due, at local midnight, or null for an
  /// undated item (shown on Today until it's done).
  final DateTime? date;

  /// Time of day it is due, in minutes after midnight (0–1439), or null for
  /// an item without a time. Only meaningful with a [date].
  final int? minuteOfDay;

  final String notes;
  final bool completed;
  final RepeatRule repeat;

  /// Whether to alert at the due time. Only takes effect with a time.
  final bool alarm;

  /// A place, as text (e.g. an address).
  final String? location;

  /// Where [location] is on the map, when it was chosen there.
  final GeoPoint? locationPoint;

  /// Path of an attached photo file.
  final String? photoPath;

  /// The id of the named list the item is in, if any.
  final int? listId;

  /// Where the user dragged the item among a day's items without a time;
  /// null until then (such items follow, oldest first).
  final int? position;

  /// When the item is due, or null without a date and time.
  DateTime? get dueAt {
    final day = date;
    final minute = minuteOfDay;
    if (day == null || minute == null) return null;
    return DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60);
  }

  /// Whether an alarm should fire for this item at [dueAt].
  bool get hasActiveAlarm => alarm && dueAt != null && !completed;

  AgendaItem copyWith({
    int? id,
    String? title,
    DateTime? date,
    bool clearDate = false,
    int? minuteOfDay,
    bool clearTime = false,
    String? notes,
    bool? completed,
    RepeatRule? repeat,
    bool? alarm,
    String? location,
    GeoPoint? locationPoint,
    bool clearLocation = false,
    String? photoPath,
    bool clearPhoto = false,
    int? listId,
    bool clearList = false,
    int? position,
    bool clearId = false,
  }) => AgendaItem(
    id: clearId ? null : id ?? this.id,
    title: title ?? this.title,
    date: clearDate ? null : date ?? this.date,
    minuteOfDay: clearTime ? null : minuteOfDay ?? this.minuteOfDay,
    notes: notes ?? this.notes,
    completed: completed ?? this.completed,
    repeat: repeat ?? this.repeat,
    alarm: alarm ?? this.alarm,
    location: clearLocation ? null : location ?? this.location,
    locationPoint: clearLocation ? null : locationPoint ?? this.locationPoint,
    photoPath: clearPhoto ? null : photoPath ?? this.photoPath,
    listId: clearList ? null : listId ?? this.listId,
    position: position ?? this.position,
  );

  @override
  bool operator ==(Object other) =>
      other is AgendaItem &&
      other.id == id &&
      other.title == title &&
      other.date == date &&
      other.minuteOfDay == minuteOfDay &&
      other.notes == notes &&
      other.completed == completed &&
      other.repeat == repeat &&
      other.alarm == alarm &&
      other.location == location &&
      other.locationPoint == locationPoint &&
      other.photoPath == photoPath &&
      other.listId == listId &&
      other.position == position;

  @override
  int get hashCode => Object.hash(
    id,
    title,
    date,
    minuteOfDay,
    notes,
    completed,
    repeat,
    alarm,
    location,
    locationPoint,
    photoPath,
    listId,
    position,
  );

  @override
  String toString() =>
      'AgendaItem($id, "$title", $date, $minuteOfDay, '
      'completed: $completed, repeat: ${repeat.name})';
}

/// The day after [date] that [rule] repeats on, or null for
/// [RepeatRule.never]. Monthly and yearly repeats that land on a day the
/// month doesn't have (e.g. the 31st, or Feb 29) use its last day instead.
DateTime? nextOccurrence(DateTime date, RepeatRule rule) {
  DateTime clamped(int year, int month, int day) {
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day > lastDay ? lastDay : day);
  }

  return switch (rule) {
    RepeatRule.never => null,
    RepeatRule.daily => DateTime(date.year, date.month, date.day + 1),
    RepeatRule.weekly => DateTime(date.year, date.month, date.day + 7),
    RepeatRule.monthly => clamped(date.year, date.month + 1, date.day),
    RepeatRule.yearly => clamped(date.year + 1, date.month, date.day),
  };
}

/// Agenda order: unfinished before finished; within each, untimed items
/// first (in the order the user dragged them to), then by time; then by
/// when they were created.
int compareAgendaItems(AgendaItem a, AgendaItem b) {
  if (a.completed != b.completed) return a.completed ? 1 : -1;
  final aTime = a.minuteOfDay ?? -1;
  final bTime = b.minuteOfDay ?? -1;
  if (aTime != bTime) return aTime.compareTo(bTime);
  if (a.minuteOfDay == null && a.position != b.position) {
    // Dragged items first; a new item goes after them.
    if (a.position == null) return 1;
    if (b.position == null) return -1;
    return a.position!.compareTo(b.position!);
  }
  return (a.id ?? 0).compareTo(b.id ?? 0);
}

/// Order across days: undated items first, then by date; within a day, in
/// [compareAgendaItems] order.
int compareByDate(AgendaItem a, AgendaItem b) {
  final aDate = a.date;
  final bDate = b.date;
  if (aDate != bDate) {
    if (aDate == null) return -1;
    if (bDate == null) return 1;
    return aDate.compareTo(bDate);
  }
  return compareAgendaItems(a, b);
}
