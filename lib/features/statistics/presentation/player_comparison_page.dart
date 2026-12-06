import 'package:flutter/material.dart';

import '../../../app/theme_controller.dart';
import '../../../shared/widgets/adaptive_content.dart';
import '../../achievements/application/ranking_achievement_service.dart';
import '../../achievements/domain/achievement_engine.dart';
import '../../rankings/application/local_ranking_elo_service.dart';
import '../../rankings/domain/local_elo_calculator.dart';
import '../../rankings/domain/local_ranking.dart';
import '../../tournaments/data/app_database.dart';
import '../../tournaments/data/tournament_storage.dart';
import '../domain/best_performance.dart';
import '../domain/local_statistics.dart';
import '../domain/player_monthly_performance.dart';
import '../domain/player_spider_metrics.dart';
import 'widgets/player_spider_chart.dart';

typedef _PlayerComparisonData = ({
  LocalPlayerStatistics leftStats,
  LocalPlayerStatistics rightStats,
  LocalEloSnapshot? elo,
  DirectEncounterSummary directEncounters,
  List<PlayerMonthlyPerformance> leftPerformance,
  List<PlayerMonthlyPerformance> rightPerformance,
  PlayerSpiderComparison leftSpider,
  PlayerSpiderComparison rightSpider,
  List<
    ({
      LocalRanking ranking,
      AchievementEvaluation left,
      AchievementEvaluation right,
    })
  >
  achievements,
});

class PlayerComparisonPage extends StatefulWidget {
  const PlayerComparisonPage({
    super.key,
    LocalAppDatabase? database,
    TournamentStorage? tournamentStorage,
  }) : _database = database,
       _tournamentStorage = tournamentStorage;

  final LocalAppDatabase? _database;
  final TournamentStorage? _tournamentStorage;

  @override
  State<PlayerComparisonPage> createState() => _PlayerComparisonPageState();
}

class _PlayerComparisonPageState extends State<PlayerComparisonPage> {
  late final LocalAppDatabase _database =
      widget._database ?? LocalAppDatabase();
  late final TournamentStorage _tournamentStorage =
      widget._tournamentStorage ?? TournamentStorage();
  late final Future<(List<PlayerProfile>, List<LocalRanking>, List<int>)>
  _options = _loadOptions();
  String? _leftId;
  String? _rightId;
  String? _rankingId = 'all';
  int? _selectedYear;
  int? _selectedMonth;
  Future<_PlayerComparisonData>? _comparison;

