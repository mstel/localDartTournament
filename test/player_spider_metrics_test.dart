import 'package:dart_tournament_manager/features/statistics/domain/best_performance.dart';
import 'package:dart_tournament_manager/features/statistics/domain/local_statistics.dart';
import 'package:dart_tournament_manager/features/statistics/domain/player_spider_metrics.dart';
import 'package:flutter_test/flutter_test.dart';

LocalPlayerStatistics _statistics(int participations, int bestPerformances) =>
    LocalPlayerStatistics(
      tournaments: participations,
      matches: 0,
      wins: 0,
      losses: 0,
      draws: 0,
      tournamentWins: 0,
      legsWon: 0,
      legsLost: 0,
      legsDrawn: 0,
      setsWon: 0,
      setsLost: 0,
      bestPerformances: [
        for (var index = 0; index < bestPerformances; index++)
          BestPerformance(
            type: BestPerformanceType.score180,
            playerName: 'Player',
          ),
      ],
    );

void main() {
  test('relative best-performance rates use the selected cohort average', () {
    final noBestPerformance = _statistics(1, 0);
    final averagePerformance = _statistics(1, 1);
    final aboveTwoHundredPercent = _statistics(1, 3);
    final cohort = [
      noBestPerformance,
      averagePerformance,
      aboveTwoHundredPercent,
      _statistics(1, 0),
    ];

    expect(
      PlayerSpiderValues.relativeBestPerformanceRate(
        player: noBestPerformance,
        cohort: cohort,
      ),
      0,
    );
    expect(
      PlayerSpiderValues.relativeBestPerformanceRate(
        player: averagePerformance,
        cohort: cohort,
      ),
      100,
    );
    expect(
      PlayerSpiderValues.relativeBestPerformanceRate(
        player: aboveTwoHundredPercent,
        cohort: cohort,
      ),
      300,
    );
  });

  test('low attendance does not depress the observed performance rate', () {
    final lowAttendance = _statistics(1, 3);
    final regularAttendance = _statistics(10, 7);

    expect(
      PlayerSpiderValues.relativeBestPerformanceRate(
        player: lowAttendance,
        cohort: [lowAttendance, regularAttendance],
      ),
      greaterThan(300),
    );
  });

  test('chart uses the 100-percent mean ring and clamps at 200 percent', () {
    expect(PlayerSpiderComparison.normalizeBestPerformanceRate(0), 0);
    expect(PlayerSpiderComparison.normalizeBestPerformanceRate(100), 0.5);
    expect(PlayerSpiderComparison.normalizeBestPerformanceRate(200), 1);
    expect(PlayerSpiderComparison.normalizeBestPerformanceRate(350), 1);

    final comparison = PlayerSpiderComparison.build(
      player: const PlayerSpiderValues(
        scoring: 0,
        average: 0,
        checkoutPercent: 0,
        bestPerformances: 3,
        bestPerformanceRate: 300,
        winRate: 0,
      ),
      cohort: const [
        PlayerSpiderValues(
          scoring: 0,
          average: 0,
          checkoutPercent: 0,
          bestPerformances: 1,
          bestPerformanceRate: 100,
          winRate: 0,
        ),
      ],
    );
    expect(comparison.player.bestPerformances, 3);
    expect(comparison.player.bestPerformanceRate, 300);
    expect(comparison.clubAverage.bestPerformanceRate, 100);
  });
}
