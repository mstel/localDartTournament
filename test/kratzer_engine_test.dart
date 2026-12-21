import 'package:flutter_test/flutter_test.dart';

import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/tournaments/modes/kratzer/kratzer_engine.dart';

void main() {
  TournamentPlayer player(int number) => TournamentPlayer.generated(number);

  test('Kratzer capacities reject oversized entries before allocation', () {
    const engine = KratzerEngine();

    expect(
      () => engine.assignRound(
        players: List.generate(KratzerEngine.maximumParticipants + 1, player),
        availableBoards: const [1],
        round: 1,
      ),
      throwsArgumentError,
    );
    expect(
      () => KratzerEngine.ensureMatchCapacity(500, 1),
      throwsArgumentError,
    );
    expect(() => KratzerEngine.ensureMatchCapacity(499, 1), returnsNormally);
  });

  test('Kratzer matches do not count as player statistics', () {
    final player = TournamentPlayer(name: 'Testspieler', isGenerated: false);
    final match = GroupMatch(
      players: [
        player,
        const TournamentPlayer(name: 'Gegner', isGenerated: false),
      ],
      isKratzer: true,
      round: 1,
      scratchedPlayer: player,
    );

    expect(match.hasResult, isTrue);
    expect(match.countsForStatistics, isFalse);
  });

  test('resetting a Kratzer match restores configured starting lives', () {
    final first = player(1);
    final second = player(2);
    final manualAdjustment = GroupMatch(
      players: [first, second],
      scratchEligiblePlayers: [first, second],
      isKratzer: true,
      round: 1,
      manualScratchAdjustment: 1,
    );
    final scratchedMatch = GroupMatch(
      players: [first, second],
      scratchEligiblePlayers: [first, second],
      isKratzer: true,
      round: 2,
      scratchedPlayer: first,
    );
    final bonusMatch = GroupMatch(
      players: [first, second],
      scratchEligiblePlayers: [first, second],
      isKratzer: true,
      round: 3,
      kratzerBonusLives: [
        KratzerBonusLife(player: first, type: KratzerBonusLifeType.score180),
      ],
    );
    final stage = KnockoutTournamentRunStage(
      name: 'Kratzer',
      rounds: [
        [manualAdjustment],
        [scratchedMatch],
        [bonusMatch],
      ],
      participants: [first, second],
      eliminationLossLimit: 3,
      isKratzer: true,
    );
    expect(stage.livesRemainingFor(first), 2);

    for (final match in stage.matches) {
      const KratzerEngine().resetMatchResult(match);
    }

    expect(stage.livesRemainingFor(first), 3);
    expect(stage.matches.every((match) => !match.hasResult), isTrue);
    expect(
      stage.matches.every((match) => match.kratzerBonusLives.isEmpty),
      isTrue,
    );
    expect(
      stage.matches.every((match) => match.manualScratchAdjustment == 0),
      isTrue,
    );
  });

  test(
    'group mode continues boards independently and pairs after elimination',
    () {
      const engine = KratzerEngine();
      final first = player(1);
      final second = player(2);
      final third = player(3);
      final fourth = player(4);
      final firstBoard = GroupMatch(
        players: [first, second],
        scratchEligiblePlayers: [first, second],
        isKratzer: true,
        round: 1,
        boardNumber: 1,
        scratchedPlayer: first,
      );
      final secondBoard = GroupMatch(
        players: [third, fourth],
        scratchEligiblePlayers: [third, fourth],
        isKratzer: true,
        round: 1,
        boardNumber: 2,
      );

      final continued = engine.planGroupAdvance(
        matchHistory: [firstBoard, secondBoard],
        activePlayers: {first, second, third, fourth},
        nextRound: 2,
      );
      expect(continued.continuations, hasLength(1));
      expect(continued.continuations.single.boardNumber, 1);
      expect(continued.hasEliminatedGroup, isFalse);
      expect(continued.shouldPairNewGroups, isFalse);

      secondBoard.scratchedPlayer = third;
      final paired = engine.planGroupAdvance(
        matchHistory: [firstBoard, secondBoard],
        activePlayers: {second, fourth},
        nextRound: 2,
      );
      expect(paired.continuations, isEmpty);
      expect(paired.hasEliminatedGroup, isTrue);
      expect(paired.shouldPairNewGroups, isTrue);
    },
  );

  test('group mode pairs survivors when two boards finish their groups', () {
    const engine = KratzerEngine();
    final players = [for (var index = 1; index <= 8; index++) player(index)];
    final firstBoard = GroupMatch(
      players: [players[0], players[7]],
      scratchEligiblePlayers: [players[0], players[7]],
      isKratzer: true,
      round: 1,
      boardNumber: 1,
      scratchedPlayer: players[0],
    );
    final secondBoard = GroupMatch(
      players: [players[1], players[2]],
      scratchEligiblePlayers: [players[1], players[2]],
      isKratzer: true,
      round: 1,
      boardNumber: 2,
      scratchedPlayer: players[2],
    );
    final activePlayers = [
      players[1],
      players[3],
      players[4],
      players[5],
      players[6],
      players[7],
    ];
    final plan = engine.planGroupAdvance(
      matchHistory: [firstBoard, secondBoard],
      activePlayers: activePlayers.toSet(),
      nextRound: 2,
    );
    expect(plan.hasEliminatedGroup, isTrue);
    expect(plan.shouldPairNewGroups, isTrue);

    final assignments = engine.assignNextRound(
      activePlayers: activePlayers,
      eliminatedPlayers: [players[0], players[2]],
      availableBoards: [1, 2, 3, 4],
      round: 2,
      previousRound: plan.latestMatches,
      completedMatches: [firstBoard, secondBoard],
      playUntilElimination: true,
    );

    expect(assignments, hasLength(3));
    expect(
      assignments.expand((assignment) => assignment.players).toSet(),
      activePlayers.toSet(),
    );
    expect(assignments.map((assignment) => assignment.boardNumber).toSet(), {
      1,
      2,
      3,
    });
    expect(
      assignments.any(
        (assignment) =>
            assignment.players.toSet().containsAll([players[7], players[1]]),
      ),
      isTrue,
    );
  });

  test('round assignment balances 2–6 players across usable boards', () {
    const engine = KratzerEngine();
    final sevenPlayers = [
      for (var index = 1; index <= 7; index++) player(index),
    ];

    final twoBoards = engine.assignRound(
      players: sevenPlayers,
      availableBoards: [1, 2],
      round: 1,
    );
    expect(twoBoards.map((group) => group.players.length), [4, 3]);
    expect(twoBoards.map((group) => group.boardNumber), [1, 2]);
    expect(
      twoBoards.expand((group) => group.players).toSet(),
      sevenPlayers.toSet(),
    );

    final oneBoard = engine.assignRound(
      players: sevenPlayers,
      availableBoards: [2],
      round: 1,
    );
    expect(oneBoard, hasLength(1));
    expect(oneBoard.single.players, hasLength(6));
    expect(oneBoard.single.scratchEligiblePlayers, hasLength(6));
  });

  test('automatic assignment distributes small groups across spare boards', () {
    final assignments = const KratzerEngine().assignRound(
      players: [player(1), player(2), player(3), player(4), player(5)],
      availableBoards: [1, 2, 3],
      round: 1,
    );
    expect(assignments.map((group) => group.players.length), [3, 2]);
  });

  test(
    'automatic assignment puts eight players on all four boards as pairs',
    () {
      final assignments = const KratzerEngine().assignRound(
        players: [for (var index = 1; index <= 8; index++) player(index)],
        availableBoards: [1, 2, 3, 4],
        round: 1,
      );

      expect(assignments.map((group) => group.players.length), [2, 2, 2, 2]);
      expect(assignments.map((group) => group.boardNumber), [1, 2, 3, 4]);
    },
  );

  test('group mode uses free boards after one group eliminates a player', () {
    const engine = KratzerEngine();
    final players = [for (var index = 1; index <= 8; index++) player(index)];
    final eliminatedGroup = GroupMatch(
      players: [players[0], players[7]],
      scratchEligiblePlayers: [players[0], players[7]],
      isKratzer: true,
      round: 1,
      boardNumber: 1,
      scratchedPlayer: players[0],
    );
    final ongoingGroup = GroupMatch(
      players: [players[1], players[2]],
      scratchEligiblePlayers: [players[1], players[2]],
      isKratzer: true,
      round: 1,
      boardNumber: 2,
    );
    final activePlayers = players.skip(1).toList();
    final plan = engine.planGroupAdvance(
      matchHistory: [eliminatedGroup, ongoingGroup],
      activePlayers: activePlayers.toSet(),
      nextRound: 2,
    );
    expect(plan.hasEliminatedGroup, isTrue);
    expect(plan.shouldPairNewGroups, isFalse);

    final assignments = engine.assignNextRound(
      activePlayers: activePlayers,
      eliminatedPlayers: [players.first],
      availableBoards: [1, 2, 3, 4],
      round: 2,
      previousRound: plan.latestMatches,
      completedMatches: [eliminatedGroup],
      playUntilElimination: true,
    );

    expect(assignments, hasLength(3));
    expect(assignments.first.boardNumber, 2);
    expect(assignments.first.players, [players[1], players[2]]);
    expect(
      assignments.where((assignment) => assignment.boardNumber != 2),
      hasLength(2),
    );
  });

  test(
    'same-life pairing avoids mixing opposite life counts when possible',
    () {
      const engine = KratzerEngine();
      final players = [for (var index = 1; index <= 6; index++) player(index)];
      final history = [
        for (final player in [...players.skip(2).take(2), ...players.skip(4)])
          GroupMatch(
            isKratzer: true,
            players: [player],
            scratchEligiblePlayers: [player],
            scratchedPlayer: player,
            round: 1,
          ),
        for (final player in players.skip(4))
          GroupMatch(
            isKratzer: true,
            players: [player],
            scratchEligiblePlayers: [player],
            scratchedPlayer: player,
            round: 2,
          ),
      ];

      final assignments = engine.assignRound(
        players: players,
        availableBoards: [1, 2],
        round: 3,
        playersPerBoard: 3,
        preferSameScratchCount: true,
        completedMatches: history,
      );
      final scratches = engine.scratchCounts(history);

      expect(assignments, hasLength(2));
      for (final assignment in assignments) {
        final levels = assignment.players
            .map((player) => scratches[player] ?? 0)
            .toList();
        expect(
          levels.reduce((a, b) => a > b ? a : b) -
              levels.reduce((a, b) => a < b ? a : b),
          lessThan(2),
        );
      }
    },
  );

  test(
    'play-until-elimination keeps unaffected groups and lets others wait',
    () {
      const engine = KratzerEngine();
      final players = [for (var index = 1; index <= 6; index++) player(index)];
      final previousRound = [
        GroupMatch(
          isKratzer: true,
          players: players.take(3).toList(),
          scratchEligiblePlayers: players.take(3).toList(),
          scratchedPlayer: players.first,
          round: 1,
          boardNumber: 1,
        ),
        GroupMatch(
          isKratzer: true,
          players: players.skip(3).toList(),
          scratchEligiblePlayers: players.skip(3).toList(),
          round: 1,
          boardNumber: 2,
        ),
      ];

      final assignments = engine.assignNextRound(
        activePlayers: players.skip(1).toList(),
        eliminatedPlayers: [players.first],
        availableBoards: [1, 2],
        round: 2,
        previousRound: previousRound,
        completedMatches: previousRound,
        playersPerBoard: 3,
        playUntilElimination: true,
      );

      expect(assignments, hasLength(2));
      expect(assignments.map((assignment) => assignment.boardNumber), [2, 1]);
      expect(assignments.first.players, players.skip(3));
      expect(assignments.last.players, players.skip(1).take(2));
    },
  );

  test('two survivors from different groups are paired without fillers', () {
    const engine = KratzerEngine();
    final players = [for (var index = 1; index <= 6; index++) player(index)];
    final active = [players.first, players[3]];
    final previousRound = [
      GroupMatch(
        isKratzer: true,
        players: players.take(3).toList(),
        scratchEligiblePlayers: players.take(3).toList(),
        round: 1,
        boardNumber: 1,
      ),
      GroupMatch(
        isKratzer: true,
        players: players.skip(3).toList(),
        scratchEligiblePlayers: players.skip(3).toList(),
        round: 1,
        boardNumber: 2,
      ),
    ];

    final assignments = engine.assignNextRound(
      activePlayers: active,
      eliminatedPlayers: players
          .where((candidate) => !active.contains(candidate))
          .toList(),
      availableBoards: [1, 2, 3, 4],
      round: 2,
      previousRound: previousRound,
      completedMatches: previousRound,
      playersPerBoard: 4,
      playUntilElimination: true,
    );

    expect(assignments, hasLength(1));
    expect(assignments.single.scratchEligiblePlayers, active);
    expect(assignments.single.players, active);
  });

  test('automatic distribution uses all four boards for thirteen players', () {
    final assignments = const KratzerEngine().assignRound(
      players: [for (var index = 1; index <= 13; index++) player(index)],
      availableBoards: [1, 2, 3, 4],
      round: 1,
    );
    expect(assignments.map((group) => group.players.length), [4, 3, 3, 3]);
  });

  test('fixed three-person groups allow a two-player remainder', () {
    final assignments = const KratzerEngine().assignRound(
      players: [for (var index = 1; index <= 8; index++) player(index)],
      availableBoards: [1, 2, 3, 4],
      round: 1,
      playersPerBoard: 3,
    );
    expect(assignments.map((group) => group.players.length), [3, 3, 2]);
  });

  test(
    'repeat avoidance redirects pairs when a non-repeat round is possible',
    () {
      final players = [for (var index = 1; index <= 4; index++) player(index)];
      final history = [
        for (final pair in [
          [players[0], players[1]],
          [players[2], players[3]],
        ])
          GroupMatch(
            isKratzer: true,
            players: pair,
            scratchEligiblePlayers: pair,
            round: 1,
          ),
      ];
      final assignments = const KratzerEngine().assignRound(
        players: players,
        availableBoards: [1, 2],
        round: 2,
        playersPerBoard: 2,
        completedMatches: history,
      );
      final repeatedPairs = history
          .map((match) => match.players.toSet())
          .toList();
      expect(
        assignments.every(
          (assignment) => !repeatedPairs.any(
            (pair) => assignment.players.toSet().containsAll(pair),
          ),
        ),
        isTrue,
      );
    },
  );

  test(
    '12–16 player Kratzer tournaments finish in every automatic pairing mode',
    () {
      const engine = KratzerEngine();
      for (final playerCount in [12, 13, 14, 15, 16]) {
        for (final lives in [2, 3]) {
          for (final playersPerBoard in [null, 2, 3, 4, 5, 6]) {
            for (final pairingMode in [
              (preferSame: false, playUntilElimination: false),
              (preferSame: true, playUntilElimination: false),
              (preferSame: false, playUntilElimination: true),
              (preferSame: true, playUntilElimination: true),
            ]) {
              final players = [
                for (var index = 1; index <= playerCount; index++)
                  player(index),
              ];
              final completed = <GroupMatch>[];
              var active = List<TournamentPlayer>.of(players);
              var previousRound = <GroupMatch>[];
              var round = 0;

              while (active.length > 1 && round < playerCount * lives * 4) {
                final eliminated = players
                    .where((candidate) => !active.contains(candidate))
                    .toList();
                final assignments = round == 0
                    ? engine.assignRound(
                        players: active,
                        eliminatedFillers: eliminated,
                        availableBoards: [1, 2, 3, 4],
                        round: 1,
                        playersPerBoard: playersPerBoard,
                        preferSameScratchCount: pairingMode.preferSame,
                        completedMatches: completed,
                      )
                    : engine.assignNextRound(
                        activePlayers: active,
                        eliminatedPlayers: eliminated,
                        availableBoards: [1, 2, 3, 4],
                        round: round + 1,
                        previousRound: previousRound,
                        completedMatches: completed,
                        playersPerBoard: playersPerBoard,
                        preferSameScratchCount: pairingMode.preferSame,
                        playUntilElimination: pairingMode.playUntilElimination,
                      );

                expect(
                  assignments,
                  isNotEmpty,
                  reason:
                      '$playerCount players, $lives lives, '
                      '$playersPerBoard per board, $pairingMode, round $round',
                );
                final assignedPlayers = <TournamentPlayer>{};
                final scratches = engine.scratchCounts(completed);
                final nextMatches = <GroupMatch>[];
                for (final assignment in assignments) {
                  expect(assignment.players.length, inInclusiveRange(2, 6));
                  expect(assignment.scratchEligiblePlayers, isNotEmpty);
                  expect(
                    assignment.scratchEligiblePlayers.every(active.contains),
                    isTrue,
                    reason: 'Eliminated participants must not be eligible.',
                  );
                  expect(
                    assignment.scratchEligiblePlayers.every(
                      assignedPlayers.add,
                    ),
                    isTrue,
                    reason: 'A participant cannot be assigned twice per round.',
                  );
                  final eligible = assignment.scratchEligiblePlayers;
                  final scratched = eligible.reduce(
                    (left, right) =>
                        (scratches[left] ?? 0) >= (scratches[right] ?? 0)
                        ? left
                        : right,
                  );
                  nextMatches.add(
                    GroupMatch(
                      players: assignment.players,
                      scratchEligiblePlayers: eligible,
                      isKratzer: true,
                      scratchedPlayer: scratched,
                      round: round + 1,
                      boardNumber: assignment.boardNumber,
                      finishedAt: DateTime.utc(2026, 1, 1, 0, round),
                    ),
                  );
                }
                previousRound = nextMatches;
                completed.addAll(nextMatches);
                active = engine.activePlayers(
                  players: players,
                  completedMatches: completed,
                  lives: lives,
                );
                round++;
              }

              expect(
                active,
                hasLength(1),
                reason:
                    '$playerCount players, $lives lives, '
                    '$playersPerBoard per board, $pairingMode did not finish.',
              );
              expect(completed.every((match) => match.isResolved), isTrue);
            }
          }
        }
      }
    },
  );

  test(
    'a 16-player four-board Kratzer estimate uses one leg per encounter',
    () {
      final estimate = const KratzerEngine().estimateDuration(
        playerCount: 16,
        lives: 3,
        boards: 4,
        playersPerBoard: 4,
        baseMatchMinutes: 3.5,
      );

      expect(estimate.games, greaterThan(0));
      expect(estimate.minutes, lessThan(180));
    },
  );

  test('fixed player counts use that many active players per board', () {
    const engine = KratzerEngine();
    final players = [for (var index = 1; index <= 15; index++) player(index)];

    final evenlyDistributed = engine.assignRound(
      players: players,
      availableBoards: [1, 2, 3, 4],
      round: 1,
    );
    expect(evenlyDistributed.map((assignment) => assignment.players.length), [
      4,
      4,
      4,
      3,
    ]);

    final assignments = engine.assignRound(
      players: players,
      availableBoards: [1, 2, 3, 4],
      round: 1,
      playersPerBoard: 4,
    );

    expect(assignments.map((assignment) => assignment.players.length), [
      4,
      4,
      4,
      3,
    ]);
    expect(
      assignments.expand((assignment) => assignment.scratchEligiblePlayers),
      hasLength(15),
    );
    final coveredPlayers = <TournamentPlayer>{};
    for (var round = 1; round <= 5; round++) {
      coveredPlayers.addAll(
        engine
            .assignRound(
              players: players,
              availableBoards: [1, 2, 3, 4],
              round: round,
              playersPerBoard: 4,
            )
            .expand((assignment) => assignment.scratchEligiblePlayers),
      );
    }
    expect(coveredPlayers, players.toSet());
  });

  test('equal scratch counts are kept together when possible', () {
    const engine = KratzerEngine();
    final players = [for (var index = 1; index <= 6; index++) player(index)];
    final history = [
      for (final scratched in players.skip(3))
        GroupMatch(
          isKratzer: true,
          players: players,
          scratchEligiblePlayers: players,
          scratchedPlayer: scratched,
          round: 1,
        ),
    ];

    final assignments = engine.assignRound(
      players: players,
      availableBoards: [1, 2],
      round: 4,
      preferSameScratchCount: true,
      completedMatches: history,
    );

    expect(
      assignments[0].scratchEligiblePlayers.toSet(),
      players.take(3).toSet(),
    );
    expect(
      assignments[1].scratchEligiblePlayers.toSet(),
      players.skip(3).toSet(),
    );
  });

  test(
    'equal-life preference avoids repeated opponents and balances games',
    () {
      const engine = KratzerEngine();
      final players = [for (var index = 1; index <= 5; index++) player(index)];
      final history = <GroupMatch>[
        GroupMatch(
          isKratzer: true,
          players: players.take(3).toList(),
          scratchEligiblePlayers: players.take(3).toList(),
          scratchedPlayer: players.first,
          round: 1,
        ),
      ];

      final nextRound = engine.assignRound(
        players: players,
        availableBoards: [1, 2],
        round: 2,
        playersPerBoard: 3,
        preferSameScratchCount: true,
        completedMatches: history,
      );
      final nextPlayers = nextRound
          .expand((assignment) => assignment.scratchEligiblePlayers)
          .toList();
      expect(nextPlayers, containsAll(players));
      expect(nextRound.map((assignment) => assignment.players.length), [3, 2]);

      history.add(
        GroupMatch(
          isKratzer: true,
          players: nextPlayers,
          scratchEligiblePlayers: nextPlayers,
          round: 2,
        ),
      );
      final gamesPlayed = {for (final candidate in players) candidate: 0};
      for (final match in history) {
        for (final candidate in match.scratchEligiblePlayers) {
          gamesPlayed.update(candidate, (count) => count + 1);
        }
      }
      expect(
        gamesPlayed.values.reduce((a, b) => a > b ? a : b) -
            gamesPlayed.values.reduce((a, b) => a < b ? a : b),
        lessThanOrEqualTo(1),
      );
    },
  );

  test('groups repeat until a player is eliminated', () {
    const engine = KratzerEngine();
    final players = [for (var index = 1; index <= 6; index++) player(index)];
    final firstGroup = GroupMatch(
      isKratzer: true,
      players: players.take(3).toList(),
      scratchEligiblePlayers: players.take(3).toList(),
      round: 1,
      boardNumber: 1,
    );
    final secondGroup = GroupMatch(
      isKratzer: true,
      players: players.skip(3).toList(),
      scratchEligiblePlayers: players.skip(3).toList(),
      round: 1,
      boardNumber: 2,
    );

    final repeated = engine.assignNextRound(
      activePlayers: players,
      eliminatedPlayers: const [],
      availableBoards: [1, 2],
      round: 2,
      previousRound: [firstGroup, secondGroup],
      completedMatches: const [],
      playUntilElimination: true,
    );
    expect(repeated.map((assignment) => assignment.players), [
      firstGroup.players,
      secondGroup.players,
    ]);

    final currentResult = GroupMatch(
      isKratzer: true,
      players: firstGroup.players,
      scratchEligiblePlayers: firstGroup.scratchEligiblePlayers,
      scratchedPlayer: players.first,
      round: 1,
      boardNumber: 1,
    );
    final eliminationHistory = [
      for (var round = 1; round <= 2; round++)
        GroupMatch(
          isKratzer: true,
          players: firstGroup.players,
          scratchEligiblePlayers: firstGroup.scratchEligiblePlayers,
          scratchedPlayer: players.first,
          round: round,
          boardNumber: 1,
        ),
      currentResult,
      secondGroup,
    ];
    final active = engine.activePlayers(
      players: players,
      completedMatches: eliminationHistory,
      lives: 3,
    );
    final reshuffled = engine.assignNextRound(
      activePlayers: active,
      eliminatedPlayers: [players.first],
      availableBoards: [1, 2],
      round: 2,
      previousRound: [currentResult, secondGroup],
      completedMatches: eliminationHistory,
      playUntilElimination: true,
    );
    expect(
      reshuffled.expand((assignment) => assignment.scratchEligiblePlayers),
      isNot(contains(players.first)),
    );
  });

  test('starting scratches count toward lives and survive player JSON', () {
    const engine = KratzerEngine();
    final eliminated = player(1).copyWith(kratzerStartingScratches: 3);
    final scratched = player(2).copyWith(kratzerStartingScratches: 1);
    final active = player(3);
    final history = [
      GroupMatch(
        isKratzer: true,
        players: [eliminated, scratched, active],
        scratchEligiblePlayers: [eliminated, scratched, active],
        scratchedPlayer: scratched,
        round: 1,
      ),
    ];

    expect(
      engine.activePlayers(
        players: [eliminated, scratched, active],
        completedMatches: history,
        lives: 3,
      ),
      [scratched, active],
    );
    expect(TournamentPlayer.fromJson(scratched.toJson()), scratched);

    final firstRound = engine.assignRound(
      players: [scratched, active],
      eliminatedFillers: [eliminated],
      availableBoards: [1],
      round: 1,
    );
    expect(firstRound.single.players.toSet(), {scratched, active});
    expect(firstRound.single.scratchEligiblePlayers.toSet(), {
      scratched,
      active,
    });

    final stage = KnockoutTournamentRunStage(
      name: 'Kratzer',
      rounds: [history],
      isKratzer: true,
      eliminationLossLimit: 3,
      participants: [eliminated, scratched, active],
    );
    expect(stage.scratchesFor(scratched), 2);
    expect(stage.scratchesFor(eliminated), 3);
  });

  test(
    'Kratzer bonus lives are stored and can exceed the starting life limit',
    () {
      final players = [player(1), player(2), player(3)];
      final bonusMatch = GroupMatch(
        isKratzer: true,
        players: players,
        scratchEligiblePlayers: players,
        scratchedPlayer: players[0],
        kratzerBonusLives: [
          KratzerBonusLife(
            player: players[1],
            type: KratzerBonusLifeType.score180,
          ),
        ],
        round: 1,
      );
      final stage = KnockoutTournamentRunStage(
        name: 'Kratzer',
        rounds: [
          [bonusMatch],
        ],
        eliminationLossLimit: 1,
        isKratzer: true,
        kratzerBonusLifeFor180: true,
        participants: players,
      );
      final restoredTournament = CreatedTournament.fromJson(
        CreatedTournament(
          name: 'Kratzer',
          players: players,
          stages: const [],
          runStages: [stage],
        ).toJson(),
      );
      final restored =
          restoredTournament.runStages.single as KnockoutTournamentRunStage;
      final restoredMatch = restored.matches.single;

      expect(restored.kratzerBonusLifeFor180, isTrue);
      expect(restored.livesRemainingFor(players[1]), 2);
      expect(restoredMatch.kratzerBonusLives.single.player, players[1]);
      expect(
        restoredMatch.kratzerBonusLives.single.type,
        KratzerBonusLifeType.score180,
      );
      expect(
        const KratzerEngine().activePlayers(
          players: players,
          completedMatches: restored.matches,
          lives: restored.eliminationLossLimit,
        ),
        players.skip(1).toList(),
      );
    },
  );

  test(
    'multi-group matches keep scratched but not eliminated players eligible',
    () {
      const engine = KratzerEngine();
      final players = [for (var index = 1; index <= 12; index++) player(index)];
      final firstRound = engine.assignRound(
        players: players,
        availableBoards: [1, 2],
        round: 1,
      );
      expect(firstRound.map((assignment) => assignment.players.length), [6, 6]);

      final priorScratches = [
        for (final assignment in firstRound)
          GroupMatch(
            isKratzer: true,
            players: assignment.players,
            scratchEligiblePlayers: assignment.scratchEligiblePlayers,
            scratchedPlayer: assignment.players.first,
            round: 1,
          ),
      ];
      final active = engine.activePlayers(
        players: players,
        completedMatches: priorScratches,
        lives: 2,
      );
      final nextRound = engine.assignRound(
        players: active,
        eliminatedFillers: players.where((p) => !active.contains(p)).toList(),
        availableBoards: [1, 2],
        round: 2,
      );

      expect(
        active,
        containsAll([firstRound[0].players.first, firstRound[1].players.first]),
      );
      expect(
        nextRound.expand((assignment) => assignment.scratchEligiblePlayers),
        containsAll([firstRound[0].players.first, firstRound[1].players.first]),
      );
    },
  );

  test('a two-player tail is played without an eliminated filler', () {
    final first = player(1);
    final second = player(2);
    final assignments = const KratzerEngine().assignRound(
      players: [first, second],
      eliminatedFillers: [player(3)],
      availableBoards: [1],
      round: 1,
    );
    expect(assignments.single.players, hasLength(2));
    expect(assignments.single.scratchEligiblePlayers.toSet(), {first, second});
  });

  test('only scratched players lose lives and one remaining player wins', () {
    const engine = KratzerEngine();
    final players = [player(1), player(2), player(3)];
    final matches = [
      for (var loss = 0; loss < 2; loss++)
        GroupMatch(
          isKratzer: true,
          players: players,
          scratchEligiblePlayers: players,
          scratchedPlayer: players.first,
          round: loss + 1,
        ),
      for (var loss = 0; loss < 3; loss++)
        GroupMatch(
          isKratzer: true,
          players: players,
          scratchEligiblePlayers: players,
          scratchedPlayer: players[1],
          round: loss + 3,
        ),
    ];
    expect(
      engine.activePlayers(
        players: players,
        completedMatches: matches,
        lives: 3,
      ),
      [players.first, players.last],
    );
    expect(engine.requiredScratches(8, 3), 21);
    expect(matches.first.winner, isNull);
    expect(matches.first.loser, players.first);
  });

  test('multiple life changes support extra scratches and life refunds', () {
    final players = [player(1), player(2), player(3)];
    final match = GroupMatch(
      isKratzer: true,
      players: players,
      scratchEligiblePlayers: players,
      kratzerLifeChanges: [
        KratzerLifeChange(player: players[0], amount: 2),
        KratzerLifeChange(player: players[1], amount: -1),
      ],
      round: 1,
    );
    final stage = KnockoutTournamentRunStage(
      name: 'Kratzer',
      rounds: [
        [match],
      ],
      eliminationLossLimit: 3,
      isKratzer: true,
      participants: players,
    );

    expect(stage.scratchesFor(players[0]), 2);
    expect(stage.livesRemainingFor(players[0]), 1);
    expect(stage.scratchesFor(players[1]), -1);
    expect(stage.livesRemainingFor(players[1]), 4);
    expect(
      const KratzerEngine().activePlayers(
        players: players,
        completedMatches: stage.matches,
        lives: stage.eliminationLossLimit,
      ),
      players,
    );
  });

  test(
    'extra boards reduce time when they enable parallel two-player games',
    () {
      const engine = KratzerEngine();
      final oneBoard = engine.estimateDuration(
        playerCount: 4,
        lives: 1,
        boards: 1,
        baseMatchMinutes: 4,
      );
      final twoBoards = engine.estimateDuration(
        playerCount: 4,
        lives: 1,
        boards: 2,
        baseMatchMinutes: 4,
      );
      expect(oneBoard.games, 3);
      expect(oneBoard.minutes, 18);
      expect(twoBoards.games, oneBoard.games);
      expect(twoBoards.minutes, 8);
      expect(twoBoards.minutes, lessThan(oneBoard.minutes));
      final estimateByBoardCount = [
        for (final boards in [3, 4, 5])
          engine
              .estimateDuration(
                playerCount: 8,
                lives: 3,
                boards: boards,
                baseMatchMinutes: 8,
              )
              .minutes,
      ];
      expect(
        estimateByBoardCount[1],
        lessThanOrEqualTo(estimateByBoardCount[0]),
      );
      expect(
        estimateByBoardCount[2],
        lessThanOrEqualTo(estimateByBoardCount[1]),
      );
      expect(
        engine.estimatedGameCount(playerCount: 4, lives: 1, boards: 1),
        oneBoard.games,
      );
    },
  );

  test('Kratzer adds board change time only between active rounds', () {
    const engine = KratzerEngine();
    final withoutIdle = engine.estimateDuration(
      playerCount: 4,
      lives: 1,
      boards: 1,
      baseMatchMinutes: 4,
    );
    final withIdle = engine.estimateDuration(
      playerCount: 4,
      lives: 1,
      boards: 1,
      baseMatchMinutes: 4,
      boardIdleMinutes: 3,
    );

    expect(withIdle.rounds, greaterThan(1));
    expect(withIdle.minutes, withoutIdle.minutes + (withIdle.rounds - 1) * 3);
  });

  test('duration estimates enough games to eliminate all but one player', () {
    const engine = KratzerEngine();
    for (final players in [3, 4, 6, 7, 12]) {
      for (final lives in [1, 2, 5]) {
        for (final boards in [1, 2, 4]) {
          expect(
            engine.estimatedGameCount(
              playerCount: players,
              lives: lives,
              boards: boards,
            ),
            greaterThanOrEqualTo(engine.requiredScratches(players, lives)),
            reason: '$players players, $lives lives, $boards boards',
          );
        }
      }
    }
    expect(engine.estimatedGameCount(playerCount: 3, lives: 2, boards: 1), 4);
  });

  test('progress estimate reports a changing total range', () {
    const engine = KratzerEngine();
    final players = [for (var index = 1; index <= 11; index++) player(index)];
    final stage = KnockoutTournamentRunStage(
      name: 'Kratzer',
      isKratzer: true,
      eliminationLossLimit: 3,
      participants: players,
      rounds: [
        [
          GroupMatch(
            players: [players[0], players[1]],
            scratchEligiblePlayers: [players[0], players[1]],
            isKratzer: true,
            scratchedPlayer: players[0],
            kratzerBonusLives: [
              KratzerBonusLife(
                player: players[1],
                type: KratzerBonusLifeType.score180,
              ),
            ],
            round: 1,
          ),
        ],
      ],
    );

    final estimate = engine.estimateProgress(stage: stage, boards: 1);

    expect(estimate.completedGames, 1);
    expect(estimate.minimumTotalGames, 30);
    expect(estimate.maximumTotalGames, greaterThan(estimate.minimumTotalGames));
  });

  test(
    'finished Kratzer progress stops at the actual completed match count',
    () {
      const engine = KratzerEngine();
      final players = [for (var index = 1; index <= 3; index++) player(index)];
      final stage = KnockoutTournamentRunStage(
        name: 'Kratzer',
        isKratzer: true,
        eliminationLossLimit: 1,
        participants: players,
        rounds: [
          [
            for (var index = 0; index < 2; index++)
              GroupMatch(
                players: [players[index], players[index + 1]],
                scratchEligiblePlayers: [players[index], players[index + 1]],
                isKratzer: true,
                scratchedPlayer: players[index],
                round: 1,
              ),
          ],
          [
            GroupMatch(
              players: [players[1], players[2]],
              scratchEligiblePlayers: [players[1], players[2]],
              isKratzer: true,
              scratchedPlayer: players[1],
              round: 2,
            ),
          ],
        ],
      );

      final estimate = engine.estimateProgress(stage: stage, boards: 1);

      expect(estimate.completedGames, 3);
      expect(estimate.minimumTotalGames, 3);
      expect(estimate.maximumTotalGames, 3);
    },
  );

  test('duration estimate reflects configured players per board', () {
    const engine = KratzerEngine();
    final evenlyDistributed = engine.estimateDuration(
      playerCount: 12,
      lives: 2,
      boards: 4,
      baseMatchMinutes: 4,
    );
    final sixPerBoard = engine.estimateDuration(
      playerCount: 12,
      lives: 2,
      boards: 4,
      playersPerBoard: 6,
      baseMatchMinutes: 4,
    );

    expect(sixPerBoard.minutes, isNot(evenlyDistributed.minutes));
  });

  test(
    'tournament JSON preserves Kratzer round data and excludes rankings',
    () {
      final players = [player(1), player(2), player(3)];
      final match = GroupMatch(
        isKratzer: true,
        players: players,
        scratchEligiblePlayers: players,
        scratchedPlayer: players.first,
        kratzerLifeChanges: [
          KratzerLifeChange(player: players.first, amount: 2),
          KratzerLifeChange(player: players[1], amount: -1),
        ],
        round: 1,
        boardNumber: 2,
      );
      final administration = GroupMatch(
        isKratzer: true,
        players: [players.last],
        scratchEligiblePlayers: [players.last],
        manualScratchAdjustment: 1,
        round: 1,
      );
      final tournament = CreatedTournament(
        name: 'Kratzer',
        players: players,
        stages: const [
          TournamentStage(
            name: 'Kratzer',
            type: 'kratzer',
            knockoutLives: 4,
            kratzerPlayersPerBoard: 2,
            kratzerPreferSameScratchCount: true,
            kratzerPlayUntilElimination: true,
            kratzerAvoidRepeatedEncounters: false,
            kratzerLifeDisplayStyle: KratzerLifeDisplayStyle.hearts,
            kratzerTieBehavior: KratzerTieBehavior.lastPlayerWithHighestScore,
            kratzerBonusLifeFor180: true,
            kratzerBonusLifeForHighFinish: true,
          ),
        ],
        runStages: [
          KnockoutTournamentRunStage(
            name: 'Kratzer',
            rounds: [
              [match],
            ],
            eliminationLossLimit: 4,
            isKratzer: true,
            kratzerPlayersPerBoard: 2,
            kratzerPreferSameScratchCount: true,
            kratzerPlayUntilElimination: true,
            kratzerAvoidRepeatedEncounters: false,
            kratzerLifeDisplayStyle: KratzerLifeDisplayStyle.hearts,
            kratzerTieBehavior: KratzerTieBehavior.lastPlayerWithHighestScore,
            kratzerBonusLifeFor180: true,
            kratzerBonusLifeForHighFinish: true,
            participants: players,
            administrativeMatches: [administration],
          ),
        ],
        countsForRanking: true,
        rankingIds: const ['ranking-id'],
      );

      final restored = CreatedTournament.fromJson(tournament.toJson());
      final restoredStage =
          restored.runStages.single as KnockoutTournamentRunStage;
      final restoredMatch = restoredStage.rounds.single.single;
      expect(restored.isKratzerTournament, isTrue);
      expect(restored.countsForRanking, isFalse);
      expect(restoredStage.isKratzer, isTrue);
      expect(restored.stages.single.kratzerPlayersPerBoard, 2);
      expect(restored.stages.single.kratzerPreferSameScratchCount, isTrue);
      expect(restored.stages.single.kratzerPlayUntilElimination, isTrue);
      expect(restored.stages.single.kratzerAvoidRepeatedEncounters, isFalse);
      expect(
        restored.stages.single.kratzerLifeDisplayStyle,
        KratzerLifeDisplayStyle.hearts,
      );
      expect(
        restored.stages.single.kratzerTieBehavior,
        KratzerTieBehavior.lastPlayerWithHighestScore,
      );
      expect(restored.stages.single.kratzerBonusLifeFor180, isTrue);
      expect(restored.stages.single.kratzerBonusLifeForHighFinish, isTrue);
      expect(restoredStage.kratzerPlayersPerBoard, 2);
      expect(restoredStage.kratzerPreferSameScratchCount, isTrue);
      expect(restoredStage.kratzerPlayUntilElimination, isTrue);
      expect(restoredStage.kratzerAvoidRepeatedEncounters, isFalse);
      expect(
        restoredStage.kratzerLifeDisplayStyle,
        KratzerLifeDisplayStyle.hearts,
      );
      expect(
        restoredStage.kratzerTieBehavior,
        KratzerTieBehavior.lastPlayerWithHighestScore,
      );
      expect(restoredStage.kratzerBonusLifeFor180, isTrue);
      expect(restoredStage.kratzerBonusLifeForHighFinish, isTrue);
      expect(restoredStage.participants, players);
      expect(
        restoredStage.administrativeMatches.single.manualScratchAdjustment,
        1,
      );
      expect(restoredStage.scratchesFor(players.last), 1);
      expect(
        restoredMatch.participantLabel,
        'Teilnehmer 1 · Teilnehmer 2 · Teilnehmer 3',
      );
      expect(restoredMatch.scratchedPlayer, players.first);
      expect(
        restoredMatch.kratzerLifeChanges
            .map((change) => (change.player.name, change.amount))
            .toList(),
        [(players.first.name, 2), (players[1].name, -1)],
      );
      expect(restoredMatch.winner, isNull);
      expect(restoredMatch.loser, players.first);
    },
  );
}
