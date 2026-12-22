import 'package:flutter/material.dart';

import '../../../shared/widgets/adaptive_content.dart';
import '../../../shared/utils/png_image_export.dart';
import '../../achievements/application/ranking_achievement_service.dart';
import '../../achievements/presentation/ranking_achievement_section.dart';
import '../../rankings/domain/local_ranking.dart';
import '../../tournaments/data/app_database.dart';
import '../../tournaments/data/tournament_storage.dart';

import '../../tournaments/presentation/pages/tournament_results_page.dart';
import 'package:dart_tournament_manager/tournament_workspace.dart'
    show TournamentRunPage;
import '../application/player_statistics_image_generator.dart';
import '../domain/best_performance.dart';
import '../domain/local_statistics.dart';
import '../domain/player_monthly_performance.dart';
import '../domain/player_spider_metrics.dart';
import '../domain/tournament_monthly_results.dart';
import 'widgets/performance_statistics_detail_section.dart';
import 'widgets/player_performance_section.dart';

import 'widgets/structured_best_performances_view.dart';

class LocalPlayerStatisticsPage extends StatefulWidget {
  const LocalPlayerStatisticsPage({
    super.key,
    required this.name,
    required this.profileIds,
    this.year,
    this.loadSpider = true,
    LocalAppDatabase? database,
    TournamentStorage? tournamentStorage,
  }) : _database = database,
       _tournamentStorage = tournamentStorage;
  final String name;
  final Set<String> profileIds;
  final int? year;
  final bool loadSpider;
  final LocalAppDatabase? _database;
  final TournamentStorage? _tournamentStorage;
  @override
  State<LocalPlayerStatisticsPage> createState() =>
      _LocalPlayerStatisticsPageState();
}

class _LocalPlayerStatisticsPageState extends State<LocalPlayerStatisticsPage> {
  bool _exporting = false;
  late final _database = widget._database ?? LocalAppDatabase();
  late final _tournamentStorage =
      widget._tournamentStorage ?? TournamentStorage();
  late int? _selectedYear = widget.year;
  String? _selectedRankingId;
  late Future<
    (
      LocalPlayerStatistics,
      List<LocalRanking>,
      List<RankingPosition>,
      List<PlayerMonthlyPerformance>,
      List<RankingAchievementView>,
      PlayerSpiderComparison?,
      List<LocalRanking>,
    )
  >
  _future = _load();

  Future<
    (
      LocalPlayerStatistics,
      List<LocalRanking>,
      List<RankingPosition>,
      List<PlayerMonthlyPerformance>,
      List<RankingAchievementView>,
      PlayerSpiderComparison?,
      List<LocalRanking>,
    )
  >
  _load() async {
    final allRankings = await _database.loadLocalRankings();
    final selectedRanking = allRankings
        .where((ranking) => ranking.id == _selectedRankingId)
        .firstOrNull;
    final service = LocalStatisticsService(
      database: _database,
      storage: _tournamentStorage,
    );
    final stats = await service.forPlayers(
      widget.profileIds,
      year: _selectedYear,
      rankingId: _selectedRankingId,
    );
    final rankings = await service.rankingsFor(widget.profileIds);
    final positions = await service.rankingPositionsFor(
      widget.profileIds,
      rankings,
    );
    final tournaments = await _tournamentStorage.loadTournaments();
    final performanceTournaments = _selectedYear == null
        ? tournaments
        : tournaments.where((tournament) {
            final date =
                tournament.tournamentDate ??
                tournament.finishedAt ??
                tournament.createdAt;
            return date.toLocal().year == _selectedYear;
          }).toList();
    final recordedPerformance = [
      for (final profileId in widget.profileIds)
        ...await _database.loadPlayerMonthlyPerformance(
          profileId,
          year: _selectedYear,
        ),
    ];
    final importedPerformance = await _database.loadMonthlyPlayerPerformances(
      widget.profileIds,
      year: _selectedYear,
    );
    final tournamentResults = const TournamentMonthlyResultCalculator()
        .calculate(performanceTournaments, playerIds: widget.profileIds);
    final performance = aggregateMonthlyPlayerPerformances(
      combineMonthlyPlayerPerformances(
        recorded: recordedPerformance,
        imported: importedPerformance,
        tournamentResults: tournamentResults,
      ),
    );
    final achievementViews = <RankingAchievementView>[];
    final achievementRankings =
        selectedRanking != null &&
            selectedRanking.achievementsEnabled &&
            rankings.any((ranking) => ranking.id == selectedRanking.id)
        ? [selectedRanking]
        : const <LocalRanking>[];
    final achievementService = RankingAchievementService(
      database: _database,
      tournamentStorage: _tournamentStorage,
    );
    for (final ranking in achievementRankings) {
      final assignedIds = await _database.loadRankingPlayerIds(ranking.id);
      for (final profileId in widget.profileIds.where(assignedIds.contains)) {
        final snapshot = await achievementService.refreshPlayer(
          ranking: ranking,
          playerProfileId: profileId,
          tournaments: tournaments,
        );
        achievementViews.add(
          RankingAchievementView(
            ranking: ranking,
            playerProfileId: profileId,
            evaluation: snapshot.evaluation,
          ),
        );
      }
    }

    return (
      stats,
      rankings,
      positions,
      performance,
      achievementViews,
      null,
      allRankings,
    );
  }

