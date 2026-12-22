import 'package:flutter_test/flutter_test.dart';
import 'package:dart_tournament_manager/features/tournaments/application/tournament_timing.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_planning_parameters.dart';
import 'package:dart_tournament_manager/features/league/domain/league_match.dart';

void main() {
  final start = DateTime.utc(2026, 10, 3, 12);
  final a = TournamentPlayer.generated(1), b = TournamentPlayer.generated(2);
  test('historical match durations require five samples and use median', () {
    final tournaments = <CreatedTournament>[];
    for (var index = 0; index < 5; index++) {
      final match = GroupMatch(
        homePlayer: TournamentPlayer.generated(index * 2 + 1),
        awayPlayer: TournamentPlayer.generated(index * 2 + 2),
        round: 1,
        homeLegs: 2,
        awayLegs: 0,
        startedAt: start,
        finishedAt: start.add(Duration(minutes: 8 + index)),
      );
      tournaments.add(
        CreatedTournament(
          name: 'Historic $index',
          players: [match.homePlayer!, match.awayPlayer!],
          stages: const [
            TournamentStage(
              name: 'Finale',
              type: 'single_knockout',
              knockoutParticipantCount: 2,
              gameFormat: TournamentGameFormat(x01Score: 501, bestOfLegs: 3),
            ),
          ],
          runStages: [
            KnockoutTournamentRunStage(
              name: 'Finale',
              rounds: [
                [match],
              ],
            ),
          ],
        ),
      );
    }
    final result = TournamentTiming.historicalMatchMinutesByFormat(tournaments);
    const format = TournamentGameFormat(x01Score: 501, bestOfLegs: 3);
    expect(result[TournamentTiming.formatDurationKey(format)], 10);
  });
  CreatedTournament fixture() => CreatedTournament(
    name: 'Test',
    players: [a, b],
    boardCount: 1,
    stages: const [
      TournamentStage(
        name: 'Finale',
        type: 'single_knockout',
        knockoutParticipantCount: 2,
        knockoutBracketSize: 2,
      ),
    ],
    runStages: [
      KnockoutTournamentRunStage(
        name: 'Finale',
        rounds: [
          [GroupMatch(homePlayer: a, awayPlayer: b, round: 1)],
        ],
      ),
    ],
  );
  test('first match records persistent start and freezes original plan', () {
    final t = fixture();
    final match = TournamentTiming.matches(t).single;
    match.startedAt = start;
    TournamentTiming.capture(t, const TournamentPlanningParameters());
    expect(t.startedAt, start);
    final minutes = t.plannedMinutes;
    t.boardCount = 4;
    TournamentTiming.capture(t, const TournamentPlanningParameters());
    final copy = CreatedTournament.fromJson(t.toJson());
    expect(copy.startedAt, start);
    expect(copy.plannedMinutes, minutes);
    expect(copy.plannedMatches, 1);
    expect(copy.plannedMatchEndSeconds, t.plannedMatchEndSeconds);
    expect(copy.plannedMatchEndSeconds, isNotEmpty);
    expect(
      TournamentTiming.snapshot(
        copy,
        start.add(const Duration(minutes: 10)),
      ).elapsed.inMinutes,
      10,
    );
  });
  test('completed clock freezes; clearing results excludes old durations', () {
    final t = fixture();
    final m = TournamentTiming.matches(t).single;
    m.startedAt = start;
    m.finishedAt = start.add(const Duration(minutes: 12));
    m.homeLegs = 2;
    m.awayLegs = 0;
    t.completedStageIndexes.add(0);
    TournamentTiming.capture(t, const TournamentPlanningParameters());
    final stats = TournamentTiming.snapshot(
      t,
      start.add(const Duration(days: 1)),
    );
    expect(stats.elapsed.inMinutes, 12);
    expect(stats.averageSeconds, 720);
    m.homeLegs = null;
    m.awayLegs = null;
    TournamentTiming.capture(t, const TournamentPlanningParameters());
    expect(t.finishedAt, isNull);
    expect(TournamentTiming.snapshot(t, start).matchSeconds, isEmpty);
  });
  test('old results without start do not invent match durations', () {
    final t = fixture();
    final m = TournamentTiming.matches(t).single;
    m.homeLegs = 2;
    m.awayLegs = 0;
    m.finishedAt = start;
    TournamentTiming.capture(t, const TournamentPlanningParameters());
    expect(t.startedAt, isNull);
    expect(TournamentTiming.snapshot(t, start).unmeasured, 1);
    expect(TournamentTiming.snapshot(t, start).averageSeconds, isNull);
  });
  test(
    'activity summary totals board time and averages same-board idle gaps',
    () {
      final c = TournamentPlayer.generated(3),
          d = TournamentPlayer.generated(4);
      final matches = [
        GroupMatch(
          homePlayer: a,
          awayPlayer: b,
          round: 1,
          homeLegs: 2,
          awayLegs: 0,
          boardNumber: 1,
          startedAt: start,
          finishedAt: start.add(const Duration(minutes: 8)),
        ),
        GroupMatch(
          homePlayer: c,
          awayPlayer: d,
          round: 1,
          homeLegs: 2,
          awayLegs: 1,
          boardNumber: 2,
          startedAt: start,
          finishedAt: start.add(const Duration(minutes: 10)),
        ),
        GroupMatch(
          homePlayer: a,
          awayPlayer: c,
          round: 2,
          homeLegs: 2,
          awayLegs: 0,
          boardNumber: 1,
          startedAt: start.add(const Duration(minutes: 13)),
          finishedAt: start.add(const Duration(minutes: 20)),
        ),
      ];
      final tournament = CreatedTournament(
        name: 'Board usage',
        players: [a, b, c, d],
        boardCount: 2,
        stages: const [
          TournamentStage(
            name: 'Groups',
            type: 'groups',
            gameFormat: TournamentGameFormat(bestOfLegs: 3),
          ),
        ],
        runStages: [
          KnockoutTournamentRunStage(name: 'Groups', rounds: [matches]),
        ],
      );

      final summary = TournamentTiming.activitySummary(tournament)!;

      expect(summary.activeBoardTime, const Duration(minutes: 25));
      expect(summary.measuredMatches, 3);
      expect(summary.boardTransitions, 1);
      expect(summary.averageBoardIdle, const Duration(minutes: 5));
      expect(summary.formatObservations.single.legs, 7);
      expect(summary.formatObservations.single.matches, 3);
      expect(
        summary.formatObservations.single.minutesPerLeg,
        closeTo(25 / 7, 0.001),
      );
    },
  );
  test(
    'first result backdates the clock by match time without initial board wait',
    () {
      final t = fixture();
      final match = TournamentTiming.matches(t).single
        ..homeLegs = 2
        ..awayLegs = 0
        ..finishedAt = start.add(const Duration(hours: 1));
      final parameters = TournamentPlanningParameters.fromValues({
        PlanningParameter.minutes501DoubleOut: 5,
        PlanningParameter.boardIdleMinutes: 4,
      });

      expect(TournamentTiming.startFromFirstResult(t, parameters), isTrue);
      expect(
        t.startedAt,
        match.finishedAt!.subtract(const Duration(minutes: 12, seconds: 30)),
      );
    },
  );
  test('manual start is not overwritten by first result backdating', () {
    final t = fixture()..startedAt = start;
    TournamentTiming.matches(t).single
      ..homeLegs = 2
      ..awayLegs = 0
      ..finishedAt = start.add(const Duration(hours: 1));

    expect(
      TournamentTiming.startFromFirstResult(
        t,
        const TournamentPlanningParameters(),
      ),
      isFalse,
    );
    expect(t.startedAt, start);
  });
  test('league timing includes waits between occupied board slots', () {
    final league = LeagueMatch.adjusted(
      homeTeam: 'Heim',
      awayTeam: 'Gast',
      homePlayers: const ['H1', 'H2'],
      awayPlayers: const ['G1', 'G2'],
      singlesPerPlayer: 2,
      doublesCount: 0,
      gameFormat: const TournamentGameFormat(bestOfLegs: 3),
    );
    final tournament = CreatedTournament(
      name: 'Liga',
      players: [
        TournamentPlayer.generated(1).copyWith(name: 'H1'),
        TournamentPlayer.generated(2).copyWith(name: 'H2'),
        TournamentPlayer.generated(3).copyWith(name: 'G1'),
        TournamentPlayer.generated(4).copyWith(name: 'G2'),
      ],
      stages: const [],
      runStages: const [],
      leagueMatch: league,
      boardCount: 1,
      startedAt: start,
    );
    final parameters = TournamentPlanningParameters.fromValues({
      PlanningParameter.minutes501DoubleOut: 10,
      PlanningParameter.boardIdleMinutes: 4,
    });

    TournamentTiming.capture(tournament, parameters);

    expect(tournament.plannedMinutes, 112);
    expect(tournament.plannedMatchEndSeconds, [1500, 3240, 4980, 6720]);
  });
  test('completed league is marked finished by the normal save path', () async {
    final league = LeagueMatch.adjusted(
      homeTeam: 'Heim',
      awayTeam: 'Gast',
      homePlayers: const ['H1', 'H2'],
      awayPlayers: const ['G1', 'G2'],
      singlesPerPlayer: 1,
      doublesCount: 0,
      gameFormat: const TournamentGameFormat(bestOfLegs: 3),
    );
    final tournament = CreatedTournament(
      name: 'Liga',
      players: [
        TournamentPlayer.generated(1).copyWith(name: 'H1'),
        TournamentPlayer.generated(2).copyWith(name: 'H2'),
        TournamentPlayer.generated(3).copyWith(name: 'G1'),
        TournamentPlayer.generated(4).copyWith(name: 'G2'),
      ],
      stages: const [],
      runStages: const [],
      leagueMatch: league,
      boardCount: 1,
      startedAt: start,
    );
    league.games[0].score(2, 0, format: league.gameFormat);
    league.games[1].score(0, 2, format: league.gameFormat);

    await TournamentTiming.prepare(
      tournament,
      parameters: const TournamentPlanningParameters(),
    );

    expect(tournament.finishedAt, isNotNull);

    league.games[1].score(null, null);
    TournamentTiming.capture(tournament, const TournamentPlanningParameters());

    expect(tournament.finishedAt, isNull);
  });
  test(
    'reset clock uses the selected tournament date without clearing matches',
    () {
      final t = fixture()
        ..startedAt = start
        ..pausedAt = start.add(const Duration(minutes: 8))
        ..totalPausedSeconds = 120
        ..plannedMinutes = 75;
      final match = TournamentTiming.matches(t).single
        ..startedAt = start
        ..finishedAt = start.add(const Duration(minutes: 12))
        ..homeLegs = 2
        ..awayLegs = 0;
      final resetAt = start.add(const Duration(hours: 2));

      TournamentTiming.resetClock(t, resetAt);

      expect(t.startedAt, resetAt);
      expect(t.tournamentDate, isNull);
      expect(t.finishedAt, isNull);
      expect(t.pausedAt, isNull);
      expect(t.totalPausedSeconds, 0);
      expect(t.plannedMinutes, 75);
      expect(match.hasResult, isTrue);
      expect(match.startedAt, start);
      expect(match.finishedAt, start.add(const Duration(minutes: 12)));
      expect(
        TournamentTiming.snapshot(
          t,
          resetAt.add(const Duration(hours: 1)),
        ).elapsed,
        const Duration(hours: 1),
      );
    },
  );
  test('reset clock honors a past tournament date', () {
    final t = fixture()..tournamentDate = DateTime(2026, 5, 1);
    final resetAt = DateTime(2026, 10, 3, 12);
    TournamentTiming.resetClock(t, resetAt);

    expect(t.startedAt, resetAt);
    expect(t.tournamentDate, DateTime(2026, 5, 1));
    expect(TournamentTiming.snapshot(t, resetAt).elapsed, Duration.zero);
  });
  test('reset clock uses today when no tournament date was selected', () {
    final t = fixture();
    final resetAt = DateTime(2026, 10, 3, 12);

    TournamentTiming.resetClock(t, resetAt);

    expect(t.startedAt, resetAt);
    expect(t.tournamentDate, isNull);
  });
  test('shifting match dates preserves local times and match durations', () {
    final t = fixture();
    final match = TournamentTiming.matches(t).single
      ..startedAt = DateTime(2026, 10, 3, 12, 15)
      ..finishedAt = DateTime(2026, 10, 3, 12, 55)
      ..homeLegs = 2
      ..awayLegs = 1;
    final startTime = match.startedAt!;
    final finishTime = match.finishedAt!;

    expect(TournamentTiming.shiftMatchDates(t, DateTime(2026, 9, 10)), 1);

    expect(match.startedAt!.year, 2026);
    expect(match.startedAt!.month, 9);
    expect(match.startedAt!.day, 10);
    expect(match.startedAt!.hour, startTime.hour);
    expect(match.startedAt!.minute, startTime.minute);
    expect(match.finishedAt!.year, 2026);
    expect(match.finishedAt!.month, 9);
    expect(match.finishedAt!.day, 10);
    expect(match.finishedAt!.hour, finishTime.hour);
    expect(match.finishedAt!.minute, finishTime.minute);
    expect(
      match.finishedAt!.difference(match.startedAt!),
      finishTime.difference(startTime),
    );
    expect(TournamentTiming.shiftMatchDates(t, DateTime(2026, 9, 10)), 0);
  });
  test(
    'starting a match without a result does not start the tournament clock',
    () async {
      final t = fixture();
      TournamentTiming.matches(t).single.startedAt = start;

      await TournamentTiming.prepare(t);

      expect(t.startedAt, isNull);
    },
  );
  test('expected progress follows concurrent blocks and survives saving', () {
    final t = fixture()
      ..startedAt = start
      ..plannedMinimumMinutes = 30
      ..plannedMinutes = 75
      ..plannedMatches = 6
      ..plannedMatchEndSeconds = [1500, 1500, 3000, 3000, 4500, 4500];
    final copy = CreatedTournament.fromJson(t.toJson());
    expect(copy.plannedMinimumMinutes, 30);
    expect(
      TournamentTiming.snapshot(
        copy,
        start.add(const Duration(minutes: 24)),
      ).expectedCompleted,
      0,
    );
    expect(
      TournamentTiming.snapshot(
        copy,
        start.add(const Duration(minutes: 25)),
      ).expectedCompleted,
      2,
    );
    expect(
      TournamentTiming.snapshot(
        copy,
        start.add(const Duration(hours: 3)),
      ).expectedCompleted,
      6,
    );
    expect(
      TournamentTiming.snapshot(
        copy,
        start.add(const Duration(minutes: 25)),
      ).forecast,
      start.add(const Duration(minutes: 75)),
    );
  });
  test('forecast remains fixed at planned duration from the start time', () {
    final t = fixture()
      ..startedAt = start
      ..plannedMinutes = 60
      ..plannedMatches = 6;
    final m = TournamentTiming.matches(t).single;
    m.startedAt = start;
    m.finishedAt = start.add(const Duration(minutes: 10));
    m.homeLegs = 2;
    m.awayLegs = 0;
    expect(
      TournamentTiming.snapshot(
        t,
        start.add(const Duration(minutes: 10)),
      ).forecast,
      start.add(const Duration(hours: 1)),
    );
    expect(
      TournamentTiming.snapshot(
        t,
        start.add(const Duration(minutes: 20)),
      ).forecast,
      start.add(const Duration(hours: 1)),
    );
  });
}
