import 'package:drift/drift.dart';
import 'package:kairos_core/kairos_core.dart';

import 'kairos_database.dart';

/// A [ProfileStore] backed by the SQLite [KairosDatabase].
///
/// The parts of the profile that sync (name, picture, time format) carry a
/// version and a time, raised whenever one of them changes. Whether this
/// phone finished onboarding, and its signed-in account, don't sync.
final class DriftProfileStore implements ProfileStore {
  DriftProfileStore(this._db, {this._clock = systemSyncClock});

  final KairosDatabase _db;
  final SyncClock _clock;

  static Profile _fromRow(ProfileRow row) => Profile(
    firstName: row.firstName,
    lastName: row.lastName,
    email: row.email,
    photoPath: row.photoPath,
    avatar: row.avatar,
    avatarColor: row.avatarColor,
    use24HourTime: row.use24HourTime,
    onboarded: row.onboarded,
  );

  /// The synced parts of [profile], for comparing.
  static List<Object?> _synced(Profile profile) => [
    profile.firstName,
    profile.lastName,
    profile.photoPath,
    profile.avatar,
    profile.avatarColor,
    profile.use24HourTime,
  ];

  static bool _sameSynced(Profile a, Profile b) {
    final x = _synced(a), y = _synced(b);
    for (var i = 0; i < x.length; i++) {
      if (x[i] != y[i]) return false;
    }
    return true;
  }

  @override
  Future<Profile> load() async {
    final row = await _db.select(_db.profiles).getSingleOrNull();
    return row == null ? const Profile() : _fromRow(row);
  }

  @override
  Future<void> save(Profile profile) => _db.transaction(() async {
    final row = await _db.select(_db.profiles).getSingleOrNull();
    final changed = row == null || !_sameSynced(_fromRow(row), profile);
    await _db
        .into(_db.profiles)
        .insertOnConflictUpdate(
          ProfilesCompanion.insert(
            id: const Value(1),
            firstName: Value(profile.firstName),
            lastName: Value(profile.lastName),
            email: Value(profile.email),
            photoPath: Value(profile.photoPath),
            avatar: Value(profile.avatar),
            avatarColor: Value(profile.avatarColor),
            use24HourTime: Value(profile.use24HourTime),
            onboarded: Value(profile.onboarded),
            version: Value(row == null ? 1 : row.version + (changed ? 1 : 0)),
            updatedAt: Value(changed ? _clock() : row.updatedAt),
          ),
        );
  });
}
