import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_persistence/kairos_persistence.dart';
import 'package:kairos_persistence/src/kairos_database.dart';

/// The version-7 tables, exactly as read from a phone's database.
const _v7Schema = [
  'CREATE TABLE "agenda_items" ("id" INTEGER NOT NULL PRIMARY KEY '
      'AUTOINCREMENT, "title" TEXT NOT NULL, "day" INTEGER NULL, '
      '"minute_of_day" INTEGER NULL, "notes" TEXT NOT NULL DEFAULT \'\', '
      '"completed" INTEGER NOT NULL DEFAULT 0 CHECK ("completed" IN (0, 1)), '
      '"repeat" TEXT NOT NULL, "alarm" INTEGER NOT NULL DEFAULT 0 CHECK '
      '("alarm" IN (0, 1)), "location" TEXT NULL, "latitude" REAL NULL, '
      '"longitude" REAL NULL, "photo_path" TEXT NULL, "list_id" INTEGER NULL, '
      '"position" INTEGER NULL);',
  'CREATE TABLE "saved_places" ("id" INTEGER NOT NULL PRIMARY KEY '
      'AUTOINCREMENT, "label" TEXT NOT NULL, "address" TEXT NOT NULL, '
      '"latitude" REAL NOT NULL, "longitude" REAL NOT NULL);',
  'CREATE TABLE "agenda_lists" ("id" INTEGER NOT NULL PRIMARY KEY '
      'AUTOINCREMENT, "name" TEXT NOT NULL, "color_index" INTEGER NOT NULL '
      'DEFAULT 0);',
  'CREATE TABLE "daily_notes" ("day" INTEGER NOT NULL, "canvas" TEXT NOT '
      'NULL, PRIMARY KEY ("day"));',
  'CREATE TABLE "profiles" ("id" INTEGER NOT NULL, "first_name" TEXT NOT '
      'NULL DEFAULT \'\', "last_name" TEXT NOT NULL DEFAULT \'\', "email" TEXT '
      'NULL, "photo_path" TEXT NULL, "avatar_color" INTEGER NOT NULL DEFAULT 0, '
      '"avatar" TEXT NULL, "use24_hour_time" INTEGER NULL CHECK '
      '("use24_hour_time" IN (0, 1)), "onboarded" INTEGER NOT NULL DEFAULT 0 '
      'CHECK ("onboarded" IN (0, 1)), PRIMARY KEY ("id"));',
];

final _hexId = RegExp(r'^[0-9a-f]{32}$');

