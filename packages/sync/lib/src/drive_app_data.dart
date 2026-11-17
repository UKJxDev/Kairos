import 'dart:convert';

import 'package:http/http.dart' as http;

import 'sync_storage.dart';

/// Gives an access token for the Drive app-data scope, or null when the user
/// hasn't allowed it. With [prompt], may ask the user to allow it.
typedef DriveTokenSource = Future<String?> Function({bool prompt});

/// [SyncStorage] in the user's own Google Drive, in the hidden folder only
/// Kairos can see (Drive's `appDataFolder`). Nothing goes to a Kairos
/// server.
final class DriveAppDataStorage implements SyncStorage {
  DriveAppDataStorage({
    required this._token,
    this._forgetToken,
    http.Client? client,
  }) : _client = client ?? http.Client();

  /// The OAuth scope this storage needs.
  static const scope = 'https://www.googleapis.com/auth/drive.appdata';

  static const _api = 'https://www.googleapis.com/drive/v3/files';
  static const _upload = 'https://www.googleapis.com/upload/drive/v3/files';

  final DriveTokenSource _token;
  final Future<void> Function(String token)? _forgetToken;
  final http.Client _client;

  /// File ids by name, as last seen, so replacing a file needn't look it up.
  final _ids = <String, String>{};

  /// Sends the request [build] makes with a token; if Drive says the token
  /// is no longer good, forgets it and tries once more with a fresh one.
  /// A 404 is returned as is with [allowNotFound], else thrown.
  Future<http.Response> _send(
    Future<http.Response> Function(Map<String, String> auth) build, {
    bool allowNotFound = false,
  }) async {
    for (var attempt = 0; ; attempt++) {
      final token = await _token();
      if (token == null) {
        throw const SyncStorageException(
          'Allow Kairos to use Google Drive to sync.',
          needsPermission: true,
        );
      }
      final http.Response response;
      try {
        response = await build({'Authorization': 'Bearer $token'});
      } on http.ClientException catch (error) {
        throw SyncStorageException(
          'Couldn\'t reach Google Drive. Check your connection. ($error)',
        );
      }
      if (response.statusCode == 401 && attempt == 0) {
        await _forgetToken?.call(token);
        continue;
      }
      if (response.statusCode == 404 && allowNotFound) return response;
      if (response.statusCode >= 300) {
        final forbidden =
            response.statusCode == 401 || response.statusCode == 403;
        throw SyncStorageException(
          forbidden
              ? 'Google Drive refused access (${response.statusCode}). '
                    'Allow Kairos to use Google Drive and try again.'
              : 'Google Drive had a problem (${response.statusCode}). '
                    'Try again later.',
          needsPermission: forbidden,
        );
      }
      return response;
    }
  }

  @override
  Future<List<StoredFile>> list({String prefix = ''}) async {
    final files = <StoredFile>[];
    String? page;
    do {
      final uri = Uri.parse(_api).replace(
        queryParameters: {
          'spaces': 'appDataFolder',
          'fields': 'nextPageToken,files(id,name,modifiedTime)',
          'pageSize': '1000',
          if (prefix.isNotEmpty) 'q': "name contains '${_quoted(prefix)}'",
          'pageToken': ?page,
        },
      );
      final response = await _send((auth) => _client.get(uri, headers: auth));
      final json = jsonDecode(response.body) as Map<String, Object?>;
      for (final file in (json['files'] as List?) ?? const []) {
        final map = file as Map<String, Object?>;
        final name = map['name']! as String;
        // "contains" matches anywhere in the name; keep true prefixes.
        if (!name.startsWith(prefix)) continue;
        final stored = StoredFile(
          id: map['id']! as String,
          name: name,
          modifiedAt: DateTime.tryParse(map['modifiedTime'] as String? ?? ''),
        );
        _ids[name] = stored.id;
        files.add(stored);
      }
      page = json['nextPageToken'] as String?;
    } while (page != null);
    return files;
  }

  @override
  Future<List<int>> read(StoredFile file) async {
    final uri = Uri.parse('$_api/${file.id}')
        .replace(queryParameters: {'alt': 'media'});
    final response = await _send((auth) => _client.get(uri, headers: auth));
    return response.bodyBytes;
  }

  @override
  Future<void> write(String name, List<int> bytes) async {
    var id = _ids[name];
    if (id == null) {
      final existing = await list(prefix: name);
      id = existing.where((f) => f.name == name).firstOrNull?.id;
    }
    if (id != null) {
      final uri = Uri.parse('$_upload/$id')
          .replace(queryParameters: {'uploadType': 'media'});
      final response = await _send(
        (auth) => _client.patch(
          uri,
          headers: {...auth, 'Content-Type': 'application/octet-stream'},
          body: bytes,
        ),
        allowNotFound: true,
      );
      if (response.statusCode != 404) return;
      // Gone since we saw it: make it afresh.
      _ids.remove(name);
    }
    // A new file: its name and folder, then its contents, in one request.
    const boundary = 'kairos-sync-boundary';
    final metadata = jsonEncode({
      'name': name,
      'parents': ['appDataFolder'],
    });
    final body = <int>[
      ...utf8.encode(
        '--$boundary\r\n'
        'Content-Type: application/json; charset=UTF-8\r\n\r\n'
        '$metadata\r\n'
        '--$boundary\r\n'
        'Content-Type: application/octet-stream\r\n\r\n',
      ),
      ...bytes,
      ...utf8.encode('\r\n--$boundary--'),
    ];
    final uri = Uri.parse(_upload)
        .replace(queryParameters: {'uploadType': 'multipart', 'fields': 'id'});
    final response = await _send(
      (auth) => _client.post(
        uri,
        headers: {
          ...auth,
          'Content-Type': 'multipart/related; boundary=$boundary',
        },
        body: body,
      ),
    );
    final created = jsonDecode(response.body) as Map<String, Object?>;
    _ids[name] = created['id']! as String;
  }

  static String _quoted(String text) =>
      text.replaceAll(r'\', r'\\').replaceAll("'", r"\'");
}
