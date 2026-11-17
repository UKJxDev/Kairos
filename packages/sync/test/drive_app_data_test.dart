import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kairos_sync/kairos_sync.dart';
import 'package:flutter_test/flutter_test.dart';

/// A stand-in for Drive's app-data folder, answering the REST calls the
/// storage makes.
final class FakeDrive {
  final files = <String, (String name, List<int> bytes)>{};
  final requests = <http.Request>[];
  var _next = 0;

  /// Tokens Drive accepts; others get a 401.
  final validTokens = {'good'};

  late final client = MockClient((request) async {
    requests.add(request);
    final token = request.headers['Authorization']?.replaceFirst('Bearer ', '');
    if (!validTokens.contains(token)) return http.Response('', 401);
    final path = request.url.path;
    final query = request.url.queryParameters;

    if (request.method == 'GET' && path == '/drive/v3/files') {
      expect(query['spaces'], 'appDataFolder');
      return http.Response(
        jsonEncode({
          'files': [
            for (final MapEntry(key: id, value: (name, _)) in files.entries)
              {'id': id, 'name': name, 'modifiedTime': '2026-11-17T10:00:00Z'},
          ],
        }),
        200,
      );
    }
    if (request.method == 'GET' && path.startsWith('/drive/v3/files/')) {
      final file = files[path.split('/').last];
      return file == null
          ? http.Response('', 404)
          : http.Response.bytes(file.$2, 200);
    }
    if (request.method == 'POST' && path == '/upload/drive/v3/files') {
      expect(query['uploadType'], 'multipart');
      final body = utf8.decode(request.bodyBytes, allowMalformed: true);
      final metadata = jsonDecode(
        body.split('\r\n\r\n')[1].split('\r\n').first,
      ) as Map<String, Object?>;
      expect(metadata['parents'], ['appDataFolder']);
      final content = body.split('\r\n\r\n')[2].split('\r\n--').first;
      final id = 'id${++_next}';
      files[id] = (metadata['name']! as String, utf8.encode(content));
      return http.Response(jsonEncode({'id': id}), 200);
    }
    if (request.method == 'PATCH' &&
        path.startsWith('/upload/drive/v3/files/')) {
      final id = path.split('/').last;
      final file = files[id];
      if (file == null) return http.Response('', 404);
      files[id] = (file.$1, request.bodyBytes);
      return http.Response('{}', 200);
    }
    return http.Response('unexpected ${request.method} $path', 500);
  });
}

void main() {
  late FakeDrive drive;
  setUp(() => drive = FakeDrive());

  DriveAppDataStorage storage({
    String? Function()? token,
    List<String>? forgotten,
  }) => DriveAppDataStorage(
    token: ({bool prompt = false}) async => (token ?? () => 'good')(),
    forgetToken: (t) async => forgotten?.add(t),
    client: drive.client,
  );

  test('writes a new file, reads it back, and lists it', () async {
    final store = storage();
    await store.write('device-a.json', utf8.encode('{"a":1}'));
    final files = await store.list();
    expect(files.single.name, 'device-a.json');
    expect(utf8.decode(await store.read(files.single)), '{"a":1}');
  });

  test(
    'writing an existing name replaces it rather than adding another',
    () async {
      final store = storage();
      await store.write('device-a.json', utf8.encode('one'));
      await store.write('device-a.json', utf8.encode('two'));
      expect(drive.files, hasLength(1));
      expect(utf8.decode(drive.files.values.single.$2), 'two');

      // A fresh storage (e.g. after a restart) finds it by name too.
      await storage().write('device-a.json', utf8.encode('three'));
      expect(drive.files, hasLength(1));
      expect(utf8.decode(drive.files.values.single.$2), 'three');
    },
  );

  test('a file removed from Drive since is made again', () async {
    final store = storage();
    await store.write('device-a.json', utf8.encode('one'));
    drive.files.clear();
    await store.write('device-a.json', utf8.encode('two'));
    expect(utf8.decode(drive.files.values.single.$2), 'two');
  });

  test('lists only names with the prefix', () async {
    final store = storage();
    await store.write('device-a.json', utf8.encode('a'));
    await store.write('media/x.jpg', utf8.encode('x'));
    final devices = await store.list(prefix: 'device-');
    expect(devices.map((f) => f.name), ['device-a.json']);
  });

  test('an expired token is forgotten and the call retried once', () async {
    // The first token handed out has expired; fresh ones are good.
    var first = true;
    String next() {
      if (!first) return 'good';
      first = false;
      return 'stale';
    }

    final forgotten = <String>[];
    final store = storage(token: next, forgotten: forgotten);
    await store.write('device-a.json', utf8.encode('a'));
    expect(forgotten, ['stale']);
    expect(drive.files, hasLength(1));
  });

  test('without permission, says so', () async {
    final store = storage(token: () => null);
    expect(
      store.list(),
      throwsA(
        isA<SyncStorageException>().having(
          (e) => e.needsPermission,
          'needsPermission',
          isTrue,
        ),
      ),
    );
  });

  test(
    'a token Drive keeps refusing is reported, not retried forever',
    () async {
      final store = storage(token: () => 'revoked');
      await expectLater(store.list(), throwsA(isA<SyncStorageException>()));
      expect(drive.requests, hasLength(2));
    },
  );
}
