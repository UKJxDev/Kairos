import 'sync_snapshot.dart';

/// This device's synced data, as sync reads and changes it. Implemented by
/// the persistence layer.
abstract interface class SyncSource {
  /// Everything on this device that syncs, tombstones included.
  Future<SyncSnapshot> snapshot();

  /// Takes in [changes] from another device. Each record or note is checked
  /// again against what's stored now, so an edit made on this device since
  /// [snapshot] is never replaced by an older one.
  Future<AppliedSync> apply(SyncChanges changes);
}

/// What applying another device's changes actually changed here, so the
/// app can bring the rest in step (alarms, the profile on screen).
final class AppliedSync {
  const AppliedSync({
    this.itemIds = const {},
    this.days = const {},
    this.profile = false,
  });

  static const none = AppliedSync();

  /// This device's ids of the agenda items added, changed, or deleted.
  final Set<int> itemIds;

  /// The days whose Daily Note changed, as YYYYMMDD numbers.
  final Set<int> days;

  /// Whether the profile changed.
  final bool profile;

  bool get isEmpty => itemIds.isEmpty && days.isEmpty && !profile;

  AppliedSync and(AppliedSync other) => AppliedSync(
    itemIds: {...itemIds, ...other.itemIds},
    days: {...days, ...other.days},
    profile: profile || other.profile,
  );
}
