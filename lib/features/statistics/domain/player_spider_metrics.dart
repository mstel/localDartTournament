import 'best_performance.dart';
import 'local_statistics.dart';
import 'player_monthly_performance.dart';

class PlayerSpiderValues {
  const PlayerSpiderValues({
    required this.scoring,
    required this.average,
    required this.checkoutPercent,
    required this.bestPerformances,
    required this.winRate,
    this.bestPerformanceRate = 0,
    this.bestPerformancePerParticipation = 0,
    this.participations = 0,
    this.matches = 0,
  });

  final double scoring;
  final double average;
  final double checkoutPercent;
  final double bestPerformances;
  final double bestPerformanceRate;
  final double bestPerformancePerParticipation;
  final int participations;
  final int matches;
  final double winRate;

  static const labels = [
    'Scoring',
    'Average',
    'Checkout%',
    'Bestleistungen',
    'Siegesrate',
  ];

  List<double> toList() => [
    scoring,
    average,
    checkoutPercent,
    bestPerformancePerParticipation,
    winRate,
  ];

  Map<String, dynamic> toJson() => {
    'scoring': scoring,
    'average': average,
    'checkoutPercent': checkoutPercent,
    'bestPerformances': bestPerformances,
    'bestPerformanceRate': bestPerformanceRate,
    'bestPerformancePerParticipation': bestPerformancePerParticipation,
    'participations': participations,
    'winRate': winRate,
  };

  factory PlayerSpiderValues.fromStats({
    required LocalPlayerStatistics stats,
    required Iterable<PlayerMonthlyPerformance> performance,
    double bestPerformanceRate = 0,
  }) {
    final perfList = performance.toList();
    final summary = summarizeMonthlyPerformance(perfList);
    final perfMatches = perfList.fold<int>(
      0,
      (sum, entry) => sum + entry.matches,
    );
    return PlayerSpiderValues(
      scoring: summary.scoring ?? 0,
      average: summary.average ?? 0,
      checkoutPercent: summary.checkoutRate ?? 0,
      bestPerformances: _bestPerformanceCount(stats).toDouble(),
      bestPerformanceRate: bestPerformanceRate,
      bestPerformancePerParticipation: stats.tournaments > 0
          ? _bestPerformanceCount(stats) / stats.tournaments
          : 0,
      participations: stats.tournaments,
      matches: stats.matches > perfMatches ? stats.matches : perfMatches,
      winRate: stats.matchWinRate,
    );
  }

  static double relativeBestPerformanceRate({
    required LocalPlayerStatistics player,
    required Iterable<LocalPlayerStatistics> cohort,
  }) {
    final cohortPlayers = cohort.toList();
    final totalParticipations = cohortPlayers.fold<int>(
      0,
      (total, statistics) => total + statistics.tournaments,
    );
    if (player.tournaments <= 0 || totalParticipations <= 0) return 0;
    final totalBestPerformances = cohortPlayers.fold<int>(
      0,
      (total, statistics) => total + _bestPerformanceCount(statistics),
    );
    if (totalBestPerformances == 0) return 100;
    final expected =
        player.tournaments * totalBestPerformances / totalParticipations;
    return expected == 0 ? 0 : _bestPerformanceCount(player) * 100 / expected;
  }

  static int _bestPerformanceCount(LocalPlayerStatistics stats) =>
      stats.bestPerformances.where((performance) {
        final type = performance.normalizedType;
        return type == BestPerformanceType.bigFish170 ||
            type == BestPerformanceType.score171Plus ||
            type == BestPerformanceType.score180 ||
            type == BestPerformanceType.highFinish ||
            type == BestPerformanceType.bullseyeFinish ||
            type == BestPerformanceType.shortLeg;
      }).length;

  PlayerSpiderValues withBestPerformanceRate(double rate) => PlayerSpiderValues(
    scoring: scoring,
    average: average,
    checkoutPercent: checkoutPercent,
    bestPerformances: bestPerformances,
    bestPerformanceRate: rate,
    bestPerformancePerParticipation: bestPerformancePerParticipation,
    participations: participations,
    matches: matches,
    winRate: winRate,
  );
}

