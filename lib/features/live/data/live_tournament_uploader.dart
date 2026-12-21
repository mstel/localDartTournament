/// Storage boundary for the spectator channel. Kept abstract so publishing can
/// be unit-tested without a Supabase client.
abstract class LiveTournamentUploader {
  String? get currentUserId;
  String? get publicApiKey;

  Future<void> publishLivePublication({
    required String publicationId,
    required String tournamentId,
    required Map<String, dynamic> payload,
    required String revocationToken,
  });

  Future<bool> revokeLivePublication({
    required String publicationId,
    String? revocationToken,
  });

  /// Reads or removes the old fixed-channel object during migration only.
  Future<List<int>?> readJson(String path);

  Future<void> deleteJson(String path);
}

class InMemoryLiveTournamentUploader implements LiveTournamentUploader {
  final legacyJson = <String, List<int>>{};
  final deleted = <String>[];
  final publications = <String, _InMemoryLivePublication>{};
  int publishCount = 0;

  @override
  String? currentUserId;

  @override
  String? publicApiKey = 'test-public-key';

  @override
  Future<void> publishLivePublication({
    required String publicationId,
    required String tournamentId,
    required Map<String, dynamic> payload,
    required String revocationToken,
  }) async {
    final userId = currentUserId;
    if (userId == null) throw StateError('Anmeldung erforderlich.');
    final existing = publications[publicationId];
    if (existing != null && existing.ownerId != userId) {
      throw StateError('Veröffentlichung gehört einem anderen Konto.');
    }
    publications[publicationId] = _InMemoryLivePublication(
      ownerId: userId,
      tournamentId: tournamentId,
      payload: Map<String, dynamic>.unmodifiable(payload),
      revocationToken: revocationToken,
    );
    publishCount++;
  }

  @override
  Future<bool> revokeLivePublication({
    required String publicationId,
    String? revocationToken,
  }) async {
    final publication = publications[publicationId];
    if (publication == null) return true;
    if (publication.ownerId != currentUserId &&
        publication.revocationToken != revocationToken) {
      return false;
    }
    publications.remove(publicationId);
    return true;
  }

  @override
  Future<List<int>?> readJson(String path) async {
    final bytes = legacyJson[path];
    return bytes == null ? null : List<int>.unmodifiable(bytes);
  }

  @override
  Future<void> deleteJson(String path) async {
    if (currentUserId == null) throw StateError('Anmeldung erforderlich.');
    legacyJson.remove(path);
    deleted.add(path);
  }
}

class _InMemoryLivePublication {
  const _InMemoryLivePublication({
    required this.ownerId,
    required this.tournamentId,
    required this.payload,
    required this.revocationToken,
  });

  final String ownerId;
  final String tournamentId;
  final Map<String, dynamic> payload;
  final String revocationToken;
}
