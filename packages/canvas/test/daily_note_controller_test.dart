import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kairos_canvas/kairos_canvas.dart';
import 'package:kairos_core/kairos_core.dart';

void main() {
  final day = DateTime(2026, 9, 14);
  const mine = CanvasElement(id: 'el-1', type: ElementType.ellipse, x: 0, y: 0);
  const theirs = CanvasElement(
    id: 'el-2',
    type: ElementType.rectangle,
    x: 5,
    y: 5,
  );
  const later = CanvasElement(
    id: 'el-3',
    type: ElementType.diamond,
    x: 9,
    y: 9,
  );

  Future<DailyNoteController> open(DailyNoteStore store) async {
    final controller = DailyNoteController(store: store, day: day);
    addTearDown(controller.dispose);
    while (!controller.loaded) {
      await Future<void>.delayed(Duration.zero);
    }
    return controller;
  }

  /// Another device's change stored behind the open note's back (as sync
  /// does), based on what was stored.
  Future<void> arrive(DailyNoteStore store, CanvasElement element) async {
    final stored = await store.load(day);
    await store.save(day, stored.withElement(element));
    await Future<void>.delayed(Duration.zero);
  }

  test('a change stored elsewhere shows in the open note', () async {
    final store = InMemoryDailyNoteStore();
    final controller = await open(store);
    await arrive(store, theirs);
    expect(controller.canvas.byId('el-2'), theirs);
  });

  test('drawing after a change arrived keeps it', () async {
    final store = InMemoryDailyNoteStore();
    final controller = await open(store);
    controller.apply(CanvasState([mine]));
    await controller.flush();
    await arrive(store, theirs);
    controller.apply(controller.canvas.withElement(later));
    await controller.flush();

    final stored = await store.load(day);
    expect(stored.elements.map((e) => e.id), ['el-1', 'el-2', 'el-3']);
  });

  test('a save that raced a change from elsewhere keeps both', () async {
    final store = InMemoryDailyNoteStore();
    final controller = await open(store);
    // The change lands and, before the open note hears of it, a drawing is
    // saved from the old canvas.
    unawaited(store.save(day, CanvasState([theirs])));
    controller.apply(controller.canvas.withElement(mine));
    await controller.flush();
    await Future<void>.delayed(Duration.zero);

    expect(
      (await store.load(day)).elements.map((e) => e.id),
      unorderedEquals(['el-1', 'el-2']),
    );
    expect(controller.canvas.byId('el-2'), theirs);
  });

  test('a change arriving mid-drag is kept when the drag ends', () async {
    final store = InMemoryDailyNoteStore();
    final controller = await open(store);
    controller.apply(CanvasState([mine]));
    await controller.flush();

    final before = controller.canvas;
    controller.preview(CanvasState([mine.copyWith(x: 10)]));
    await arrive(store, theirs);
    // Still mid-drag: the frames don't know about it yet.
    controller.preview(CanvasState([mine.copyWith(x: 20)]));
    controller.commit(before);
    await controller.flush();

    final stored = await store.load(day);
    expect(stored.byId('el-1')!.x, 20);
    expect(stored.byId('el-2'), theirs);
    expect(controller.canvas.byId('el-2'), theirs);
  });

  test(
    'a change arriving during a drag that changes nothing still shows',
    () async {
      final store = InMemoryDailyNoteStore();
      final controller = await open(store);
      final before = controller.canvas;
      controller.preview(before);
      await arrive(store, theirs);
      controller.commit(before);
      expect(controller.canvas.byId('el-2'), theirs);
    },
  );

  test('taking in a change clears undo, so undo cannot remove it', () async {
    final store = InMemoryDailyNoteStore();
    final controller = await open(store);
    controller.apply(CanvasState([mine]));
    await controller.flush();
    expect(controller.canUndo, isTrue);
    await arrive(store, theirs);
    expect(controller.canUndo, isFalse);
  });
}
