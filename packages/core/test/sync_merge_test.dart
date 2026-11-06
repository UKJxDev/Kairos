import 'package:kairos_core/kairos_core.dart';
import 'package:test/test.dart';

/// A record of `uid` at version `v`, last edited at `t`.
SyncRecord rec(
  String uid,
  int v,
  int t, {
  String title = '',
  bool deleted = false,
}) => SyncRecord(
  uid: uid,
  version: v,
  updatedAt: t,
  deleted: deleted,
  data: {'title': title},
);

SyncSnapshot items(List<SyncRecord> records) =>
    SyncSnapshot(items: {for (final r in records) r.uid: r});

/// [device] after taking in [other]'s edits.
SyncSnapshot pull(SyncSnapshot device, SyncSnapshot other) =>
    device.applying(device.changesFrom(other));

/// Two devices that reconnect: each takes in the other's edits.
(SyncSnapshot, SyncSnapshot) reconnect(SyncSnapshot a, SyncSnapshot b) {
  final a2 = pull(a, b);
  return (a2, pull(b, a2));
}

/// The drawing on a note, as (key, element) pairs in stacking order: what
/// should agree across devices (element ids may differ).
List<(String, CanvasElement)> drawing(NoteCopy note) => [
  for (final element in note.canvas.elements)
    (note.meta.stamps[element.id]!.key, element.copyWith(id: '_')),
];

