import '../../rankings/application/local_ranking_elo_service.dart';
import '../../rankings/application/local_ranking_series_service.dart';
import '../../rankings/application/ranking_year_review_service.dart';
import '../../rankings/domain/local_elo_calculator.dart';
import '../../rankings/domain/local_ranking.dart';
import '../../achievements/application/ranking_achievement_service.dart';
import '../../statistics/domain/local_statistics.dart';
import '../../statistics/domain/player_monthly_performance.dart';
import '../../statistics/domain/player_spider_metrics.dart';
import '../../statistics/domain/tournament_monthly_results.dart';
import '../../tournaments/application/tournament_phase_views.dart';
import '../../tournaments/data/app_database.dart';
import '../../tournaments/data/tournament_storage.dart';
import '../../tournaments/domain/tournament_models.dart';
import '../../tournaments/domain/tournament_winner.dart';
import '../../calendar/domain/calendar_event.dart';

class WebsiteReadModelService {
  WebsiteReadModelService({
    LocalAppDatabase? database,
    TournamentStorage? tournamentStorage,
    DateTime Function()? clock,
  }) : _database = database ?? LocalAppDatabase(),
       _tournamentStorage = tournamentStorage ?? TournamentStorage(),
       _clock = clock ?? DateTime.now;

  static const schemaVersion = 2;
  static const tournamentIndexSchemaVersion = 1;
  static const resourceSchemaVersion = 2;
  static const objectName = 'website-read-model.json';
  static const tournamentIndexObjectName = 'website-tournament-index.json';
  static const resourceManifestObjectName = 'website-v2-manifest.json';
  static const resourcePageSize = 10;
  static const _resourceObjectNames = {
    'players': 'website-v2-players.json',
    'calendar': 'website-v2-calendar.json',
    'rankings': 'website-v2-rankings.json',
    'statistics': 'website-v2-statistics.json',
    'performance': 'website-v2-performance.json',
    'achievements': 'website-v2-achievements.json',
  };
  final LocalAppDatabase _database;
  final TournamentStorage _tournamentStorage;
  final DateTime Function() _clock;

