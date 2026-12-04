import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../application/ranking_year_review_image_generator.dart';
import '../application/ranking_standings_image_generator.dart';

import '../../../shared/widgets/adaptive_content.dart';
import '../../../shared/utils/png_image_export.dart';
import '../application/ranking_order.dart';
import '../domain/local_elo_calculator.dart';
import '../../tournaments/data/app_database.dart';
import '../../tournaments/data/tournament_storage.dart';
import '../../tournaments/domain/tournament_models.dart';
import '../../tournaments/application/tournament_activity_logger.dart';
import '../application/local_ranking_elo_service.dart';
import '../application/local_ranking_series_service.dart';
import '../application/ranking_year_review_service.dart';
import '../../achievements/application/ranking_achievement_service.dart';
import '../../achievements/presentation/achievement_target_dialog.dart';
import '../domain/local_ranking.dart';
import '../domain/elo_tier.dart';
import 'widgets/elo_trajectory_chart.dart';
import 'widgets/ranking_monthly_club_performance_section.dart';

import '../../statistics/domain/best_performance.dart';
import '../../statistics/domain/local_statistics.dart';
import '../../statistics/presentation/local_player_statistics_page.dart';
import '../../statistics/presentation/widgets/structured_best_performances_view.dart';
import '../../statistics/domain/player_monthly_performance.dart';
import '../../statistics/domain/tournament_monthly_results.dart';
import '../../statistics/presentation/widgets/player_performance_trend_chart.dart';
import '../../calendar/presentation/calendar_page.dart';

class RankingsPage extends StatefulWidget {
  const RankingsPage({
    super.key,
    LocalAppDatabase? database,
    this.onOpenTournament,
  }) : _database = database;

  final LocalAppDatabase? _database;
  final void Function(String tournamentId)? onOpenTournament;

  @override
  State<RankingsPage> createState() => _RankingsPageState();
}

enum _YearReviewMode { ranking, player }

class RankingYearReviewPage extends StatefulWidget {
  const RankingYearReviewPage({
    super.key,
    LocalAppDatabase? database,
    TournamentStorage? tournamentStorage,
  }) : _database = database,
       _tournamentStorage = tournamentStorage;

  final LocalAppDatabase? _database;
  final TournamentStorage? _tournamentStorage;

  @override
  State<RankingYearReviewPage> createState() => _RankingYearReviewPageState();
}

class _RankingYearReviewPageState extends State<RankingYearReviewPage> {
  late final LocalAppDatabase _database =
      widget._database ?? LocalAppDatabase();
  late final TournamentStorage _tournamentStorage =
      widget._tournamentStorage ?? TournamentStorage();
  late final Future<List<LocalRanking>> _rankings = _database
      .loadLocalRankings();
  late final Future<List<PlayerProfile>> _players = _database
      .loadPlayerProfiles();
  _YearReviewMode _mode = _YearReviewMode.ranking;
  LocalRanking? _selectedRanking;
  PlayerProfile? _selectedPlayer;
  int? _year = DateTime.now().year;
  int? _playerYear;
  Future<RankingYearReview>? _rankingReview;
  Future<LocalPlayerStatistics>? _playerReview;
  Future<List<PlayerMonthlyPerformance>>? _playerPerformance;
  bool _exporting = false;

  void _selectRanking(LocalRanking? ranking) {
    setState(() {
      _selectedRanking = ranking;
      final namedYear = ranking == null ? null : _yearInName(ranking.name);
      if (namedYear != null) _year = namedYear;
      _rankingReview = ranking == null
          ? null
          : RankingYearReviewService(
              database: _database,
              tournamentStorage: _tournamentStorage,
            ).calculate(ranking, _year);
    });
  }

  int? _yearInName(String name) {
    final match = RegExp(r'\b(19|20|21)\d{2}\b').firstMatch(name);
    return match == null ? null : int.tryParse(match.group(0)!);
  }

  void _selectPlayer(PlayerProfile? player) {
    setState(() {
      _selectedPlayer = player;
      _playerReview = player == null
          ? null
          : LocalStatisticsService(
              database: _database,
              storage: _tournamentStorage,
            ).forPlayers({player.id}, year: _playerYear);
      _playerPerformance = player == null
          ? null
          : _loadPlayerPerformance(player.id, _playerYear);
    });
  }

  Future<List<PlayerMonthlyPerformance>> _loadPlayerPerformance(
    String playerId,
    int? year,
  ) async {
    final playerIds = {playerId};
    final tournaments = await _tournamentStorage.loadTournaments();
    return combineMonthlyPlayerPerformances(
      recorded: await _database.loadPlayerMonthlyPerformance(
        playerId,
        year: year,
      ),
      imported: await _database.loadMonthlyPlayerPerformances(
        playerIds,
        year: year,
      ),
      tournamentResults: const TournamentMonthlyResultCalculator().calculate(
        tournaments,
        playerIds: playerIds,
      ),
    );
  }

  void _setYear(int? year) {
    setState(() {
      if (_mode == _YearReviewMode.ranking) {
        _year = year;
      } else {
        _playerYear = year;
      }
      if (_mode == _YearReviewMode.ranking && _selectedRanking != null) {
        _rankingReview = RankingYearReviewService(
          database: _database,
          tournamentStorage: _tournamentStorage,
        ).calculate(_selectedRanking!, year);
      }
      if (_mode == _YearReviewMode.player && _selectedPlayer != null) {
        _playerReview = LocalStatisticsService(
          database: _database,
          storage: _tournamentStorage,
        ).forPlayers({_selectedPlayer!.id}, year: _playerYear);
        _playerPerformance = _loadPlayerPerformance(_selectedPlayer!.id, year);
      }
    });
  }

