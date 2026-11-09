import 'dart:convert';

import 'canvas_state.dart';

/// Sync bookkeeping for one element on a Daily Note canvas.
final class ElementStamp {
  const ElementStamp({
    required this.key,
    required this.version,
    required this.updatedAt,
    required this.order,
  });

  /// Identifies the element on every device. Element ids are only unique
  /// within one device's canvas (two devices can each make an `el-5`), so
  /// sync matches elements by this instead.
  final String key;

  /// Goes up by one with each change to the element or its [order].
  final int version;

  /// When that change was made, in milliseconds since the epoch (UTC).
  final int updatedAt;

  /// Its place in the canvas, back (0) to front.
  final int order;

  Map<String, Object?> toJson() => {
    'key': key,
    'v': version,
    't': updatedAt,
    'z': order,
  };

  factory ElementStamp.fromJson(Map<String, Object?> json) => ElementStamp(
    key: json['key']! as String,
    version: json['v']! as int,
    updatedAt: json['t']! as int,
    order: json['z']! as int,
  );

  @override
  bool operator ==(Object other) =>
      other is ElementStamp &&
      other.key == key &&
      other.version == version &&
      other.updatedAt == updatedAt &&
      other.order == order;

  @override
  int get hashCode => Object.hash(key, version, updatedAt, order);
}

/// A removed element, kept so other devices learn it was removed.
final class ElementTombstone {
  const ElementTombstone({
    required this.key,
    required this.id,
    required this.version,
    required this.updatedAt,
  });

  /// The removed element's [ElementStamp.key].
  final String key;

  /// Its id, so putting it back (e.g. with undo) revives the same element.
  final String id;
  final int version;
  final int updatedAt;

  Map<String, Object?> toJson() => {
    'key': key,
    'id': id,
    'v': version,
    't': updatedAt,
  };

  factory ElementTombstone.fromJson(Map<String, Object?> json) =>
      ElementTombstone(
        key: json['key']! as String,
        id: json['id']! as String,
        version: json['v']! as int,
        updatedAt: json['t']! as int,
      );

  @override
  bool operator ==(Object other) =>
      other is ElementTombstone &&
      other.key == key &&
      other.id == id &&
      other.version == version &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(key, id, version, updatedAt);
}

/// The sync bookkeeping of one day's canvas: a stamp for each element on
/// it (by element id) and a tombstone for each element removed from it.
final class NoteSyncMeta {
  const NoteSyncMeta({this.stamps = const {}, this.tombstones = const []});

  static const empty = NoteSyncMeta();

  final Map<String, ElementStamp> stamps;
  final List<ElementTombstone> tombstones;

  /// The bookkeeping after the canvas changed from [before] to [after]:
  ///
  /// - a new element gets a fresh key from [newKey], at version 1;
  /// - an element that changed, or moved in the stacking order, goes up a
  ///   version;
  /// - a removed element becomes a tombstone one version on;
  /// - an element put back (same id as a tombstone) revives its old key.
  ///
  /// Every change is stamped [now]. Elements that didn't change keep their
  /// stamps as they were.
  NoteSyncMeta advance({
    required CanvasState before,
    required CanvasState after,
    required int now,
    required String Function() newKey,
  }) {
    final removed = {for (final t in tombstones) t.id: t};
    final nextStamps = <String, ElementStamp>{};
    for (final (order, element) in after.elements.indexed) {
      final stamp = stamps[element.id];
      if (stamp == null) {
        final revived = removed.remove(element.id);
        nextStamps[element.id] = ElementStamp(
          key: revived?.key ?? newKey(),
          version: revived == null ? 1 : revived.version + 1,
          updatedAt: now,
          order: order,
        );
      } else if (before.byId(element.id) != element || stamp.order != order) {
        nextStamps[element.id] = ElementStamp(
          key: stamp.key,
          version: stamp.version + 1,
          updatedAt: now,
          order: order,
        );
      } else {
        nextStamps[element.id] = stamp;
      }
    }
    for (final MapEntry(key: id, value: stamp) in stamps.entries) {
      if (nextStamps.containsKey(id)) continue;
      removed[id] = ElementTombstone(
        key: stamp.key,
        id: id,
        version: stamp.version + 1,
        updatedAt: now,
      );
    }
    return NoteSyncMeta(stamps: nextStamps, tombstones: [...removed.values]);
  }

  bool get isEmpty => stamps.isEmpty && tombstones.isEmpty;

  String toJson() => jsonEncode({
    'stamps': {
      for (final MapEntry(:key, :value) in stamps.entries) key: value.toJson(),
    },
    'tombstones': [for (final t in tombstones) t.toJson()],
  });

  /// Reads bookkeeping written by [toJson]; `{}` is [empty].
  factory NoteSyncMeta.fromJson(String source) {
    final json = jsonDecode(source) as Map<String, Object?>;
    final stamps = (json['stamps'] as Map<String, Object?>?) ?? const {};
    return NoteSyncMeta(
      stamps: {
        for (final MapEntry(:key, :value) in stamps.entries)
          key: ElementStamp.fromJson(value! as Map<String, Object?>),
      },
      tombstones: [
        for (final t in (json['tombstones'] as List?) ?? const [])
          ElementTombstone.fromJson(t as Map<String, Object?>),
      ],
    );
  }
}
