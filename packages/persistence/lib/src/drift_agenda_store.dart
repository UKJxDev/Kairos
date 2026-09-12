import 'package:drift/drift.dart';
import 'package:kairos_core/kairos_core.dart';

import 'kairos_database.dart';

/// An [AgendaStore] backed by the SQLite [KairosDatabase].
///
/// Keeps each item's and list's sync bookkeeping ([SyncColumns]) as they
/// change: every real change raises the version and stamps the time from
/// [clock], and deleting leaves a hidden tombstone. Deleted rows never
/// appear in anything this store returns.
final class DriftAgendaStore implements AgendaStore {
  DriftAgendaStore(this._db, {this._clock = systemSyncClock});

  final KairosDatabase _db;
  final SyncClock _clock;

  static int _dayKey(DateTime day) =>
      day.year * 10000 + day.month * 100 + day.day;

  static DateTime? _dayFromKey(int? key) =>
      key == null ? null : DateTime(key ~/ 10000, key ~/ 100 % 100, key % 100);

  static AgendaItem _fromRow(AgendaRow row) => AgendaItem(
    id: row.id,
    title: row.title,
    date: _dayFromKey(row.day),
    minuteOfDay: row.minuteOfDay,
    notes: row.notes,
    completed: row.completed,
    repeat: row.repeat,
    alarm: row.alarm,
    location: row.location,
    locationPoint: row.latitude == null || row.longitude == null
        ? null
        : GeoPoint(row.latitude!, row.longitude!),
    photoPath: row.photoPath,
    listId: row.listId,
    position: row.position,
  );

  /// The item's own fields (not its id or sync bookkeeping).
  static AgendaItemsCompanion _fields(AgendaItem item) => AgendaItemsCompanion(
    title: Value(item.title),
    day: Value(item.date == null ? null : _dayKey(item.date!)),
    minuteOfDay: Value(item.minuteOfDay),
    notes: Value(item.notes),
    completed: Value(item.completed),
    repeat: Value(item.repeat),
    alarm: Value(item.alarm),
    location: Value(item.location),
    latitude: Value(item.locationPoint?.latitude),
    longitude: Value(item.locationPoint?.longitude),
    photoPath: Value(item.photoPath),
    listId: Value(item.listId),
    position: Value(item.position),
  );

  SimpleSelectStatement<$AgendaItemsTable, AgendaRow> get _liveItems =>
      _db.select(_db.agendaItems)..where((row) => row.deleted.equals(false));

  /// Writes [fields] to the item row [row] as one more version.
  Future<void> _bump(AgendaRow row, AgendaItemsCompanion fields) =>
      (_db.update(_db.agendaItems)..where((r) => r.id.equals(row.id))).write(
        fields.copyWith(
          version: Value(row.version + 1),
          updatedAt: Value(_clock()),
        ),
      );

  Future<AgendaRow?> _row(int id) => (_db.select(
    _db.agendaItems,
  )..where((row) => row.id.equals(id))).getSingleOrNull();

  @override
  Stream<List<AgendaItem>> watchDay(
    DateTime day, {
    bool includeUndated = false,
  }) =>
      (_liveItems..where((row) {
            final onDay = row.day.equals(_dayKey(day));
            return includeUndated ? onDay | row.day.isNull() : onDay;
          }))
          .watch()
          .map((rows) => [for (final row in rows) _fromRow(row)]);

  @override
  Stream<List<AgendaItem>> watchAll() =>
      _liveItems.watch().map((rows) => [for (final row in rows) _fromRow(row)]);

  @override
  Future<List<AgendaItem>> withAlarms() async {
    final rows =
        await (_liveItems..where(
              (row) => row.alarm.equals(true) & row.completed.equals(false),
            ))
            .get();
    return [for (final row in rows) _fromRow(row)];
  }

  @override
  Future<AgendaItem?> get(int id) async {
    final row = await (_liveItems..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _fromRow(row);
  }

  @override
  Future<AgendaItem> save(AgendaItem item) async {
    if (item.id == null) {
      final id = await _db
          .into(_db.agendaItems)
          .insert(_fields(item).copyWith(updatedAt: Value(_clock())));
      return item.copyWith(id: id);
    }
    await _db.transaction(() async {
      final row = await _row(item.id!);
      // Only a real change makes a new version.
      if (row != null && _fromRow(row) != item) {
        await _bump(row, _fields(item));
      }
    });
    return item;
  }

  @override
  Future<void> delete(int id) => _db.transaction(() async {
    final row = await _row(id);
    if (row == null || row.deleted) return;
    await _bump(row, const AgendaItemsCompanion(deleted: Value(true)));
  });

  @override
  Future<bool> isPhotoInUse(String path) async {
    final count = _db.agendaItems.id.count();
    final query = _db.selectOnly(_db.agendaItems)
      ..addColumns([count])
      ..where(
        _db.agendaItems.photoPath.equals(path) &
            _db.agendaItems.deleted.equals(false),
      );
    return (await query.map((row) => row.read(count)).getSingle())! > 0;
  }

  @override
  Future<void> setPositions(List<int> ids) => _db.transaction(() async {
    for (final (position, id) in ids.indexed) {
      final row = await _row(id);
      if (row == null || row.position == position) continue;
      await _bump(row, AgendaItemsCompanion(position: Value(position)));
    }
  });

  static AgendaList _listFromRow(AgendaListRow row) =>
      AgendaList(id: row.id, name: row.name, colorIndex: row.colorIndex);

  Future<AgendaListRow?> _listRow(int id) => (_db.select(
    _db.agendaLists,
  )..where((row) => row.id.equals(id))).getSingleOrNull();

  Future<void> _bumpList(AgendaListRow row, AgendaListsCompanion fields) =>
      (_db.update(_db.agendaLists)..where((r) => r.id.equals(row.id))).write(
        fields.copyWith(
          version: Value(row.version + 1),
          updatedAt: Value(_clock()),
        ),
      );

  @override
  Stream<List<AgendaList>> watchLists() =>
      (_db.select(_db.agendaLists)
            ..where((row) => row.deleted.equals(false))
            ..orderBy([(row) => OrderingTerm.asc(row.id)]))
          .watch()
          .map((rows) => [for (final row in rows) _listFromRow(row)]);

  @override
  Future<AgendaList> saveList(AgendaList list) async {
    final fields = AgendaListsCompanion(
      name: Value(list.name),
      colorIndex: Value(list.colorIndex),
    );
    if (list.id == null) {
      final id = await _db
          .into(_db.agendaLists)
          .insert(fields.copyWith(updatedAt: Value(_clock())));
      return AgendaList(id: id, name: list.name, colorIndex: list.colorIndex);
    }
    await _db.transaction(() async {
      final row = await _listRow(list.id!);
      if (row != null && _listFromRow(row) != list) {
        await _bumpList(row, fields);
      }
    });
    return list;
  }

  @override
  Future<void> deleteList(int id) => _db.transaction(() async {
    // Its items leave it, each as a new version.
    final items = await (_db.select(
      _db.agendaItems,
    )..where((row) => row.listId.equals(id))).get();
    for (final row in items) {
      await _bump(row, const AgendaItemsCompanion(listId: Value(null)));
    }
    final row = await _listRow(id);
    if (row == null || row.deleted) return;
    await _bumpList(row, const AgendaListsCompanion(deleted: Value(true)));
  });
}