  Future<Map<String, dynamic>> create() async {
    final profiles = await _database.loadPlayerProfiles();
    final calendarEntries = await _database.loadCalendarEvents();
    final rankings = await _database.loadLocalRankings();
    final tournaments = await _tournamentStorage.loadTournaments();
    final completed = completedTournaments(tournaments)
      ..sort((left, right) {
        final leftDate = left.finishedAt ?? left.startedAt ?? left.createdAt;
        final rightDate =
            right.finishedAt ?? right.startedAt ?? right.createdAt;
        final byDate = rightDate.compareTo(leftDate);
        return byDate != 0 ? byDate : left.id.compareTo(right.id);
      });

    final statistics = LocalStatisticsService(database: _database);
    final playerStatistics = <Map<String, dynamic>>[];
    final bestPerformances = <Map<String, dynamic>>[];
    final currentForms = <Map<String, dynamic>>[];
    final spiderValuesByPlayer = <String, PlayerSpiderValues>{};
    final spiderStatisticsByPlayer = <String, LocalPlayerStatistics>{};
    for (final profile in profiles) {
      final result = await statistics.forPlayersFromTournaments({
        profile.id,
      }, completed);
      final combinedPerformance = combineMonthlyPlayerPerformances(
        recorded: await _database.loadPlayerMonthlyPerformance(profile.id),
        imported: await _database.loadMonthlyPlayerPerformances({profile.id}),
        tournamentResults: const TournamentMonthlyResultCalculator().calculate(
          completed,
          playerIds: {profile.id},
        ),
      );
      final currentForm = calculateCurrentFormPerformance(
        combinedPerformance,
        now: _clock(),
      );
      final aggregatedPerformance = aggregateMonthlyPlayerPerformances(
        combinedPerformance,
      );
      final spider = PlayerSpiderValues.fromStats(
        stats: result,
        performance: aggregatedPerformance,
      );
      spiderValuesByPlayer[profile.id] = spider;
      spiderStatisticsByPlayer[profile.id] = result;
      final currentFormJson = currentForm.toJson();
      currentForms.add({'playerId': profile.id, ...currentFormJson});
      playerStatistics.add({
        'playerId': profile.id,
        'tournaments': result.tournaments,
        'matches': result.matches,
        'wins': result.wins,
        'losses': result.losses,
        'draws': result.draws,
        'tournamentWins': result.tournamentWins,
        'legsWon': result.legsWon,
        'legsLost': result.legsLost,
        'legsDrawn': result.legsDrawn,
        'setsWon': result.setsWon,
        'setsLost': result.setsLost,
        'currentForm': currentFormJson,
        'spider': spider.toJson(),
      });
      for (final occurrence in result.bestPerformanceOccurrences) {
        bestPerformances.add({
          ...occurrence.performance.toJson(),
          'playerId': profile.id,
          'tournamentId': occurrence.tournamentId,
          'tournamentName': occurrence.tournamentName,
        });
      }
    }
    for (final entry in spiderStatisticsByPlayer.entries) {
      spiderValuesByPlayer[entry.key] = spiderValuesByPlayer[entry.key]!
          .withBestPerformanceRate(
            PlayerSpiderValues.relativeBestPerformanceRate(
              player: entry.value,
              cohort: spiderStatisticsByPlayer.values,
            ),
          );
    }
    for (var index = 0; index < profiles.length; index++) {
      playerStatistics[index] = {
        ...playerStatistics[index],
        'spider': spiderValuesByPlayer[profiles[index].id]!.toJson(),
      };
    }
    final spiderCohort = spiderValuesByPlayer.values.toList();
    final playerSpider = [
      for (final profile in profiles)
        {
          'playerId': profile.id,
          ...PlayerSpiderComparison.build(
            player:
                spiderValuesByPlayer[profile.id] ??
                const PlayerSpiderValues(
                  scoring: 0,
                  average: 0,
                  checkoutPercent: 0,
                  bestPerformances: 0,
                  winRate: 0,
                ),
            cohort: spiderCohort,
          ).toJson(),
        },
    ];

    final rankingStandings = <Map<String, dynamic>>[];
    final eloHistory = <Map<String, dynamic>>[];
    final eloService = LocalRankingEloService(
      database: _database,
      tournamentStorage: _tournamentStorage,
    );
    final seriesService = LocalRankingSeriesService(
      database: _database,
      tournamentStorage: _tournamentStorage,
    );
    for (final ranking in rankings) {
      if (ranking.type == RankingType.elo) {
        final snapshot = await eloService.calculate(
          ranking,
          tournaments: completed,
        );
        for (final playerHistory in snapshot.history.entries) {
          final historyByTournament = <String, List<LocalEloHistoryItem>>{};
          for (final item in playerHistory.value) {
            historyByTournament
                .putIfAbsent(item.tournamentId, () => [])
                .add(item);
          }
          for (final tournamentHistory in historyByTournament.values) {
            final orderedHistory = tournamentHistory.toList()
              ..sort((left, right) {
                final byDate = left.playedAt.compareTo(right.playedAt);
                return byDate != 0
                    ? byDate
                    : left.matchIndex.compareTo(right.matchIndex);
              });
            final last = orderedHistory.last;
            eloHistory.add({
              'rankingId': ranking.id,
              'playerId': playerHistory.key,
              'tournamentId': last.tournamentId,
              'tournamentName': last.tournamentName,
              'occurredAt': last.playedAt.toUtc().toIso8601String(),
              'ratingAfter': last.ratingAfter,
              'delta': tournamentHistory.fold<int>(
                0,
                (total, item) => total + item.delta,
              ),
            });
          }
        }
        rankingStandings.add({
          'rankingId': ranking.id,
          'entries': [
            for (var index = 0; index < snapshot.entries.length; index++)
              {
                'position': index + 1,
                'playerId': snapshot.entries[index].id,
                'name': snapshot.entries[index].name,
                'rating': snapshot.entries[index].rating,
                'matches': snapshot.entries[index].matches,
                'wins': snapshot.entries[index].wins,
                'losses': snapshot.entries[index].losses,
                'draws': snapshot.entries[index].draws,
              },
          ],
        });
      } else {
        final entries = await seriesService.calculate(
          ranking,
          tournaments: completed,
        );
        rankingStandings.add({
          'rankingId': ranking.id,
          'entries': [
            for (var index = 0; index < entries.length; index++)
              {
                'position': index + 1,
                'playerId': entries[index].player.id,
                'name': entries[index].player.displayName,
                'points': entries[index].points,
                'participations': entries[index].participations,
                'setsWon': entries[index].setsWon,
                'firstPlaces': entries[index].firstPlaces,
                'secondPlaces': entries[index].secondPlaces,
                'thirdPlaces': entries[index].thirdPlaces,
                'bestPerformances': entries[index].bestPerformances,
              },
          ],
        });
      }
    }

    final achievementStandings = <Map<String, dynamic>>[];
    final achievementService = RankingAchievementService(
      database: _database,
      tournamentStorage: _tournamentStorage,
    );
    final profileById = {for (final profile in profiles) profile.id: profile};
    for (final ranking in rankings.where(
      (ranking) => ranking.achievementsEnabled,
    )) {
      final refreshed = await achievementService.refreshRanking(
        ranking,
        tournaments: completed,
      );
      final playerEntries = refreshed.entries.toList()
        ..sort(
          (left, right) => profileById[left.key]!.displayName
              .toLowerCase()
              .compareTo(profileById[right.key]!.displayName.toLowerCase()),
        );
      achievementStandings.add({
        'rankingId': ranking.id,
        'rankingName': ranking.name,
        'rankingType': ranking.type.name,
        'players': [
          for (final entry in playerEntries)
            {
              'playerId': entry.key,
              'playerName': profileById[entry.key]!.displayName,
              'level': entry.value.evaluation.level,
              'totalExperiencePoints':
                  entry.value.evaluation.totalExperiencePoints,
              'levelEligibleExperiencePoints':
                  entry.value.evaluation.levelEligibleExperiencePoints,
              'levelStartExperiencePoints':
                  entry.value.evaluation.levelStartExperiencePoints,
              'nextLevelExperiencePoints':
                  entry.value.evaluation.nextLevelExperiencePoints,
              'experiencePointsToNextLevel':
                  entry.value.evaluation.experiencePointsToNextLevel,
              'levelProgress': entry.value.evaluation.levelProgress,
              'achievements': [
                for (final progress in entry.value.evaluation.progress.values)
                  {
                    'id': progress.definition.id,
                    'name': progress.definition.name,
                    'description': progress.definition.description,
                    'alternativeDescription':
                        progress.definition.alternativeDescription,
                    'category': progress.definition.category.name,
                    'currentValue': progress.currentValue,
                    'alternativeCurrentValue': progress.alternativeCurrentValue,
                    'target': progress.definition.target,
                    'alternativeTarget': progress.definition.alternativeTarget,
                    'status': progress.status.name,
                    'isCompleted': progress.isCompleted,
                    'experiencePoints': progress.definition.experiencePoints,
                    'contributesToLevel':
                        progress.definition.contributesToLevel,
                    'unlockedAt': progress.unlockedAt
                        ?.toUtc()
                        .toIso8601String(),
                  },
              ],
            },
        ],
      });
    }

    final monthlyPerformanceData = await _monthlyPerformanceData(
      profiles.map((profile) => profile.id),
      completed,
    );
    final years = <int>{
      for (final tournament in completed)
        (tournament.tournamentDate ??
                tournament.finishedAt ??
                tournament.createdAt)
            .toLocal()
            .year,
      for (final item in monthlyPerformanceData['monthlyPerformance'] as List)
        (item as Map<String, dynamic>)['year'] as int,
    }.toList()..sort();
    final playerStatisticsByFilter = <Map<String, dynamic>>[];
    final clubStatisticsByFilter = <Map<String, dynamic>>[];
    final rankingsByFilter = <LocalRanking?>[null, ...rankings];
    for (final year in years) {
      for (final ranking in rankingsByFilter) {
        final review = await RankingYearReviewService(
          database: _database,
          tournamentStorage: _tournamentStorage,
        ).calculate(ranking, year);
        clubStatisticsByFilter.add(
          _clubStatisticsFilterJson(review, ranking?.id),
        );
        for (final profile in profiles) {
          final result = await statistics.forPlayersFromTournaments(
            {profile.id},
            completed,
            year: year,
            rankingId: ranking?.id,
          );
          playerStatisticsByFilter.add({
            'playerId': profile.id,
            'year': year,
            'rankingId': ranking?.id,
            ..._playerStatisticsFilterJson(result),
          });
        }
      }
    }

    return {
      'schemaVersion': schemaVersion,
      ...monthlyPerformanceData,
      'generatedAt': DateTime.now().toUtc().toIso8601String(),
      'players': [
        for (final profile in profiles)
          {
            'id': profile.id,
            'firstName': profile.firstName,
            'lastName': profile.lastName,
            'fullName': profile.displayName,
            'nickname': profile.nickname,
            'birthMonthDay': _birthMonthDay(profile.birthdate),
            'country': profile.country,
            'city': profile.city,
            'autodartsName': _nullableIdentifier(profile.autodartsName),
            'scoliaId': _nullableIdentifier(profile.scoliaId),
            'threeKDartsId': _nullableIdentifier(profile.threeKDartsId),
            'createdAt': profile.createdAt.toUtc().toIso8601String(),
          },
      ],
      'calendarEvents': _calendarEvents(profiles, tournaments, calendarEntries),
      'rankings': [
        for (final ranking in rankings)
          {
            'id': ranking.id,
            'name': ranking.name,
            'type': ranking.type.name,
            'requireMinimumParticipations':
                ranking.requireMinimumParticipations,
            'minimumParticipations': ranking.minimumParticipations,
            'achievementsEnabled': ranking.achievementsEnabled,
            'achievementTargets': ranking.achievementTargets,
            'achievementParameters': ranking.achievementParameters,
            'achievementAlternativeTargets':
                ranking.achievementAlternativeTargets,
          },
      ],
      'rankingStandings': rankingStandings,
      'eloHistory': eloHistory,
      'rankingAchievements': achievementStandings,
      'statistics': playerStatistics,
      'playerStatisticsByFilter': playerStatisticsByFilter,
      'clubStatisticsByFilter': clubStatisticsByFilter,
      'currentForm': currentForms,
      'playerSpider': playerSpider,
      'bestPerformances': bestPerformances,
      'completedTournaments': [
        for (final tournament in completed)
          _completedTournamentJson(tournament),
      ],
    };
  }

