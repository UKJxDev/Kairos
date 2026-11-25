import 'dart:io';

/// This device's media files (photos, canvas images), by their portable
/// reference: the path inside the app's own folder, e.g.
/// `agenda_photos/123.jpg`.
abstract interface class MediaFiles {
  Future<bool> exists(String ref);
  Future<List<int>> read(String ref);
  Future<void> write(String ref, List<int> bytes);
}

/// [MediaFiles] in the folder [root] (the app's documents folder).
final class DirectoryMediaFiles implements MediaFiles {
  DirectoryMediaFiles(this.root);

  final String root;

  File _file(String ref) => File('$root/$ref');

  @override
  Future<bool> exists(String ref) => _file(ref).exists();

  @override
  Future<List<int>> read(String ref) => _file(ref).readAsBytes();

  @override
  Future<void> write(String ref, List<int> bytes) async {
    final file = _file(ref);
    await file.parent.create(recursive: true);
    // Written aside and moved into place, so a half-written file never
    // shows up as the photo.
    final partial = File('${file.path}.partial');
    await partial.writeAsBytes(bytes, flush: true);
    await partial.rename(file.path);
  }
}

/// Whether [ref] is a safe reference: relative, and staying inside the
/// app's folder.
bool isSafeMediaRef(String ref) =>
    ref.isNotEmpty &&
    !ref.startsWith('/') &&
    !ref.split('/').any((part) => part == '..' || part.isEmpty);