  Future<void> _exportReview(
    LocalRanking ranking,
    RankingYearReview review,
    RankingReviewImageOrientation orientation,
  ) async {
    setState(() => _exporting = true);
    try {
      final colorScheme = Theme.of(context).colorScheme;
      const generator = RankingYearReviewImageGenerator();
      final pngBytes = await generator.generatePng(
        ranking: ranking,
        review: review,
        orientation: orientation,
        colorScheme: colorScheme,
      );
      if (!mounted) return;
      final cleanName = ranking.name.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final fileName =
          'ranglisten-rueckblick-$cleanName-${review.year ?? "gesamt"}-${orientation.name}.png';
      await exportPngImage(
        context,
        bytes: pngBytes,
        fileName: fileName,
        successMessage: 'Jahresrückblick erfolgreich als Grafik exportiert.',
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Grafikexport fehlgeschlagen: $error'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentYear = DateTime.now().year;
    final years = <int>{
      for (var year = currentYear; year >= 2000; year--) year,
      if (_year != null && _year! < 2000) _year!,
      if (_year != null && _year! > currentYear) _year!,
      if (_playerYear != null && _playerYear! < 2000) _playerYear!,
      if (_playerYear != null && _playerYear! > currentYear) _playerYear!,
    }.toList()..sort((a, b) => b.compareTo(a));

    return Scaffold(
      appBar: AppBar(title: const Text('Jahresrückblick')),
      body: FutureBuilder<(List<LocalRanking>, List<PlayerProfile>)>(
        future: Future.wait([_rankings, _players]).then(
          (res) =>
              (res[0] as List<LocalRanking>, res[1] as List<PlayerProfile>),
        ),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final (rankings, players) = snapshot.data!;
          final currentSelectedRanking =
              _selectedRanking ??
              (rankings.isEmpty
                  ? null
                  : rankings.firstWhere(
                      (ranking) => ranking.isDefaultForStatistics,
                      orElse: () => rankings.first,
                    ));
          if (_selectedRanking == null && rankings.isNotEmpty) {
            _rankingReview ??= RankingYearReviewService(
              database: _database,
              tournamentStorage: _tournamentStorage,
            ).calculate(currentSelectedRanking!, _year);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _selectedRanking == null) {
                _selectRanking(currentSelectedRanking);
              }
            });
          }

          return AdaptiveContentList(
            children: [
              Center(
                child: SegmentedButton<_YearReviewMode>(
                  segments: const [
                    ButtonSegment(
                      value: _YearReviewMode.ranking,
                      label: Text('Nach Rangliste'),
                      icon: Icon(Icons.leaderboard_outlined),
                    ),
                    ButtonSegment(
                      value: _YearReviewMode.player,
                      label: Text('Nach Teilnehmer'),
                      icon: Icon(Icons.person_outline),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (set) {
                    setState(() => _mode = set.first);
                  },
                ),
              ),
              const SizedBox(height: 24),
              if (_mode == _YearReviewMode.ranking) ...[
                Text(
                  'Rückblick nach Rangliste',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<LocalRanking>(
                  initialValue: currentSelectedRanking,
                  decoration: const InputDecoration(
                    labelText: 'Rangliste auswählen',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.emoji_events_outlined),
                  ),
                  items: [
                    for (final ranking in rankings)
                      DropdownMenuItem(
                        value: ranking,
                        child: Text(ranking.name),
                      ),
                  ],
                  onChanged: _selectRanking,
                ),
                const SizedBox(height: 16),
                const Text('Jahr'),
                const SizedBox(height: 8),
                DropdownButtonFormField<int?>(
                  initialValue: _year,
                  menuMaxHeight: 320,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Gesamter Zeitraum'),
                    ),
                    for (final year in years)
                      DropdownMenuItem<int?>(value: year, child: Text('$year')),
                  ],
                  onChanged: _setYear,
                ),
                if (rankings.isEmpty) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'Lege zuerst eine Rangliste an und weise Teilnehmer zu.',
                  ),
                ],
                if (_rankingReview != null && _selectedRanking != null) ...[
                  const SizedBox(height: 16),
                  FutureBuilder<RankingYearReview>(
                    future: _rankingReview,
                    builder: (context, data) {
                      if (!data.hasData) {
                        return const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      final review = data.data!;
                      final rows = review.players.entries.toList();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 8),
                          Text(
                            '${review.tournaments} Turniere · ${review.totalLegs} Legs · ${review.totalBestPerformances} Bestleistungen · ${review.total180} × 180 · ${review.total170} × Big Fish · ${review.total171Plus} × 171+ · ${review.totalShortLegs} Shortlegs · ${review.totalHighFinishes} High Finishes · ${review.totalBullseyeFinishes} Bullseye Finishes',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.end,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _exporting
                                    ? null
                                    : () => _exportReview(
                                        _selectedRanking!,
                                        review,
                                        RankingReviewImageOrientation.portrait,
                                      ),
                                icon: _exporting
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.stay_current_portrait),
                                label: const Text('Hochformat exportieren'),
                              ),
                              OutlinedButton.icon(
                                onPressed: _exporting
                                    ? null
                                    : () => _exportReview(
                                        _selectedRanking!,
                                        review,
                                        RankingReviewImageOrientation.landscape,
                                      ),
                                icon: const Icon(Icons.stay_current_landscape),
                                label: const Text('Querformat exportieren'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          if (_year != null) ...[
                            Text(
                              'Turniere pro Monat',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 8),
                            for (var i = 0; i < 12; i++)
                              _MonthBar(
                                month: i + 1,
                                count: review.monthlyTournaments[i],
                                max: review.monthlyTournaments.fold<int>(
                                  0,
                                  (a, b) => a > b ? a : b,
                                ),
                              ),
                          ] else ...[
                            Text(
                              'Turniere pro Jahr',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 8),
                            if (review.yearlyTournaments.isEmpty)
                              const Text(
                                'Keine Turniere im gewählten Zeitraum vorhanden.',
                              )
                            else
                              for (final entry
                                  in review.yearlyTournaments.entries.toList()
                                    ..sort((a, b) => a.key.compareTo(b.key)))
                                _YearBar(
                                  year: entry.key,
                                  count: entry.value,
                                  max: review.yearlyTournaments.values
                                      .fold<int>(0, (a, b) => a > b ? a : b),
                                ),
                          ],
                          const SizedBox(height: 16),
                          RankingMonthlyClubPerformanceSection(
                            monthlyPerformance: review.monthlyClubPerformance,
                          ),
                          const SizedBox(height: 20),
                          Text(
                            'Kategorien & Bestleistungen',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          _ReviewLeaders(
                            title: 'Meiste Teilnahmen',
                            rows: rows,
                            metric: (s) => s.participations,
                            profileIds: review.profileIds,
                            year: _year,
                          ),
                          _ReviewLeaders(
                            title: 'Meiste Turniersiege',
                            rows: rows,
                            metric: (s) => s.tournamentWins,
                            profileIds: review.profileIds,
                            year: _year,
                          ),
                          _ReviewLeaders(
                            title: 'Meiste gewonnene Legs',
                            rows: rows,
                            metric: (s) => s.legsWon,
                            profileIds: review.profileIds,
                            year: _year,
                          ),
                          _ReviewLeaders(
                            title: 'Meiste verlorene Legs',
                            rows: rows,
                            metric: (s) => s.legsLost,
                            profileIds: review.profileIds,
                            year: _year,
                          ),
                          _ReviewLeaders(
                            title: 'Meiste Bestleistungen',
                            rows: rows,
                            metric: (s) => s.bestPerformances,
                            profileIds: review.profileIds,
                            year: _year,
                          ),
                          _ReviewLeaders(
                            title: 'Meiste 180',
                            rows: rows,
                            metric: (s) => s.scores180,
                            profileIds: review.profileIds,
                            year: _year,
                          ),
                          _ReviewLeaders(
                            title: 'Meiste 170 (Big Fish)',
                            rows: rows,
                            metric: (s) => s.scores170,
                            profileIds: review.profileIds,
                            year: _year,
                          ),
                          _ReviewLeaders(
                            title: 'Meiste 171+',
                            rows: rows,
                            metric: (s) => s.scores171Plus,
                            profileIds: review.profileIds,
                            year: _year,
                          ),
                          _ReviewLeaders(
                            title: 'Meiste Bullseye Finishes',
                            rows: rows,
                            metric: (s) => s.bullseyeFinishes,
                            profileIds: review.profileIds,
                            year: _year,
                          ),
                          _ReviewLeaders(
                            title: 'Meiste Shortlegs',
                            rows: rows,
                            metric: (s) => s.shortLegs,
                            profileIds: review.profileIds,
                            year: _year,
                          ),
                          _ReviewLeaders(
                            title: 'Meiste High Finishes',
                            rows: rows,
                            metric: (s) => s.highFinishes,
                            profileIds: review.profileIds,
                            year: _year,
                          ),
                          _ReviewLeaders(
                            title: 'Höchster Average',
                            rows: rows,
                            metric: (s) => s.highestAverage,
                            formatMetric: (value) => value.toStringAsFixed(1),
                            includeZero: true,
                            profileIds: review.profileIds,
                            year: _year,
                          ),
                          _ReviewLeaders(
                            title: 'Höchstes Scoring',
                            rows: rows,
                            metric: (s) => s.highestScoring,
                            formatMetric: (value) => value.toStringAsFixed(1),
                            includeZero: true,
                            profileIds: review.profileIds,
                            year: _year,
                          ),
                          _ReviewLeaders(
                            title: 'Höchste Checkout-Quote',
                            rows: rows,
                            metric: (s) => s.highestCheckoutRate,
                            formatMetric: (value) =>
                                '${value.toStringAsFixed(1)} %',
                            includeZero: true,
                            profileIds: review.profileIds,
                            year: _year,
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ] else ...[
                Text(
                  'Rückblick nach Teilnehmer',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<PlayerProfile>(
                  initialValue: _selectedPlayer,
                  isExpanded: true,
                  itemHeight: null,
                  decoration: const InputDecoration(
                    labelText: 'Teilnehmer auswählen',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.person_search_outlined),
                  ),
                  items: [
                    for (final player in players)
                      DropdownMenuItem(
                        value: player,
                        child: Text(player.displayName),
                      ),
                  ],
                  onChanged: _selectPlayer,
                ),
                const SizedBox(height: 16),
                const Text('Jahr'),
                const SizedBox(height: 8),
                DropdownButtonFormField<int?>(
                  initialValue: _playerYear,
                  menuMaxHeight: 320,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Gesamter Zeitraum'),
                    ),
                    for (final year in years)
                      DropdownMenuItem<int?>(value: year, child: Text('$year')),
                  ],
                  onChanged: _setYear,
                ),
                if (players.isEmpty) ...[
                  const SizedBox(height: 16),
                  const Text('Noch keine Teilnehmerprofile vorhanden.'),
                ],
                if (_playerReview != null && _selectedPlayer != null) ...[
                  const SizedBox(height: 20),
                  FutureBuilder<LocalPlayerStatistics>(
                    future: _playerReview,
                    builder: (context, data) {
                      if (!data.hasData) {
                        return const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      final stats = data.data!;
                      final p = _selectedPlayer!;
                      final performanceCounts = {
                        for (final type in BestPerformanceType.values.where(
                          (type) => type != BestPerformanceType.score170,
                        ))
                          type: stats.bestPerformances
                              .where((item) => item.normalizedType == type)
                              .length,
                      };
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${p.displayName} · ${_playerYear == null ? "Gesamter Zeitraum" : "$_playerYear"}',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              _StatMiniCard(
                                label:
                                    'Turniere ${_playerYear == null ? "gesamt" : "in $_playerYear"}',
                                value: '${stats.tournaments}',
                              ),
                              _StatMiniCard(
                                label: 'Begegnungen',
                                value: '${stats.matches}',
                              ),
                              _StatMiniCard(
                                label: 'Siege / Niederlagen',
                                value: '${stats.wins} / ${stats.losses}',
                              ),
                              _StatMiniCard(
                                label: 'Siegquote',
                                value:
                                    '${stats.matchWinRate.toStringAsFixed(1)} %',
                              ),
                              _StatMiniCard(
                                label: 'Legs (gew./verl.)',
                                value: '${stats.legsWon} / ${stats.legsLost}',
                              ),
                              _StatMiniCard(
                                label: 'Leg-Siegquote',
                                value:
                                    '${stats.legWinRate.toStringAsFixed(1)} %',
                              ),
                              _StatMiniCard(
                                label: '180 Aufnahmen',
                                value:
                                    '${performanceCounts[BestPerformanceType.score180]}',
                              ),
                              _StatMiniCard(
                                label: '170 (Big Fish)',
                                value:
                                    '${performanceCounts[BestPerformanceType.bigFish170]}',
                              ),
                              _StatMiniCard(
                                label: '171+ Aufnahmen',
                                value:
                                    '${performanceCounts[BestPerformanceType.score171Plus]}',
                              ),
                              _StatMiniCard(
                                label: 'High Finishes (100+)',
                                value:
                                    '${performanceCounts[BestPerformanceType.highFinish]}',
                              ),
                              _StatMiniCard(
                                label: 'Bullseye Finishes',
                                value:
                                    '${performanceCounts[BestPerformanceType.bullseyeFinish]}',
                              ),
                              _StatMiniCard(
                                label: 'Shortlegs (≤18)',
                                value:
                                    '${performanceCounts[BestPerformanceType.shortLeg]}',
                              ),
                            ],
                          ),
                          StructuredBestPerformancesView(
                            bestPerformances: stats.bestPerformances,
                          ),
                          if (_playerPerformance case final performance?)
                            FutureBuilder<List<PlayerMonthlyPerformance>>(
                              future: performance,
                              builder: (context, performanceSnapshot) {
                                if (performanceSnapshot.hasError) {
                                  return const Text(
                                    'Performance-Entwicklung konnte nicht geladen werden.',
                                  );
                                }
                                if (!performanceSnapshot.hasData) {
                                  return const SizedBox.shrink();
                                }
                                final entries = performanceSnapshot.data!;
                                final highestAverage = _maximumPerformanceValue(
                                  entries.map((entry) => entry.average),
                                );
                                final highestScoring = _maximumPerformanceValue(
                                  entries.map((entry) => entry.scoring),
                                );
                                final highestCheckoutRate =
                                    _maximumPerformanceValue(
                                      entries.map(
                                        (entry) => entry.checkoutRate,
                                      ),
                                    );
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const SizedBox(height: 20),
                                    Text(
                                      'Monatsbestwerte',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleLarge,
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 12,
                                      runSpacing: 12,
                                      children: [
                                        _StatMiniCard(
                                          label: 'Höchster Average',
                                          value:
                                              highestAverage?.toStringAsFixed(
                                                1,
                                              ) ??
                                              '–',
                                        ),
                                        _StatMiniCard(
                                          label: 'Höchstes Scoring',
                                          value:
                                              highestScoring?.toStringAsFixed(
                                                1,
                                              ) ??
                                              '–',
                                        ),
                                        _StatMiniCard(
                                          label: 'Höchste Checkout-Quote',
                                          value: highestCheckoutRate == null
                                              ? '–'
                                              : '${highestCheckoutRate.toStringAsFixed(1)} %',
                                        ),
                                      ],
                                    ),
                                    if (entries.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 20),
                                        child: PlayerPerformanceTrendChart(
                                          entries: entries,
                                          year: _playerYear,
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                          if (stats.tournaments == 0 && stats.matches == 0) ...[
                            const SizedBox(height: 16),
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Text(
                                  'Keine Turnierspiele oder Bestleistungen für ${p.displayName} im gewählten Zeitraum erfasst.',
                                ),
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ],
              ],
            ],
          );
        },
      ),
    );
  }
}

class _StatMiniCard extends StatelessWidget {
  const _StatMiniCard({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 180,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    ),
  );
}

double? _maximumPerformanceValue(Iterable<double?> values) {
  final present = values.whereType<double>();
  if (present.isEmpty) return null;
  return present.reduce((left, right) => left > right ? left : right);
}

class _ReviewLeaders extends StatefulWidget {
  const _ReviewLeaders({
    required this.title,
    required this.rows,
    required this.metric,
    required this.profileIds,
    this.year,
    this.formatMetric,
    this.includeZero = false,
  });
  final String title;
  final List<MapEntry<String, RankingYearPlayerStats>> rows;
  final num? Function(RankingYearPlayerStats) metric;
  final String Function(num)? formatMetric;
  final bool includeZero;
  final Map<String, String> profileIds;
  final int? year;

  @override
  State<_ReviewLeaders> createState() => _ReviewLeadersState();
}

class _ReviewLeadersState extends State<_ReviewLeaders> {
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ranked =
        widget.rows.where((row) {
          final value = widget.metric(row.value);
          return value != null && (widget.includeZero ? value >= 0 : value > 0);
        }).toList()..sort(
          (a, b) => widget.metric(b.value)!.compareTo(widget.metric(a.value)!),
        );
    final visible = ranked.take(_showAll ? ranked.length : 5).toList();

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.colorScheme.outlineVariant.withAlpha(80)),
      ),
      child: ExpansionTile(
        backgroundColor: theme.colorScheme.surfaceContainerHighest.withAlpha(
          50,
        ),
        collapsedBackgroundColor: theme.colorScheme.surface,
        title: Text(
          widget.title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: ranked.isEmpty
            ? Text('Keine Daten', style: TextStyle(color: theme.hintColor))
            : Row(
                children: [
                  Icon(
                    Icons.emoji_events,
                    size: 16,
                    color: appAccentColor(context),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${ranked.first.key} '
                    '(${_formattedMetric(widget.metric(ranked.first.value)!)})',
                    style: TextStyle(
                      color: appAccentColor(context),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
        children: [
          Container(
            color: theme.colorScheme.surfaceContainerHighest.withAlpha(30),
            child: Column(
              children: [
                const Divider(height: 1),
                for (var i = 0; i < visible.length; i++) ...[
                  ListTile(
                    dense: true,
                    leading: CircleAvatar(
                      radius: 14,
                      backgroundColor: i == 0
                          ? appAccentColor(context)
                          : theme.colorScheme.surfaceContainerHigh,
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: i == 0
                              ? theme.colorScheme.onPrimaryContainer
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    title: Text(
                      ranked[i].key,
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _formattedMetric(widget.metric(ranked[i].value)!),
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.chevron_right, size: 16),
                      ],
                    ),
                    onTap: () {
                      final pId = widget.profileIds[ranked[i].key];
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => LocalPlayerStatisticsPage(
                            name: ranked[i].key,
                            profileIds: pId != null ? {pId} : const <String>{},
                            year: widget.year,
                          ),
                        ),
                      );
                    },
                  ),
                  if (i < visible.length - 1)
                    Divider(
                      height: 1,
                      indent: 48,
                      color: theme.colorScheme.outlineVariant.withAlpha(40),
                    ),
                ],
                if (ranked.length > 5)
                  TextButton(
                    key: ValueKey('year-review-show-all-${widget.title}'),
                    onPressed: () => setState(() => _showAll = !_showAll),
                    child: Text(
                      _showAll ? 'Weniger anzeigen' : 'Alle anzeigen',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formattedMetric(num value) =>
      widget.formatMetric?.call(value) ?? '$value';
}

class _MonthBar extends StatelessWidget {
  const _MonthBar({
    required this.month,
    required this.count,
    required this.max,
  });
  final int month, count, max;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        SizedBox(width: 38, child: Text('$month.')),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: max == 0 ? 0 : count / max,
              minHeight: 12,
            ),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(width: 28, child: Text('$count')),
      ],
    ),
  );
}

class _YearBar extends StatelessWidget {
  const _YearBar({required this.year, required this.count, required this.max});
  final int year, count, max;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        SizedBox(width: 44, child: Text('$year')),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: max == 0 ? 0 : count / max,
              minHeight: 12,
            ),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 32,
          child: Text(
            '$count',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
  );
}

class _RankingsPageState extends State<RankingsPage> {
  late final LocalAppDatabase _database =
      widget._database ?? LocalAppDatabase();
  late Future<List<LocalRanking>> _rankings = _database.loadLocalRankings();
  List<LocalRanking> _loadedRankings = const [];
  RankingSortMode _sortMode = RankingSortMode.alphabetical;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _restoreSortMode();
  }

  Future<void> _restoreSortMode() async {
    final mode = await loadRankingSortMode();
    if (mounted) setState(() => _sortMode = mode);
  }

  Future<void> _setSortMode(RankingSortMode mode) async {
    setState(() => _sortMode = mode);
    try {
      await saveRankingSortMode(mode);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Sortierung konnte nicht gespeichert werden: $error'),
          ),
        );
      }
    }
  }

  Future<void> _create() async {
    final ranking = await showDialog<LocalRanking>(
      context: context,
      builder: (_) => const _RankingEditorDialog(),
    );
    if (ranking == null || !mounted) return;
    setState(() => _saving = true);
    try {
      await _database.saveLocalRanking(ranking);
      if (mounted) setState(() => _rankings = _database.loadLocalRankings());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Rangliste konnte nicht gespeichert werden: $error'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _edit(LocalRanking ranking) async {
    final updated = await showDialog<LocalRanking>(
      context: context,
      builder: (_) => _RankingEditorDialog(initial: ranking),
    );
    if (updated == null) return;
    var rankingSaved = false;
    final achievementTargetsChanged =
        updated.achievementTargets.length !=
            ranking.achievementTargets.length ||
        updated.achievementTargets.entries.any(
          (entry) => ranking.achievementTargets[entry.key] != entry.value,
        );
    final achievementAlternativeTargetsChanged =
        updated.achievementAlternativeTargets.length !=
            ranking.achievementAlternativeTargets.length ||
        updated.achievementAlternativeTargets.entries.any(
          (entry) =>
              ranking.achievementAlternativeTargets[entry.key] != entry.value,
        );
    final achievementParametersChanged =
        updated.achievementParameters.length !=
            ranking.achievementParameters.length ||
        updated.achievementParameters.entries.any(
          (entry) => ranking.achievementParameters[entry.key] != entry.value,
        );
    try {
      await _database.saveLocalRanking(updated);
      rankingSaved = true;
      if (updated.achievementsEnabled &&
          (!ranking.achievementsEnabled ||
              updated.isCompleted != ranking.isCompleted ||
              achievementTargetsChanged ||
              achievementAlternativeTargetsChanged ||
              achievementParametersChanged)) {
        await RankingAchievementService(
          database: _database,
          tournamentStorage: TournamentStorage(),
        ).refreshRanking(updated);
      }
      if (updated.name != ranking.name) {
        await const TournamentActivityLogger().recordRankingRename(
          rankingId: ranking.id,
          oldName: ranking.name,
          newName: updated.name,
        );
      }
      if (mounted) setState(() => _rankings = _database.loadLocalRankings());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              rankingSaved
                  ? 'Rangliste gespeichert, aber verbundene Daten konnten nicht aktualisiert werden: $error'
                  : 'Rangliste konnte nicht gespeichert werden: $error',
            ),
          ),
        );
      }
    }
  }

  Future<void> _moveRanking(
    List<LocalRanking> orderedRankings,
    int index,
    int offset,
  ) async {
    final targetIndex = index + offset;
    if (targetIndex < 0 || targetIndex >= orderedRankings.length) return;
    final reordered = [...orderedRankings];
    final moved = reordered.removeAt(index);
    reordered.insert(targetIndex, moved);
    setState(() => _saving = true);
    try {
      await _database.saveLocalRankingOrder(
        reordered.map((ranking) => ranking.id).toList(),
      );
      if (mounted) setState(() => _rankings = _database.loadLocalRankings());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Reihenfolge konnte nicht gespeichert werden: $error',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _assignTournaments(LocalRanking ranking) async {
    if (ranking.isCompleted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _RankingTournamentsPage(ranking: ranking),
      ),
    );
  }

  Future<void> _toggleRankingFlag(
    LocalRanking ranking, {
    bool? completed,
    bool? isDefault,
  }) async {
    final updated = ranking.copyWith(
      isCompleted: completed,
      isDefaultForStatistics: isDefault,
    );
    try {
      await _database.saveLocalRanking(updated);
      if (mounted) {
        final refreshed = [
          for (final item in _loadedRankings)
            if (item.id == updated.id) updated else item,
        ];
        setState(() {
          _loadedRankings = refreshed;
          _rankings = Future.value(refreshed);
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Rangliste konnte nicht aktualisiert werden: $error'),
          ),
        );
      }
    }
  }

  Future<void> _assignPlayers(LocalRanking ranking) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) =>
            _RankingPlayersPage(database: _database, ranking: ranking),
      ),
    );
    if (saved == true && mounted) {
      setState(() => _rankings = _database.loadLocalRankings());
    }
  }

  Future<void> _openRanking(LocalRanking ranking) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ranking.type == RankingType.elo
            ? LocalRankingStandingsPage(
                database: _database,
                ranking: ranking,
                onOpenTournament: widget.onOpenTournament,
              )
            : LocalRankingSeriesStandingsPage(
                database: _database,
                ranking: ranking,
              ),
      ),
    );
  }

  Future<void> _delete(LocalRanking ranking) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rangliste löschen?'),
        content: Text(
          '„${ranking.name}“ und ihre Teilnehmerzuweisungen werden gelöscht.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Löschen'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _database.deleteLocalRanking(ranking.id);
    if (mounted) setState(() => _rankings = _database.loadLocalRankings());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Ranglisten'),
      actions: [
        IconButton(
          tooltip: 'Kalender',
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => CalendarPage(database: _database),
            ),
          ),
          icon: const Icon(Icons.calendar_month_outlined),
        ),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _saving ? null : _create,
      icon: const Icon(Icons.add),
      label: const Text('Rangliste erstellen'),
    ),
    body: SafeArea(
      child: FutureBuilder<List<LocalRanking>>(
        future: _rankings,
        builder: (context, snapshot) {
          if (snapshot.hasData) _loadedRankings = snapshot.data!;
          final rankings = sortRankings(
            snapshot.data ?? const <LocalRanking>[],
            _sortMode,
          );
          return AdaptiveContentList(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
            children: [
              Text(
                'Ranglisten verwalten',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'Ranglisten werden lokal geführt und im konto-bezogenen Supabase-Datenstand gesichert.',
              ),
              const SizedBox(height: 12),
              if (snapshot.connectionState == ConnectionState.waiting)
                const LinearProgressIndicator(),
              if (snapshot.hasError)
                const Text('Ranglisten konnten nicht geladen werden.'),
              DropdownButtonFormField<RankingSortMode>(
                initialValue: _sortMode,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Sortierung',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final mode in RankingSortMode.values)
                    DropdownMenuItem(value: mode, child: Text(mode.label)),
                ],
                onChanged: (mode) {
                  if (mode != null) _setSortMode(mode);
                },
              ),
              if (snapshot.hasData && snapshot.data!.isEmpty)
                const Card(
                  child: ListTile(
                    title: Text('Noch keine Ranglisten angelegt.'),
                  ),
                ),
              for (var index = 0; index < rankings.length; index++)
                Card(
                  child: ListTile(
                    key: ValueKey('ranking-${rankings[index].id}'),
                    leading: Icon(
                      rankings[index].type == RankingType.elo
                          ? Icons.trending_up
                          : Icons.emoji_events_outlined,
                    ),
                    title: Text(rankings[index].name),
                    subtitle: Text(
                      rankings[index].type == RankingType.elo
                          ? 'Klassische Elo-Wertung · Start ${rankings[index].startRating}'
                          : 'Turnierserie · Teilnahme, Sets, Platzierungen und Bestleistungen',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_sortMode == RankingSortMode.custom) ...[
                          IconButton(
                            tooltip: 'Nach oben verschieben',
                            onPressed: _saving || index == 0
                                ? null
                                : () => _moveRanking(rankings, index, -1),
                            icon: const Icon(Icons.arrow_upward),
                          ),
                          IconButton(
                            tooltip: 'Nach unten verschieben',
                            onPressed: _saving || index == rankings.length - 1
                                ? null
                                : () => _moveRanking(rankings, index, 1),
                            icon: const Icon(Icons.arrow_downward),
                          ),
                        ],
                        // Fix 4.2: Einstellungen direkt zugänglich (statt nur im Menü)
                        IconButton(
                          tooltip: 'Einstellungen',
                          icon: const Icon(Icons.settings_outlined),
                          onPressed: () => _edit(rankings[index]),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Weitere Aktionen',
                          onSelected: (value) {
                            if (value == 'players') {
                              _assignPlayers(rankings[index]);
                            }
                            if (value == 'tournaments') {
                              _assignTournaments(rankings[index]);
                            }
                            if (value == 'table') {
                              _openRanking(rankings[index]);
                            }
                            if (value == 'delete') {
                              _delete(rankings[index]);
                            }
                            if (value == 'complete') {
                              _toggleRankingFlag(
                                rankings[index],
                                completed: true,
                              );
                            }
                            if (value == 'reopen') {
                              _toggleRankingFlag(
                                rankings[index],
                                completed: false,
                              );
                            }
                            if (value == 'default') {
                              _toggleRankingFlag(
                                rankings[index],
                                isDefault: true,
                              );
                            }
                            if (value == 'unset-default') {
                              _toggleRankingFlag(
                                rankings[index],
                                isDefault: false,
                              );
                            }
                          },
                          itemBuilder: (_) => [
                            if (!rankings[index].isCompleted)
                              const PopupMenuItem(
                                value: 'complete',
                                child: Text(
                                  'Rangliste als abgeschlossen markieren',
                                ),
                              )
                            else
                              const PopupMenuItem(
                                value: 'reopen',
                                child: Text('Rangliste wieder öffnen'),
                              ),
                            if (rankings[index].isDefaultForStatistics)
                              const PopupMenuItem(
                                value: 'unset-default',
                                child: Text('Nicht mehr als Standard'),
                              )
                            else
                              const PopupMenuItem(
                                value: 'default',
                                child: Text('Als Standard markieren'),
                              ),
                            const PopupMenuItem(
                              value: 'players',
                              child: Text('Teilnehmer zuweisen'),
                            ),
                            if (!rankings[index].isCompleted)
                              const PopupMenuItem(
                                value: 'tournaments',
                                child: Text('Turniere zuweisen'),
                              ),
                            const PopupMenuItem(
                              value: 'table',
                              child: Text('Ranglistenstand öffnen'),
                            ),
                            const PopupMenuItem(
                              value: 'delete',
                              child: Text('Rangliste löschen'),
                            ),
                          ],
                        ),
                      ],
                    ),
                    onTap: () => _openRanking(rankings[index]),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

class _RankingEditorDialog extends StatefulWidget {
  const _RankingEditorDialog({this.initial});
  final LocalRanking? initial;

  @override
  State<_RankingEditorDialog> createState() => _RankingEditorDialogState();
}

class _RankingEditorDialogState extends State<_RankingEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _minimumParticipations = TextEditingController(text: '1');
  final _absenceDecayPoints = TextEditingController(text: '5');
  final _inactivityGraceTournaments = TextEditingController(text: '3');
  final _inactivityDecayPoints = TextEditingController(text: '5');
  RankingType _type = RankingType.elo;
  DateTime? _fromDate;
  DateTime? _toDate;
  String? _dateError;
  final Map<String, TextEditingController> _numbers = {
    'Startwertung': TextEditingController(text: '1000'),
    'K-Faktor Neu': TextEditingController(text: '25'),
    'K-Faktor Normal': TextEditingController(text: '15'),
    'K-Faktor Pro': TextEditingController(text: '10'),
    'Begegnungen bis Normal': TextEditingController(text: '10'),
    'Pro-Teilnehmer ab Wertung': TextEditingController(text: '2400'),
    'Punkte Teilnahme': TextEditingController(text: '1'),
    'Punkte je gewonnenem Set': TextEditingController(text: '1'),
    'Punkte Platz 1': TextEditingController(text: '10'),
    'Punkte Platz 2': TextEditingController(text: '6'),
    'Punkte Platz 3': TextEditingController(text: '3'),
    'Punkte je Bestleistung': TextEditingController(text: '1'),
  };
  bool _enableTiers = false;
  bool _requireMinimumParticipations = false;
  bool _allowDecayBelowStartRating = false;
  bool _absenceDecayEnabled = false;
  bool _inactivityDecayEnabled = false;
  bool _countUnassignedPlayers = false;
  bool _isDefaultForStatistics = false;
  bool _achievementsEnabled = false;
  Map<String, double> _achievementTargets = {};
  Map<String, double> _achievementParameters = {};
  Map<String, double> _achievementAlternativeTargets = {};
  bool _isCompleted = false;
  List<TextEditingController> _tierNames = [];
  List<TextEditingController> _tierMinimums = [];

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    final initialTiers = initial?.effectiveTierBands ?? EloTier.values;
    _tierNames = [
      for (final tier in initialTiers) TextEditingController(text: tier.name),
    ];
    _tierMinimums = [
      for (final tier in initialTiers)
        TextEditingController(text: '${tier.minElo}'),
    ];
    if (initial == null) return;
    _name.text = initial.name;
    _type = initial.type;
    _enableTiers = initial.enableTiers;
    _requireMinimumParticipations = initial.requireMinimumParticipations;
    _minimumParticipations.text = '${initial.minimumParticipations}';
    _allowDecayBelowStartRating = initial.allowDecayBelowStartRating;
    _absenceDecayEnabled = initial.absenceDecayEnabled;
    _absenceDecayPoints.text = '${initial.absenceDecayPoints}';
    _inactivityDecayEnabled = initial.inactivityDecayEnabled;
    _countUnassignedPlayers = initial.countUnassignedPlayers;
    _inactivityGraceTournaments.text = '${initial.inactivityGraceTournaments}';
    _inactivityDecayPoints.text = '${initial.inactivityDecayPoints}';
    _isDefaultForStatistics = initial.isDefaultForStatistics;
    _achievementsEnabled = initial.achievementsEnabled;
    _achievementTargets = Map.of(initial.achievementTargets);
    _achievementParameters = Map.of(initial.achievementParameters);
    _achievementAlternativeTargets = Map.of(
      initial.achievementAlternativeTargets,
    );
    _isCompleted = initial.isCompleted;
    _fromDate =
        initial.validFromDate ??
        (initial.validFromYear == null
            ? null
            : DateTime(initial.validFromYear!, 1, 1));
    _toDate =
        initial.validToDate ??
        (initial.validToYear == null
            ? null
            : DateTime(initial.validToYear!, 12, 31));
    for (final entry in _numbers.entries) {
      final values = <String, int>{
        'Startwertung': initial.startRating,
        'K-Faktor Neu': initial.newPlayerK,
        'K-Faktor Normal': initial.normalPlayerK,
        'K-Faktor Pro': initial.proPlayerK,
        'Begegnungen bis Normal': initial.matchesBeforeNormal,
        'Pro-Teilnehmer ab Wertung': initial.proRatingThreshold,
        'Punkte Teilnahme': initial.participationPoints,
        'Punkte je gewonnenem Set': initial.setWinPoints,
        'Punkte Platz 1': initial.firstPlacePoints,
        'Punkte Platz 2': initial.secondPlacePoints,
        'Punkte Platz 3': initial.thirdPlacePoints,
        'Punkte je Bestleistung': initial.bestPerformancePoints,
      };
      entry.value.text = '${values[entry.key]}';
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _minimumParticipations.dispose();
    _absenceDecayPoints.dispose();
    _inactivityGraceTournaments.dispose();
    _inactivityDecayPoints.dispose();
    for (final controller in _tierNames) {
      controller.dispose();
    }
    for (final controller in _tierMinimums) {
      controller.dispose();
    }
    for (final controller in _numbers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _nonNegativeIntegerValidator(String? value) {
    final parsed = int.tryParse((value ?? '').trim());
    return parsed == null || parsed < 0
        ? 'Bitte eine nicht negative ganze Zahl eingeben.'
        : null;
  }

  int _value(String label) => int.tryParse(_numbers[label]!.text.trim()) ?? 0;

  Future<void> _pickDate({required bool start}) async {
    final current = start ? _fromDate : _toDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: DateTime(1980),
      lastDate: DateTime(2100),
      helpText: start ? 'Gültig ab Datum' : 'Gültig bis Datum',
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _fromDate = picked;
      } else {
        _toDate = picked;
      }
      if (_fromDate != null &&
          _toDate != null &&
          _toDate!.isBefore(_fromDate!)) {
        _dateError = 'Das Enddatum darf nicht vor dem Startdatum liegen.';
      } else {
        _dateError = null;
      }
    });
  }

  Future<void> _adjustAchievementTargets() async {
    final targets = await showDialog<AchievementTargetValues>(
      context: context,
      builder: (_) => AchievementTargetDialog(
        targets: _achievementTargets,
        parameters: _achievementParameters,
        alternativeTargets: _achievementAlternativeTargets,
      ),
    );
    if (targets != null && mounted) {
      setState(() {
        _achievementTargets = targets.primary;
        _achievementParameters = targets.parameters;
        _achievementAlternativeTargets = targets.alternative;
      });
    }
  }

  void _submit() {
    setState(() {
      if (_fromDate != null &&
          _toDate != null &&
          _toDate!.isBefore(_fromDate!)) {
        _dateError = 'Das Enddatum darf nicht vor dem Startdatum liegen.';
      } else {
        _dateError = null;
      }
    });
    if (!_formKey.currentState!.validate() ||
        _dateError != null ||
        !_validateTierBands()) {
      return;
    }

    Navigator.pop(
      context,
      LocalRanking(
        id:
            widget.initial?.id ??
            DateTime.now().microsecondsSinceEpoch.toString(),
        name: _name.text.trim(),
        type: _type,
        startRating: _value('Startwertung'),
        newPlayerK: _value('K-Faktor Neu'),
        normalPlayerK: _value('K-Faktor Normal'),
        proPlayerK: _value('K-Faktor Pro'),
        matchesBeforeNormal: _value('Begegnungen bis Normal'),
        proRatingThreshold: _value('Pro-Teilnehmer ab Wertung'),
        participationPoints: _value('Punkte Teilnahme'),
        setWinPoints: _value('Punkte je gewonnenem Set'),
        firstPlacePoints: _value('Punkte Platz 1'),
        secondPlacePoints: _value('Punkte Platz 2'),
        thirdPlacePoints: _value('Punkte Platz 3'),
        bestPerformancePoints: _value('Punkte je Bestleistung'),
        validFromYear: _fromDate?.year,
        validToYear: _toDate?.year,
        validFromDate: _fromDate,
        validToDate: _toDate,
        enableTiers: _enableTiers,
        tierBands: _tierBandsFromInputs(),
        requireMinimumParticipations: _requireMinimumParticipations,
        minimumParticipations:
            int.tryParse(_minimumParticipations.text.trim()) ?? 1,
        allowDecayBelowStartRating: _allowDecayBelowStartRating,
        absenceDecayEnabled: _absenceDecayEnabled,
        absenceDecayPoints: int.tryParse(_absenceDecayPoints.text.trim()) ?? 0,
        inactivityDecayEnabled: _inactivityDecayEnabled,
        inactivityGraceTournaments:
            int.tryParse(_inactivityGraceTournaments.text.trim()) ?? 0,
        inactivityDecayPoints:
            int.tryParse(_inactivityDecayPoints.text.trim()) ?? 0,
        countUnassignedPlayers: _countUnassignedPlayers,
        isDefaultForStatistics: _isDefaultForStatistics,
        achievementsEnabled: _achievementsEnabled,
        achievementTargets: _achievementTargets,
        achievementParameters: _achievementParameters,
        achievementAlternativeTargets: _achievementAlternativeTargets,
        isCompleted: _isCompleted,
      ),
    );
  }

  List<EloTier> _tierBandsFromInputs() {
    final tiers = [
      for (var index = 0; index < _tierNames.length; index++)
        EloTier.styled(
          name: _tierNames[index].text.trim(),
          minElo: int.tryParse(_tierMinimums[index].text.trim()) ?? 0,
          index: index,
        ),
    ]..sort((left, right) => right.minElo.compareTo(left.minElo));
    return tiers;
  }

  bool _validateTierBands() {
    if (!_enableTiers) return true;
    final tiers = _tierBandsFromInputs();
    final valid =
        tiers.isNotEmpty &&
        tiers.last.minElo == 0 &&
        tiers.every((tier) => tier.name.isNotEmpty && tier.minElo >= 0) &&
        tiers.map((tier) => tier.minElo).toSet().length == tiers.length;
    if (!valid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bitte eindeutige Elo-Untergrenzen ab 0 und Namen für alle Tiers eingeben.',
          ),
        ),
      );
    }
    return valid;
  }

  void _addTierBand() {
    final highest = _tierBandsFromInputs().firstOrNull?.minElo ?? 0;
    setState(() {
      _tierNames.insert(0, TextEditingController(text: 'Neues Tier'));
      _tierMinimums.insert(0, TextEditingController(text: '${highest + 100}'));
    });
  }

  void _removeTierBand(int index) {
    if (_tierNames.length <= 1) return;
    setState(() {
      _tierNames.removeAt(index).dispose();
      _tierMinimums.removeAt(index).dispose();
    });
  }

  String _tierBandSummary() {
    final tiers = _tierBandsFromInputs();
    return [
      for (var index = 0; index < tiers.length; index++)
        '${tiers[index].name} '
            '${index == 0 ? 'ab ${tiers[index].minElo}' : '${tiers[index].minElo}–${tiers[index - 1].minElo - 1}'} Elo',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.initial == null ? 'Rangliste erstellen' : 'Rangliste bearbeiten',
    ),
    scrollable: true,
    content: SizedBox(
      width: 480,
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_dateError != null)
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _dateError!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onErrorContainer,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            TextFormField(
              controller: _name,
              autofocus: widget.initial == null,
              maxLength: 80,
              buildCounter:
                  (
                    _, {
                    required currentLength,
                    required isFocused,
                    maxLength,
                  }) => null,
              decoration: const InputDecoration(
                labelText: 'Name der Rangliste',
                hintText: 'z. B. DC Unzenberg 2026',
                border: OutlineInputBorder(),
              ),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? 'Bitte einen Namen eingeben.'
                  : null,
            ),
            const SizedBox(height: 20),
            Text(
              'Gültigkeitszeitraum (optional)',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Ohne Angabe gelten alle Turniere.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).hintColor,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _pickDate(start: true),
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: Text(
                    _fromDate == null
                        ? 'Startdatum wählen'
                        : 'Ab ${_fromDate!.day.toString().padLeft(2, '0')}.${_fromDate!.month.toString().padLeft(2, '0')}.${_fromDate!.year}',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _pickDate(start: false),
                  icon: const Icon(Icons.event, size: 18),
                  label: Text(
                    _toDate == null
                        ? 'Enddatum wählen'
                        : 'Bis ${_toDate!.day.toString().padLeft(2, '0')}.${_toDate!.month.toString().padLeft(2, '0')}.${_toDate!.year}',
                  ),
                ),
                if (_fromDate != null || _toDate != null)
                  TextButton.icon(
                    onPressed: () => setState(() {
                      _fromDate = null;
                      _toDate = null;
                      _dateError = null;
                    }),
                    icon: const Icon(Icons.clear, size: 18),
                    label: const Text('Zurücksetzen'),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              'Wertungsmodus',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<RankingType>(
              initialValue: _type,
              decoration: const InputDecoration(
                labelText: 'Typ',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: RankingType.elo,
                  child: Text('Klassische Elo-Rangliste'),
                ),
                DropdownMenuItem(
                  value: RankingType.series,
                  child: Text('Turnierserie mit Punkten'),
                ),
              ],
              onChanged: (value) =>
                  setState(() => _type = value ?? RankingType.elo),
            ),
            const SizedBox(height: 20),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(left: 12, top: 8),
              title: Text(
                _type == RankingType.elo ? 'ELO-Parameter' : 'Punkte-Parameter',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
              children: [
                for (final entry in _numbers.entries)
                  if (_type == RankingType.elo
                      ? entry.key.startsWith('Start') ||
                            entry.key.startsWith('K-Faktor') ||
                            entry.key.startsWith('Begegnungen') ||
                            entry.key.startsWith('Pro-Teilnehmer')
                      : entry.key.startsWith('Punkte'))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: TextFormField(
                        controller: entry.value,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: entry.key,
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        validator: (value) =>
                            int.tryParse((value ?? '').trim()) == null
                            ? 'Bitte eine ganze Zahl eingeben.'
                            : null,
                      ),
                    ),
              ],
            ),
            if (_type == RankingType.elo) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Begegnungen mit lokalen Teilnehmern werten'),
                subtitle: const Text(
                  'Nicht zugeordnete Teilnehmer starten je Turnier mit 1000 Elo. Ihre Wertung wird nur innerhalb dieses Turniers fortgeschrieben; Mitglieder dieser Rangliste behalten ihre Elo.',
                ),
                value: _countUnassignedPlayers,
                onChanged: (value) =>
                    setState(() => _countUnassignedPlayers = value),
              ),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(left: 12, top: 8),
                title: Text(
                  'Automatischer Verfall',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Verfall unter der Startwertung erlauben',
                    ),
                    subtitle: const Text(
                      'Wenn deaktiviert, kann Inaktivitätsverfall die Wertung nicht unter den Startwert senken.',
                    ),
                    value: _allowDecayBelowStartRating,
                    onChanged: (value) =>
                        setState(() => _allowDecayBelowStartRating = value),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Punkteverlust bei verpassten Turnieren'),
                    subtitle: const Text(
                      'Der Verlust wird unter den teilnehmenden Mitgliedern dieser Rangliste verteilt.',
                    ),
                    value: _absenceDecayEnabled,
                    onChanged: (value) =>
                        setState(() => _absenceDecayEnabled = value),
                  ),
                  if (_absenceDecayEnabled)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: TextFormField(
                        controller: _absenceDecayPoints,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Punkte je verpasstem Turnier',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        validator: _nonNegativeIntegerValidator,
                      ),
                    ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Zusätzlicher Verlust bei längerer Inaktivität',
                    ),
                    subtitle: const Text(
                      'Nach der Schonfrist wird für jedes weitere verpasste Turnier ein zusätzlicher Verlust verteilt.',
                    ),
                    value: _inactivityDecayEnabled,
                    onChanged: (value) =>
                        setState(() => _inactivityDecayEnabled = value),
                  ),
                  if (_inactivityDecayEnabled) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: TextFormField(
                        controller: _inactivityGraceTournaments,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Schonfrist: verpasste Turniere',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        validator: _nonNegativeIntegerValidator,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: TextFormField(
                        controller: _inactivityDecayPoints,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Zusätzliche Punkte je Turnier danach',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        validator: _nonNegativeIntegerValidator,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Auf- & Abstiegssystem (Elo-Tiers)'),
                subtitle: Text(_tierBandSummary()),
                value: _enableTiers,
                onChanged: (val) => setState(() => _enableTiers = val),
              ),
              if (_enableTiers) ...[
                for (var index = 0; index < _tierNames.length; index++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextFormField(
                            controller: _tierNames[index],
                            decoration: InputDecoration(
                              labelText: 'Tier ${index + 1}',
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                            validator: (value) => (value ?? '').trim().isEmpty
                                ? 'Bitte benennen.'
                                : null,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: _tierMinimums[index],
                            keyboardType: TextInputType.number,
                            enabled: index != _tierMinimums.length - 1,
                            decoration: InputDecoration(
                              labelText: index == _tierMinimums.length - 1
                                  ? 'Ab 0 Elo'
                                  : 'Ab Elo',
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                            validator: (value) {
                              if (index == _tierMinimums.length - 1) {
                                return null;
                              }
                              final minimum = int.tryParse(
                                (value ?? '').trim(),
                              );
                              return minimum == null || minimum < 1
                                  ? 'Mindestens 1'
                                  : null;
                            },
                          ),
                        ),
                        IconButton(
                          tooltip: 'Tier entfernen',
                          onPressed: _tierNames.length <= 1
                              ? null
                              : () => _removeTierBand(index),
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                      ],
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _addTierBand,
                    icon: const Icon(Icons.add),
                    label: const Text('Tier hinzufügen'),
                  ),
                ),
              ],
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Errungenschaften für diese Rangliste aktivieren',
              ),
              value: _achievementsEnabled,
              onChanged: (value) =>
                  setState(() => _achievementsEnabled = value),
            ),
            if (_achievementsEnabled)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OutlinedButton.icon(
                      key: const ValueKey('adjust-achievement-targets'),
                      onPressed: _adjustAchievementTargets,
                      icon: const Icon(Icons.tune),
                      label: const Text('Werte anpassen'),
                    ),
                    Text(
                      _achievementTargets.isEmpty &&
                              _achievementParameters.isEmpty &&
                              _achievementAlternativeTargets.isEmpty
                          ? 'Es gelten die Standardwerte.'
                          : '${_achievementTargets.length + _achievementParameters.length + _achievementAlternativeTargets.length} eigene Werte; '
                                'Änderungen werden mit der Rangliste gespeichert.',
                    ),
                  ],
                ),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Teilnehmer erst ab X Turnierteilnahmen werten',
              ),
              subtitle: const Text(
                'Begegnungen eines Teilnehmers werden erst berücksichtigt, wenn diese Mindestanzahl erreicht ist.',
              ),
              value: _requireMinimumParticipations,
              onChanged: (value) =>
                  setState(() => _requireMinimumParticipations = value),
            ),
            if (_requireMinimumParticipations)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: TextFormField(
                  controller: _minimumParticipations,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Mindestens teilgenommene Turniere',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  validator: (value) {
                    final count = int.tryParse((value ?? '').trim());
                    return count == null || count < 1
                        ? 'Bitte mindestens 1 Turnier eingeben.'
                        : null;
                  },
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Abbrechen'),
      ),
      FilledButton(
        onPressed: _submit,
        child: Text(
          widget.initial == null ? 'Rangliste erstellen' : 'Speichern',
        ),
      ),
    ],
  );
}

