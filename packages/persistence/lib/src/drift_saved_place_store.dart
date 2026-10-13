import 'package:drift/drift.dart';
import 'package:kairos_core/kairos_core.dart';

import 'kairos_database.dart';

/// A [SavedPlaceStore] backed by the SQLite [KairosDatabase]. Deleting a
/// place leaves a hidden tombstone for sync (see [SyncColumns]).
final class DriftSavedPlaceStore implements SavedPlaceStore {
  DriftSavedPlaceStore(this._db, {this._clock = systemSyncClock});

  final KairosDatabase _db;
  final SyncClock _clock;

  static SavedPlace _fromRow(SavedPlaceRow row) => SavedPlace(
    id: row.id,
    label: row.label,
    address: row.address,
    point: GeoPoint(row.latitude, row.longitude),
  );

  @override
  Stream<List<SavedPlace>> watchAll() =>
      (_db.select(_db.savedPlaces)
            ..where((row) => row.deleted.equals(false))
            ..orderBy([(row) => OrderingTerm.asc(row.id)]))
          .watch()
          .map((rows) => [for (final row in rows) _fromRow(row)]);

  @override
  Future<SavedPlace> add(SavedPlace place) async {
    final id = await _db
        .into(_db.savedPlaces)
        .insert(
          SavedPlacesCompanion.insert(
            label: place.label,
            address: place.address,
            latitude: place.point.latitude,
            longitude: place.point.longitude,
            updatedAt: Value(_clock()),
          ),
        );
    return SavedPlace(
      id: id,
      label: place.label,
      address: place.address,
      point: place.point,
    );
  }

  @override
  Future<void> delete(int id) => _db.transaction(() async {
    final row = await (_db.select(
      _db.savedPlaces,
    )..where((row) => row.id.equals(id))).getSingleOrNull();
    if (row == null || row.deleted) return;
    await (_db.update(_db.savedPlaces)..where((r) => r.id.equals(id))).write(
      SavedPlacesCompanion(
        deleted: const Value(true),
        version: Value(row.version + 1),
        updatedAt: Value(_clock()),
      ),
    );
  });
}
