import 'dart:convert';

/// One synced record (an agenda item, a list, a saved place, or the
/// profile) as it travels between devices: its sync bookkeeping and its
/// fields as JSON-ready [data]. Merging only looks at the bookkeeping, so
/// it works the same for every kind of record.
final class SyncRecord {
  const SyncRecord({
    required this.uid,
    required this.version,
    required this.updatedAt,
    this.deleted = false,
    this.data = const {},
  });

  /// The same on every device.
  final String uid;

  /// Goes up by one with each change.
  final int version;

  /// When the last change was made, in milliseconds since the epoch (UTC).
  final int updatedAt;

  /// Whether the record was deleted (a tombstone).
  final bool deleted;

  /// The record's fields.
  final Map<String, Object?> data;

  Map<String, Object?> toJson() => {
    'uid': uid,
    'v': version,
    't': updatedAt,
    if (deleted) 'deleted': true,
    'data': data,
  };

  factory SyncRecord.fromJson(Map<String, Object?> json) => SyncRecord(
    uid: json['uid']! as String,
    version: json['v']! as int,
    updatedAt: json['t']! as int,
    deleted: json['deleted'] as bool? ?? false,
    data: (json['data'] as Map<String, Object?>?) ?? const {},
  );

  /// Whether this copy should replace [other] when the two meet. False for
  /// identical copies: then there's nothing to do.
  bool beats(SyncRecord other) =>
      compareEdits(
        (updatedAt, version, deleted, jsonEncode(data)),
        (other.updatedAt, other.version, other.deleted, jsonEncode(other.data)),
      ) >
      0;

  @override
  bool operator ==(Object other) =>
      other is SyncRecord &&
      other.uid == uid &&
      other.version == version &&
      other.updatedAt == updatedAt &&
      other.deleted == deleted &&
      jsonEncode(other.data) == jsonEncode(data);

  @override
  int get hashCode => Object.hash(uid, version, updatedAt, deleted);

  @override
  String toString() =>
      'SyncRecord($uid, v$version @$updatedAt${deleted ? ', deleted' : ''})';
}

/// Orders two copies of the same thing edited on different devices; the
/// greater one wins. This is the product's merge rule:
///
/// - the same version and time on both: the same edit, nothing to do;
/// - one copy newer: its edit came later, so it wins;
/// - both edited independently: the later edit wins.
///
/// Every edit stamps the time and raises the version, so "newer" and
/// "edited later" agree whenever the phones' clocks do: comparing the edit
/// time first covers all three cases. Ties fall to the higher version, then
/// a deletion, then the content itself, so the order is total and every
/// device picks the same winner whichever order it merges in.
int compareEdits(
  (int updatedAt, int version, bool deleted, String content) a,
  (int updatedAt, int version, bool deleted, String content) b,
) {
  if (a.$1 != b.$1) return a.$1.compareTo(b.$1);
  if (a.$2 != b.$2) return a.$2.compareTo(b.$2);
  if (a.$3 != b.$3) return a.$3 ? 1 : -1;
  return a.$4.compareTo(b.$4);
}
