import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kairos/main.dart';
import 'package:kairos_canvas/kairos_canvas.dart';
import 'package:kairos_core/kairos_core.dart';

// Monday, September 14, 2026.
DateTime fixedNow() => DateTime(2026, 9, 14, 9, 30);
final monday = DateTime(2026, 9, 14);

final card = find.byType(DailyNoteSection);
final page = find.byType(DailyNotePage);
Finder inCard(Finder what) => find.descendant(of: card, matching: what);
Finder inPage(Finder what) => find.descendant(of: page, matching: what);

DailyNoteController controllerOf(WidgetTester tester) =>
    tester.widget<DailyNoteSection>(card).controller;

Future<void> drag(WidgetTester tester, Offset from, Offset by) async {
  final gesture = await tester.startGesture(from);
  for (var i = 1; i <= 10; i++) {
    await gesture.moveTo(from + by * (i / 10));
    await tester.pump();
  }
  await gesture.up();
  await tester.pump();
}

Future<void> expand(WidgetTester tester) async {
  await tester.tap(find.byTooltip(DailyNoteSection.expandTooltip));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('expand opens the full canvas with every tool', (tester) async {
    await tester.pumpWidget(
      KairosApp(now: fixedNow, pickImage: () async => null),
    );
    await tester.pumpAndSettle();

    // The card offers the small set only.
    expect(inCard(find.byTooltip(CanvasTool.rectangle.tooltip)), findsNothing);
    expect(inCard(find.byTooltip(CanvasTool.pencil.tooltip)), findsOneWidget);

    await expand(tester);

    expect(page, findsOneWidget);
    for (final tool in CanvasTool.values) {
      expect(
        inPage(find.byTooltip(tool.tooltip)),
        findsOneWidget,
        reason: '$tool',
      );
    }
    expect(inPage(find.byTooltip(DailyNoteEditor.undoTooltip)), findsOneWidget);
    expect(inPage(find.byTooltip(DailyNoteEditor.menuTooltip)), findsOneWidget);
  });

  testWidgets('without an image picker there is no image tool', (tester) async {
    await tester.pumpWidget(const KairosApp(now: fixedNow));
    await tester.pumpAndSettle();
    await expand(tester);

    expect(inPage(find.byTooltip(CanvasTool.image.tooltip)), findsNothing);
  });

  testWidgets('drawing full screen shows on the card, all of it in view', (
    tester,
  ) async {
    await tester.pumpWidget(const KairosApp(now: fixedNow));
    await tester.pumpAndSettle();
    await expand(tester);

    await tester.tap(inPage(find.byTooltip(CanvasTool.rectangle.tooltip)));
    await tester.pump();
    await drag(tester, const Offset(100, 200), const Offset(300, 200));
    await tester.tap(inPage(find.byTooltip(CanvasTool.ellipse.tooltip)));
    await tester.pump();
    await drag(tester, const Offset(150, 450), const Offset(200, 100));

    await tester.binding.handlePopRoute(); // Android Back.
    await tester.pumpAndSettle();

    expect(page, findsNothing);
    final canvas = controllerOf(tester).canvas;
    expect(
      [for (final e in canvas.elements) e.type],
      [ElementType.rectangle, ElementType.ellipse],
    );
    // The card shows everything that was drawn.
    final editor = tester.state<DailyNoteEditorState>(
      inCard(find.byType(DailyNoteEditor)),
    );
    final (scroll, zoom) = editor.viewport;
    final cardSize = tester.getSize(inCard(find.byType(DailyNoteEditor)));
    final bounds = boundsOf(canvas.elements)!;
    expect((bounds.left - scroll.dx) * zoom, greaterThanOrEqualTo(0));
    expect(
      (bounds.right - scroll.dx) * zoom,
      lessThanOrEqualTo(cardSize.width),
    );
    expect(
      (bounds.bottom - scroll.dy) * zoom,
      lessThanOrEqualTo(cardSize.height),
    );
  });

  testWidgets('each day has its own note, kept when coming back', (
    tester,
  ) async {
    await tester.pumpWidget(const KairosApp(now: fixedNow));
    await tester.pumpAndSettle();
    await tester.ensureVisible(card); // Further down the page.
    await tester.pumpAndSettle();
    await tester.tap(inCard(find.byTooltip(CanvasTool.pencil.tooltip)));
    await tester.pump();
    final surface = tester.getCenter(
      inCard(find.byKey(DailyNoteEditor.surfaceKey)),
    );
    await drag(tester, surface, const Offset(60, 20));
    expect(controllerOf(tester).canvas.elements, hasLength(1));

    await tester.ensureVisible(find.byTooltip('Next day')); // Back up.
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next day'));
    await tester.pumpAndSettle();
    expect(controllerOf(tester).canvas.isBlank, isTrue);

    await tester.tap(find.byTooltip('Previous day'));
    await tester.pumpAndSettle();
    expect(
      controllerOf(tester).canvas.elements.single.type,
      ElementType.freedraw,
    );
  });

  testWidgets('notes are saved to the store and read back on the next start', (
    tester,
  ) async {
    final store = InMemoryDailyNoteStore();
    await tester.pumpWidget(KairosApp(now: fixedNow, notes: store));
    await tester.pumpAndSettle();
    await tester.ensureVisible(card); // Further down the page.
    await tester.pumpAndSettle();
    await tester.tap(inCard(find.byTooltip(CanvasTool.pencil.tooltip)));
    await tester.pump();
    await drag(
      tester,
      tester.getCenter(inCard(find.byKey(DailyNoteEditor.surfaceKey))),
      const Offset(60, 20),
    );
    await controllerOf(tester).flush();
    expect((await store.load(monday)).elements, hasLength(1));

    // A fresh app on the same store.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(KairosApp(now: fixedNow, notes: store));
    await tester.pumpAndSettle();
    expect(controllerOf(tester).canvas.elements, hasLength(1));
  });

  group('On the scrolling home page', () {
    double cardTop(WidgetTester tester) => tester.getTopLeft(card).dy;

    testWidgets('with a tool chosen, a vertical drag on the card draws and '
        'the page stays put', (tester) async {
      await tester.pumpWidget(const KairosApp(now: fixedNow));
      await tester.pumpAndSettle();
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      await tester.tap(inCard(find.byTooltip(CanvasTool.pencil.tooltip)));
      await tester.pump();
      final top = cardTop(tester);

      final surface = tester.getRect(
        inCard(find.byKey(DailyNoteEditor.surfaceKey)),
      );
      await drag(
        tester,
        surface.topCenter + const Offset(0, 60),
        const Offset(0, 120),
      );
      await tester.pumpAndSettle();

      expect(controllerOf(tester).canvas.elements, hasLength(1));
      expect(cardTop(tester), top);
    });

    testWidgets('with no tool, a vertical drag on the card scrolls the page', (
      tester,
    ) async {
      await tester.pumpWidget(const KairosApp(now: fixedNow));
      await tester.pumpAndSettle();
      final top = cardTop(tester);

      final surface = tester.getRect(
        inCard(find.byKey(DailyNoteEditor.surfaceKey)),
      );
      // A quick swipe: its first movement is already well past both the
      // page's and the canvas's thresholds, as on a real phone.
      final gesture = await tester.startGesture(
        surface.topCenter + const Offset(0, 30),
      );
      await gesture.moveBy(const Offset(0, -60));
      await tester.pump();
      await gesture.moveBy(const Offset(0, -90));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(cardTop(tester), lessThan(top));
      expect(controllerOf(tester).canvas.isBlank, isTrue);
    });
  });
}
