import 'package:flutter_test/flutter_test.dart';
import 'package:dart_tournament_manager/features/league/domain/league_match.dart';
import 'package:dart_tournament_manager/features/tournaments/application/order_of_play/global_order_of_play_service.dart';
import 'package:dart_tournament_manager/features/tournaments/application/order_of_play/order_of_play_controller.dart';
import 'package:dart_tournament_manager/features/tournaments/application/tournament_director_snapshot.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/engines/global_waitlist_engine.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';

CreatedTournament oneStageFixture({int boards = 3}) {
  final players = [for (var i = 1; i <= 12; i++) TournamentPlayer.generated(i)];
  TournamentGroup group(String name, List<TournamentPlayer> members) =>
      TournamentGroup(
        name: name,
        playType: 'round_robin',
        players: members,
        matches: [
          for (var a = 0; a < members.length; a++)
            for (var b = a + 1; b < members.length; b++)
              GroupMatch(
                homePlayer: members[a],
                awayPlayer: members[b],
                round: 1,
              ),
        ],
      );
  return CreatedTournament(
    id: 'director-global-one-stage',
    name: 'Test',
    players: players,
    stages: const [],
    boardCount: boards,
    runStages: [
      GroupTournamentRunStage(
        name: 'Gruppenphase',
        groupPlayType: 'round_robin',
        qualificationPlan: null,
        tieBreakers: defaultGroupTieBreakers,
        groups: [
          group('A', players.sublist(0, 4)),
          group('B', players.sublist(4, 8)),
          group('C', players.sublist(8, 12)),
        ],
      ),
    ],
  );
}

CreatedTournament twoGroupFixture({int boards = 3, LeagueMatch? leagueMatch}) {
  final players = [for (var i = 1; i <= 8; i++) TournamentPlayer.generated(i)];
  GroupTournamentRunStage stage(String name, List<TournamentPlayer> members) =>
      GroupTournamentRunStage(
        name: name,
        groupPlayType: 'round_robin',
        qualificationPlan: null,
        tieBreakers: defaultGroupTieBreakers,
        groups: [
          TournamentGroup(
            name: name,
            playType: 'round_robin',
            players: members,
            matches: [
              for (var a = 0; a < members.length; a++)
                for (var b = a + 1; b < members.length; b++)
                  GroupMatch(
                    homePlayer: members[a],
                    awayPlayer: members[b],
                    round: 1,
                  ),
            ],
          ),
        ],
      );
  return CreatedTournament(
    id: 'director-global-schedule-${boards.toString()}-${leagueMatch != null}',
    name: 'Test',
    players: players,
    stages: const [],
    boardCount: boards,
    leagueMatch: leagueMatch,
    runStages: [
      stage('A', players.sublist(0, 4)),
      stage('B', players.sublist(4, 8)),
    ],
  );
}

void _initializeWaitlist(CreatedTournament t, int stage) {
  final snapshot = TournamentDirectorSnapshot(t, stage);
  const OrderOfPlayController().initializeGlobalWaitlist(
    t,
    stage,
    allEntries: snapshot.entries,
    schedule: snapshot.schedule,
    isPreviewable: snapshot.isPreviewableMatch,
  );
}