class _RankingTournamentsPage extends StatefulWidget {
  const _RankingTournamentsPage({required this.ranking});
  final LocalRanking ranking;
  @override
  State<_RankingTournamentsPage> createState() =>
      _RankingTournamentsPageState();
}

class _RankingTournamentsPageState extends State<_RankingTournamentsPage> {
  final _storage = TournamentStorage();
  // ignore: prefer_final_fields
  late final Future<List<CreatedTournament>> _future = _storage
      .loadTournaments();
  final Set<String> _selected = {};
  bool _ready = false, _saving = false;

  Future<void> _save(List<CreatedTournament> tournaments) async {
    setState(() => _saving = true);
    try {
      for (final tournament in tournaments) {
        final ids = _selected.contains(tournament.id)
            ? [widget.ranking.id]
            : tournament.rankingIds
                  .where((id) => id != widget.ranking.id)
                  .toList();
        if (ids.toSet().containsAll(tournament.rankingIds) &&
            tournament.rankingIds.toSet().containsAll(ids)) {
          continue;
        }
        await _storage.saveTournament(
          CreatedTournament.fromJson({
            ...tournament.toJson(),
            'countsForRanking': ids.isNotEmpty,
            'rankingIds': ids,
          }),
        );
      }
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('Turniere · ${widget.ranking.name}'),
      actions: [
        TextButton.icon(
          onPressed: _saving
              ? null
              : () async {
                  final data = await _future;
                  if (mounted) _save(data);
                },
          icon: const Icon(Icons.save_outlined),
          label: const Text('Speichern'),
        ),
      ],
    ),
    body: FutureBuilder<List<CreatedTournament>>(
      future: _future,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final tournaments = snapshot.data!
            .where(
              (tournament) =>
                  !tournament.countsForRanking ||
                  tournament.rankingIds.isEmpty ||
                  tournament.rankingIds.length == 1 &&
                      tournament.rankingIds.single == widget.ranking.id,
            )
            .toList();
        if (!_ready) {
          for (final t in tournaments) {
            if (t.countsForRanking &&
                t.rankingIds.contains(widget.ranking.id)) {
              _selected.add(t.id);
            }
          }
          _ready = true;
        }
        return AdaptiveContentList(
          children: [
            Text(
              'Ranglistenturniere zuweisen',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const Text(
              'Bei Elo zählen nur Begegnungen, bei denen beide zugewiesenen Teilnehmer Mitglieder dieser Rangliste sind.',
            ),
            if (tournaments.isEmpty)
              const Text('Noch keine Turniere vorhanden.'),
            for (final tournament in tournaments)
              CheckboxListTile(
                value: _selected.contains(tournament.id),
                title: Text(tournament.name),
                subtitle: Text(
                  (tournament.tournamentDate ??
                          tournament.finishedAt ??
                          tournament.createdAt)
                      .toLocal()
                      .toString()
                      .split(' ')
                      .first,
                ),
                onChanged: (checked) => setState(() {
                  checked == true
                      ? _selected.add(tournament.id)
                      : _selected.remove(tournament.id);
                }),
              ),
          ],
        );
      },
    ),
  );
}

