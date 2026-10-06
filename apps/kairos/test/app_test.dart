import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kairos_agenda_ui/kairos_agenda_ui.dart';
import 'package:kairos_canvas/kairos_canvas.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_widgets/kairos_widgets.dart';
import 'package:kairos/main.dart';
import 'package:kairos/src/daily_view.dart';
import 'package:kairos/src/day_header.dart';

// Monday, September 14, 2026.
DateTime fixedNow() => DateTime(2026, 9, 14, 9, 30);

/// The home page's Daily Note card.
final noteCard = find.byType(DailyNoteSection);

/// The card's [what] (e.g. a tool button found by tooltip).
Finder inCard(Finder what) => find.descendant(of: noteCard, matching: what);

/// The texts written on the shown day's Daily Note, in order.
String noteText(WidgetTester tester) => [
  for (final element
      in tester.widget<DailyNoteSection>(noteCard).controller.canvas.elements)
    if (element.type == ElementType.text) element.text,
].join('\n');

/// Writes [text] on the shown day's Daily Note with the card's text tool.
Future<void> writeNote(WidgetTester tester, String text) async {
  await tester.pump(); // Let the note load.
  // The card is further down the scrolling page.
  await tester.ensureVisible(noteCard);
  await tester.pumpAndSettle();
  await tester.tap(inCard(find.byTooltip(CanvasTool.text.tooltip)));
  await tester.pump();
  await tester.tapAt(
    tester.getCenter(inCard(find.byKey(DailyNoteEditor.surfaceKey))),
  );
  await tester.pump();
  await tester.enterText(find.byKey(DailyNoteEditor.textEditorKey), text);
  // Choosing another tool finishes the text.
  await tester.tap(inCard(find.byTooltip(CanvasTool.select.tooltip)));
  await tester.pump();
  // Back up to the day's header.
  await tester.ensureVisible(find.byKey(DayHeader.dateButtonKey));
  await tester.pumpAndSettle();
}

