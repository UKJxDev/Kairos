import 'package:drift/drift.dart';
import 'package:kairos_core/kairos_core.dart';

import 'kairos_database.dart';

/// The sync side of the [KairosDatabase]: reads everything that syncs as a
/// [SyncSnapshot], takes in other devices' changes, and keeps this device's
/// sync settings.
///
/// Records travel with their sync bookkeeping as is: taking one in sets its
/// version and time to the incoming copy's, not a new edit's.
///
/// Media (photos, canvas images) is stored by full path, which differs from
/// device to device. With [mediaRoot] (the app's documents folder), paths
/// inside it travel as portable references relative to it (e.g.
/// `agenda_photos/123.jpg`) and are made full again on the way in.
final class DriftSyncSource implements SyncSource {
  DriftSyncSource(this._db, {this.mediaRoot});

  final KairosDatabase _db;
  final String? mediaRoot;

  /// [path] as a portable reference, when it's inside [mediaRoot].
  String? _portable(String? path) {
    final root = mediaRoot;
    if (path == null || root == null || !path.startsWith('$root/')) {
      return path;
    }
    return path.substring(root.length + 1);
  }

  /// The full path on this device for [ref]; none for a reference that
  /// would reach outside [mediaRoot] (files there can be deleted by path).
  String? _local(String? ref) {
    final root = mediaRoot;
    if (ref == null || root == null || ref.startsWith('/')) return ref;
    if (ref.split('/').any((part) => part == '..' || part.isEmpty)) {
      return null;
    }
    return '$root/$ref';
  }

  NoteCopy _withImages(NoteCopy note, String? Function(String?) map) =>
      note.canvas.elements.every((e) => e.imagePath == null)
      ? note
      : NoteCopy(
          CanvasState([
            for (final element in note.canvas.elements)
              element.imagePath == null
                  ? element
                  : element.copyWith(imagePath: map(element.imagePath)),
          ]),
          note.meta,
        );

  /// The profile's uid in snapshots (there is only one).
  static const profileUid = 'profile';

  // ---- Settings ----------------------------------------------------------

  Future<SyncSettingsRow> _settings() async {
    final row = await _db.select(_db.syncSettings).getSingleOrNull();
    if (row != null) return row;
    await _db
        .into(_db.syncSettings)
        .insert(
          SyncSettingsCompanion.insert(
            id: const Value(1),
            deviceId: newSyncId(),
          ),
          mode: InsertMode.insertOrIgnore,
        );
    return _db.select(_db.syncSettings).getSingle();
  }

  /// This device's id in the shared storage: made once, then kept.
  Future<String> deviceId() async => (await _settings()).deviceId;

  /// Whether the user turned sync on.
  Future<bool> enabled() async => (await _settings()).enabled;

  Future<void> setEnabled(bool enabled) async {
    await _settings();
    await _db
        .update(_db.syncSettings)
        .write(SyncSettingsCompanion(enabled: Value(enabled)));
  }