class _RankingPlayersPage extends StatefulWidget {
  const _RankingPlayersPage({required this.database, required this.ranking});
  final LocalAppDatabase database;
  final LocalRanking ranking;

  @override
  State<_RankingPlayersPage> createState() => _RankingPlayersPageState();
}

class _RankingPlayersPageState extends State<_RankingPlayersPage> {
  // ignore: prefer_final_fields
  late Future<(List<PlayerProfile>, List<String>)> _load = _loadData();
  final Set<String> _selected = {};
  bool _initialized = false;
  bool _saving = false;

  Future<(List<PlayerProfile>, List<String>)> _loadData() async => (
    await widget.database.loadPlayerProfiles(),
    await widget.database.loadRankingPlayerIds(widget.ranking.id),
  );

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.database.setRankingPlayers(widget.ranking.id, _selected);
      if (mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.ranking.name),
      actions: [
        TextButton.icon(
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.save_outlined),
          label: const Text('Speichern'),
        ),
      ],
    ),
    body: FutureBuilder<(List<PlayerProfile>, List<String>)>(
      future: _load,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final (players, assigned) = snapshot.data!;
        if (!_initialized) {
          _selected.addAll(assigned);
          _initialized = true;
        }
        return AdaptiveContentList(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Teilnehmer zuweisen',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const Text(
              'Nur zugewiesene Teilnehmer zählen in dieser Rangliste. Bei Elo werden Begegnungen nur gewertet, wenn beide Teilnehmer Mitglied sind.',
            ),
            if (players.isEmpty)
              const Card(
                child: ListTile(
                  title: Text('Lege zuerst Teilnehmer im Hauptmenü an.'),
                ),
              ),
            for (final player in players)
              CheckboxListTile(
                value: _selected.contains(player.id),
                title: Text(player.displayName),
                onChanged: (checked) => setState(() {
                  if (checked == true) {
                    _selected.add(player.id);
                  } else {
                    _selected.remove(player.id);
                  }
                }),
              ),
          ],
        );
      },
    ),
  );
}

