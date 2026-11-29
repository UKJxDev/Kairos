import 'package:kairos_persistence/kairos_persistence.dart';
import 'package:kairos_platform_integrations/kairos_platform_integrations.dart';
import 'package:kairos_sync/kairos_sync.dart';

import 'sync_controller.dart';

/// The real [SyncBackend]: this phone's database and media files (in
/// [filesFolder]), the user's Google Drive app folder, and Google sign-in
/// for Drive access.
final class AppSyncBackend implements SyncBackend {
  AppSyncBackend(KairosDatabase db, this._google, String filesFolder)
    : assert(
        GoogleAccounts.driveScope == DriveAppDataStorage.scope,
        'Sign-in must ask for the scope the Drive storage uses',
      ),
      _source = DriftSyncSource(db, mediaRoot: filesFolder),
      _media = DirectoryMediaFiles(filesFolder) {
    _storage = DriveAppDataStorage(
      token: _google.driveAccessToken,
      forgetToken: _google.forgetDriveToken,
    );
  }

  final GoogleAccounts _google;
  final DriftSyncSource _source;
  final DirectoryMediaFiles _media;
  late final DriveAppDataStorage _storage;

  @override
  Future<bool> enabled() => _source.enabled();

  @override
  Future<void> setEnabled(bool enabled) => _source.setEnabled(enabled);

  @override
  Future<DateTime?> lastSyncedAt() => _source.lastSyncedAt();

  @override
  Future<void> setLastSyncedAt(DateTime time) => _source.setLastSyncedAt(time);

  @override
  Future<bool> requestAccess() async =>
      await _google.driveAccessToken(prompt: true) != null;

  @override
  Future<void> prepareFirstSync() => _source.yieldProfile();

  /// One engine for the app's life, so it remembers what it last saw.
  late final Future<SyncEngine> _engine = _source.deviceId().then(
    (deviceId) => SyncEngine(
      storage: _storage,
      source: _source,
      deviceId: deviceId,
      media: _media,
    ),
  );

  @override
  Future<SyncReport> sync() async => (await _engine).sync();

  @override
  Future<bool> othersChanged() async => (await _engine).othersChanged();

  @override
  Stream<void> get localChanges => _source.watchChanges();
}
