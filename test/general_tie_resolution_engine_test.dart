import 'package:dart_tournament_manager/features/tournaments/domain/engines/general_tie_resolution_engine.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/engines/group_standings_engine.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/tournaments/presentation/widgets/run/stage_results_split_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('random general tie is reproducible and uses stable identities', () {
    const engine = GeneralTieResolutionEngine();
    final players = [
      TournamentPlayer.generated(1),
      TournamentPlayer.generated(2),
      TournamentPlayer.generated(3),
    ];

    final first = engine.randomOrder(
      candidates: players,
      seed: 1456,
      identity: (player) => player.tournamentIdentity,
    );
    final second = engine.randomOrder(
      candidates: List<TournamentPlayer>.from(players.reversed),
      seed: 1456,
      identity: (player) => player.tournamentIdentity,
    );

    expect(
      first.map((player) => player.tournamentIdentity),
      second.map((player) => player.tournamentIdentity),
    );
  });

  test('seeded order is a real permutation independent of input order', () {
    const engine = GeneralTieResolutionEngine();
    const candidates = ['a', 'b', 'c', 'd'];

    final first = engine.randomOrder(
      candidates: candidates,
      seed: 1,
      identity: (item) => item,
    );
    final repeated = engine.randomOrder(
      candidates: candidates.reversed.toList(),
      seed: 1,
      identity: (item) => item,
    );

    expect(first, ['b', 'c', 'd', 'a']);
    expect(repeated, first);
  });

  for (final size in [
    const Size(360, 800),
    const Size(800, 600),
    const Size(1440, 900),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'group standings tie action fits at $size with text scale $scale',
        (tester) async {
          tester.view.reset();
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = size;
          addTearDown(tester.view.reset);
          final players = [
            TournamentPlayer.generated(1),
            TournamentPlayer.generated(2),
          ];
          final group = TournamentGroup(
            name: 'Gruppe A',
            playType: 'round_robin',
            players: players,
            matches: [
              GroupMatch(
                homePlayer: players[0],
                awayPlayer: players[1],
                round: 1,
                homeLegs: 1,
                awayLegs: 1,
                matchOutcome: MatchOutcome.draw,
              ),
            ],
          );
          final stage = GroupTournamentRunStage(
            name: 'Gruppenphase',
            groupPlayType: 'round_robin',
            groups: [group],
            qualificationPlan: null,
            tieBreakers: const ['points'],
          );
          List<TournamentPlayer>? resolvedParticipants;

          await tester.pumpWidget(
            MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: StageResultsSplitView(
                  stage: stage,
                  standingsFor: (group, tieBreakers) =>
                      const GroupStandingsEngine().calculate(
                        group,
                        tieBreakers,
                      ),
                  onEditResult: (_) async {},
                  canEditResults: true,
                  onResolveGeneralTie: (group, participants) async {
                    resolvedParticipants = participants;
                  },
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final action = find.byKey(const ValueKey('general-tie-1-1'));
          expect(action, findsOneWidget);
          await tester.ensureVisible(action);
          await tester.tap(action);
          await tester.pumpAndSettle();
          expect(resolvedParticipants, hasLength(2));
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  test('manual general tie order is persisted on tournament groups', () {
    final players = [
      TournamentPlayer.generated(1),
      TournamentPlayer.generated(2),
    ];
    final group = TournamentGroup(
      name: 'A',
      playType: 'round_robin',
      players: players,
      matches: const [],
      tieResolutionMode: 'manual',
      tieManualOrder: [
        players[1].tournamentIdentity,
        players[0].tournamentIdentity,
      ],
    );
    final restored = TournamentGroup.fromJson(group.toJson());

    expect(restored.tieResolutionMode, 'manual');
    expect(restored.tieManualOrder, [
      players[1].tournamentIdentity,
      players[0].tournamentIdentity,
    ]);
  });

  test('direct decider returns the selected participant', () {
    const engine = GeneralTieResolutionEngine();
    final winner = TournamentPlayer.generated(1);

    expect(engine.directDeciderWinner(winner: winner), winner);
  });

  test('general tie resolution survives tournament stage JSON', () {
    const stage = TournamentStage(
      name: 'KO',
      type: 'single_knockout',
      generalTieResolutionMode: 'direct_decider',
    );

    final restored = TournamentStage.fromJson(stage.toJson());

    expect(restored.generalTieResolutionMode, 'direct_decider');
  });
}
