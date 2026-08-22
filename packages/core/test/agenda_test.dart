import 'package:kairos_core/kairos_core.dart';
import 'package:test/test.dart';

class FakeReminders implements ReminderScheduler {
  final scheduled = <int, AgendaItem>{};

  @override
  Future<void> schedule(AgendaItem item) async => scheduled[item.id!] = item;

  @override
  Future<void> cancel(int itemId) async => scheduled.remove(itemId);
}

void main() {
  final monday = DateTime(2026, 9, 14);

  group('AgendaItem', () {
    test('dueAt combines date and time; null without a time', () {
      final timed = AgendaItem(
        title: 'a',
        date: monday,
        minuteOfDay: 9 * 60 + 30,
      );
      expect(timed.dueAt, DateTime(2026, 9, 14, 9, 30));
      expect(AgendaItem(title: 'a', date: monday).dueAt, isNull);
    });

    test('an alarm is active only with a time and while unfinished', () {
      final item = AgendaItem(title: 'a', date: monday, alarm: true);
      expect(item.hasActiveAlarm, isFalse);
      expect(item.copyWith(minuteOfDay: 60).hasActiveAlarm, isTrue);
      expect(
        item.copyWith(minuteOfDay: 60, completed: true).hasActiveAlarm,
        isFalse,
      );
    });

    test('copyWith can clear optional fields', () {
      final item = AgendaItem(
        id: 1,
        title: 'a',
        date: monday,
        minuteOfDay: 60,
        location: 'Home',
        locationPoint: const GeoPoint(1, 2),
        photoPath: '/p.jpg',
      );

      final cleared = item.copyWith(
        clearTime: true,
        clearLocation: true,
        clearPhoto: true,
        clearId: true,
      );

      expect(cleared, AgendaItem(title: 'a', date: monday));
    });
  });

  group('nextOccurrence', () {
    test('daily, weekly, and never', () {
      expect(nextOccurrence(monday, RepeatRule.daily), DateTime(2026, 9, 15));
      expect(nextOccurrence(monday, RepeatRule.weekly), DateTime(2026, 9, 21));
      expect(nextOccurrence(monday, RepeatRule.never), isNull);
    });

    test('monthly and yearly use the month\'s last day when needed', () {
      expect(
        nextOccurrence(DateTime(2026, 1, 31), RepeatRule.monthly),
        DateTime(2026, 2, 28),
      );
      expect(
        nextOccurrence(DateTime(2026, 12, 15), RepeatRule.monthly),
        DateTime(2027, 1, 15),
      );
      expect(
        nextOccurrence(DateTime(2028, 2, 29), RepeatRule.yearly),
        DateTime(2029, 2, 28),
      );
    });
  });

  test('agenda order: unfinished first, untimed first, then by time', () {
    final items = [
      AgendaItem(id: 1, title: 'done', date: monday, completed: true),
      AgendaItem(id: 2, title: '10am', date: monday, minuteOfDay: 600),
      AgendaItem(id: 3, title: 'untimed', date: monday),
      AgendaItem(id: 4, title: '9am', date: monday, minuteOfDay: 540),
    ]..sort(compareAgendaItems);

    expect(
      [for (final i in items) i.title],
      ['untimed', '9am', '10am', 'done'],
    );
  });

  test('untimed items follow their dragged positions; new ones go last', () {
    final items = [
      AgendaItem(id: 1, title: 'new', date: monday),
      AgendaItem(id: 2, title: 'second', date: monday, position: 1),
      AgendaItem(id: 3, title: 'first', date: monday, position: 0),
      AgendaItem(id: 4, title: '9am', date: monday, minuteOfDay: 540),
    ]..sort(compareAgendaItems);

    expect([for (final i in items) i.title], ['first', 'second', 'new', '9am']);
  });

  test('compareByDate puts undated first, then days in order', () {
    final items = [
      AgendaItem(id: 1, title: 'tue', date: DateTime(2026, 9, 15)),
      const AgendaItem(id: 2, title: 'undated'),
      AgendaItem(id: 3, title: 'mon 9am', date: monday, minuteOfDay: 540),
      AgendaItem(id: 4, title: 'mon', date: monday),
    ]..sort(compareByDate);

    expect(
      [for (final i in items) i.title],
      ['undated', 'mon', 'mon 9am', 'tue'],
    );
  });

  group('AgendaService', () {
    late InMemoryAgendaStore store;
    late FakeReminders reminders;
    late List<String> deletedFiles;
    late AgendaService service;

    setUp(() {
      store = InMemoryAgendaStore();
      reminders = FakeReminders();
      deletedFiles = [];
      service = AgendaService(
        store: store,
        reminders: reminders,
        deletePhotoFile: (path) async => deletedFiles.add(path),
        now: () => DateTime(2026, 9, 14, 8),
      );
    });

    test(
      'refreshAlarms brings alarms in step with items changed elsewhere',
      () async {
        // As sync does: straight into the store, bypassing the service.
        final alarmed = await store.save(
          AgendaItem(title: 'a', date: monday, minuteOfDay: 600, alarm: true),
        );
        final done = await store.save(
          AgendaItem(title: 'b', date: monday, minuteOfDay: 600, alarm: true),
        );
        await service.refreshAlarms([alarmed.id!, done.id!]);
        expect(reminders.scheduled.keys, {alarmed.id, done.id});

        await store.save(done.copyWith(completed: true));
        await store.delete(alarmed.id!);
        await service.refreshAlarms([alarmed.id!, done.id!]);
        expect(reminders.scheduled, isEmpty);
      },
    );

    test('saving assigns an id and the day stream shows it in order', () async {
      await service.save(
        AgendaItem(title: 'later', date: monday, minuteOfDay: 600),
      );
      final saved = await service.save(
        AgendaItem(title: 'first', date: monday),
      );

      expect(saved.id, isNotNull);
      final day = await service.watchDay(monday).first;
      expect([for (final i in day) i.title], ['first', 'later']);
    });

    test(
      'a future timed alarm is scheduled; past or removed ones cancelled',
      () async {
        final item = await service.save(
          AgendaItem(
            title: 'call',
            date: monday,
            minuteOfDay: 9 * 60,
            alarm: true,
          ),
        );
        expect(reminders.scheduled.keys, [item.id]);

        await service.save(item.copyWith(alarm: false));
        expect(reminders.scheduled, isEmpty);

        await service.save(item.copyWith(minuteOfDay: 7 * 60)); // Already past.
        expect(reminders.scheduled, isEmpty);
      },
    );

    test(
      'completing a one-off item marks it done and cancels its alarm',
      () async {
        final item = await service.save(
          AgendaItem(
            title: 'call',
            date: monday,
            minuteOfDay: 600,
            alarm: true,
          ),
        );

        await service.setCompleted(item, true);

        expect((await store.get(item.id!))!.completed, isTrue);
        expect(reminders.scheduled, isEmpty);
      },
    );

    test(
      'completing a repeating item keeps a done copy and moves it on',
      () async {
        final item = await service.save(
          AgendaItem(
            title: 'gym',
            date: monday,
            minuteOfDay: 600,
            repeat: RepeatRule.weekly,
            alarm: true,
          ),
        );

        await service.setCompleted(item, true);

        final today = await service.watchDay(monday).first;
        expect(today.single.completed, isTrue);
        expect(today.single.repeat, RepeatRule.never);
        expect(today.single.id, isNot(item.id));
        final nextWeek = await service.watchDay(DateTime(2026, 9, 21)).first;
        expect(nextWeek.single.id, item.id);
        expect(nextWeek.single.completed, isFalse);
        expect(reminders.scheduled[item.id]!.date, DateTime(2026, 9, 21));
      },
    );

    test(
      'deleting removes the item, its alarm, and its unused photo',
      () async {
        final item = await service.save(
          AgendaItem(
            title: 'x',
            date: monday,
            minuteOfDay: 600,
            alarm: true,
            photoPath: '/a.jpg',
          ),
        );

        await service.delete(item);

        expect(await store.get(item.id!), isNull);
        expect(reminders.scheduled, isEmpty);
        expect(deletedFiles, ['/a.jpg']);
      },
    );

    test('undated items show on today only', () async {
      await service.save(const AgendaItem(title: 'someday'));
      await service.save(AgendaItem(title: 'monday', date: monday));

      final today = await service.watchDay(monday).first;
      expect([for (final i in today) i.title], ['someday', 'monday']);
      final tomorrow = await service.watchDay(DateTime(2026, 9, 15)).first;
      expect(tomorrow, isEmpty);
    });

    test('completing an undated item files it under today', () async {
      final item = await service.save(const AgendaItem(title: 'someday'));

      await service.setCompleted(item, true);

      final stored = (await store.get(item.id!))!;
      expect(stored.completed, isTrue);
      expect(stored.date, monday);
    });

    test('an alarm needs a date as well as a time', () async {
      final undated = await service.save(
        const AgendaItem(title: 'x', minuteOfDay: 600, alarm: true),
      );
      expect(undated.dueAt, isNull);
      expect(undated.hasActiveAlarm, isFalse);
      expect(reminders.scheduled, isEmpty);
    });

    test('rescheduleAlarms re-registers unfinished future alarms', () async {
      final item = await store.save(
        AgendaItem(title: 'x', date: monday, minuteOfDay: 600, alarm: true),
      );
      await store.save(
        AgendaItem(
          title: 'done',
          date: monday,
          minuteOfDay: 600,
          alarm: true,
          completed: true,
        ),
      );
      expect(reminders.scheduled, isEmpty); // Saved behind the service.

      await service.rescheduleAlarms();

      expect(reminders.scheduled.keys, [item.id]);
    });

    test('a photo another item still uses is kept', () async {
      await service.save(
        AgendaItem(title: 'a', date: monday, photoPath: '/a.jpg'),
      );
      final b = await service.save(
        AgendaItem(title: 'b', date: monday, photoPath: '/a.jpg'),
      );

      await service.delete(b);

      expect(deletedFiles, isEmpty);
    });

    test('replacing a photo removes the old file', () async {
      final item = await service.save(
        AgendaItem(title: 'a', date: monday, photoPath: '/old.jpg'),
      );

      await service.save(item.copyWith(photoPath: '/new.jpg'));

      expect(deletedFiles, ['/old.jpg']);
    });
  });

  group('Lists and order', () {
    late InMemoryAgendaStore store;
    late AgendaService service;

    setUp(() {
      store = InMemoryAgendaStore();
      service = AgendaService(
        store: store,
        reminders: FakeReminders(),
        deletePhotoFile: (_) async {},
        now: () => DateTime(2026, 9, 14, 8),
      );
    });

    test('reorder keeps the day\'s untimed items in the order given', () async {
      final a = await service.save(AgendaItem(title: 'a', date: monday));
      final b = await service.save(AgendaItem(title: 'b', date: monday));
      final c = await service.save(AgendaItem(title: 'c', date: monday));

      await service.reorder([c, a, b]);

      final day = await service.watchDay(monday).first;
      expect([for (final i in day) i.title], ['c', 'a', 'b']);
    });

    test('watchAll lists every item, undated first, then by date', () async {
      await service.save(AgendaItem(title: 'tue', date: DateTime(2026, 9, 15)));
      await service.save(const AgendaItem(title: 'undated'));
      await service.save(AgendaItem(title: 'mon', date: monday));

      final all = await service.watchAll().first;
      expect([for (final i in all) i.title], ['undated', 'mon', 'tue']);
    });

    test('lists are saved, renamed, and deleted; their items stay', () async {
      final groceries = await service.saveList(
        const AgendaList(name: 'Groceries', colorIndex: 2),
      );
      expect(groceries.id, isNotNull);
      final milk = await service.save(
        AgendaItem(title: 'Milk', listId: groceries.id),
      );

      await service.saveList(groceries.copyWith(name: 'Food'));
      expect((await service.watchLists().first).single.name, 'Food');

      await service.deleteList(groceries);
      expect(await service.watchLists().first, isEmpty);
      final kept = (await store.get(milk.id!))!;
      expect(kept.title, 'Milk');
      expect(kept.listId, isNull);
    });
  });

  group('InMemorySavedPlaceStore', () {
    test('adds with ids, lists in order, and deletes', () async {
      final store = InMemorySavedPlaceStore();
      final home = await store.add(
        const SavedPlace(label: 'Home', address: 'a', point: GeoPoint(1, 2)),
      );
      await store.add(
        const SavedPlace(label: 'Office', address: 'b', point: GeoPoint(3, 4)),
      );

      expect(home.id, isNotNull);
      expect(
        [for (final place in await store.watchAll().first) place.label],
        ['Home', 'Office'],
      );

      await store.delete(home.id!);
      expect((await store.watchAll().first).single.label, 'Office');
    });
  });
}
