import 'dart:convert';

import 'package:dart_tournament_manager/features/live/data/supabase_live_tournament_uploader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('replaces the live viewer with an explicit HTML content type', () async {
    final viewerRequests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
      headers: const {'Authorization': 'Bearer test-access-token'},
      httpClient: MockClient((request) async {
        return http.Response(
          '[]',
          200,
          headers: const {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);
    final viewerHttpClient = MockClient((request) async {
      viewerRequests.add(request);
      return http.Response(
        '{"Key":"verein-live/index.html"}',
        200,
        headers: const {'content-type': 'application/json'},
      );
    });
    addTearDown(viewerHttpClient.close);

    await SupabaseLiveTournamentUploader(
      client: client,
      viewerHttpClient: viewerHttpClient,
    ).uploadViewer(
      '/verein-live/index.html',
      '<!doctype html><html><body>Turnier Live</body></html>',
    );

    expect(viewerRequests, hasLength(1));
    final request = viewerRequests.single;
    expect(request.method, 'POST');
    expect(
      request.url.path,
      '/storage/v1/object/live-tournament/verein-live/index.html',
    );
    expect(request.headers['content-type'], 'text/html; charset=utf-8');
    expect(request.headers['x-upsert'], 'true');
    expect(request.headers['authorization'], 'Bearer test-access-token');
    expect(utf8.decode(request.bodyBytes), contains('<!doctype html>'));
  });
}
