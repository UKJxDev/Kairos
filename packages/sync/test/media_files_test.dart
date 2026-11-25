import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kairos_sync/kairos_sync.dart';

void main() {
  test(
    'files are written into subfolders and read back, with no leftovers',
    () async {
      final root = await Directory.systemTemp.createTemp('kairos_media');
      addTearDown(() => root.delete(recursive: true));
      final media = DirectoryMediaFiles(root.path);

      expect(await media.exists('agenda_photos/p.jpg'), isFalse);
      await media.write('agenda_photos/p.jpg', [1, 2, 3]);
      expect(await media.exists('agenda_photos/p.jpg'), isTrue);
      expect(await media.read('agenda_photos/p.jpg'), [1, 2, 3]);
      expect(
        Directory('${root.path}/agenda_photos').listSync().map((f) => f.path),
        ['${root.path}/agenda_photos/p.jpg'],
      );
    },
  );

  test('only references inside the app folder are safe', () {
    expect(isSafeMediaRef('agenda_photos/p.jpg'), isTrue);
    expect(isSafeMediaRef('../databases/kairos.sqlite'), isFalse);
    expect(isSafeMediaRef('/etc/hosts'), isFalse);
    expect(isSafeMediaRef('a//b'), isFalse);
    expect(isSafeMediaRef(''), isFalse);
  });
}
