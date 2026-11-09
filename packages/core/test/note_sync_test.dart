import 'package:kairos_core/kairos_core.dart';
import 'package:test/test.dart';

void main() {
  const a = CanvasElement(id: 'el-1', type: ElementType.ellipse, x: 0, y: 0);
  const b = CanvasElement(id: 'el-2', type: ElementType.rectangle, x: 5, y: 5);

  var keys = 0;
  String newKey() => 'key-${++keys}';
  setUp(() => keys = 0);

  NoteSyncMeta step(
    NoteSyncMeta meta,
    List<CanvasElement> before,
    List<CanvasElement> after,
    int now,
  ) => meta.advance(
    before: CanvasState(before),
    after: CanvasState(after),
    now: now,
    newKey: newKey,
  );

  test('new elements get fresh keys at version 1, in stacking order', () {
    final meta = step(NoteSyncMeta.empty, [], [a, b], 10);
    expect(
      meta.stamps['el-1'],
      const ElementStamp(key: 'key-1', version: 1, updatedAt: 10, order: 0),
    );
    expect(
      meta.stamps['el-2'],
      const ElementStamp(key: 'key-2', version: 1, updatedAt: 10, order: 1),
    );
    expect(meta.tombstones, isEmpty);
  });

  test('only changed elements go up a version', () {
    final first = step(NoteSyncMeta.empty, [], [a, b], 10);
    final moved = a.copyWith(x: 40);
    final meta = step(first, [a, b], [moved, b], 20);
    expect(
      meta.stamps['el-1'],
      const ElementStamp(key: 'key-1', version: 2, updatedAt: 20, order: 0),
    );
    expect(meta.stamps['el-2'], first.stamps['el-2']);
  });

  test('a change of stacking order is a change', () {
    final first = step(NoteSyncMeta.empty, [], [a, b], 10);
    final meta = step(first, [a, b], [b, a], 20);
    expect(meta.stamps['el-1']!.order, 1);
    expect(meta.stamps['el-1']!.version, 2);
    expect(meta.stamps['el-2']!.order, 0);
    expect(meta.stamps['el-2']!.version, 2);
  });

  test('a removed element becomes a tombstone one version on', () {
    final first = step(NoteSyncMeta.empty, [], [a, b], 10);
    final meta = step(first, [a, b], [b], 20);
    expect(meta.stamps.keys, ['el-2']);
    expect(meta.tombstones, [
      const ElementTombstone(
        key: 'key-1',
        id: 'el-1',
        version: 2,
        updatedAt: 20,
      ),
    ]);
  });

  test('putting a removed element back (undo) revives its key', () {
    final first = step(NoteSyncMeta.empty, [], [a], 10);
    final removed = step(first, [a], [], 20);
    final back = step(removed, [], [a], 30);
    expect(
      back.stamps['el-1'],
      const ElementStamp(key: 'key-1', version: 3, updatedAt: 30, order: 0),
    );
    expect(back.tombstones, isEmpty);
  });

  test('round-trips through JSON', () {
    final first = step(NoteSyncMeta.empty, [], [a, b], 10);
    final meta = step(first, [a, b], [b], 20);
    final read = NoteSyncMeta.fromJson(meta.toJson());
    expect(read.stamps, meta.stamps);
    expect(read.tombstones, meta.tombstones);
    expect(NoteSyncMeta.fromJson('{}').isEmpty, isTrue);
  });
}
