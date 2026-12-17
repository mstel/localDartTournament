import 'package:flutter_test/flutter_test.dart';
import 'package:dart_tournament_manager/features/tournaments/application/tournament_director_snapshot.dart';
import 'package:dart_tournament_manager/features/tournaments/application/order_of_play/order_of_play_controller.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';

CreatedTournament fixture({int boards = 2}) {
  final players = [for (var i = 1; i <= 6; i++) TournamentPlayer.generated(i)];
  return CreatedTournament(
    name: 'Test',
    players: players,
    stages: [],
    boardCount: boards,
    runStages: [
      GroupTournamentRunStage(
        name: 'Gruppen',
        groupPlayType: 'round_robin',
        qualificationPlan: null,
        tieBreakers: defaultGroupTieBreakers,
        groups: [
          TournamentGroup(
            name: 'A',
            playType: 'round_robin',
            players: players,
            matches: [
              for (var a = 0; a < players.length; a++)
                for (var b = a + 1; b < players.length; b++)
                  GroupMatch(
                    homePlayer: players[a],
                    awayPlayer: players[b],
                    round: 1,
                  ),
            ],
          ),
        ],
      ),
    ],
  );
}

void main() {
  const controller = OrderOfPlayController();
  test('multi-board assignment behavior defaults to mirror and persists', () {
    final tournament = fixture();
    expect(tournament.directorMultiBoardAssignmentBehavior, 'mirror');

    final expanded = CreatedTournament.fromJson(
      tournament.toJson()..['directorMultiBoardAssignmentBehavior'] = 'expand',
    );
    expect(expanded.directorMultiBoardAssignmentBehavior, 'expand');
    final merged = CreatedTournament.fromJson(
      tournament.toJson()..['directorMultiBoardAssignmentBehavior'] = 'merge',
    );
    expect(merged.directorMultiBoardAssignmentBehavior, 'merge');
    final assigned = CreatedTournament.fromJson(
      tournament.toJson()
        ..['directorMultiBoardAssignmentBehavior'] = 'assigned',
    );
    expect(assigned.directorMultiBoardAssignmentBehavior, 'assigned');
    expect(
      CreatedTournament.fromJson(
        tournament.toJson()
          ..['directorMultiBoardAssignmentBehavior'] = 'unknown',
      ).directorMultiBoardAssignmentBehavior,
      'mirror',
    );
  });
  test('legacy fixed order data loads as a fixed schedule', () {
    final data = fixture().toJson()..['directorPlayOrderMode'] = 'fixed_order';

    expect(
      CreatedTournament.fromJson(data).directorPlayOrderMode,
      'fixed_schedule',
    );
  });
  test('fixed schedule assigns positions to unknown future pairings', () {
    final tournament = fixture();
    final group =
        (tournament.runStages.single as GroupTournamentRunStage).groups.single;
    final futureMatch = GroupMatch(round: 4);
    group.matches.add(futureMatch);

    controller.initializeFixedSchedule(tournament);

    final entries = controller.entries(tournament);
    final orders = entries
        .map((entry) => entry.match.fixedScheduleOrder)
        .toList();
    expect(orders, everyElement(isNotNull));
    expect(orders.toSet(), hasLength(entries.length));
    expect(
      futureMatch.fixedScheduleOrder,
      orders.reduce((a, b) => a! > b! ? a : b),
    );
  });
  test('display ordering follows fixed schedules and dynamic board plans', () {
    final tournament = fixture(boards: 3);
    final entries = controller.entries(tournament);
    for (var index = 0; index < entries.length; index++) {
      entries[index].match.fixedScheduleOrder = entries.length - index;
    }

    tournament.directorPlayOrderMode = 'fixed_schedule';
    expect(
      controller
          .orderedEntriesForStage(tournament, 0)
          .map((entry) => entry.match),
      orderedEquals(entries.reversed.map((entry) => entry.match)),
    );

    tournament
      ..directorPlayOrderMode = 'dynamic'
      ..directorModeEnabled = true
      ..directorSchedulingStrategy = 'global';
    final schedule = controller.plan(tournament, 0);
    expect(
      controller
          .orderedEntriesForStage(tournament, 0)
          .map((entry) => entry.match),
      orderedEquals(
        schedule.planned.map((assignment) => assignment.entry.match),
      ),
    );
  });
  test(
    'legacy fixed order keeps known positions and appends missing slots',
    () {
      final tournament = fixture();
      final entries = controller.entries(tournament);
      entries[0].match.fixedScheduleOrder = 0;
      entries[1].match.fixedScheduleOrder = 1;

      controller.initializeFixedSchedule(tournament);

      expect(entries[0].match.fixedScheduleOrder, 0);
      expect(entries[1].match.fixedScheduleOrder, 1);
      expect(
        entries.skip(2).map((entry) => entry.match.fixedScheduleOrder),
        orderedEquals(
          List<int>.generate(entries.length - 2, (index) => index + 2),
        ),
      );
    },
  );
  test(
    'participant suggestion excludes busy opponents and occupied boards',
    () {
      final t = fixture();
      final first = controller.suggestForPlayer(t, 0, t.players.first)!;
      expect(controller.start(t, 0, first.entry.match, first.board), true);
      expect(controller.suggestForPlayer(t, 0, t.players.first), isNull);
      final idle = t.players.firstWhere(
        (p) => !first.entry.players.contains(p.tournamentIdentity),
      );
      final next = controller.suggestForPlayer(t, 0, idle)!;
      expect(next.board, isNot(first.board));
      expect(next.entry.players.intersection(first.entry.players), isEmpty);
      expect(controller.start(t, 0, next.entry.match, next.board), true);
      expect(controller.suggestForPlayer(t, 0, t.players.last), isNull);
    },
  );
  test('all matches scheduled once with no board or player conflicts', () {
    for (final boards in [1, 2, 3, 4]) {
      final tournament = fixture(boards: boards);
      final schedule = controller.plan(tournament, 0);
      expect(schedule.planned.length, 15);
      expect(schedule.planned.map((e) => e.entry.match).toSet().length, 15);
      for (final block in schedule.planned.map((e) => e.block).toSet()) {
        final wave = schedule.planned.where((e) => e.block == block).toList();
        expect(wave.length, lessThanOrEqualTo(boards));
        expect(wave.map((e) => e.board).toSet().length, wave.length);
        expect(
          wave.expand((e) => e.entry.players).toSet().length,
          wave.length * 2,
        );
      }
    }
  });
  test('one group can use several boards in the same play block', () {
    final schedule = controller.plan(fixture(boards: 4), 0);
    final firstBlock = schedule.planned.where((entry) => entry.block == 0);

    expect(firstBlock.length, greaterThan(1));
    expect(firstBlock.map((entry) => entry.board).toSet(), {1, 2, 3});
    expect(firstBlock.map((entry) => entry.entry.origin).toSet(), hasLength(1));
  });
  test(
    'fixed schedule mirrors same-group recommendations across assigned boards',
    () {
      final tournament = fixture(boards: 2)
        ..directorModeEnabled = true
        ..directorSchedulingStrategy = 'group'
        ..directorPlayOrderMode = 'fixed_schedule'
        ..directorGroupBoardAssignments['0:A'] = [1, 2];

      controller.initializeFixedSchedule(tournament);
      final firstBlock = controller
          .plan(tournament, 0)
          .planned
          .where((assignment) => assignment.block == 0)
          .toList();
      final snapshot = TournamentDirectorSnapshot(tournament, 0);

      expect(firstBlock, hasLength(2));
      expect(firstBlock.map((assignment) => assignment.board).toSet(), {1, 2});
      expect(
        firstBlock.expand((assignment) => assignment.entry.players).toSet(),
        hasLength(4),
      );
      expect(
        snapshot
            .upcomingForBoard(1)
            .map((assignment) => assignment.entry.match),
        orderedEquals(
          snapshot
              .upcomingForBoard(2)
              .map((assignment) => assignment.entry.match),
        ),
      );
    },
  );
  test('assigned league mode keeps a unique rotating queue per board', () {
    final tournament = fixture(boards: 4)
      ..directorModeEnabled = true
      ..directorSchedulingStrategy = 'group'
      ..directorPlayOrderMode = 'fixed_schedule'
      ..directorMultiBoardAssignmentBehavior = 'assigned'
      ..directorGroupBoardAssignments['0:A'] = [1, 2, 3, 4];

    controller.initializeFixedSchedule(tournament);
    final snapshot = TournamentDirectorSnapshot(tournament, 0);
    final boardOne = snapshot
        .upcomingForBoard(1)
        .map((assignment) => assignment.entry.match)
        .toList();
    final boardTwo = snapshot
        .upcomingForBoard(2)
        .map((assignment) => assignment.entry.match)
        .toList();

    expect(boardOne, isNotEmpty);
    expect(boardTwo, isNotEmpty);
    expect(boardOne.first, isNot(boardTwo.first));
    expect(
      snapshot
          .upcomingForBoard(1)
          .map((assignment) => assignment.board)
          .toSet(),
      {1},
    );
    expect(
      snapshot
          .upcomingForBoard(2)
          .map((assignment) => assignment.board)
          .toSet(),
      {2},
    );
    final boardOneOrders = boardOne
        .map((match) => match.fixedScheduleOrder!)
        .toList();
    final boardTwoOrders = boardTwo
        .map((match) => match.fixedScheduleOrder!)
        .toList();
    expect(boardOneOrders, orderedEquals([...boardOneOrders]..sort()));
    expect(boardTwoOrders, orderedEquals([...boardTwoOrders]..sort()));
    expect(boardOneOrders.first, lessThan(boardTwoOrders.first));
  });
  test(
    'merge behavior expands the schedule and combines recommendations across assigned boards',
    () {
      final tournament = fixture(boards: 2)
        ..directorModeEnabled = true
        ..directorSchedulingStrategy = 'group'
        ..directorPlayOrderMode = 'fixed_schedule'
        ..directorMultiBoardAssignmentBehavior = 'merge'
        ..directorGroupBoardAssignments['0:A'] = [1, 2];

      controller.initializeFixedSchedule(tournament);
      final snapshot = TournamentDirectorSnapshot(tournament, 0);

      expect(snapshot.mergedGroupBoards(), {
        '0:A': [1, 2],
      });
      final recommendations = snapshot.upcomingForBoards([
        1,
        2,
      ], groupKey: '0:A');
      expect(recommendations, hasLength(6));
      expect(
        recommendations.map((assignment) => assignment.entry.match).toSet(),
        hasLength(6),
      );
    },
  );
  test('running fixed-schedule matches cannot be moved', () {
    final tournament = fixture()
      ..directorModeEnabled = true
      ..directorPlayOrderMode = 'fixed_schedule';
    controller.initializeFixedSchedule(tournament);
    final match = controller.plan(tournament, 0).planned.first.entry.match;
    expect(controller.start(tournament, 0, match, 1), isTrue);
    final orderBefore = match.fixedScheduleOrder;

    expect(
      controller.moveFixedScheduleMatch(tournament, match, targetIndex: 5),
      isFalse,
    );
    expect(match.fixedScheduleOrder, orderBefore);
  });
  test(
    'fixed + global allows an out-of-order start without rewriting the fixed order',
    () {
      final tournament = fixture(boards: 2)
        ..directorModeEnabled = true
        ..directorSchedulingStrategy = 'global'
        ..directorPlayOrderMode = 'fixed_schedule';
      controller.initializeFixedSchedule(tournament);
      final entries = controller.entries(tournament)
        ..sort(
          (a, b) => a.match.fixedScheduleOrder!.compareTo(
            b.match.fixedScheduleOrder!,
          ),
        );
      final orders = {
        for (final entry in entries)
          entry.match: entry.match.fixedScheduleOrder,
      };
      final first = entries.first.match;
      final laterEntry = entries.last;
      final later = laterEntry.match;
      final colliding = entries.firstWhere(
        (entry) =>
            entry.match != later &&
            entry.players.any(laterEntry.players.contains),
      );

      expect(controller.start(tournament, 0, later, 1), isTrue);
      expect(later.boardNumber, 1);
      expect(later.startedPlayers, isNotNull);
      for (final entry in entries) {
        expect(entry.match.fixedScheduleOrder, orders[entry.match]);
      }

      // The board is occupied and a running player may not play a second match.
      expect(controller.start(tournament, 0, first, 1), isFalse);
      expect(controller.start(tournament, 0, colliding.match, 2), isFalse);

      final blocked =
          CreatedTournament.fromJson(
              fixture(boards: 2).toJson()..['blockedBoards'] = [2],
            )
            ..directorModeEnabled = true
            ..directorSchedulingStrategy = 'global'
            ..directorPlayOrderMode = 'fixed_schedule';
      controller.initializeFixedSchedule(blocked);
      final candidate = controller.plan(blocked, 0).planned.first.entry.match;
      expect(controller.start(blocked, 0, candidate, 2), isFalse);
    },
  );

  test('expand behavior keeps board assignments binding for fixed + group', () {
    final players = [
      for (var index = 1; index <= 6; index++)
        TournamentPlayer.generated(index),
    ];
    final aMatch = GroupMatch(
      homePlayer: players[0],
      awayPlayer: players[1],
      round: 1,
    );
    final bMatches = [
      GroupMatch(homePlayer: players[2], awayPlayer: players[3], round: 1),
      GroupMatch(homePlayer: players[4], awayPlayer: players[5], round: 1),
    ];
    final tournament = CreatedTournament(
      name: 'Expand',
      players: players,
      stages: const [],
      boardCount: 3,
      directorModeEnabled: true,
      directorSchedulingStrategy: 'group',
      directorPlayOrderMode: 'fixed_schedule',
      directorGroupBoardAssignments: const {
        '0:A': [1, 2],
        '0:B': [3],
      },
      runStages: [
        GroupTournamentRunStage(
          name: 'Gruppen',
          groupPlayType: 'round_robin',
          qualificationPlan: null,
          tieBreakers: defaultGroupTieBreakers,
          groups: [
            TournamentGroup(
              name: 'A',
              playType: 'round_robin',
              players: players.take(2).toList(),
              matches: [aMatch],
            ),
            TournamentGroup(
              name: 'B',
              playType: 'round_robin',
              players: players.skip(2).toList(),
              matches: bMatches,
            ),
          ],
        ),
      ],
    );
    tournament.directorMultiBoardAssignmentBehavior = 'expand';

    controller.initializeFixedSchedule(tournament);
    final firstBlock = controller
        .plan(tournament, 0)
        .planned
        .where((assignment) => assignment.block == 0)
        .toList();

    // Group A owns boards 1 and 2, group B owns board 3. Even with `expand`
    // a group may not spill over onto another group's reserved board: board 2
    // stays idle because group A has no second playable match in this block.
    expect(firstBlock, hasLength(2));
    expect(firstBlock.map((assignment) => assignment.board).toSet(), {1, 3});
    expect(
      firstBlock
          .where((assignment) => assignment.entry.groupKey == '0:A')
          .map((assignment) => assignment.board),
      orderedEquals([1]),
    );
    expect(
      firstBlock
          .where((assignment) => assignment.entry.groupKey == '0:B')
          .map((assignment) => assignment.board),
      orderedEquals([3]),
    );
    expect(
      firstBlock.expand((assignment) => assignment.entry.players).toSet(),
      hasLength(4),
    );
  });
  test(
    'group board preferences use assigned boards and release idle boards',
    () {
      final players = [
        for (var index = 1; index <= 8; index++)
          TournamentPlayer.generated(index),
      ];
      List<GroupMatch> matches(List<TournamentPlayer> group) => [
        for (var home = 0; home < group.length; home++)
          for (var away = home + 1; away < group.length; away++)
            GroupMatch(
              homePlayer: group[home],
              awayPlayer: group[away],
              round: 1,
            ),
      ];
      CreatedTournament tournament(List<GroupMatch> aMatches) =>
          CreatedTournament(
            name: 'Board-Zuordnung',
            players: players,
            stages: [],
            boardCount: 2,
            groupBoardAssignments: const {
              '0:A': [2],
              '0:B': [1],
            },
            runStages: [
              GroupTournamentRunStage(
                name: 'Gruppenphase',
                groupPlayType: 'round_robin',
                qualificationPlan: null,
                tieBreakers: defaultGroupTieBreakers,
                groups: [
                  TournamentGroup(
                    name: 'A',
                    playType: 'round_robin',
                    players: players.take(4).toList(),
                    matches: aMatches,
                  ),
                  TournamentGroup(
                    name: 'B',
                    playType: 'round_robin',
                    players: players.skip(4).toList(),
                    matches: matches(players.skip(4).toList()),
                  ),
                ],
              ),
            ],
          );

      final aMatches = matches(players.take(4).toList());
      final configured = tournament(aMatches);
      final restored = CreatedTournament.fromJson(configured.toJson());
      expect(restored.groupBoardAssignments, {
        '0:A': [2],
        '0:B': [1],
      });
      final assigned = controller
          .plan(configured, 0)
          .planned
          .where((entry) => entry.block == 0)
          .toList();
      expect(
        {
          for (final entry in assigned)
            entry.entry.groupKey!.endsWith(':A')
                ? entry.board == 2
                : entry.board == 1,
        },
        {true},
      );
      expect(assigned.map((entry) => entry.entry.groupKey).toSet(), {
        '0:A',
        '0:B',
      });
      expect(
        controller.suggestForPlayer(configured, 0, players.first)?.board,
        2,
      );

      for (final match in aMatches) {
        match
          ..homeLegs = 2
          ..awayLegs = 0;
      }
      final catchUp = controller.plan(tournament(aMatches), 0).planned;
      expect(
        catchUp.any(
          (entry) => entry.entry.groupKey == '0:B' && entry.board == 2,
        ),
        isTrue,
      );
    },
  );
  test('queue prefers a two-block rest before reusing a recent player', () {
    final players = [
      TournamentPlayer.generated(101),
      TournamentPlayer.generated(102),
      TournamentPlayer.generated(103),
      TournamentPlayer.generated(104),
    ];
    final recentlyPlayed = GroupMatch(
      homePlayer: players[0],
      awayPlayer: players[1],
      round: 1,
      homeLegs: 2,
      awayLegs: 1,
    );
    final reuseRecentPlayer = GroupMatch(
      homePlayer: players[0],
      awayPlayer: players[2],
      round: 2,
    );
    final playRestedPair = GroupMatch(
      homePlayer: players[2],
      awayPlayer: players[3],
      round: 2,
    );
    final pastEntry = PlayEntry(recentlyPlayed, 0, 'Gruppen');
    final reuseEntry = PlayEntry(reuseRecentPlayer, 0, 'Gruppen');
    final restedEntry = PlayEntry(playRestedPair, 0, 'Gruppen');

    final schedule = const BoardSchedulingEngine().schedule(
      all: [pastEntry, reuseEntry, restedEntry],
      ready: [reuseEntry, restedEntry],
      finished: [pastEntry],
      boardCount: 1,
    );

    expect(BoardSchedulingEngine.preferredPlayerRestBlocks, 2);
    expect(schedule.first.entry, same(restedEntry));
  });
  test(
    'starting a later match replans and prevents concurrent player/board use',
    () {
      final tournament = fixture();
      final original = controller.plan(tournament, 0);
      final pulled = original.planned.last.entry.match;
      expect(controller.start(tournament, 0, pulled, 1), isTrue);
      final updated = controller.plan(tournament, 0);
      expect(updated.running.single.match, same(pulled));
      final busy = updated.running.single.players;
      for (final next in updated.planned.where((e) => e.block == 0)) {
        expect(next.board, 2);
        expect(next.entry.players.intersection(busy), isEmpty);
      }
      expect(
        controller.start(tournament, 0, updated.planned.first.entry.match, 1),
        isFalse,
      );
      pulled.homeLegs = 2;
      pulled.awayLegs = 0;
      controller.resultRecorded(pulled);
      final after = controller.plan(tournament, 0);
      expect(after.running, isEmpty);
      expect(after.finished.single.match, same(pulled));
      expect(after.planned.length, 14);
      expect(after.planned.first.entry.players.intersection(busy), isEmpty);
    },
  );
  test(
    'future stages and unresolved pairings wait; metadata survives reload',
    () {
      final tournament = fixture();
      tournament.runStages.add(
        KnockoutTournamentRunStage(
          name: 'Finale',
          rounds: [
            [GroupMatch(round: 1)],
          ],
        ),
      );
      final match = controller.plan(tournament, 0).planned.first.entry.match;
      controller.start(tournament, 0, match, 2);
      final restored = CreatedTournament.fromJson(tournament.toJson());
      expect(restored.boardCount, 2);
      final schedule = controller.plan(restored, 0);
      expect(schedule.running.single.match.boardNumber, 2);
      expect(schedule.running.single.match.startedAt, isNotNull);
      expect(schedule.waiting.length, 1);
      final legacy = tournament.toJson()..remove('boardCount');
      expect(CreatedTournament.fromJson(legacy).boardCount, 1);
    },
  );
  test('resetting a running match frees its board without adding a result', () {
    final tournament = fixture();
    final match = controller.plan(tournament, 0).planned.first.entry.match;
    expect(controller.start(tournament, 0, match, 1), isTrue);
    match.homeLegs = 2;

    expect(controller.resetRunningMatch(tournament, 0, match), isTrue);
    expect(match.boardNumber, isNull);
    expect(match.startedAt, isNull);
    expect(match.startedPlayers, isNull);
    expect(match.finishedAt, isNull);
    expect(match.homeLegs, isNull);
    expect(match.hasResult, isFalse);
    expect(controller.plan(tournament, 0).running, isEmpty);
    expect(
      controller
          .plan(tournament, 0)
          .planned
          .any((assignment) => assignment.entry.match == match),
      isTrue,
    );
  });
  test('removing a result releases stale scheduling metadata', () {
    final match = GroupMatch(
      round: 1,
      startedAt: DateTime.now(),
      finishedAt: DateTime.now(),
      boardNumber: 1,
    );
    controller.resultRecorded(match);
    expect(match.startedAt, isNull);
    expect(match.finishedAt, isNull);
    expect(match.boardNumber, isNull);
  });
  test('early manually entered result replans and survives reopening', () {
    final tournament = fixture();
    final pulled = controller.plan(tournament, 0).planned.last.entry;
    pulled.match.homeLegs = 2;
    pulled.match.awayLegs = 1;
    controller.resultRecorded(pulled.match);
    final restored = CreatedTournament.fromJson(tournament.toJson());
    final schedule = controller.plan(restored, 0);
    expect(schedule.finished.length, 1);
    expect(schedule.planned.length, 14);
    expect(
      schedule.planned.first.entry.players.intersection(pulled.players),
      isEmpty,
    );
    final finished = schedule.finished.single.match;
    finished.homeLegs = null;
    finished.awayLegs = null;
    controller.resultRecorded(finished);
    expect(controller.plan(restored, 0).planned.length, 15);
    expect(controller.plan(restored, 0).finished, isEmpty);
  });

  test('assigned fixed schedule keeps other boards stable after a result', () {
    final players = [
      for (var i = 1; i <= 7; i++) TournamentPlayer.generated(i),
    ];
    final tournament =
        CreatedTournament(
            name: 'Test',
            players: players,
            stages: [],
            boardCount: 4,
            runStages: [
              GroupTournamentRunStage(
                name: 'Gruppen',
                groupPlayType: 'round_robin',
                qualificationPlan: null,
                tieBreakers: defaultGroupTieBreakers,
                groups: [
                  TournamentGroup(
                    name: 'A',
                    playType: 'round_robin',
                    players: players,
                    matches: [
                      for (var a = 0; a < players.length; a++)
                        for (var b = a + 1; b < players.length; b++)
                          GroupMatch(
                            homePlayer: players[a],
                            awayPlayer: players[b],
                            round: 1,
                          ),
                    ],
                  ),
                ],
              ),
            ],
          )
          ..directorModeEnabled = true
          ..directorSchedulingStrategy = 'group'
          ..directorPlayOrderMode = 'fixed_schedule'
          ..directorMultiBoardAssignmentBehavior = 'assigned'
          ..directorGroupBoardAssignments['0:A'] = [1, 2, 3, 4];
    controller.initializeFixedSchedule(tournament);

    List<GroupMatch> queueFor(int board) =>
        TournamentDirectorSnapshot(tournament, 0)
            .suggestionsForBoard(board)
            .map((assignment) => assignment.entry.match)
            .toList();

    final before = {
      for (final board in [1, 2, 3, 4]) board: queueFor(board),
    };
    expect(before[4]!.length, 3);

    final played = before[4]!.first;
    played.homeLegs = 1;
    played.awayLegs = 0;
    controller.resultRecorded(played);

    final after = {
      for (final board in [1, 2, 3, 4]) board: queueFor(board),
    };
    for (final board in [1, 2, 3]) {
      expect(after[board]!, orderedEquals(before[board]!));
    }
    expect(after[4]![0], same(before[4]![1]));
    expect(after[4]![1], same(before[4]![2]));
    expect(before[4]!.contains(after[4]![2]), isFalse);
    expect(queueFor(4).first, same(after[4]!.first));
  });

  test('doubles stay hidden in previews until every single is finished', () {
    final players = [
      for (var i = 1; i <= 4; i++) TournamentPlayer.generated(i),
    ];
    final doubles = TournamentPlayer.team(players.skip(2));
    final singles = [
      GroupMatch(homePlayer: players[0], awayPlayer: players[1], round: 1),
      GroupMatch(homePlayer: players[0], awayPlayer: players[2], round: 1),
    ];
    final teamMatch = GroupMatch(
      homePlayer: doubles,
      awayPlayer: players[0],
      round: 1,
    );
    final tournament = CreatedTournament(
      name: 'Doppel-Vorschau',
      players: players,
      stages: [],
      runStages: [
        GroupTournamentRunStage(
          name: 'Gruppen',
          groupPlayType: 'round_robin',
          qualificationPlan: null,
          tieBreakers: defaultGroupTieBreakers,
          groups: [
            TournamentGroup(
              name: 'A',
              playType: 'round_robin',
              players: players,
              matches: [...singles, teamMatch],
            ),
          ],
        ),
      ],
    )..directorPlayOrderMode = 'fixed_schedule';
    controller.initializeFixedSchedule(tournament);

    final before = TournamentDirectorSnapshot(tournament, 0);
    expect(before.isPreviewableMatch(teamMatch), isFalse);
    expect(
      before
          .suggestionsForBoard(1)
          .any((assignment) => identical(assignment.entry.match, teamMatch)),
      isFalse,
    );
    expect(
      before.ready.any((entry) => identical(entry.match, teamMatch)),
      isFalse,
    );

    for (final match in singles) {
      match.homeLegs = 1;
      match.awayLegs = 0;
      controller.resultRecorded(match);
    }
    final after = TournamentDirectorSnapshot(tournament, 0);
    expect(after.isPreviewableMatch(teamMatch), isTrue);
    expect(
      after.visibleRecommendations().map(
        (assignment) => assignment.entry.match,
      ),
      contains(teamMatch),
    );
  });
}
