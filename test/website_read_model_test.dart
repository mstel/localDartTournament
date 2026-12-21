import 'dart:io';

import 'package:dart_tournament_manager/features/statistics/domain/best_performance.dart';
import 'package:dart_tournament_manager/features/statistics/domain/monthly_player_performance.dart';
import 'package:dart_tournament_manager/features/statistics/domain/player_monthly_performance.dart';
import 'package:dart_tournament_manager/features/calendar/domain/calendar_event.dart';
import 'package:dart_tournament_manager/features/rankings/domain/local_ranking.dart';
import 'package:dart_tournament_manager/features/tournaments/data/app_database.dart';
import 'package:dart_tournament_manager/features/tournaments/data/tournament_storage.dart';
import 'package:dart_tournament_manager/features/tournaments/data/tournament_trash.dart'
    show TournamentTrash, TournamentTrashReason;
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/website/application/website_read_model_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;
  late LocalAppDatabase database;
  late TournamentStorage tournamentStorage;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('website_read_model_');
    database = LocalAppDatabase(baseDirectory: directory);
    tournamentStorage = TournamentStorage(
      file: File('${directory.path}${Platform.pathSeparator}tournaments.json'),
    );
  });

  tearDown(() async {
    await directory.delete(recursive: true);
  });

  test(
    'calendar v2 resource serializes weekly and monthly recurrence',
    () async {
      await database.saveCalendarEvent(
        CalendarEvent(
          id: 'weekly',
          title: 'Training',
          date: DateTime(2026, 6, 3),
          recurrence: CalendarEventRecurrence.weekly,
        ),
      );
      await database.saveCalendarEvent(
        CalendarEvent(
          id: 'monthly',
          title: 'Vereinsabend',
          date: DateTime(2026, 1, 31),
          recurrence: CalendarEventRecurrence.monthly,
        ),
      );

      final service = WebsiteReadModelService(
        database: database,
        tournamentStorage: tournamentStorage,
        clock: () => DateTime(2026, 6, 1),
      );
      final model = await service.create();
      final resources = await service.createVersion2Resources(model);
      final events = (resources['calendar']!['calendarEvents'] as List)
          .cast<Map<String, dynamic>>();

      expect(events.map((event) => event['recurrence']), ['monthly', 'weekly']);
      for (final event in events) {
        expect(event.keys.toSet(), {
          'id',
          'kind',
          'eventType',
          'title',
          'date',
          'monthDay',
          'recurrence',
          'description',
          'showHomeReminder',
          'reminderStart',
          'reminderEnd',
          'reminderStartOffsetDays',
          'reminderEndOffsetDays',
          'playerId',
          'sourceId',
        });
        expect(event['kind'], 'event');
        expect(event['eventType'], 'event');
        expect(event['date'], isA<String>());
        expect(event['monthDay'], isNull);
      }
    },
  );

  test(
    'publishes completed tournaments and derived private catalog data',
    () async {
      final player = await database.createPlayerProfile(
        id: 'ada',
        firstName: 'Ada',
        lastName: 'Dart',
        country: 'DE',
        city: 'Berlin',
        dartsSetupJson: PlayerProfile.encodeMetadata(
          nickname: 'Ace',
          birthdate: '16.01.',
          autodartsName: 'private-id',
          scoliaId: 'scolia-ada',
          threeKDartsId: '3kd-ada',
        ),
      );
      const ranking = LocalRanking(
        id: 'series-ranking',
        name: 'Vereinsserie',
        type: RankingType.series,
        participationPoints: 2,
        firstPlacePoints: 0,
        bestPerformancePoints: 0,
      );
      await database.saveLocalRanking(ranking);
      await database.setRankingPlayers(ranking.id, [player.id]);
      await database.savePlayerMonthlyPerformance(
        PlayerMonthlyPerformance(
          playerId: player.id,
          year: 2026,
          month: 10,
          weightedLegs: 18,
          scoring: 72.5,
          average: 51.2,
          checkoutRate: 38.5,
        ),
      );
      final opponent = TournamentPlayer(name: 'Bert', isGenerated: true);
      final participant = TournamentPlayer(
        profileId: player.id,
        name: player.displayName,
        isGenerated: false,
      );
      final match = GroupMatch(
        homePlayer: participant,
        awayPlayer: opponent,
        round: 1,
        homeLegs: 3,
        awayLegs: 1,
        finishedAt: DateTime.utc(2026, 10, 20),
        bestPerformances: [
          BestPerformance(
            type: BestPerformanceType.score180,
            playerName: player.displayName,
            playerProfileId: player.id,
            value: 180,
          ),
          BestPerformance(
            type: BestPerformanceType.score180,
            playerName: player.displayName,
            playerProfileId: player.id,
            value: 180,
          ),
        ],
      );
      final completed = CreatedTournament(
        id: 'finished',
        name: 'Vereinsturnier',
        players: [participant, opponent],
        stages: const [],
        runStages: [
          GroupTournamentRunStage(
            name: 'Gruppen',
            groupPlayType: 'round_robin',
            groups: [
              TournamentGroup(
                name: 'Gruppe A',
                playType: 'round_robin',
                players: [participant, opponent],
                matches: [match],
              ),
            ],
            qualificationPlan: null,
            tieBreakers: const [],
          ),
        ],
        rankingIds: [ranking.id],
        finishedAt: DateTime.utc(2026, 10, 20),
        planningParameterSnapshot: const {
          'minutes501DoubleOut': 3.5,
          'boardIdleMinutes': 3.5,
        },
      );
      final unfinished = CreatedTournament(
        id: 'unfinished',
        name: 'Laufendes Turnier',
        players: [participant, opponent],
        stages: const [],
        runStages: const [],
      );
      await tournamentStorage.saveTournament(completed);
      await tournamentStorage.saveTournament(unfinished);
      await database.saveCalendarEvent(
        CalendarEvent(
          id: 'club-night',
          title: 'Freundschaftsspiel vs X',
          date: DateTime(2026, 2, 2),
          recurrence: CalendarEventRecurrence.yearly,
          description: 'Vereinsabend',
        ),
      );
      await database.saveCalendarEvent(
        CalendarEvent(
          id: 'birthday:ada',
          title: 'Geburtstag: Ada Dart',
          date: DateTime(2000, 1, 16),
          recurrence: CalendarEventRecurrence.yearly,
          type: CalendarEventType.birthday,
          description: 'Erinnerungsnotiz',
        ),
      );

      final service = WebsiteReadModelService(
        database: database,
        tournamentStorage: tournamentStorage,
        clock: () => DateTime(2026, 11, 3),
      );
      final model = await service.create();

      expect(model['schemaVersion'], WebsiteReadModelService.schemaVersion);
      expect(model['players'], [
        {
          'id': player.id,
          'firstName': 'Ada',
          'lastName': 'Dart',
          'fullName': 'Ada Dart',
          'nickname': 'Ace',
          'birthMonthDay': '01-16',
          'country': 'DE',
          'city': 'Berlin',
          'autodartsName': 'private-id',
          'scoliaId': 'scolia-ada',
          'threeKDartsId': '3kd-ada',
          'createdAt': player.createdAt.toUtc().toIso8601String(),
        },
      ]);
      expect(model['calendarEvents'], [
        {
          'id': 'tournament:finished',
          'kind': 'tournament',
          'eventType': 'event',
          'title': 'Vereinsturnier',
          'date': '2026-10-20',
          'monthDay': null,
          'recurrence': 'none',
          'playerId': null,
          'showHomeReminder': true,
          'reminderStart': '2026-10-20',
          'reminderEnd': '2026-10-20',
          'reminderStartOffsetDays': null,
          'reminderEndOffsetDays': null,
          'description': '',
          'sourceId': 'finished',
        },
        {
          'id': 'birthday:ada',
          'kind': 'birthday',
          'eventType': 'birthday',
          'title': 'Geburtstag von Ada Dart',
          'date': null,
          'monthDay': '01-16',
          'recurrence': 'yearly',
          'playerId': 'ada',
          'sourceId': null,
          'description': 'Erinnerungsnotiz',
          'showHomeReminder': true,
          'reminderStart': null,
          'reminderEnd': null,
          'reminderStartOffsetDays': -14,
          'reminderEndOffsetDays': 14,
        },
        {
          'id': 'event:club-night',
          'kind': 'event',
          'eventType': 'event',
          'title': 'Freundschaftsspiel vs X',
          'date': null,
          'monthDay': '02-02',
          'recurrence': 'yearly',
          'description': 'Vereinsabend',
          'playerId': null,
          'showHomeReminder': true,
          'reminderStart': null,
          'reminderEnd': null,
          'reminderStartOffsetDays': null,
          'reminderEndOffsetDays': null,
          'sourceId': 'club-night',
        },
      ]);
      expect(model['rankings'], [
        {
          'id': ranking.id,
          'name': ranking.name,
          'type': 'series',
          'requireMinimumParticipations': false,
          'minimumParticipations': 1,
          'achievementsEnabled': false,
          'achievementTargets': const <String, double>{},
          'achievementParameters': const <String, double>{},
          'achievementAlternativeTargets': const <String, double>{},
        },
      ]);
      expect(model['rankingStandings'], [
        {
          'rankingId': ranking.id,
          'entries': [
            {
              'position': 1,
              'playerId': player.id,
              'name': player.displayName,
              'points': 2,
              'participations': 1,
              'setsWon': 0,
              'firstPlaces': 0,
              'secondPlaces': 0,
              'thirdPlaces': 0,
              'bestPerformances': 2,
            },
          ],
        },
      ]);
      expect(model['completedTournaments'], hasLength(1));
      expect((model['completedTournaments'] as List).single['id'], 'finished');
      expect(
        (model['completedTournaments'] as List).single,
        isNot(contains('planningParameterSnapshot')),
      );
      expect(WebsiteReadModelService.createTournamentIndex(model), {
        'schemaVersion': 1,
        'generatedAt': model['generatedAt'],
        'completedTournaments': [
          {
            'id': 'finished',
            'name': 'Vereinsturnier',
            'finishedAt': '2026-10-20T00:00:00.000Z',
            'startedAt': null,
            'createdAt':
                (model['completedTournaments'] as List).single['createdAt'],
            'playerCount': 2,
            'matchCount': 1,
            'mode': 'groups:round_robin',
            'hasImportedArchive': false,
            // The overview uses the first podium place even when the generic
            // winner derivation cannot break a group tie.
            'winnerId': player.id,
            'winnerName': 'Ada Dart',
            'phaseKinds': ['table'],
          },
        ],
      });
      final publishedTournament =
          (model['completedTournaments'] as List).single
              as Map<String, dynamic>;
      expect(publishedTournament['winnerId'], isNull);
      expect(publishedTournament['winnerName'], isNull);
      expect(publishedTournament['phaseKinds'], ['table']);
      expect(
        (publishedTournament['phaseViews'] as List).single
            as Map<String, dynamic>,
        containsPair('type', 'table'),
      );
      expect(model['statistics'], [
        {
          'playerId': player.id,
          'tournaments': 1,
          'matches': 1,
          'wins': 1,
          'losses': 0,
          'draws': 0,
          'tournamentWins': 0,
          'legsWon': 3,
          'legsLost': 1,
          'legsDrawn': 0,
          'setsWon': 0,
          'setsLost': 0,
          'currentForm': {
            'weightedLegs': 18,
            'matches': 1,
            'wins': 1,
            'losses': 0,
            'winRate': 100.0,
            'scoring': 72.5,
            'average': 51.2,
            'checkoutQuote': 38.5,
          },
          'spider': {
            'scoring': 72.5,
            'average': 51.2,
            'checkoutPercent': 38.5,
            'bestPerformances': 2.0,
            'bestPerformanceRate': 100.0,
            'bestPerformancePerParticipation': 2.0,
            'participations': 1,
            'winRate': 100.0,
          },
        },
      ]);
      expect(model['currentForm'], [
        {
          'playerId': player.id,
          'weightedLegs': 18,
          'matches': 1,
          'wins': 1,
          'losses': 0,
          'winRate': 100.0,
          'scoring': 72.5,
          'average': 51.2,
          'checkoutQuote': 38.5,
        },
      ]);
      expect(model['bestPerformances'], [
        for (var occurrence = 0; occurrence < 2; occurrence++)
          {
            'type': 'score180',
            'playerName': 'Ada Dart',
            'playerProfileId': player.id,
            'value': 180,
            'playerId': player.id,
            'tournamentId': 'finished',
            'tournamentName': 'Vereinsturnier',
          },
      ]);
      final resources = await service.createVersion2Resources(model);
      expect(
        resources.keys,
        containsAll([
          'players',
          'calendar',
          'rankings',
          'statistics',
          'performance',
          'tournaments:1',
        ]),
      );
      expect(resources['players']!.keys, {
        'schemaVersion',
        'resource',
        'generatedAt',
        'players',
      });
      expect(resources['calendar']!.keys, {
        'schemaVersion',
        'resource',
        'generatedAt',
        'calendarEvents',
      });
      expect((resources['calendar']!['calendarEvents'] as List).length, 3);
      expect(resources['rankings']!.keys, {
        'schemaVersion',
        'resource',
        'generatedAt',
        'rankings',
        'rankingStandings',
        'eloHistory',
      });
      expect(resources['rankings']!['eloHistory'], isEmpty);
      expect(resources['statistics']!.keys, {
        'schemaVersion',
        'resource',
        'generatedAt',
        'statistics',
        'playerStatisticsByFilter',
        'clubStatisticsByFilter',
        'bestPerformances',
        'currentForm',
        'playerSpider',
      });
      expect((resources['statistics']!['currentForm'] as List).single, {
        'playerId': player.id,
        'weightedLegs': 18,
        'matches': 1,
        'wins': 1,
        'losses': 0,
        'winRate': 100.0,
        'scoring': 72.5,
        'average': 51.2,
        'checkoutQuote': 38.5,
      });
      expect(resources['performance'], {
        'schemaVersion': 2,
        'resource': 'performance',
        'generatedAt': model['generatedAt'],
        'monthlyPerformance': [
          {
            'playerId': player.id,
            'period': '2026-10',
            'year': 2026,
            'month': 10,
            'matches': 1,
            'wins': 1,
            'losses': 0,
            'winRate': 100.0,
            'weightedLegs': 18,
            'scoring': 72.5,
            'average': 51.2,
            'checkoutQuote': 38.5,
          },
        ],
        'monthlyClubPerformance': [
          {
            'year': 2026,
            'month': 10,
            'period': '2026-10',
            'matches': 0,
            'wins': 0,
            'losses': 0,
            'winRate': 0.0,
            'weightedLegs': 9,
            'scoring': 72.5,
            'average': 51.2,
            'checkoutQuote': 38.5,
          },
        ],
        'winRateSeries': [
          {
            'playerId': player.id,
            'period': '2026-10',
            'year': 2026,
            'month': 10,
            'matches': 1,
            'wins': 1,
            'losses': 0,
            'winRate': 100.0,
          },
        ],
        'clubWinRateSeries': [
          {
            'period': '2026-10',
            'year': 2026,
            'month': 10,
            'matches': 0,
            'wins': 0,
            'losses': 0,
            'winRate': 0.0,
          },
        ],
        'importedMonthlyStatistics': <Map<String, dynamic>>[],
        'currentForm': [
          {
            'playerId': player.id,
            'weightedLegs': 18,
            'matches': 1,
            'wins': 1,
            'losses': 0,
            'winRate': 100.0,
            'scoring': 72.5,
            'average': 51.2,
            'checkoutQuote': 38.5,
          },
        ],
        'playerSpider': [
          {
            'playerId': player.id,
            'player': {
              'scoring': 72.5,
              'average': 51.2,
              'checkoutPercent': 38.5,
              'bestPerformances': 2.0,
              'bestPerformanceRate': 100.0,
              'bestPerformancePerParticipation': 2.0,
              'participations': 1,
              'winRate': 100.0,
            },
            'clubAverage': {
              'scoring': 72.5,
              'average': 51.2,
              'checkoutPercent': 38.5,
              'bestPerformances': 2.0,
              'bestPerformanceRate': 100.0,
              'bestPerformancePerParticipation': 2.0,
              'participations': 1,
              'winRate': 100.0,
            },
            'clubMax': {
              'scoring': 72.5,
              'average': 51.2,
              'checkoutPercent': 38.5,
              'bestPerformances': 2.0,
              'bestPerformanceRate': 100.0,
              'bestPerformancePerParticipation': 2.0,
              'participations': 0,
              'winRate': 100.0,
            },
            'rankingMax': {
              'scoring': 72.5,
              'average': 51.2,
              'checkoutPercent': 38.5,
              'bestPerformances': 2.0,
              'bestPerformanceRate': 100.0,
              'bestPerformancePerParticipation': 2.0,
              'participations': 0,
              'winRate': 100.0,
            },
            'labels': [
              'Scoring',
              'Average',
              'Checkout%',
              'Bestleistungen pro Teilnahme',
              'Siegesrate',
            ],
          },
        ],
      });
      expect(
        model['monthlyPerformance'],
        resources['performance']!['monthlyPerformance'],
      );
      expect(
        model['monthlyClubPerformance'],
        resources['performance']!['monthlyClubPerformance'],
      );
      expect(
        model['winRateSeries'],
        resources['performance']!['winRateSeries'],
      );
      expect(
        model['clubWinRateSeries'],
        resources['performance']!['clubWinRateSeries'],
      );
      expect(
        model['importedMonthlyStatistics'],
        resources['performance']!['importedMonthlyStatistics'],
      );
      expect(resources['tournaments:1']!['completedTournaments'], [
        {
          'id': 'finished',
          'name': 'Vereinsturnier',
          'finishedAt': '2026-10-20T00:00:00.000Z',
          'startedAt': null,
          'createdAt':
              (model['completedTournaments'] as List).single['createdAt'],
          'playerCount': 2,
          'matchCount': 1,
          'mode': 'groups:round_robin',
          'hasImportedArchive': false,
          'winnerId': player.id,
          'winnerName': 'Ada Dart',
          'phaseKinds': ['table'],
        },
      ]);
      final serialized = model.toString();
      expect(serialized, isNot(contains('1990-01-01')));
      expect(
        (model['completedTournaments'] as List).toString(),
        isNot(contains('private-id')),
      );
      expect(serialized, isNot(contains('dartsSetupJson')));
    },
  );

  test(
    'publishes year statistics across all tournaments and ranking-only slices',
    () async {
      final player = await database.createPlayerProfile(
        id: 'player',
        firstName: 'Ada',
        lastName: 'Dart',
      );
      const ranking = LocalRanking(
        id: 'ranking',
        name: '2026',
        type: RankingType.series,
        participationPoints: 1,
        firstPlacePoints: 0,
        bestPerformancePoints: 0,
      );
      await database.saveLocalRanking(ranking);
      await database.setRankingPlayers(ranking.id, [player.id]);

      CreatedTournament tournament(String id, {required bool ranked}) {
        final participant = TournamentPlayer(
          profileId: player.id,
          name: player.displayName,
          isGenerated: false,
        );
        final opponent = TournamentPlayer(name: 'Opponent', isGenerated: true);
        final match = GroupMatch(
          homePlayer: participant,
          awayPlayer: opponent,
          round: 1,
          homeLegs: 3,
          awayLegs: 1,
          finishedAt: DateTime.utc(2026, 8, 1),
          bestPerformances: [
            BestPerformance(
              type: BestPerformanceType.score180,
              playerName: player.displayName,
              playerProfileId: player.id,
              value: 180,
            ),
          ],
        );
        return CreatedTournament(
          id: id,
          name: id,
          players: [participant, opponent],
          stages: const [],
          runStages: [
            GroupTournamentRunStage(
              name: 'Groups',
              groupPlayType: 'round_robin',
              groups: [
                TournamentGroup(
                  name: 'A',
                  playType: 'round_robin',
                  players: [participant, opponent],
                  matches: [match],
                ),
              ],
              qualificationPlan: null,
              tieBreakers: const [],
            ),
          ],
          rankingIds: ranked ? [ranking.id] : const [],
          finishedAt: DateTime.utc(2026, 8, 1),
        );
      }

      await tournamentStorage.saveTournament(
        tournament('ranked', ranked: true),
      );
      await tournamentStorage.saveTournament(
        tournament('friendly', ranked: false),
      );

      final model = await WebsiteReadModelService(
        database: database,
        tournamentStorage: tournamentStorage,
      ).create();
      final playerRows = (model['playerStatisticsByFilter'] as List)
          .cast<Map<String, dynamic>>();
      final allTournaments = playerRows.singleWhere(
        (row) => row['playerId'] == player.id && row['rankingId'] == null,
      );
      final selectedRanking = playerRows.singleWhere(
        (row) => row['playerId'] == player.id && row['rankingId'] == ranking.id,
      );
      final clubRows = (model['clubStatisticsByFilter'] as List)
          .cast<Map<String, dynamic>>();

      expect(allTournaments['year'], 2026);
      expect(allTournaments['tournaments'], 2);
      expect(allTournaments['matches'], 2);
      expect(allTournaments['bestPerformances'], {'score180': 2});
      expect(selectedRanking['tournaments'], 1);
      expect(selectedRanking['matches'], 1);
      expect(selectedRanking['bestPerformances'], {'score180': 1});
      expect(
        clubRows.singleWhere((row) => row['rankingId'] == null)['tournaments'],
        2,
      );
      expect(
        clubRows.singleWhere(
          (row) => row['rankingId'] == ranking.id,
        )['tournaments'],
        1,
      );
    },
  );

  test(
    'rankings resource publishes public Elo history by tournament',
    () async {
      final winner = await database.createPlayerProfile(
        firstName: 'Ada',
        lastName: 'Dart',
        country: '',
        city: '',
        dartsSetupJson: '',
      );
      final opponent = await database.createPlayerProfile(
        firstName: 'Bert',
        lastName: 'Dart',
        country: '',
        city: '',
        dartsSetupJson: '',
      );
      const ranking = LocalRanking(id: 'elo-ranking', name: 'Vereins-Elo');
      await database.saveLocalRanking(ranking);
      await database.setRankingPlayers(ranking.id, [winner.id, opponent.id]);

      final winnerPlayer = TournamentPlayer(
        profileId: winner.id,
        name: winner.displayName,
        isGenerated: false,
      );
      final opponentPlayer = TournamentPlayer(
        profileId: opponent.id,
        name: opponent.displayName,
        isGenerated: false,
      );
      final tournament = CreatedTournament(
        id: 'elo-cup',
        name: 'Frühjahrscup',
        players: [winnerPlayer, opponentPlayer],
        stages: const [],
        runStages: [
          GroupTournamentRunStage(
            name: 'Gruppen',
            groupPlayType: 'round_robin',
            groups: [
              TournamentGroup(
                name: 'Gruppe A',
                playType: 'round_robin',
                players: [winnerPlayer, opponentPlayer],
                matches: [
                  GroupMatch(
                    homePlayer: winnerPlayer,
                    awayPlayer: opponentPlayer,
                    round: 1,
                    homeLegs: 2,
                    awayLegs: 0,
                    finishedAt: DateTime.utc(2026, 10, 20, 20),
                  ),
                ],
              ),
            ],
            qualificationPlan: null,
            tieBreakers: const [],
          ),
        ],
        rankingIds: [ranking.id],
        tournamentDate: DateTime(2026, 10, 20),
        finishedAt: DateTime.utc(2026, 10, 20, 21),
      );
      await tournamentStorage.saveTournament(tournament);

      final model = await WebsiteReadModelService(
        database: database,
        tournamentStorage: tournamentStorage,
      ).create();
      final records = (model['eloHistory'] as List)
          .cast<Map<String, dynamic>>();
      expect(records, hasLength(2));
      final winnerRecord = records.singleWhere(
        (record) => record['playerId'] == winner.id,
      );
      expect(winnerRecord['rankingId'], ranking.id);
      expect(winnerRecord['tournamentId'], tournament.id);
      expect(winnerRecord['tournamentName'], tournament.name);
      expect(
        winnerRecord['occurredAt'],
        tournament.tournamentDate!.toUtc().toIso8601String(),
      );
      expect(winnerRecord['ratingAfter'], greaterThan(ranking.startRating));
      expect(
        winnerRecord['delta'],
        winnerRecord['ratingAfter'] - ranking.startRating,
      );

      final resources = await WebsiteReadModelService(
        database: database,
        tournamentStorage: tournamentStorage,
      ).createVersion2Resources(model);
      expect(resources['rankings']!['eloHistory'], records);
    },
  );

  test(
    'performance API keeps imported metrics separate from derived match counts',
    () async {
      final player = await database.createPlayerProfile(
        firstName: 'Ada',
        lastName: 'Dart',
        country: 'DE',
        city: 'Berlin',
      );
      await database.saveMonthlyPlayerPerformances([
        MonthlyPlayerPerformance(
          playerProfileId: player.id,
          sourcePlayerName: player.displayName,
          month: '2026-09',
          threeDartAverage: 54.2,
          firstNineAverage: 62.7,
          checkoutPercentage: null,
          legs: 36,
          matches: 12,
        ),
      ]);

      final service = WebsiteReadModelService(
        database: database,
        tournamentStorage: tournamentStorage,
      );
      final resources = await service.createVersion2Resources(
        await service.create(),
      );
      final monthly = (resources['performance']!['monthlyPerformance'] as List)
          .cast<Map<String, dynamic>>();

      expect(monthly, [
        {
          'playerId': player.id,
          'period': '2026-09',
          'year': 2026,
          'month': 9,
          'matches': 0,
          'wins': 0,
          'losses': 0,
          'winRate': 0.0,
          'weightedLegs': 36,
          'scoring': 62.7,
          'average': 54.2,
          'checkoutQuote': null,
        },
      ]);
      expect(resources['performance']!['importedMonthlyStatistics'], [
        {
          'playerId': player.id,
          'sourcePlayerName': player.displayName,
          'period': '2026-09',
          'year': 2026,
          'month': 9,
          'threeDartAverage': 54.2,
          'firstNineAverage': 62.7,
          'checkoutPercentage': null,
          'legs': 36,
          'matches': 12,
        },
      ]);
      final monthlyClubPerformance =
          resources['performance']!['monthlyClubPerformance'] as List;
      expect(monthlyClubPerformance, hasLength(1));
      final clubMonth = monthlyClubPerformance.single as Map<String, dynamic>;
      expect(clubMonth['year'], 2026);
      expect(clubMonth['month'], 9);
      expect(clubMonth['period'], '2026-09');
      expect(clubMonth['matches'], 0);
      expect(clubMonth['wins'], 0);
      expect(clubMonth['losses'], 0);
      expect(clubMonth['winRate'], 0.0);
      expect(clubMonth['weightedLegs'], 18);
      expect(clubMonth['scoring'], closeTo(62.7, 0.0001));
      expect(clubMonth['average'], 54.2);
      expect(clubMonth['checkoutQuote'], isNull);
    },
  );

  test(
    'publishes the new best-performance categories and Bullseye details',
    () async {
      final player = await database.createPlayerProfile(
        firstName: 'Ada',
        lastName: 'Dart',
        country: '',
        city: '',
        dartsSetupJson: '',
      );
      final participant = TournamentPlayer(
        profileId: player.id,
        name: player.displayName,
        isGenerated: false,
      );
      final opponent = TournamentPlayer(name: 'Bert', isGenerated: true);
      final tournament = CreatedTournament(
        id: 'performance-categories',
        name: 'Leistungsturnier',
        players: [participant, opponent],
        stages: const [],
        runStages: [
          GroupTournamentRunStage(
            name: 'Gruppen',
            groupPlayType: 'round_robin',
            groups: [
              TournamentGroup(
                name: 'Gruppe A',
                playType: 'round_robin',
                players: [participant, opponent],
                matches: [
                  GroupMatch(
                    homePlayer: participant,
                    awayPlayer: opponent,
                    round: 1,
                    homeLegs: 2,
                    awayLegs: 1,
                    bestPerformances: [
                      BestPerformance(
                        type: BestPerformanceType.bigFish170,
                        playerName: player.displayName,
                        playerProfileId: player.id,
                      ),
                      BestPerformance(
                        type: BestPerformanceType.score171Plus,
                        playerName: player.displayName,
                        playerProfileId: player.id,
                      ),
                      BestPerformance(
                        type: BestPerformanceType.bullseyeFinish,
                        playerName: player.displayName,
                        playerProfileId: player.id,
                        details: 'Bullseye innen',
                      ),
                    ],
                  ),
                ],
              ),
            ],
            qualificationPlan: null,
            tieBreakers: const [],
          ),
        ],
        finishedAt: DateTime.utc(2026, 10, 20),
      );
      await tournamentStorage.saveTournament(tournament);

      final model = await WebsiteReadModelService(
        database: database,
        tournamentStorage: tournamentStorage,
      ).create();

      final published = model['bestPerformances'] as List<Map<String, dynamic>>;
      expect(
        published.map((entry) => entry['type']),
        containsAll(['bigFish170', 'score171Plus', 'bullseyeFinish']),
      );
      expect(
        published.singleWhere(
          (entry) => entry['type'] == 'bullseyeFinish',
        )['details'],
        'Bullseye innen',
      );
    },
  );

  test('does not expose a reopened tournament until it is finalized', () {
    final tournament = CreatedTournament(
      name: 'Korrigierbares Turnier',
      players: const [],
      stages: const [],
      runStages: const [],
      finishedAt: DateTime.utc(2026, 10, 20),
      reopenedForCorrections: true,
    );

    expect(WebsiteReadModelService.completedTournaments([tournament]), isEmpty);
  });

  test(
    'publishes tournament summaries as independent versioned pages',
    () async {
      for (var index = 1; index <= 12; index++) {
        await tournamentStorage.saveTournament(
          CreatedTournament(
            id: 'tournament-$index',
            name: 'Turnier $index',
            players: const [],
            stages: const [],
            runStages: const [],
            finishedAt: DateTime.utc(2026, 10, index),
          ),
        );
      }

      final service = WebsiteReadModelService(
        database: database,
        tournamentStorage: tournamentStorage,
      );
      final model = await service.create();
      final resources = await service.createVersion2Resources(model);

      expect(resources.keys.where((key) => key.startsWith('tournaments:')), [
        'tournaments:1',
        'tournaments:2',
      ]);
      expect(
        (resources['tournaments:1']!['completedTournaments'] as List).length,
        10,
      );
      expect(
        (resources['tournaments:1']!['tournamentPage'] as Map)['hasMore'],
        isTrue,
      );
      expect(
        (resources['tournaments:2']!['completedTournaments'] as List).length,
        2,
      );
      expect(
        (resources['tournaments:2']!['tournamentPage'] as Map)['hasMore'],
        isFalse,
      );
      expect(
        WebsiteReadModelService.version2ResourceObjectName(
          'tournaments',
          page: 2,
        ),
        'website-v2-tournaments-page-2.json',
      );
    },
  );

  test('publishes achievements as an independent version-2 resource', () async {
    final player = await database.createPlayerProfile(
      firstName: 'Johannes',
      lastName: 'Rau',
    );
    const ranking = LocalRanking(
      id: 'achievements-ranking',
      name: 'Vereinsrangliste',
      achievementsEnabled: true,
      achievementTargets: {'tournament_participation_5': 9},
      achievementAlternativeTargets: {'legs_lost_10': 8},
      achievementParameters: {'elo_upset': 350},
      requireMinimumParticipations: true,
      minimumParticipations: 4,
    );
    await database.saveLocalRanking(ranking);
    await database.setRankingPlayers(ranking.id, [player.id]);
    await tournamentStorage.saveTournament(
      CreatedTournament(
        id: 'achievement-event',
        name: 'Turnier',
        players: const [],
        stages: const [],
        runStages: const [],
        rankingIds: [ranking.id],
        finishedAt: DateTime.utc(2026, 10, 20),
      ),
    );

    final service = WebsiteReadModelService(
      database: database,
      tournamentStorage: tournamentStorage,
    );
    final model = await service.create();
    final resources = await service.createVersion2Resources(model);
    final achievements = resources['achievements']!;
    final rankingsResource = resources['rankings']!;
    final rankings = (rankingsResource['rankings'] as List)
        .cast<Map<String, dynamic>>();
    final publishedRanking = rankings.singleWhere(
      (item) => item['id'] == ranking.id,
    );
    expect(publishedRanking['requireMinimumParticipations'], isTrue);
    expect(publishedRanking['minimumParticipations'], 4);
    expect(publishedRanking['achievementsEnabled'], isTrue);
    expect(publishedRanking['achievementTargets'], {
      'tournament_participation_5': 9,
    });
    expect(publishedRanking['achievementAlternativeTargets'], {
      'legs_lost_10': 8,
    });
    expect(publishedRanking['achievementParameters'], {'elo_upset': 350});
    final standings =
        achievements['rankingAchievements'] as List<Map<String, dynamic>>;

    expect(standings, hasLength(1));
    expect(standings.single['rankingId'], ranking.id);
    final players = standings.single['players'] as List<Map<String, dynamic>>;
    expect(players, hasLength(1));
    expect(players.single['playerId'], player.id);
    expect(players.single['achievements'], isNotEmpty);
    final participation = (players.single['achievements'] as List)
        .cast<Map<String, dynamic>>()
        .singleWhere(
          (achievement) => achievement['id'] == 'tournament_participation_5',
        );
    expect(participation['target'], 9);
    final lossAlternative = (players.single['achievements'] as List)
        .cast<Map<String, dynamic>>()
        .singleWhere((achievement) => achievement['id'] == 'legs_lost_10');
    expect(lossAlternative['alternativeTarget'], 8);
    expect(
      lossAlternative['alternativeDescription'],
      'Gewinne 8 Matches zu Null.',
    );
    expect(achievements['schemaVersion'], 2);
    expect(achievements['resource'], 'achievements');
  });

  test(
    'performance API derives win/loss counts from assigned tournaments',
    () async {
      final player = await database.createPlayerProfile(
        firstName: 'Ada',
        lastName: 'Dart',
      );
      await database.savePlayerMonthlyPerformance(
        PlayerMonthlyPerformance(
          playerId: player.id,
          year: 2026,
          month: 10,
          weightedLegs: 20,
          // Manually stored values must never reach the API.
          matches: 10,
          wins: 7,
          losses: 3,
          average: 50,
        ),
      );
      final participant = TournamentPlayer(
        profileId: player.id,
        name: player.displayName,
        isGenerated: false,
      );
      final opponent = TournamentPlayer.generated(2);
      await tournamentStorage.saveTournament(
        CreatedTournament(
          id: 'performance-month',
          name: 'Oktoberturnier',
          players: [participant, opponent],
          stages: const [],
          runStages: [
            GroupTournamentRunStage(
              name: 'Gruppe',
              groupPlayType: 'round_robin',
              qualificationPlan: null,
              tieBreakers: defaultGroupTieBreakers,
              groups: [
                TournamentGroup(
                  name: 'Gruppe A',
                  playType: 'round_robin',
                  players: [participant, opponent],
                  matches: [
                    GroupMatch(
                      homePlayer: participant,
                      awayPlayer: opponent,
                      round: 1,
                      homeLegs: 3,
                      awayLegs: 1,
                      finishedAt: DateTime(2026, 10, 10),
                    ),
                    GroupMatch(
                      homePlayer: participant,
                      awayPlayer: opponent,
                      round: 2,
                      homeLegs: 3,
                      awayLegs: 2,
                      finishedAt: DateTime(2026, 10, 15),
                    ),
                    GroupMatch(
                      homePlayer: participant,
                      awayPlayer: opponent,
                      round: 3,
                      homeLegs: 1,
                      awayLegs: 3,
                      finishedAt: DateTime(2026, 10, 20),
                    ),
                  ],
                ),
              ],
            ),
          ],
          tournamentDate: DateTime(2026, 10, 20),
          finishedAt: DateTime(2026, 10, 20),
        ),
      );
      final service = WebsiteReadModelService(
        database: database,
        tournamentStorage: tournamentStorage,
        clock: () => DateTime(2026, 11, 3),
      );

      final model = await service.create();
      final currentForm =
          (model['currentForm'] as List).single as Map<String, dynamic>;
      expect(currentForm, containsPair('matches', 3));
      expect(currentForm, containsPair('wins', 2));
      expect(currentForm, containsPair('losses', 1));
      expect(currentForm['winRate'], closeTo(66.666, 0.001));

      final resources = await service.createVersion2Resources(model);
      final monthly =
          (resources['performance']!['monthlyPerformance'] as List).single
              as Map<String, dynamic>;
      expect(monthly, containsPair('matches', 3));
      expect(monthly, containsPair('wins', 2));
      expect(monthly, containsPair('losses', 1));
      expect(monthly['winRate'], closeTo(66.666, 0.001));

      final club =
          (resources['performance']!['monthlyClubPerformance'] as List).single
              as Map<String, dynamic>;
      expect(club, containsPair('matches', 1));
      expect(club, containsPair('wins', 1));
      expect(club, containsPair('losses', 0));
      expect(club['winRate'], closeTo(100, 0.001));

      final winRateSeries =
          (resources['performance']!['winRateSeries'] as List).single
              as Map<String, dynamic>;
      expect(winRateSeries, containsPair('playerId', player.id));
      expect(winRateSeries, containsPair('period', '2026-10'));
      expect(winRateSeries, containsPair('matches', 3));
      expect(winRateSeries, containsPair('wins', 2));
      expect(winRateSeries, containsPair('losses', 1));
      expect(winRateSeries['winRate'], closeTo(66.666, 0.001));
      expect(winRateSeries, isNot(containsPair('weightedLegs', 20)));

      final clubWinRateSeries =
          (resources['performance']!['clubWinRateSeries'] as List).single
              as Map<String, dynamic>;
      expect(clubWinRateSeries, containsPair('period', '2026-10'));
      expect(clubWinRateSeries, containsPair('matches', 1));
      expect(clubWinRateSeries, containsPair('wins', 1));
      expect(clubWinRateSeries, containsPair('losses', 0));
      expect(clubWinRateSeries['winRate'], closeTo(100, 0.001));
      expect(clubWinRateSeries, isNot(containsPair('playerId', anything)));
      expect(clubWinRateSeries, isNot(containsPair('weightedLegs', anything)));
    },
  );

  test(
    'trashed completed tournaments stay out of the API until restored',
    () async {
      final completed = CreatedTournament(
        id: 'trashed-completed',
        name: 'Papierkorb Turnier',
        players: const [],
        stages: const [],
        runStages: const [],
        finishedAt: DateTime.utc(2026, 10, 20),
      );
      await tournamentStorage.saveTournament(completed);
      await tournamentStorage.deleteTournament(completed.id);

      final trash = TournamentTrash(
        file: File(
          '${directory.path}${Platform.pathSeparator}tournament_trash.json',
        ),
      );
      final entry = (await trash.list()).singleWhere(
        (item) =>
            item.tournamentId == completed.id &&
            item.reason == TournamentTrashReason.deleted,
      );
      final service = WebsiteReadModelService(
        database: database,
        tournamentStorage: tournamentStorage,
      );

      final trashedModel = await service.create();
      expect(trashedModel['completedTournaments'], isEmpty);
      final trashedResources = await service.createVersion2Resources(
        trashedModel,
      );
      expect(
        trashedResources['tournaments:1']!['completedTournaments'],
        isEmpty,
      );

      await tournamentStorage.saveTournamentWithIntent(
        entry.toTournament(),
        allowUnfinishingCompleted: true,
      );
      await trash.remove(entry.entryId);

      final restoredModel = await service.create();
      expect(
        (restoredModel['completedTournaments'] as List).single['id'],
        completed.id,
      );
    },
  );

  test(
    'publishes winner and table/knockout phase views for detail pages',
    () async {
      final champion = await database.createPlayerProfile(
        firstName: 'Ada',
        lastName: 'Dart',
      );
      final rival = await database.createPlayerProfile(
        firstName: 'Bert',
        lastName: 'Dart',
      );
      final championPlayer = TournamentPlayer(
        profileId: champion.id,
        name: champion.displayName,
        isGenerated: false,
      );
      final rivalPlayer = TournamentPlayer(
        profileId: rival.id,
        name: rival.displayName,
        isGenerated: false,
      );
      final tournament = CreatedTournament(
        id: 'table-and-knockout',
        name: 'Finale',
        players: [championPlayer, rivalPlayer],
        stages: const [],
        runStages: [
          GroupTournamentRunStage(
            name: 'Gruppen',
            groupPlayType: 'round_robin',
            qualificationPlan: null,
            tieBreakers: defaultGroupTieBreakers,
            groups: [
              TournamentGroup(
                name: 'Gruppe A',
                playType: 'round_robin',
                players: [championPlayer, rivalPlayer],
                matches: [
                  GroupMatch(
                    homePlayer: championPlayer,
                    awayPlayer: rivalPlayer,
                    round: 1,
                    homeLegs: 3,
                    awayLegs: 1,
                    finishedAt: DateTime.utc(2026, 10, 20),
                  ),
                ],
              ),
            ],
          ),
          KnockoutTournamentRunStage(
            name: 'K.-o.-Runde',
            rounds: [
              [
                GroupMatch(
                  homePlayer: championPlayer,
                  awayPlayer: rivalPlayer,
                  round: 1,
                  homeLegs: 3,
                  awayLegs: 2,
                  finishedAt: DateTime.utc(2026, 10, 21),
                ),
              ],
            ],
          ),
        ],
        finishedAt: DateTime.utc(2026, 10, 21),
      );
      await tournamentStorage.saveTournament(tournament);

      final service = WebsiteReadModelService(
        database: database,
        tournamentStorage: tournamentStorage,
      );
      final model = await service.create();
      final published =
          (model['completedTournaments'] as List).single
              as Map<String, dynamic>;
      expect(published['winnerId'], champion.id);
      expect(published['winnerName'], champion.displayName);
      expect(published['phaseKinds'], ['table', 'knockout']);
      final phaseViews = (published['phaseViews'] as List)
          .cast<Map<String, dynamic>>();
      expect(phaseViews.map((view) => view['type']), ['table', 'knockout']);
      expect(phaseViews.map((view) => view['stageKind']), [
        'groups',
        'knockout',
      ]);
      expect(phaseViews.first['groups'], isNotEmpty);
      expect(phaseViews.last['rounds'], isNotEmpty);

      final index = WebsiteReadModelService.createTournamentIndex(model);
      final indexed =
          (index['completedTournaments'] as List).single
              as Map<String, dynamic>;
      expect(indexed['winnerId'], champion.id);
      expect(indexed['winnerName'], champion.displayName);
      expect(indexed['phaseKinds'], ['table', 'knockout']);
      expect(indexed['phaseSummaries'], [
        {'kind': 'table', 'playType': 'round_robin', 'qualifierCount': 2},
        {'kind': 'knockout', 'mode': 'single_knockout'},
      ]);
      expect(indexed, isNot(containsPair('phaseViews', anything)));

      final resources = await service.createVersion2Resources(model);
      final paged =
          (resources['tournaments:1']!['completedTournaments'] as List).single
              as Map<String, dynamic>;
      expect(paged['winnerId'], champion.id);
      expect(paged['winnerName'], champion.displayName);
      expect(paged['phaseKinds'], ['table', 'knockout']);
      expect(paged['phaseSummaries'], indexed['phaseSummaries']);
      expect(paged, isNot(containsPair('phaseViews', anything)));
    },
  );

  test('compact index tolerates legacy read models without winner data', () {
    final index = WebsiteReadModelService.createTournamentIndex({
      'generatedAt': '2026-10-28T00:00:00.000Z',
      'completedTournaments': [
        {
          'id': 'legacy',
          'name': 'Legacy',
          'finishedAt': '2026-10-20T00:00:00.000Z',
          'startedAt': null,
          'createdAt': '2026-10-19T00:00:00.000Z',
          'players': const [],
        },
      ],
    });
    final summary =
        (index['completedTournaments'] as List).single as Map<String, dynamic>;
    expect(summary['winnerId'], isNull);
    expect(summary['winnerName'], isNull);
    expect(summary['phaseKinds'], isEmpty);
  });
}
