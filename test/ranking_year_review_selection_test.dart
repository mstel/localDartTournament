import 'package:dart_tournament_manager/features/rankings/domain/local_ranking.dart';
import 'package:dart_tournament_manager/features/rankings/presentation/rankings_page.dart';
import 'package:dart_tournament_manager/features/statistics/domain/best_performance.dart';
import 'package:dart_tournament_manager/features/statistics/domain/player_monthly_performance.dart';
import 'package:dart_tournament_manager/features/statistics/domain/monthly_player_performance.dart';
import 'package:dart_tournament_manager/features/rankings/application/ranking_year_review_service.dart';
import 'package:dart_tournament_manager/features/tournaments/data/app_database.dart';
import 'package:dart_tournament_manager/features/tournaments/data/tournament_storage.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/imported_tournament_archive.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/statistics/presentation/widgets/player_performance_trend_chart.dart';
import 'package:dart_tournament_manager/features/statistics/presentation/player_statistics_page.dart';
import 'package:dart_tournament_manager/features/statistics/presentation/local_player_statistics_page.dart';
import 'package:dart_tournament_manager/features/statistics/presentation/widgets/player_performance_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _YearReviewDatabase extends LocalAppDatabase {
  _YearReviewDatabase({
    this.performance = const [],
    this.importedPerformance = const [],
    this.rankings = const [
      LocalRanking(id: 'other', name: 'Club 2025'),
      LocalRanking(
        id: 'default',
        name: 'DC Unzenberg 2026',
        isDefaultForStatistics: true,
      ),
    ],
  });

  final List<PlayerMonthlyPerformance> performance;
  final List<MonthlyPlayerPerformance> importedPerformance;
  final List<LocalRanking> rankings;

  @override
  Future<List<LocalRanking>> loadLocalRankings() async => rankings;

  @override
  Future<List<LocalRanking>> loadRankingsForPlayer(String playerId) async =>
      const [];

  @override
  Future<List<PlayerProfile>> loadPlayerProfiles() async => [
    PlayerProfile(
      id: 'player',
      displayName: 'Robin Teilnehmer',
      country: '',
      city: '',
      dartsSetupJson: '',
      createdAt: DateTime(2020),
      isActive: true,
    ),
    PlayerProfile(
      id: 'empty-player',
      displayName: 'Teilnehmer ohne Messwerte',
      country: '',
      city: '',
      dartsSetupJson: '',
      createdAt: DateTime(2020),
      isActive: true,
    ),
    PlayerProfile(
      id: 'monthly-player',
      displayName: 'Teilnehmer mit Vereinswerten',
      country: '',
      city: '',
      dartsSetupJson: '',
      createdAt: DateTime(2020),
      isActive: true,
    ),
  ];

  @override
  Future<List<String>> loadRankingPlayerIds(String rankingId) async =>
      rankingId == 'default'
      ? const ['player', 'empty-player', 'monthly-player']
      : const [];

  @override
  Future<List<PlayerMonthlyPerformance>> loadPlayerMonthlyPerformanceForPlayers(
    Set<String> playerIds, {
    int? year,
  }) async => [
    for (final entry in performance)
      if (playerIds.contains(entry.playerId) &&
          (year == null || entry.year == year))
        entry,
  ];

  @override
  Future<List<PlayerMonthlyPerformance>> loadPlayerMonthlyPerformance(
    String playerId, {
    int? year,
  }) async => [
    for (final entry in performance)
      if (entry.playerId == playerId && (year == null || entry.year == year))
        entry,
  ];

  @override
  Future<List<MonthlyPlayerPerformance>> loadMonthlyPlayerPerformances(
    Set<String> playerProfileIds, {
    int? year,
  }) async => [
    for (final entry in importedPerformance)
      if (playerProfileIds.contains(entry.playerProfileId) &&
          (year == null || int.parse(entry.month.substring(0, 4)) == year))
        entry,
  ];
}

class _YearReviewStorage extends TournamentStorage {
  _YearReviewStorage({this.tournaments = const []});

  final List<CreatedTournament> tournaments;

  @override
  Future<List<CreatedTournament>> loadTournaments() async => tournaments;

  @override
  Future<List<CreatedTournament>> loadTournamentsForRanking(
    String rankingId, {
    DateTime? from,
    DateTime? through,
  }) async => [
    for (final tournament in tournaments)
      if (tournament.rankingIds.contains(rankingId)) tournament,
  ];
}