  Future<_PlayerComparisonData> _loadComparison(
    String leftId,
    String rightId,
    LocalRanking? ranking, {
    int? year,
    int? month,
  }) async {
    final statsService = LocalStatisticsService(
      database: _database,
      storage: _tournamentStorage,
    );
    final tournaments = await _tournamentStorage.loadTournaments();
    final filteredTournaments = tournaments.where((t) {
      if (ranking != null) {
        if (!t.countsForRanking || !t.rankingIds.contains(ranking.id)) {
          return false;
        }
      }
      if (year != null) {
        final date = (t.tournamentDate ?? t.finishedAt ?? t.createdAt)
            .toLocal();
        if (date.year != year || (month != null && date.month != month)) {
          return false;
        }
      }
      return true;
    }).toList();

    final leftStats = await statsService.forPlayersFromTournaments({
      leftId,
    }, filteredTournaments);
    final rightStats = await statsService.forPlayersFromTournaments({
      rightId,
    }, filteredTournaments);
    final directEncounters = await statsService.directEncounters(
      leftId,
      rightId,
      filteredTournaments,
    );
    final snapshot = ranking == null
        ? null
        : await LocalRankingEloService(
            database: _database,
            tournamentStorage: _tournamentStorage,
          ).calculate(ranking, tournaments: filteredTournaments);
    final leftPerformance = (await _database.loadPlayerMonthlyPerformance(
      leftId,
      year: year,
    )).where((entry) => month == null || entry.month == month).toList();
    final rightPerformance = (await _database.loadPlayerMonthlyPerformance(
      rightId,
      year: year,
    )).where((entry) => month == null || entry.month == month).toList();

    final profiles = await _database.loadPlayerProfiles();
    final spiderCohortStats = <LocalPlayerStatistics>[];
    final spiderCohortPerformance = <List<PlayerMonthlyPerformance>>[];
    for (final profile in profiles) {
      final playerStats = await statsService.forPlayersFromTournaments({
        profile.id,
      }, filteredTournaments);
      spiderCohortStats.add(playerStats);
      final perf = (await _database.loadPlayerMonthlyPerformance(
        profile.id,
        year: year,
      )).where((entry) => month == null || entry.month == month).toList();
      spiderCohortPerformance.add(perf);
    }
    final spiderCohort = [
      for (var index = 0; index < profiles.length; index++)
        PlayerSpiderValues.fromStats(
          stats: spiderCohortStats[index],
          performance: spiderCohortPerformance[index],
          bestPerformanceRate: PlayerSpiderValues.relativeBestPerformanceRate(
            player: spiderCohortStats[index],
            cohort: spiderCohortStats,
          ),
        ),
    ];
    final leftSpider = PlayerSpiderComparison.build(
      player: PlayerSpiderValues.fromStats(
        stats: leftStats,
        performance: leftPerformance,
        bestPerformanceRate: PlayerSpiderValues.relativeBestPerformanceRate(
          player: leftStats,
          cohort: spiderCohortStats,
        ),
      ),
      cohort: spiderCohort,
    );
    final rightSpider = PlayerSpiderComparison.build(
      player: PlayerSpiderValues.fromStats(
        stats: rightStats,
        performance: rightPerformance,
        bestPerformanceRate: PlayerSpiderValues.relativeBestPerformanceRate(
          player: rightStats,
          cohort: spiderCohortStats,
        ),
      ),
      cohort: spiderCohort,
    );

    final achievementService = RankingAchievementService(
      database: _database,
      tournamentStorage: _tournamentStorage,
    );
    final achievements =
        <
          ({
            LocalRanking ranking,
            AchievementEvaluation left,
            AchievementEvaluation right,
          })
        >[];
    final achievementRankings = (await _database.loadLocalRankings()).where(
      (ranking) => ranking.achievementsEnabled,
    );
    for (final achievementRanking in achievementRankings) {
      final leftEvaluation = await achievementService.loadPlayerEvaluation(
        ranking: achievementRanking,
        playerProfileId: leftId,
      );
      final rightEvaluation = await achievementService.loadPlayerEvaluation(
        ranking: achievementRanking,
        playerProfileId: rightId,
      );
      if (leftEvaluation != null && rightEvaluation != null) {
        achievements.add((
          ranking: achievementRanking,
          left: leftEvaluation,
          right: rightEvaluation,
        ));
      }
    }
    return (
      leftStats: leftStats,
      rightStats: rightStats,
      elo: snapshot,
      directEncounters: directEncounters,
      leftPerformance: leftPerformance,
      rightPerformance: rightPerformance,
      leftSpider: leftSpider,
      rightSpider: rightSpider,
      achievements: achievements,
    );
  }

  Future<(List<PlayerProfile>, List<LocalRanking>, List<int>)>
  _loadOptions() async {
    final players = await _database.loadPlayerProfiles();
    final rankings = await _database.loadLocalRankings();
    final tournaments = await _tournamentStorage.loadTournaments();
    final years = {
      for (final tournament in tournaments)
        (tournament.tournamentDate ??
                tournament.finishedAt ??
                tournament.createdAt)
            .toLocal()
            .year,
    };
    for (final player in players) {
      years.addAll(
        (await _database.loadPlayerMonthlyPerformance(
          player.id,
        )).map((entry) => entry.year),
      );
    }
    final sortedYears = years.toList()..sort((a, b) => b.compareTo(a));
    return (players, rankings, sortedYears);
  }

