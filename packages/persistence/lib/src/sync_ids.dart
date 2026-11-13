import 'dart:math';

final _random = Random.secure();

/// A new random id for a synced record: 32 hex digits (128 bits), so ids
/// made on different devices never clash.
String newSyncId() => [
  for (var i = 0; i < 16; i++)
    _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
].join();

/// Milliseconds since the epoch (UTC): when a change was made, for sync.
typedef SyncClock = int Function();

/// The phone's clock, as a [SyncClock].
int systemSyncClock() => DateTime.now().millisecondsSinceEpoch;
