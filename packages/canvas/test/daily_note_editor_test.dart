import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kairos_canvas/kairos_canvas.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_widgets/kairos_widgets.dart';

final day = DateTime(2026, 9, 14);

/// A full-screen (or [compact]) editor on an in-memory store.
class Harness {
  Harness({CanvasState? stored}) {
    if (stored != null) store.save(day, stored);
  }

  final store = InMemoryDailyNoteStore();
  late final controller = DailyNoteController(store: store, day: day);
  final picked = <String>[];
  String? nextImage = '/images/a.png';

  /// Touches the editor reported holding (when [pump]ed embedded).
  final held = <bool>[];

  Future<void> pump(
    WidgetTester tester, {
    bool compact = false,
    bool embedded = false,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildKairosTheme(),
        home: Scaffold(
          body: DailyNoteEditor(
            controller: controller,
            compact: compact,
            onTouchHeld: embedded ? held.add : null,
            pickImage: () async {
              final image = nextImage;
              if (image != null) picked.add(image);
              return image;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  CanvasState get canvas => controller.canvas;
  List<CanvasElement> get elements => canvas.elements;

  DailyNoteEditorState editor(WidgetTester tester) =>
      tester.state<DailyNoteEditorState>(find.byType(DailyNoteEditor));

  /// Where canvas point [point] is on screen.
  Offset screen(WidgetTester tester, CanvasPoint point) {
    final (scroll, zoom) = editor(tester).viewport;
    return Offset((point.x - scroll.dx) * zoom, (point.y - scroll.dy) * zoom);
  }

  /// The canvas point at screen position [offset].
  CanvasPoint canvasAt(WidgetTester tester, Offset offset) {
    final (scroll, zoom) = editor(tester).viewport;
    return CanvasPoint(
      offset.dx / zoom + scroll.dx,
      offset.dy / zoom + scroll.dy,
    );
  }
}

Finder tool(CanvasTool tool) => find.byTooltip(tool.tooltip);

Future<void> choose(WidgetTester tester, CanvasTool which) async {
  await tester.tap(tool(which));
  await tester.pump();
}

/// Drags from [from] by [by] in small steps, like a finger.
Future<void> drag(WidgetTester tester, Offset from, Offset by) async {
  final gesture = await tester.startGesture(from);
  for (var i = 1; i <= 10; i++) {
    await gesture.moveTo(from + by * (i / 10));
    await tester.pump();
  }
  await gesture.up();
  await tester.pump();
}

Matcher near(double value) => closeTo(value, 1.5);

void main() {
  group('Drawing', () {
    testWidgets('dragging with a shape tool draws that shape where dragged', (
      tester,
    ) async {
      final app = Harness();
      await app.pump(tester);

      await choose(tester, CanvasTool.rectangle);
      const from = Offset(100, 200);
      await drag(tester, from, const Offset(150, 80));

      final rect = app.elements.single;
      expect(rect.type, ElementType.rectangle);
      final topLeft = app.canvasAt(tester, from);
      expect(rect.x, near(topLeft.x));
      expect(rect.y, near(topLeft.y));
      expect(rect.width, near(150));
      expect(rect.height, near(80));
      // Back to moving around, with the new shape selected.
      expect(app.editor(tester).tool, isNull);
      expect(app.editor(tester).selection, {rect.id});
    });

    testWidgets('each shape tool draws its own type', (tester) async {
      final app = Harness();
      await app.pump(tester);

      for (final (which, type) in [
        (CanvasTool.diamond, ElementType.diamond),
        (CanvasTool.ellipse, ElementType.ellipse),
        (CanvasTool.line, ElementType.line),
        (CanvasTool.arrow, ElementType.arrow),
      ]) {
        await choose(tester, which);
        await drag(tester, const Offset(100, 300), const Offset(120, 60));
        expect(app.elements.last.type, type);
      }
      final arrow = app.elements.last;
      expect(arrow.points, hasLength(2));
      expect(arrow.endArrowhead, Arrowhead.arrow);
      expect(arrow.points.last.x, near(120));
      expect(arrow.points.last.y, near(60));
    });

    testWidgets('a tiny drag draws nothing', (tester) async {
      final app = Harness();
      await app.pump(tester);
      await choose(tester, CanvasTool.rectangle);

      await drag(tester, const Offset(100, 300), const Offset(2, 2));

      expect(app.canvas.isBlank, isTrue);
    });

    testWidgets('the keep-tool lock keeps drawing with the same tool', (
      tester,
    ) async {
      final app = Harness();
      await app.pump(tester);
      await tester.tap(find.byTooltip(DailyNoteEditor.keepToolTooltip));
      await choose(tester, CanvasTool.ellipse);

      await drag(tester, const Offset(60, 200), const Offset(60, 60));
      await drag(tester, const Offset(200, 200), const Offset(60, 60));

      expect(app.elements, hasLength(2));
      expect(app.editor(tester).tool, CanvasTool.ellipse);
    });

    testWidgets('the pencil draws a smooth stroke; a tap makes a dot', (
      tester,
    ) async {
      final app = Harness();
      await app.pump(tester);
      await choose(tester, CanvasTool.pencil);

      await drag(tester, const Offset(100, 300), const Offset(100, 50));
      final stroke = app.elements.single;
      expect(stroke.type, ElementType.freedraw);
      expect(stroke.points.length, greaterThan(5));
      // Stored with its points starting at its corner.
      expect(stroke.points.first, CanvasPoint.zero);
      expect(stroke.width, near(100));

      await tester.tapAt(const Offset(300, 500));
      await tester.pump();
      expect(app.elements.last.points, hasLength(1));
      expect(app.editor(tester).tool, CanvasTool.pencil);
    });

    testWidgets('the text tool writes Excalifont text where tapped', (
      tester,
    ) async {
      final app = Harness();
      await app.pump(tester);
      await choose(tester, CanvasTool.text);

      await tester.tapAt(const Offset(120, 300));
      await tester.pump();
      final field = find.byKey(DailyNoteEditor.textEditorKey);
      expect(field, findsOneWidget);
      await tester.enterText(field, 'Hello\nworld');
      await choose(tester, CanvasTool.select); // Finishes the text.

      final text = app.elements.single;
      expect(text.type, ElementType.text);
      expect(text.text, 'Hello\nworld');
      expect(text.height, greaterThan(text.fontSize * 2)); // Two lines.
      expect(find.byKey(DailyNoteEditor.textEditorKey), findsNothing);
      expect(
        KairosText.hand(20).fontFamily,
        'packages/kairos_widgets/Excalifont',
      );
    });

    testWidgets('text left empty is not kept', (tester) async {
      final app = Harness();
      await app.pump(tester);
      await choose(tester, CanvasTool.text);

      await tester.tapAt(const Offset(120, 300));
      await tester.pump();
      await choose(tester, CanvasTool.select);

      expect(app.canvas.isBlank, isTrue);
      expect(app.controller.canUndo, isFalse);
    });

    testWidgets('tapping selected text again edits it', (tester) async {
      final app = Harness(
        stored: CanvasState([
          const CanvasElement(
            id: 'el-1',
            type: ElementType.text,
            x: 0,
            y: 0,
            width: 80,
            height: 30,
            text: 'Old',
          ),
        ]),
      );
      await app.pump(tester);
      final at = app.screen(tester, const CanvasPoint(20, 15));

      await tester.tapAt(at);
      await tester.pump();
      expect(find.byKey(DailyNoteEditor.textEditorKey), findsNothing);
      await tester.tapAt(at);
      await tester.pump();
      await tester.enterText(find.byKey(DailyNoteEditor.textEditorKey), 'New');
      await tester.tapAt(const Offset(350, 600)); // Elsewhere.
      await tester.pump();

      expect(app.elements.single.text, 'New');
    });

    testWidgets('the image tool places the picked image in view', (
      tester,
    ) async {
      final app = Harness();
      await app.pump(tester);

      await choose(tester, CanvasTool.image);
      // Reading the (missing) file is real I/O.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();

      final image = app.elements.single;
      expect(image.type, ElementType.image);
      expect(image.imagePath, '/images/a.png');
      final center = app.screen(tester, image.center);
      expect(center.dx, near(200));
      expect(app.editor(tester).selection, {image.id});
    });
  });

  group('Selecting and arranging', () {
    CanvasState twoBoxes() => CanvasState([
      const CanvasElement(
        id: 'el-1',
        type: ElementType.rectangle,
        x: 0,
        y: 0,
        width: 100,
        height: 100,
      ),
      const CanvasElement(
        id: 'el-2',
        type: ElementType.rectangle,
        x: 200,
        y: 0,
        width: 100,
        height: 100,
      ),
    ]);

    testWidgets('tap selects; dragging moves as one undo step', (tester) async {
      final app = Harness(stored: twoBoxes());
      await app.pump(tester);
      final first = app.screen(tester, const CanvasPoint(50, 50));

      await tester.tapAt(first);
      await tester.pump();
      expect(app.editor(tester).selection, {'el-1'});

      final (_, zoom) = app.editor(tester).viewport;
      await drag(tester, first, const Offset(40, 30));
      final moved = app.canvas.byId('el-1')!;
      expect(moved.x, near(40 / zoom));
      expect(moved.y, near(30 / zoom));

      await tester.tap(find.byTooltip(DailyNoteEditor.undoTooltip));
      await tester.pump();
      expect(app.canvas.byId('el-1')!.x, 0);
      await tester.tap(find.byTooltip(DailyNoteEditor.redoTooltip));
      await tester.pump();
      expect(app.canvas.byId('el-1')!.x, near(40 / zoom));
    });

    testWidgets('tapping empty canvas clears the selection', (tester) async {
      final app = Harness(stored: twoBoxes());
      await app.pump(tester);
      await tester.tapAt(app.screen(tester, const CanvasPoint(50, 50)));
      await tester.pump();

      await tester.tapAt(app.screen(tester, const CanvasPoint(150, 300)));
      await tester.pump();

      expect(app.editor(tester).selection, isEmpty);
    });

    testWidgets('dragging a corner handle resizes', (tester) async {
      final app = Harness(stored: twoBoxes());
      await app.pump(tester);
      await tester.tapAt(app.screen(tester, const CanvasPoint(50, 50)));
      await tester.pump();

      final (_, zoom) = app.editor(tester).viewport;
      await drag(
        tester,
        app.screen(tester, const CanvasPoint(100, 100)),
        const Offset(30, 30),
      );

      final resized = app.canvas.byId('el-1')!;
      expect(resized.width, near(100 + 30 / zoom));
      expect((resized.x, resized.y), (0, 0));
    });

    testWidgets('dragging the round handle rotates', (tester) async {
      final app = Harness(stored: twoBoxes());
      await app.pump(tester);
      await tester.tapAt(app.screen(tester, const CanvasPoint(50, 50)));
      await tester.pump();

      final (_, zoom) = app.editor(tester).viewport;
      final handle = app.screen(tester, CanvasPoint(50, -28 / zoom));
      final center = app.screen(tester, const CanvasPoint(50, 50));
      // A quarter turn clockwise: from above the center to its right.
      final gesture = await tester.startGesture(handle);
      for (var i = 1; i <= 10; i++) {
        final angle = -1.5708 + 1.5708 * i / 10;
        final radius = (handle - center).distance;
        await gesture.moveTo(center + Offset.fromDirection(angle, radius));
        await tester.pump();
      }
      await gesture.up();
      await tester.pump();

      expect(app.canvas.byId('el-1')!.angle, closeTo(1.5708, 0.05));
    });

    testWidgets('a box drag selects what it encloses; actions apply to all', (
      tester,
    ) async {
      final app = Harness(stored: twoBoxes());
      await app.pump(tester);
      await choose(tester, CanvasTool.select);

      final from = app.screen(tester, const CanvasPoint(-20, -20));
      final to = app.screen(tester, const CanvasPoint(320, 120));
      await drag(tester, from, to - from);
      expect(app.editor(tester).selection, {'el-1', 'el-2'});

      await tester.tap(find.byTooltip(DailyNoteEditor.duplicateTooltip));
      await tester.pump();
      expect(app.elements, hasLength(4));
      expect(app.editor(tester).selection, {'el-3', 'el-4'});

      await tester.tap(find.byTooltip(DailyNoteEditor.deleteTooltip));
      await tester.pump();
      expect([for (final e in app.elements) e.id], ['el-1', 'el-2']);
    });

    testWidgets('front and back change the stacking order', (tester) async {
      final app = Harness(stored: twoBoxes());
      await app.pump(tester);
      await tester.tapAt(app.screen(tester, const CanvasPoint(50, 50)));
      await tester.pump();

      await tester.tap(find.byTooltip(DailyNoteEditor.frontTooltip));
      await tester.pump();
      expect(app.elements.last.id, 'el-1');
      await tester.tap(find.byTooltip(DailyNoteEditor.backTooltip));
      await tester.pump();
      expect(app.elements.first.id, 'el-1');
    });

    testWidgets('a locked element stays put and can\'t be deleted or erased', (
      tester,
    ) async {
      final app = Harness(stored: twoBoxes());
      await app.pump(tester);
      final first = app.screen(tester, const CanvasPoint(50, 50));
      await tester.tapAt(first);
      await tester.pump();

      await tester.tap(find.byTooltip(DailyNoteEditor.lockTooltip));
      await tester.pump();
      expect(app.canvas.byId('el-1')!.locked, isTrue);

      await drag(tester, first, const Offset(40, 0));
      expect(app.canvas.byId('el-1')!.x, 0);
      expect(enabled(tester, DailyNoteEditor.deleteTooltip), isFalse);

      await choose(tester, CanvasTool.eraser);
      await drag(
        tester,
        app.screen(tester, const CanvasPoint(50, 50)),
        app.screen(tester, const CanvasPoint(250, 50)) -
            app.screen(tester, const CanvasPoint(50, 50)),
      );
      // The unlocked box was erased; the locked one stays.
      expect([for (final e in app.elements) e.id], ['el-1']);

      await choose(tester, CanvasTool.select);
      await tester.tapAt(first);
      await tester.pump();
      await tester.tap(find.byTooltip(DailyNoteEditor.unlockTooltip));
      await tester.pump();
      expect(app.canvas.byId('el-1')!.locked, isFalse);
    });

    testWidgets('a tap with the eraser removes what it touches', (
      tester,
    ) async {
      final app = Harness(stored: twoBoxes());
      await app.pump(tester);
      await choose(tester, CanvasTool.eraser);

      await tester.tapAt(app.screen(tester, const CanvasPoint(250, 50)));
      await tester.pump();

      expect([for (final e in app.elements) e.id], ['el-1']);
    });
  });

  group('The view', () {
    testWidgets('two fingers zoom and pan; drawing then lands under the '
        'finger', (tester) async {
      final app = Harness();
      await app.pump(tester);
      final (_, zoomBefore) = app.editor(tester).viewport;

      final a = await tester.startGesture(const Offset(150, 400));
      final b = await tester.startGesture(const Offset(250, 400), pointer: 2);
      for (var i = 1; i <= 10; i++) {
        await a.moveTo(Offset(150 - 5.0 * i, 400));
        await b.moveTo(Offset(250 + 5.0 * i, 400));
        await tester.pump();
      }
      await a.up();
      await b.up();
      await tester.pump();

      final (_, zoom) = app.editor(tester).viewport;
      // Most of the spread (the start of a pinch goes to recognising it).
      expect(zoom, greaterThan(zoomBefore * 1.4));
      expect(find.text('${(zoom * 100).round()}%'), findsOneWidget);
      expect(app.canvas.isBlank, isTrue); // Zooming drew nothing.

      await choose(tester, CanvasTool.rectangle);
      await drag(tester, const Offset(100, 300), const Offset(100, 100));
      final rect = app.elements.single;
      expect(rect.width, near(100 / zoom));
      final corner = app.screen(tester, CanvasPoint(rect.x, rect.y));
      expect(corner.dx, near(100));
      expect(corner.dy, near(300));
    });

    testWidgets('with no tool chosen, one finger moves the canvas', (
      tester,
    ) async {
      final app = Harness();
      await app.pump(tester);
      expect(app.editor(tester).tool, isNull); // The default.
      final (scroll, zoom) = app.editor(tester).viewport;

      await drag(tester, const Offset(200, 400), const Offset(-100, 60));

      final (moved, _) = app.editor(tester).viewport;
      expect(moved.dx, near(scroll.dx + 100 / zoom));
      expect(moved.dy, near(scroll.dy - 60 / zoom));
      expect(app.canvas.isBlank, isTrue);
    });

    testWidgets('choosing the chosen tool again puts it down', (tester) async {
      final app = Harness();
      await app.pump(tester);

      await choose(tester, CanvasTool.pencil);
      expect(app.editor(tester).tool, CanvasTool.pencil);
      await choose(tester, CanvasTool.pencil);
      expect(app.editor(tester).tool, isNull);

      await drag(tester, const Offset(200, 400), const Offset(80, 0));
      expect(app.canvas.isBlank, isTrue); // Moved around, drew nothing.
    });

    testWidgets('with no tool, dragging a selected element moves it, and '
        'dragging elsewhere moves the canvas', (tester) async {
      final app = Harness(
        stored: CanvasState([
          const CanvasElement(
            id: 'el-1',
            type: ElementType.rectangle,
            x: 0,
            y: 0,
            width: 100,
            height: 100,
          ),
        ]),
      );
      await app.pump(tester);
      final box = app.screen(tester, const CanvasPoint(50, 50));

      // Not selected yet: the drag moves the canvas, not the box.
      await drag(tester, box, const Offset(30, 0));
      expect(app.canvas.byId('el-1')!.x, 0);

      final selectAt = app.screen(tester, const CanvasPoint(50, 50));
      await tester.tapAt(selectAt);
      await tester.pump();
      final (_, zoom) = app.editor(tester).viewport;
      await drag(tester, selectAt, const Offset(40, 0));
      expect(app.canvas.byId('el-1')!.x, near(40 / zoom));
    });

    testWidgets('an existing note opens showing all of it', (tester) async {
      final app = Harness(
        stored: CanvasState([
          const CanvasElement(
            id: 'el-1',
            type: ElementType.rectangle,
            x: 1000,
            y: 2000,
            width: 1000,
            height: 500,
          ),
        ]),
      );
      await app.pump(tester);

      final topLeft = app.screen(tester, const CanvasPoint(1000, 2000));
      final bottomRight = app.screen(tester, const CanvasPoint(2000, 2500));
      expect(topLeft.dx, greaterThanOrEqualTo(0));
      expect(bottomRight.dx, lessThanOrEqualTo(400));
    });

    testWidgets('a very spread-out note opens on its largest group that '
        'fits legibly', (tester) async {
      final app = Harness(
        stored: CanvasState([
          const CanvasElement(
            id: 'el-1',
            type: ElementType.ellipse,
            x: 0,
            y: 0,
            width: 100,
            height: 100,
          ),
          const CanvasElement(
            id: 'el-2',
            type: ElementType.rectangle,
            x: 200,
            y: 50,
            width: 100,
            height: 100,
          ),
          // A stray dot far away, drawn last.
          const CanvasElement(
            id: 'el-3',
            type: ElementType.freedraw,
            x: 8000,
            y: 3000,
            points: [CanvasPoint.zero],
          ),
        ]),
      );
      await app.pump(tester);

      final (_, zoom) = app.editor(tester).viewport;
      expect(zoom, greaterThanOrEqualTo(DailyNoteEditor.minFitZoom));
      for (final point in [
        const CanvasPoint(0, 0),
        const CanvasPoint(300, 150),
      ]) {
        final at = app.screen(tester, point);
        expect(at.dx, inInclusiveRange(0, 400));
        expect(at.dy, inInclusiveRange(0, 800));
      }
    });
  });

  group('Style', () {
    testWidgets('the style panel recolours the selection and later shapes', (
      tester,
    ) async {
      final app = Harness();
      await app.pump(tester);
      await choose(tester, CanvasTool.rectangle);
      await drag(tester, const Offset(100, 300), const Offset(100, 100));

      await tester.tap(find.byTooltip(DailyNoteEditor.styleTooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(StylePanel.strokeColorKey(3)));
      await tester.pump();
      await tester.tap(find.byKey(StylePanel.backgroundColorKey(1)));
      await tester.pump();
      await tester.tap(find.text('Solid').first);
      await tester.pump();
      await tester.tap(find.text('Sharp'));
      await tester.pump();

      final rect = app.elements.single;
      expect(rect.strokeColor, strokeColors[3]);
      expect(rect.backgroundColor, backgroundColors[1]);
      expect(rect.fillStyle, FillStyle.solid);
      expect(rect.rounded, isFalse);
      expect(app.controller.style.strokeColor, strokeColors[3]);

      tester.state<NavigatorState>(find.byType(Navigator)).pop(); // Close.
      await tester.pumpAndSettle();
      await choose(tester, CanvasTool.ellipse);
      await drag(tester, const Offset(100, 500), const Offset(80, 80));
      expect(app.elements, hasLength(2));
      expect(app.elements.last.strokeColor, strokeColors[3]);
    });

    testWidgets('only the relevant style sections show', (tester) async {
      final app = Harness();
      await app.pump(tester);
      await choose(tester, CanvasTool.arrow);
      await drag(tester, const Offset(100, 300), const Offset(100, 100));
      await tester.tap(find.byTooltip(DailyNoteEditor.styleTooltip));
      await tester.pumpAndSettle();

      expect(find.text('Arrow end'), findsOneWidget);
      expect(find.text('Background'), findsNothing);
      await tester.tap(find.text('Triangle').last);
      await tester.pump();
      expect(app.elements.single.endArrowhead, Arrowhead.triangle);
    });
  });

  group('History and saving', () {
    testWidgets('every finished change is saved; undo and redo too', (
      tester,
    ) async {
      final app = Harness();
      await app.pump(tester);
      expect(enabled(tester, DailyNoteEditor.undoTooltip), isFalse);

      await choose(tester, CanvasTool.rectangle);
      await drag(tester, const Offset(100, 300), const Offset(100, 100));
      await app.controller.flush();
      expect((await app.store.load(day)).elements, hasLength(1));
      expect(enabled(tester, DailyNoteEditor.undoTooltip), isTrue);

      await tester.tap(find.byTooltip(DailyNoteEditor.undoTooltip));
      await tester.pump();
      await app.controller.flush();
      expect((await app.store.load(day)).isBlank, isTrue);
      expect(enabled(tester, DailyNoteEditor.redoTooltip), isTrue);
    });

    testWidgets('the menu clears the canvas, which undo brings back', (
      tester,
    ) async {
      final app = Harness(
        stored: CanvasState([
          const CanvasElement(
            id: 'el-1',
            type: ElementType.ellipse,
            x: 0,
            y: 0,
            width: 50,
            height: 50,
          ),
        ]),
      );
      await app.pump(tester);

      await tester.tap(find.byTooltip(DailyNoteEditor.menuTooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear canvas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(app.canvas.isBlank, isTrue);

      await tester.tap(find.byTooltip(DailyNoteEditor.undoTooltip));
      await tester.pump();
      expect(app.elements, hasLength(1));
    });
  });

  testWidgets('the compact editor offers select, draw, text, eraser, undo, '
      'and redo', (tester) async {
    final app = Harness();
    await app.pump(tester, compact: true);

    for (final which in CanvasTool.values) {
      expect(
        tool(which),
        DailyNoteEditor.compactTools.contains(which)
            ? findsOneWidget
            : findsNothing,
        reason: which.name,
      );
    }
    expect(find.byTooltip(DailyNoteEditor.undoTooltip), findsOneWidget);
    expect(find.byTooltip(DailyNoteEditor.redoTooltip), findsOneWidget);
    expect(find.byTooltip(DailyNoteEditor.menuTooltip), findsNothing);
  });

  group('Embedded in a scrolling page', () {
    testWidgets('with no tool, one finger is left to the page; two fingers '
        'still zoom, and the editor says when it holds a touch', (
      tester,
    ) async {
      final app = Harness();
      await app.pump(tester, compact: true, embedded: true);
      final (scroll, zoom) = app.editor(tester).viewport;

      await drag(tester, const Offset(200, 300), const Offset(0, -150));
      expect(app.editor(tester).viewport, (scroll, zoom)); // Not panned.
      expect(app.held, isEmpty); // The page may scroll.

      final a = await tester.startGesture(const Offset(150, 400));
      final b = await tester.startGesture(const Offset(250, 400), pointer: 2);
      for (var i = 1; i <= 10; i++) {
        await a.moveTo(Offset(150 - 5.0 * i, 400));
        await b.moveTo(Offset(250 + 5.0 * i, 400));
        await tester.pump();
      }
      await a.up();
      await b.up();
      await tester.pump();

      final (_, zoomed) = app.editor(tester).viewport;
      expect(zoomed, greaterThan(zoom * 1.4));
      expect(app.held, [true, false]);
    });

    testWidgets('with a tool, the editor holds the touch and draws', (
      tester,
    ) async {
      final app = Harness();
      await app.pump(tester, compact: true, embedded: true);
      await choose(tester, CanvasTool.pencil);

      await drag(tester, const Offset(200, 300), const Offset(0, -150));

      expect(app.elements.single.type, ElementType.freedraw);
      expect(app.held, [true, false]);
    });
  });
}

/// Whether the button with [tooltip] can be pressed.
bool enabled(WidgetTester tester, String tooltip) =>
    tester
        .widget<InkWell>(
          find.descendant(
            of: find.byTooltip(tooltip),
            matching: find.byType(InkWell),
          ),
        )
        .onTap !=
    null;