CreatedTournament _convertedChallongeWithBestPerformance() {
  final player = TournamentPlayer(
    profileId: 'player',
    name: 'Robin Teilnehmer',
    isGenerated: false,
  );
  final opponent = TournamentPlayer(
    profileId: 'empty-player',
    name: 'Teilnehmer ohne Messwerte',
    isGenerated: false,
  );
  const performance = {
    'type': 'score180',
    'playerName': 'Robin Teilnehmer',
    'playerProfileId': 'player',
    'value': 180,
  };
  final match = GroupMatch(
    homePlayer: player,
    awayPlayer: opponent,
    round: 1,
    homeLegs: 3,
    awayLegs: 1,
    finishedAt: DateTime(2026, 2),
    bestPerformances: const [
      BestPerformance(
        type: BestPerformanceType.score180,
        playerName: 'Robin Teilnehmer',
        playerProfileId: 'player',
        value: 180,
      ),
    ],
  );
  return CreatedTournament(
    id: 'challonge-converted',
    name: 'Challonge converted',
    createdAt: DateTime(2026, 2),
    finishedAt: DateTime(2026, 2),
    players: [player, opponent],
    stages: const [],
    runStages: [
      GroupTournamentRunStage(
        name: 'Gruppe',
        groupPlayType: 'round_robin',
        groups: [
          TournamentGroup(
            name: 'A',
            playType: 'round_robin',
            players: [player, opponent],
            matches: [match],
          ),
        ],
        qualificationPlan: null,
        tieBreakers: const [],
      ),
    ],
    rankingIds: const ['default'],
    importedArchive: ImportedTournamentArchive(
      sourceId: 'source',
      url: 'https://challonge.com/example',
      mode: 'round robin',
      participants: const [
        {'id': '1', 'name': 'Robin Teilnehmer', 'profileId': 'player'},
        {
          'id': '2',
          'name': 'Teilnehmer ohne Messwerte',
          'profileId': 'empty-player',
        },
      ],
      matches: const [
        {
          'player1_id': '1',
          'player2_id': '2',
          'bestPerformances': [performance],
        },
      ],
      nativeValidation: const {'status': 'valid'},
    ),
  );
}

