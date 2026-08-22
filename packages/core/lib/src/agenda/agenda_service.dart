import 'agenda_item.dart';
import 'agenda_list.dart';
import 'agenda_store.dart';

/// The Agenda's rules: saving, completing, and deleting items, and keeping
/// their alarms and photo files in step.
final class AgendaService {
  AgendaService({
    required this.store,
    required this.reminders,
    required this.deletePhotoFile,
    this.now = DateTime.now,
  });

  final AgendaStore store;
  final ReminderScheduler reminders;

  /// Removes a photo file that no item refers to any more.
  final Future<void> Function(String path) deletePhotoFile;
  final DateTime Function() now;

  DateTime get _today {
    final current = now();
    return DateTime(current.year, current.month, current.day);
  }

  /// The items due on [day] — and, when [day] is today, the undated ones —
  /// in Agenda order.
  Stream<List<AgendaItem>> watchDay(DateTime day) => store
      .watchDay(day, includeUndated: day == _today)
      .map((items) => [...items]..sort(compareAgendaItems));

  /// Every item, undated first and then by date.
  Stream<List<AgendaItem>> watchAll() =>
      store.watchAll().map((items) => [...items]..sort(compareByDate));

  /// Keeps [items] (a day's items without a time) in the order given.
  Future<void> reorder(List<AgendaItem> items) =>
      store.setPositions([for (final item in items) item.id!]);

  Stream<List<AgendaList>> watchLists() => store.watchLists();

  Future<AgendaList> saveList(AgendaList list) => store.saveList(list);

  /// Deletes [list]; its items stay, in no list.
  Future<void> deleteList(AgendaList list) => store.deleteList(list.id!);

  /// Re-registers the alarms of all unfinished items, e.g. at startup after
  /// the way alarms are delivered has changed.
  Future<void> rescheduleAlarms() async {
    for (final item in await store.withAlarms()) {
      await _syncAlarm(item);
    }
  }

  /// Brings the alarms of the items with [ids] in step after they changed
  /// without this service (e.g. by sync): scheduled for those with an
  /// alarm still to come, cancelled for the rest and for deleted items.
  Future<void> refreshAlarms(Iterable<int> ids) async {
    for (final id in ids) {
      final item = await store.get(id);
      if (item == null) {
        await reminders.cancel(id);
      } else {
        await _syncAlarm(item);
      }
    }
  }

  /// Saves a new or edited [item], updating its alarm and removing a photo
  /// it no longer uses.
  Future<AgendaItem> save(AgendaItem item) async {
    final previous = item.id == null ? null : await store.get(item.id!);
    final saved = await store.save(item);
    await _syncAlarm(saved);
    final oldPhoto = previous?.photoPath;
    if (oldPhoto != null && oldPhoto != saved.photoPath) {
      await _releasePhoto(oldPhoto);
    }
    return saved;
  }

  /// Marks [item] done or not done.
  ///
  /// Completing a repeating item records a finished copy on its day and
  /// moves the item itself on to its next occurrence (still unfinished,
  /// with its alarm rescheduled). The finished copy no longer repeats.
  ///
  /// Completing an undated item files it under today, so finished items
  /// don't stay on Today forever.
  Future<void> setCompleted(AgendaItem item, bool completed) async {
    final date = item.date;
    if (completed && date == null) {
      await save(item.copyWith(completed: true, date: _today));
      return;
    }
    final next = date == null ? null : nextOccurrence(date, item.repeat);
    if (completed && next != null) {
      await store.save(
        item.copyWith(
          clearId: true,
          completed: true,
          repeat: RepeatRule.never,
          alarm: false,
        ),
      );
      await save(item.copyWith(date: next, completed: false));
      return;
    }
    await save(item.copyWith(completed: completed));
  }

  /// Deletes [item] with its alarm, and its photo unless another item still
  /// uses it.
  Future<void> delete(AgendaItem item) async {
    final id = item.id;
    if (id == null) return;
    await store.delete(id);
    await reminders.cancel(id);
    final photo = item.photoPath;
    if (photo != null) await _releasePhoto(photo);
  }

  Future<void> _syncAlarm(AgendaItem item) async {
    final dueAt = item.dueAt;
    if (item.hasActiveAlarm && dueAt != null && dueAt.isAfter(now())) {
      await reminders.schedule(item);
    } else {
      await reminders.cancel(item.id!);
    }
  }

  Future<void> _releasePhoto(String path) async {
    if (!await store.isPhotoInUse(path)) await deletePhotoFile(path);
  }
}
