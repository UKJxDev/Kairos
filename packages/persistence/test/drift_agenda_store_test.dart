import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_persistence/kairos_persistence.dart';

void main() {
  test(
    'upgrading from version 1 keeps items and allows undated ones',
    () async {
      final upgraded = KairosDatabase(
        NativeDatabase.memory(
          setup: (raw) {
            raw.execute(_v1Schema);
            raw.execute(
              "INSERT INTO agenda_items (title, day, minute_of_day, repeat, alarm) "
              "VALUES ('Go to Play', 20261005, 166, 'never', 1)",
            );
            raw.execute('PRAGMA user_version = 1');
          },
        ),
      );
      addTearDown(upgraded.close);
      final upgradedStore = DriftAgendaStore(upgraded);

      final kept =
          (await upgradedStore.watchDay(DateTime(2026, 10, 5)).first).single;
      expect(kept.title, 'Go to Play');
      expect(kept.minuteOfDay, 166);
      expect(kept.alarm, isTrue);

      final undated = await upgradedStore.save(
        const AgendaItem(title: 'later'),
      );
      expect((await upgradedStore.get(undated.id!))!.date, isNull);
    },
  );

  test('upgrading from version 2 keeps items and adds map points', () async {
    final upgraded = KairosDatabase(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute(_v2Schema);
          raw.execute(
            "INSERT INTO agenda_items (title, day, repeat, location) "
            "VALUES ('Lunch', NULL, 'never', '12 High St')",
          );
          raw.execute('PRAGMA user_version = 2');
        },
      ),
    );
    addTearDown(upgraded.close);
    final upgradedStore = DriftAgendaStore(upgraded);

    final kept =
        (await upgradedStore
                .watchDay(DateTime(2026, 10, 5), includeUndated: true)
                .first)
            .single;
    expect(kept.location, '12 High St');
    expect(kept.locationPoint, isNull);

    final pinned = await upgradedStore.save(
      kept.copyWith(locationPoint: const GeoPoint(12.5, 77.25)),
    );
    expect(
      (await upgradedStore.get(pinned.id!))!.locationPoint,
      const GeoPoint(12.5, 77.25),
    );
    final places = DriftSavedPlaceStore(upgraded);
    await places.add(
      const SavedPlace(label: 'Home', address: 'a', point: GeoPoint(1, 2)),
    );
    expect((await places.watchAll().first).single.label, 'Home');
  });

  test(
    'upgrading from version 3 keeps items and adds lists and order',
    () async {
      final upgraded = KairosDatabase(
        NativeDatabase.memory(
          setup: (raw) {
            raw.execute(_v3Schema);
            raw.execute(_savedPlacesSchema);
            raw.execute(
              "INSERT INTO agenda_items (title, day, repeat, latitude, longitude) "
              "VALUES ('Map test', 20261005, 'never', 28.6, 77.2)",
            );
            raw.execute('PRAGMA user_version = 3');
          },
        ),
      );
      addTearDown(upgraded.close);
      final upgradedStore = DriftAgendaStore(upgraded);

      final kept = (await upgradedStore.watchAll().first).single;
      expect(kept.title, 'Map test');
      expect(kept.locationPoint, const GeoPoint(28.6, 77.2));
      expect(kept.listId, isNull);
      expect(kept.position, isNull);

      final list = await upgradedStore.saveList(const AgendaList(name: 'Work'));
      await upgradedStore.save(kept.copyWith(listId: list.id));
      expect((await upgradedStore.get(kept.id!))!.listId, list.id);
    },
  );

  test('upgrading from version 4 keeps items and adds Daily Notes', () async {
    final upgraded = KairosDatabase(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute(_v4Schema);
          raw.execute(_savedPlacesSchema);
          raw.execute(_agendaListsSchema);
          raw.execute(
            "INSERT INTO agenda_items (title, day, repeat, position) "
            "VALUES ('Map test', 20261005, 'never', 0)",
          );
          raw.execute('PRAGMA user_version = 4');
        },
      ),
    );
    addTearDown(upgraded.close);

    final kept = (await DriftAgendaStore(upgraded).watchAll().first).single;
    expect(kept.title, 'Map test');
    expect(kept.position, 0);

    final notes = DriftDailyNoteStore(upgraded);
    final day = DateTime(2026, 10, 5);
    final canvas = CanvasState([
      const CanvasElement(id: 'el-1', type: ElementType.ellipse, x: 1, y: 2),
    ]);
    await notes.save(day, canvas);
    expect(await notes.load(day), canvas);
  });

  test('upgrading from version 6 keeps the profile', () async {
    final upgraded = KairosDatabase(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute(_v4Schema);
          raw.execute(_savedPlacesSchema);
          raw.execute(_agendaListsSchema);
          raw.execute(
            'CREATE TABLE "daily_notes" ("day" INTEGER NOT NULL, '
            '"canvas" TEXT NOT NULL, PRIMARY KEY ("day"));',
          );
          raw.execute(_v6ProfilesSchema);
          raw.execute(
            "INSERT INTO profiles (id, first_name, onboarded) "
            "VALUES (1, 'Ujjwal Kumar', 1)",
          );
          raw.execute('PRAGMA user_version = 6');
        },
      ),
    );
    addTearDown(upgraded.close);

    final profiles = DriftProfileStore(upgraded);
    final kept = await profiles.load();
    expect(kept.firstName, 'Ujjwal Kumar');
    expect(kept.onboarded, isTrue);
    expect(kept.avatar, isNull);
    expect(kept.use24HourTime, isNull);
    await profiles.save(kept.copyWith(avatar: 'owl'));
    expect((await profiles.load()).avatar, 'owl');
  });

  late KairosDatabase db;
  late DriftAgendaStore store;
  final monday = DateTime(2026, 9, 14);

  setUp(() {
    db = KairosDatabase(NativeDatabase.memory());
    store = DriftAgendaStore(db);
  });

  tearDown(() => db.close());

  test('saves and reads back every field', () async {
    final item = AgendaItem(
      title: 'Dentist',
      date: monday,
      minuteOfDay: 9 * 60 + 15,
      notes: 'Bring forms',
      repeat: RepeatRule.monthly,
      alarm: true,
      location: '12 High St',
      locationPoint: const GeoPoint(53.8, -1.55),
      photoPath: '/files/a.jpg',
      listId: 3,
      position: 2,
    );

    final saved = await store.save(item);

    expect(saved.id, isNotNull);
    expect(await store.get(saved.id!), item.copyWith(id: saved.id));
  });

  test('updates in place and deletes', () async {
    final saved = await store.save(AgendaItem(title: 'a', date: monday));

    await store.save(saved.copyWith(title: 'b', completed: true));
    expect((await store.get(saved.id!))!.title, 'b');
    expect((await store.get(saved.id!))!.completed, isTrue);

    await store.delete(saved.id!);
    expect(await store.get(saved.id!), isNull);
  });

  test('watchDay emits only that day\'s items, and again on change', () async {
    await store.save(AgendaItem(title: 'monday', date: monday));
    await store.save(AgendaItem(title: 'tuesday', date: DateTime(2026, 9, 15)));

    final updates = store.watchDay(monday);
    expect([for (final item in await updates.first) item.title], ['monday']);

    final next = updates.skip(1).first;
    await store.save(AgendaItem(title: 'monday 2', date: monday));
    expect((await next).length, 2);
  });

  test('isPhotoInUse reflects stored items', () async {
    final saved = await store.save(
      AgendaItem(title: 'a', date: monday, photoPath: '/p.jpg'),
    );
    expect(await store.isPhotoInUse('/p.jpg'), isTrue);
    expect(await store.isPhotoInUse('/other.jpg'), isFalse);

    await store.delete(saved.id!);
    expect(await store.isPhotoInUse('/p.jpg'), isFalse);
  });

  test('undated items are stored and included only when asked', () async {
    await store.save(const AgendaItem(title: 'someday'));
    await store.save(AgendaItem(title: 'monday', date: monday));

    final withUndated = await store
        .watchDay(monday, includeUndated: true)
        .first;
    expect([for (final i in withUndated) i.title]..sort(), [
      'monday',
      'someday',
    ]);
    final dayOnly = await store.watchDay(monday).first;
    expect([for (final i in dayOnly) i.title], ['monday']);
    expect(
      (await store.watchDay(monday, includeUndated: true).first)
          .firstWhere((i) => i.title == 'someday')
          .date,
      isNull,
    );
  });

  test('withAlarms returns unfinished items with an alarm', () async {
    final alarmed = await store.save(
      AgendaItem(title: 'a', date: monday, minuteOfDay: 60, alarm: true),
    );
    await store.save(AgendaItem(title: 'b', date: monday));
    await store.save(
      AgendaItem(
        title: 'c',
        date: monday,
        minuteOfDay: 60,
        alarm: true,
        completed: true,
      ),
    );

    expect([for (final i in await store.withAlarms()) i.id], [alarmed.id]);
  });

  test('works with the core AgendaService end to end', () async {
    final service = AgendaService(
      store: store,
      reminders: _NoReminders(),
      deletePhotoFile: (_) async {},
      now: () => DateTime(2026, 9, 14, 8),
    );
    final gym = await service.save(
      AgendaItem(title: 'Gym', date: monday, repeat: RepeatRule.daily),
    );

    await service.setCompleted(gym, true);

    expect((await service.watchDay(monday).first).single.completed, isTrue);
    expect(
      (await service.watchDay(DateTime(2026, 9, 15)).first).single.id,
      gym.id,
    );
  });

  test('saved places are listed in order, and deleted', () async {
    final places = DriftSavedPlaceStore(db);
    final home = await places.add(
      const SavedPlace(
        label: 'Home',
        address: '12 High St',
        point: GeoPoint(53.8, -1.55),
      ),
    );
    await places.add(
      const SavedPlace(
        label: 'Office',
        address: '1 Main St',
        point: GeoPoint(1, 2),
      ),
    );

    expect(await places.watchAll().first, [
      home,
      isA<SavedPlace>().having((p) => p.label, 'label', 'Office'),
    ]);

    await places.delete(home.id!);
    expect((await places.watchAll().first).single.label, 'Office');
  });

  test('setPositions orders items in one change', () async {
    final a = await store.save(AgendaItem(title: 'a', date: monday));
    final b = await store.save(AgendaItem(title: 'b', date: monday));
    final emissions = <List<AgendaItem>>[];
    final subscription = store.watchDay(monday).listen(emissions.add);
    await pumpEventQueue();

    await store.setPositions([b.id!, a.id!]);
    await pumpEventQueue();
    await subscription.cancel();

    expect(emissions, hasLength(2)); // Before, and once after.
    expect((await store.get(b.id!))!.position, 0);
    expect((await store.get(a.id!))!.position, 1);
  });

  test('lists are saved, renamed, and deleted; items leave them', () async {
    final work = await store.saveList(
      const AgendaList(name: 'Work', colorIndex: 1),
    );
    final item = await store.save(
      AgendaItem(title: 'Report', date: monday, listId: work.id),
    );
    await store.saveList(work.copyWith(name: 'Office'));
    expect(await store.watchLists().first, [work.copyWith(name: 'Office')]);

    await store.deleteList(work.id!);
    expect(await store.watchLists().first, isEmpty);
    expect((await store.get(item.id!))!.listId, isNull);
  });

  test(
    'Daily Notes are kept per day, replaced, and removed when blank',
    () async {
      final notes = DriftDailyNoteStore(db);
      final first = CanvasState([
        const CanvasElement(
          id: 'el-1',
          type: ElementType.freedraw,
          x: 0,
          y: 0,
          points: [CanvasPoint(0, 0), CanvasPoint(5, 5)],
        ),
      ]);
      final second = first.withElement(
        const CanvasElement(
          id: 'el-2',
          type: ElementType.text,
          x: 0,
          y: 0,
          text: 'Hi',
        ),
      );

      await notes.save(monday, first);
      await notes.save(monday, second);
      expect(await notes.load(monday), second);
      expect((await notes.load(DateTime(2026, 9, 15))).isBlank, isTrue);

      await notes.save(monday, CanvasState.empty);
      expect((await notes.load(monday)).isBlank, isTrue);
    },
  );

  test('the profile is saved, replaced, and starts empty', () async {
    final profiles = DriftProfileStore(db);
    expect(await profiles.load(), const Profile());

    const first = Profile(
      firstName: 'Ujjwal',
      lastName: 'Jha',
      email: 'u@gmail.com',
      photoPath: '/p.jpg',
      avatar: 'fox',
      avatarColor: 3,
      use24HourTime: true,
      onboarded: true,
    );
    await profiles.save(first);
    await profiles.save(first.copyWith(clearEmail: true));
    expect(await profiles.load(), first.copyWith(clearEmail: true));
  });

  test('upgrading from version 5 keeps notes and adds the profile', () async {
    final upgraded = KairosDatabase(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute(_v4Schema);
          raw.execute(_savedPlacesSchema);
          raw.execute(_agendaListsSchema);
          raw.execute(
            'CREATE TABLE "daily_notes" ("day" INTEGER NOT NULL, '
            '"canvas" TEXT NOT NULL, PRIMARY KEY ("day"));',
          );
          raw.execute(
            "INSERT INTO daily_notes (day, canvas) VALUES (20260914, "
            "'{\"version\":1,\"elements\":[{\"id\":\"el-1\",\"type\":\"ellipse\"}]}')",
          );
          raw.execute('PRAGMA user_version = 5');
        },
      ),
    );
    addTearDown(upgraded.close);

    final kept = await DriftDailyNoteStore(upgraded).load(monday);
    expect(kept.elements.single.type, ElementType.ellipse);
    final profiles = DriftProfileStore(upgraded);
    expect(await profiles.load(), const Profile());
    await profiles.save(const Profile(firstName: 'A', onboarded: true));
    expect((await profiles.load()).onboarded, isTrue);
  });
}

