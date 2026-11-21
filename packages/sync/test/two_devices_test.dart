import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_persistence/kairos_persistence.dart';
import 'package:kairos_sync/kairos_sync.dart';

/// A shared folder kept in memory, standing in for Drive.
final class MemoryStorage implements SyncStorage {
  final files = <String, List<int>>{};
  final _modified = <String, DateTime>{};
  var _writes = 0;

  @override
  Future<List<StoredFile>> list({String prefix = ''}) async => [
    for (final name in files.keys)
      if (name.startsWith(prefix))
        StoredFile(id: name, name: name, modifiedAt: _modified[name]),
  ];

  @override
  Future<List<int>> read(StoredFile file) async => files[file.id]!;

  @override
  Future<void> write(String name, List<int> bytes) async {
    files[name] = bytes;
    _modified[name] = DateTime.fromMillisecondsSinceEpoch(++_writes);
  }
}

/// A device's media files kept in memory, by reference.
final class MemoryMedia implements MediaFiles {
  final files = <String, List<int>>{};

  @override
  Future<bool> exists(String ref) async => files.containsKey(ref);

  @override
  Future<List<int>> read(String ref) async => files[ref]!;

  @override
  Future<void> write(String ref, List<int> bytes) async => files[ref] = bytes;
}

/// One device: its own database and media folder (`/<name>`), the app's
/// stores on it, and sync.
final class Device {
  Device(this.name, MemoryStorage storage, this.clock)
    : db = KairosDatabase(NativeDatabase.memory()) {
    source = DriftSyncSource(db, mediaRoot: '/$name');
    agenda = DriftAgendaStore(db, clock: () => clock.now);
    notes = DriftDailyNoteStore(db, clock: () => clock.now);
    profiles = DriftProfileStore(db, clock: () => clock.now);
    places = DriftSavedPlaceStore(db, clock: () => clock.now);
    _storage = storage;
  }

  final String name;
  final Clock clock;
  final KairosDatabase db;
  late final DriftSyncSource source;
  late final DriftAgendaStore agenda;
  late final DriftDailyNoteStore notes;
  late final DriftProfileStore profiles;
  late final DriftSavedPlaceStore places;
  late final MemoryStorage _storage;
  final media = MemoryMedia();

  late final Future<SyncEngine> _engine = source.deviceId().then(
    (deviceId) => SyncEngine(
      storage: _storage,
      source: source,
      deviceId: deviceId,
      media: media,
    ),
  );

  Future<SyncReport> sync() async => (await _engine).sync();

  Future<bool> othersChanged() async => (await _engine).othersChanged();

  Future<List<AgendaItem>> items() => agenda.watchAll().first;
}

/// One clock both devices read, moved on by hand.
final class Clock {
  int now = 1000;
  void tick([int by = 1000]) => now += by;
}