void main() {
  Future<void> pumpKairos(WidgetTester tester) =>
      tester.pumpWidget(const KairosApp(now: fixedNow));

  final dateButton = find.byKey(DayHeader.dateButtonKey);

  /// Day [day] in the open date picker (not, e.g., the "go to today" icon).
  Finder pickerDay(String day) => find.descendant(
    of: find.byType(DatePickerDialog),
    matching: find.text(day),
  );

  /// Opens the date picker from the pill and picks [day] of the shown month.
  Future<void> pickDay(WidgetTester tester, String day) async {
    await tester.tap(dateButton);
    await tester.pumpAndSettle();
    await tester.tap(pickerDay(day));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  testWidgets('Kairos launches into the Daily View', (tester) async {
    await pumpKairos(tester);

    expect(find.byType(DailyView), findsOneWidget);
  });

  testWidgets('Daily View shows today, Agenda, and Daily Note', (tester) async {
    await pumpKairos(tester);

    expect(find.text('Mon, Sep 14'), findsOneWidget);
    expect(find.text('Agenda'), findsOneWidget);
    expect(find.text('Nothing planned for this day.'), findsOneWidget);
    expect(find.text('Daily Note'), findsOneWidget);
    expect(inCard(find.byType(DailyNoteEditor)), findsOneWidget);
    expect(find.byTooltip(DailyNoteSection.expandTooltip), findsOneWidget);
  });

  group('Home page header', () {
    testWidgets('the date heading and section titles use the heading font', (
      tester,
    ) async {
      await pumpKairos(tester);

      for (final text in ['Mon, Sep 14', 'Agenda', 'Daily Note']) {
        final style = tester.widget<Text>(find.text(text)).style!;
        expect(style.fontFamily, KairosText.family);
        expect(style.fontWeight, FontWeight.w700);
      }
    });

    testWidgets('the pill is the brand accent and enabled on every day', (
      tester,
    ) async {
      await pumpKairos(tester);

      for (final step in ['Previous day', 'Next day', 'Next day']) {
        final button = tester.widget<TextButton>(dateButton);
        expect(button.onPressed, isNotNull);
        expect(button.style!.backgroundColor!.resolve({}), KairosColors.accent);
        await tester.tap(find.byTooltip(step));
        await tester.pump();
      }
    });

    testWidgets('the date picker lives in the pill only', (tester) async {
      await pumpKairos(tester);

      expect(find.byTooltip('Pick a date'), findsOneWidget);
      expect(
        find.ancestor(of: dateButton, matching: find.byTooltip('Pick a date')),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.calendar_month_outlined), findsNothing);
    });

    testWidgets('the date picker jumps to the chosen day', (tester) async {
      await pumpKairos(tester);
      await writeNote(tester, 'Kept');

      await tester.tap(find.byTooltip('Pick a date'));
      await tester.pumpAndSettle();
      await tester.tap(pickerDay('20'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.text('Sun, Sep 20'), findsOneWidget);
      expect(noteText(tester), isEmpty);

      await pickDay(tester, '14');
      expect(find.text('Mon, Sep 14'), findsOneWidget);
      expect(noteText(tester), 'Kept');
    });

    testWidgets('cancelling the date picker keeps the day', (tester) async {
      await pumpKairos(tester);

      await tester.tap(find.byTooltip('Pick a date'));
      await tester.pumpAndSettle();
      await tester.tap(pickerDay('20'));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Mon, Sep 14'), findsOneWidget);
    });
  });

  testWidgets('Next and previous day change the displayed date', (
    tester,
  ) async {
    await pumpKairos(tester);

    await tester.tap(find.byTooltip('Next day'));
    await tester.pump();
    expect(find.text('Tue, Sep 15'), findsOneWidget);

    await tester.tap(find.byTooltip('Previous day'));
    await tester.tap(find.byTooltip('Previous day'));
    await tester.pump();
    expect(find.text('Sun, Sep 13'), findsOneWidget);
  });

  testWidgets('The pill names the day relative to today', (tester) async {
    await pumpKairos(tester); // Mon, Sep 14 2026.
    Finder pill(String label) => find.descendant(
      of: find.byKey(DayHeader.dateButtonKey),
      matching: find.text(label),
    );
    Future<void> move(String tooltip, [int times = 1]) async {
      for (var i = 0; i < times; i++) {
        await tester.tap(find.byTooltip(tooltip));
      }
      await tester.pump();
    }

    expect(pill('Today'), findsOneWidget);
    await move('Previous day');
    expect(pill('Yesterday'), findsOneWidget);
    await move('Previous day');
    expect(pill('Sep 12'), findsOneWidget);
    await move('Next day', 3);
    expect(pill('Tomorrow'), findsOneWidget);
    await move('Next day');
    expect(pill('Sep 16'), findsOneWidget);

    await pickDay(tester, '14');
    expect(pill('Today'), findsOneWidget);
  });

  testWidgets('The pill adds the year outside the current year', (
    tester,
  ) async {
    await tester.pumpWidget(KairosApp(now: () => DateTime(2026, 12, 31)));

    await tester.tap(find.byTooltip('Next day'));
    await tester.tap(find.byTooltip('Next day'));
    await tester.pump();

    expect(
      find.descendant(
        of: find.byKey(DayHeader.dateButtonKey),
        matching: find.text('Jan 2, 2027'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('The pill keeps its width as the label changes', (tester) async {
    await pumpKairos(tester);
    final todayWidth = tester.getSize(find.byKey(DayHeader.dateButtonKey));

    await tester.tap(find.byTooltip('Previous day'));
    await tester.pump();

    expect(
      tester.getSize(find.byKey(DayHeader.dateButtonKey)).width,
      todayWidth.width,
    );
  });

  group('Agenda header actions', () {
    final add = find.byTooltip(AgendaSection.addTooltip);
    final expand = find.byTooltip(AgendaSection.expandTooltip);

    IconButton buttonOf(WidgetTester tester, Finder tooltip) =>
        tester.widget<IconButton>(
          find.ancestor(of: tooltip, matching: find.byType(IconButton)).first,
        );

    testWidgets('add and expand sit on the Agenda title line, right side', (
      tester,
    ) async {
      await pumpKairos(tester);

      final title = tester.getRect(find.text('Agenda'));
      for (final button in [add, expand]) {
        final rect = tester.getRect(button);
        expect(rect.center.dy, closeTo(title.center.dy, 12));
        expect(rect.left, greaterThan(title.left));
      }
      expect(tester.getRect(add).right, lessThan(tester.getRect(expand).left));
    });

    testWidgets('both buttons are red with white icons', (tester) async {
      await pumpKairos(tester);

      for (final button in [add, expand]) {
        final style = buttonOf(tester, button).style!;
        for (final states in [
          <WidgetState>{},
          {WidgetState.disabled},
        ]) {
          expect(style.backgroundColor!.resolve(states), KairosColors.accent);
          expect(style.foregroundColor!.resolve(states), Colors.white);
        }
      }
      expect(
        find.descendant(of: add, matching: find.byIcon(Icons.add)),
        findsOneWidget,
      );
    });

    testWidgets('add is enabled', (tester) async {
      await pumpKairos(tester);

      expect(buttonOf(tester, add).onPressed, isNotNull);
    });

    testWidgets('expand opens the Agenda page; Back returns to the day as '
        'it was', (tester) async {
      await pumpKairos(tester);
      await writeNote(tester, 'Kept');
      expect(
        tester
            .widget<FullscreenToggleIcon>(
              find.descendant(
                of: expand,
                matching: find.byType(FullscreenToggleIcon),
              ),
            )
            .expanded,
        isFalse,
      );

      await tester.tap(expand);
      await tester.pumpAndSettle();

      expect(find.byType(AgendaPage), findsOneWidget);
      expect(find.text('Daily Note'), findsNothing);
      expect(find.byType(FullscreenToggleIcon), findsNothing);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Daily Note'), findsOneWidget);
      expect(noteText(tester), 'Kept');
    });

    testWidgets('the Agenda page does not overflow on a short screen', (
      tester,
    ) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(320, 480);
      addTearDown(tester.view.reset);
      await pumpKairos(tester);

      await tester.tap(expand);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });

  group('Day rollover while the app is open', () {
    final todayButton = find.byTooltip('Go to today');
    Finder todayNumber(String day) =>
        find.descendant(of: todayButton, matching: find.text(day));
    Finder pill(String label) =>
        find.descendant(of: dateButton, matching: find.text(label));

    testWidgets('at midnight, today moves on but the viewed day stays', (
      tester,
    ) async {
      var now = DateTime(2026, 9, 14, 23, 59);
      await tester.pumpWidget(KairosApp(now: () => now));
      await writeNote(tester, 'Late night note');
      expect(todayNumber('14'), findsOneWidget);
      expect(pill('Today'), findsOneWidget);

      now = DateTime(2026, 9, 15, 0, 0, 30);
      await tester.pump(const Duration(minutes: 1, seconds: 1));

      expect(todayNumber('15'), findsOneWidget);
      expect(pill('Yesterday'), findsOneWidget);
      expect(find.text('Mon, Sep 14'), findsOneWidget);
      expect(noteText(tester), 'Late night note');

      await tester.tap(todayButton);
      await tester.pump();
      expect(find.text('Tue, Sep 15'), findsOneWidget);
      expect(pill('Today'), findsOneWidget);
    });

    testWidgets('keeps refreshing on later midnights', (tester) async {
      var now = DateTime(2026, 9, 14, 23, 59);
      await tester.pumpWidget(KairosApp(now: () => now));

      now = DateTime(2026, 9, 15, 0, 0, 30);
      await tester.pump(const Duration(minutes: 1, seconds: 1));
      expect(todayNumber('15'), findsOneWidget);

      now = DateTime(2026, 9, 16, 0, 0, 30);
      await tester.pump(const Duration(days: 1));
      expect(todayNumber('16'), findsOneWidget);
    });

    testWidgets('returning to the app picks up a new day', (tester) async {
      var now = DateTime(2026, 9, 14, 22);
      await tester.pumpWidget(KairosApp(now: () => now));
      expect(todayNumber('14'), findsOneWidget);

      void moveTo(List<AppLifecycleState> states) {
        for (final state in states) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
      }

      // To the background, as Android does it.
      moveTo(const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]);
      // The day changes while in the background (before the timer is due).
      now = DateTime(2026, 9, 15, 8);
      moveTo(const [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      await tester.pump();

      expect(todayNumber('15'), findsOneWidget);
      expect(pill('Yesterday'), findsOneWidget);
    });

    testWidgets('the date pill\'s text is white', (tester) async {
      await pumpKairos(tester);

      final style = tester.widget<TextButton>(dateButton).style!;
      expect(style.foregroundColor!.resolve({}), Colors.white);
    });
  });

  group('Go to today button', () {
    final todayButton = find.byTooltip('Go to today');

    testWidgets('sits at the top right and shows today\'s day', (tester) async {
      await pumpKairos(tester); // Mon, Sep 14 2026.

      expect(todayButton, findsOneWidget);
      expect(
        find.descendant(of: todayButton, matching: find.text('14')),
        findsOneWidget,
      );
      // Right of the date pill.
      expect(
        tester.getCenter(todayButton).dx,
        greaterThan(tester.getRect(dateButton).right),
      );
    });

    testWidgets('returns to today from another day, keeping that day\'s '
        'note', (tester) async {
      await pumpKairos(tester);
      await writeNote(tester, 'Kept');
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byTooltip('Next day'));
      }
      await tester.pump();
      expect(find.text('Thu, Sep 17'), findsOneWidget);
      // Still shows today's day, not the viewed one.
      expect(
        find.descendant(of: todayButton, matching: find.text('14')),
        findsOneWidget,
      );

      await tester.tap(todayButton);
      await tester.pump();

      expect(find.text('Mon, Sep 14'), findsOneWidget);
      expect(noteText(tester), 'Kept');
    });

    testWidgets('returns to today from a picked date in another year', (
      tester,
    ) async {
      await tester.pumpWidget(KairosApp(now: () => DateTime(2026, 12, 31)));
      await tester.tap(find.byTooltip('Next day'));
      await tester.pump();
      expect(find.text('Fri, Jan 1, 2027'), findsOneWidget);

      await tester.tap(todayButton);
      await tester.pump();

      expect(find.text('Thu, Dec 31'), findsOneWidget);
    });
  });

  testWidgets('Navigation crosses month and year boundaries', (tester) async {
    await tester.pumpWidget(KairosApp(now: () => DateTime(2026, 12, 31)));

    await tester.tap(find.byTooltip('Next day'));
    await tester.pump();
    expect(find.text('Fri, Jan 1, 2027'), findsOneWidget);
  });

  testWidgets('The date picker returns to today', (tester) async {
    await pumpKairos(tester);

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byTooltip('Previous day'));
    }
    await tester.pump();
    expect(find.text('Fri, Sep 11'), findsOneWidget);

    await pickDay(tester, '14');
    expect(find.text('Mon, Sep 14'), findsOneWidget);
  });
}