  Future<PlayerSpiderComparison> _buildSpiderComparison({
    required List<PlayerMonthlyPerformance> performance,
    required int year,
  }) async {
    final allTournaments = await _tournamentStorage.loadTournaments();
    final tournamentsInYear = allTournaments.where((t) {
      final date = (t.tournamentDate ?? t.finishedAt ?? t.createdAt).toLocal();
      return date.year == year;
    }).toList();
    final tournamentResults = const TournamentMonthlyResultCalculator()
        .calculate(tournamentsInYear);
    final allProfiles = await _database.loadPlayerProfiles();
    final rankingRoster = _selectedRankingId == null
        ? null
        : (await _database.loadRankingPlayerIds(_selectedRankingId!)).toSet();
    final profiles = rankingRoster == null
        ? allProfiles
        : allProfiles
              .where((profile) => rankingRoster.contains(profile.id))
              .toList();
    final cohortStats = <LocalPlayerStatistics>[];
    final cohortPerformance = <List<PlayerMonthlyPerformance>>[];
    for (final profile in profiles) {
      final pStats =
          await LocalStatisticsService(
            database: _database,
            storage: _tournamentStorage,
          ).forPlayersFromTournaments(
            {profile.id},
            tournamentsInYear,
            year: year,
            rankingId: _selectedRankingId,
          );
      final pRecorded = await _database.loadPlayerMonthlyPerformance(
        profile.id,
        year: year,
      );
      final pImported = await _database.loadMonthlyPlayerPerformances({
        profile.id,
      }, year: year);
      final pPerformance = aggregateMonthlyPlayerPerformances(
        combineMonthlyPlayerPerformances(
          recorded: pRecorded,
          imported: pImported,
          tournamentResults: tournamentResults.where(
            (r) => r.playerId == profile.id,
          ),
        ),
      );
      cohortStats.add(pStats);
      cohortPerformance.add(pPerformance);
    }
    final cohort = [
      for (var index = 0; index < profiles.length; index++)
        PlayerSpiderValues.fromStats(
          stats: cohortStats[index],
          performance: cohortPerformance[index],
          bestPerformanceRate: PlayerSpiderValues.relativeBestPerformanceRate(
            player: cohortStats[index],
            cohort: cohortStats,
          ),
        ),
    ];
    final playerStats =
        await LocalStatisticsService(
          database: _database,
          storage: _tournamentStorage,
        ).forPlayersFromTournaments(
          widget.profileIds,
          tournamentsInYear,
          year: year,
          rankingId: _selectedRankingId,
        );
    return PlayerSpiderComparison.build(
      player: PlayerSpiderValues.fromStats(
        stats: playerStats,
        performance: aggregateMonthlyPlayerPerformances(performance),
        bestPerformanceRate: PlayerSpiderValues.relativeBestPerformanceRate(
          player: playerStats,
          cohort: cohortStats,
        ),
      ),
      cohort: cohort,
    );
  }