  static Map<String, dynamic> _playerStatisticsFilterJson(
    LocalPlayerStatistics statistics,
  ) {
    final performanceCounts = <String, int>{};
    for (final performance in statistics.bestPerformances) {
      final type = performance.normalizedType.name;
      performanceCounts.update(type, (count) => count + 1, ifAbsent: () => 1);
    }
    return {
      'tournaments': statistics.tournaments,
      'matches': statistics.matches,
      'wins': statistics.wins,
      'losses': statistics.losses,
      'draws': statistics.draws,
      'tournamentWins': statistics.tournamentWins,
      'legsWon': statistics.legsWon,
      'legsLost': statistics.legsLost,
      'legsDrawn': statistics.legsDrawn,
      'setsWon': statistics.setsWon,
      'setsLost': statistics.setsLost,
      'matchWinRate': statistics.matchWinRate,
      'tournamentWinRate': statistics.tournamentWinRate,
      'legWinRate': statistics.legWinRate,
      'setWinRate': statistics.setWinRate,
      'bestPerformances': performanceCounts,
    };
  }

  static Map<String, dynamic> _clubStatisticsFilterJson(
    RankingYearReview review,
    String? rankingId,
  ) => {
    'year': review.year,
    'rankingId': rankingId,
    'tournaments': review.tournaments,
    'monthlyTournaments': review.monthlyTournaments,
    'yearlyTournaments': {
      for (final entry in review.yearlyTournaments.entries)
        '${entry.key}': entry.value,
    },
    'players': {
      for (final entry in review.players.entries)
        entry.key: {
          'participations': entry.value.participations,
          'tournamentWins': entry.value.tournamentWins,
          'legsWon': entry.value.legsWon,
          'legsLost': entry.value.legsLost,
          'bestPerformances': entry.value.bestPerformances,
          'scores180': entry.value.scores180,
          'scores170': entry.value.scores170,
          'scores171Plus': entry.value.scores171Plus,
          'shortLegs': entry.value.shortLegs,
          'highFinishes': entry.value.highFinishes,
          'bullseyeFinishes': entry.value.bullseyeFinishes,
          'highestAverage': entry.value.highestAverage,
          'highestScoring': entry.value.highestScoring,
          'highestCheckoutRate': entry.value.highestCheckoutRate,
        },
    },
  };