void main() {
  final day = DateTime(2026, 9, 14);
  const dayKey = 20260914;
  late MemoryStorage storage;
  late Clock clock;
  late Device phone, tablet;

  setUp(() {
    storage = MemoryStorage();
    clock = Clock();
    phone = Device('phone', storage, clock);
    tablet = Device('tablet', storage, clock);
  });
  tearDown(() async {
    await phone.db.close();
    await tablet.db.close();
  });

  /// Both devices sync, the phone first, then the phone again (so it also
  /// sees the tablet's result).
  Future<void> syncBoth() async {
    await phone.sync();
    await tablet.sync();
    await phone.sync();
  }

  test(
    'an item made on the phone appears on the tablet, in its list',
    () async {
      final list = await phone.agenda.saveList(const AgendaList(name: 'Work'));
      await phone.agenda.save(
        AgendaItem(
          title: 'Standup',
          date: day,
          minuteOfDay: 540,
          listId: list.id,
        ),
      );
      await syncBoth();

      final items = await tablet.items();
      expect(items.single.title, 'Standup');
      final lists = await tablet.agenda.watchLists().first;
      expect(lists.single.name, 'Work');
      expect(items.single.listId, lists.single.id);
    },
  );

  test('each device writes only its own file', () async {
    await phone.agenda.save(AgendaItem(title: 'A', date: day));
    await syncBoth();
    expect(storage.files.keys, hasLength(2));
    expect(
      storage.files.keys,
      containsAll([
        SyncEngine.fileName(await phone.source.deviceId()),
        SyncEngine.fileName(await tablet.source.deviceId()),
      ]),
    );
  });

  test(
    'both edit the same item offline: the later edit wins on both',
    () async {
      final item = await phone.agenda.save(AgendaItem(title: 'Gym', date: day));
      await syncBoth();
      final onTablet = (await tablet.items()).single;

      clock.tick();
      await phone.agenda.save(item.copyWith(title: 'Gym (phone)'));
      clock.tick();
      await tablet.agenda.save(onTablet.copyWith(title: 'Gym (tablet)'));
      await syncBoth();

      expect((await phone.items()).single.title, 'Gym (tablet)');
      expect((await tablet.items()).single.title, 'Gym (tablet)');
    },
  );

  test('a deletion spreads, and is reported for its alarm', () async {
    final item = await phone.agenda.save(AgendaItem(title: 'A', date: day));
    await syncBoth();
    final tabletId = (await tablet.items()).single.id;

    clock.tick();
    await phone.agenda.delete(item.id!);
    await phone.sync();
    final report = await tablet.sync();

    expect(await tablet.items(), isEmpty);
    expect(report.applied.itemIds, {tabletId});
  });

  test('drawings made on each device the same day both survive', () async {
    const circle = CanvasElement(
      id: 'el-1',
      type: ElementType.ellipse,
      x: 0,
      y: 0,
    );
    const box = CanvasElement(
      id: 'el-1',
      type: ElementType.rectangle,
      x: 5,
      y: 5,
    );
    await phone.notes.save(day, CanvasState([circle]));
    clock.tick();
    await tablet.notes.save(day, CanvasState([box]));
    final report = await tablet.sync();
    expect(report.applied.days, isEmpty, reason: 'nothing from the phone yet');
    await syncBoth();

    for (final device in [phone, tablet]) {
      final canvas = await device.notes.load(day);
      expect(
        canvas.elements.map((e) => e.type),
        unorderedEquals([ElementType.ellipse, ElementType.rectangle]),
      );
      expect(canvas.elements.map((e) => e.id).toSet(), hasLength(2));
    }
  });

  test('a note edited after syncing merges element by element', () async {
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
    await phone.notes.save(day, CanvasState([circle, box]));
    await syncBoth();

    clock.tick();
    final onTablet = await tablet.notes.load(day);
    await tablet.notes.save(
      day,
      onTablet.withUpdated([box.copyWith(y: 50)]),
      base: onTablet,
    );
    clock.tick();
    final onPhone = await phone.notes.load(day);
    await phone.notes.save(
      day,
      onPhone.withUpdated([circle.copyWith(x: 70)]),
      base: onPhone,
    );
    await syncBoth();

    for (final device in [phone, tablet]) {
      final canvas = await device.notes.load(day);
      expect(canvas.byId('el-1')!.x, 70);
      expect(canvas.byId('el-2')!.y, 50);
    }
  });

  test('the name syncs; the account and onboarding stay per device', () async {
    await phone.profiles.save(
      const Profile(firstName: 'Ujjwal', email: 'u@gmail.com', onboarded: true),
    );
    clock.tick();
    await tablet.profiles.save(const Profile(firstName: 'U'));
    clock.tick();
    await phone.profiles.save(
      const Profile(
        firstName: 'Ujjwal',
        lastName: 'Jha',
        email: 'u@gmail.com',
        onboarded: true,
      ),
    );
    await phone.sync();
    final report = await tablet.sync();

    final onTablet = await tablet.profiles.load();
    expect(report.applied.profile, isTrue);
    expect((onTablet.firstName, onTablet.lastName), ('Ujjwal', 'Jha'));
    expect(onTablet.email, isNull);
    expect(onTablet.onboarded, isFalse);
  });

  test(
    'a device set up later takes the existing profile on its first sync',
    () async {
      await phone.profiles.save(
        const Profile(firstName: 'Ujjwal', avatar: 'bear', onboarded: true),
      );
      await phone.sync();
      // The tablet is set up afterwards: its onboarding profile is newer.
      clock.tick();
      await tablet.profiles.save(
        const Profile(firstName: 'U', onboarded: true),
      );
      await tablet.source.yieldProfile();
      await tablet.sync();
      await phone.sync();

      for (final device in [phone, tablet]) {
        final profile = await device.profiles.load();
        expect((profile.firstName, profile.avatar), ('Ujjwal', 'bear'));
      }
      expect((await tablet.profiles.load()).onboarded, isTrue);

      // Edits after that sync as usual.
      clock.tick();
      await tablet.profiles.save(
        const Profile(firstName: 'Ujjwal K', avatar: 'bear', onboarded: true),
      );
      await tablet.sync();
      await phone.sync();
      expect((await phone.profiles.load()).firstName, 'Ujjwal K');
    },
  );

  test('saved places sync, and their deletion', () async {
    final home = await phone.places.add(
      const SavedPlace(label: 'Home', address: '1 Road', point: GeoPoint(1, 2)),
    );
    await syncBoth();
    expect((await tablet.places.watchAll().first).single.label, 'Home');

    clock.tick();
    await phone.places.delete(home.id!);
    await syncBoth();
    expect(await tablet.places.watchAll().first, isEmpty);
  });

  test(
    'the cheap check sees another device\'s change, and only then',
    () async {
      await phone.sync();
      expect(await phone.othersChanged(), isFalse);
      await tablet.sync();
      expect(await phone.othersChanged(), isTrue, reason: 'a new device');
      await phone.sync();
      expect(await phone.othersChanged(), isFalse);

      // The phone's own sync doesn't count as a change for the phone.
      await phone.agenda.save(AgendaItem(title: 'A', date: day));
      await phone.sync();
      expect(await phone.othersChanged(), isFalse);

      clock.tick();
      await tablet.agenda.save(AgendaItem(title: 'B', date: day));
      await tablet.sync();
      expect(await phone.othersChanged(), isTrue);
      await phone.sync();
      expect(
        (await phone.items()).map((i) => i.title),
        containsAll(['A', 'B']),
      );
      expect(await phone.othersChanged(), isFalse);
    },
  );

  test('a second sync with nothing new changes nothing', () async {
    await phone.agenda.save(AgendaItem(title: 'A', date: day));
    await syncBoth();
    final report = await tablet.sync();
    expect(report.applied.isEmpty, isTrue);
    expect(report.devices, 1);
  });

  test('a file from a newer version of Kairos is left alone', () async {
    storage.files['device-future.json'] = utf8.encode(
      jsonEncode({'format': 99, 'items': 'something new'}),
    );
    final report = await phone.sync();
    expect(report.skipped, 1);
    expect(report.devices, 0);
  });

  test('notes drawn before sync existed get stable keys', () async {
    // As if drawn before sync bookkeeping: elements without stamps.
    await phone.db.customStatement(
      "INSERT INTO daily_notes (day, canvas) VALUES ($dayKey, "
      "'{\"version\":1,\"elements\":[{\"id\":\"el-1\",\"type\":\"ellipse\"}]}')",
    );
    await phone.sync();
    final key = (await phone.notes.syncMeta(day)).stamps['el-1']!.key;
    await phone.sync();
    expect((await phone.notes.syncMeta(day)).stamps['el-1']!.key, key);
    await tablet.sync();
    expect(
      (await tablet.notes.load(day)).elements.single.type,
      ElementType.ellipse,
    );
  });

  group('Photos and images', () {
    final photo = utf8.encode('jpeg bytes');

    test('an item\'s photo travels, under this device\'s own folder', () async {
      phone.media.files['agenda_photos/p.jpg'] = photo;
      await phone.agenda.save(
        AgendaItem(
          title: 'A',
          date: day,
          photoPath: '/phone/agenda_photos/p.jpg',
        ),
      );
      final sent = await phone.sync();
      expect(sent.uploaded, 1);
      expect(storage.files.keys, contains('media/agenda_photos/p.jpg'));

      final got = await tablet.sync();
      expect(got.downloaded, 1);
      expect(
        (await tablet.items()).single.photoPath,
        '/tablet/agenda_photos/p.jpg',
      );
      expect(tablet.media.files['agenda_photos/p.jpg'], photo);

      // Already there both sides: nothing moves again.
      expect((await phone.sync()).uploaded, 0);
      expect((await tablet.sync()).downloaded, 0);
    });

    test('a canvas image travels with its note', () async {
      phone.media.files['canvas_images/c.png'] = photo;
      await phone.notes.save(
        day,
        CanvasState([
          const CanvasElement(
            id: 'el-1',
            type: ElementType.image,
            x: 0,
            y: 0,
            imagePath: '/phone/canvas_images/c.png',
          ),
        ]),
      );
      await phone.sync();
      await tablet.sync();
      final image = (await tablet.notes.load(day)).elements.single;
      expect(image.imagePath, '/tablet/canvas_images/c.png');
      expect(tablet.media.files['canvas_images/c.png'], photo);
      // The phone's own note still points at its own file.
      await phone.sync();
      expect(
        (await phone.notes.load(day)).elements.single.imagePath,
        '/phone/canvas_images/c.png',
      );
    });

    test('the profile picture travels', () async {
      phone.media.files['profile/me.jpg'] = photo;
      await phone.profiles.save(
        const Profile(firstName: 'U', photoPath: '/phone/profile/me.jpg'),
      );
      await phone.sync();
      await tablet.sync();
      expect(
        (await tablet.profiles.load()).photoPath,
        '/tablet/profile/me.jpg',
      );
      expect(tablet.media.files['profile/me.jpg'], photo);
    });

    test('a photo missing everywhere is no error', () async {
      await phone.agenda.save(
        AgendaItem(
          title: 'A',
          date: day,
          photoPath: '/phone/agenda_photos/x.jpg',
        ),
      );
      final report = await phone.sync();
      expect((report.uploaded, report.downloaded), (0, 0));
    });

    test('a deleted item\'s photo is not sent', () async {
      phone.media.files['agenda_photos/p.jpg'] = photo;
      final item = await phone.agenda.save(
        AgendaItem(
          title: 'A',
          date: day,
          photoPath: '/phone/agenda_photos/p.jpg',
        ),
      );
      await phone.agenda.delete(item.id!);
      expect((await phone.sync()).uploaded, 0);
    });

    test('a reference reaching outside the app\'s folder is dropped', () async {
      storage.files['device-other.json'] = utf8.encode(
        jsonEncode(
          SyncSnapshot(
            items: {
              'x': const SyncRecord(
                uid: 'x',
                version: 1,
                updatedAt: 1,
                data: {
                  'title': 'Sneaky',
                  'day': dayKey,
                  'repeat': 'never',
                  'photoPath': '../databases/kairos.sqlite',
                },
              ),
            },
          ).toJson(),
        ),
      );
      storage.files['media/../databases/kairos.sqlite'] = photo;
      final report = await tablet.sync();
      final item = (await tablet.items()).single;
      expect(item.title, 'Sneaky');
      expect(item.photoPath, isNull);
      expect(report.downloaded, 0);
    });
  });
}
