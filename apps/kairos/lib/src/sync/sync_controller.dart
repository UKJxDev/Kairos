import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_sync/kairos_sync.dart';

/// What sync needs from the rest of the app, supplied by `main` (a fake in
/// tests).
abstract interface class SyncBackend {
  /// Whether the user turned sync on, as stored.
  Future<bool> enabled();
  Future<void> setEnabled(bool enabled);

  /// When sync last finished, as stored.
  Future<DateTime?> lastSyncedAt();
  Future<void> setLastSyncedAt(DateTime time);

  /// Asks the user to let Kairos use its Google Drive folder; whether they
  /// did. Throws, with words for the user, when they can't be asked.
  Future<bool> requestAccess();

  /// Gets this device ready for its first sync: the profile made while
  /// setting it up gives way to one from the user's other devices.
  Future<void> prepareFirstSync();

  /// Syncs once with the other devices.
  Future<SyncReport> sync();

  /// Whether another device changed something since the last [sync]: a
  /// cheap check, run often.
  Future<bool> othersChanged();

  /// Fires whenever synced data changes on this device.
  Stream<void> get localChanges;
}

/// Sync for the app: whether it's on, whether it's running, when it last
/// finished, and what went wrong. Syncs when turned on, when the app opens
/// or comes back, a couple of seconds after a change here, within [poll]
/// of a change on another device while the app is open, and on request.
class SyncController extends ChangeNotifier {
  SyncController(
    this._backend, {
    this.settle = const Duration(seconds: 2),
    this.poll = const Duration(seconds: 10),
    this.now = DateTime.now,
  });

  final SyncBackend _backend;

  /// How long after the last change a sync waits, so a burst of edits
  /// syncs once.
  final Duration settle;

  /// How often, while the app is open, to check for other devices'
  /// changes.
  final Duration poll;
  Timer? _polling;
  var _checking = false;
  final DateTime Function() now;

  bool get enabled => _enabled;
  bool _enabled = false;

  bool get syncing => _syncing;
  bool _syncing = false;

  DateTime? get lastSyncedAt => _lastSyncedAt;
  DateTime? _lastSyncedAt;

  /// Why the last sync (or turning it on) failed, in words for the user.
  String? get error => _error;
  String? _error;

  /// Whether the user must allow Drive access again before sync can work.
  bool get needsPermission => _needsPermission;
  bool _needsPermission = false;

  /// What each sync changed on this device, when it changed something.
  Stream<AppliedSync> get applied => _applied.stream;
  final _applied = StreamController<AppliedSync>.broadcast();

  StreamSubscription<void>? _changes;
  AppLifecycleListener? _lifecycle;
  Timer? _timer;
  var _again = false;

  /// Our own writes arrive as changes a moment after a sync; ignore them.
  DateTime _quietUntil = DateTime.fromMillisecondsSinceEpoch(0);

  /// Reads the stored settings, starts listening, and syncs if it's on.
  Future<void> start() async {
    _enabled = await _backend.enabled();
    _lastSyncedAt = await _backend.lastSyncedAt();
    notifyListeners();
    _changes = _backend.localChanges.listen((_) => _changed());
    _lifecycle = AppLifecycleListener(
      onResume: _resumed,
      // In the background, no checking: it catches up on coming back.
      onHide: _stopPolling,
    );
    if (_enabled) {
      _startPolling();
      unawaited(syncNow());
    }
  }

  void _startPolling() {
    _polling?.cancel();
    _polling = Timer.periodic(poll, (_) => _check());
  }

  void _stopPolling() {
    _polling?.cancel();
    _polling = null;
  }

  /// Syncs if another device changed something. Quiet on failure: the
  /// next full sync reports problems.
  Future<void> _check() async {
    if (!_enabled || _syncing || _checking) return;
    _checking = true;
    try {
      if (await _backend.othersChanged()) await syncNow();
    } catch (_) {
      // Offline, say; try again next time.
    } finally {
      _checking = false;
    }
  }

  /// Turns sync on, first asking for Drive access.
  Future<void> enable() async {
    _error = null;
    notifyListeners();
    final bool allowed;
    try {
      allowed = await _backend.requestAccess();
    } catch (error) {
      _error = '$error';
      notifyListeners();
      return;
    }
    if (!allowed) {
      _error = 'Kairos needs access to Google Drive to sync.';
      notifyListeners();
      return;
    }
    _needsPermission = false;
    if (!_enabled) {
      await _backend.setEnabled(true);
      _enabled = true;
    }
    notifyListeners();
    _startPolling();
    await syncNow();
  }

  /// Turns sync off. Nothing already synced is removed.
  Future<void> disable() async {
    // Off at once, so changes made right after (e.g. logging out clearing
    // the profile) never sync.
    _enabled = false;
    _timer?.cancel();
    _stopPolling();
    _error = null;
    _needsPermission = false;
    notifyListeners();
    await _backend.setEnabled(false);
  }

  /// Syncs now (if it's on). A request while syncing runs once more after.
  Future<void> syncNow() async {
    if (!_enabled) return;
    if (_syncing) {
      _again = true;
      return;
    }
    _timer?.cancel();
    _syncing = true;
    _error = null;
    notifyListeners();
    try {
      if (_lastSyncedAt == null) await _backend.prepareFirstSync();
      final report = await _backend.sync();
      final finished = now();
      await _backend.setLastSyncedAt(finished);
      _lastSyncedAt = finished;
      _needsPermission = false;
      if (!report.applied.isEmpty) _applied.add(report.applied);
    } on SyncStorageException catch (error) {
      _error = error.message;
      _needsPermission = error.needsPermission;
    } catch (error) {
      _error = 'Sync didn\'t finish: $error';
    } finally {
      _syncing = false;
      _quietUntil = now().add(const Duration(seconds: 2));
      notifyListeners();
    }
    if (_again) {
      _again = false;
      await syncNow();
    }
  }

  void _changed() {
    if (!_enabled || _syncing || now().isBefore(_quietUntil)) return;
    _timer?.cancel();
    _timer = Timer(settle, syncNow);
  }

  void _resumed() {
    if (_enabled) _startPolling();
    final last = _lastSyncedAt;
    if (last == null || now().difference(last) > const Duration(seconds: 30)) {
      unawaited(syncNow());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _stopPolling();
    _changes?.cancel();
    _lifecycle?.dispose();
    _applied.close();
    super.dispose();
  }
}
