import 'note_merge.dart';
import 'sync_record.dart';

/// Everything one device has that syncs: the file each device shares with
/// the others.
final class SyncSnapshot {
  const SyncSnapshot({
    this.items = const {},
    this.lists = const {},
    this.places = const {},
    this.profile,
    this.notes = const {},
  });

  static const empty = SyncSnapshot();

  /// The file layout's version, for reading files from other app versions.
  static const format = 1;

  /// Agenda items, named lists, and saved places, by uid (tombstones too).
  final Map<String, SyncRecord> items;
  final Map<String, SyncRecord> lists;
  final Map<String, SyncRecord> places;

  /// The synced parts of the profile, if it has any.
  final SyncRecord? profile;

  /// Daily Notes, by day as a YYYYMMDD number.
  final Map<int, NoteCopy> notes;

  /// What this device should change to take in [remote]'s edits: each
  /// record or element where [remote]'s copy wins (see [compareEdits]).
  /// Records only [remote] has are taken in; records only this device has
  /// stay as they are.
  SyncChanges changesFrom(SyncSnapshot remote) {
    List<SyncRecord> winners(
      Map<String, SyncRecord> mine,
      Map<String, SyncRecord> theirs,
    ) => [
      for (final record in theirs.values)
        if (_wins(record, mine[record.uid])) record,
    ];

    final remoteProfile = remote.profile;
    return SyncChanges(
      items: winners(items, remote.items),
      lists: winners(lists, remote.lists),
      places: winners(places, remote.places),
      profile: remoteProfile != null && _wins(remoteProfile, profile)
          ? remoteProfile
          : null,
      notes: {
        for (final MapEntry(key: day, value: theirs) in remote.notes.entries)
          day: ?_merged(notes[day], theirs),
      },
    );
  }

  /// Whether [theirs] should replace [mine] (absent when this device
  /// doesn't have the record). Identical copies never replace each other.
  static bool _wins(SyncRecord theirs, SyncRecord? mine) =>
      mine == null || theirs.beats(mine);

  /// [mine] with [theirs] merged in, or null when that changes nothing.
  static NoteCopy? _merged(NoteCopy? mine, NoteCopy theirs) {
    final local = mine ?? NoteCopy.empty;
    final merged = mergeNotes(local, theirs);
    return merged.sameAs(local) ? null : merged;
  }

  /// This snapshot with [changes] applied, as the device will hold it.
  SyncSnapshot applying(SyncChanges changes) => SyncSnapshot(
    items: {...items, for (final r in changes.items) r.uid: r},
    lists: {...lists, for (final r in changes.lists) r.uid: r},
    places: {...places, for (final r in changes.places) r.uid: r},
    profile: changes.profile ?? profile,
    notes: {...notes, ...changes.notes},
  );

  Map<String, Object?> toJson() => {
    'format': format,
    'items': [for (final r in items.values) r.toJson()],
    'lists': [for (final r in lists.values) r.toJson()],
    'places': [for (final r in places.values) r.toJson()],
    if (profile != null) 'profile': profile!.toJson(),
    'notes': {
      for (final MapEntry(:key, :value) in notes.entries)
        '$key': value.toJson(),
    },
  };

  factory SyncSnapshot.fromJson(Map<String, Object?> json) {
    Map<String, SyncRecord> records(String name) {
      final list = [
        for (final r in (json[name] as List?) ?? const [])
          SyncRecord.fromJson(r as Map<String, Object?>),
      ];
      return {for (final record in list) record.uid: record};
    }

    final profile = json['profile'] as Map<String, Object?>?;
    final notes = (json['notes'] as Map<String, Object?>?) ?? const {};
    return SyncSnapshot(
      items: records('items'),
      lists: records('lists'),
      places: records('places'),
      profile: profile == null ? null : SyncRecord.fromJson(profile),
      notes: {
        for (final MapEntry(:key, :value) in notes.entries)
          int.parse(key): NoteCopy.fromJson(value! as Map<String, Object?>),
      },
    );
  }
}

/// What a device changes to take in another device's edits: the records it
/// replaces (or adds) and the merged Daily Notes.
final class SyncChanges {
  const SyncChanges({
    this.items = const [],
    this.lists = const [],
    this.places = const [],
    this.profile,
    this.notes = const {},
  });

  final List<SyncRecord> items;
  final List<SyncRecord> lists;
  final List<SyncRecord> places;
  final SyncRecord? profile;
  final Map<int, NoteCopy> notes;

  bool get isEmpty =>
      items.isEmpty &&
      lists.isEmpty &&
      places.isEmpty &&
      profile == null &&
      notes.isEmpty;
}
