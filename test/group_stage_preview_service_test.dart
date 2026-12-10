import 'package:dart_tournament_manager/features/tournaments/presentation/widgets/run/tournament_second_screen_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dart_tournament_manager/features/tournaments/application/group_stage_preview_service.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/tournament_workspace.dart'
    show KnockoutBracketView, ProductionTournamentRuntime;
import 'package:flutter/material.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  const service = GroupStagePreviewService();

  test(
    'labels projected qualifiers as provisional before any group result',
    () {
      final tournament = _tournament();
      final projected = service.presentProjectedPlayers(
        stage: tournament.runStages.single,
        projectedPlayers: [tournament.players.first],
        tournament: tournament,
      );

      expect(projected.single.name, 'Teilnehmer 1 · vorläufig');
    },
  );

  test('labels a projected but catchable leader as provisional', () {
    final tournament = _tournament();
    final group =
        (tournament.runStages.single as GroupTournamentRunStage).groups.single;
    group.matches.first
      ..homeLegs = 3
      ..awayLegs = 0;

    final projected = service.presentProjectedPlayers(
      stage: tournament.runStages.single,
      projectedPlayers: [tournament.players.first],
      tournament: tournament,
    );

    expect(projected.single.name, 'Teilnehmer 1 · vorläufig');
  });

  test('labels an uncatchable group leader as set before the group ends', () {
    final tournament = _tournament();
    final group =
        (tournament.runStages.single as GroupTournamentRunStage).groups.single;
    for (final match in group.matches.take(3)) {
      match
        ..homeLegs = 3
        ..awayLegs = 0;
    }

    final projected = service.presentProjectedPlayers(
      stage: tournament.runStages.single,
      projectedPlayers: [tournament.players.first],
      tournament: tournament,
    );

    expect(projected.single.name, 'Teilnehmer 1 · gesetzt');
  });

  test('previews qualification playoffs before the configured final', () {
    final players = [
      for (var index = 1; index <= 24; index++)
        TournamentPlayer.generated(index).copyWith(name: 'Teilnehmer $index'),
    ];
    final groups = <TournamentGroup>[];
    for (var groupIndex = 0; groupIndex < 2; groupIndex++) {
      final groupPlayers = players.sublist(
        groupIndex * 12,
        groupIndex * 12 + 12,
      );
      groups.add(
        TournamentGroup(
          name: groupLabel(groupIndex + 1),
          playType: 'round_robin',
          players: groupPlayers,
          matches: [
            for (var home = 0; home < groupPlayers.length; home++)
              for (var away = home + 1; away < groupPlayers.length; away++)
                GroupMatch(
                    homePlayer: groupPlayers[home],
                    awayPlayer: groupPlayers[away],
                    round: 1,
                  )
                  ..homeLegs = 3
                  ..awayLegs = 0,
          ],
        ),
      );
    }
    final playoffStatuses = <String, QualificationPlaceStatus>{
      for (var group = 1; group <= 2; group++)
        for (var place = 7; place <= 12; place++)
          qualificationPlaceKey(group, place): QualificationPlaceStatus.playoff,
    };
    final groupStage = GroupTournamentRunStage(
      name: 'Gruppenphase',
      groupPlayType: 'round_robin',
      groups: groups,
      qualificationPlan: QualificationPlan(
        totalQualifiers: 16,
        fixedPerGroup: 6,
        extraCount: 0,
        extraRank: 7,
        eligibleGroupSize: null,
        extraGroups: [],
        fixedByGroup: [6, 6],
        placeStatuses: playoffStatuses,
        playoffWinnerCountOverride: 4,
      ),
      tieBreakers: defaultGroupTieBreakers,
    );
    final tournament = CreatedTournament(
      name: 'Playoff Vorschau',
      players: players,
      stages: [
        TournamentStage(
          name: 'Gruppenphase',
          type: 'groups',
          groupCount: 2,
          groupSizes: const [12, 12],
          qualifiedParticipantCount: 16,
        ),
        TournamentStage(
          name: 'Finale',
          type: 'single_knockout',
          knockoutParticipantCount: 16,
        ),
      ],
      runStages: [
        groupStage,
        KnockoutTournamentRunStage(name: 'Finale', rounds: const []),
      ],
    );

    final runtime = ProductionTournamentRuntime(tournament);
    final preview =
        service.buildNextStage(
              tournament: tournament,
              sourceStageIndex: 0,
              runtime: runtime,
            )!
            as KnockoutTournamentRunStage;

    expect(preview.isQualificationPlayoff, isTrue);
    expect(preview.qualificationPlayoffQualifiedPlayers, hasLength(12));
    expect(preview.participants, hasLength(12));
    expect(preview.rounds, hasLength(2));
    expect(preview.rounds.first, hasLength(8));
    expect(preview.rounds.last, hasLength(4));
    expect(
      preview.rounds.first.where((match) => match.hasPlayers),
      hasLength(4),
    );
    preview.rounds.first.firstWhere((match) => match.hasPlayers)
      ..homeLegs = 3
      ..awayLegs = 1;
    tournament.stages[1] = TournamentStage(
      name: 'Playoffs',
      type: 'qualification_playoff',
      knockoutParticipantCount: 12,
      knockoutAdvancingCount: 4,
      qualifiedParticipantCount: 12,
    );
    tournament.runStages[1] = preview;
    final restored = CreatedTournament.fromJson(tournament.toJson());
    final restoredPlayoff = restored.runStages[1] as KnockoutTournamentRunStage;
    expect(restoredPlayoff.isQualificationPlayoff, isTrue);
    expect(restoredPlayoff.qualificationPlayoffQualifiedPlayers, hasLength(12));
    expect(
      ProductionTournamentRuntime(restored).qualifiers(restoredPlayoff),
      hasLength(16),
    );
  });

  test('builds the same 20-player top-32 preview with all twelve byes', () {
    final tournament = _fortyPlayerTournament(bracketSize: 32);
    final nextStage = service.buildNextStage(
      tournament: tournament,
      sourceStageIndex: 0,
      runtime: ProductionTournamentRuntime(tournament),
    );

    expect(nextStage, isA<KnockoutTournamentRunStage>());
    final bracket = nextStage! as KnockoutTournamentRunStage;
    expect(_playersInFirstRound(bracket), hasLength(20));
    expect(bracket.rounds.first, hasLength(16));
    expect(
      bracket.rounds.first.where(
        (match) => match.homePlayer == null || match.awayPlayer == null,
      ),
      hasLength(12),
    );
    expect(
      bracket.rounds.first.where(
        (match) => match.homePlayer != null && match.awayPlayer != null,
      ),
      hasLength(4),
    );
  });

  test('keeps all 20 entrants for a top-16 main field', () {
    final tournament = _fortyPlayerTournament(bracketSize: 16);
    final nextStage =
        service.buildNextStage(
              tournament: tournament,
              sourceStageIndex: 0,
              runtime: ProductionTournamentRuntime(tournament),
            )!
            as KnockoutTournamentRunStage;

    expect(_playersInFirstRound(nextStage), hasLength(20));
    expect(
      nextStage.rounds.first.where(
        (match) => match.homePlayer != null && match.awayPlayer != null,
      ),
      hasLength(4),
    );
    expect(
      knockoutBracketFormatDescription(tournament.stages[1]),
      'Top 16 nach Qualifikationsrunde: 4 Spiele, '
      '12 direkte Einzüge ins Hauptfeld.',
    );
  });

  testWidgets('second-screen preview matches the 40-player runtime tree', (
    tester,
  ) async {
    final tournament = _fortyPlayerTournament(bracketSize: 32);
    final expected =
        service.buildNextStage(
              tournament: tournament,
              sourceStageIndex: 0,
              runtime: ProductionTournamentRuntime(tournament),
            )!
            as KnockoutTournamentRunStage;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TournamentSecondScreenView(
            tournament: tournament,
            isStandaloneWindow: true,
            showNextStagePreviewInitially: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final displayed = tester.widget<KnockoutBracketView>(
      find.byType(KnockoutBracketView),
    );
    expect(_pairings(displayed.stage), _pairings(expected));
    expect(
      find.text('Top 32 mit 12 Freilosen in der ersten Runde.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}

List<String> _pairings(KnockoutTournamentRunStage stage) => [
  for (final round in stage.rounds)
    for (final match in round)
      '${match.homePlayer?.name ?? 'Freilos'}|'
          '${match.awayPlayer?.name ?? 'Freilos'}',
];

CreatedTournament _fortyPlayerTournament({required int bracketSize}) {
  final players = [
    for (var index = 1; index <= 40; index++)
      TournamentPlayer.generated(index).copyWith(name: 'Teilnehmer $index'),
  ];
  final groups = [
    for (var groupIndex = 0; groupIndex < 10; groupIndex++)
      TournamentGroup(
        name: groupLabel(groupIndex + 1),
        playType: 'round_robin',
        players: players.sublist(groupIndex * 4, groupIndex * 4 + 4),
        matches: const [],
      ),
  ];
  final groupStage = GroupTournamentRunStage(
    name: 'Gruppenphase',
    groupPlayType: 'round_robin',
    groups: groups,
    qualificationPlan: const QualificationPlan(
      totalQualifiers: 20,
      fixedPerGroup: 2,
      extraCount: 0,
      extraRank: 0,
      eligibleGroupSize: null,
      extraGroups: [],
      fixedByGroup: [2, 2, 2, 2, 2, 2, 2, 2, 2, 2],
    ),
    tieBreakers: defaultGroupTieBreakers,
  );
  return CreatedTournament(
    name: '40er Turnier',
    players: players,
    stages: [
      TournamentStage(
        name: 'Gruppenphase',
        type: 'groups',
        groupCount: 10,
        groupSizes: const [4, 4, 4, 4, 4, 4, 4, 4, 4, 4],
        qualifiedParticipantCount: 20,
      ),
      TournamentStage(
        name: 'KO',
        type: 'single_knockout',
        knockoutParticipantCount: 20,
        knockoutBracketSize: bracketSize,
        knockoutByeCount: 12,
      ),
    ],
    runStages: [
      groupStage,
      KnockoutTournamentRunStage(
        name: 'KO',
        participants: players.take(20).toList(),
        rounds: const [],
      ),
    ],
  );
}

List<TournamentPlayer> _playersInFirstRound(KnockoutTournamentRunStage stage) =>
    stage.rounds.first
        .expand(
          (match) => [
            if (match.homePlayer != null) match.homePlayer!,
            if (match.awayPlayer != null) match.awayPlayer!,
          ],
        )
        .toList();

CreatedTournament _tournament() {
  final players = [
    for (var index = 1; index <= 4; index++)
      TournamentPlayer(
        profileId: 'player-$index',
        name: 'Teilnehmer $index',
        isGenerated: false,
      ),
  ];
  final matches = [
    for (var home = 0; home < players.length; home++)
      for (var away = home + 1; away < players.length; away++)
        GroupMatch(
          homePlayer: players[home],
          awayPlayer: players[away],
          round: 1,
        ),
  ];
  final stage = GroupTournamentRunStage(
    name: 'Gruppenphase',
    groupPlayType: 'round_robin',
    groups: [
      TournamentGroup(
        name: 'Gruppe A',
        playType: 'round_robin',
        players: players,
        matches: matches,
      ),
    ],
    qualificationPlan: const QualificationPlan(
      totalQualifiers: 1,
      fixedPerGroup: 1,
      extraCount: 0,
      extraRank: 0,
      eligibleGroupSize: null,
      extraGroups: [],
      fixedByGroup: [1],
    ),
    tieBreakers: defaultGroupTieBreakers,
  );
  return CreatedTournament(
    name: 'Test',
    players: players,
    stages: const [],
    runStages: [stage],
  );
}