class PlayerSpiderComparison {
  const PlayerSpiderComparison({
    required this.player,
    required this.clubAverage,
    required this.clubMax,
  });

  final PlayerSpiderValues player;
  final PlayerSpiderValues clubAverage;
  final PlayerSpiderValues clubMax;

  /// Backward-compatible alias for older API consumers.
  PlayerSpiderValues get rankingMax => clubMax;

  static double normalizeWinRate(double winRate) {
    final value = winRate > 1 ? winRate / 100 : winRate;
    // 50% = middle ring (0.5 on 4-ring chart), 100% = full, 0% = center.
    return value.clamp(0.0, 1.0);
  }

  /// The spider uses 100% as the mean ring and clamps plotted values at 200%.
  static const bestPerformancesScaleCap = 200.0;

  static double normalizeBestPerformanceRate(double rate) =>
      (rate / bestPerformancesScaleCap).clamp(0.0, 1.0);

  static PlayerSpiderComparison build({
    required PlayerSpiderValues player,
    required Iterable<PlayerSpiderValues> cohort,
  }) {
    final values = cohort.toList();
    final totalParticipations = values.fold<int>(
      0,
      (sum, value) => sum + value.participations,
    );
    if (values.isEmpty) {
      return PlayerSpiderComparison(
        player: player,
        clubAverage: player,
        clubMax: PlayerSpiderValues(
          scoring: player.scoring,
          average: player.average,
          checkoutPercent: player.checkoutPercent,
          bestPerformances: player.bestPerformances,
          bestPerformanceRate: player.bestPerformanceRate,
          winRate: 100,
        ),
      );
    }
    double avg(double Function(PlayerSpiderValues v) pick) =>
        values.map(pick).fold<double>(0, (sum, value) => sum + value) /
        values.length;
    final eligibleForMax = values.where((v) => v.matches >= 10).toList();
    final maxSource = eligibleForMax.isNotEmpty ? eligibleForMax : values;
    double maxValue(double Function(PlayerSpiderValues v) pick) => maxSource
        .map(pick)
        .fold<double>(0, (max, value) => value > max ? value : max);

    final clubAverage = PlayerSpiderValues(
      scoring: avg((v) => v.scoring),
      average: avg((v) => v.average),
      checkoutPercent: avg((v) => v.checkoutPercent),
      bestPerformances: avg((v) => v.bestPerformances),
      bestPerformanceRate: 100,
      bestPerformancePerParticipation: totalParticipations == 0
          ? 0
          : values.fold<double>(
                  0,
                  (sum, value) =>
                      sum +
                      value.bestPerformancePerParticipation *
                          value.participations,
                ) /
                totalParticipations,
      participations: totalParticipations,
      winRate: avg((v) => v.winRate),
    );
    final clubMax = PlayerSpiderValues(
      scoring: maxValue((v) => v.scoring),
      average: maxValue((v) => v.average),
      checkoutPercent: maxValue((v) => v.checkoutPercent),
      bestPerformances: maxValue((v) => v.bestPerformances),
      bestPerformanceRate: maxValue((v) => v.bestPerformanceRate),
      bestPerformancePerParticipation: maxValue(
        (v) => v.bestPerformancePerParticipation,
      ),
      participations: 0,
      winRate: 100,
    );
    return PlayerSpiderComparison(
      player: player,
      clubAverage: clubAverage,
      clubMax: clubMax,
    );
  }

  Map<String, dynamic> toJson() => {
    'player': player.toJson(),
    'clubAverage': clubAverage.toJson(),
    'clubMax': clubMax.toJson(),
    // Backward-compatible key for existing homepage consumers.
    'rankingMax': clubMax.toJson(),
    'labels': PlayerSpiderValues.labels,
  };
}
