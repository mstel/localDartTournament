import 'dart:convert';

import 'package:dart_tournament_manager/features/live/data/supabase_live_tournament_uploader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('publishes live data through the guarded database RPC', () async {
    final requests = <http.Request>[];
    final token = List.filled(43, 'a').join();
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
      headers: const {'Authorization': 'Bearer test-access-token'},
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(
          'true',
          200,
          request: request,
          headers: const {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);

    await SupabaseLiveTournamentUploader(client: client).publishLivePublication(
      publicationId: '5dc4e7a9-a2e4-443f-8b78-8e493df42b3b',
      tournamentId: 'cup-2026',
      payload: const {'tournamentId': 'cup-2026'},
      revocationToken: token,
    );

    expect(requests, hasLength(1));
    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/rest/v1/rpc/publish_live_tournament');
    expect(request.headers['authorization'], 'Bearer test-access-token');
    expect(jsonDecode(utf8.decode(request.bodyBytes)), {
      'p_publication_id': '5dc4e7a9-a2e4-443f-8b78-8e493df42b3b',
      'p_tournament_id': 'cup-2026',
      'p_payload': {'tournamentId': 'cup-2026'},
      'p_revocation_token': token,
    });
  });
}