  static Map<String, dynamic> _completedTournamentJson(
    CreatedTournament tournament,
  ) {
    final phaseViews = const TournamentPhaseViews().derive(tournament);
    final tournamentJson = tournament.toJson()
      ..remove('planningParameterSnapshot');
    return {
      ...tournamentJson,
      // Ensure finishedAt is always present for the website; fall back
      // to startedAt or createdAt for legacy Challonge imports where the
      // public page scrape did not provide a completion timestamp.
      if (tournament.finishedAt == null)
        'finishedAt': (tournament.startedAt ?? tournament.createdAt)
            .toUtc()
            .toIso8601String(),
      'winnerId': TournamentWinner.profileId(tournament),
      'winnerName': TournamentWinner.name(tournament),
      'leagueMatchResult': _leagueMatchResultJson(tournament),
      'phaseViews': [for (final view in phaseViews) view.toJson()],
      'phaseKinds': [for (final view in phaseViews) view.type.jsonValue],
    };
  }

  static Map<String, dynamic>? _leagueMatchResultJson(
    CreatedTournament tournament,
  ) {
    final league = tournament.leagueMatch;
    if (league == null) return null;
    var homeMatchPoints = 0;
    var awayMatchPoints = 0;
    var homeLegs = 0;
    var awayLegs = 0;
    var playedMatches = 0;
    for (final game in league.games) {
      final homeScore = game.homeScore(league.gameFormat);
      final awayScore = game.awayScore(league.gameFormat);
      if (homeScore == null || awayScore == null) continue;
      playedMatches++;
      homeLegs += homeScore;
      awayLegs += awayScore;
      if (homeScore > awayScore) homeMatchPoints++;
      if (awayScore > homeScore) awayMatchPoints++;
    }
    final isComplete = playedMatches == league.games.length;
    final winnerTeam = !isComplete
        ? null
        : homeMatchPoints > awayMatchPoints
        ? league.homeTeam
        : awayMatchPoints > homeMatchPoints
        ? league.awayTeam
        : 'Unentschieden';
    return {
      'homeTeam': league.homeTeam,
      'awayTeam': league.awayTeam,
      'homeMatchPoints': homeMatchPoints,
      'awayMatchPoints': awayMatchPoints,
      'homeLegs': homeLegs,
      'awayLegs': awayLegs,
      'playedMatches': playedMatches,
      'totalMatches': league.games.length,
      'isComplete': isComplete,
      'winnerTeam': winnerTeam,
    };
  }