void main() {
  const controller = OrderOfPlayController();

  setUp(() => GlobalOrderOfPlayService.instance.invalidateAll());

  test('fixed + global shows a flat, collision-free fixed list', () {
    final t = twoGroupFixture(boards: 3)
      ..directorModeEnabled = true
      ..directorSchedulingStrategy = 'global'
      ..directorPlayOrderMode = 'fixed_schedule';
    controller.initializeFixedSchedule(t);

    final snapshot = TournamentDirectorSnapshot(t, 0);
    final overview = snapshot.scheduleOverview;
    expect(overview.presentation, DirectorSchedulePresentation.globalFlat);
    expect(overview.showBoardLabels, isFalse);
    expect(overview.note, isNotNull);
    expect(overview.suggestions, isNotEmpty);
    expect(overview.groups, isEmpty);

    final playerIds = overview.suggestions
        .expand((assignment) => assignment.entry.players)
        .toList();
    expect(playerIds.toSet(), hasLength(playerIds.length));
    for (final assignment in overview.suggestions) {
      // A flat global plan offers every collision-free match on every free
      // board; the simulator board is not a reservation.
      expect(
        snapshot.suggestionsForBoard(assignment.board),
        hasLength(overview.suggestions.length),
      );
    }
  });

  test('fixed + group keeps the complete group schedule with board labels', () {
    final t = twoGroupFixture(boards: 2)
      ..directorModeEnabled = true
      ..directorSchedulingStrategy = 'group'
      ..directorPlayOrderMode = 'fixed_schedule'
      ..directorGroupBoardAssignments['0:A'] = [1]
      ..directorGroupBoardAssignments['1:B'] = [2];
    controller.initializeFixedSchedule(t);

    final overview = TournamentDirectorSnapshot(t, 0).scheduleOverview;
    expect(overview.presentation, DirectorSchedulePresentation.groupFull);
    expect(overview.showBoardLabels, isTrue);
    expect(overview.groups['0:A'], isNotEmpty);
    expect(overview.suggestions, isEmpty);
  });

  test('legacy dynamic + group is evaluated as the global waitlist', () {
    final t = twoGroupFixture(boards: 3)
      ..directorModeEnabled = true
      ..directorSchedulingStrategy = 'group'
      ..directorPlayOrderMode = 'dynamic';
    expect(const GlobalWaitlistEngine().applies(t), isTrue);

    _initializeWaitlist(t, 0);
    final waitlist = TournamentDirectorSnapshot(t, 0).globalWaitlist;
    // The preview fills its configured count with sequential follow-ups even
    // when every remaining player is already represented earlier in the list.
    expect(waitlist.fixed, hasLength(waitlist.fixedCount));
    expect(waitlist.fixed.map((entry) => entry.match).toSet(), hasLength(4));
  });

  test(
    'dynamic + global keeps one shared fixed preview and refills after start',
    () {
      final t = oneStageFixture(boards: 3)
        ..directorModeEnabled = true
        ..directorSchedulingStrategy = 'global'
        ..directorPlayOrderMode = 'dynamic';
      _initializeWaitlist(t, 0);
      final before = TournamentDirectorSnapshot(t, 0);
      final overview = before.scheduleOverview;
      expect(
        overview.presentation,
        DirectorSchedulePresentation.globalWaitlist,
      );
      expect(overview.showBoardLabels, isFalse);
      expect(overview.note, contains('nächste freie Board'));
      expect(before.globalWaitlist.fixed, hasLength(4));

      final fixedMatches = before.globalWaitlist.fixed
          .map((entry) => entry.match)
          .toList();
      final generation = GlobalOrderOfPlayService.instance.generation(t, 0);
      final first = fixedMatches.first;
      expect(controller.start(t, 0, first, 1), isTrue);

      // A start moves the remaining fixed matches up and refills the preview
      // from the optimised area. No board is assigned in advance.
      final afterStart = TournamentDirectorSnapshot(t, 0);
      expect(afterStart.globalWaitlist.fixed, hasLength(4));
      expect(afterStart.globalWaitlist.fixed.first.match, isNot(same(first)));
      expect(
        afterStart.globalWaitlist.fixed.map((entry) => entry.match),
        isNot(contains(first)),
      );
      expect(GlobalOrderOfPlayService.instance.generation(t, 0), generation);

      first
        ..homeLegs = 1
        ..awayLegs = 0;
      controller.resultRecorded(first);
      expect(
        GlobalOrderOfPlayService.instance.generation(t, 0),
        greaterThan(generation),
      );
      expect(
        GlobalOrderOfPlayService.instance.remainingQueue(t, 0),
        isNot(contains(first)),
      );
      expect(
        afterStart.globalWaitlist.fixed
            .expand((entry) => entry.players)
            .toSet()
            .length,
        afterStart.globalWaitlist.fixed.expand((entry) => entry.players).length,
      );
    },
  );

  test(
    'fixed + global suggests matches on every free board while one runs',
    () {
      final t = oneStageFixture(boards: 4)
        ..directorModeEnabled = true
        ..directorSchedulingStrategy = 'global'
        ..directorPlayOrderMode = 'fixed_schedule';
      controller.initializeFixedSchedule(t);
      final runningMatch = controller.plan(t, 0).planned.first.entry.match;
      expect(controller.start(t, 0, runningMatch, 1), isTrue);

      final snapshot = TournamentDirectorSnapshot(t, 0);
      expect(snapshot.flatGlobalFixedSuggestions(), isNotEmpty);
      expect(snapshot.suggestionsForBoard(1), isEmpty);
      for (final board in [2, 3, 4]) {
        final suggestions = snapshot.suggestionsForBoard(board);
        expect(suggestions, isNotEmpty);
        expect(
          suggestions.every((assignment) => assignment.board == board),
          isTrue,
        );
        expect(
          suggestions
              .expand((assignment) => assignment.entry.players)
              .toSet()
              .length,
          suggestions.expand((assignment) => assignment.entry.players).length,
        );
        expect(
          suggestions.map((assignment) => assignment.entry.match),
          isNot(contains(runningMatch)),
        );
      }
    },
  );

  test(
    'fixed group schedule replaces three blocked suggestions with a playable fallback',
    () {
      final players = [
        for (var index = 1; index <= 8; index++)
          TournamentPlayer.generated(index),
      ];
      List<GroupMatch> roundRobin(List<TournamentPlayer> members) => [
        for (var home = 0; home < members.length; home++)
          for (var away = home + 1; away < members.length; away++)
            GroupMatch(
              homePlayer: members[home],
              awayPlayer: members[away],
              round: 1,
            ),
      ];
      final activeGroup = TournamentGroup(
        name: 'A',
        playType: 'round_robin',
        players: players.sublist(0, 5),
        matches: roundRobin(players.sublist(0, 5)),
      );
      final runningMatch = activeGroup.matches[3]
        ..boardNumber = 2
        ..startedAt = DateTime(2026);
      final tournament = CreatedTournament(
        id: 'fixed-group-playability-fallback',
        name: 'Fallback',
        players: players,
        stages: const [],
        boardCount: 2,
        directorModeEnabled: true,
        directorSchedulingStrategy: 'group',
        directorPlayOrderMode: 'fixed_schedule',
        runStages: [
          GroupTournamentRunStage(
            name: 'Gruppenphase',
            groupPlayType: 'round_robin',
            groups: [activeGroup],
            qualificationPlan: null,
            tieBreakers: defaultGroupTieBreakers,
          ),
        ],
      )..directorGroupBoardAssignments['0:A'] = [1];
      runningMatch.startedPlayers = controller
          .entries(tournament)
          .singleWhere((entry) => identical(entry.match, runningMatch))
          .playerSignature;
      controller.initializeFixedSchedule(tournament);

      final snapshot = TournamentDirectorSnapshot(tournament, 0);
      final scheduleEntries = snapshot.upcomingForBoard(1);
      expect(scheduleEntries, hasLength(greaterThanOrEqualTo(3)));
      expect(
        scheduleEntries
            .take(3)
            .every(
              (assignment) =>
                  assignment.entry.match.homePlayer == players[0] ||
                  assignment.entry.match.awayPlayer == players[0],
            ),
        isTrue,
      );
      expect(
        snapshot.schedule.blockingRunning.single.match,
        same(runningMatch),
      );

      final suggestions = snapshot.suggestionsForBoard(1);
      expect(suggestions, hasLength(3));
      for (var index = 0; index < 2; index++) {
        expect(
          suggestions[index].entry.match,
          same(scheduleEntries[index].entry.match),
        );
      }
      expect(suggestions.last.isPlayabilityFallback, isTrue);
      expect(snapshot.canStart(suggestions.last.entry), isTrue);
    },
  );

  test(
    'fixed + global start suggestion follows the flat list on a stale board',
    () {
      final t = twoGroupFixture(boards: 6)
        ..directorModeEnabled = true
        ..directorSchedulingStrategy = 'global'
        ..directorPlayOrderMode = 'fixed_schedule';
      controller.initializeFixedSchedule(t);
      final runningMatch = controller.plan(t, 0).planned.first.entry.match;
      expect(controller.start(t, 0, runningMatch, 1), isTrue);

      final snapshot = TournamentDirectorSnapshot(t, 0);
      final busyPlayers = snapshot.schedule.blockingRunning
          .expand((entry) => entry.players)
          .toSet();
      final staleBoard = snapshot.freeBoards.firstWhere(
        (board) => snapshot.schedule.planned
            .where((assignment) => assignment.board == board)
            .every(
              (assignment) =>
                  assignment.entry.players.any(busyPlayers.contains),
            ),
        orElse: () => throw StateError('Kein veraltetes Board gefunden'),
      );
      final displayed = snapshot.suggestionsForBoard(staleBoard).first;

      // The simulated board in schedule.planned is stale after a start, but
      // the flat recommendation and the concrete start target must agree.
      expect(displayed.entry.players.any(busyPlayers.contains), isFalse);
      final suggestion = controller.suggestForBoard(t, 0, staleBoard);
      expect(suggestion, isNotNull);
      expect(suggestion!.entry.match, displayed.entry.match);
      expect(suggestion.board, staleBoard);
      expect(
        snapshot.selectableForBoard(staleBoard).map((item) => item.entry.match),
        contains(displayed.entry.match),
      );
    },
  );

  test('fewest-match hint lists comma-separated player names', () {
    final t = twoGroupFixture(boards: 2)
      ..directorModeEnabled = true
      ..directorSchedulingStrategy = 'group'
      ..directorPlayOrderMode = 'dynamic';
    final entry = TournamentDirectorSnapshot(t, 0).schedule.planned.first.entry;
    expect(
      TournamentDirectorSnapshot(t, 0).fewestMatchesPlayerNames(entry),
      isEmpty,
    );
    t.tournamentSettings = t.tournamentSettings.copyWith(
      playerMatchDeficitThreshold: 1,
    );
    final snapshot = TournamentDirectorSnapshot(t, 0);
    final names = snapshot.fewestMatchesPlayerNames(entry);
    expect(names, isNotEmpty);
    expect(snapshot.fewestMatchesLabel(entry), names.join(', '));
  });

  test('league tournaments keep the unchanged schedule presentation', () {
    final league = LeagueMatch.rhl(
      homeTeam: 'Heim',
      awayTeam: 'Gast',
      homePlayers: ['A', 'B', 'C', 'D'],
      awayPlayers: ['E', 'F', 'G', 'H'],
    );
    final t = twoGroupFixture(boards: 3, leagueMatch: league)
      ..directorModeEnabled = true
      ..directorSchedulingStrategy = 'global'
      ..directorPlayOrderMode = 'fixed_schedule';
    controller.initializeFixedSchedule(t);

    final snapshot = TournamentDirectorSnapshot(t, 0);
    expect(snapshot.isNormalRanking, isFalse);
    expect(
      snapshot.scheduleOverview.presentation,
      DirectorSchedulePresentation.unchanged,
    );
    expect(snapshot.hideScheduleBoardLabels, isFalse);
    expect(snapshot.globalBoardSuggestions(), isEmpty);
    expect(snapshot.flatGlobalFixedSuggestions(), isEmpty);
  });
}
