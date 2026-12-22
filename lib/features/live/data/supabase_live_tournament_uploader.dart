import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../accounts/data/supabase_account_config.dart';
import '../application/live_tournament_config.dart';
import 'live_tournament_uploader.dart';

/// Publishes through guarded database functions and reads only the legacy
/// fixed-channel object while upgrading older publications.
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

  @override
  String? get publicApiKey => SupabaseAccountConfig.anonKey;

  SupabaseClient get _requiredClient {
    final client = _client;
    if (client == null) {
      throw StateError('Supabase ist nicht initialisiert.');
    }
    return client;
  }

  @override
  Future<void> publishLivePublication({
    required String publicationId,
    required String tournamentId,
    required Map<String, dynamic> payload,
    required String revocationToken,
  }) async {
    final result = await _requiredClient.rpc(
      'publish_live_tournament',
      params: {
        'p_publication_id': publicationId,
        'p_tournament_id': tournamentId,
        'p_payload': payload,
        'p_revocation_token': revocationToken,
      },
    );
    if (result != true) {
      throw StateError('Live-Veröffentlichung wurde serverseitig abgelehnt.');
    }
  }

  @override
  Future<bool> revokeLivePublication({
    required String publicationId,
    String? revocationToken,
  }) async {
    final result = await _requiredClient.rpc(
      'revoke_live_tournament',
      params: {
        'p_publication_id': publicationId,
        'p_revocation_token': revocationToken,
      },
    );
    return result == true;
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
    if (response.statusCode == 404 ||
        (response.statusCode == 400 && _isNotFoundBody(response.body))) {
      return null;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(
        'Live-Daten konnten nicht gelesen werden (${response.statusCode}): '
        '${response.body}',
      );
    }
    return response.bodyBytes;
  }

  bool _isNotFoundBody(String body) {
    final lower = body.toLowerCase();
    return lower.contains('nosuchkey') ||
        lower.contains('not_found') ||
        lower.contains('object not found') ||
        lower.contains('"statuscode":"404"') ||
        lower.contains('"statuscode":404');
  }

  @override
  @override
  Future<void> deleteJson(String path) async {
    await _requiredClient.storage.from(LiveTournamentConfig.bucket).remove([
      path,
    ]);
  }
}