  Future<Map<String, dynamic>> _monthlyPerformanceData(
    Iterable<String> playerIds,
    List<CreatedTournament> completed,
  ) async {
    final monthlyPerformance = <Map<String, dynamic>>[];
    final importedMonthlyStatistics = <Map<String, dynamic>>[];
    final combinedMonthlyPerformance = <PlayerMonthlyPerformance>[];
    final tournamentResults = const TournamentMonthlyResultCalculator()
        .calculate(completed, playerIds: playerIds.toSet());
    for (final playerId in playerIds) {
      final imported = await _database.loadMonthlyPlayerPerformances({
        playerId,
      });
      final entries = combineMonthlyPlayerPerformances(
        recorded: await _database.loadPlayerMonthlyPerformance(playerId),
        imported: imported,
        tournamentResults: tournamentResults.where(
          (result) => result.playerId == playerId,
        ),
      );
      combinedMonthlyPerformance.addAll(entries);
      for (final entry in entries) {
        monthlyPerformance.add({
          'playerId': entry.playerId,
          'period': entry.periodKey,
          'year': entry.year,
          'month': entry.month,
          'matches': entry.matches,
          'wins': entry.wins,
          'losses': entry.losses,
          'winRate': entry.winRate,
          'weightedLegs': entry.weightedLegs,
          'scoring': entry.scoring,
          'average': entry.average,
          'checkoutQuote': entry.checkoutRate,
        });
      }
      for (final entry in imported) {
        importedMonthlyStatistics.add({
          'playerId': entry.playerProfileId,
          'sourcePlayerName': entry.sourcePlayerName,
          'period': entry.month,
          'year': entry.monthDate.year,
          'month': entry.monthDate.month,
          'threeDartAverage': entry.threeDartAverage,
          'firstNineAverage': entry.firstNineAverage,
          'checkoutPercentage': entry.checkoutPercentage,
          'legs': entry.legs,
          'matches': entry.matches,
        });
      }
    }
    final monthlyClubPerformance =
        RankingYearReviewService.aggregateMonthlyClubPerformance(
          combinedMonthlyPerformance,
        );
    return {
      'monthlyPerformance': monthlyPerformance,
      'monthlyClubPerformance': [
        for (final entry in monthlyClubPerformance)
          {
            'year': entry.year,
            'month': entry.month,
            'period': '${entry.year}-${entry.month.toString().padLeft(2, '0')}',
            'matches': entry.matches,
            'wins': entry.wins,
            'losses': entry.losses,
            'winRate': entry.winRate,
            'weightedLegs': entry.weightedLegs,
            'scoring': entry.scoring,
            'average': entry.average,
            'checkoutQuote': entry.checkoutRate,
          },
      ],
      'winRateSeries': [
        for (final entry in combinedMonthlyPerformance)
          {
            'playerId': entry.playerId,
            'period': entry.periodKey,
            'year': entry.year,
            'month': entry.month,
            'matches': entry.matches,
            'wins': entry.wins,
            'losses': entry.losses,
            'winRate': entry.winRate,
          },
      ],
      'clubWinRateSeries': [
        for (final entry in monthlyClubPerformance)
          {
            'period': '${entry.year}-${entry.month.toString().padLeft(2, '0')}',
            'year': entry.year,
            'month': entry.month,
            'matches': entry.matches,
            'wins': entry.wins,
            'losses': entry.losses,
            'winRate': entry.winRate,
          },
      ],
      'importedMonthlyStatistics': importedMonthlyStatistics,
    };
  }

  /// Builds independently downloadable v2 resources without changing v1.
  Future<Map<String, Map<String, dynamic>>> createVersion2Resources(
    Map<String, dynamic> readModel,
  ) async {
    final generatedAt = readModel['generatedAt'];
    final players = (readModel['players'] as List).cast<Map<String, dynamic>>();
    final tournaments = createTournamentIndex(readModel);
    final resources = <String, Map<String, dynamic>>{
      'players': _version2Resource('players', generatedAt, {
        'players': players,
      }),
      'calendar': _version2Resource('calendar', generatedAt, {
        'calendarEvents': readModel['calendarEvents'] ?? const [],
      }),
      'rankings': _version2Resource('rankings', generatedAt, {
        'rankings': readModel['rankings'],
        'rankingStandings': readModel['rankingStandings'],
        'eloHistory': readModel['eloHistory'] ?? const [],
      }),
      'statistics': _version2Resource('statistics', generatedAt, {
        'statistics': readModel['statistics'],
        'playerStatisticsByFilter':
            readModel['playerStatisticsByFilter'] ?? const [],
        'clubStatisticsByFilter':
            readModel['clubStatisticsByFilter'] ?? const [],
        'bestPerformances': readModel['bestPerformances'],
        'currentForm': readModel['currentForm'],
        'playerSpider': readModel['playerSpider'] ?? const [],
      }),
      'achievements': _version2Resource('achievements', generatedAt, {
        'rankingAchievements': readModel['rankingAchievements'] ?? const [],
      }),
    };

    final monthlyData = readModel.containsKey('monthlyPerformance')
        ? <String, dynamic>{
            for (final key in const [
              'monthlyPerformance',
              'monthlyClubPerformance',
              'winRateSeries',
              'clubWinRateSeries',
              'importedMonthlyStatistics',
            ])
              key: readModel[key],
          }
        : await _monthlyPerformanceData(
            players.map((player) => player['id'] as String),
            completedTournaments(await _tournamentStorage.loadTournaments()),
          );
    resources['performance'] = _version2Resource('performance', generatedAt, {
      ...monthlyData,
      'currentForm': readModel['currentForm'],
      'playerSpider': readModel['playerSpider'] ?? const [],
    });

    final tournamentSummaries =
        tournaments['completedTournaments'] as List<dynamic>;
    final pageCount = (tournamentSummaries.length / resourcePageSize).ceil();
    final pageTotal = pageCount == 0 ? 1 : pageCount;
    for (var page = 1; page <= pageTotal; page++) {
      final start = (page - 1) * resourcePageSize;
      final end = (start + resourcePageSize)
          .clamp(0, tournamentSummaries.length)
          .toInt();
      resources['tournaments:$page'] = _version2Resource(
        'tournaments',
        generatedAt,
        {
          'completedTournaments': tournamentSummaries.sublist(start, end),
          'tournamentPage': {
            'page': page,
            'pageSize': resourcePageSize,
            'total': tournamentSummaries.length,
            'hasMore': end < tournamentSummaries.length,
          },
        },
      );
    }
    return resources;
  }

