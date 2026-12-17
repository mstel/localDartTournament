import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:dart_tournament_manager/features/tournaments/data/app_database.dart';
import 'package:dart_tournament_manager/features/tournaments/data/tournament_storage.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/rankings/domain/local_ranking.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/engines/group_standings_engine.dart';

void main() {
  late Directory directory;
  late File file;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('update_safety');
    file = File('${directory.path}/tournaments.json');
  });
  tearDown(() => directory.delete(recursive: true));

  test(
    'legacy same-name entrants get distinct stable IDs throughout results',
    () async {
      final first = TournamentPlayer.create(name: 'Alex', isGenerated: false);
      final second = TournamentPlayer.create(name: 'Alex', isGenerated: false);
      final match = GroupMatch(
        round: 1,
        homePlayer: first,
        awayPlayer: second,
        homeLegs: 3,
        awayLegs: 1,
      );
      final tournament = CreatedTournament(
        id: 'legacy-duplicate-name-case',
        name: 'Altes Turnier mit Namensgleichheit',
        players: [first, second],
        stages: [
          TournamentStage(
            name: 'Gruppe',
            type: 'groups',
            gameFormat: const TournamentGameFormat(bestOfLegs: 5),
            groupCount: 1,
            groupSizes: const [2],
          ),
        ],
        runStages: [
          GroupTournamentRunStage(
            name: 'Gruppe',
            groupPlayType: 'round_robin',
            groups: [
              TournamentGroup(
                name: 'A',
                playType: 'round_robin',
                players: [first, second],
                matches: [match],
              ),
            ],
            qualificationPlan: null,
            tieBreakers: const [],
          ),
        ],
      );
      Object? removeParticipantIds(Object? value) {
        if (value is Map) {
          return <String, dynamic>{
            for (final entry in value.entries)
              if (entry.key != 'participantId')
                entry.key as String: removeParticipantIds(entry.value),
          };
        } else if (value is List) {
          return value.map(removeParticipantIds).toList();
        }
        return value;
      }

      final oldJson =
          removeParticipantIds(tournament.toJson()) as Map<String, dynamic>;
      final source = CreatedTournament.fromJson(oldJson);
      final ids = source.players.map((player) => player.participantId).toList();
      final runGroup =
          (source.runStages.single as GroupTournamentRunStage).groups.single;
      expect(ids.toSet(), hasLength(2));
      expect(runGroup.players.map((player) => player.participantId), ids);
      expect(runGroup.matches.single.homePlayer!.participantId, ids.first);
      expect(runGroup.matches.single.awayPlayer!.participantId, ids.last);
      expect(
        const GroupStandingsEngine()
            .calculate(runGroup, const [])
            .map((standing) => standing.points)
            .toSet(),
        {0, 3},
      );

      await file.writeAsString(
        jsonEncode({
          'schemaVersion': 59,
          'tournaments': [oldJson],
        }),
      );
      TournamentStorage.clearCache();
      final storage = TournamentStorage(file: file);
      final loaded = await storage.loadTournaments();
      await storage.saveTournament(loaded.single);
      TournamentStorage.clearCache();
      final restored = (await storage.loadTournaments()).single;
      expect(restored.players.map((player) => player.participantId), ids);
      final restoredMatch =
          (restored.runStages.single as GroupTournamentRunStage)
              .groups
              .single
              .matches
              .single;
      expect(restoredMatch.homePlayer!.participantId, ids.first);
      expect(restoredMatch.awayPlayer!.participantId, ids.last);
      expect(restoredMatch.homeLegs, 3);
      expect(restoredMatch.awayLegs, 1);
    },
  );

  for (final content in [
    '',
    '[]',
    '{broken',
    '{"schemaVersion":99,"tournaments":[]}',
    '{"schemaVersion":6,"tournaments":[null]}',
  ]) {
    test('invalid or future document is never overwritten: $content', () async {
      await file.writeAsString(content);
      final storage = TournamentStorage(file: file);
      await expectLater(storage.loadTournaments(), throwsFormatException);
      await expectLater(
        storage.saveTournament(_tournament()),
        throwsFormatException,
      );
      expect(await file.readAsString(), content);
    });
  }

  test('migration preserves exact original and subsequent backup', () async {
    const original = '{"schemaVersion":1,"tournaments":[],"custom":"keep"}';
    await file.writeAsString(original);
    final storage = TournamentStorage(file: file);
    await storage.saveTournament(_tournament());
    expect(await File('${file.path}.v1.bak').readAsString(), original);
    final first = await file.readAsString();
    await storage.saveTournament(
      CreatedTournament(
        id: 'new-safety',
        name: 'New safety',
        players: const [],
        stages: const [],
        runStages: const [],
      )..finishedAt = DateTime(2026, 1, 1),
    );
    expect(await File('${file.path}.bak').readAsString(), first);
    expect(await File('${file.path}.v1.bak').readAsString(), original);
    expect(jsonDecode(await file.readAsString())['custom'], 'keep');
  });

  test(
    'every supported schema number loads and upgrades without losing IDs',
    () async {
      final participants = [
        TournamentPlayer.create(
          name: 'Migrationsteilnehmer',
          isGenerated: false,
        ),
        TournamentPlayer.create(
          name: 'Migrationsteilnehmer',
          isGenerated: false,
        ),
      ];
      final source = CreatedTournament(
        id: 'migration-matrix',
        name: 'Migrationsmatrix',
        players: participants,
        stages: const [],
        runStages: const [],
      ).toJson();

      for (
        var version = 1;
        version <= TournamentStorage.schemaVersion;
        version++
      ) {
        final schemaFile = File('${directory.path}/schema-$version.json');
        final document = <String, dynamic>{
          'schemaVersion': version,
          'tournaments': [source],
        };
        final original = jsonEncode(document);
        await schemaFile.writeAsString(original);
        if (version == 24) {
          final backupDocument = Map<String, dynamic>.from(document)
            ..['schemaVersion'] = 22;
          await File(
            '${schemaFile.path}.v22.bak',
          ).writeAsString(jsonEncode(backupDocument));
        }

        TournamentStorage.clearCache();
        final storage = TournamentStorage(file: schemaFile);
        final loaded = await storage.loadTournaments();
        expect(loaded.single.players, hasLength(2));
        expect(
          loaded.single.players.map((player) => player.participantId).toSet(),
          hasLength(2),
          reason: 'Schema $version muss gleichnamige Teilnehmer trennen.',
        );
        expect(
          loaded.single.players.map((player) => player.participantId),
          participants.map((player) => player.participantId),
          reason: 'Schema $version muss die Teilnehmeridentität bewahren.',
        );
        await storage.saveTournament(loaded.single);
        final saved = jsonDecode(await schemaFile.readAsString());
        expect(saved['schemaVersion'], TournamentStorage.schemaVersion);
        TournamentStorage.clearCache();
        final restored = await storage.loadTournaments();
        expect(
          restored.single.players.map((player) => player.participantId),
          participants.map((player) => player.participantId),
          reason: 'Schema $version muss nach Migration stabil bleiben.',
        );
      }
    },
  );

  test(
    'unknown tournament version reports its version and remains untouched',
    () async {
      final futureVersion = TournamentStorage.schemaVersion + 1;
      final content = jsonEncode({
        'schemaVersion': futureVersion,
        'tournaments': const <Object>[],
      });
      await file.writeAsString(content);
      final storage = TournamentStorage(file: file);

      try {
        await storage.loadTournaments();
        fail('A future storage version must not be interpreted as supported.');
      } on FormatException catch (error) {
        expect(error.message, contains('Version $futureVersion'));
        expect(
          error.message,
          contains('1 bis ${TournamentStorage.schemaVersion}'),
        );
      }

      await expectLater(
        storage.saveTournament(_tournament()),
        throwsFormatException,
      );
      expect(await file.readAsString(), content);
    },
  );

  test(
    'schema 24 reads only with an exact schema 22 backup and never writes it',
    () async {
      final legacyTournament = _tournament().toJson()
        ..['countsForRanking'] = false
        ..['rankingIds'] = ['ranking-1'];
      final currentDocument = {
        'schemaVersion': 24,
        'tournaments': [legacyTournament],
        'playerStatistics': {'total': 7},
      };
      final backupDocument = {...currentDocument, 'schemaVersion': 22};
      final current = jsonEncode(currentDocument);
      final backup = jsonEncode(backupDocument);
      await file.writeAsString(current);
      await File('${file.path}.v22.bak').writeAsString(backup);
      final storage = TournamentStorage(file: file);

      final loaded = await storage.loadTournaments();
      expect(loaded.single.countsForRanking, isFalse);
      expect(loaded.single.rankingIds, ['ranking-1']);
      expect(await file.readAsString(), current);
      expect(await File('${file.path}.v22.bak').readAsString(), backup);

      await storage.saveTournament(
        CreatedTournament(
          id: 'new-schema-24-record',
          name: 'New schema 24 record',
          players: const [],
          stages: const [],
          runStages: const [],
        ),
      );

      final saved = jsonDecode(await file.readAsString());
      expect(saved['schemaVersion'], TournamentStorage.schemaVersion);
      expect(saved['playerStatistics'], {'total': 7});
      expect(saved['archiveGeneration'], isA<String>());
      expect(saved['tournaments'], isEmpty);
      final allAfterSave = await storage.loadTournaments();
      final migratedSafety = allAfterSave.singleWhere(
        (item) => item.name == 'Safety',
      );
      expect(migratedSafety.countsForRanking, isFalse);
      expect(migratedSafety.rankingIds, ['ranking-1']);
      expect(
        allAfterSave.map((item) => item.name),
        contains('New schema 24 record'),
      );
      expect(await File('${file.path}.bak').readAsString(), current);
      expect(await File('${file.path}.v22.bak').readAsString(), backup);
    },
  );

  test(
    'schema 24 without the matching v22 backup stays unchanged and is rejected',
    () async {
      const current = '{"schemaVersion":24,"tournaments":[]}';
      await file.writeAsString(current);
      final storage = TournamentStorage(file: file);

      await expectLater(
        storage.loadTournaments(),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            allOf(
              contains('Sicherung fehlt'),
              contains('${file.path}.v22.bak'),
            ),
          ),
        ),
      );
      await expectLater(
        storage.saveTournament(_tournament()),
        throwsA(isA<FormatException>()),
      );
      expect(await file.readAsString(), current);
      expect(await File('${file.path}.v22.bak').exists(), isFalse);
    },
  );

  for (final backupContent in [
    '{"schemaVersion":22,"tournaments":[{"name":"different"}]}',
    '{broken',
    '{"schemaVersion":24,"tournaments":[]}',
  ]) {
    test(
      'schema 24 rejects an invalid or differing v22 backup without mutation: $backupContent',
      () async {
        const current = '{"schemaVersion":24,"tournaments":[]}';
        await file.writeAsString(current);
        final backup = File('${file.path}.v22.bak');
        await backup.writeAsString(backupContent);
        final storage = TournamentStorage(file: file);

        await expectLater(
          storage.loadTournaments(),
          throwsA(isA<FormatException>()),
        );
        expect(await file.readAsString(), current);
        expect(await backup.readAsString(), backupContent);
      },
    );
  }

  test(
    'newer SQLite database is rejected without changing its schema',
    () async {
      final path = '${directory.path}/app_database.sqlite';
      final database = sqlite3.open(path);
      database.execute('PRAGMA user_version = 99');
      database.close();
      await expectLater(
        LocalAppDatabase(baseDirectory: directory).loadPlayerProfiles(),
        throwsStateError,
      );
      final reopened = sqlite3.open(path);
      expect(reopened.select('PRAGMA user_version').first.values.single, 99);
      reopened.close();
    },
  );

  test('v9 migration keeps players, rankings and assignments', () async {
    final path = '${directory.path}/app_database.sqlite';
    final old = sqlite3.open(path);
    old.execute('''
      CREATE TABLE player_profiles (
        id TEXT PRIMARY KEY,
        display_name TEXT NOT NULL,
        country TEXT NOT NULL DEFAULT '',
        city TEXT NOT NULL DEFAULT '',
        darts_setup_json TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1
      );
      CREATE TABLE local_rankings (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL UNIQUE COLLATE NOCASE,
        ranking_type TEXT NOT NULL,
        config_json TEXT NOT NULL
      );
      CREATE TABLE local_ranking_players (
        ranking_id TEXT NOT NULL REFERENCES local_rankings(id) ON DELETE CASCADE,
        player_profile_id TEXT NOT NULL REFERENCES player_profiles(id) ON DELETE CASCADE,
        PRIMARY KEY (ranking_id, player_profile_id)
      );
      CREATE TABLE challonge_player_links (
        source TEXT NOT NULL,
        normalized_name TEXT NOT NULL,
        challonge_name TEXT NOT NULL,
        player_profile_id TEXT NOT NULL REFERENCES player_profiles(id) ON DELETE CASCADE,
        PRIMARY KEY(source, normalized_name)
      );
      CREATE INDEX idx_player_profiles_display_name ON player_profiles(display_name);
      PRAGMA user_version = 9;
    ''');
    old.execute('''INSERT INTO player_profiles(
        id, display_name, created_at
      ) VALUES ('player-1', 'Testspieler', '2026-01-01T00:00:00.000')''');
    old.execute(
      '''INSERT INTO local_rankings(id, name, ranking_type, config_json)
         VALUES (?, ?, ?, ?)''',
      [
        'ranking-1',
        'Vereinsrangliste',
        'elo',
        jsonEncode(
          const LocalRanking(
            id: 'ranking-1',
            name: 'Vereinsrangliste',
            startRating: 1200,
          ).toJson(),
        ),
      ],
    );
    old.execute(
      '''INSERT INTO local_ranking_players(ranking_id, player_profile_id)
         VALUES ('ranking-1', 'player-1')''',
    );
    old.close();

    final storage = LocalAppDatabase(baseDirectory: directory);
    expect(
      (await storage.loadPlayerProfiles()).single.displayName,
      'Testspieler',
    );
    expect((await storage.loadLocalRankings()).single.startRating, 1200);
    expect(await storage.loadRankingPlayerIds('ranking-1'), ['player-1']);

    final migrated = sqlite3.open(path, mode: OpenMode.readOnly);
    expect(
      migrated.select('PRAGMA user_version').single.values.single,
      LocalAppDatabase.schemaVersion,
    );
    expect(
      migrated
          .select('SELECT custom_order FROM local_rankings')
          .single
          .values
          .single,
      0,
    );
    migrated.close();

    final backup = directory.listSync().whereType<File>().singleWhere(
      (candidate) => candidate.path.contains('.v9.'),
    );
    final original = sqlite3.open(backup.path, mode: OpenMode.readOnly);
    expect(original.select('PRAGMA user_version').single.values.single, 9);
    expect(
      original.select('SELECT id FROM player_profiles').single['id'],
      'player-1',
    );
    original.close();
  });
}

CreatedTournament _tournament() => CreatedTournament(
  id: 'safety',
  name: 'Safety',
  players: const [],
  stages: const [],
  runStages: const [],
);