class LocalRankingStandingsPage extends StatefulWidget {
  const LocalRankingStandingsPage({
    super.key,
    required this.database,
    required this.ranking,
    this.onOpenTournament,
  });

  final LocalAppDatabase database;
  final LocalRanking ranking;
  final void Function(String tournamentId)? onOpenTournament;

  @override
  State<LocalRankingStandingsPage> createState() =>
      _LocalRankingStandingsPageState();
}

class _LocalRankingStandingsPageState extends State<LocalRankingStandingsPage> {
  late Future<LocalEloSnapshot> _snapshot = _calculate();
  bool _exporting = false;

  Future<LocalEloSnapshot> _calculate() => LocalRankingEloService(
    database: widget.database,
  ).calculate(widget.ranking);

  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      final colorScheme = Theme.of(context).colorScheme;
      final snapshot = await _snapshot;
      if (!mounted) return;
      final bytes = await const RankingStandingsImageGenerator().generatePng(
        ranking: widget.ranking,
        snapshot: snapshot,
        colorScheme: colorScheme,
      );
      if (!mounted) return;
      await exportPngImage(
        context,
        bytes: bytes,
        fileName: 'rangliste-${widget.ranking.id}.png',
        successMessage: 'Ranglisten-Grafik erfolgreich exportiert.',
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ranglisten-Grafik fehlgeschlagen: $error'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.ranking.name),
      actions: [
        IconButton(
          tooltip: 'Ranglisten-Grafik hochkant exportieren',
          onPressed: _exporting ? null : _export,
          icon: _exporting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.image_outlined),
        ),
        IconButton(
          tooltip: 'Rangliste aktualisieren',
          onPressed: () => setState(() => _snapshot = _calculate()),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<LocalEloSnapshot>(
      future: _snapshot,
      builder: (context, snapshot) => AdaptiveContentList(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Aktueller Stand',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          if (snapshot.connectionState == ConnectionState.waiting)
            const LinearProgressIndicator(),
          if (snapshot.hasError)
            Text(
              'Ranglistenstand konnte nicht berechnet werden: ${snapshot.error}',
            ),
          if (snapshot.data case final entries?) ...[
            const Text(
              'Elo wird chronologisch aus abgeschlossenen Turnierspielen berechnet. Nur zugewiesene Teilnehmer und für diese Rangliste markierte Turniere zählen.',
            ),
            for (var i = 0; i < entries.allMembers.length; i++)
              _buildRankingMemberCard(context, entries, i),
            if (entries.allMembers.isEmpty)
              const Card(
                child: ListTile(
                  title: Text('Noch keine gewerteten Ergebnisse.'),
                  subtitle: Text(
                    'Teilnehmer zuweisen und ein Turnier für diese Rangliste markieren.',
                  ),
                ),
              ),
          ],
        ],
      ),
    ),
  );