  Future<void> _export(PlayerStatisticsImageOrientation orientation) async {
    setState(() => _exporting = true);
    try {
      final colorScheme = Theme.of(context).colorScheme;
      final stats = (await _future).$1;
      if (!mounted) return;
      final bytes = await const PlayerStatisticsImageGenerator().generatePng(
        playerName: widget.name,
        statistics: stats,
        colorScheme: colorScheme,
        orientation: orientation,
      );
      if (!mounted) return;
      await exportPngImage(
        context,
        bytes: bytes,
        fileName:
            'spielerprofil-${widget.name.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')}-${orientation.name}.png',
        successMessage: 'Teilnehmerprofil-Grafik erfolgreich exportiert.',
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Teilnehmerprofil-Grafik fehlgeschlagen: $error'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _openTournament(String tournamentId) async {
    final tournaments = await _tournamentStorage.loadTournaments();
    final tournament = tournaments
        .where((item) => item.id == tournamentId)
        .firstOrNull;
    if (!mounted) return;
    if (tournament == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Das Turnier ist nicht mehr verfügbar.')),
      );
      return;
    }
    final lastStageIndex = tournament.runStages.length - 1;
    final completed =
        tournament.finishedAt != null ||
        (lastStageIndex >= 0 &&
            tournament.completedStageIndexes.contains(lastStageIndex));
    await Navigator.of(context).push<Object?>(
      MaterialPageRoute<Object?>(
        builder: (_) => completed
            ? TournamentResultsPage(
                tournament: tournament,
                storage: _tournamentStorage,
              )
            : TournamentRunPage(
                tournament: tournament,
                tournamentStorage: _tournamentStorage,
              ),
      ),
    );
  }

  void _selectYear(int? year) {
    setState(() {
      _selectedYear = year;
      _future = _load();
    });
  }

  void _selectRanking(String? rankingId) {
    setState(() {
      _selectedRankingId = rankingId;
      _future = _load();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        _selectedYear == null ? widget.name : '${widget.name} · $_selectedYear',
      ),
      actions: [
        PopupMenuButton<PlayerStatisticsImageOrientation>(
          tooltip: 'Profilstatistik als Grafik exportieren',
          enabled: !_exporting,
          icon: _exporting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.image_outlined),
          onSelected: _export,
          itemBuilder: (_) => const [
            PopupMenuItem(
              value: PlayerStatisticsImageOrientation.portrait,
              child: Text('Als Grafik exportieren · Hochformat'),
            ),
            PopupMenuItem(
              value: PlayerStatisticsImageOrientation.landscape,
              child: Text('Als Grafik exportieren · Querformat'),
            ),
          ],
        ),
      ],
    ),
    body:
        FutureBuilder<
          (
            LocalPlayerStatistics,
            List<LocalRanking>,
            List<RankingPosition>,
            List<PlayerMonthlyPerformance>,
            List<RankingAchievementView>,
            PlayerSpiderComparison?,
            List<LocalRanking>,
          )
        >(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return AdaptiveContentList(
                children: [
                  const Text('Statistiken konnten nicht geladen werden.'),
                  TextButton(
                    onPressed: () => setState(() => _future = _load()),
                    child: const Text('Erneut versuchen'),
                  ),
                ],
              );
            }
            final data = snapshot.data;
            if (data == null) {
              return const Center(child: CircularProgressIndicator());
            }
            final stats = data.$1;
            final rankings = data.$2;
            final positions = data.$3;
            final performance = data.$4;
            final allRankings = data.$7;
            final currentYear = DateTime.now().year;
            final years = <int>{
              for (var year = currentYear; year >= 2000; year--) year,
              if (_selectedYear != null && _selectedYear! < 2000)
                _selectedYear!,
              if (_selectedYear != null && _selectedYear! > currentYear)
                _selectedYear!,
            }.toList()..sort((left, right) => right.compareTo(left));
            final profilePerformance = _selectedYear == null
                ? performance
                : performance
                      .where((entry) => entry.year == _selectedYear)
                      .toList();
            final achievements = data.$5;
            final performanceCounts = {
              for (final type in BestPerformanceType.values.where(
                (type) => type != BestPerformanceType.score170,
              ))
                type: stats.bestPerformances
                    .where(
                      (item) => type == BestPerformanceType.highFinish
                          ? item.countsAsHighFinish
                          : item.normalizedType == type,
                    )
                    .length,
            };
            return AdaptiveContentList(
              children: [
                Text(
                  'Statistiken filtern',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth < 680
                        ? constraints.maxWidth
                        : (constraints.maxWidth - 12) / 2;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        SizedBox(
                          width: width,
                          child: DropdownButtonFormField<int?>(
                            key: ValueKey(
                              'player-statistics-year-$_selectedYear',
                            ),
                            initialValue: _selectedYear,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Jahr',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              const DropdownMenuItem<int?>(
                                value: null,
                                child: Text('Alle Jahre'),
                              ),
                              for (final year in years)
                                DropdownMenuItem<int?>(
                                  value: year,
                                  child: Text('$year'),
                                ),
                            ],
                            onChanged: _selectYear,
                          ),
                        ),
                        SizedBox(
                          width: width,
                          child: DropdownButtonFormField<String?>(
                            key: ValueKey(
                              'player-statistics-ranking-$_selectedRankingId',
                            ),
                            initialValue: _selectedRankingId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Rangliste',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('Alle Turniere'),
                              ),
                              for (final ranking in allRankings)
                                DropdownMenuItem<String?>(
                                  value: ranking.id,
                                  child: Text(ranking.name),
                                ),
                            ],
                            onChanged: _selectRanking,
                          ),
                        ),
                      ],
                    );
                  },
                ),
                if (_selectedRankingId != null) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Der Ranglistenfilter wirkt sich auf Turnier- und Bestleistungszahlen '
                    'sowie Errungenschaften aus. Monatswerte und Performance-Grafiken '
                    'bleiben unabhängig davon gleich.',
                  ),
                ],
                const SizedBox(height: 20),
                Text(
                  widget.name,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),

                // Fix Priority 3: Ranglisten-Mitgliedschaft mit Rangposition
                if (rankings.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  for (final pos in positions)
                    _RankingPositionChip(position: pos),
                  if (positions.isEmpty)
                    Text(
                      'Ist Mitglied in Rangliste${rankings.length == 1 ? '' : 'n'} '
                      '${rankings.map((r) => r.name).join(', ')}',
                    ),
                ],

                const SizedBox(height: 16),
                Text(
                  'Turniere & Begegnungen',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _StatCard(
                      label: 'Gewertete Begegnungen',
                      value: '${stats.matches}',
                    ),
                    _StatCard(
                      label: 'Tatsächlich gespielte Begegnungen',
                      value: '${stats.playedMatches}',
                    ),
                    _StatCard(
                      label: 'Begegnungen gewonnen',
                      value: '${stats.wins}',
                    ),
                    _StatCard(
                      label: 'Begegnungen verloren',
                      value: '${stats.losses}',
                    ),
                    _StatCard(
                      label: 'Begegnungen unentschieden',
                      value: '${stats.draws}',
                    ),
                    _StatCard(
                      label: 'Nichtantritt-Siege',
                      value: '${stats.walkoverWins}',
                    ),
                    _StatCard(
                      label: 'Nichtantritt-Niederlagen',
                      value: '${stats.walkoverLosses}',
                    ),
                    _StatCard(
                      label: 'Siege durch Aufgabe',
                      value: '${stats.forfeitWins}',
                    ),
                    _StatCard(
                      label: 'Niederlagen durch Aufgabe',
                      value: '${stats.forfeitLosses}',
                    ),
                    _StatCard(
                      label: 'Siege durch Disqualifikation',
                      value: '${stats.disqualificationWins}',
                    ),
                    _StatCard(
                      label: 'Niederlagen durch Disqualifikation',
                      value: '${stats.disqualificationLosses}',
                    ),
                    _StatCard(
                      label: 'Siegquote Begegnungen',
                      value: '${stats.matchWinRate.toStringAsFixed(1)} %',
                    ),
                    _StatCard(
                      label: 'Turniere gespielt',
                      value: '${stats.tournaments}',
                    ),
                    _StatCard(
                      label: 'Turniere gewonnen',
                      value: '${stats.tournamentWins}',
                    ),
                    _StatCard(
                      label: 'Turniersiegquote',
                      value: '${stats.tournamentWinRate.toStringAsFixed(1)} %',
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  'Legs & Sets',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _StatCard(
                      label: 'Legs gespielt',
                      value: '${stats.legsPlayed}',
                    ),
                    _StatCard(
                      label: 'Legs gewonnen',
                      value: '${stats.legsWon}',
                    ),
                    _StatCard(
                      label: 'Legs verloren',
                      value: '${stats.legsLost}',
                    ),
                    _StatCard(
                      label: 'Siegquote Legs',
                      value: '${stats.legWinRate.toStringAsFixed(1)} %',
                    ),
                    if (stats.setsPlayed > 0) ...[
                      _StatCard(
                        label: 'Sets gespielt',
                        value: '${stats.setsPlayed}',
                      ),
                      _StatCard(
                        label: 'Sets gewonnen',
                        value: '${stats.setsWon}',
                      ),
                      _StatCard(
                        label: 'Sets verloren',
                        value: '${stats.setsLost}',
                      ),
                      _StatCard(
                        label: 'Siegquote Sets',
                        value: '${stats.setWinRate.toStringAsFixed(1)} %',
                      ),
                    ],
                  ],
                ),
                PlayerPerformanceSection(performance: profilePerformance),
                const SizedBox(height: 20),
                Text(
                  'Bestleistungen',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _StatCard(
                      label: '170 (Big Fish)',
                      value:
                          '${performanceCounts[BestPerformanceType.bigFish170]}',
                    ),
                    _StatCard(
                      label: '171+ Aufnahmen',
                      value:
                          '${performanceCounts[BestPerformanceType.score171Plus]}',
                    ),
                    _StatCard(
                      label: '180 Aufnahmen',
                      value:
                          '${performanceCounts[BestPerformanceType.score180]}',
                    ),
                    _StatCard(
                      label: 'Bullseye Finishes',
                      value:
                          '${performanceCounts[BestPerformanceType.bullseyeFinish]}',
                    ),
                    _StatCard(
                      label: 'High Finish (100+)',
                      value:
                          '${performanceCounts[BestPerformanceType.highFinish]}',
                    ),
                    _StatCard(
                      label: 'Shortlegs (≤18 Darts)',
                      value:
                          '${performanceCounts[BestPerformanceType.shortLeg]}',
                    ),
                  ],
                ),
                StructuredBestPerformancesView(
                  bestPerformances: stats.bestPerformances,
                  occurrences: stats.bestPerformanceOccurrences,
                  onTournamentTap: _openTournament,
                ),
                if (_selectedRankingId != null && achievements.isNotEmpty)
                  RankingAchievementSection(achievements: achievements),
                PerformanceStatisticsDetailSection(
                  entries: performance,
                  allEntries: performance,
                  spiderBuilder: (entries, year) =>
                      _buildSpiderComparison(performance: entries, year: year),
                ),
              ],
            );
          },
        ),
  );
}

class _RankingPositionChip extends StatelessWidget {
  const _RankingPositionChip({required this.position});
  final RankingPosition position;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rank = position.position;
    final total = position.total;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.emoji_events_outlined,
            size: 18,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 6),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Platz $rank von $total',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.primary,
                  ),
                ),
                TextSpan(
                  text: '  in ${position.ranking.name}',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 220,
    child: Card(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 104),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(value, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text(label),
            ],
          ),
        ),
      ),
    ),
  );
}