void main() {
  final monday = DateTime(2026, 9, 14);

  test('upgrading from version 7 gives every record sync bookkeeping, '
      'keeping its data', () async {
    final upgraded = KairosDatabase(
      NativeDatabase.memory(
        setup: (raw) {
          _v7Schema.forEach(raw.execute);
          raw
            ..execute(
              "INSERT INTO agenda_items (title, day, repeat) VALUES "
              "('Dentist', 20260914, 'never'), ('Gym', NULL, 'weekly')",
            )
            ..execute("INSERT INTO agenda_lists (name) VALUES ('Work')")
            ..execute(
              "INSERT INTO saved_places (label, address, latitude, longitude) "
              "VALUES ('Home', '1 Road', 1, 2)",
            )
            ..execute(
              "INSERT INTO daily_notes (day, canvas) VALUES (20260914, "
              "'{\"version\":1,\"elements\":[{\"id\":\"el-1\",\"type\":\"ellipse\"}]}')",
            )
            ..execute(
              "INSERT INTO profiles (id, first_name, onboarded) "
              "VALUES (1, 'Ujjwal Kumar', 1)",
            )
            ..execute('PRAGMA user_version = 7');
        },
      ),
    );
    addTearDown(upgraded.close);

    final items = await upgraded.select(upgraded.agendaItems).get();
    expect([for (final row in items) row.title], ['Dentist', 'Gym']);
    final uids = {for (final row in items) row.uid};
    expect(uids, hasLength(2), reason: 'each row has its own id');
    for (final row in items) {
      expect(row.uid, matches(_hexId));
      expect(row.version, 1);
      expect(row.deleted, isFalse);
    }
    final list = await upgraded.select(upgraded.agendaLists).getSingle();
    expect(list.name, 'Work');
    expect(list.uid, matches(_hexId));
    final place = await upgraded.select(upgraded.savedPlaces).getSingle();
    expect(place.label, 'Home');
    expect(place.uid, matches(_hexId));

    // The app still reads it all as before.
    expect(await DriftAgendaStore(upgraded).watchAll().first, hasLength(2));
    expect(
      (await DriftDailyNoteStore(upgraded).load(monday)).elements.single.id,
      'el-1',
    );
    final profile = await DriftProfileStore(upgraded).load();
    expect(profile.firstName, 'Ujjwal Kumar');
    expect(profile.onboarded, isTrue);
  });

  late KairosDatabase db;
  var now = 1000;
  int clock() => now;

  setUp(() {
    db = KairosDatabase(NativeDatabase.memory());
    now = 1000;
  });
  tearDown(() => db.close());

  Future<AgendaRow> itemRow(int id) => (db.select(
    db.agendaItems,
  )..where((row) => row.id.equals(id))).getSingle();

  group('Agenda items', () {
    test('a new item gets an id, version 1, and the time', () async {
      final store = DriftAgendaStore(db, clock: clock);
      final saved = await store.save(AgendaItem(title: 'A', date: monday));
      final row = await itemRow(saved.id!);
      expect(row.uid, matches(_hexId));
      expect(row.version, 1);
      expect(row.updatedAt, 1000);
    });

    test(
      'a change makes a new version; saving it unchanged does not',
      () async {
        final store = DriftAgendaStore(db, clock: clock);
        final saved = await store.save(AgendaItem(title: 'A', date: monday));
        final uid = (await itemRow(saved.id!)).uid;

        now = 2000;
        await store.save(saved.copyWith(title: 'B'));
        var row = await itemRow(saved.id!);
        expect((row.version, row.updatedAt, row.uid), (2, 2000, uid));

        now = 3000;
        await store.save(saved.copyWith(title: 'B'));
        row = await itemRow(saved.id!);
        expect((row.version, row.updatedAt), (2, 2000));
      },
    );

    test('deleting leaves a hidden tombstone, one version on', () async {
      final store = DriftAgendaStore(db, clock: clock);
      final saved = await store.save(
        AgendaItem(title: 'A', date: monday, photoPath: '/p.jpg'),
      );
      now = 5000;
      await store.delete(saved.id!);

      final row = await itemRow(saved.id!);
      expect((row.deleted, row.version, row.updatedAt), (true, 2, 5000));
      expect(await store.get(saved.id!), isNull);
      expect(await store.watchAll().first, isEmpty);
      expect(await store.watchDay(monday).first, isEmpty);
      expect(await store.isPhotoInUse('/p.jpg'), isFalse);

      // Deleting again changes nothing.
      now = 6000;
      await store.delete(saved.id!);
      expect((await itemRow(saved.id!)).version, 2);
    });

    test('reordering raises only the items that moved', () async {
      final store = DriftAgendaStore(db, clock: clock);
      final a = await store.save(AgendaItem(title: 'A', date: monday));
      final b = await store.save(AgendaItem(title: 'B', date: monday));
      await store.setPositions([a.id!, b.id!]);
      expect((await itemRow(a.id!)).version, 2);

      now = 2000;
      await store.setPositions([a.id!, b.id!]);
      expect((await itemRow(a.id!)).version, 2, reason: 'unchanged');
      await store.setPositions([b.id!, a.id!]);
      expect((await itemRow(a.id!)).version, 3);
      expect((await itemRow(b.id!)).updatedAt, 2000);
    });

    test(
      'a deleted list leaves a tombstone, and its items a new version',
      () async {
        final store = DriftAgendaStore(db, clock: clock);
        final list = await store.saveList(const AgendaList(name: 'Work'));
        final item = await store.save(
          AgendaItem(title: 'A', date: monday, listId: list.id),
        );
        now = 4000;
        await store.deleteList(list.id!);

        expect(await store.watchLists().first, isEmpty);
        final listRow = await db.select(db.agendaLists).getSingle();
        expect((listRow.deleted, listRow.version), (true, 2));
        final row = await itemRow(item.id!);
        expect((row.listId, row.version, row.updatedAt), (null, 2, 4000));
      },
    );

    test('renaming a list makes a new version', () async {
      final store = DriftAgendaStore(db, clock: clock);
      final list = await store.saveList(const AgendaList(name: 'Work'));
      now = 2000;
      await store.saveList(list.copyWith(name: 'Office'));
      final row = await db.select(db.agendaLists).getSingle();
      expect((row.name, row.version, row.updatedAt), ('Office', 2, 2000));
    });
  });

  test('a deleted saved place leaves a hidden tombstone', () async {
    final places = DriftSavedPlaceStore(db, clock: clock);
    final home = await places.add(
      const SavedPlace(label: 'Home', address: '1 Road', point: GeoPoint(1, 2)),
    );
    now = 3000;
    await places.delete(home.id!);
    expect(await places.watchAll().first, isEmpty);
    final row = await db.select(db.savedPlaces).getSingle();
    expect((row.deleted, row.version, row.updatedAt), (true, 2, 3000));
  });

  group('Daily Notes', () {
    const circle = CanvasElement(
      id: 'el-1',
      type: ElementType.ellipse,
      x: 0,
      y: 0,
    );
    const box = CanvasElement(
      id: 'el-2',
      type: ElementType.rectangle,
      x: 5,
      y: 5,
    );

    test('each save stamps the elements that changed', () async {
      final notes = DriftDailyNoteStore(db, clock: clock);
      await notes.save(monday, CanvasState([circle]));
      final first = (await notes.syncMeta(monday)).stamps['el-1']!;
      expect((first.version, first.updatedAt, first.order), (1, 1000, 0));
      expect(first.key, matches(_hexId));

      now = 2000;
      await notes.save(monday, CanvasState([circle.copyWith(x: 9), box]));
      final meta = await notes.syncMeta(monday);
      expect(meta.stamps['el-1']!.version, 2);
      expect(meta.stamps['el-1']!.key, first.key);
      expect(meta.stamps['el-2']!.version, 1);
    });

    test(
      'clearing a canvas keeps its tombstones, and the note reads blank',
      () async {
        final notes = DriftDailyNoteStore(db, clock: clock);
        await notes.save(monday, CanvasState([circle]));
        final key = (await notes.syncMeta(monday)).stamps['el-1']!.key;

        now = 3000;
        await notes.save(monday, CanvasState.empty);
        expect((await notes.load(monday)).isBlank, isTrue);
        final tombstone = (await notes.syncMeta(monday)).tombstones.single;
        expect(
          (tombstone.key, tombstone.version, tombstone.updatedAt),
          (key, 2, 3000),
        );
      },
    );

    test('a save based on an older canvas keeps what was stored since, and '
        'stamps only its own edits', () async {
      final notes = DriftDailyNoteStore(db, clock: clock);
      await notes.save(monday, CanvasState([circle]));
      // Stored elsewhere (e.g. by sync) after the editor loaded [circle].
      await notes.save(monday, CanvasState([circle, box]));
      final boxStamp = (await notes.syncMeta(monday)).stamps['el-2']!;

      now = 5000;
      final stored = await notes.save(
        monday,
        CanvasState([circle.copyWith(x: 3)]),
        base: CanvasState([circle]),
      );
      expect(stored.elements.map((e) => e.id), ['el-1', 'el-2']);
      expect(await notes.load(monday), stored);
      final meta = await notes.syncMeta(monday);
      expect(meta.stamps['el-1']!.updatedAt, 5000);
      expect(meta.stamps['el-2'], boxStamp);
    });

    test('watch reports the stored canvas as it changes', () async {
      final notes = DriftDailyNoteStore(db);
      final seen = <int>[];
      final subscription = notes
          .watch(monday)
          .listen((canvas) => seen.add(canvas.elements.length));
      addTearDown(subscription.cancel);
      await pumpEventQueue();
      await notes.save(monday, CanvasState([circle]));
      await pumpEventQueue();
      await notes.save(monday, CanvasState([circle, box]));
      await pumpEventQueue();
      expect(seen, [0, 1, 2]);
    });

    test(
      'saving a blank canvas for a day never drawn on stores nothing',
      () async {
        await DriftDailyNoteStore(db).save(monday, CanvasState.empty);
        expect(await db.select(db.dailyNotes).get(), isEmpty);
      },
    );
  });

  test('the profile versions only the parts that sync', () async {
    final profiles = DriftProfileStore(db, clock: clock);
    const me = Profile(firstName: 'Ujjwal', onboarded: true);
    await profiles.save(me);
    Future<(int, int)> stamp() async {
      final row = await db.select(db.profiles).getSingle();
      return (row.version, row.updatedAt);
    }

    expect(await stamp(), (1, 1000));
    now = 2000;
    await profiles.save(me.copyWith(email: 'u@gmail.com'));
    expect(await stamp(), (1, 1000), reason: 'the account does not sync');
    await profiles.save(me.copyWith(lastName: 'Jha'));
    expect(await stamp(), (2, 2000));
  });
}
