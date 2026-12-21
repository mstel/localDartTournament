import 'dart:convert';

import 'package:dart_tournament_manager/features/live/application/live_tournament_config.dart';
import 'package:dart_tournament_manager/features/live/application/live_tournament_payload_builder.dart';
import 'package:dart_tournament_manager/features/live/application/live_tournament_publisher.dart';
import 'package:dart_tournament_manager/features/live/data/live_tournament_uploader.dart';
import 'package:dart_tournament_manager/features/live/presentation/live_tournament_settings_panel.dart';
import 'package:dart_tournament_manager/features/statistics/domain/best_performance.dart';
import 'package:dart_tournament_manager/features/tournaments/data/app_database.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime(2026, 11, 23, 20);

LiveTournamentPayloadBuilder _fixedBuilder() =>
    LiveTournamentPayloadBuilder(now: () => _now);

PlayerProfile _lenaProfile() => PlayerProfile(
  id: 'p1',
  firstName: 'Lena',
  lastName: 'Mustermann',
  country: 'DE',
  city: 'Berlin',
  dartsSetupJson: '{"nickname":"Lollo"}',
  createdAt: _now,
  isActive: true,
);

CreatedTournament _tournament({
  bool liveVisible = true,
  bool finished = false,
  String id = 'live-test',
}) {
  final lena = TournamentPlayer(
    profileId: 'p1',
    name: 'Lena Mustermann (Lollo)',
    compactName: 'Lollo',
    isGenerated: false,
  );
  final tom = TournamentPlayer(
    profileId: 'p2',
    name: 'Tom Schmidt',
    compactName: 'T. Schmidt',
    isGenerated: false,
  );
  final match = GroupMatch(
    homePlayer: lena,
    awayPlayer: tom,
    round: 1,
    homeLegs: 3,
    awayLegs: 1,
    finishedAt: DateTime(2026, 11, 23, 19, 59),
    bestPerformances: const [
      BestPerformance(
        type: BestPerformanceType.score180,
        playerName: 'Lena Mustermann',
        playerProfileId: 'p1',
        value: 180,
      ),
    ],
  );
  final group = TournamentGroup(
    name: 'Gruppe A',
    playType: 'round_robin',
    players: [lena, tom],
    matches: [match],
  );
  const stage = TournamentStage(
    name: 'Gruppenphase',
    type: 'groups',
    groupSizes: [8],
    qualifiedParticipantCount: 8,
    gameFormat: TournamentGameFormat(),
  );
  final runStage = GroupTournamentRunStage(
    name: 'Gruppenphase',
    groupPlayType: 'round_robin',
    groups: [group],
    qualificationPlan: const QualificationPlan(
      totalQualifiers: 8,
      fixedPerGroup: 8,
      extraCount: 0,
      extraRank: 0,
      eligibleGroupSize: 8,
      extraGroups: [],
    ),
    tieBreakers: const ['points', 'legDifference'],
  );
  return CreatedTournament(
    id: id,
    name: 'Vereinsabend',
    players: [lena, tom],
    stages: [stage],
    runStages: [runStage],
    tournamentDate: DateTime(2026, 11, 23),
    startedAt: DateTime(2026, 11, 23, 18),
    finishedAt: finished ? DateTime(2026, 11, 23, 20) : null,
  )..tournamentSettings = TournamentSettings(liveVisible: liveVisible);
}

void _collectKeys(Object? value, Set<String> keys) {
  if (value is Map) {
    for (final entry in value.entries) {
      keys.add('${entry.key}');
      _collectKeys(entry.value, keys);
    }
  } else if (value is Iterable) {
    for (final item in value) {
      _collectKeys(item, keys);
    }
  }
}

