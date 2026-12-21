import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../accounts/data/supabase_account_config.dart';
import '../application/live_tournament_config.dart';
import 'live_tournament_uploader.dart';

/// Writes only the dedicated live bucket. The private backup bucket is never
/// touched here.
class SupabaseLiveTournamentUploader implements LiveTournamentUploader {
  SupabaseLiveTournamentUploader({
    SupabaseClient? client,
    http.Client? viewerHttpClient,
  }) : _injectedClient = client,
       _viewerHttpClient = viewerHttpClient;

  final SupabaseClient? _injectedClient;
  final http.Client? _viewerHttpClient;
  SupabaseClient? get _client => SupabaseAccountBootstrap.isInitialized
      ? (_injectedClient ?? Supabase.instance.client)
      : _injectedClient;

  @override
  String? get currentUserId {
    try {
      return _client?.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  SupabaseClient get _requiredClient {
    final client = _client;
    if (client == null) {
      throw StateError('Supabase ist nicht initialisiert.');
    }
    return client;
  }

  @override
  Future<void> uploadJson(String path, List<int> bytes) async {
    await _requiredClient.storage
        .from(LiveTournamentConfig.bucket)
        .uploadBinary(
          path,
          Uint8List.fromList(bytes),
          fileOptions: const FileOptions(
            upsert: true,
            contentType: 'application/json',
            cacheControl: '0',
          ),
        );
  }

  @override
  Future<List<int>?> readJson(String path) async {
    final client = _requiredClient;
    final bucket = LiveTournamentConfig.bucket;
    final encodedPath = path.split('/').map(Uri.encodeComponent).join('/');
    final uri = Uri.parse(
      '${client.storage.url}/object/public/$bucket/$encodedPath',
    );
    final response = _viewerHttpClient == null
        ? await http.get(uri, headers: client.storage.headers)
        : await _viewerHttpClient.get(uri, headers: client.storage.headers);
    if (response.statusCode == 404) return null;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(
        'Live-Daten konnten nicht gelesen werden (${response.statusCode}): '
        '${response.body}',
      );
    }
    return response.bodyBytes;
  }

  @override
  Future<void> uploadViewer(String path, String html) async {
    final client = _requiredClient;
    final bucket = LiveTournamentConfig.bucket;
    final normalizedPath = path.startsWith('/') ? path.substring(1) : path;
    final encodedPath = normalizedPath
        .split('/')
        .map(Uri.encodeComponent)
        .join('/');
    final uri = Uri.parse('${client.storage.url}/object/$bucket/$encodedPath');

    // Cache-busting stamp ensures ETag/content changes so stale CDN/object
    // metadata is less likely to be reused.
    final stamp = DateTime.now().toUtc().toIso8601String();
    final bodyHtml = html.contains('</html>')
        ? html.replaceFirst(
            '</html>',
            '<!-- live-published-at:$stamp -->\n</html>',
          )
        : '$html\n<!-- live-published-at:$stamp -->';
    final bytes = Uint8List.fromList(utf8.encode(bodyHtml));
    final headers = <String, String>{...client.storage.headers};
    final session = client.auth.currentSession;
    final hasAuthorization = headers.keys.any(
      (key) => key.toLowerCase() == 'authorization',
    );
    if (!hasAuthorization && session?.accessToken != null) {
      headers['Authorization'] = 'Bearer ${session!.accessToken}';
    }
    if (!headers.keys.any((key) => key.toLowerCase() == 'apikey')) {
      final anonKey = SupabaseAccountConfig.anonKey;
      if (anonKey.isNotEmpty) headers['apikey'] = anonKey;
    }
    if (!headers.keys.any((key) => key.toLowerCase() == 'authorization')) {
      throw StateError(
        'Live-Viewer-Upload fehlgeschlagen: Anmeldung/Authorization fehlt.',
      );
    }

    // Supabase Storage stored multipart viewer uploads as text/plain in this
    // project. A raw body with Content-Type on the request stores HTML MIME
    // metadata correctly, including when replacing the existing object.
    headers['Content-Type'] = 'text/html; charset=utf-8';
    headers['x-upsert'] = 'true';
    headers['cache-control'] = '60';
    final response = _viewerHttpClient == null
        ? await http.post(uri, headers: headers, body: bytes)
        : await _viewerHttpClient.post(uri, headers: headers, body: bytes);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(
        'Live-Viewer-Upload fehlgeschlagen (${response.statusCode}): '
        '${response.body}',
      );
    }
  }

  @override
  Future<void> deleteJson(String path) async {
    await _requiredClient.storage.from(LiveTournamentConfig.bucket).remove([
      path,
    ]);
  }
}
