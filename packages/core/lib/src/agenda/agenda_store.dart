import 'dart:async';

import 'agenda_item.dart';
import 'agenda_list.dart';

/// Where agenda items are kept. Implemented by the persistence layer (and by
/// [InMemoryAgendaStore] for tests).
abstract interface class AgendaStore {
  /// The items due on [day] — plus, with [includeUndated], the items without
  /// a date — updated whenever they change.
  Stream<List<AgendaItem>> watchDay(
    DateTime day, {
    bool includeUndated = false,
  });

  /// Every item, on any day or none, updated whenever they change.
  Stream<List<AgendaItem>> watchAll();

  /// Unfinished items with an alarm set, e.g. to reschedule them all.
  Future<List<AgendaItem>> withAlarms();

  Future<AgendaItem?> get(int id);

  /// Inserts [item] (when its id is null) or updates it; returns it as
  /// stored, with its id.
  Future<AgendaItem> save(AgendaItem item);

  Future<void> delete(int id);

  /// Whether any stored item refers to the photo at [path].
  Future<bool> isPhotoInUse(String path);

  /// Gives the items with [ids] the positions 0, 1, 2… in that order, as
  /// one change.
  Future<void> setPositions(List<int> ids);

  /// The named lists, oldest first, updated whenever they change.
  Stream<List<AgendaList>> watchLists();

  /// Inserts [list] (when its id is null) or updates it; returns it as
  /// stored, with its id.
  Future<AgendaList> saveList(AgendaList list);

  /// Deletes the list with [id]. Its items stay, in no list.
  Future<void> deleteList(int id);
}

/// Schedules the phone's alarm notifications for agenda items. Implemented
/// by the platform-integrations layer.
abstract interface class ReminderScheduler {
  /// Schedules (or reschedules) the alarm for [item], which has an id and a
  /// due time in the future.
  Future<void> schedule(AgendaItem item);

  /// Cancels the alarm for the item with [itemId], if any.
  Future<void> cancel(int itemId);
}

/// An [AgendaStore] kept in memory.
final class InMemoryAgendaStore implements AgendaStore {
  final _items = <int, AgendaItem>{};
  final _lists = <int, AgendaList>{};
  final _changes = StreamController<void>.broadcast();
  var _nextId = 1;
  var _nextListId = 1;

  Stream<T> _watch<T>(T Function() current) async* {
    yield current();
    await for (final _ in _changes.stream) {
      yield current();
    }
  }

  @override
  Stream<List<AgendaItem>> watchDay(
    DateTime day, {
    bool includeUndated = false,
  }) => _watch(
    () => [
      for (final item in _items.values)
        if (item.date == day || (includeUndated && item.date == null)) item,
    ],
  );

  @override
  Stream<List<AgendaItem>> watchAll() => _watch(() => [..._items.values]);

  @override
  Future<List<AgendaItem>> withAlarms() async => [
    for (final item in _items.values)
      if (item.alarm && !item.completed) item,
  ];

  @override
  Future<AgendaItem?> get(int id) async => _items[id];

  @override
  Future<AgendaItem> save(AgendaItem item) async {
    final stored = item.id == null ? item.copyWith(id: _nextId++) : item;
    _items[stored.id!] = stored;
    _changes.add(null);
    return stored;
  }

  @override
  Future<void> delete(int id) async {
    _items.remove(id);
    _changes.add(null);
  }

  @override
  Future<bool> isPhotoInUse(String path) async =>
      _items.values.any((item) => item.photoPath == path);

  @override
  Future<void> setPositions(List<int> ids) async {
    for (final (position, id) in ids.indexed) {
      final item = _items[id];
      if (item != null) _items[id] = item.copyWith(position: position);
    }
    _changes.add(null);
  }

  @override
  Stream<List<AgendaList>> watchLists() => _watch(() => [..._lists.values]);

  @override
  Future<AgendaList> saveList(AgendaList list) async {
    final stored = list.id == null
        ? AgendaList(
            id: _nextListId++,
            name: list.name,
            colorIndex: list.colorIndex,
          )
        : list;
    _lists[stored.id!] = stored;
    _changes.add(null);
    return stored;
  }

  @override
  Future<void> deleteList(int id) async {
    _lists.remove(id);
    for (final item in [..._items.values]) {
      if (item.listId == id) _items[item.id!] = item.copyWith(clearList: true);
    }
    _changes.add(null);
  }
}
