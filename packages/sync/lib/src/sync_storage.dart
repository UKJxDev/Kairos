/// A file in the shared sync storage.
final class StoredFile {
  const StoredFile({required this.id, required this.name, this.modifiedAt});

  /// The storage's own id for the file.
  final String id;

  /// The file's name, unique within the storage (e.g. `device-<id>.json`).
  final String name;

  final DateTime? modifiedAt;

  @override
  String toString() => 'StoredFile($name)';
}

/// Why talking to the sync storage didn't work, in words for the user.
final class SyncStorageException implements Exception {
  const SyncStorageException(this.message, {this.needsPermission = false});

  final String message;

  /// Whether the user must (again) allow Kairos to use the storage.
  final bool needsPermission;

  @override
  String toString() => message;
}

/// Where devices leave their sync files for each other: named files, each
/// read and replaced whole.
abstract interface class SyncStorage {
  /// Every file, optionally only those whose names start with [prefix].
  Future<List<StoredFile>> list({String prefix = ''});

  /// The contents of [file].
  Future<List<int>> read(StoredFile file);

  /// Stores [bytes] as the file called [name], replacing it if it exists.
  Future<void> write(String name, List<int> bytes);
}