  Widget _buildRankingMemberCard(
    BuildContext context,
    LocalEloSnapshot snapshot,
    int index,
  ) {
    final player = snapshot.allMembers[index];
    final hypothetical = snapshot.isHypothetical(player.id);
    final muted = hypothetical ? Theme.of(context).disabledColor : null;
    final strike = hypothetical
        ? TextDecoration.lineThrough
        : TextDecoration.none;
    return Card(
      child: ListTile(
        key: ValueKey(
          hypothetical
              ? 'ranking-hypothetical-${player.id}'
              : 'ranking-member-${player.id}',
        ),
        leading: CircleAvatar(
          child: Text(
            hypothetical
                ? '-'
                : '${snapshot.allMembers.take(index + 1).where((p) => !snapshot.isHypothetical(p.id)).length}',
          ),
        ),
        title: Row(
          children: [
            Flexible(
              child: Tooltip(
                message: hypothetical
                    ? 'Unter der Teilnahme-Schwelle – Wert hypothetisch.'
                    : '',
                child: Text(
                  player.name,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: muted,
                    decoration: strike,
                  ),
                ),
              ),
            ),
            if (widget.ranking.enableTiers) ...[
              const SizedBox(width: 8),
              _TierBadge(
                tier: EloTier.fromElo(
                  player.rating,
                  tiers: widget.ranking.effectiveTierBands,
                ),
              ),
            ],
          ],
        ),
        subtitle: Text(
          hypothetical
              ? 'Hypothetischer Wert · unter der Teilnahme-Schwelle'
              : '${player.matches} gewertete Matches · ${player.wins} Siege · ${player.losses} Niederlagen',
          style: TextStyle(color: muted),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${player.rating} Elo',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: muted,
                decoration: strike,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, size: 20),
          ],
        ),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => PlayerEloHistoryPage(
                player: player,
                rankingName: widget.ranking.name,
                history:
                    (hypothetical
                        ? snapshot.hypotheticalHistory[player.id]
                        : snapshot.history[player.id]) ??
                    const [],
                enableTiers: widget.ranking.enableTiers,
                tierBands: widget.ranking.effectiveTierBands,
                onOpenTournament: widget.onOpenTournament,
              ),
            ),
          );
        },
      ),
    );
  }
}