Future<void> _pumpBriefly(WidgetTester tester) async {
  for (var frame = 0; frame < 8; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('player statistics are searchable and alphabetically sorted', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: PlayerStatisticsPage(database: _YearReviewDatabase())),
    );
    await tester.pumpAndSettle();

    final robin = tester.getTopLeft(find.text('Robin Teilnehmer')).dy;
    final monthly = tester
        .getTopLeft(find.text('Teilnehmer mit Vereinswerten'))
        .dy;
    final empty = tester
        .getTopLeft(find.text('Teilnehmer ohne Messwerte'))
        .dy;
    expect(robin, lessThan(monthly));
    expect(monthly, lessThan(empty));

    await tester.enterText(find.byType(TextField), 'ohne');
    await tester.pumpAndSettle();
    expect(find.text('Teilnehmer ohne Messwerte'), findsOneWidget);
    expect(find.text('Robin Teilnehmer'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('monthly club totals count each match and leg once', () async {
    final review = await RankingYearReviewService(
      database: _YearReviewDatabase(
        performance: const [
          PlayerMonthlyPerformance(
            playerId: 'player',
            year: 2026,
            month: 1,
            matches: 4,
            weightedLegs: 12,
            scoring: 50,
          ),
          PlayerMonthlyPerformance(
            playerId: 'empty-player',
            year: 2026,
            month: 1,
            matches: 6,
            weightedLegs: 20,
            scoring: 60,
          ),
        ],
      ),
      tournamentStorage: _YearReviewStorage(),
    ).calculate(const LocalRanking(id: 'default', name: 'Club'), 2026);

    expect(review.monthlyClubPerformance, hasLength(1));
    expect(review.monthlyClubPerformance.single.matches, 5);
    expect(review.monthlyClubPerformance.single.weightedLegs, 16);
  });

  testWidgets('year review defaults to all rankings and follows chosen year', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: RankingYearReviewPage(
          database: _YearReviewDatabase(),
          tournamentStorage: _YearReviewStorage(),
        ),
      ),
    );
    await _pumpBriefly(tester);

    final rankingFieldFinder = find.byType(
      DropdownButtonFormField<LocalRanking?>,
    );
    final rankingField = tester.widget<DropdownButtonFormField<LocalRanking?>>(
      rankingFieldFinder,
    );
    final yearField = tester.widget<DropdownButtonFormField<int?>>(
      find.byType(DropdownButtonFormField<int?>),
    );

    expect(rankingField.initialValue, isNull);
    expect(yearField.initialValue, DateTime.now().year);
    expect(find.text('Jahr'), findsOneWidget);
    expect(
      tester.getBottomLeft(find.text('Jahr')).dy,
      lessThan(
        tester.getTopLeft(find.byType(DropdownButtonFormField<int?>)).dy,
      ),
    );
    await tester.tap(rankingFieldFinder);
    await _pumpBriefly(tester);
    await tester.tap(find.text('DC Unzenberg 2026').last);
    await _pumpBriefly(tester);
    expect(
      tester
          .widget<DropdownButtonFormField<int?>>(
            find.byType(DropdownButtonFormField<int?>),
          )
          .initialValue,
      2026,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('ranking year review lists monthly performance highs', (
    tester,
  ) async {
    final database = _YearReviewDatabase(
      importedPerformance: const [
        MonthlyPlayerPerformance(
          playerProfileId: 'monthly-player',
          sourcePlayerName: 'Teilnehmer mit Vereinswerten',
          month: '2026-01',
          threeDartAverage: 100,
          firstNineAverage: 60,
          legs: 20,
          matches: 7,
        ),
      ],
      performance: const [
        PlayerMonthlyPerformance(
          playerId: 'player',
          year: 2026,
          month: 1,
          weightedLegs: 10,
          scoring: 57.8,
          average: 94.2,
          checkoutRate: 66.7,
        ),
        PlayerMonthlyPerformance(
          playerId: 'monthly-player',
          year: 2026,
          month: 1,
          weightedLegs: 30,
          scoring: 40.2,
          average: 80,
          checkoutRate: 20.1,
        ),
        PlayerMonthlyPerformance(
          playerId: 'player',
          year: 2025,
          month: 12,
          weightedLegs: 10,
          scoring: 71.4,
          average: 102.6,
          checkoutRate: 88.8,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: RankingYearReviewPage(
          database: database,
          tournamentStorage: _YearReviewStorage(),
        ),
      ),
    );
    await _pumpBriefly(tester);

    expect(find.text('Höchster Average'), findsOneWidget);
    expect(find.text('Höchstes Scoring'), findsOneWidget);
    expect(find.text('Höchste Checkout-Quote'), findsOneWidget);
    expect(
      find.textContaining('Teilnehmer mit Vereinswerten (100.0)'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Teilnehmer mit Vereinswerten (60.0)'),
      findsOneWidget,
    );
    expect(find.textContaining('Robin Teilnehmer (66.7 %)'), findsOneWidget);
    expect(find.text('Gesamt-Performance pro Monat'), findsOneWidget);
    expect(find.byType(PlayerPerformanceTrendChart), findsOneWidget);
    expect(find.textContaining('Siegesrate ·'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('player year review shows monthly performance highs', (
    tester,
  ) async {
    final database = _YearReviewDatabase(
      importedPerformance: const [
        MonthlyPlayerPerformance(
          playerProfileId: 'player',
          sourcePlayerName: 'Robin Teilnehmer',
          month: '2025-03',
          threeDartAverage: 100,
          firstNineAverage: 63.5,
          legs: 30,
          matches: 8,
        ),
        MonthlyPlayerPerformance(
          playerProfileId: 'player',
          sourcePlayerName: 'Robin Teilnehmer',
          month: '2024-11',
          threeDartAverage: 130,
          firstNineAverage: 105,
          legs: 20,
          matches: 6,
        ),
      ],
      performance: const [
        PlayerMonthlyPerformance(
          playerId: 'player',
          year: 2025,
          month: 1,
          weightedLegs: 10,
          scoring: 41.2,
          average: 75.4,
        ),
        PlayerMonthlyPerformance(
          playerId: 'player',
          year: 2025,
          month: 2,
          weightedLegs: 10,
          scoring: 58.6,
          average: 91.3,
          checkoutRate: 42.8,
        ),
        PlayerMonthlyPerformance(
          playerId: 'player',
          year: 2024,
          month: 12,
          weightedLegs: 10,
          scoring: 99.9,
          average: 120.5,
          checkoutRate: 85.7,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: LocalPlayerStatisticsPage(
          name: 'Robin Teilnehmer',
          profileIds: const {'player'},
          database: database,
          tournamentStorage: _YearReviewStorage(),
          loadSpider: false,
        ),
      ),
    );
    await _pumpBriefly(tester);

    final yearField = find.byType(DropdownButtonFormField<int?>);
    await tester.tap(yearField);
    await _pumpBriefly(tester);
    await tester.tap(find.text('2025').last);
    await _pumpBriefly(tester);

    final performanceSection = find.byType(PlayerPerformanceSection);
    await tester.scrollUntilVisible(performanceSection, 300);
    final rankingPerformance = tester
        .widget<PlayerPerformanceSection>(performanceSection)
        .performance
        .map((entry) => (entry.year, entry.month, entry.average, entry.scoring))
        .toList();
    expect(rankingPerformance, isNotEmpty);
    expect(rankingPerformance.every((entry) => entry.$1 == 2025), isTrue);

    final rankingField = find.byType(DropdownButtonFormField<String?>);
    await tester.scrollUntilVisible(rankingField, -300);
    await tester.tap(rankingField);
    await _pumpBriefly(tester);
    await tester.tap(find.text('DC Unzenberg 2026').last);
    await _pumpBriefly(tester);
    await tester.scrollUntilVisible(performanceSection, 300);
    final filteredPerformance = tester
        .widget<PlayerPerformanceSection>(performanceSection)
        .performance
        .map((entry) => (entry.year, entry.month, entry.average, entry.scoring))
        .toList();
    expect(filteredPerformance, rankingPerformance);
    expect(find.text('Errungenschaften'), findsNothing);

    expect(tester.takeException(), isNull);
  });

  testWidgets('participant review defaults to catalog-wide win statistics', (
    tester,
  ) async {
    final player = TournamentPlayer(
      profileId: 'player',
      name: 'Robin Teilnehmer',
      isGenerated: false,
    );
    final opponent = TournamentPlayer(
      profileId: 'empty-player',
      name: 'Teilnehmer ohne Messwerte',
      isGenerated: false,
    );
    final tournament = CreatedTournament(
      id: 'review-win-rates',
      name: 'Vereinsabend',
      createdAt: DateTime(2025, 4, 3),
      finishedAt: DateTime(2025, 4, 3),
      players: [player, opponent],
      stages: const [],
      runStages: [
        GroupTournamentRunStage(
          name: 'Gruppe',
          groupPlayType: 'round_robin',
          groups: [
            TournamentGroup(
              name: 'A',
              playType: 'round_robin',
              players: [player, opponent],
              matches: [
                GroupMatch(
                  homePlayer: player,
                  awayPlayer: opponent,
                  round: 1,
                  homeLegs: 3,
                  awayLegs: 1,
                  finishedAt: DateTime(2025, 4, 3),
                ),
              ],
            ),
          ],
          qualificationPlan: null,
          tieBreakers: const [],
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: LocalPlayerStatisticsPage(
          name: 'Robin Teilnehmer',
          profileIds: const {'player'},
          database: _YearReviewDatabase(rankings: const []),
          tournamentStorage: _YearReviewStorage(tournaments: [tournament]),
          loadSpider: false,
        ),
      ),
    );
    await _pumpBriefly(tester);

    expect(find.text('Jahr'), findsOneWidget);
    expect(find.text('1'), findsWidgets);
    expect(find.text('100.0 %'), findsOneWidget);
    expect(find.text('Begegnungen gewonnen'), findsOneWidget);
    expect(find.text('Siegquote Begegnungen'), findsOneWidget);
    final yearField = find.byType(DropdownButtonFormField<int?>);
    await tester.tap(yearField);
    await _pumpBriefly(tester);
    expect(find.text('Alle Jahre'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  test(
    'native Challonge and retained archive count best performances once',
    () async {
      final review =
          await RankingYearReviewService(
            database: _YearReviewDatabase(),
            tournamentStorage: _YearReviewStorage(
              tournaments: [_convertedChallongeWithBestPerformance()],
            ),
          ).calculate(
            const LocalRanking(id: 'default', name: 'DC Unzenberg 2026'),
            2026,
          );

      final player = review.players['Robin Teilnehmer']!;
      expect(player.bestPerformances, 1);
      expect(player.scores180, 1);
      expect(review.totalBestPerformances, 1);
      expect(review.total180, 1);
    },
  );
}
