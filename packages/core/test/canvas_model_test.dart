import 'dart:math' as math;

import 'package:kairos_core/kairos_core.dart';
import 'package:test/test.dart';

CanvasElement rect(
  String id, {
  double x = 0,
  double y = 0,
  double w = 100,
  double h = 50,
  double angle = 0,
}) => CanvasElement(
  id: id,
  type: ElementType.rectangle,
  x: x,
  y: y,
  width: w,
  height: h,
  angle: angle,
);

Matcher closeToPoint(CanvasPoint expected) => isA<CanvasPoint>()
    .having((p) => p.x, 'x', closeTo(expected.x, 1e-6))
    .having((p) => p.y, 'y', closeTo(expected.y, 1e-6));

void main() {
  group('CanvasState', () {
    test('a new canvas is blank', () {
      expect(CanvasState.empty.isBlank, isTrue);
      expect(CanvasState.empty.withElement(rect('el-1')).isBlank, isFalse);
    });

    test('nextId is one past the highest number in use', () {
      final canvas = CanvasState([rect('el-3'), rect('el-10')]);
      expect(canvas.nextId(), 'el-11');
      expect(CanvasState.empty.nextId(), 'el-1');
    });

    test('elements are updated, removed, and restacked by id', () {
      final canvas = CanvasState([rect('el-1'), rect('el-2'), rect('el-3')]);

      final moved = canvas.withUpdated([rect('el-2', x: 5)]);
      expect(moved.byId('el-2')!.x, 5);
      expect(canvas.byId('el-2')!.x, 0); // Unchanged.

      List<String> ids(CanvasState c) => [for (final e in c.elements) e.id];
      expect(ids(canvas.without({'el-2'})), ['el-1', 'el-3']);
      expect(ids(canvas.broughtToFront({'el-1'})), ['el-2', 'el-3', 'el-1']);
      expect(ids(canvas.sentToBack({'el-3'})), ['el-3', 'el-1', 'el-2']);
    });

    test('duplicates get new ids and seeds, shifted, in front, unlocked', () {
      final canvas = CanvasState([
        rect('el-1').copyWith(seed: 7, locked: true),
        rect('el-2'),
      ]);
      var seed = 100;
      final (copied, ids) = canvas.withDuplicates(
        {'el-1'},
        offset: const CanvasPoint(10, 20),
        newSeed: () => seed++,
      );

      expect(ids, ['el-3']);
      final copy = copied.elements.last;
      expect(copy.id, 'el-3');
      expect((copy.x, copy.y), (10, 20));
      expect(copy.seed, 100);
      expect(copy.locked, isFalse);
      expect(copied.elements, hasLength(3));
    });

    test('JSON keeps every property', () {
      final canvas = CanvasState([
        const CanvasElement(
          id: 'el-1',
          type: ElementType.arrow,
          x: 1.5,
          y: 2,
          width: 30,
          height: 40,
          angle: 0.5,
          strokeColor: 0xFFFF0000,
          backgroundColor: 0x8000FF00,
          fillStyle: FillStyle.crossHatch,
          strokeWidth: 4,
          strokeStyle: StrokeStyle.dashed,
          opacity: 60,
          rounded: false,
          locked: true,
          seed: 42,
          points: [CanvasPoint(0, 0), CanvasPoint(30, 40)],
          startArrowhead: Arrowhead.dot,
          endArrowhead: Arrowhead.triangle,
        ),
        const CanvasElement(
          id: 'el-2',
          type: ElementType.text,
          x: 0,
          y: 0,
          text: 'Hello\nthere',
          fontSize: 28,
        ),
        const CanvasElement(
          id: 'el-3',
          type: ElementType.image,
          x: 0,
          y: 0,
          imagePath: '/files/a.png',
        ),
      ]);

      expect(CanvasState.fromJson(canvas.toJson()), canvas);
      expect(canvas.imagePaths, {'/files/a.png'});
    });
  });

  group('CanvasElement', () {
    test('normalized moves points to start at 0 without moving the path', () {
      const stroke = CanvasElement(
        id: 'el-1',
        type: ElementType.freedraw,
        x: 100,
        y: 100,
        points: [CanvasPoint(-10, 5), CanvasPoint(20, -5), CanvasPoint(0, 0)],
      );

      final normal = stroke.normalized();

      expect((normal.x, normal.y), (90, 95));
      expect((normal.width, normal.height), (30, 10));
      expect(normal.points.first, const CanvasPoint(0, 10));
      // Same canvas positions as before.
      expect(
        CanvasPoint(normal.x, normal.y) + normal.points[1],
        CanvasPoint(stroke.x, stroke.y) + stroke.points[1],
      );
    });
  });

  group('Geometry', () {
    test('bounds include rotation', () {
      final square = rect('el-1', w: 100, h: 100, angle: math.pi / 4);
      final bounds = elementBounds(square);
      final half = 50 * math.sqrt2;
      expect(bounds.left, closeTo(50 - half, 1e-9));
      expect(bounds.right, closeTo(50 + half, 1e-9));
      expect(boundsOf([rect('a'), rect('b', x: 200)])!.right, 300);
      expect(boundsOf(const []), isNull);
    });

    test('shapes are hit inside; lines only near their path', () {
      expect(hitsElement(rect('el-1'), const CanvasPoint(50, 25), 0), isTrue);
      expect(hitsElement(rect('el-1'), const CanvasPoint(150, 25), 0), isFalse);

      final ellipse = rect('el-2').copyWith();
      final round = CanvasElement(
        id: ellipse.id,
        type: ElementType.ellipse,
        x: 0,
        y: 0,
        width: 100,
        height: 100,
      );
      expect(hitsElement(round, const CanvasPoint(50, 50), 0), isTrue);
      expect(hitsElement(round, const CanvasPoint(2, 2), 0), isFalse);

      const line = CanvasElement(
        id: 'el-3',
        type: ElementType.line,
        x: 0,
        y: 0,
        width: 100,
        strokeWidth: 2,
        points: [CanvasPoint(0, 0), CanvasPoint(100, 0)],
      );
      expect(hitsElement(line, const CanvasPoint(50, 5), 5), isTrue);
      expect(hitsElement(line, const CanvasPoint(50, 20), 5), isFalse);
    });

    test('a rotated element is hit where it is drawn', () {
      // A thin bar turned to stand upright about its center (50, 5).
      final bar = rect('el-1', w: 100, h: 10, angle: math.pi / 2);
      expect(hitsElement(bar, const CanvasPoint(50, 40), 0), isTrue);
      expect(hitsElement(bar, const CanvasPoint(90, 5), 0), isFalse);
    });

    test('elementAt picks the front-most', () {
      final elements = [rect('back'), rect('front')];
      expect(elementAt(elements, const CanvasPoint(10, 10), 0)!.id, 'front');
      expect(elementAt(elements, const CanvasPoint(500, 10), 0), isNull);
    });
  });

  group('Transforms', () {
    test('dragging a corner keeps the opposite corner in place', () {
      final resized = resizedByCorner(
        rect('el-1'),
        BoxCorner.bottomRight,
        const CanvasPoint(150, 80),
      );
      expect((resized.x, resized.y), (0, 0));
      expect((resized.width, resized.height), (150, 80));

      final fromTopLeft = resizedByCorner(
        rect('el-1'),
        BoxCorner.topLeft,
        const CanvasPoint(-20, -10),
      );
      expect((fromTopLeft.x, fromTopLeft.y), (-20, -10));
      expect((fromTopLeft.width, fromTopLeft.height), (120, 60));
    });

    test('a rotated element keeps its opposite corner on screen', () {
      final turned = rect('el-1', angle: 0.6);
      CanvasPoint screenCorner(CanvasElement e, int i) => rotatePoint(
        [
          CanvasPoint(e.x, e.y),
          CanvasPoint(e.x + e.width, e.y),
          CanvasPoint(e.x + e.width, e.y + e.height),
          CanvasPoint(e.x, e.y + e.height),
        ][i],
        e.center,
        e.angle,
      );
      final before = screenCorner(turned, 0);

      final resized = resizedByCorner(
        turned,
        BoxCorner.bottomRight,
        screenCorner(turned, 2) + const CanvasPoint(30, 30),
      );

      expect(screenCorner(resized, 0), closeToPoint(before));
      expect(resized.angle, 0.6);
    });

    test('resizing never goes below the minimum size', () {
      final squashed = resizedByCorner(
        rect('el-1'),
        BoxCorner.bottomRight,
        const CanvasPoint(-500, -500),
      );
      expect(squashed.width, minElementSize);
      expect(squashed.height, minElementSize);
    });

    test('text keeps its proportions and its font grows', () {
      const text = CanvasElement(
        id: 'el-1',
        type: ElementType.text,
        x: 0,
        y: 0,
        width: 100,
        height: 25,
        text: 'Hi',
        fontSize: 20,
      );
      final bigger = resizedByCorner(
        text,
        BoxCorner.bottomRight,
        const CanvasPoint(200, 30),
      );
      expect((bigger.width, bigger.height), (200, 50));
      expect(bigger.fontSize, 40);
    });

    test('paths scale with their box', () {
      const line = CanvasElement(
        id: 'el-1',
        type: ElementType.line,
        x: 0,
        y: 0,
        width: 100,
        height: 50,
        points: [CanvasPoint(0, 0), CanvasPoint(100, 50)],
      );
      final scaled = scaledAbout(line, CanvasPoint.zero, 2);
      expect(scaled.points.last, const CanvasPoint(200, 100));
      expect((scaled.x, scaled.y), (0, 0));
    });

    test('rotating about a point turns the position and the angle', () {
      final turned = rotatedAbout(
        rect('el-1', w: 10, h: 10),
        CanvasPoint.zero,
        math.pi / 2,
      );
      expect(turned.center, closeToPoint(const CanvasPoint(-5, 5)));
      expect(turned.angle, closeTo(math.pi / 2, 1e-9));
    });

    test('movedBy shifts the position', () {
      final moved = movedBy(rect('el-1'), const CanvasPoint(3, 4));
      expect((moved.x, moved.y), (3, 4));
    });
  });

  group('CanvasHistory', () {
    test('undo and redo walk back and forth; a new change clears redo', () {
      final history = CanvasHistory();
      final a = CanvasState.empty;
      final b = a.withElement(rect('el-1'));
      final c = b.withElement(rect('el-2'));

      history.record(a);
      history.record(b);
      expect(history.undo(c), b);
      expect(history.undo(b), a);
      expect(history.canUndo, isFalse);
      expect(history.redo(a), b);
      expect(history.canRedo, isTrue);

      history.record(b);
      expect(history.canRedo, isFalse);
    });

    test('keeps at most its limit', () {
      final history = CanvasHistory(limit: 2);
      for (var i = 0; i < 5; i++) {
        history.record(CanvasState.empty);
      }
      var undos = 0;
      while (history.undo(CanvasState.empty) != null) {
        undos++;
      }
      expect(undos, 2);
    });
  });

  test(
    'InMemoryDailyNoteStore keeps a canvas per day; blank removes',
    () async {
      final store = InMemoryDailyNoteStore();
      final day = DateTime(2026, 9, 14);
      final canvas = CanvasState([rect('el-1')]);

      await store.save(day, canvas);
      expect(await store.load(day), canvas);
      expect((await store.load(DateTime(2026, 9, 15))).isBlank, isTrue);

      await store.save(day, CanvasState.empty);
      expect((await store.load(day)).isBlank, isTrue);
    },
  );
}