void main() {
  group('Records (the product rules)', () {
    test('the same version on both devices: nothing to do', () {
      final a = items([rec('x', 2, 20, title: 'Gym')]);
      expect(a.changesFrom(a).isEmpty, isTrue);
    });

    test('one device has a newer version: it replaces the older', () {
      final old = items([rec('x', 1, 10, title: 'Gym')]);
      final newer = items([rec('x', 2, 20, title: 'Gym at 7')]);
      expect(old.changesFrom(newer).items.single.data['title'], 'Gym at 7');
      expect(newer.changesFrom(old).isEmpty, isTrue);
    });

    test('both edited offline: the later edit wins, on both devices', () {
      final phone = items([rec('x', 2, 20, title: 'phone')]);
      final tablet = items([rec('x', 2, 30, title: 'tablet')]);
      final (p, t) = reconnect(phone, tablet);
      expect(p.items['x']!.data['title'], 'tablet');
      expect(t.items['x']!.data['title'], 'tablet');
    });

    test('...even when the earlier edit made more changes', () {
      final phone = items([rec('x', 5, 20, title: 'phone, many edits')]);
      final tablet = items([rec('x', 2, 30, title: 'tablet, later')]);
      final (p, t) = reconnect(phone, tablet);
      expect(p.items['x'], t.items['x']);
      expect(p.items['x']!.data['title'], 'tablet, later');
    });

    test('a deletion spreads, unless the record was edited after it', () {
      final kept = items([rec('x', 1, 10, title: 'Gym')]);
      final deleted = items([rec('x', 2, 20, deleted: true)]);
      expect(pull(kept, deleted).items['x']!.deleted, isTrue);

      final editedLater = items([rec('x', 2, 30, title: 'Gym, edited')]);
      final (a, b) = reconnect(deleted, editedLater);
      expect(a.items['x']!.deleted, isFalse);
      expect(b.items['x']!.data['title'], 'Gym, edited');
    });

    test('records one device lacks are added; its own stay', () {
      final phone = items([rec('mine', 1, 10)]);
      final tablet = items([rec('theirs', 1, 10)]);
      final (p, t) = reconnect(phone, tablet);
      expect(p.items.keys, unorderedEquals(['mine', 'theirs']));
      expect(t.items.keys, unorderedEquals(['mine', 'theirs']));
    });

    test('a tie in time and version still settles the same way everywhere', () {
      final phone = items([rec('x', 2, 20, title: 'a')]);
      final tablet = items([rec('x', 2, 20, title: 'b')]);
      // Same edit stamp, different content: can only happen by accident,
      // but both devices must still agree.
      final (p, t) = reconnect(
        phone.applying(SyncChanges(items: [rec('x', 2, 21, title: 'a')])),
        tablet.applying(SyncChanges(items: [rec('x', 2, 21, title: 'b')])),
      );
      expect(p.items['x'], t.items['x']);
    });

    test('lists, places, and the profile follow the same rule', () {
      final phone = SyncSnapshot(
        lists: {'l': rec('l', 1, 10, title: 'Work')},
        places: {'p': rec('p', 1, 10, title: 'Home')},
        profile: rec('profile', 2, 20, title: 'Ujjwal'),
      );
      final tablet = SyncSnapshot(
        lists: {'l': rec('l', 2, 30, title: 'Office')},
        profile: rec('profile', 3, 15, title: 'U'),
      );
      final (p, t) = reconnect(phone, tablet);
      expect(p.lists['l']!.data['title'], 'Office');
      expect(t.places['p']!.data['title'], 'Home');
      expect(t.profile!.data['title'], 'Ujjwal');
      expect(p.profile, t.profile);
    });

    test('three devices end the same, whichever order they meet in', () {
      final a = items([rec('x', 2, 20, title: 'a'), rec('y', 1, 5)]);
      final b = items([rec('x', 3, 25, title: 'b')]);
      final c = items([
        rec('x', 2, 22, title: 'c'),
        rec('y', 2, 40, deleted: true),
      ]);

      final viaB = pull(pull(a, b), c);
      final viaC = pull(pull(a, c), b);
      final atC = pull(pull(c, a), b);
      for (final s in [viaB, viaC, atC]) {
        expect(s.items['x']!.data['title'], 'b');
        expect(s.items['y']!.deleted, isTrue);
      }
    });
  });

  group('Daily Notes (merged element by element)', () {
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
    const day = 20260914;

    var keys = 0;
    setUp(() => keys = 0);

    /// A device's note after it goes from [before] to [after] at [now].
    NoteCopy edit(
      NoteCopy note,
      List<CanvasElement> after,
      int now,
      String device,
    ) => NoteCopy(
      CanvasState(after),
      note.meta.advance(
        before: note.canvas,
        after: CanvasState(after),
        now: now,
        newKey: () => '$device-${++keys}',
      ),
    );

    SyncSnapshot withNote(NoteCopy note) => SyncSnapshot(notes: {day: note});

    test('drawings made on two devices offline both survive, even with the '
        'same element ids', () {
      // Each device's first element is el-1.
      final phone = edit(NoteCopy.empty, [circle], 10, 'phone');
      final tablet = edit(
        NoteCopy.empty,
        [box.copyWith(id: 'el-1')],
        20,
        'tablet',
      );

      final (p, t) = reconnect(withNote(phone), withNote(tablet));
      final mine = p.notes[day]!, theirs = t.notes[day]!;
      expect(mine.canvas.elements, hasLength(2));
      expect(drawing(mine), drawing(theirs));
      // Each device keeps its own element's id; the other's gets a new one.
      expect(mine.canvas.byId('el-1')!.type, ElementType.ellipse);
      expect(theirs.canvas.byId('el-1')!.type, ElementType.rectangle);
      expect(mine.canvas.elements.map((e) => e.id).toSet(), hasLength(2));
    });

    test('the same element edited on both devices: the later edit wins, '
        'and other elements are untouched', () {
      final start = edit(NoteCopy.empty, [circle, box], 10, 'phone');
      final phone = edit(start, [circle.copyWith(x: 100), box], 20, 'phone');
      final tablet = edit(
        start,
        [circle.copyWith(x: 200), box.copyWith(y: 50)],
        30,
        'tablet',
      );

      final (p, t) = reconnect(withNote(phone), withNote(tablet));
      expect(p.notes[day]!.canvas.byId('el-1')!.x, 200);
      expect(p.notes[day]!.canvas.byId('el-2')!.y, 50);
      expect(drawing(p.notes[day]!), drawing(t.notes[day]!));
    });

    test('edits to different elements on each device are both kept', () {
      final start = edit(NoteCopy.empty, [circle, box], 10, 'phone');
      final phone = edit(start, [circle.copyWith(x: 100), box], 20, 'phone');
      final tablet = edit(start, [circle, box.copyWith(y: 50)], 30, 'tablet');

      final (p, _) = reconnect(withNote(phone), withNote(tablet));
      expect(p.notes[day]!.canvas.byId('el-1')!.x, 100);
      expect(p.notes[day]!.canvas.byId('el-2')!.y, 50);
    });

    test('an element erased on one device stays erased, unless edited later '
        'on the other', () {
      final start = edit(NoteCopy.empty, [circle, box], 10, 'phone');
      final erased = edit(start, [box], 20, 'phone');
      final untouched = withNote(start);
      expect(
        pull(untouched, withNote(erased)).notes[day]!.canvas.byId('el-1'),
        isNull,
      );

      final movedLater = edit(
        start,
        [circle.copyWith(x: 9), box],
        30,
        'tablet',
      );
      final (p, t) = reconnect(withNote(erased), withNote(movedLater));
      expect(p.notes[day]!.canvas.byId('el-1')!.x, 9);
      expect(drawing(p.notes[day]!), drawing(t.notes[day]!));
    });

    test('a note drawn only on the other device is taken in whole', () {
      final tablet = edit(NoteCopy.empty, [circle, box], 10, 'tablet');
      final p = pull(SyncSnapshot.empty, withNote(tablet));
      expect(p.notes[day]!.canvas, tablet.canvas);
    });

    test('a note the same on both: nothing to do', () {
      final note = edit(NoteCopy.empty, [circle], 10, 'phone');
      expect(withNote(note).changesFrom(withNote(note)).isEmpty, isTrue);
    });

    test('stacking order follows the later change', () {
      final start = edit(NoteCopy.empty, [circle, box], 10, 'phone');
      final raised = edit(start, [box, circle], 20, 'phone');
      final p = pull(withNote(start), withNote(raised));
      expect(p.notes[day]!.canvas.elements.map((e) => e.id), ['el-2', 'el-1']);
    });
  });

  test('a snapshot round-trips through JSON', () {
    var keys = 0;
    const circle = CanvasElement(
      id: 'el-1',
      type: ElementType.ellipse,
      x: 1,
      y: 2,
    );
    final note = NoteCopy(
      CanvasState([circle]),
      NoteSyncMeta.empty.advance(
        before: CanvasState.empty,
        after: CanvasState([circle]),
        now: 10,
        newKey: () => 'k${++keys}',
      ),
    );
    final snapshot = SyncSnapshot(
      items: {'x': rec('x', 2, 20, title: 'Gym')},
      lists: {'l': rec('l', 1, 10, deleted: true)},
      places: {'p': rec('p', 1, 10)},
      profile: rec('profile', 1, 5),
      notes: {20260914: note},
    );
    final read = SyncSnapshot.fromJson(snapshot.toJson());
    expect(read.items, snapshot.items);
    expect(read.lists, snapshot.lists);
    expect(read.places, snapshot.places);
    expect(read.profile, snapshot.profile);
    expect(read.notes[20260914]!.sameAs(note), isTrue);
    expect(read.changesFrom(snapshot).isEmpty, isTrue);
  });
}
