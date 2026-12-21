import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dart_tournament_manager/app/app_bootstrap.dart';
import 'package:dart_tournament_manager/features/backups/data/backup_service.dart';
import 'package:dart_tournament_manager/features/calendar/domain/calendar_event.dart';
import 'package:dart_tournament_manager/features/league/domain/league_match.dart';
import 'package:dart_tournament_manager/features/rankings/domain/local_ranking.dart';
import 'package:dart_tournament_manager/features/settings/data/planning_settings_storage.dart';
import 'package:dart_tournament_manager/features/statistics/domain/monthly_player_performance.dart';
import 'package:dart_tournament_manager/features/tournaments/data/app_database.dart';
import 'package:dart_tournament_manager/features/tournaments/data/tournament_storage.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_planning_parameters.dart';
import 'package:dart_tournament_manager/shared/persistence/storage_access.dart';

void main() {
  late Directory root;
  late BackupService service;
  late TournamentStorage tournaments;
  late LocalAppDatabase database;
  late String profileId;
  setUp(() async {
    StorageAccess.restartRequired.value = false;
    root = await Directory.systemTemp.createTemp('backup_test_');
    final data = Directory('${root.path}/data');
    await data.create();
    service = BackupService(
      files: {
        for (final name in BackupService.names)
          name: File('${data.path}/$name'),
      },
      backupDirectory: Directory('${data.path}/backups'),
    );
    tournaments = TournamentStorage(file: service.files['tournaments.json']);
    database = LocalAppDatabase(baseDirectory: data);
  });
  tearDown(() async {
    StorageAccess.restartRequired.value = false;
    await root.delete(recursive: true);
  });

  Future<void> seed() async {
    await tournaments.saveTournament(
      CreatedTournament(
        name: 'Gesichert',
        players: [],
        stages: [],
        runStages: [
          KnockoutTournamentRunStage(
            name: 'Finale',
            rounds: [
              [
                GroupMatch(
                    round: 1,
                    homePlayer: TournamentPlayer.generated(1),
                    awayPlayer: TournamentPlayer.generated(2),
                  )
                  ..homeLegs = 2
                  ..awayLegs = 1,
              ],
            ],
          ),
        ],
      ),
    );
    final profile = await database.createPlayerProfile(
      displayName: 'Eigener Teilnehmer',
    );
    profileId = profile.id;
    await database.saveMonthlyPlayerPerformances([
      MonthlyPlayerPerformance(
        playerProfileId: profile.id,
        sourcePlayerName: profile.displayName,
        month: '2026-09',
        threeDartAverage: 53.4,
        firstNineAverage: 62.1,
        checkoutPercentage: null,
        legs: 42,
        matches: 13,
      ),
    ]);
    await PlanningSettingsStorage(
      file: service.files['planning_settings.json'],
    ).save(
      TournamentPlanningParameters.fromValues({
        PlanningParameter.maximumGroups: 7,
      }),
    );
  }

  test('default backup service maps every store to its own file', () async {
    final created = await BackupService.create();

    expect(created.files.keys.toSet(), BackupService.names.toSet());
    expect(
      created.files['tournaments.json.v22.bak']!.path,
      '${created.files['tournaments.json']!.path}.v22.bak',
    );
    expect(
      created.files['app_database.sqlite']!.path,
      endsWith('app_database.sqlite'),
    );
    expect(
      created.files['planning_settings.json']!.path,
      endsWith('planning_settings.json'),
    );
    expect(
      created.files['user_settings.json']!.path,
      endsWith('user_settings.json'),
    );
    expect(created.backupDirectory.path, endsWith('backups'));
  });

  test('backup inspection rejects phases above the match limit', () async {
    final home = TournamentPlayer.generated(1);
    final away = TournamentPlayer.generated(2);
    final oversized = CreatedTournament(
      name: 'Zu groß',
      players: [home, away],
      stages: const [],
      runStages: [
        GroupTournamentRunStage(
          name: 'Vorrunde',
          groupPlayType: 'round_robin',
          qualificationPlan: null,
          tieBreakers: const [],
          groups: [
            TournamentGroup(
              name: 'Gruppe A',
              playType: 'round_robin',
              players: [home, away],
              matches: [
                for (var index = 0; index < 501; index++)
                  GroupMatch(
                    round: index + 1,
                    homePlayer: home,
                    awayPlayer: away,
                  ),
              ],
            ),
          ],
        ),
      ],
    );
    await service.files['tournaments.json']!.writeAsString(
      jsonEncode({
        'schemaVersion': TournamentStorage.schemaVersion,
        'tournaments': [oversized.toJson()],
      }),
    );

    await expectLater(service.exportBytes(), throwsFormatException);
  });

  test('worker export creates an inspectable consistent backup', () async {
    await seed();

    final bytes = await service.exportBytesOnWorker();
    final preview = await service.inspect(bytes);

    expect(preview.tournaments, 1);
    expect(preview.files, hasLength(3));
  });

  test('update backup accepts saved matches with uneven singles', () async {
    final league = LeagueMatch.adjusted(
      homeTeam: 'Heim',
      awayTeam: 'Gast',
      homePlayers: ['H1', 'H2', 'H3', 'H4'],
      awayPlayers: ['G1', 'G2', 'G3', 'G4'],
      singlesPerPlayer: 2,
      doublesCount: 0,
    )..games[0].home[0] = 1;
    await tournaments.saveTournament(
      CreatedTournament(
        name: 'Freundschaftsspiel',
        players: [],
        stages: [],
        runStages: [],
        leagueMatch: league,
      ),
    );

    final preview = await service.inspect(await service.exportBytes());

    expect(preview.tournaments, 1);
  });

  test(
    'all active stores roundtrip with results and a pre-restore backup',
    () async {
      await seed();
      final bytes = await service.exportBytes();
      final preview = await service.inspect(bytes);
      expect(preview.tournaments, 1);
      expect(preview.files.length, 3);
      await tournaments.saveTournament(
        CreatedTournament(name: 'Neu', players: [], stages: [], runStages: []),
      );
      final before = await service.files['tournaments.json']!.readAsString();
      final safety = await service.restore(preview);
      expect(StorageAccess.restartRequired.value, isTrue);
      await expectLater(tournaments.loadTournaments(), throwsStateError);
      // Simulate a new process: old controllers cannot continue in the real app.
      StorageAccess.restartRequired.value = false;
      final restored = await tournaments.loadTournaments();
      expect(restored.single.name, 'Gesichert');
      expect(
        (restored.single.runStages.single as KnockoutTournamentRunStage)
            .matches
            .single
            .homeLegs,
        2,
      );
      expect(
        (await database.loadPlayerProfiles()).any(
          (p) => p.displayName == 'Eigener Teilnehmer',
        ),
        isTrue,
      );
      final restoredMonthly = await database.loadMonthlyPlayerPerformances({
        profileId,
      });
      expect(restoredMonthly, hasLength(1));
      expect(restoredMonthly.single.month, '2026-09');
      expect(restoredMonthly.single.threeDartAverage, 53.4);
      expect(restoredMonthly.single.firstNineAverage, 62.1);
      expect(restoredMonthly.single.checkoutPercentage, isNull);
      expect(restoredMonthly.single.legs, 42);
      expect(restoredMonthly.single.matches, 13);
      expect(
        (await PlanningSettingsStorage(
          file: service.files['planning_settings.json'],
        ).load()).value(PlanningParameter.maximumGroups),
        7,
      );
      final original =
          jsonDecode(
                await safety.readAsString(),
              )['files']['tournaments.json']['data']
              as String;
      expect(utf8.decode(base64Decode(original)), before);
    },
  );

  test(
    'backup preview summarizes the data that will be synchronized',
    () async {
      await seed();
      await database.saveLocalRanking(
        const LocalRanking(id: 'elo', name: 'Vereinsrangliste'),
      );
      await database.saveCalendarEvent(
        CalendarEvent(
          id: 'club-night',
          title: 'Vereinsabend',
          date: DateTime(2026, 9, 10),
        ),
      );
      final tournament = (await tournaments.loadTournaments()).single
        ..finishedAt = DateTime.utc(2026, 9, 10);
      await tournaments.saveTournament(tournament);

      final preview = await service.inspect(await service.exportBytes());

      expect(preview.inventory.players, 1);
      expect(preview.inventory.performanceStatRecords, greaterThan(0));
      expect(preview.inventory.calendarEntries, 1);
      expect(preview.inventory.completedTournaments, 1);
      expect(preview.inventory.rankingSettings, hasLength(1));
      expect(
        preview.inventory.rankingSettings.single,
        isA<RankingInventoryEntry>(),
      );
      expect(
        preview.inventory.rankingSettings.single.settingsFingerprint,
        isNotEmpty,
      );
      expect(preview.inventory.rankingSettings.single.updatedAt, isNotNull);
    },
  );

  test('ranking settings comparison reports changes without exposing JSON', () {
    const local = [
      RankingInventoryEntry(
        id: 'one',
        name: 'Vereinsrangliste',
        type: 'elo',
        updatedAt: null,
        settingsFingerprint: 'changed',
      ),
      RankingInventoryEntry(
        id: 'new',
        name: 'Neue Rangliste',
        type: 'series',
        updatedAt: null,
        settingsFingerprint: 'new-settings',
      ),
    ];
    const cloud = [
      RankingInventoryEntry(
        id: 'one',
        name: 'Vereinsrangliste',
        type: 'elo',
        updatedAt: null,
        settingsFingerprint: 'old',
      ),
      RankingInventoryEntry(
        id: 'removed',
        name: 'Alte Rangliste',
        type: 'series',
        updatedAt: null,
        settingsFingerprint: 'old-settings',
      ),
    ];

    final comparison = RankingSettingsComparison.compare(local, cloud);

    expect(comparison.changed, 1);
    expect(comparison.added, 1);
    expect(comparison.removed, 1);
    expect(comparison.unchanged, 0);
  });

  test(
    'update backup validates current schema 25 without a cross-store proof file',
    () async {
      const current =
          '{"schemaVersion":25,"tournaments":[],"cache":{"marker":"keep"}}';
      final tournamentFile = service.files['tournaments.json']!;
      await tournamentFile.writeAsString(current);

      final bytes = await service.exportBytes();
      final preview = await service.inspect(bytes);

      expect(preview.tournaments, 0);
      expect(await tournamentFile.readAsString(), current);
      final archive = jsonDecode(utf8.decode(bytes)) as Map;
      final saved = base64Decode(
        archive['files']['tournaments.json']['data'] as String,
      );
      expect(utf8.decode(saved), current);
    },
  );

  test('schema 24 backup retains its exact v22 proof file', () async {
    final tournamentFile = service.files['tournaments.json']!;
    final proofFile = service.files['tournaments.json.v22.bak']!;
    const content = '{"schemaVersion":24,"tournaments":[]}';
    const proof = '{"schemaVersion":22,"tournaments":[]}';
    await tournamentFile.writeAsString(content);
    await proofFile.writeAsString(proof);

    final bytes = await service.exportBytes();
    final preview = await service.inspect(bytes);
    final exported = jsonDecode(utf8.decode(bytes)) as Map;
    final files = exported['files'] as Map;
    expect(preview.tournaments, 0);
    expect(
      files['tournaments.json.v22.bak']['data'],
      base64Encode(utf8.encode(proof)),
    );
    expect(await tournamentFile.readAsString(), content);
    expect(await proofFile.readAsString(), proof);

    final tournamentOnly = await service.exportBytes(
      categories: const {'tournaments.json'},
    );
    final tournamentOnlyFiles =
        (jsonDecode(utf8.decode(tournamentOnly)) as Map)['files'] as Map;
    expect(
      tournamentOnlyFiles['tournaments.json.v22.bak']['data'],
      base64Encode(utf8.encode(proof)),
    );
    expect(tournamentOnlyFiles['app_database.sqlite'], isNull);

    final tournamentOnlyPreview = await service.inspect(tournamentOnly);
    await service.restore(
      tournamentOnlyPreview,
      selectedCategories: const {'tournaments.json'},
      restartApp: false,
    );
    expect(await proofFile.readAsString(), proof);
  });

  test(
    'unknown versions, paths and checksums are rejected without writes',
    () async {
      await seed();
      final bytes = await service.exportBytes();
      final before = await service.files['tournaments.json']!.readAsBytes();
      for (final kind in [
        'version',
        'path',
        'checksum',
        'storeVersion',
        'invalidDatabase',
      ]) {
        final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        switch (kind) {
          case 'version':
            json['version'] = 99;
          case 'path':
            (json['files'] as Map)['../outside'] = null;
          case 'checksum':
            json['files']['tournaments.json']['sha256'] = 'wrong';
          case 'storeVersion':
            final data = utf8.encode('{"schemaVersion":99,"tournaments":[]}');
            json['files']['tournaments.json'] = {
              'data': base64Encode(data),
              'sha256': sha256.convert(data).toString(),
            };
          case 'invalidDatabase':
            final data = utf8.encode('not a database');
            json['files']['app_database.sqlite'] = {
              'data': base64Encode(data),
              'sha256': sha256.convert(data).toString(),
            };
        }
        await expectLater(
          service.inspect(utf8.encode(jsonEncode(json))),
          throwsA(anything),
        );
        expect(await service.files['tournaments.json']!.readAsBytes(), before);
      }
    },
  );

  test('interrupted restore is rolled back on next startup', () async {
    await seed();
    final bytes = await service.exportBytes();
    final journal = File(
      '${service.backupDirectory.path}/restore_transaction/original.dartbackup',
    );
    await journal.parent.create(recursive: true);
    await journal.writeAsBytes(bytes);
    await service.files['tournaments.json']!.writeAsString('interrupted');
    await service.recoverInterruptedRestore();
    expect((await tournaments.loadTournaments()).single.name, 'Gesichert');
    expect(await journal.parent.exists(), isFalse);
  });

  test(
    'failed restore recovery preserves its journal and reports its path',
    () async {
      await seed();
      final journal = File(
        '${service.backupDirectory.path}/restore_transaction/original.dartbackup',
      );
      await journal.parent.create(recursive: true);
      await journal.writeAsString('not a backup archive');
      final tournamentFile = service.files['tournaments.json']!;
      final originalTournamentBytes = await tournamentFile.readAsBytes();

      await expectLater(
        service.recoverInterruptedRestore(),
        throwsA(isA<FormatException>()),
      );

      expect(await journal.readAsString(), 'not a backup archive');
      expect(await tournamentFile.readAsBytes(), originalTournamentBytes);
      final message = AppBootstrap.formatRestoreRecoveryFailure(
        const FormatException('Ungültiges Journal'),
        transactionPath: service.restoreTransactionDirectory.path,
      );
      expect(message, contains('FormatException: Ungültiges Journal'));
      expect(message, contains(service.restoreTransactionDirectory.path));
    },
  );

  test('committed restore is retained during startup cleanup', () async {
    await seed();
    final journal = File(
      '${service.backupDirectory.path}/restore_transaction/original.dartbackup',
    );
    await journal.parent.create(recursive: true);
    await journal.writeAsBytes(await service.exportBytes());
    await File('${journal.parent.path}/committed').writeAsString('1');
    await tournaments.saveTournament(
      CreatedTournament(name: 'Neu', players: [], stages: [], runStages: []),
    );
    await service.recoverInterruptedRestore();
    expect((await tournaments.loadTournaments()).length, 2);
  });

  test('failure after first replacement restores original files', () async {
    await seed();
    final preview = await service.inspect(await service.exportBytes());
    await tournaments.saveTournament(
      CreatedTournament(name: 'Neu', players: [], stages: [], runStages: []),
    );
    final before = await service.files['tournaments.json']!.readAsString();
    final blocker = File('${root.path}/not_a_directory');
    await blocker.writeAsString('block');
    final brokenDestination = BackupService(
      files: {
        ...service.files,
        'app_database.sqlite': File('${blocker.path}/app_database.sqlite'),
      },
      backupDirectory: service.backupDirectory,
    );
    await expectLater(
      brokenDestination.restore(preview),
      throwsA(isA<FileSystemException>()),
    );
    expect(await service.files['tournaments.json']!.readAsString(), before);
    expect(StorageAccess.restartRequired.value, isFalse);
  });

  test(
    'backup waits for writes and later writes cannot overwrite a restore',
    () async {
      final entered = Completer<void>();
      final release = Completer<void>();
      final writing = StorageAccess.run(() async {
        entered.complete();
        await release.future;
        await seed();
      });
      await entered.future;
      var exported = false;
      final backup = service.exportBytes().then((bytes) {
        exported = true;
        return bytes;
      });
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(exported, isFalse);
      release.complete();
      await writing;
      final preview = await service.inspect(await backup);
      final restoring = service.restore(preview);
      final lateWrite = tournaments.saveTournament(
        CreatedTournament(
          id: 'stale',
          name: 'Stale write',
          players: const [],
          stages: const [],
          runStages: const [],
        ),
      );
      await expectLater(lateWrite, throwsStateError);
      await restoring;
    },
  );

  test(
    'concurrent settings writes remain valid and missing stores reset',
    () async {
      final empty = await service.inspect(await service.exportBytes());
      await seed();
      await Future.wait(
        List.generate(
          12,
          (i) =>
              PlanningSettingsStorage(
                file: service.files['planning_settings.json'],
              ).save(
                TournamentPlanningParameters.fromValues({
                  PlanningParameter.maximumGroups: i + 1,
                }),
              ),
        ),
      );
      expect(
        (await PlanningSettingsStorage(
          file: service.files['planning_settings.json'],
        ).load()).value(PlanningParameter.maximumGroups),
        12,
      );
      await service.restore(empty);
      for (final file in service.files.values) {
        expect(await file.exists(), isFalse);
      }
    },
  );

  test('export cannot overwrite app stores', () async {
    await seed();
    await expectLater(
      service.exportTo(service.files['tournaments.json']!),
      throwsFormatException,
    );
    final destination = File('${root.path}/external.dartbackup');
    await service.exportTo(destination);
    expect(
      (await service.inspect(await destination.readAsBytes())).tournaments,
      1,
    );
  });
}
