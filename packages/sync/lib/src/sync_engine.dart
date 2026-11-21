import 'dart:convert';

import 'package:kairos_core/kairos_core.dart';

import 'media_files.dart';
import 'sync_storage.dart';

/// What one sync did.
final class SyncReport {
  const SyncReport({
    required this.applied,
    required this.devices,
    this.skipped = 0,
    this.uploaded = 0,
    this.downloaded = 0,
  });

  /// What changed on this device.
  final AppliedSync applied;

  /// How many other devices' files were read.
  final int devices;

  /// Files left unread because a newer version of Kairos wrote them.
  final int skipped;

  /// Media files sent to and fetched from the storage.
  final int uploaded;
  final int downloaded;
}

/// Syncs this device with the others through a shared [SyncStorage].
///
/// Each device keeps one file there, `device-<id>.json`, holding everything
/// it has (see [SyncSnapshot]), and only ever writes its own: a sync reads
/// every other device's file, takes in whatever wins under the merge rule,
/// then writes this device's file as it now stands.
///
/// With [media], the photos and images the data refers to travel too, as
/// `media/<ref>` files: any this device has that the storage lacks are sent
/// before its file is written (so no device sees a reference without its
/// file), and any it lacks are fetched after taking in the others' changes.
final class SyncEngine {
  SyncEngine({
    required this.storage,
    required this.source,
    required this.deviceId,
    this.media,
  });

  final SyncStorage storage;
  final SyncSource source;
  final String deviceId;
  final MediaFiles? media;

  static const _prefix = 'device-';
  static const _mediaPrefix = 'media/';

  /// When each other device's file was last changed, as of the last sync.
  final _seen = <String, DateTime?>{};

  /// Whether another device's file changed since the last [sync] (or a new
  /// device appeared): a cheap check (one listing) to run often, syncing
  /// only when it says so.
  Future<bool> othersChanged() async {
    final own = fileName(deviceId);
    final others = [
      for (final file in await storage.list(prefix: _prefix))
        if (file.name != own) file,
    ];
    if (others.length != _seen.length) return true;
    return others.any(
      (file) =>
          !_seen.containsKey(file.name) ||
          file.modifiedAt == null ||
          _seen[file.name] != file.modifiedAt,
    );
  }

  static String fileName(String deviceId) => '$_prefix$deviceId.json';

  Future<SyncReport> sync() async {
    final own = fileName(deviceId);
    var applied = AppliedSync.none;
    var devices = 0, skipped = 0;
    final files = await storage.list(prefix: _prefix);
    _seen
      ..clear()
      ..addAll({
        for (final file in files)
          if (file.name != own) file.name: file.modifiedAt,
      });
    for (final file in files) {
      if (file.name == own) continue;
      final json = jsonDecode(
        utf8.decode(await storage.read(file)),
      ) as Map<String, Object?>;
      if ((json['format'] as int? ?? 0) > SyncSnapshot.format) {
        skipped++;
        continue;
      }
      devices++;
      final changes = (await source.snapshot()).changesFrom(
        SyncSnapshot.fromJson(json),
      );
      if (!changes.isEmpty) applied = applied.and(await source.apply(changes));
    }
    final snapshot = await source.snapshot();
    var uploaded = 0, downloaded = 0;
    final media = this.media;
    if (media != null) {
      final stored = {
        for (final file in await storage.list(prefix: _mediaPrefix))
          file.name.substring(_mediaPrefix.length): file,
      };
      for (final ref in mediaRefs(snapshot)) {
        final file = stored[ref];
        final here = await media.exists(ref);
        if (here && file == null) {
          await storage.write('$_mediaPrefix$ref', await media.read(ref));
          uploaded++;
        } else if (!here && file != null) {
          await media.write(ref, await storage.read(file));
          downloaded++;
        }
      }
    }
    await storage.write(
      own,
      utf8.encode(jsonEncode({...snapshot.toJson(), 'device': deviceId})),
    );
    return SyncReport(
      applied: applied,
      devices: devices,
      skipped: skipped,
      uploaded: uploaded,
      downloaded: downloaded,
    );
  }

  /// The media [snapshot] refers to: photos of items and the profile, and
  /// images on Daily Notes (not those of deleted records), as safe
  /// references.
  static Set<String> mediaRefs(SyncSnapshot snapshot) => {
    for (final item in snapshot.items.values)
      if (!item.deleted)
        if (item.data['photoPath'] case final String ref) ref,
    if (snapshot.profile?.data['photoPath'] case final String ref) ref,
    for (final note in snapshot.notes.values)
      for (final element in note.canvas.elements) ?element.imagePath,
  }..retainWhere(isSafeMediaRef);
}