  static List<Map<String, dynamic>> _calendarEvents(
    List<PlayerProfile> profiles,
    List<CreatedTournament> tournaments,
    List<CalendarEvent> calendarEntries,
  ) {
    int? reminderOffset(CalendarEvent event, DateTime? reminder) {
      if (event.recurrence == CalendarEventRecurrence.none ||
          reminder == null) {
        return null;
      }
      return DateTime(reminder.year, reminder.month, reminder.day)
          .difference(
            DateTime(event.date.year, event.date.month, event.date.day),
          )
          .inDays;
    }

    final savedBirthdaySettings = {
      for (final event in calendarEntries)
        if (event.id.startsWith('birthday:')) event.id: event,
    };
    final events = <Map<String, dynamic>>[
      for (final event in calendarEntries)
        if (!event.id.startsWith('birthday:'))
          event.toJson()
            ..['id'] = 'event:${event.id}'
            ..['kind'] = 'event'
            ..['eventType'] = event.type.name
            ..['playerId'] = null
            ..['reminderStartOffsetDays'] = reminderOffset(
              event,
              event.reminderStart,
            )
            ..['reminderEndOffsetDays'] = reminderOffset(
              event,
              event.reminderEnd,
            )
            ..['sourceId'] = event.id,
      for (final profile in profiles)
        if (_birthMonthDay(profile.birthdate) case final monthDay?)
          (() {
            final savedSettings =
                savedBirthdaySettings['birthday:${profile.id}'];
            final date = DateTime(
              2000,
              int.parse(monthDay.substring(0, 2)),
              int.parse(monthDay.substring(3, 5)),
            );
            int? birthdayOffset(DateTime? reminder, int defaultValue) {
              if (reminder == null) return defaultValue;
              return DateTime(
                reminder.year,
                reminder.month,
                reminder.day,
              ).difference(date).inDays;
            }

            return {
              'id': 'birthday:${profile.id}',
              'kind': 'birthday',
              'eventType': 'birthday',
              'title': 'Geburtstag von ${profile.displayName}',
              'date': null,
              'monthDay': monthDay,
              'recurrence': 'yearly',
              'playerId': profile.id,
              'sourceId': null,
              'description': savedSettings?.description ?? '',
              'showHomeReminder': savedSettings?.showHomeReminder ?? true,
              'reminderStart': null,
              'reminderEnd': null,
              'reminderStartOffsetDays': birthdayOffset(
                savedSettings?.reminderStart,
                -14,
              ),
              'reminderEndOffsetDays': birthdayOffset(
                savedSettings?.reminderEnd,
                14,
              ),
            };
          })(),
      for (final tournament in tournaments)
        if ((tournament.tournamentDate ??
                tournament.startedAt ??
                tournament.finishedAt)
            case final date?)
          {
            'id': 'tournament:${tournament.id}',
            'kind': 'tournament',
            'eventType': 'event',
            'title': tournament.name,
            'date': _calendarDate(date),
            'monthDay': null,
            'recurrence': 'none',
            'playerId': null,
            'showHomeReminder': true,
            'reminderStart': _calendarDate(date),
            'reminderEnd': _calendarDate(date),
            'reminderStartOffsetDays': null,
            'reminderEndOffsetDays': null,
            'description': '',
            'sourceId': tournament.id,
          },
    ];
    events.sort((left, right) {
      final leftSortKey =
          left['date'] as String? ?? '9999-${left['monthDay'] as String}';
      final rightSortKey =
          right['date'] as String? ?? '9999-${right['monthDay'] as String}';
      final byDate = leftSortKey.compareTo(rightSortKey);
      return byDate != 0
          ? byDate
          : (left['id'] as String).compareTo(right['id'] as String);
    });
    return events;
  }

  static String? _birthMonthDay(String value) {
    final normalized = value.trim();
    final isoDate = RegExp(
      r'^(?:\d{4}-)?(\d{2})-(\d{2})$',
    ).firstMatch(normalized);
    final dottedDate = RegExp(
      r'^(\d{1,2})\.(\d{1,2})\.(?:\d{4})?$',
    ).firstMatch(normalized);
    final month = isoDate == null
        ? int.tryParse(dottedDate?.group(2) ?? '')
        : int.tryParse(isoDate.group(1)!);
    final day = isoDate == null
        ? int.tryParse(dottedDate?.group(1) ?? '')
        : int.tryParse(isoDate.group(2)!);
    if (month == null || day == null) return null;
    final validDate = DateTime.utc(2000, month, day);
    if (validDate.month != month || validDate.day != day) return null;
    return '${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
  }

  static String? _nullableIdentifier(String value) {
    final normalized = value.trim();
    return normalized.isEmpty ? null : normalized;
  }

