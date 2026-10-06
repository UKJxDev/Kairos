import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kairos/main.dart';
import 'package:kairos_agenda_ui/kairos_agenda_ui.dart';
import 'package:kairos_canvas/kairos_canvas.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_widgets/kairos_widgets.dart';

// Monday, September 14, 2026, 08:00.
final fixedNow = DateTime(2026, 9, 14, 8);
final monday = DateTime(2026, 9, 14);

class FakeReminders implements ReminderScheduler {
  final scheduled = <int, AgendaItem>{};

  @override
  Future<void> schedule(AgendaItem item) async => scheduled[item.id!] = item;

  @override
  Future<void> cancel(int itemId) async => scheduled.remove(itemId);
}

/// The app with an in-memory Agenda, fake alarms, and fake device features.
class Harness {
  final store = InMemoryAgendaStore();
  final reminders = FakeReminders();
  final deletedFiles = <String>[];
  final discardedPhotos = <String>[];
  String? nextPhoto = '/photos/new.jpg';
  Object? placeError;
  final savedPlaces = InMemorySavedPlaceStore();

  late final service = AgendaService(
    store: store,
    reminders: reminders,
    deletePhotoFile: (path) async => deletedFiles.add(path),
    now: () => fixedNow,
  );

  late final attachments = AgendaAttachments(
    pickPhoto: (_) async => nextPhoto,
    currentPosition: () async {
      if (placeError != null) throw placeError!;
      return here;
    },
    addressAt: (point) async => switch (point) {
      here => '12 High St, Leeds',
      officePark => '1 Office Park, Leeds',
      _ => null,
    },
    findPlace: (query) async => query == 'Office park' ? officePark : null,
    savedPlaces: savedPlaces,
    discardPhoto: (path) async => discardedPhotos.add(path),
  );

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      KairosApp(now: () => fixedNow, agenda: service, attachments: attachments),
    );
    await tester.pumpAndSettle();
  }

  Future<List<AgendaItem>> itemsOn(DateTime day) => store.watchDay(day).first;
}

const here = GeoPoint(53.8, -1.55);
const officePark = GeoPoint(53.9, -1.6);

final addButton = find.byTooltip(AgendaSection.addTooltip);
final titleField = find.byKey(AgendaItemSheet.titleKey);
final notesField = find.byKey(AgendaItemSheet.notesKey);
final saveButton = find.byKey(AgendaItemSheet.saveKey);
final deleteButton = find.byKey(AgendaItemSheet.deleteKey);
Finder chip(String tooltip) => find.byTooltip(tooltip);

/// The outer scrolling list of the page on top (not one nested in it).
final pageScroll = find
    .descendant(
      of: find.byType(ListView).first,
      matching: find.byType(Scrollable),
    )
    .first;

/// Where the line between the Agenda's two columns is, across the screen.
double divider(WidgetTester tester) => tester
    .getCenter(
      find.descendant(
        of: find.byKey(AgendaSection.listKey),
        matching: find.byType(VerticalDivider),
      ),
    )
    .dx;

Future<void> openAdd(WidgetTester tester) async {
  await tester.tap(addButton);
  await tester.pumpAndSettle();
}

Future<void> save(WidgetTester tester) async {
  await tester.pump(); // Let the button react to the typed title.
  await tester.tap(saveButton);
  await tester.pumpAndSettle();
}

/// Adds an item titled [title] with default options.
Future<void> addItem(WidgetTester tester, String title) async {
  await openAdd(tester);
  await tester.enterText(titleField, title);
  await save(tester);
}