  void _updateSelection({
    required String leftId,
    required String rightId,
    required LocalRanking? ranking,
    required int? year,
  }) {
    setState(() {
      _leftId = leftId;
      _rightId = rightId;
      _rankingId = ranking?.id ?? 'all';
      _selectedYear = year;
      _selectedMonth = year == null ? null : _selectedMonth;
      _comparison = _loadComparison(
        leftId,
        rightId,
        ranking,
        year: year,
        month: _selectedMonth,
      );
    });
  }

  void _updateMonth({
    required String leftId,
    required String rightId,
    required LocalRanking? ranking,
    required int? month,
  }) {
    setState(() {
      _selectedMonth = month;
      _comparison = _loadComparison(
        leftId,
        rightId,
        ranking,
        year: _selectedYear,
        month: month,
      );
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Teilnehmer vergleichen')),
    body: FutureBuilder<(List<PlayerProfile>, List<LocalRanking>, List<int>)>(
      future: _options,
      builder: (context, optionsSnapshot) {
        if (optionsSnapshot.hasError) {
          return const Center(
            child: Text(
              'Teilnehmer und Ranglisten konnten nicht geladen werden.',
            ),
          );
        }
        final options = optionsSnapshot.data;
        if (options == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final (players, rankings, years) = options;
        if (players.length < 2) {
          return const AdaptiveContentList(
            children: [
              Text(
                'Zum Vergleichen werden mindestens zwei Teilnehmer benötigt.',
              ),
            ],
          );
        }
        final leftId = players.any((player) => player.id == _leftId)
            ? _leftId!
            : players.first.id;
        final rightId = players.any((player) => player.id == _rightId)
            ? _rightId!
            : players.firstWhere((player) => player.id != leftId).id;
        final eloRankings = rankings
            .where((ranking) => ranking.type == RankingType.elo)
            .toList();
        final ranking = (_rankingId == null || _rankingId == 'all')
            ? null
            : eloRankings.where((item) => item.id == _rankingId).firstOrNull;

        if (_comparison == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _comparison == null) {
              _updateSelection(
                leftId: leftId,
                rightId: rightId,
                ranking: ranking,
                year: _selectedYear,
              );
            }
          });
        }
        final left = players.firstWhere((player) => player.id == leftId);
        final right = players.firstWhere((player) => player.id == rightId);
        return AdaptiveContentList(
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 700;
                final selectors = [
                  _playerSelector(
                    label: 'Links',
                    value: leftId,
                    excludedPlayerId: rightId,
                    players: players,
                    onChanged: (value) => _updateSelection(
                      leftId: value,
                      rightId: rightId,
                      ranking: ranking,
                      year: _selectedYear,
                    ),
                  ),
                  _playerSelector(
                    label: 'Rechts',
                    value: rightId,
                    excludedPlayerId: leftId,
                    players: players,
                    onChanged: (value) => _updateSelection(
                      leftId: leftId,
                      rightId: value,
                      ranking: ranking,
                      year: _selectedYear,
                    ),
                  ),
                ];
                return wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: selectors[0]),
                          const SizedBox(width: 16),
                          Expanded(child: selectors[1]),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          selectors[0],
                          const SizedBox(height: 12),
                          selectors[1],
                        ],
                      );
              },
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 700;
                final rankingFilter = DropdownButtonFormField<String>(
                  initialValue: _rankingId ?? 'all',
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Elo-Rangliste',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<String>(
                      value: 'all',
                      child: Text('Alle Ranglisten'),
                    ),
                    for (final item in eloRankings)
                      DropdownMenuItem<String>(
                        value: item.id,
                        child: Text(item.name),
                      ),
                  ],
                  onChanged: (value) {
                    final selected = (value == null || value == 'all')
                        ? null
                        : eloRankings
                              .where((item) => item.id == value)
                              .firstOrNull;
                    _updateSelection(
                      leftId: leftId,
                      rightId: rightId,
                      ranking: selected,
                      year: _selectedYear,
                    );
                  },
                );

                final yearFilter = DropdownButtonFormField<int?>(
                  key: const ValueKey('player-comparison-year'),
                  initialValue: _selectedYear,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Zeitraum',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Gesamter Zeitraum'),
                    ),
                    for (final y in years)
                      DropdownMenuItem<int?>(value: y, child: Text('$y')),
                  ],
                  onChanged: (value) {
                    _updateSelection(
                      leftId: leftId,
                      rightId: rightId,
                      ranking: ranking,
                      year: value,
                    );
                  },
                );

                return wide
                    ? Row(
                        children: [
                          Expanded(child: rankingFilter),
                          const SizedBox(width: 16),
                          Expanded(child: yearFilter),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          rankingFilter,
                          const SizedBox(height: 12),
                          yearFilter,
                        ],
                      );
              },
            ),
            const SizedBox(height: 20),
            if (_selectedYear != null)
              DropdownButtonFormField<int?>(
                key: const ValueKey('player-comparison-month'),
                initialValue: _selectedMonth,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Monat',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('Gesamtes Jahr'),
                  ),
                  for (var month = 1; month <= 12; month++)
                    DropdownMenuItem<int?>(
                      value: month,
                      child: Text(_monthName(month)),
                    ),
                ],
                onChanged: (month) => _updateMonth(
                  leftId: leftId,
                  rightId: rightId,
                  ranking: ranking,
                  month: month,
                ),
              ),
            if (_comparison case final future?)
              FutureBuilder<_PlayerComparisonData>(
                future: future,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const Text(
                      'Der Teilnehmer-Vergleich konnte nicht geladen werden.',
                    );
                  }
                  final data = snapshot.data;
                  if (data == null) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final leftStats = data.leftStats;
                  final rightStats = data.rightStats;
                  final elo = data.elo;
                  final directEncounters = data.directEncounters;
                  final rows = _comparisonRows(
                    leftStats: leftStats,
                    rightStats: rightStats,
                    leftId: left.id,
                    rightId: right.id,
                    elo: elo,
                    ranking: ranking,
                    leftPerformance: data.leftPerformance,
                    rightPerformance: data.rightPerformance,
                  );
                  final statistics = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Teilnehmervergleich · ${ranking?.name ?? 'Alle Ranglisten'}${_selectedYear == null ? '' : ' ($_selectedYear)'}',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            border: TableBorder(
                              verticalInside: BorderSide(
                                color: Theme.of(
                                  context,
                                ).colorScheme.outlineVariant,
                              ),
                            ),
                            columns: [
                              DataColumn(
                                label: Text(
                                  left.displayName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const DataColumn(
                                label: SizedBox(
                                  width: 210,
                                  child: Text(
                                    'Kategorie',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                              DataColumn(
                                label: Text(
                                  right.displayName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                            rows: [
                              for (final row in rows)
                                DataRow(
                                  cells: [
                                    DataCell(
                                      Text(
                                        row.left,
                                        key: ValueKey(
                                          'player-comparison-left-${row.category}',
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      SizedBox(
                                        width: 210,
                                        child: Text(
                                          row.category,
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        row.right,
                                        key: ValueKey(
                                          'player-comparison-right-${row.category}',
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                  final encounters = _directEncountersPanel(
                    left: left,
                    right: right,
                    summary: directEncounters,
                  );
                  final spiderCharts = _spiderComparisonPanel(
                    left: left,
                    right: right,
                    leftSpider: data.leftSpider,
                    rightSpider: data.rightSpider,
                  );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) {
                          if (constraints.maxWidth < 1000) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                statistics,
                                const SizedBox(height: 20),
                                spiderCharts,
                                const SizedBox(height: 20),
                                encounters,
                              ],
                            );
                          }

                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 3, child: statistics),
                              const SizedBox(width: 20),
                              Expanded(
                                flex: 2,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    spiderCharts,
                                    const SizedBox(height: 20),
                                    encounters,
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      if (data.achievements.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        _achievementComparisonPanel(
                          left: left,
                          right: right,
                          comparisons: data.achievements,
                        ),
                      ],
                    ],
                  );
                },
              ),
          ],
        );
      },
    ),
  );

  Widget _playerSelector({
    required String label,
    required String value,
    required String excludedPlayerId,
    required List<PlayerProfile> players,
    required ValueChanged<String> onChanged,
  }) => DropdownButtonFormField<String>(
    key: ValueKey('player-comparison-$label'),
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(
      labelText: 'Teilnehmer $label',
      border: const OutlineInputBorder(),
    ),
    items: [
      for (final player in players)
        if (player.id != excludedPlayerId)
          DropdownMenuItem(value: player.id, child: Text(player.displayName)),
    ],
    onChanged: (id) {
      if (id != null) onChanged(id);
    },
  );

  String _monthName(int month) => const [
    'Januar',
    'Februar',
    'März',
    'April',
    'Mai',
    'Juni',
    'Juli',
    'August',
    'September',
    'Oktober',
    'November',
    'Dezember',
  ][month - 1];

  Widget _directEncountersPanel({
    required PlayerProfile left,
    required PlayerProfile right,
    required DirectEncounterSummary summary,
  }) => Card(
    child: ExpansionTile(
      initiallyExpanded: false,
      leading: const Icon(Icons.sports_kabaddi_outlined),
      title: Text(
        'Direkte Begegnungen',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      subtitle: Text(
        'Gesamtbilanz: ${left.displayName} ${summary.leftWins} : '
        '${summary.rightWins} ${right.displayName}'
        '${summary.draws == 0 ? '' : ' · ${summary.draws} Unentschieden'}',
      ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        if (summary.encounters.isEmpty)
          const Align(
            alignment: Alignment.centerLeft,
            child: Text('Im ausgewählten Zeitraum keine direkten Begegnungen.'),
          )
        else
          for (final encounter in summary.encounters)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${left.displayName} ${encounter.leftScore} : '
                '${encounter.rightScore} ${right.displayName}',
              ),
              subtitle: Text(
                '${encounter.tournamentName} · '
                '${encounter.date.day}.${encounter.date.month}.${encounter.date.year}',
              ),
            ),
      ],
    ),
  );

  Widget _spiderComparisonPanel({
    required PlayerProfile left,
    required PlayerProfile right,
    required PlayerSpiderComparison leftSpider,
    required PlayerSpiderComparison rightSpider,
  }) {
    List<PlayerSpiderMetric> metrics(PlayerSpiderComparison comparison) => [
      for (var i = 0; i < PlayerSpiderValues.labels.length; i++)
        () {
          final value = comparison.player.toList()[i];
          final avg = comparison.clubAverage.toList()[i];
          final max = comparison.clubMax.toList()[i];
          final normalizedValue = i == 4
              ? PlayerSpiderComparison.normalizeWinRate(value)
              : i == 3
              ? PlayerSpiderComparison.normalizeBestPerformanceRate(
                  comparison.player.bestPerformanceRate,
                )
              : (max <= 0 ? 0.0 : (value / max).clamp(0.0, 1.0));
          final normalizedAverage = i == 4
              ? PlayerSpiderComparison.normalizeWinRate(avg)
              : i == 3
              ? PlayerSpiderComparison.normalizeBestPerformanceRate(
                  comparison.clubAverage.bestPerformanceRate,
                )
              : (max <= 0 ? 0.0 : (avg / max).clamp(0.0, 1.0));
          String fmt(double v) {
            if (i == 3) return v.toStringAsFixed(2);
            if (i == 2 || i == 4) {
              return '${v.toStringAsFixed(1)} %';
            }
            return v.toStringAsFixed(1);
          }

          return PlayerSpiderMetric(
            label: PlayerSpiderValues.labels[i],
            value: value,
            maxValue: max,
            averageValue: avg,
            normalizedValue: normalizedValue,
            normalizedAverage: normalizedAverage,
            valueText: fmt(value),
            averageText: fmt(avg),
            maxText: fmt(max),
          );
        }(),
    ];
    Widget chartFor(
      PlayerProfile player,
      PlayerSpiderComparison comparison,
      Color color,
      Color clubColor,
    ) => PlayerSpiderChart(
      title: player.displayName,
      metrics: metrics(comparison),
      playerColor: color,
      playerLabel: player.displayName,
      clubColor: clubColor,
      size: 220,
    );
    final leftMetrics = metrics(leftSpider);
    final rightMetrics = metrics(rightSpider);
    final directComparisonMetrics = [
      for (var index = 0; index < leftMetrics.length; index++)
        PlayerSpiderMetric(
          label: leftMetrics[index].label,
          value: leftMetrics[index].value,
          maxValue: leftMetrics[index].maxValue,
          averageValue: leftMetrics[index].averageValue,
          normalizedValue: leftMetrics[index].normalizedValue,
          normalizedAverage: leftMetrics[index].normalizedAverage,
          valueText: leftMetrics[index].valueText,
          secondaryNormalizedValue: rightMetrics[index].normalizedValue,
          secondaryValueText: rightMetrics[index].valueText,
        ),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Leistungsprofil',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final leftChart = chartFor(
                  left,
                  leftSpider,
                  Theme.of(context).colorScheme.primary,
                  Theme.of(context).colorScheme.secondary,
                );
                final rightChart = chartFor(
                  right,
                  rightSpider,
                  Theme.of(context).colorScheme.tertiary,
                  Theme.of(context).colorScheme.outline,
                );
                final directComparison = PlayerSpiderChart(
                  title: 'Direkter Spielervergleich',
                  metrics: directComparisonMetrics,
                  playerColor: Theme.of(context).colorScheme.primary,
                  playerLabel: left.displayName,
                  secondaryPlayerColor:
                      AppThemeController.instance.themeStyleNotifier.value ==
                          AppThemeStyle.christmas
                      ? const Color(0xFFE4C64A)
                      : Theme.of(context).colorScheme.secondary,
                  secondaryPlayerLabel: right.displayName,
                  size: 300,
                );
                if (constraints.maxWidth < 700) {
                  return Column(
                    children: [
                      leftChart,
                      const SizedBox(height: 12),
                      rightChart,
                      const SizedBox(height: 20),
                      directComparison,
                    ],
                  );
                }
                return Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: leftChart),
                        const SizedBox(width: 12),
                        Expanded(child: rightChart),
                      ],
                    ),
                    const SizedBox(height: 20),
                    directComparison,
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _achievementComparisonPanel({
    required PlayerProfile left,
    required PlayerProfile right,
    required List<
      ({
        LocalRanking ranking,
        AchievementEvaluation left,
        AchievementEvaluation right,
      })
    >
    comparisons,
  }) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Errungenschaften-Vergleich',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          for (final comparison in comparisons) ...[
            const Divider(height: 24),
            Text(
              comparison.ranking.name,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            LayoutBuilder(
              builder: (context, constraints) {
                final leftSummary = _achievementPlayerSummary(
                  playerName: left.displayName,
                  evaluation: comparison.left,
                );
                final rightSummary = _achievementPlayerSummary(
                  playerName: right.displayName,
                  evaluation: comparison.right,
                );
                if (constraints.maxWidth < 560) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [leftSummary, rightSummary],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: leftSummary),
                    const SizedBox(width: 12),
                    Expanded(child: rightSummary),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    ),
  );

  Widget _achievementPlayerSummary({
    required String playerName,
    required AchievementEvaluation evaluation,
  }) {
    final unlocked = evaluation.progress.values
        .where((progress) => progress.isCompleted)
        .length;
    final available = evaluation.progress.length;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(playerName),
      subtitle: Text(
        'Level ${evaluation.level} · $unlocked/$available freigeschaltet · '
        '${evaluation.totalExperiencePoints} XP',
      ),
    );
  }

  List<({String category, String left, String right})> _comparisonRows({
    required LocalPlayerStatistics leftStats,
    required LocalPlayerStatistics rightStats,
    required String leftId,
    required String rightId,
    required LocalEloSnapshot? elo,
    required LocalRanking? ranking,
    required List<PlayerMonthlyPerformance> leftPerformance,
    required List<PlayerMonthlyPerformance> rightPerformance,
  }) {
    String percent(double value) => '${value.toStringAsFixed(1)} %';
    String mean(Iterable<double?> values) {
      final present = values.whereType<double>().toList();
      if (present.isEmpty) return '–';
      return (present.reduce((left, right) => left + right) / present.length)
          .toStringAsFixed(1);
    }

    String meanPercent(Iterable<double?> values) {
      final average = mean(values);
      return average == '–' ? average : '$average %';
    }

    final rows = <({String category, String left, String right})>[
      (category: 'Elo aktuell', left: '', right: ''),
      (
        category: 'Begegnungen',
        left: '${leftStats.matches}',
        right: '${rightStats.matches}',
      ),
      (
        category: 'Siege',
        left: '${leftStats.wins}',
        right: '${rightStats.wins}',
      ),
      (
        category: 'Niederlagen',
        left: '${leftStats.losses}',
        right: '${rightStats.losses}',
      ),
      (
        category: 'Unentschieden',
        left: '${leftStats.draws}',
        right: '${rightStats.draws}',
      ),
      (
        category: 'Siegquote',
        left: percent(leftStats.matchWinRate),
        right: percent(rightStats.matchWinRate),
      ),
      (
        category: 'Turniere',
        left: '${leftStats.tournaments}',
        right: '${rightStats.tournaments}',
      ),
      (
        category: 'Turniersiege',
        left: '${leftStats.tournamentWins}',
        right: '${rightStats.tournamentWins}',
      ),
      (
        category: 'Legs gewonnen / verloren',
        left: '${leftStats.legsWon} / ${leftStats.legsLost}',
        right: '${rightStats.legsWon} / ${rightStats.legsLost}',
      ),
      (
        category: 'Legquote',
        left: percent(leftStats.legWinRate),
        right: percent(rightStats.legWinRate),
      ),
      (
        category: 'Sets gewonnen / verloren',
        left: '${leftStats.setsWon} / ${leftStats.setsLost}',
        right: '${rightStats.setsWon} / ${rightStats.setsLost}',
      ),
      (
        category: 'Performance · Scoring',
        left: mean(leftPerformance.map((entry) => entry.scoring)),
        right: mean(rightPerformance.map((entry) => entry.scoring)),
      ),
      (
        category: 'Performance · Average',
        left: mean(leftPerformance.map((entry) => entry.average)),
        right: mean(rightPerformance.map((entry) => entry.average)),
      ),
      (
        category: 'Performance · Checkout Quote',
        left: meanPercent(leftPerformance.map((entry) => entry.checkoutRate)),
        right: meanPercent(rightPerformance.map((entry) => entry.checkoutRate)),
      ),
      for (final type in BestPerformanceType.values.where(
        (type) => type != BestPerformanceType.score170,
      ))
        (
          category: _performanceCategory(type),
          left:
              '${leftStats.bestPerformances.where((item) => type == BestPerformanceType.highFinish ? item.countsAsHighFinish : item.normalizedType == type).length}',
          right:
              '${rightStats.bestPerformances.where((item) => type == BestPerformanceType.highFinish ? item.countsAsHighFinish : item.normalizedType == type).length}',
        ),
    ];
    if (ranking == null) {
      rows[0] = (category: 'Elo aktuell', left: '-', right: '-');
      return rows;
    }

    final entries = {
      for (final player in elo?.entries ?? const <LocalEloPlayer>[])
        player.id: player.rating,
    };
    rows[0] = (
      category: 'Elo aktuell · ${ranking.name}',
      left: '${entries[leftId] ?? ranking.startRating}',
      right: '${entries[rightId] ?? ranking.startRating}',
    );

    return rows;
  }

  String _performanceCategory(BestPerformanceType type) => switch (type) {
    BestPerformanceType.bigFish170 => '170 (Big Fish)',
    BestPerformanceType.score171Plus ||
    BestPerformanceType.score170 => '171+ Aufnahmen',
    BestPerformanceType.score180 => '180er',
    BestPerformanceType.highFinish => 'High Finishes',
    BestPerformanceType.bullseyeFinish => 'Bullseye Finishes',
    BestPerformanceType.shortLeg => 'Shortlegs',
  };
}