class LocalRankingSeriesStandingsPage extends StatefulWidget {
  const LocalRankingSeriesStandingsPage({
    super.key,
    required this.database,
    required this.ranking,
  });

  final LocalAppDatabase database;
  final LocalRanking ranking;

  @override
  State<LocalRankingSeriesStandingsPage> createState() =>
      _LocalRankingSeriesStandingsPageState();
}

class _LocalRankingSeriesStandingsPageState
    extends State<LocalRankingSeriesStandingsPage> {
  late Future<List<LocalSeriesEntry>> _entries = _calculate();
  bool _exporting = false;

  Future<List<LocalSeriesEntry>> _calculate() => LocalRankingSeriesService(
    database: widget.database,
  ).calculate(widget.ranking);

  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      final colorScheme = Theme.of(context).colorScheme;
      final entries = await _entries;
      if (!mounted) return;
      final rows = [
        for (var index = 0; index < entries.length; index++)
          RankingStandingImageRow(
            name: '${index + 1}. ${entries[index].player.displayName}',
            value: '${entries[index].points} Punkte',
            details:
                '${entries[index].participations} Teilnahmen · ${entries[index].setsWon} Sets · ${entries[index].bestPerformances} Bestleistungen',
          ),
      ];
      final bytes = await const RankingStandingsImageGenerator().generateRows(
        title: widget.ranking.name,
        subtitle: 'Ranglistenstand · ${entries.length} Teilnehmer',
        rows: rows,
        colorScheme: colorScheme,
      );
      if (!mounted) return;
      await exportPngImage(
        context,
        bytes: bytes,
        fileName: 'rangliste-${widget.ranking.id}.png',
        successMessage: 'Ranglisten-Grafik erfolgreich exportiert.',
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ranglisten-Grafik fehlgeschlagen: $error'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.ranking.name),
      actions: [
        IconButton(
          tooltip: 'Ranglisten-Grafik hochkant exportieren',
          onPressed: _exporting ? null : _export,
          icon: _exporting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.image_outlined),
        ),
        IconButton(
          tooltip: 'Rangliste aktualisieren',
          onPressed: () => setState(() => _entries = _calculate()),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<List<LocalSeriesEntry>>(
      future: _entries,
      builder: (context, snapshot) => AdaptiveContentList(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Serienwertung',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          Text(
            'Teilnahme: ${widget.ranking.participationPoints} P. · gewonnenes Set: ${widget.ranking.setWinPoints} P. · Platz 1/2/3: ${widget.ranking.firstPlacePoints}/${widget.ranking.secondPlacePoints}/${widget.ranking.thirdPlacePoints} P.',
          ),
          if (snapshot.connectionState == ConnectionState.waiting)
            const LinearProgressIndicator(),
          if (snapshot.hasError)
            Text(
              'Serienwertung konnte nicht berechnet werden: ${snapshot.error}',
            ),
          if (snapshot.hasData) ...[
            const Text(
              'Erfasste Bestleistungen zählen mit den eingestellten Punkten zur Serienwertung.',
            ),
            for (var i = 0; i < snapshot.data!.length; i++)
              Card(
                child: ListTile(
                  leading: CircleAvatar(child: Text('${i + 1}')),
                  title: Text(snapshot.data![i].player.displayName),
                  subtitle: Text(
                    '${snapshot.data![i].participations} Teilnahmen · ${snapshot.data![i].setsWon} gewonnene Sets · ${snapshot.data![i].bestPerformances} Bestleistungen · Plätze 1/2/3: ${snapshot.data![i].firstPlaces}/${snapshot.data![i].secondPlaces}/${snapshot.data![i].thirdPlaces}',
                  ),
                  trailing: Text(
                    '${snapshot.data![i].points} P.',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
          ],
        ],
      ),
    ),
  );
}

class PlayerEloHistoryPage extends StatelessWidget {
  const PlayerEloHistoryPage({
    super.key,
    required this.player,
    required this.rankingName,
    required this.history,
    this.enableTiers = false,
    this.tierBands = EloTier.values,
    this.onOpenTournament,
  });

  final LocalEloPlayer player;
  final String rankingName;
  final List<LocalEloHistoryItem> history;
  final bool enableTiers;
  final List<EloTier> tierBands;
  final void Function(String tournamentId)? onOpenTournament;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final orderedHistory = history.toList()
      ..sort((a, b) {
        final time = a.playedAt.compareTo(b.playedAt);
        if (time != 0) return time;
        final tournament = a.tournamentId.compareTo(b.tournamentId);
        if (tournament != 0) return tournament;
        final matchIndex = a.matchIndex.compareTo(b.matchIndex);
        if (matchIndex != 0) return matchIndex;
        final reason = (a.decayReason?.index ?? -1).compareTo(
          b.decayReason?.index ?? -1,
        );
        return reason != 0 ? reason : a.ratingAfter.compareTo(b.ratingAfter);
      });
    final tournamentGroups = <_TournamentEloGroup>[];
    for (final item in orderedHistory) {
      if (tournamentGroups.isNotEmpty &&
          tournamentGroups.last.tournamentId == item.tournamentId) {
        tournamentGroups.last.matches.add(item);
      } else {
        final group = _TournamentEloGroup(
          tournamentId: item.tournamentId,
          tournamentName: item.tournamentName,
          playedAt: item.playedAt,
        );
        group.matches.add(item);
        tournamentGroups.add(group);
      }
    }
    final reversedGroups = tournamentGroups.reversed.toList();
    final trajectory = _eloTrajectory(history);
    final decayHistory = orderedHistory
        .where((item) => item.decayReason != null)
        .toList();
    final missedTournamentLoss = decayHistory
        .where(
          (item) =>
              item.decayReason == LocalEloDecayReason.missedTournament &&
              item.delta < 0,
        )
        .fold<int>(0, (total, item) => total - item.delta);
    final inactivityLoss = decayHistory
        .where(
          (item) =>
              item.decayReason == LocalEloDecayReason.extendedInactivity &&
              item.delta < 0,
        )
        .fold<int>(0, (total, item) => total - item.delta);
    final receivedBySource = <(String, LocalEloDecayReason), int>{};
    for (final item in decayHistory.where((item) => item.delta > 0)) {
      final reason = item.decayReason!;
      final sourceAndReason = (item.opponentName, reason);
      receivedBySource.update(
        sourceAndReason,
        (total) => total + item.delta,
        ifAbsent: () => item.delta,
      );
    }
    final receivedTotal = receivedBySource.values.fold<int>(
      0,
      (total, value) => total + value,
    );

    return Scaffold(
      appBar: AppBar(title: Text('Elo-Verlauf: ${player.name}')),
      body: SafeArea(
        child: AdaptiveContentList(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: theme.brightness == Brightness.dark
                  ? const Color(0xFF19394B)
                  : const Color(0xFFDCECF5),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Tooltip(
                      message: 'Teilnehmerprofil von ${player.name} öffnen',
                      child: TextButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => LocalPlayerStatisticsPage(
                              name: player.name,
                              profileIds: {player.id},
                            ),
                          ),
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: colorScheme.onPrimaryContainer,
                          alignment: Alignment.centerLeft,
                          padding: EdgeInsets.zero,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                player.name,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(Icons.open_in_new, size: 18),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Rangliste: $rankingName',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        _StatChip(
                          label: 'Aktuelle Wertung',
                          value: '${player.rating} Elo',
                          icon: Icons.trending_up,
                        ),
                        if (enableTiers)
                          _StatChip(
                            label: 'Liga / Tier',
                            value: EloTier.fromElo(
                              player.rating,
                              tiers: tierBands,
                            ).name,
                            icon: EloTier.fromElo(
                              player.rating,
                              tiers: tierBands,
                            ).icon,
                          ),
                        _StatChip(
                          label: 'Matches',
                          value:
                              '${player.matches} (${player.wins}S / ${player.losses}N)',
                          icon: Icons.sports_score,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (decayHistory.isNotEmpty) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Punkte durch Turnierabwesenheit und Inaktivität',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _StatChip(
                            label: 'Verlust gesamt',
                            value:
                                '${missedTournamentLoss + inactivityLoss} Elo',
                            icon: Icons.trending_down,
                          ),
                          _StatChip(
                            label: 'Turnier verpasst',
                            value: '$missedTournamentLoss Elo',
                            icon: Icons.event_busy,
                          ),
                          _StatChip(
                            label: 'Längere Inaktivität',
                            value: '$inactivityLoss Elo',
                            icon: Icons.hourglass_bottom,
                          ),
                          if (receivedTotal > 0)
                            _StatChip(
                              label: 'Aus Abwesenheiten erhalten',
                              value: '+$receivedTotal Elo',
                              icon: Icons.trending_up,
                            ),
                        ],
                      ),
                      if (receivedBySource.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Erhaltene Punkte nach Verursacher',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        for (final entry in receivedBySource.entries)
                          Text(
                            '+${entry.value} Elo, weil ${entry.key.$1} '
                            '${_decayReasonCause(entry.key.$2)}',
                          ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (trajectory.length > 1) ...[
              Text(
                'Elo-Entwicklung im Jahresverlauf',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      EloTrajectoryChart(
                        points: trajectory,
                        color: appAccentColor(context),
                        gridColor: colorScheme.outlineVariant,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          Text(
                            '${trajectory.first.rating} → ${trajectory.last.rating} Elo',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Text(
              'Turnier- und Spielverlauf',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            if (reversedGroups.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Noch keine gewerteten Begegnungen in dieser Rangliste.',
                  ),
                ),
              ),
            for (final group in reversedGroups)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ExpansionTile(
                  key: PageStorageKey('elo-group-${group.tournamentId}'),
                  leading: CircleAvatar(
                    backgroundColor: group.totalDelta > 0
                        ? Colors.green.shade100
                        : group.totalDelta < 0
                        ? Colors.red.shade100
                        : colorScheme.surfaceContainerHighest,
                    child: Icon(
                      group.totalDelta > 0
                          ? Icons.arrow_upward
                          : group.totalDelta < 0
                          ? Icons.arrow_downward
                          : Icons.remove,
                      color: group.totalDelta > 0
                          ? Colors.green.shade800
                          : group.totalDelta < 0
                          ? Colors.red.shade800
                          : colorScheme.onSurfaceVariant,
                      size: 20,
                    ),
                  ),
                  title: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group.tournamentName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      if (onOpenTournament != null)
                        TextButton(
                          key: ValueKey(
                            'open-tournament-${group.tournamentId}',
                          ),
                          style: TextButton.styleFrom(
                            alignment: Alignment.centerLeft,
                            padding: EdgeInsets.zero,
                          ),
                          onPressed: () =>
                              onOpenTournament!(group.tournamentId),
                          child: const Text('(Turnier öffnen)'),
                        ),
                    ],
                  ),
                  subtitle: Text(
                    '${group.playedAt.day}.${group.playedAt.month}.${group.playedAt.year} · ${group.wins} Siege · ${group.losses} Niederlagen${group.draws > 0 ? " · ${group.draws} Unentschieden" : ""}',
                    style: theme.textTheme.bodySmall,
                  ),
                  trailing: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: group.totalDelta > 0
                              ? Colors.green.shade100
                              : group.totalDelta < 0
                              ? Colors.red.shade100
                              : colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${group.totalDelta >= 0 ? "+" : ""}${group.totalDelta} Elo',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: group.totalDelta > 0
                                ? Colors.green.shade900
                                : group.totalDelta < 0
                                ? Colors.red.shade900
                                : colorScheme.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${group.ratingBefore} → ${group.ratingAfter} Elo',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  children: [
                    const Divider(height: 1),
                    for (final match in group.matches)
                      Builder(
                        builder: (context) {
                          final reason = match.decayReason;
                          final isDecay = reason != null;
                          final title = switch (reason) {
                            LocalEloDecayReason.missedTournament =>
                              match.delta > 0
                                  ? 'Punkte erhalten · Turnier verpasst'
                                  : 'Punkteverlust · Turnier verpasst',
                            LocalEloDecayReason.extendedInactivity =>
                              match.delta > 0
                                  ? 'Punkte erhalten · längere Inaktivität'
                                  : 'Punkteverlust · längere Inaktivität',
                            null => 'vs. ${match.opponentName}',
                          };
                          final explanation = switch (reason) {
                            LocalEloDecayReason.missedTournament =>
                              match.delta > 0
                                  ? 'Erhalten, weil ${match.opponentName} ein Turnier verpasst hat'
                                  : 'Eigener Verlust, weil ein Turnier verpasst wurde',
                            LocalEloDecayReason.extendedInactivity =>
                              match.delta > 0
                                  ? 'Erhalten, weil ${match.opponentName} nach '
                                        '${match.missedTournamentCount} verpassten Turnieren inaktiv war'
                                  : 'Eigener Verlust nach ${match.missedTournamentCount} '
                                        'verpassten Turnieren',
                            null => 'Ergebnis: ${match.score}',
                          };
                          return ListTile(
                            dense: true,
                            leading: Icon(
                              match.delta > 0
                                  ? Icons.check_circle_outline
                                  : match.delta < 0
                                  ? Icons.highlight_off
                                  : Icons.remove_circle_outline,
                              color: match.delta > 0
                                  ? Colors.green
                                  : match.delta < 0
                                  ? Colors.red
                                  : Colors.grey,
                              size: 20,
                            ),
                            title: Text(title),
                            subtitle: Text(
                              '$explanation · Elo: ${match.ratingBefore} → ${match.ratingAfter}'
                              '${isDecay ? '' : ' · Ergebnis: ${match.score}'}',
                            ),
                            trailing: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '${match.delta >= 0 ? "+" : ""}${match.delta}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                    color: match.delta > 0
                                        ? Colors.green.shade800
                                        : match.delta < 0
                                        ? Colors.red.shade800
                                        : Colors.grey.shade700,
                                  ),
                                ),
                                Text(
                                  '${match.ratingBefore} → ${match.ratingAfter}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

List<EloTrajectoryPoint> _eloTrajectory(List<LocalEloHistoryItem> history) {
  if (history.isEmpty) return const [];
  final ordered = history.toList()
    ..sort((a, b) {
      final time = a.playedAt.compareTo(b.playedAt);
      if (time != 0) return time;
      final tournament = a.tournamentId.compareTo(b.tournamentId);
      if (tournament != 0) return tournament;
      final matchIndex = a.matchIndex.compareTo(b.matchIndex);
      if (matchIndex != 0) return matchIndex;
      final reason = (a.decayReason?.index ?? -1).compareTo(
        b.decayReason?.index ?? -1,
      );
      return reason != 0 ? reason : a.ratingAfter.compareTo(b.ratingAfter);
    });
  final byTournament = <String, List<LocalEloHistoryItem>>{};
  for (final item in ordered) {
    (byTournament[item.tournamentId] ??= []).add(item);
  }
  final tournaments = byTournament.values.toList()
    ..sort((a, b) {
      final time = a.last.playedAt.compareTo(b.last.playedAt);
      return time != 0
          ? time
          : a.last.tournamentId.compareTo(b.last.tournamentId);
    });
  final first = ordered.first;
  return [
    EloTrajectoryPoint(
      playedAt: first.playedAt,
      tournamentName: 'Start',
      rating: first.ratingAfter - first.delta,
      delta: 0,
    ),
    for (final tournament in tournaments)
      EloTrajectoryPoint(
        playedAt: tournament.last.playedAt,
        tournamentName: tournament.last.tournamentName,
        rating: tournament.last.ratingAfter,
        delta: tournament.fold<int>(0, (sum, item) => sum + item.delta),
        breakdown: [
          for (final item in tournament.where(
            (item) => item.decayReason != null,
          ))
            if (item.delta < 0)
              '${_decayReasonLabel(item.decayReason!)}: ${item.delta} Elo'
                  '${item.decayReason == LocalEloDecayReason.extendedInactivity ? " nach ${item.missedTournamentCount} verpassten Turnieren" : ""}'
            else
              'Erhalten, weil ${item.opponentName} '
                  '${_decayReasonCause(item.decayReason!)}'
                  '${item.decayReason == LocalEloDecayReason.extendedInactivity ? " (${item.missedTournamentCount} verpasste Turniere)" : ""}: '
                  '+${item.delta} Elo',
        ],
      ),
  ];
}

String _decayReasonLabel(LocalEloDecayReason reason) => switch (reason) {
  LocalEloDecayReason.missedTournament => 'Turnier verpasst',
  LocalEloDecayReason.extendedInactivity => 'Längere Inaktivität',
};

String _decayReasonCause(LocalEloDecayReason reason) => switch (reason) {
  LocalEloDecayReason.missedTournament => 'ein Turnier verpasst hat',
  LocalEloDecayReason.extendedInactivity => 'länger inaktiv war',
};

class _TournamentEloGroup {
  _TournamentEloGroup({
    required this.tournamentId,
    required this.tournamentName,
    required this.playedAt,
  });

  final String tournamentId;
  final String tournamentName;
  final DateTime playedAt;
  final List<LocalEloHistoryItem> matches = [];

  int get totalDelta => matches.fold<int>(0, (sum, m) => sum + m.delta);
  int get ratingBefore => matches.isNotEmpty ? matches.first.ratingBefore : 0;
  int get ratingAfter => matches.isNotEmpty ? matches.last.ratingAfter : 0;
  int get wins => matches.where((m) => m.matchIndex >= 0 && m.delta > 0).length;
  int get losses =>
      matches.where((m) => m.matchIndex >= 0 && m.delta < 0).length;
  int get draws =>
      matches.where((m) => m.matchIndex >= 0 && m.delta == 0).length;
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth.clamp(0.0, 320.0).toDouble()
            : 320.0;
        return SizedBox(
          width: width,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(icon, size: 16, color: appAccentColor(context)),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        value,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TierBadge extends StatelessWidget {
  const _TierBadge({required this.tier});
  final EloTier tier;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: tier.color.withValues(alpha: 0.15),
        border: Border.all(color: tier.color, width: 1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(tier.icon, size: 13, color: tier.color),
          const SizedBox(width: 4),
          Text(
            tier.name,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: tier.color,
            ),
          ),
        ],
      ),
    );
  }
}
