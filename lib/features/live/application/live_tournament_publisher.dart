import 'dart:convert';
import 'dart:math';

import 'package:uuid/uuid.dart';

import '../../tournaments/data/app_database.dart';
import '../../tournaments/domain/tournament_models.dart';
import '../data/live_tournament_uploader.dart';
import 'live_tournament_config.dart';
import 'live_tournament_payload_builder.dart';

enum LivePublishStatus {
  published,
  disabled,
  notSignedIn,
  alreadyActive,
  finished,
}

class LivePublishResult {
  const LivePublishResult({
    required this.status,
    this.url,
    this.generatedAt,
    this.message,
    this.remoteCleared = false,
    this.credentialsChanged = false,
  });

  final LivePublishStatus status;
  final String? url;
  final DateTime? generatedAt;
  final String? message;
  final bool remoteCleared;
  final bool credentialsChanged;

  bool get isPublished => status == LivePublishStatus.published;
}

/// Publishes a private-by-default database row behind a random public ID.
class LiveTournamentPublisher {
  LiveTournamentPublisher({
    required LiveTournamentUploader uploader,
    LiveTournamentPayloadBuilder? builder,
  }) : _uploader = uploader,
       _builder = builder ?? const LiveTournamentPayloadBuilder();

  final LiveTournamentUploader _uploader;
  final LiveTournamentPayloadBuilder _builder;

  Future<LivePublishResult> publish(
    CreatedTournament tournament, {
    Map<String, PlayerProfile> profiles = const {},
  }) async {
    if (!tournament.tournamentSettings.liveVisible) {
      final deleted = await _revoke(tournament);
      return LivePublishResult(
        status: LivePublishStatus.disabled,
        remoteCleared: deleted,
        message: deleted ? null : _revokeFailureMessage,
      );
    }
    if (tournament.finishedAt != null) {
      final deleted = await _revoke(tournament);
      return LivePublishResult(
        status: LivePublishStatus.finished,
        remoteCleared: deleted,
        message: deleted
            ? 'Das Turnier ist beendet; die Live-Ansicht wurde deaktiviert.'
            : 'Das Turnier ist beendet, aber die Live-Daten konnten nicht '
                  'widerrufen werden. Sie können weiterhin öffentlich sein.',
      );
    }
    if (_uploader.currentUserId == null) {
      return const LivePublishResult(
        status: LivePublishStatus.notSignedIn,
        message: 'Für eine neue Live-Veröffentlichung bitte anmelden.',
      );
    }

    final publicApiKey = _uploader.publicApiKey;
    if (publicApiKey == null || publicApiKey.isEmpty) {
      throw StateError('Der öffentliche Supabase-Client-Key fehlt.');
    }

    final legacy = await _uploader.readJson(LiveTournamentConfig.payloadObject);
    if (legacy != null) {
      final legacyTournamentId = _decodePayload(legacy)['tournamentId'];
      if (legacyTournamentId != tournament.id) {
        return const LivePublishResult(
          status: LivePublishStatus.alreadyActive,
          message:
              'Eine alte Live-Veröffentlichung ist noch vorhanden. '
              'Bitte zuerst mit dem Betreiberkonto widerrufen.',
        );
      }
      await _uploader.deleteJson(LiveTournamentConfig.payloadObject);
    }

    var credentialsChanged = false;
    var settings = tournament.tournamentSettings;
    if (settings.livePublicationId == null ||
        settings.liveRevocationToken == null) {
      settings = settings.copyWith(
        livePublicationId: const Uuid().v4(),
        liveRevocationToken: _newRevocationToken(),
      );
      credentialsChanged = true;
    }

    final publicationId = settings.livePublicationId!;
    final revocationToken = settings.liveRevocationToken!;
    final payload = _builder.build(
      tournament,
      channel: publicationId,
      profiles: profiles,
    );
    await _uploader.publishLivePublication(
      publicationId: publicationId,
      tournamentId: tournament.id,
      payload: payload.toJson(),
      revocationToken: revocationToken,
    );
    if (credentialsChanged) tournament.tournamentSettings = settings;
    return LivePublishResult(
      status: LivePublishStatus.published,
      url: LiveTournamentConfig.viewerUrlFor(
        publicationId: publicationId,
        publicApiKey: publicApiKey,
      ),
      generatedAt: payload.generatedAt,
      credentialsChanged: credentialsChanged,
    );
  }

  Future<bool> unpublish(CreatedTournament tournament) => _revoke(tournament);

  String? viewerUrlFor(CreatedTournament tournament) {
    final publicationId = tournament.tournamentSettings.livePublicationId;
    final publicApiKey = _uploader.publicApiKey;
    if (publicationId == null || publicApiKey == null || publicApiKey.isEmpty) {
      return null;
    }
    return LiveTournamentConfig.viewerUrlFor(
      publicationId: publicationId,
      publicApiKey: publicApiKey,
    );
  }

  Future<bool> _revoke(CreatedTournament tournament) async {
    final settings = tournament.tournamentSettings;
    final publicationId = settings.livePublicationId;
    if (publicationId != null) {
      final deleted = await _uploader.revokeLivePublication(
        publicationId: publicationId,
        revocationToken: settings.liveRevocationToken,
      );
      if (deleted) {
        tournament.tournamentSettings = settings.copyWith(
          clearLivePublication: true,
        );
      }
      return deleted;
    }
    return _revokeLegacy(tournament.id);
  }

  Future<bool> _revokeLegacy(String tournamentId) async {
    final bytes = await _uploader.readJson(LiveTournamentConfig.payloadObject);
    if (bytes == null) {
      return true;
    }
    final publishedTournamentId = _decodePayload(bytes)['tournamentId'];
    if (publishedTournamentId != tournamentId ||
        _uploader.currentUserId == null) {
      return false;
    }
    await _uploader.deleteJson(LiveTournamentConfig.payloadObject);
    return true;
  }

  static const _revokeFailureMessage =
      'Live-Daten konnten nicht widerrufen werden. Sie können weiterhin '
      'öffentlich sein.';

  Map<String, dynamic> _decodePayload(List<int> bytes) {
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map) {
      throw const FormatException('Live-Payload ist kein JSON-Objekt.');
    }
    return Map<String, dynamic>.from(decoded);
  }

  String _newRevocationToken() {
    final bytes = List<int>.generate(32, (_) => Random.secure().nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }
}
