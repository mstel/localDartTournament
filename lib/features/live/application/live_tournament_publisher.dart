import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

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
  idleExpired,
  finished,
}

class LivePublishResult {
  const LivePublishResult({
    required this.status,
    this.url,
    this.generatedAt,
    this.message,
    this.remoteCleared = false,
  });

  final LivePublishStatus status;
  final String? url;
  final DateTime? generatedAt;
  final String? message;
  final bool remoteCleared;

  bool get isPublished => status == LivePublishStatus.published;
}

/// Publishes the slim spectator document behind a fixed channel URL.
class LiveTournamentPublisher {
  LiveTournamentPublisher({
    required LiveTournamentUploader uploader,
    LiveTournamentPayloadBuilder? builder,
    String? viewerHtml,
  }) : _uploader = uploader,
       _builder = builder ?? const LiveTournamentPayloadBuilder(),
       _viewerHtml = viewerHtml;

  final LiveTournamentUploader _uploader;
  final LiveTournamentPayloadBuilder _builder;
  final String? _viewerHtml;
  String? _lastPayloadHash;
  String? _lastPublishedTournamentId;

  static const idleTimeout = Duration(hours: 2);

  Future<LivePublishResult> publish(
    CreatedTournament tournament, {
    String channel = LiveTournamentConfig.channel,
    Map<String, PlayerProfile> profiles = const {},
  }) async {
    if (!tournament.tournamentSettings.liveVisible) {
      final deleted = await _deleteIfNeeded(
        channel,
        tournamentId: tournament.id,
      );
      return LivePublishResult(
        status: LivePublishStatus.disabled,
        remoteCleared: deleted,
        message: deleted
            ? null
            : 'Live-Daten konnten nicht gelöscht werden. Falls veröffentlicht, '
                  'bleiben sie öffentlich; bitte anmelden.',
      );
    }
    if (_uploader.currentUserId == null) {
      return const LivePublishResult(
        status: LivePublishStatus.notSignedIn,
        message: 'Für Live bitte als Betreiber anmelden.',
      );
    }

    final payload = _builder.build(
      tournament,
      channel: channel,
      profiles: profiles,
    );
    if (tournament.finishedAt != null) {
      final deleted = await _deleteIfNeeded(
        channel,
        tournamentId: tournament.id,
      );
      return LivePublishResult(
        status: LivePublishStatus.finished,
        remoteCleared: deleted,
        message: deleted
            ? 'Das Turnier ist beendet; die Live-Ansicht wurde deaktiviert.'
            : 'Das Turnier ist beendet, aber die Live-Daten konnten nicht '
                  'sicher gelöscht werden.',
      );
    }

    final existingBytes = await _uploader.readJson(_payloadPath(channel));
    if (existingBytes != null) {
      final existing = _decodePayload(existingBytes);
      final existingTournamentId = existing['tournamentId'] as String?;
      final lastHeartbeat = DateTime.tryParse(
        (existing['generatedAt'] ?? existing['lastResultAt']) as String? ?? '',
      );
      final expired =
          lastHeartbeat != null &&
          !payload.generatedAt.toUtc().isBefore(
            lastHeartbeat.toUtc().add(idleTimeout),
          );
      if (expired) {
        await _uploader.deleteJson(_payloadPath(channel));
        _lastPayloadHash = null;
        if (existingTournamentId == tournament.id) {
          return const LivePublishResult(
            status: LivePublishStatus.idleExpired,
            remoteCleared: true,
            message:
                'Seit über zwei Stunden wurde die Live-Ansicht nicht '
                'aktualisiert; '
                'die Live-Ansicht wurde deaktiviert.',
          );
        }
      } else if (existingTournamentId != tournament.id) {
        return const LivePublishResult(
          status: LivePublishStatus.alreadyActive,
          message:
              'Ein anderes Turnier ist bereits live veröffentlicht. '
              'Bitte deaktiviere zuerst dessen Live-Ansicht.',
        );
      }
    }

    await _ensureViewer(channel);
    final bytes = utf8.encode(jsonEncode(payload.toJson()));
    final hash = sha256.convert(bytes).toString();
    if (hash != _lastPayloadHash) {
      await _uploader.uploadJson(_payloadPath(channel), bytes);
      _lastPayloadHash = hash;
    }
    _lastPublishedTournamentId = tournament.id;
    return LivePublishResult(
      status: LivePublishStatus.published,
      url: LiveTournamentConfig.viewerUrl,
      generatedAt: payload.generatedAt,
    );
  }

  Future<bool> unpublish({
    String channel = LiveTournamentConfig.channel,
    String? tournamentId,
  }) => _deleteIfNeeded(channel, tournamentId: tournamentId);

  Future<bool> _deleteIfNeeded(String channel, {String? tournamentId}) async {
    if (_uploader.currentUserId == null) return false;
    final path = _payloadPath(channel);
    final bytes = await _uploader.readJson(path);
    if (bytes == null) {
      _lastPayloadHash = null;
      return true;
    }
    final publishedTournamentId = _decodePayload(bytes)['tournamentId'];
    final expectedTournamentId = tournamentId ?? _lastPublishedTournamentId;
    if (expectedTournamentId == null ||
        publishedTournamentId != expectedTournamentId) {
      return false;
    }
    await _uploader.deleteJson(path);
    _lastPayloadHash = null;
    _lastPublishedTournamentId = null;
    return true;
  }

  Map<String, dynamic> _decodePayload(List<int> bytes) {
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map) {
      throw const FormatException('Live-Payload ist kein JSON-Objekt.');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<void> _ensureViewer(String channel) async {
    final html =
        _viewerHtml ??
        await rootBundle.loadString('assets/live/live_viewer.html');
    await _uploader.uploadViewer(_viewerPath(channel), html);
  }

  String _viewerPath(String channel) => '$channel/index.html';
  String _payloadPath(String channel) => '$channel/latest.json';
}
