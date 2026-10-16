import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// The app's own files folder, where photos and images are kept (in
/// subfolders such as `agenda_photos`).
Future<String> appFilesFolder() async =>
    (await getApplicationDocumentsDirectory()).path;

/// Takes or picks photos and keeps them as plain files in the app's private
/// storage, so items can refer to them by path.
final class PhotoFiles {
  /// Keeps photos in [folderName] in the app's documents folder.
  PhotoFiles({this.folderName = 'agenda_photos'});

  final String folderName;
  final _picker = ImagePicker();

  Future<Directory> _folder() async {
    final documents = await getApplicationDocumentsDirectory();
    return Directory('${documents.path}/$folderName').create(recursive: true);
  }

  /// Takes a photo with the camera ([fromCamera]) or picks one from the
  /// gallery, copies it into app storage, and returns its path — or null if
  /// the user cancelled.
  Future<String?> pick({required bool fromCamera}) async {
    final picked = await _picker.pickImage(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 2048,
      maxHeight: 2048,
      imageQuality: 85,
    );
    if (picked == null) return null;
    final folder = await _folder();
    final extension = picked.name.contains('.')
        ? picked.name.substring(picked.name.lastIndexOf('.'))
        : '.jpg';
    final target =
        '${folder.path}/${DateTime.now().microsecondsSinceEpoch}$extension';
    await File(picked.path).copy(target);
    return target;
  }

  /// Removes the photo file at [path], if it exists.
  Future<void> delete(String path) async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  }
}