void main() {
  test('live flag is additive to tournament settings JSON', () {
    final tournament = _tournament();
    final restored = CreatedTournament.fromJson(tournament.toJson());
    expect(restored.tournamentSettings.liveVisible, isTrue);
    expect(
      (tournament.toJson()['tournamentSettings'] as Map)['version'],
      TournamentSettings.schemaVersion,
    );

    final old = _tournament(liveVisible: false);
    final oldJson = old.toJson()['tournamentSettings'] as Map<String, dynamic>;
    oldJson.remove('liveVisible');
    expect(TournamentSettings.fromJson(oldJson).liveVisible, isFalse);
  });

  test(
    'publication capability persists privately and never enters payload',
    () {
      final tournament = _tournament()
        ..tournamentSettings = const TournamentSettings(
          liveVisible: true,
          livePublicationId: '5dc4e7a9-a2e4-443f-8b78-8e493df42b3b',
          liveRevocationToken: 'private-revocation-capability',
        );
      final restored = CreatedTournament.fromJson(tournament.toJson());
      expect(restored.tournamentSettings, tournament.tournamentSettings);

      final publicJson = jsonEncode(_fixedBuilder().build(tournament).toJson());
      expect(publicJson, isNot(contains('private-revocation-capability')));
    },
  );

  test('format lines cover the requested spectator example', () {
    final tournament = _tournament();
    tournament.stages.add(
      const TournamentStage(
        name: 'Finale',
        type: 'single_knockout',
        gameFormat: TournamentGameFormat(),
      ),
    );
    tournament.runStages.add(
      KnockoutTournamentRunStage(
        name: 'Finale',
        rounds: const [],
        placementMatches: [
          GroupMatch(
            homePlayer: tournament.players.first,
            awayPlayer: tournament.players.last,
            round: 1,
          ),
        ],
      ),
    );

    final format =
        _fixedBuilder().build(tournament).toJson()['tournament']['format']
            as List<Object?>;
    expect(format, contains('501 Double Out Best of 3 Legs'));
    expect(format, contains('Gruppen'));
    expect(format, contains('Top 8 weiter'));
    expect(format, contains('Single KO Finale 501 Double Out Best of 3 Legs'));
    expect(format, contains('Spiel um Platz 3'));
    expect(format.any((line) => '$line'.startsWith('Tie-Breaker:')), isTrue);
  });

  test('payload anonymises names and contains only allowed content', () {
    final profiles = {'p1': _lenaProfile()};
    final payload = _fixedBuilder().build(
      _tournament(finished: true),
      profiles: profiles,
    );
    final json = payload.toJson();
    final text = jsonEncode(json);

    expect(text, contains('Lena M.'));
    expect(text, contains('Tom S.'));
    expect(text, isNot(contains('Mustermann')));
    expect(text, isNot(contains('Lollo')));
    expect(text, isNot(contains('T. Schmidt')));

    final keys = <String>{};
    _collectKeys(json, keys);
    for (final forbidden in const [
      'elo',
      'ranking',
      'achievements',
      'boards',
      'boardNumber',
      'hints',
      'insights',
      'activityLog',
      'tournamentNotes',
      'soundModeEnabled',
      'pastTournaments',
    ]) {
      expect(keys, isNot(contains(forbidden)), reason: '$forbidden leaked');
    }

    expect(
      json['tournament']['format'],
      contains('501 Double Out Best of 3 Legs'),
    );
    expect(json['tournament']['format'], contains('Gruppen'));
    expect(json['tournament']['format'], contains('Top 8 weiter'));
    expect(json['tournament']['status'], 'finished');
    expect(json['endScreen']['winner'], 'Lena M.');
    expect(json['bestPerformances'].single['player'], 'Lena M.');
  });

  test(
    'publisher creates a unique revocable publication only while live',
    () async {
      final uploader = InMemoryLiveTournamentUploader()
        ..currentUserId = 'operator';
      final publisher = LiveTournamentPublisher(
        uploader: uploader,
        builder: _fixedBuilder(),
      );

      final disabled = await publisher.publish(_tournament(liveVisible: false));
      expect(disabled.status, LivePublishStatus.disabled);
      expect(uploader.publications, isEmpty);

      final tournament = _tournament();
      final first = await publisher.publish(tournament);
      expect(first.status, LivePublishStatus.published);
      expect(
        first.url,
        LiveTournamentConfig.viewerUrlFor(
          publicationId: tournament.tournamentSettings.livePublicationId!,
          publicApiKey: uploader.publicApiKey!,
        ),
      );
      expect(tournament.tournamentSettings.liveRevocationToken, isNotEmpty);
      expect(
        uploader.publications,
        contains(tournament.tournamentSettings.livePublicationId),
      );
      expect(uploader.publishCount, 1);

      final repeated = await publisher.publish(tournament);
      expect(
        repeated.url,
        first.url,
        reason: 'the publication ID stays stable across heartbeats',
      );
      expect(uploader.publishCount, 2);

      expect(await publisher.unpublish(tournament), isTrue);
      expect(uploader.publications, isEmpty);
      expect(tournament.tournamentSettings.livePublicationId, isNull);
      expect(tournament.tournamentSettings.liveRevocationToken, isNull);
    },
  );

  test('revocation capability works without a signed-in session', () async {
    final uploader = InMemoryLiveTournamentUploader()
      ..currentUserId = 'operator';
    final publisher = LiveTournamentPublisher(
      uploader: uploader,
      builder: _fixedBuilder(),
    );
    final tournament = _tournament();
    await publisher.publish(tournament);

    uploader.currentUserId = null;
    expect(await publisher.unpublish(tournament), isTrue);
    expect(uploader.publications, isEmpty);
  });

  test(
    'only the publication owner or capability can revoke a publication',
    () async {
      final uploader = InMemoryLiveTournamentUploader()
        ..currentUserId = 'operator';
      final publisher = LiveTournamentPublisher(
        uploader: uploader,
        builder: _fixedBuilder(),
      );
      final tournament = _tournament();
      await publisher.publish(tournament);
      final publicationId = tournament.tournamentSettings.livePublicationId!;
      final unauthorized = _tournament()
        ..tournamentSettings = tournament.tournamentSettings.copyWith(
          liveRevocationToken: 'incorrect-capability',
        );
      uploader.currentUserId = 'another-operator';
      expect(await publisher.unpublish(unauthorized), isFalse);
      expect(uploader.publications, contains(publicationId));
      expect(await publisher.unpublish(tournament), isTrue);
      expect(uploader.publications, isEmpty);
    },
  );

  test('finished tournaments are unpublished immediately', () async {
    final tournament = _tournament();
    final uploader = InMemoryLiveTournamentUploader()
      ..currentUserId = 'operator';
    final publisher = LiveTournamentPublisher(
      uploader: uploader,
      builder: _fixedBuilder(),
    );
    expect(
      (await publisher.publish(tournament)).status,
      LivePublishStatus.published,
    );

    tournament.finishedAt = DateTime(2026, 11, 23, 20);
    final result = await publisher.publish(tournament);

    expect(result.status, LivePublishStatus.finished);
    expect(result.remoteCleared, isTrue);
    expect(uploader.publications, isEmpty);
  });

  testWidgets('live settings expose the exact label, URL and QR code', (
    tester,
  ) async {
    final tournament = _tournament(liveVisible: false);
    final uploader = InMemoryLiveTournamentUploader()
      ..currentUserId = 'operator';
    final publisher = LiveTournamentPublisher(
      uploader: uploader,
      builder: _fixedBuilder(),
    );
    var opened = '';
    Future<void> onChanged(bool value) async {
      tournament.tournamentSettings = tournament.tournamentSettings.copyWith(
        liveVisible: value,
      );
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LiveTournamentSettingsPanel(
              tournament: tournament,
              publisher: publisher,
              onLiveVisibleChanged: onChanged,
              profiles: const {},
              onOpenUrl: (url) async => opened = url,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Turnier Live sichtbar machen?'), findsOneWidget);
    expect(find.byKey(const ValueKey('live-viewer-url')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('live-visible-switch')));
    await tester.pumpAndSettle();

    expect(tournament.tournamentSettings.liveVisible, isTrue);
    expect(find.byKey(const ValueKey('live-viewer-url')), findsOneWidget);
    expect(find.byKey(const ValueKey('live-qr-code')), findsOneWidget);
    expect(uploader.publications, hasLength(1));

    final expectedUrl = publisher.viewerUrlFor(tournament);
    await tester.tap(find.byKey(const ValueKey('live-open-url')));
    await tester.pumpAndSettle();
    expect(opened, expectedUrl);

    uploader.currentUserId = null;
    await tester.tap(find.byKey(const ValueKey('live-visible-switch')));
    await tester.pumpAndSettle();
    expect(tournament.tournamentSettings.liveVisible, isFalse);
    expect(find.text('Live-Ansicht widerrufen.'), findsOneWidget);
    expect(uploader.publications, isEmpty);
  });

  for (final size in [
    const Size(360, 800),
    const Size(800, 600),
    const Size(1440, 900),
  ]) {
    testWidgets('live settings wrap at $size with 200 percent text', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final tournament = _tournament();
      tournament.tournamentSettings = tournament.tournamentSettings.copyWith(
        livePublicationId: 'live-publication-id',
        liveRevocationToken: 'test-revocation-token',
      );
      final uploader = InMemoryLiveTournamentUploader()
        ..currentUserId = 'operator';
      final publisher = LiveTournamentPublisher(
        uploader: uploader,
        builder: _fixedBuilder(),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: size, textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: LiveTournamentSettingsPanel(
                  tournament: tournament,
                  publisher: publisher,
                  onLiveVisibleChanged: (value) async {},
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Turnier Live sichtbar machen?'), findsOneWidget);
      expect(find.byKey(const ValueKey('live-viewer-url')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
