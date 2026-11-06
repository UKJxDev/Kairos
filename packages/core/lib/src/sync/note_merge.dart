import 'dart:convert';

import '../canvas/canvas_element.dart';
import '../canvas/canvas_state.dart';
import '../canvas/note_sync.dart';
import 'sync_record.dart';

/// One day's Daily Note as one device has it: the canvas and its sync
/// bookkeeping.
final class NoteCopy {
  const NoteCopy(this.canvas, this.meta);

  static final empty = NoteCopy(CanvasState.empty, NoteSyncMeta.empty);

  final CanvasState canvas;
  final NoteSyncMeta meta;

  Map<String, Object?> toJson() => {
    'canvas': jsonDecode(canvas.toJson()),
    'sync': jsonDecode(meta.toJson()),
  };

  factory NoteCopy.fromJson(Map<String, Object?> json) => NoteCopy(
    CanvasState.fromJson(jsonEncode(json['canvas'])),
    NoteSyncMeta.fromJson(jsonEncode(json['sync'] ?? const {})),
  );

  /// Whether [other] holds the same drawing and bookkeeping.
  bool sameAs(NoteCopy other) =>
      other.canvas == canvas &&
      _sameMap(other.meta.stamps, meta.stamps) &&
      _sameTombstones(other.meta.tombstones, meta.tombstones);

  static bool _sameMap(
    Map<String, ElementStamp> a,
    Map<String, ElementStamp> b,
  ) {
    if (a.length != b.length) return false;
    for (final MapEntry(:key, :value) in a.entries) {
      if (b[key] != value) return false;
    }
    return true;
  }

  static bool _sameTombstones(
    List<ElementTombstone> a,
    List<ElementTombstone> b,
  ) {
    if (a.length != b.length) return false;
    final keyed = {for (final t in b) t.key: t};
    return a.every((t) => keyed[t.key] == t);
  }
}

/// One element's state on one device, by its sync key: drawn, or removed.
final class _Entry {
  _Entry.live(this.element, ElementStamp stamp)
    : id = element!.id,
      key = stamp.key,
      version = stamp.version,
      updatedAt = stamp.updatedAt,
      order = stamp.order,
      deleted = false;

  _Entry.removed(ElementTombstone tombstone)
    : element = null,
      id = tombstone.id,
      key = tombstone.key,
      version = tombstone.version,
      updatedAt = tombstone.updatedAt,
      order = 0,
      deleted = true;

  final CanvasElement? element;
  final String id;
  final String key;
  final int version;
  final int updatedAt;
  final int order;
  final bool deleted;

  bool beats(_Entry other) =>
      compareEdits(
        (updatedAt, version, deleted, jsonEncode(element?.toJson())),
        (
          other.updatedAt,
          other.version,
          other.deleted,
          jsonEncode(other.element?.toJson()),
        ),
      ) >
      0;
}

Map<String, _Entry> _entries(NoteCopy note) => {
  for (final t in note.meta.tombstones) t.key: _Entry.removed(t),
  for (final element in note.canvas.elements)
    if (note.meta.stamps[element.id] case final stamp?)
      stamp.key: _Entry.live(element, stamp),
};

/// [local] with [remote] merged in, element by element: for each element
/// (matched by its sync key, drawn or removed) the copy edited later wins,
/// by the rule of [compareEdits].
///
/// Elements keep this device's ids. One new from [remote] keeps its own id
/// unless a different element here already uses it, and then gets a fresh
/// one. Elements are stacked by their stamps' order, ties by key, and the
/// stamps' orders renumbered to match (not a new version: the stacking is
/// the same as the winners').
NoteCopy mergeNotes(NoteCopy local, NoteCopy remote) {
  final mine = _entries(local);
  final theirs = _entries(remote);
  final winners = <_Entry>[];
  for (final key in {...mine.keys, ...theirs.keys}) {
    final a = mine[key], b = theirs[key];
    winners.add(
      a == null
          ? b!
          : b == null || !b.beats(a)
          ? a
          : b,
    );
  }

  // Ids: this device's for elements it knows, then the rest.
  final idOf = <String, String>{};
  final used = <String>{};
  for (final winner in winners) {
    final id = mine[winner.key]?.id;
    if (id != null && used.add(id)) idOf[winner.key] = id;
  }
  var number = _highestNumber(winners.map((w) => w.id).followedBy(used));
  for (final winner in winners) {
    if (idOf.containsKey(winner.key)) continue;
    final id = used.contains(winner.id) ? 'el-${++number}' : winner.id;
    used.add(id);
    idOf[winner.key] = id;
  }

  final live =
      [
        for (final winner in winners)
          if (!winner.deleted) winner,
      ]..sort(
        (a, b) => a.order != b.order
            ? a.order.compareTo(b.order)
            : a.key.compareTo(b.key),
      );
  final elements = <CanvasElement>[];
  final stamps = <String, ElementStamp>{};
  for (final (order, winner) in live.indexed) {
    final id = idOf[winner.key]!;
    elements.add(winner.element!.copyWith(id: id));
    stamps[id] = ElementStamp(
      key: winner.key,
      version: winner.version,
      updatedAt: winner.updatedAt,
      order: order,
    );
  }
  return NoteCopy(
    CanvasState(elements),
    NoteSyncMeta(
      stamps: stamps,
      tombstones: [
        for (final winner in winners)
          if (winner.deleted)
            ElementTombstone(
              key: winner.key,
              id: idOf[winner.key]!,
              version: winner.version,
              updatedAt: winner.updatedAt,
            ),
      ],
    ),
  );
}

int _highestNumber(Iterable<String> ids) {
  var highest = 0;
  for (final id in ids) {
    final number = int.tryParse(id.substring(id.lastIndexOf('-') + 1));
    if (number != null && number > highest) highest = number;
  }
  return highest;
}
