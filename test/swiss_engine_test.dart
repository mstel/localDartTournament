import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/tournaments/modes/swiss/swiss_engine.dart';
import 'package:dart_tournament_manager/features/tournaments/application/configuration_duration_estimator.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_planning_parameters.dart';
import 'package:dart_tournament_manager/features/tournaments/application/expanded_format_planner.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_format_planner.dart';

TournamentGroup group(int n, int rounds) {
  final players = List.generate(n, (i) => TournamentPlayer.generated(i + 1));
  return TournamentGroup(
    name: 'Swiss',
    playType: 'swiss',
    players: players,
    matches: SwissEngine.build(players, rounds),
  );
}

void finish(GroupMatch m, [bool home = true]) {
  m.homeLegs = home ? 2 : 0;
  m.awayLegs = home ? 0 : 2;
}

void main() {
  test('two-player Swiss is rejected with a clear minimum field size', () {
    final players = [
      TournamentPlayer.generated(1),
      TournamentPlayer.generated(2),
    ];

    expect(
      () => SwissEngine.build(players, 1),
      throwsA(
        isA<ArgumentError>().having(
          (error) => error.message.toString(),
          'message',
          contains('Swiss benötigt mindestens 3 Teilnehmer'),
        ),
      ),
    );
  });

  test('saved Swiss pairings and bye points survive restoring', () {
    final original = group(7, 3);
    for (final m in original.matches.where(
      (m) => m.round == 1 && m.hasPlayers,
    )) {
      finish(m);
    }
    final restored = TournamentGroup.fromJson(original.toJson());
    final bye = restored.matches.singleWhere((m) => m.allowsBye).winner!;
    final standing = SwissEngine.standings(
      restored,
    ).singleWhere((s) => s.player == bye);
    expect(standing.points, 3);
    expect(standing.played, 0);
    SwissEngine.advance(original);
    SwissEngine.advance(restored);
    expect(restored.toJson(), original.toJson());
  });
  test(
    'finder includes Swiss and preserves fixed waiting time across formats',
    () async {
      final results = await const ExpandedFormatPlanner().suggest(
        const TournamentPlanningRequest(
          players: 8,
          boards: 3,
          minimumMatchesPerPlayer: 2,
          minimumMinutes: 0,
          maximumMinutes: 10000,
          targetMinutes: 240,
          x01Selection: '501',
          checkoutType: 'double_out',
          maximumGroups: 1,
          maximumStages: 1,
          enabledModes: {'groups:swiss'},
        ),
      );
      expect(results, isNotEmpty);
      for (final result in results) {
        expect(result.configurations.single.type, 'swiss');
        expect(result.configurations.single.groupPlayType, 'swiss');
        final estimate = const ConfigurationDurationEstimator().preview(
          result.configurations,
          3,
          const TournamentPlanningParameters(),
          finalQualifiers:
              result.configurations.single.qualifiedParticipantCount,
        )!;
        expect(result.estimatedMinutes, estimate.minutes);
        expect(result.totalMatches, estimate.totalMatches);
      }
    },
  );
  test('Swiss stages have a distinct type and migrate legacy group stages', () {
    const swiss = TournamentStage(
      name: 'Schweizer System',
      type: 'swiss',
      groupCount: 1,
      groupSizes: [8],
      groupPlayType: 'swiss',
      groupPlayTypes: ['swiss'],
      groupRoundRobinRepeats: [3],
      qualifiedParticipantCount: 4,
    );
    final restored = TournamentStage.fromJson(swiss.toJson());
    final oldSwissJson = swiss.toJson()
      ..remove('swissFirstRoundMode')
      ..remove('swissFirstRoundSeed')
      ..remove('swissFirstRoundAlgorithmVersion');
    final migrated = TournamentStage.fromJson({
      ...oldSwissJson,
      'type': 'groups',
    });
    expect(swiss.isGroupStage, isTrue);
    expect(
      const TournamentStage(name: 'Swiss', type: 'swiss').groupPlayType,
      'swiss',
    );
    expect(restored.type, 'swiss');
    expect(migrated.type, 'swiss');
    expect(migrated.toJson()['type'], 'swiss');
    expect(migrated.swissFirstRoundMode, 'participant_order');
    expect(
      const TournamentStage(
        name: 'New Swiss',
        type: 'swiss',
      ).swissFirstRoundMode,
      'random',
    );
    expect(
      const ConfigurationDurationEstimator()
          .preview([restored], 3, const TournamentPlanningParameters())!
          .totalMatches,
      12,
    );
  });
  test(
    'Swiss checks its materialized match slots before building the phase',
    () {
      final players = List.generate(
        49,
        (index) => TournamentPlayer.generated(index + 1),
      );

      expect(SwissEngine.build(players, 20), hasLength(500));
      expect(
        SwissEngine.build(players, 1).where((match) => match.allowsBye),
        hasLength(1),
      );
      expect(
        () => SwissEngine.build(players, 21),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message.toString(),
            'message',
            contains('at most 500 matches'),
          ),
        ),
      );
    },
  );
  test('Swiss first-round method and seed are persisted and reproducible', () {
    final players = List.generate(
      12,
      (index) => TournamentPlayer.generated(index + 1),
    );
    String firstRoundPairs(int seed) =>
        SwissEngine.build(
              players,
              3,
              firstRoundMode: 'random',
              pairingSeed: seed,
            )
            .where((match) => match.round == 1)
            .map((match) {
              final names = [match.homePlayer!.name, match.awayPlayer!.name]
                ..sort();
              return names.join('|');
            })
            .join(';');
    expect(firstRoundPairs(73421), firstRoundPairs(73421));
    expect(firstRoundPairs(73421), isNot(firstRoundPairs(73422)));

    final configured = TournamentStage(
      name: 'Swiss',
      type: 'swiss',
      swissFirstRoundMode: 'ratings',
      swissFirstRoundSeed: 73421,
    );
    final restored = TournamentStage.fromJson(configured.toJson());
    expect(restored.swissFirstRoundMode, 'ratings');
    expect(restored.swissFirstRoundSeed, 73421);
    expect(restored.swissFirstRoundAlgorithmVersion, 2);
    expect(
      () => SwissEngine.build(players, 3, pairingAlgorithmVersion: 2),
      returnsNormally,
    );
  });
  test(
    'version 2 random and rating seeding ignore input order and use their seed',
    () {
      final players = List.generate(
        8,
        (index) => TournamentPlayer.generated(index + 1),
      );
      final ratings = {
        for (final player in players) player.tournamentIdentity: 100,
      };
      String pairs(
        List<TournamentPlayer> order, {
        required String mode,
        required int seed,
      }) =>
          SwissEngine.build(
                order,
                1,
                firstRoundMode: mode,
                pairingSeed: seed,
                pairingAlgorithmVersion: 2,
                ratings: ratings,
              )
              .where((match) => match.round == 1)
              .map((match) {
                final names = [
                  match.homePlayer!.tournamentIdentity,
                  match.awayPlayer!.tournamentIdentity,
                ]..sort();
                return names.join('|');
              })
              .join(';');

      final reversed = players.reversed.toList();
      expect(
        pairs(players, mode: 'random', seed: 73421),
        pairs(reversed, mode: 'random', seed: 73421),
      );
      expect(
        pairs(players, mode: 'ratings', seed: 73421),
        pairs(reversed, mode: 'ratings', seed: 73421),
      );
      expect(
        pairs(players, mode: 'ratings', seed: 73421),
        isNot(pairs(players, mode: 'ratings', seed: 73422)),
      );
    },
  );
  test('Swiss rejects duplicate participant identities before pairing', () {
    final duplicate = TournamentPlayer.generated(1);
    expect(
      () => SwissEngine.build([duplicate, duplicate], 1),
      throwsArgumentError,
    );
  });
  test(
    'waits for entire round; correcting a result clears dependent rounds',
    () {
      final g = group(8, 3);
      for (final m in g.matches.where((m) => m.round == 1).take(3)) {
        finish(m);
      }
      SwissEngine.advance(g);
      expect(
        g.matches.where((m) => m.round == 2).any((m) => m.hasPlayers),
        false,
      );
      finish(g.matches.where((m) => m.round == 1).last);
      SwissEngine.advance(g);
      expect(
        g.matches.where((m) => m.round == 2).every((m) => m.hasPlayers),
        true,
      );
      SwissEngine.invalidateAfter(g, 1);
      expect(
        g.matches
            .where((m) => m.round > 1)
            .any((m) => m.hasPlayers || m.hasResult),
        false,
      );
    },
  );
  test('deciders do not enter Swiss standings or pairing history', () {
    final g = group(6, 2);
    for (final m in g.matches.where((m) => m.round == 1)) {
      finish(m);
    }
    SwissEngine.advance(g);
    final roundTwoPairs = g.matches
        .where((m) => m.round == 2)
        .map((m) => '${m.homePlayer?.name}|${m.awayPlayer?.name}')
        .toList();
    final before = SwissEngine.standings(
      g,
    ).map((standing) => '${standing.player.name}:${standing.points}').toList();
    final decision = GroupMatch(
      round: 3,
      homePlayer: g.players[0],
      awayPlayer: g.players[1],
      homeLegs: 2,
      awayLegs: 0,
      isDecider: true,
    );
    g.matches.add(decision);

    SwissEngine.advance(g);

    expect(
      g.matches
          .where((m) => m.round == 2)
          .map((m) => '${m.homePlayer?.name}|${m.awayPlayer?.name}')
          .toList(),
      roundTwoPairs,
    );
    expect(
      SwissEngine.standings(g)
          .map((standing) => '${standing.player.name}:${standing.points}')
          .toList(),
      before,
    );
  });
  test('random Swiss tournaments keep rounds valid and byes unique', () {
    for (var n = 3; n <= 24; n++) {
      for (var seed = 0; seed < 20; seed++) {
        final rounds = SwissEngine.maximumRounds(n);
        final g = group(n, rounds);
        final random = Random(seed);
        final shortHorizonPairs = <String>{};
        final byes = <String>{};
        for (var r = 1; r <= rounds; r++) {
          final seen = <TournamentPlayer>{};
          for (final m in g.matches.where((m) => m.round == r)) {
            expect(m.homePlayer, isNotNull, reason: '$n/$seed/$r');
            expect(seen.add(m.homePlayer!), true);
            if (!m.hasPlayers) {
              expect(byes.add(m.winner!.name), true);
              continue;
            }
            expect(seen.add(m.awayPlayer!), true);
            if (r <= (n + 1) ~/ 2) {
              final names = [m.homePlayer!.name, m.awayPlayer!.name]..sort();
              expect(shortHorizonPairs.add(names.join('|')), true);
            }
            finish(m, random.nextBool());
          }
          expect(seen.length, n);
          SwissEngine.advance(g);
        }
        expect(g.matches.every((m) => m.isResolved), true);
        expect(
          SwissEngine.standings(g).fold<int>(0, (s, p) => s + p.points),
          rounds * ((n + 1) ~/ 2) * 3,
        );
      }
    }
  });
  test('Swiss round limit covers unique opponents and invalid modes fail', () {
    expect(SwissEngine.maximumRounds(4), 3);
    expect(
      () => SwissEngine.build(
        [
          for (var index = 1; index <= 4; index++)
            TournamentPlayer.generated(index),
        ],
        1,
        firstRoundMode: 'future-mode',
      ),
      throwsA(
        isA<ArgumentError>().having(
          (error) => error.message,
          'message',
          contains('Nicht unterstützte Swiss-Erstrundenmethode'),
        ),
      ),
    );
  });
  test('Swiss rematches only when no repeat-free pairing exists', () {
    final budgetLimited = group(4, 2);
    for (final match in budgetLimited.matches.where((m) => m.round == 1)) {
      finish(match);
    }
    expect(
      () => SwissEngine.advance(budgetLimited, pairingSearchBudget: 0),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('Suchlimit'),
        ),
      ),
    );

    final players = List.generate(
      4,
      (index) => TournamentPlayer.generated(index + 1),
    );
    final impossible = TournamentGroup(
      name: 'Swiss',
      playType: 'swiss',
      players: players,
      matches: [
        for (var left = 0; left < players.length; left++)
          for (var right = left + 1; right < players.length; right++)
            GroupMatch(
              round: left == 0 ? 1 : 2,
              homePlayer: players[left],
              awayPlayer: players[right],
              homeLegs: 2,
              awayLegs: 0,
            ),
        GroupMatch(round: 3),
        GroupMatch(round: 3),
      ],
    );
    SwissEngine.advance(impossible);
    expect(
      impossible.matches
          .where((match) => match.round == 3)
          .every((match) => match.hasPlayers),
      isTrue,
    );
    expect(
      impossible.matches
          .where((match) => match.round == 3)
          .every(
            (match) => impossible.matches.any(
              (previous) =>
                  previous.round < 3 &&
                  ((previous.homePlayer == match.homePlayer &&
                          previous.awayPlayer == match.awayPlayer) ||
                      (previous.homePlayer == match.awayPlayer &&
                          previous.awayPlayer == match.homePlayer)),
            ),
          ),
      isTrue,
    );
  });
  test(
    'time includes board batches, round barriers and fixed waiting reserve',
    () {
      const config = TournamentStage(
        name: 'Swiss',
        type: 'swiss',
        groupCount: 1,
        groupSizes: [8],
        groupPlayType: 'swiss',
        groupPlayTypes: ['swiss'],
        groupRoundRobinRepeats: [3],
      );
      const estimator = ConfigurationDurationEstimator();
      final parameters = TournamentPlanningParameters.fromValues({
        PlanningParameter.minutes501DoubleOut: 10,
        PlanningParameter.boardIdleMinutes: 0,
      });
      final three = estimator.preview([config], 3, parameters)!;
      final four = estimator.preview([config], 4, parameters)!;
      expect(three.totalMatches, 12);
      expect(three.minimumMatches, 3);
      expect(three.waitMinutes, 10);
      expect(
        three.minutes,
        160,
      ); // 3 rounds × 2 average-duration batches + 2 Swiss-round waits.
      expect(four.minutes, 85); // 3 average-duration rounds + 2 round changes.
      expect(four.matchEndSeconds.last, 85 * 60);
    },
  );
}