/// Lets the location picker finish: it looks an address up a moment after
/// the pin moves.
Future<void> settlePicker(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

/// Accepts the time picker's default time (9:00 AM).
Future<void> acceptTimePicker(WidgetTester tester) async {
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

void main() {
  group('Adding', () {
    testWidgets('the add button opens the sheet with the title focused', (
      tester,
    ) async {
      final app = Harness();
      await app.pump(tester);

      await openAdd(tester);

      expect(titleField, findsOneWidget);
      expect(notesField, findsOneWidget);
      final title = tester.widget<EditableText>(
        find.descendant(of: titleField, matching: find.byType(EditableText)),
      );
      expect(title.focusNode.hasFocus, isTrue);
      expect(find.text('Today'), findsWidgets); // Date chip.
      expect(deleteButton, findsNothing); // Nothing to delete yet.
    });

    testWidgets('Add stays disabled until there is a title', (tester) async {
      final app = Harness();
      await app.pump(tester);
      await openAdd(tester);

      FilledButton button() => tester.widget<FilledButton>(saveButton);
      expect(button().onPressed, isNull);
      await tester.enterText(titleField, '   ');
      await tester.pump();
      expect(button().onPressed, isNull);
      await tester.enterText(titleField, 'Buy groceries');
      await tester.pump();
      expect(button().onPressed, isNotNull);
    });

    testWidgets('a saved item appears on that day\'s Agenda only', (
      tester,
    ) async {
      final app = Harness();
      await app.pump(tester);

      await openAdd(tester);
      await tester.enterText(titleField, 'Buy groceries');
      await tester.enterText(notesField, 'Milk, eggs');
      await save(tester);

      expect(titleField, findsNothing); // Sheet closed.
      expect(find.text('Buy groceries'), findsOneWidget);
      expect(find.text('Milk, eggs'), findsOneWidget);
      expect(find.text(AgendaSection.emptyText), findsNothing);
      final stored = (await app.itemsOn(monday)).single;
      expect(stored.title, 'Buy groceries');
      expect(stored.notes, 'Milk, eggs');

      await tester.tap(find.byTooltip('Next day'));
      await tester.pumpAndSettle();
      expect(find.text('Buy groceries'), findsNothing);
      expect(find.text(AgendaSection.emptyText), findsOneWidget);
    });

    testWidgets('closing the sheet without saving adds nothing', (
      tester,
    ) async {
      final app = Harness();
      await app.pump(tester);
      await openAdd(tester);
      await tester.enterText(titleField, 'Unsaved');

      await tester.tapAt(const Offset(20, 20)); // Outside the sheet.
      await tester.pumpAndSettle();

      expect(await app.itemsOn(monday), isEmpty);
    });

    testWidgets('the date chip picks another day', (tester) async {
      final app = Harness();
      await app.pump(tester);
      await openAdd(tester);
      await tester.enterText(titleField, 'Later');

      await tester.tap(chip(AgendaItemSheet.dateTooltip));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(DatePickerDialog),
          matching: find.text('16'),
        ),
      );
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Sep 16'), findsOneWidget);
      await save(tester);

      expect(await app.itemsOn(monday), isEmpty);
      expect((await app.itemsOn(DateTime(2026, 9, 16))).single.title, 'Later');
    });
  });

  group('Time and alarm', () {
    testWidgets('the time chip sets and clears a time', (tester) async {
      final app = Harness();
      await app.pump(tester);
      await openAdd(tester);
      await tester.enterText(titleField, 'Call Mom');

      await tester.tap(chip(AgendaItemSheet.timeTooltip));
      await tester.pumpAndSettle();
      await acceptTimePicker(tester);
      expect(find.text('9:00 AM'), findsOneWidget);

      await tester.tap(chip(AgendaItemSheet.clearTimeTooltip));
      await tester.pump();
      expect(find.text('9:00 AM'), findsNothing);

      await tester.tap(chip(AgendaItemSheet.timeTooltip));
      await tester.pumpAndSettle();
      await acceptTimePicker(tester);
      await save(tester);

      expect((await app.itemsOn(monday)).single.minuteOfDay, 9 * 60);
      expect(find.text('9:00 AM'), findsOneWidget); // On the Agenda row.
    });

    testWidgets('turning on the alarm without a time asks for one, and the '
        'alarm is scheduled', (tester) async {
      final app = Harness();
      await app.pump(tester);
      await openAdd(tester);
      await tester.enterText(titleField, 'Dentist');

      await tester.tap(chip(AgendaItemSheet.alarmTooltip));
      await tester.pumpAndSettle();
      expect(find.byType(TimePickerDialog), findsOneWidget);
      await acceptTimePicker(tester);
      await save(tester);

      final item = (await app.itemsOn(monday)).single;
      expect(item.alarm, isTrue);
      expect(item.minuteOfDay, 9 * 60);
      expect(app.reminders.scheduled[item.id]?.title, 'Dentist');
      expect(
        find.descendant(
          of: find.byKey(AgendaItemTile.keyFor(item.id!)),
          matching: find.byIcon(Icons.alarm),
        ),
        findsOneWidget,
      );
    });

    testWidgets('clearing the time turns the alarm off', (tester) async {
      final app = Harness();
      await app.pump(tester);
      await openAdd(tester);
      await tester.enterText(titleField, 'Dentist');
      await tester.tap(chip(AgendaItemSheet.alarmTooltip));
      await tester.pumpAndSettle();
      await acceptTimePicker(tester);

      await tester.tap(chip(AgendaItemSheet.clearTimeTooltip));
      await tester.pump();
      await save(tester);

      final item = (await app.itemsOn(monday)).single;
      expect(item.alarm, isFalse);
      expect(app.reminders.scheduled, isEmpty);
    });
  });

  group('Repeat, location, and photo', () {
    testWidgets('repeat is chosen from a list and shown on the chip', (
      tester,
    ) async {
      final app = Harness();
      await app.pump(tester);
      await openAdd(tester);
      await tester.enterText(titleField, 'Gym');

      await tester.tap(chip(AgendaItemSheet.repeatTooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weekly'));
      await tester.pumpAndSettle();
      expect(find.text('Weekly'), findsOneWidget);
      await save(tester);

      expect((await app.itemsOn(monday)).single.repeat, RepeatRule.weekly);
      expect(find.byIcon(Icons.repeat), findsOneWidget); // On the row.
    });

    /// Opens the map picker from the sheet and lets it settle (it looks up
    /// addresses after a short pause).
    Future<void> openPicker(WidgetTester tester) async {
      await tester.tap(chip(AgendaItemSheet.locationTooltip));
      await settlePicker(tester);
    }

    testWidgets('the map opens on the current location, which can be set '
        'and removed', (tester) async {
      final app = Harness();
      await app.pump(tester);
      await openAdd(tester);
      await tester.enterText(titleField, 'Lunch');

      await openPicker(tester);
      expect(find.byType(LocationPicker), findsOneWidget);
      expect(find.text('12 High St, Leeds'), findsOneWidget);
      expect(find.text(LocationPicker.removeText), findsNothing);
      await tester.tap(find.byKey(LocationPicker.setKey));
      await tester.pumpAndSettle();
      expect(find.text('12 High St, Leeds'), findsOneWidget); // In the sheet.
      await save(tester);
      final item = (await app.itemsOn(monday)).single;
      expect(item.location, '12 High St, Leeds');
      expect(item.locationPoint, here);

      await tester.tap(find.text('Lunch'));
      await tester.pumpAndSettle();
      await openPicker(tester);
      await tester.tap(find.text(LocationPicker.removeText));
      await tester.pumpAndSettle();
      await save(tester);
      expect((await app.itemsOn(monday)).single.location, isNull);
      expect((await app.itemsOn(monday)).single.locationPoint, isNull);
    });

    testWidgets('searching moves the pin to the place found', (tester) async {
      final app = Harness();
      await app.pump(tester);
      await openAdd(tester);
      await tester.enterText(titleField, 'Meeting');
      await openPicker(tester);

      await tester.enterText(find.byKey(LocationPicker.searchKey), 'Nowhere');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settlePicker(tester);
      expect(find.text('No place found for "Nowhere".'), findsOneWidget);

      await tester.enterText(
        find.byKey(LocationPicker.searchKey),
        'Office park',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settlePicker(tester);
      expect(find.text('1 Office Park, Leeds'), findsOneWidget);
      await tester.tap(find.byKey(LocationPicker.setKey));
      await tester.pumpAndSettle();
      await save(tester);

      final item = (await app.itemsOn(monday)).single;
      expect(item.location, '1 Office Park, Leeds');
      expect(item.locationPoint, officePark);
    });

    testWidgets('a location error is shown when asked for the current '
        'location', (tester) async {
      final app = Harness()..placeError = 'Location is turned off.';
      await app.pump(tester);
      await openAdd(tester);
      await openPicker(tester);
      // Not on opening: the map just waits for a place.
      expect(find.text('Location is turned off.'), findsNothing);
      expect(find.text(LocationPicker.pickPrompt), findsOneWidget);

      await tester.tap(find.byTooltip(LocationPicker.currentLocationTooltip));
      await settlePicker(tester);

      expect(find.text('Location is turned off.'), findsOneWidget);
    });

    testWidgets('a place can be saved, picked again, and forgotten', (
      tester,
    ) async {
      final app = Harness();
      await app.pump(tester);
      await openAdd(tester);
      await tester.enterText(titleField, 'Laundry');
      await openPicker(tester);

      await tester.tap(find.byKey(LocationPicker.savePlaceKey));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ActionChip, 'Home'));
      await settlePicker(tester);
      expect((await app.savedPlaces.watchAll().first).single.label, 'Home');
      expect(find.text('Saved as Home.'), findsOneWidget);

      await tester.tap(find.widgetWithText(InputChip, 'Home'));
      await tester.pumpAndSettle();
      await save(tester);
      final item = (await app.itemsOn(monday)).single;
      expect(item.location, 'Home');
      expect(item.locationPoint, here);

      await tester.tap(find.text('Laundry'));
      await tester.pumpAndSettle();
      await openPicker(tester);
      await tester.tap(find.byTooltip('Forget Home'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Forget'));
      await settlePicker(tester);
      expect(await app.savedPlaces.watchAll().first, isEmpty);
      expect(find.widgetWithText(InputChip, 'Home'), findsNothing);
    });

    testWidgets('a photo can be attached and is saved with the item', (
      tester,
    ) async {
      final app = Harness();
      await app.pump(tester);
      await openAdd(tester);
      await tester.enterText(titleField, 'Receipt');

      await tester.tap(chip(AgendaItemSheet.photoTooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose from gallery'));
      await tester.pumpAndSettle();
      await save(tester);

      expect((await app.itemsOn(monday)).single.photoPath, '/photos/new.jpg');
      expect(app.discardedPhotos, isEmpty);
      expect(find.byIcon(Icons.photo_outlined), findsOneWidget); // On the row.
    });

    testWidgets('a photo picked in a sheet that is closed unsaved is '
        'discarded', (tester) async {
      final app = Harness();
      await app.pump(tester);
      await openAdd(tester);

      await tester.tap(chip(AgendaItemSheet.photoTooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Take photo'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(20, 20)); // Close without saving.
      await tester.pumpAndSettle();

      expect(app.discardedPhotos, ['/photos/new.jpg']);
    });

    testWidgets('an attached photo can be replaced or removed', (tester) async {
      final app = Harness();
      await app.service.save(
        AgendaItem(title: 'Receipt', date: monday, photoPath: '/p/old.jpg'),
      );
      await app.pump(tester);
      await tester.tap(find.text('Receipt'));
      await tester.pumpAndSettle();

      app.nextPhoto = '/photos/newer.jpg';
      await tester.tap(find.byKey(AgendaItemSheet.photoPreviewKey));
      await tester.pumpAndSettle();
      expect(find.text('Remove photo'), findsOneWidget);
      await tester.tap(find.text('Choose another from gallery'));
      await tester.pumpAndSettle();
      await save(tester);
      expect((await app.itemsOn(monday)).single.photoPath, '/photos/newer.jpg');
      expect(app.deletedFiles, ['/p/old.jpg']); // The replaced one.

      await tester.tap(find.text('Receipt'));
      await tester.pumpAndSettle();
      await tester.tap(chip(AgendaItemSheet.photoTooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove photo'));
      await tester.pumpAndSettle();
      await save(tester);
      expect((await app.itemsOn(monday)).single.photoPath, isNull);
    });
  });

  group('Editing, completing, and deleting', () {
    testWidgets('tapping an item opens it for editing; changes are saved', (
      tester,
    ) async {
      final app = Harness();
      await app.pump(tester);
      await addItem(tester, 'Call Mom');

      await tester.tap(find.text('Call Mom'));
      await tester.pumpAndSettle();
      expect(find.text('Save'), findsOneWidget);
      await tester.enterText(titleField, 'Call Mom and Dad');
      await save(tester);

      expect(find.text('Call Mom and Dad'), findsOneWidget);
      expect((await app.itemsOn(monday)).single.title, 'Call Mom and Dad');
    });

    testWidgets('the circle marks an item done and not done', (tester) async {
      final app = Harness();
      await app.pump(tester);
      await addItem(tester, 'Buy groceries');
      final item = (await app.itemsOn(monday)).single;

      await tester.tap(find.byTooltip('Mark done'));
      await tester.pumpAndSettle();
      expect((await app.store.get(item.id!))!.completed, isTrue);
      final text = tester.widget<Text>(find.text('Buy groceries'));
      expect(text.style!.decoration, TextDecoration.lineThrough);

      await tester.tap(find.byTooltip('Mark not done'));
      await tester.pumpAndSettle();
      expect((await app.store.get(item.id!))!.completed, isFalse);
    });

    testWidgets('finished items sink below unfinished ones', (tester) async {
      final app = Harness();
      await app.pump(tester);
      await addItem(tester, 'First');
      await addItem(tester, 'Second');

      await tester.tap(find.byTooltip('Mark done').first);
      await tester.pumpAndSettle();

      expect(
        tester.getTopLeft(find.text('Second')).dy,
        lessThan(tester.getTopLeft(find.text('First')).dy),
      );
    });

    testWidgets('completing a repeating item moves it to its next day', (
      tester,
    ) async {
      final app = Harness();
      await app.service.save(
        AgendaItem(title: 'Gym', date: monday, repeat: RepeatRule.daily),
      );
      await app.pump(tester);

      await tester.tap(find.byTooltip('Mark done'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Mark not done'), findsOneWidget); // Done copy.

      await tester.tap(find.byTooltip('Next day'));
      await tester.pumpAndSettle();
      expect(find.text('Gym'), findsOneWidget);
      expect(find.byTooltip('Mark done'), findsOneWidget);
    });

    testWidgets('delete asks first, then removes the item', (tester) async {
      final app = Harness();
      await app.service.save(
        AgendaItem(title: 'Old plan', date: monday, photoPath: '/p/old.jpg'),
      );
      await app.pump(tester);

      await tester.tap(find.text('Old plan'));
      await tester.pumpAndSettle();
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();
      expect(find.text('Delete this item?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await app.itemsOn(monday), hasLength(1));

      await tester.tap(deleteButton);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
      await tester.pumpAndSettle();

      expect(await app.itemsOn(monday), isEmpty);
      expect(find.text('Old plan'), findsNothing);
      expect(find.text(AgendaSection.emptyText), findsOneWidget);
      expect(app.deletedFiles, ['/p/old.jpg']);
    });
  });

  group('Undated items', () {
    testWidgets('removing the date removes time, alarm, and repeat', (
      tester,
    ) async {
      final app = Harness();
      await app.pump(tester);
      await openAdd(tester);
      await tester.enterText(titleField, 'Someday');
      await tester.tap(chip(AgendaItemSheet.timeTooltip));
      await tester.pumpAndSettle();
      await acceptTimePicker(tester);
      for (final tooltip in [
        AgendaItemSheet.timeTooltip,
        AgendaItemSheet.alarmTooltip,
        AgendaItemSheet.repeatTooltip,
      ]) {
        expect(chip(tooltip), findsOneWidget, reason: tooltip);
      }

      await tester.tap(chip(AgendaItemSheet.clearDateTooltip));
      await tester.pump();

      expect(find.text('9:00 AM'), findsNothing); // Time cleared with it.
      for (final tooltip in [
        AgendaItemSheet.timeTooltip,
        AgendaItemSheet.alarmTooltip,
        AgendaItemSheet.repeatTooltip,
      ]) {
        expect(chip(tooltip), findsNothing, reason: tooltip);
      }
      expect(chip(AgendaItemSheet.dateTooltip), findsOneWidget);
      await save(tester);

      final item = (await app.itemsOn(monday)).isEmpty
          ? (await app.store.watchDay(monday, includeUndated: true).first)
                .single
          : null;
      expect(item?.date, isNull);
      expect(item?.minuteOfDay, isNull);
    });

    testWidgets('an undated item shows on today only, captioned No date', (
      tester,
    ) async {
      final app = Harness();
      await app.service.save(const AgendaItem(title: 'Someday'));
      await app.pump(tester);

      expect(find.text('Someday'), findsOneWidget);
      expect(find.text('No date'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Someday')).dx,
        lessThan(divider(tester)),
      );

      await tester.tap(find.byTooltip('Next day'));
      await tester.pumpAndSettle();
      expect(find.text('Someday'), findsNothing);
    });

    testWidgets('completing an undated item files it under today', (
      tester,
    ) async {
      final app = Harness();
      final item = await app.service.save(const AgendaItem(title: 'Someday'));
      await app.pump(tester);

      await tester.tap(find.byTooltip('Mark done'));
      await tester.pumpAndSettle();

      final stored = (await app.store.get(item.id!))!;
      expect(stored.completed, isTrue);
      expect(stored.date, monday);
      expect(find.byTooltip('Mark not done'), findsOneWidget);
    });
  });

  group('Polish', () {
    testWidgets('each circle is level with its title', (tester) async {
      final app = Harness();
      final item = await app.service.save(
        AgendaItem(title: 'Buy groceries', date: monday, notes: 'Milk'),
      );
      await app.pump(tester);

      final circle = tester.getCenter(
        find.byKey(AgendaItemTile.circleKeyFor(item.id!)),
      );
      final title = tester.getRect(find.text('Buy groceries'));
      expect(circle.dy, closeTo(title.center.dy, 1));
    });
  });

  group('List layout', () {
    testWidgets('untimed items go left, timed items right in time order', (
      tester,
    ) async {
      final app = Harness();
      for (final (title, minute) in [
        ('Noon', 12 * 60),
        ('Untimed', null),
        ('Morning', 8 * 60),
      ]) {
        await app.service.save(
          AgendaItem(title: title, date: monday, minuteOfDay: minute),
        );
      }
      await app.pump(tester);

      Offset at(String text) => tester.getTopLeft(find.text(text));
      expect(at('Untimed').dx, lessThan(divider(tester)));
      expect(at('Morning').dx, greaterThan(divider(tester)));
      expect(at('Noon').dx, greaterThan(divider(tester)));
      // The columns have no headings.
      expect(find.text('TIMED'), findsNothing);
      expect(at('Morning').dy, lessThan(at('Noon').dy));
      expect(find.text('No time'), findsOneWidget);
      expect(find.text('8:00 AM'), findsOneWidget);
    });

    testWidgets('the Agenda shows every item, and the page scrolls on to '
        'a tall Daily Note', (tester) async {
      final app = Harness();
      for (var i = 1; i <= 20; i++) {
        await app.service.save(AgendaItem(title: 'Item $i', date: monday));
      }
      await app.pump(tester);
      final screen =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;

      // All 20 are laid out in the card; nothing scrolls inside it.
      expect(
        tester.getRect(find.text('Item 20')).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(AgendaSection)).bottom),
      );
      // The Daily Note keeps most of a screen to itself.
      expect(
        tester.getSize(find.byType(DailyNoteSection)).height,
        greaterThanOrEqualTo(screen * 0.75),
      );

      await tester.dragFrom(const Offset(400, 300), const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byType(DailyNoteSection)).bottom,
        lessThanOrEqualTo(screen),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Agenda page', () {
    Future<void> expand(WidgetTester tester) async {
      await tester.tap(find.byTooltip(AgendaSection.expandTooltip));
      await tester.pumpAndSettle();
    }

    testWidgets('expand opens a page with Anytime and Timeline sections', (
      tester,
    ) async {
      final app = Harness();
      await app.service.save(AgendaItem(title: 'Untimed', date: monday));
      await app.service.save(
        AgendaItem(title: 'Morning', date: monday, minuteOfDay: 8 * 60),
      );
      await app.service.save(const AgendaItem(title: 'Someday'));
      await app.pump(tester);

      await expand(tester);

      expect(find.byType(AgendaPage), findsOneWidget);
      expect(find.text('Daily Note'), findsNothing);
      expect(find.text('Today'), findsOneWidget);
      Offset at(String text) => tester.getTopLeft(find.text(text));
      final anytime = at(AgendaPage.anytimeTitle).dy;
      final scheduled = at(AgendaPage.timelineTitle).dy;
      expect(anytime, lessThan(scheduled));
      for (final title in ['Untimed', 'Someday']) {
        expect(at(title).dy, inExclusiveRange(anytime, scheduled));
      }
      expect(at('Morning').dy, greaterThan(scheduled));
    });

    testWidgets('empty sections say so', (tester) async {
      final app = Harness();
      await app.pump(tester);
      await expand(tester);

      expect(find.text(AgendaPage.anytimeEmptyText), findsOneWidget);
      expect(find.text(AgendaPage.timelineEmptyText), findsOneWidget);
    });

    testWidgets('the plus button adds an item for the day', (tester) async {
      final app = Harness();
      await app.pump(tester);
      await expand(tester);

      final add = find.byTooltip(AgendaPage.addTooltip);
      final screen = tester.getSize(find.byType(AgendaPage));
      expect(tester.getCenter(add).dx, greaterThan(screen.width / 2));
      expect(tester.getCenter(add).dy, greaterThan(screen.height / 2));
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.enterText(titleField, 'From the page');
      await save(tester);

      expect((await app.itemsOn(monday)).single.title, 'From the page');
      expect(find.text('From the page'), findsOneWidget); // On the page.
    });

    testWidgets('items can be completed and edited on the page', (
      tester,
    ) async {
      final app = Harness();
      final item = await app.service.save(
        AgendaItem(title: 'Buy groceries', date: monday),
      );
      await app.pump(tester);
      await expand(tester);

      await tester.tap(find.byTooltip('Mark done'));
      await tester.pumpAndSettle();
      expect((await app.store.get(item.id!))!.completed, isTrue);

      await tester.tap(find.text('Buy groceries'));
      await tester.pumpAndSettle();
      expect(titleField, findsOneWidget);
    });

    testWidgets('has no collapse button; Android Back returns to the day', (
      tester,
    ) async {
      final app = Harness();
      await app.pump(tester);

      await expand(tester);
      expect(find.byType(FullscreenToggleIcon), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(AgendaPage), findsNothing);
      expect(find.text('Daily Note'), findsOneWidget);
    });

    testWidgets('the title sits lower than a standard app bar', (tester) async {
      final app = Harness();
      await app.pump(tester);
      await expand(tester);

      // A standard app bar would put the two-line title at the very top.
      expect(tester.getTopLeft(find.text('Agenda')).dy, greaterThan(24));
    });

    testWidgets('Anytime items can be dragged into a new order', (
      tester,
    ) async {
      final app = Harness();
      for (final title in ['First', 'Second', 'Third']) {
        await app.service.save(AgendaItem(title: title, date: monday));
      }
      await app.service.save(
        AgendaItem(title: 'Timed', date: monday, minuteOfDay: 9 * 60),
      );
      await app.pump(tester);
      await expand(tester);

      // Long-press "Third" and drag it above "First".
      final third = tester.getCenter(find.text('Third'));
      final first = tester.getTopLeft(find.text('First'));
      final gesture = await tester.startGesture(third);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
      final steps = 10;
      final distance = third.dy - (first.dy - 10);
      for (var step = 0; step < steps; step++) {
        await gesture.moveBy(Offset(0, -distance / steps));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await gesture.up();
      await tester.pumpAndSettle();

      double y(String title) => tester.getTopLeft(find.text(title)).dy;
      expect(y('Third'), lessThan(y('First')));
      expect(y('First'), lessThan(y('Second')));
      final day = await app.service.watchDay(monday).first;
      expect(
        [for (final item in day) item.title],
        ['Third', 'First', 'Second', 'Timed'],
      );

      // The day's card follows the same order.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(y('Third'), lessThan(y('First')));
    });

    testWidgets('many items fit on the page without overflow', (tester) async {
      final app = Harness();
      for (var i = 1; i <= 20; i++) {
        await app.service.save(AgendaItem(title: 'Item $i', date: monday));
      }
      await app.pump(tester);
      await expand(tester);

      await tester.scrollUntilVisible(
        find.text('Item 20'),
        200,
        scrollable: pageScroll,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Lists', () {
    Future<void> expand(WidgetTester tester) async {
      await tester.tap(find.byTooltip(AgendaSection.expandTooltip));
      await tester.pumpAndSettle();
    }

    Finder tile(Key key) => find.byKey(key);

    Future<void> openTile(WidgetTester tester, Key key) async {
      await tester.scrollUntilVisible(tile(key), 200, scrollable: pageScroll);
      // Clear of the add button.
      await tester.ensureVisible(tile(key));
      await tester.pumpAndSettle();
      await tester.tap(tile(key));
      await tester.pumpAndSettle();
    }

    testWidgets('tiles for All, Completed, Scheduled, and Add list sit two '
        'to a row, with counts of what is left', (tester) async {
      final app = Harness();
      await app.service.save(const AgendaItem(title: 'Someday'));
      await app.service.save(
        AgendaItem(title: 'Tomorrow thing', date: DateTime(2026, 9, 15)),
      );
      await app.service.save(
        AgendaItem(title: 'Done', date: monday, completed: true),
      );
      await app.pump(tester);
      await expand(tester);

      final all = tile(AgendaListTiles.smartKeyFor(SmartList.all));
      final completed = tile(AgendaListTiles.smartKeyFor(SmartList.completed));
      final scheduled = tile(AgendaListTiles.smartKeyFor(SmartList.scheduled));
      final addList = tile(AgendaListTiles.addListKey);
      await tester.scrollUntilVisible(addList, 200, scrollable: pageScroll);
      expect(tester.getTopLeft(all).dy, tester.getTopLeft(completed).dy);
      expect(
        tester.getTopLeft(all).dx,
        lessThan(tester.getTopLeft(completed).dx),
      );
      expect(tester.getTopLeft(scheduled).dy, tester.getTopLeft(addList).dy);
      expect(
        tester.getTopLeft(scheduled).dy,
        greaterThan(tester.getTopLeft(all).dy),
      );
      expect(
        find.descendant(of: all, matching: find.text('2')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: scheduled, matching: find.text('1')),
        findsOneWidget,
      );
    });

    testWidgets('Scheduled groups what is left by when it is due', (
      tester,
    ) async {
      final app = Harness();
      for (final (title, date) in [
        ('Late', DateTime(2026, 9, 10)),
        ('Now', monday),
        ('Soon', DateTime(2026, 9, 15)),
        ('This month', DateTime(2026, 9, 25)),
        ('Next month', DateTime(2026, 10, 3)),
        ('Next year', DateTime(2027, 1, 5)),
      ]) {
        await app.service.save(AgendaItem(title: title, date: date));
      }
      await app.service.save(const AgendaItem(title: 'Undated'));
      await app.service.save(
        AgendaItem(title: 'Finished', date: monday, completed: true),
      );
      await app.pump(tester);
      await expand(tester);
      await openTile(tester, AgendaListTiles.smartKeyFor(SmartList.scheduled));

      expect(find.byType(AgendaListPage), findsOneWidget);
      final order = [
        'Scheduled',
        'Overdue',
        'Late',
        'Today',
        'Now',
        'Tomorrow',
        'Soon',
        'Wed, Sep 16', // Empty days of the week still show.
        'Sun, Sep 20',
        'Rest of September',
        'This month',
        'October',
        'Next month',
        'January 2027',
        'Next year',
      ];
      for (var i = 1; i < order.length; i++) {
        await tester.scrollUntilVisible(find.text(order[i]), 100);
      }
      // Each later text is further down the (scrolled) page.
      final page = find.byType(AgendaListPage);
      double y(String text) => tester
          .getTopLeft(find.descendant(of: page, matching: find.text(text)))
          .dy;
      expect(y('Next month'), lessThan(y('January 2027')));
      expect(y('January 2027'), lessThan(y('Next year')));
      expect(find.text('Undated'), findsNothing);
      expect(find.text('Finished'), findsNothing);

      await tester.scrollUntilVisible(find.text('Overdue'), -100);
      expect(y('Overdue'), lessThan(y('Late')));
      expect(y('Late'), lessThan(y('Today')));
      expect(y('Today'), lessThan(y('Now')));
      expect(y('Now'), lessThan(y('Tomorrow')));
    });

    testWidgets('All shows what is left, including undated items; '
        'Completed shows what is done', (tester) async {
      final app = Harness();
      await app.service.save(const AgendaItem(title: 'Undated'));
      await app.service.save(AgendaItem(title: 'Open', date: monday));
      await app.service.save(
        AgendaItem(title: 'Finished', date: monday, completed: true),
      );
      await app.pump(tester);
      await expand(tester);

      await openTile(tester, AgendaListTiles.smartKeyFor(SmartList.all));
      expect(find.text('No date'), findsWidgets);
      expect(find.text('Undated'), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);
      expect(find.text('Finished'), findsNothing);
      expect(find.text('Tomorrow'), findsNothing); // No empty days here.

      await tester.pageBack();
      await tester.pumpAndSettle();
      await openTile(tester, AgendaListTiles.smartKeyFor(SmartList.completed));
      expect(find.text('Finished'), findsOneWidget);
      expect(find.text('Open'), findsNothing);

      // Unticking it there takes it off the Completed list.
      await tester.tap(find.byTooltip('Mark not done'));
      await tester.pumpAndSettle();
      expect(find.text('Finished'), findsNothing);
    });

    testWidgets('a named list can be added, filled, edited, and deleted', (
      tester,
    ) async {
      final app = Harness();
      await app.pump(tester);
      await expand(tester);

      await openTile(tester, AgendaListTiles.addListKey);
      await tester.enterText(find.byKey(AgendaListEditor.nameKey), 'Groceries');
      await tester.tap(find.byTooltip(AgendaListEditor.colorTooltip(3)));
      await tester.pump();
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      final list = (await app.service.watchLists().first).single;
      expect(list.name, 'Groceries');
      expect(list.colorIndex, 3);

      await openTile(tester, AgendaListTiles.listKeyFor(list.id!));
      expect(find.text(AgendaListPage.emptyText), findsOneWidget);
      await tester.tap(find.byTooltip(AgendaListPage.addTooltip));
      await tester.pumpAndSettle();
      await tester.enterText(titleField, 'Milk');
      await save(tester);
      final milk = (await app.store.watchAll().first).single;
      expect(milk.listId, list.id);
      expect(milk.date, isNull); // Added to the list, not to a day.
      expect(find.text('Milk'), findsOneWidget);
      expect(find.text('No date'), findsOneWidget);

      await tester.tap(find.byTooltip(AgendaListPage.menuTooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit list'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(AgendaListEditor.nameKey), 'Shopping');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Shopping'), findsOneWidget); // The page's title.

      await tester.tap(find.byTooltip(AgendaListPage.menuTooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete list'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.byType(AgendaListPage), findsNothing);
      expect(await app.service.watchLists().first, isEmpty);
      expect((await app.store.get(milk.id!))!.listId, isNull); // Kept.
    });

    testWidgets('the List chip puts an item in a list, a new one, or none', (
      tester,
    ) async {
      final app = Harness();
      final work = await app.service.saveList(const AgendaList(name: 'Work'));
      await app.pump(tester);
      await openAdd(tester);
      await tester.enterText(titleField, 'Report');

      await tester.tap(chip(AgendaItemSheet.listTooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Work'));
      await tester.pumpAndSettle();
      expect(find.text('Work'), findsOneWidget); // On the chip.
      await save(tester);
      final report = (await app.itemsOn(monday)).single;
      expect(report.listId, work.id);

      await tester.tap(find.text('Report'));
      await tester.pumpAndSettle();
      await tester.tap(chip(AgendaItemSheet.listTooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AgendaItemSheet.newListText));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(AgendaListEditor.nameKey), 'Errands');
      await tester.pump(); // Let Create react to the name.
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(find.text('Errands'), findsOneWidget);
      await save(tester);
      final errands = (await app.service.watchLists().first).last;
      expect((await app.store.get(report.id!))!.listId, errands.id);

      await tester.tap(find.text('Report'));
      await tester.pumpAndSettle();
      await tester.tap(chip(AgendaItemSheet.clearListTooltip));
      await tester.pump();
      await save(tester);
      expect((await app.store.get(report.id!))!.listId, isNull);
    });

    testWidgets('an undated item in a list still shows on Today', (
      tester,
    ) async {
      final app = Harness();
      final list = await app.service.saveList(const AgendaList(name: 'Home'));
      await app.service.save(AgendaItem(title: 'Fix tap', listId: list.id));
      await app.pump(tester);

      expect(find.text('Fix tap'), findsOneWidget);
    });
  });
}