  /// When sync last finished, if ever.
  Future<DateTime?> lastSyncedAt() async {
    final ms = (await _settings()).lastSyncedAt;
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> setLastSyncedAt(DateTime time) async {
    await _settings();
    await _db
        .update(_db.syncSettings)
        .write(
          SyncSettingsCompanion(
            lastSyncedAt: Value(time.millisecondsSinceEpoch),
          ),
        );
  }

  /// Makes this device's profile older than any synced one, so on its
  /// first sync a profile from the user's other devices wins over the one
  /// made while setting this device up. With none elsewhere, it still
  /// syncs as is; edits after this are newer as usual.
  Future<void> yieldProfile() => _db
      .update(_db.profiles)
      .write(const ProfilesCompanion(updatedAt: Value(0)));

  /// Fires whenever anything that syncs changes (not the sync settings).
  Stream<void> watchChanges() => _db.tableUpdates(
    TableUpdateQuery.onAllTables([
      _db.agendaItems,
      _db.agendaLists,
      _db.savedPlaces,
      _db.dailyNotes,
      _db.profiles,
    ]),
  );

  // ---- Snapshot ------------------------------------------------------------

  @override
  Future<SyncSnapshot> snapshot() => _db.transaction(() async {
    final lists = await _db.select(_db.agendaLists).get();
    final listUids = {for (final row in lists) row.id: row.uid};
    final items = await _db.select(_db.agendaItems).get();
    final places = await _db.select(_db.savedPlaces).get();
    final profile = await _db.select(_db.profiles).getSingleOrNull();
    return SyncSnapshot(
      items: {
        for (final row in items)
          row.uid: SyncRecord(
            uid: row.uid,
            version: row.version,
            updatedAt: row.updatedAt,
            deleted: row.deleted,
            data: _itemData(row, listUids),
          ),
      },
      lists: {
        for (final row in lists)
          row.uid: SyncRecord(
            uid: row.uid,
            version: row.version,
            updatedAt: row.updatedAt,
            deleted: row.deleted,
            data: {'name': row.name, 'colorIndex': row.colorIndex},
          ),
      },
      places: {
        for (final row in places)
          row.uid: SyncRecord(
            uid: row.uid,
            version: row.version,
            updatedAt: row.updatedAt,
            deleted: row.deleted,
            data: {
              'label': row.label,
              'address': row.address,
              'latitude': row.latitude,
              'longitude': row.longitude,
            },
          ),
      },
      profile: profile == null ? null : _profileRecord(profile),
      notes: {
        for (final row in await _db.select(_db.dailyNotes).get())
          row.day: _withImages(await _stampedNote(row), _portable),
      },
    );
  });

  Map<String, Object?> _itemData(AgendaRow row, Map<int, String> listUids) => {
    'title': row.title,
    'day': row.day,
    'minuteOfDay': row.minuteOfDay,
    'notes': row.notes,
    'completed': row.completed,
    'repeat': row.repeat.name,
    'alarm': row.alarm,
    'location': row.location,
    'latitude': row.latitude,
    'longitude': row.longitude,
    'photoPath': _portable(row.photoPath),
    'list': row.listId == null ? null : listUids[row.listId],
    'position': row.position,
  };

  SyncRecord _profileRecord(ProfileRow row) => SyncRecord(
    uid: profileUid,
    version: row.version,
    updatedAt: row.updatedAt,
    data: {
      'firstName': row.firstName,
      'lastName': row.lastName,
      'photoPath': _portable(row.photoPath),
      'avatar': row.avatar,
      'avatarColor': row.avatarColor,
      'use24HourTime': row.use24HourTime,
    },
  );

  /// The note in [row], giving any element without sync bookkeeping (drawn
  /// before sync existed) a stamp, stored so its key stays the same.
  Future<NoteCopy> _stampedNote(DailyNoteRow row) async {
    final canvas = CanvasState.fromJson(row.canvas);
    final meta = NoteSyncMeta.fromJson(row.sync);
    if (canvas.elements.every((e) => meta.stamps.containsKey(e.id))) {
      return NoteCopy(canvas, meta);
    }
    final stamped = NoteSyncMeta(
      stamps: {
        for (final (order, element) in canvas.elements.indexed)
          element.id:
              meta.stamps[element.id] ??
              ElementStamp(
                key: newSyncId(),
                version: 1,
                updatedAt: 0,
                order: order,
              ),
      },
      tombstones: meta.tombstones,
    );
    await (_db.update(_db.dailyNotes)..where((r) => r.day.equals(row.day)))
        .write(DailyNotesCompanion(sync: Value(stamped.toJson())));
    return NoteCopy(canvas, stamped);
  }

  // ---- Apply -------------------------------------------------------------

  @override
  Future<AppliedSync> apply(SyncChanges changes) => _db.transaction(() async {
    // Lists first, so items can find theirs.
    for (final record in changes.lists) {
      await _applyList(record);
    }
    for (final record in changes.places) {
      await _applyPlace(record);
    }
    final itemIds = <int>{};
    for (final record in changes.items) {
      final id = await _applyItem(record);
      if (id != null) itemIds.add(id);
    }
    final profile =
        changes.profile != null && await _applyProfile(changes.profile!);
    final days = <int>{};
    for (final MapEntry(key: day, value: note) in changes.notes.entries) {
      if (await _applyNote(day, note)) days.add(day);
    }
    return AppliedSync(itemIds: itemIds, days: days, profile: profile);
  });

  static SyncRecord _stamp(
    String uid,
    int version,
    int updatedAt,
    bool deleted,
    Map<String, Object?> data,
  ) => SyncRecord(
    uid: uid,
    version: version,
    updatedAt: updatedAt,
    deleted: deleted,
    data: data,
  );

  Future<void> _applyList(SyncRecord record) async {
    final row = await (_db.select(
      _db.agendaLists,
    )..where((r) => r.uid.equals(record.uid))).getSingleOrNull();
    final data = {'name': row?.name, 'colorIndex': row?.colorIndex};
    if (row != null &&
        !record.beats(
          _stamp(row.uid, row.version, row.updatedAt, row.deleted, data),
        )) {
      return;
    }
    final fields = AgendaListsCompanion(
      uid: Value(record.uid),
      name: Value(record.data['name'] as String? ?? ''),
      colorIndex: Value(record.data['colorIndex'] as int? ?? 0),
      version: Value(record.version),
      updatedAt: Value(record.updatedAt),
      deleted: Value(record.deleted),
    );
    if (row == null) {
      await _db.into(_db.agendaLists).insert(fields);
    } else {
      await (_db.update(
        _db.agendaLists,
      )..where((r) => r.id.equals(row.id))).write(fields);
    }
  }

  Future<void> _applyPlace(SyncRecord record) async {
    final row = await (_db.select(
      _db.savedPlaces,
    )..where((r) => r.uid.equals(record.uid))).getSingleOrNull();
    if (row != null &&
        !record.beats(
          _stamp(row.uid, row.version, row.updatedAt, row.deleted, {
            'label': row.label,
            'address': row.address,
            'latitude': row.latitude,
            'longitude': row.longitude,
          }),
        )) {
      return;
    }
    final fields = SavedPlacesCompanion(
      uid: Value(record.uid),
      label: Value(record.data['label'] as String? ?? ''),
      address: Value(record.data['address'] as String? ?? ''),
      latitude: Value((record.data['latitude'] as num? ?? 0).toDouble()),
      longitude: Value((record.data['longitude'] as num? ?? 0).toDouble()),
      version: Value(record.version),
      updatedAt: Value(record.updatedAt),
      deleted: Value(record.deleted),
    );
    if (row == null) {
      await _db.into(_db.savedPlaces).insert(fields);
    } else {
      await (_db.update(
        _db.savedPlaces,
      )..where((r) => r.id.equals(row.id))).write(fields);
    }
  }

  /// Applies [record]; returns the item's local id when it changed.
  Future<int?> _applyItem(SyncRecord record) async {
    final row = await (_db.select(
      _db.agendaItems,
    )..where((r) => r.uid.equals(record.uid))).getSingleOrNull();
    if (row != null) {
      final lists = await _db.select(_db.agendaLists).get();
      final current = _stamp(
        row.uid,
        row.version,
        row.updatedAt,
        row.deleted,
        _itemData(row, {for (final l in lists) l.id: l.uid}),
      );
      if (!record.beats(current)) return null;
    }
    final data = record.data;
    final listUid = data['list'] as String?;
    final list = listUid == null
        ? null
        : await (_db.select(
            _db.agendaLists,
          )..where((r) => r.uid.equals(listUid))).getSingleOrNull();
    final fields = AgendaItemsCompanion(
      uid: Value(record.uid),
      title: Value(data['title'] as String? ?? ''),
      day: Value(data['day'] as int?),
      minuteOfDay: Value(data['minuteOfDay'] as int?),
      notes: Value(data['notes'] as String? ?? ''),
      completed: Value(data['completed'] as bool? ?? false),
      repeat: Value(
        RepeatRule.values.asNameMap()[data['repeat']] ?? RepeatRule.never,
      ),
      alarm: Value(data['alarm'] as bool? ?? false),
      location: Value(data['location'] as String?),
      latitude: Value((data['latitude'] as num?)?.toDouble()),
      longitude: Value((data['longitude'] as num?)?.toDouble()),
      photoPath: Value(_local(data['photoPath'] as String?)),
      listId: Value(list == null || list.deleted ? null : list.id),
      position: Value(data['position'] as int?),
      version: Value(record.version),
      updatedAt: Value(record.updatedAt),
      deleted: Value(record.deleted),
    );
    if (row == null) {
      return _db.into(_db.agendaItems).insert(fields);
    }
    await (_db.update(
      _db.agendaItems,
    )..where((r) => r.id.equals(row.id))).write(fields);
    return row.id;
  }

  Future<bool> _applyProfile(SyncRecord record) async {
    final row = await _db.select(_db.profiles).getSingleOrNull();
    if (row != null && !record.beats(_profileRecord(row))) return false;
    final data = record.data;
    final fields = ProfilesCompanion(
      firstName: Value(data['firstName'] as String? ?? ''),
      lastName: Value(data['lastName'] as String? ?? ''),
      photoPath: Value(_local(data['photoPath'] as String?)),
      avatar: Value(data['avatar'] as String?),
      avatarColor: Value(data['avatarColor'] as int? ?? 0),
      use24HourTime: Value(data['use24HourTime'] as bool?),
      version: Value(record.version),
      updatedAt: Value(record.updatedAt),
    );
    if (row == null) {
      await _db.into(_db.profiles).insert(fields.copyWith(id: const Value(1)));
    } else {
      await _db.update(_db.profiles).write(fields);
    }
    return true;
  }

  /// Merges [incoming] into the day's stored note; whether it changed.
  Future<bool> _applyNote(int day, NoteCopy incoming) async {
    final row = await (_db.select(
      _db.dailyNotes,
    )..where((r) => r.day.equals(day))).getSingleOrNull();
    // Merged as portable references, stored as full paths.
    final current = row == null
        ? NoteCopy.empty
        : _withImages(await _stampedNote(row), _portable);
    final merged = mergeNotes(current, incoming);
    if (merged.sameAs(current)) return false;
    final stored = _withImages(merged, _local);
    await _db
        .into(_db.dailyNotes)
        .insertOnConflictUpdate(
          DailyNotesCompanion.insert(
            day: Value(day),
            canvas: stored.canvas.toJson(),
            sync: Value(stored.meta.toJson()),
          ),
        );
    return true;
  }
}