class _NoReminders implements ReminderScheduler {
  @override
  Future<void> schedule(AgendaItem item) async {}

  @override
  Future<void> cancel(int itemId) async {}
}

/// The version-3 tables, exactly as read from a phone's database.
const _v3Schema =
    'CREATE TABLE "agenda_items" ("id" INTEGER NOT NULL PRIMARY KEY '
    'AUTOINCREMENT, "title" TEXT NOT NULL, "day" INTEGER NULL, '
    '"minute_of_day" INTEGER NULL, "notes" TEXT NOT NULL DEFAULT \'\', '
    '"completed" INTEGER NOT NULL DEFAULT 0 CHECK ("completed" IN (0, 1)), '
    '"repeat" TEXT NOT NULL, "alarm" INTEGER NOT NULL DEFAULT 0 CHECK '
    '("alarm" IN (0, 1)), "location" TEXT NULL, "photo_path" TEXT NULL, '
    '"latitude" REAL NULL, "longitude" REAL NULL);';
const _savedPlacesSchema =
    'CREATE TABLE "saved_places" ("id" INTEGER NOT NULL PRIMARY KEY '
    'AUTOINCREMENT, "label" TEXT NOT NULL, "address" TEXT NOT NULL, '
    '"latitude" REAL NOT NULL, "longitude" REAL NOT NULL);';

