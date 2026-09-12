import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:kairos_core/kairos_core.dart';

import 'sync_ids.dart';

export 'sync_ids.dart' show newSyncId, SyncClock, systemSyncClock;

part 'kairos_database.g.dart';

/// The bookkeeping sync needs on every record that syncs: an id that is the
/// same on every device, a version that goes up by one with each change,
/// when that change was made (milliseconds since the epoch, UTC), and
/// whether the record was deleted (deleted records stay, hidden, so other
/// devices learn of the deletion).
mixin SyncColumns on Table {
  TextColumn get uid => text().unique().clientDefault(newSyncId)();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get updatedAt => integer().withDefault(const Constant(0))();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
}

/// Agenda items, one row each.
@DataClassName('AgendaRow')
class AgendaItems extends Table with SyncColumns {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();

  /// The due day as a YYYYMMDD number, so the day never shifts with time
  /// zones or daylight saving; null for an undated item.
  IntColumn get day => integer().nullable()();
  IntColumn get minuteOfDay => integer().nullable()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  BoolColumn get completed => boolean().withDefault(const Constant(false))();
  TextColumn get repeat => textEnum<RepeatRule>()();
  BoolColumn get alarm => boolean().withDefault(const Constant(false))();
  TextColumn get location => text().nullable()();

  /// Where [location] is on the map, when it was chosen there.
  RealColumn get latitude => real().nullable()();
  RealColumn get longitude => real().nullable()();
  TextColumn get photoPath => text().nullable()();

  /// The named list the item is in, if any.
  IntColumn get listId => integer().nullable()();

  /// Where the user dragged an untimed item among the day's others.
  IntColumn get position => integer().nullable()();
}

/// Named lists of agenda items ("Groceries", "Work").
@DataClassName('AgendaListRow')
class AgendaLists extends Table with SyncColumns {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  IntColumn get colorIndex => integer().withDefault(const Constant(0))();
}

/// Places saved under a name ("Home", "Office") to pick again.
@DataClassName('SavedPlaceRow')
class SavedPlaces extends Table with SyncColumns {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get label => text()();
  TextColumn get address => text()();
  RealColumn get latitude => real()();
  RealColumn get longitude => real()();
}

/// Each day's Daily Note canvas, as JSON.
@DataClassName('DailyNoteRow')
class DailyNotes extends Table {
  /// The day as a YYYYMMDD number, like [AgendaItems.day].
  IntColumn get day => integer()();
  TextColumn get canvas => text()();

  /// Sync bookkeeping for the canvas's elements, as JSON (see
  /// [NoteSyncMeta]).
  TextColumn get sync => text().withDefault(const Constant('{}'))();

  @override
  Set<Column> get primaryKey => {day};
}

/// The one profile (a single row, id 1).
@DataClassName('ProfileRow')
class Profiles extends Table {
  IntColumn get id => integer()();
  TextColumn get firstName => text().withDefault(const Constant(''))();
  TextColumn get lastName => text().withDefault(const Constant(''))();
  TextColumn get email => text().nullable()();
  TextColumn get photoPath => text().nullable()();
  IntColumn get avatarColor => integer().withDefault(const Constant(0))();
  TextColumn get avatar => text().nullable()();

  /// Null follows the phone's setting.
  BoolColumn get use24HourTime => boolean().nullable()();
  BoolColumn get onboarded => boolean().withDefault(const Constant(false))();

  /// Sync bookkeeping for the parts of the profile that sync (name,
  /// picture, time format): see [SyncColumns].
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get updatedAt => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

/// This device's sync settings (a single row, id 1).
@DataClassName('SyncSettingsRow')
class SyncSettings extends Table {
  IntColumn get id => integer()();

  /// Names this device's file in the shared storage. Made once, kept.
  TextColumn get deviceId => text()();

  /// Whether the user turned sync on.
  BoolColumn get enabled => boolean().withDefault(const Constant(false))();

  /// When sync last finished, in milliseconds since the epoch.
  IntColumn get lastSyncedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Kairos's local SQLite database.
@DriftDatabase(
  tables: [
    AgendaItems,
    SavedPlaces,
    AgendaLists,
    DailyNotes,
    Profiles,
    SyncSettings,
  ],
)
class KairosDatabase extends _$KairosDatabase {
  KairosDatabase(super.executor);

  /// Opens the database file in the app's private storage.
  KairosDatabase.open() : super(driftDatabase(name: 'kairos'));

  /// 1: first agenda table. 2: `day` became nullable (undated items).
  /// 3: map coordinates for an item's location, and saved places.
  /// 4: named lists, and the dragged order of untimed items.
  /// 5: Daily Note canvases. 6: the profile. 7: drawn avatars and the
  /// time format. 8: sync bookkeeping (see [SyncColumns]). 9: sync
  /// settings.
  @override
  int get schemaVersion => 9;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      // A random id for each existing row, made inside SQLite.
      const randomId = CustomExpression<String>('lower(hex(randomblob(16)))');
      List<GeneratedColumn> syncColumns(TableInfo table) => [
        for (final name in ['uid', 'version', 'updated_at', 'deleted'])
          table.columnsByName[name]!,
      ];
      final v3Columns = [agendaItems.latitude, agendaItems.longitude];
      final v4Columns = [agendaItems.listId, agendaItems.position];
      if (from < 2) {
        // SQLite can't relax NOT NULL in place: rebuild the table with the
        // current definition, copying every row across.
        await m.alterTable(
          TableMigration(
            agendaItems,
            columnTransformer: {agendaItems.uid: randomId},
            newColumns: [
              ...v3Columns,
              ...v4Columns,
              ...syncColumns(agendaItems),
            ],
          ),
        );
      } else {
        for (final column in [
          if (from < 3) ...v3Columns,
          if (from < 4) ...v4Columns,
        ]) {
          await m.addColumn(agendaItems, column);
        }
      }
      if (from < 3) await m.createTable(savedPlaces);
      if (from < 4) await m.createTable(agendaLists);
      if (from < 5) await m.createTable(dailyNotes);
      if (from < 6) {
        await m.createTable(profiles);
      } else {
        if (from < 7) {
          await m.addColumn(profiles, profiles.avatar);
          await m.addColumn(profiles, profiles.use24HourTime);
        }
        if (from < 8) {
          await m.addColumn(profiles, profiles.version);
          await m.addColumn(profiles, profiles.updatedAt);
        }
      }
      if (from >= 5 && from < 8) await m.addColumn(dailyNotes, dailyNotes.sync);
      if (from < 9) await m.createTable(syncSettings);
      if (from < 8) {
        // Rebuild the synced tables that existed before with the
        // bookkeeping columns, giving each existing row its own random id
        // (SQLite can't add a unique column in place). Tables created above
        // already have them.
        for (final table in <TableInfo>[
          if (from >= 2) agendaItems,
          if (from >= 3) savedPlaces,
          if (from >= 4) agendaLists,
        ]) {
          await m.alterTable(
            TableMigration(
              table,
              columnTransformer: {table.columnsByName['uid']!: randomId},
              newColumns: syncColumns(table),
            ),
          );
        }
      }
    },
  );
}