  static String _calendarDate(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  static Map<String, dynamic> _version2Resource(
    String resource,
    Object? generatedAt,
    Map<String, dynamic> content,
  ) => {
    'schemaVersion': resourceSchemaVersion,
    'resource': resource,
    'generatedAt': generatedAt,
    ...content,
  };

  static String version2ResourceObjectName(String resource, {int? page}) {
    if (resource == 'tournaments') {
      if (page == null || page < 1) {
        throw ArgumentError.value(page, 'page', 'Must be a positive page.');
      }
      return 'website-v2-tournaments-page-$page.json';
    }
    final objectName = _resourceObjectNames[resource];
    if (objectName == null) {
      throw ArgumentError.value(
        resource,
        'resource',
        'Unknown website resource.',
      );
    }
    return objectName;
  }

  static int _phaseParticipantCount(Map<String, dynamic> view) {
    final keys = <String>{};

    void addPlayer(dynamic player) {
      if (player is! Map) return;
      final id = player['profileId'] ?? player['playerId'];
      final name = player['name'] ?? player['player'];
      final key = id is String && id.trim().isNotEmpty
          ? id.trim()
          : name is String
          ? name.trim()
          : '';
      if (key.isNotEmpty) keys.add(key);
    }

    void addMatch(dynamic match) {
      if (match is! Map) return;
      addPlayer(match['homePlayer']);
      addPlayer(match['awayPlayer']);
      addPlayer(match['scratchedPlayer']);
      for (final player in match['players'] as List<dynamic>? ?? const []) {
        addPlayer(player);
      }
    }

    for (final group in view['groups'] as List<dynamic>? ?? const []) {
      if (group is! Map) continue;
      for (final player in group['players'] as List<dynamic>? ?? const []) {
        addPlayer(player);
      }
      for (final standing in group['standings'] as List<dynamic>? ?? const []) {
        addPlayer(standing);
      }
      for (final match in group['matches'] as List<dynamic>? ?? const []) {
        addMatch(match);
      }
      for (final match
          in group['placementMatches'] as List<dynamic>? ?? const []) {
        addMatch(match);
      }
      for (final round
          in group['knockoutRounds'] as List<dynamic>? ?? const []) {
        for (final match in round as List<dynamic>? ?? const []) {
          addMatch(match);
        }
      }
    }
    for (final round in view['rounds'] as List<dynamic>? ?? const []) {
      for (final match in round as List<dynamic>? ?? const []) {
        addMatch(match);
      }
    }
    for (final match
        in view['placementMatches'] as List<dynamic>? ?? const []) {
      addMatch(match);
    }
    for (final key
        in (view['livesRemaining'] as Map<dynamic, dynamic>? ??
                const <dynamic, dynamic>{})
            .keys) {
      final name = key.toString().trim();
      if (name.isNotEmpty) keys.add(name);
    }
    return keys.length;
  }

  static List<Map<String, dynamic>> _phaseSummaries(
    Map<String, dynamic> tournament,
  ) {
    final views = (tournament['phaseViews'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    if (views.length < 2) return const [];
    return [
      for (var index = 0; index < 2; index++)
        <String, dynamic>{
          'kind': views[index]['type'] ?? 'table',
          if (views[index]['type'] == 'knockout') 'mode': 'single_knockout',
          if (views[index]['playType'] != null)
            'playType': views[index]['playType'],
          if (index == 0) 'qualifierCount': _phaseParticipantCount(views.last),
        },
    ];
  }

  static ({String name, String? profileId})? _podiumWinner(
    Map<String, dynamic> tournament,
  ) {
    final archive = tournament['importedArchive'];
    if (archive is Map) {
      final winners = (archive['participants'] as List<dynamic>? ?? const [])
          .whereType<Map>()
          .where((participant) => _intValue(participant['finalRank']) == 1)
          .toList();
      if (winners.isNotEmpty) {
        final winner = _playerIdentity(winners.first);
        if (winner != null) return winner;
      }
    }

    final views = (tournament['phaseViews'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    for (final view in views.reversed) {
      final type = view['type'];
      if (type == 'knockout' || type == 'kratzer') {
        final rounds = view['rounds'] as List<dynamic>? ?? const [];
        if (rounds.isEmpty || rounds.last is! List) continue;
        final lastRound = rounds.last as List<dynamic>;
        if (lastRound.isEmpty || lastRound.last is! Map) continue;
        final winner = _matchWinnerIdentity(
          lastRound.last as Map<dynamic, dynamic>,
        );
        if (winner != null) return winner;
        continue;
      }
      for (final group in view['groups'] as List<dynamic>? ?? const []) {
        if (group is! Map) continue;
        for (final standing
            in group['standings'] as List<dynamic>? ?? const []) {
          if (standing is! Map || _intValue(standing['rank']) != 1) continue;
          final winner = _playerIdentity(standing);
          if (winner != null) return winner;
        }
      }
    }

    final name = tournament['winnerName'];
    if (name is String && name.trim().isNotEmpty) {
      final id = tournament['winnerId'];
      return (
        name: name.trim(),
        profileId: id is String && id.trim().isNotEmpty ? id.trim() : null,
      );
    }
    return null;
  }

  static ({String name, String? profileId})? _playerIdentity(
    Map<dynamic, dynamic> player,
  ) {
    final name = player['name'] ?? player['player'];
    if (name is! String || name.trim().isEmpty) return null;
    final id = player['profileId'] ?? player['playerId'];
    return (
      name: name.trim(),
      profileId: id is String && id.trim().isNotEmpty ? id.trim() : null,
    );
  }

  static ({String name, String? profileId})? _matchWinnerIdentity(
    Map<dynamic, dynamic> match,
  ) {
    if (match['withdrawalIgnored'] == true || match['isAnnulled'] == true) {
      return null;
    }
    final left = _scoreValue(
      match['homeSets'] ?? match['homeLegs'] ?? match['homeScore'],
    );
    final right = _scoreValue(
      match['awaySets'] ?? match['awayLegs'] ?? match['awayScore'],
    );
    if (left == null || right == null || left == right) return null;
    final player = left > right ? match['homePlayer'] : match['awayPlayer'];
    return player is Map ? _playerIdentity(player) : null;
  }

  static int? _intValue(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.round();
    return null;
  }

  static num? _scoreValue(dynamic value) {
    if (value is num) return value;
    return null;
  }

  static Map<String, dynamic> createTournamentIndex(
    Map<String, dynamic> readModel,
  ) {
    final tournaments =
        (readModel['completedTournaments'] as List<dynamic>? ?? const []);
    return {
      'schemaVersion': tournamentIndexSchemaVersion,
      'generatedAt': readModel['generatedAt'],
      'completedTournaments': tournaments.cast<Map<String, dynamic>>().map((
        tournament,
      ) {
        final phaseSummaries = _phaseSummaries(tournament);
        final podiumWinner = _podiumWinner(tournament);
        return <String, dynamic>{
          'id': tournament['id'],
          'name': tournament['name'],
          'finishedAt': tournament['finishedAt'],
          'startedAt': tournament['startedAt'],
          'createdAt': tournament['createdAt'],
          'playerCount':
              (tournament['players'] as List<dynamic>? ?? const []).length,
          'matchCount': _matchCount(tournament),
          'mode': _mode(tournament),
          'hasImportedArchive': tournament['importedArchive'] != null,
          // The overview winner is the first-place podium entry, derived from
          // the same archive/final match/standings data used on the detail page.
          'winnerId': podiumWinner?.profileId ?? tournament['winnerId'],
          'winnerName': podiumWinner?.name ?? tournament['winnerName'],
          if (tournament['leagueMatchResult']
              case final Map<String, dynamic> leagueMatchResult)
            'leagueMatchResult': leagueMatchResult,
          'phaseKinds': [
            for (final kind
                in tournament['phaseKinds'] as List<dynamic>? ?? const [])
              if (kind is String) kind,
          ],
          if (phaseSummaries.isNotEmpty) 'phaseSummaries': phaseSummaries,
        };
      }).toList(),
    };
  }

  static int _matchCount(Map<String, dynamic> tournament) {
    var count = 0;
    for (final stage in tournament['runStages'] as List<dynamic>? ?? const []) {
      if (stage is! Map<String, dynamic>) continue;
      if (stage['kind'] == 'groups') {
        for (final group in stage['groups'] as List<dynamic>? ?? const []) {
          if (group is Map<String, dynamic>) {
            count += (group['matches'] as List<dynamic>? ?? const []).length;
          }
        }
      } else if (stage['kind'] == 'single_knockout') {
        for (final round in stage['rounds'] as List<dynamic>? ?? const []) {
          if (round is List) count += round.length;
        }
        count +=
            (stage['placementMatches'] as List<dynamic>? ?? const []).length;
      }
    }
    if (tournament['leagueMatch'] != null) count++;
    return count;
  }

  static String _mode(Map<String, dynamic> tournament) {
    final archive = tournament['importedArchive'];
    if (archive is Map<String, dynamic> && archive['mode'] is String) {
      return archive['mode'] as String;
    }
    final stages = tournament['stages'] as List<dynamic>? ?? const [];
    if (stages.isNotEmpty && stages.first is Map<String, dynamic>) {
      final firstStage = stages.first as Map<String, dynamic>;
      final type = firstStage['type'];
      if (type is String) {
        if (type == 'groups') {
          final runStages =
              tournament['runStages'] as List<dynamic>? ?? const [];
          if (runStages.isNotEmpty && runStages.first is Map<String, dynamic>) {
            final playType =
                (runStages.first as Map<String, dynamic>)['groupPlayType'];
            if (playType is String) return 'groups:$playType';
          }
        }
        return type;
      }
    }
    final runStages = tournament['runStages'] as List<dynamic>? ?? const [];
    if (runStages.isNotEmpty && runStages.first is Map<String, dynamic>) {
      final firstRunStage = runStages.first as Map<String, dynamic>;
      final kind = firstRunStage['kind'];
      if (kind == 'groups' && firstRunStage['groupPlayType'] is String) {
        return 'groups:${firstRunStage['groupPlayType']}';
      }
      if (kind is String) return kind;
    }
    return 'unknown';
  }

  static List<CreatedTournament> completedTournaments(
    Iterable<CreatedTournament> tournaments,
  ) => [
    for (final tournament in tournaments)
      if (!tournament.reopenedForCorrections &&
          (tournament.finishedAt != null || tournament.importedArchive != null))
        tournament,
  ];
}