/// The version-4 tables: version 3 plus a list and a position per item, and
/// named lists.
final _v4Schema = _v3Schema.replaceFirst(
  '"longitude" REAL NULL);',
  '"longitude" REAL NULL, "list_id" INTEGER NULL, "position" INTEGER NULL);',
);
const _agendaListsSchema =
    'CREATE TABLE "agenda_lists" ("id" INTEGER NOT NULL PRIMARY KEY '
    'AUTOINCREMENT, "name" TEXT NOT NULL, "color_index" INTEGER NOT NULL '
    'DEFAULT 0);';

/// The version-6 profile table, exactly as read from a phone's database.
const _v6ProfilesSchema =
    'CREATE TABLE "profiles" ("id" INTEGER NOT NULL, "first_name" TEXT NOT '
    'NULL DEFAULT \'\', "last_name" TEXT NOT NULL DEFAULT \'\', "email" TEXT '
    'NULL, "photo_path" TEXT NULL, "avatar_color" INTEGER NOT NULL DEFAULT 0, '
    '"onboarded" INTEGER NOT NULL DEFAULT 0 CHECK ("onboarded" IN (0, 1)), '
    'PRIMARY KEY ("id"));';

/// The version-2 table: version 1 with `day` nullable.
final _v2Schema = _v1Schema.replaceFirst(
  '"day" INTEGER NOT NULL',
  '"day" INTEGER NULL',
);

/// The version-1 table, exactly as the first release created it.
const _v1Schema =
    'CREATE TABLE "agenda_items" ("id" INTEGER NOT NULL PRIMARY KEY '
    'AUTOINCREMENT, "title" TEXT NOT NULL, "day" INTEGER NOT NULL, '
    '"minute_of_day" INTEGER NULL, "notes" TEXT NOT NULL DEFAULT \'\', '
    '"completed" INTEGER NOT NULL DEFAULT 0 CHECK ("completed" IN (0, 1)), '
    '"repeat" TEXT NOT NULL, "alarm" INTEGER NOT NULL DEFAULT 0 CHECK '
    '("alarm" IN (0, 1)), "location" TEXT NULL, "photo_path" TEXT NULL);';
