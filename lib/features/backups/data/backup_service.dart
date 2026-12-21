import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;
import 'package:sqlite3/sqlite3.dart';

import '../../../shared/persistence/storage_access.dart';
import '../../settings/data/planning_settings_storage.dart';
import '../../tournaments/data/app_database.dart';
import '../../tournaments/data/tournament_storage.dart';
import '../../tournaments/domain/engines/tournament_engine.dart';
import '../../tournaments/domain/tournament_models.dart';

class BackupPreview {
  BackupPreview({
    required this.createdAt,
    required this.tournaments,
    required this.files,
    required this.inventory,
    required this.storeHashes,
    required List<int> bytes,
  }) : _bytes = Uint8List.fromList(bytes);

  final DateTime createdAt;
  final int tournaments;
  final List<String> files;
  final BackupInventory inventory;
  final Map<String, String> storeHashes;
  final Uint8List _bytes;
}

class BackupInventory {
  const BackupInventory({
    this.players = 0,
    this.performanceStatRecords = 0,
    this.rankings = 0,
    this.calendarEntries = 0,
    this.completedLeagueMatches = 0,
    this.completedTournaments = 0,
    this.rankingSettings = const [],
  });

  final int players;
  final int performanceStatRecords;
  final int rankings;
  final int calendarEntries;
  final int completedLeagueMatches;
  final int completedTournaments;
  final List<RankingInventoryEntry> rankingSettings;
}

class RankingInventoryEntry {
  const RankingInventoryEntry({
    required this.id,
    required this.name,
    required this.type,
    required this.updatedAt,
    required this.settingsFingerprint,
  });

  final String id;
  final String name;
  final String type;
  final DateTime? updatedAt;
  final String settingsFingerprint;
}

class RankingSettingsComparison {
  const RankingSettingsComparison({
    required this.unchanged,
    required this.changed,
    required this.added,
    required this.removed,
  });

  final int unchanged;
  final int changed;
  final int added;
  final int removed;

  factory RankingSettingsComparison.compare(
    List<RankingInventoryEntry> local,
    List<RankingInventoryEntry> cloud,
  ) {
    final cloudById = {for (final entry in cloud) entry.id: entry};
    final localById = {for (final entry in local) entry.id: entry};
    var unchanged = 0;
    var changed = 0;
    for (final entry in local) {
      final remote = cloudById[entry.id];
      if (remote == null) continue;
      if (remote.settingsFingerprint == entry.settingsFingerprint &&
          remote.name == entry.name &&
          remote.type == entry.type) {
        unchanged++;
      } else {
        changed++;
      }
    }

    return RankingSettingsComparison(
      unchanged: unchanged,
      changed: changed,
      added: localById.keys.where((id) => !cloudById.containsKey(id)).length,
      removed: cloudById.keys.where((id) => !localById.containsKey(id)).length,
    );
  }
}

Object? _canonicalize(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    return {for (final key in keys) key: _canonicalize(value[key])};
  }
  if (value is List) return value.map(_canonicalize).toList();
  return value;
}

/// Fixed file allowlist: archive entries can never specify destination paths.
class BackupService {
  BackupService({
    required Map<String, File> files,
    required this.backupDirectory,
  }) : files = Map.unmodifiable(files) {
    if (files.length != names.length ||
        !files.keys.toSet().containsAll(names)) {
      throw ArgumentError('Unvollständige Speicherorte');
    }
  }

  static const names = [
    'tournaments.json',
    'tournaments.json.v22.bak',
    'app_database.sqlite',
    'planning_settings.json',
    'user_settings.json',
  ];
  static const categoryNames = [
    'tournaments.json',
    'app_database.sqlite',
    'planning_settings.json',
  ];
  static const maximumBytes = 128 * 1024 * 1024;
  final Map<String, File> files;
  final Directory backupDirectory;
  Directory get _transaction =>
      Directory(path.join(backupDirectory.path, 'restore_transaction'));
  Directory get restoreTransactionDirectory => _transaction;

  static Future<BackupService> create() async {
    final tournaments = await TournamentStorage().storageFile();
    return BackupService(
      files: {
        'tournaments.json': tournaments,
        'tournaments.json.v22.bak': File('${tournaments.path}.v22.bak'),
        'app_database.sqlite': await LocalAppDatabase().databaseFile(),
        'planning_settings.json': await PlanningSettingsStorage().storageFile(),
        'user_settings.json': File(
          '${tournaments.parent.path}${Platform.pathSeparator}user_settings.json',
        ),
      },
      backupDirectory: Directory(path.join(tournaments.parent.path, 'backups')),
    );
  }

  Future<Uint8List> exportBytes({Set<String>? categories}) =>
      StorageAccess.run(() async {
        final snapshot = await _snapshot(
          consistentDatabase: true,
          categories: categories ?? categoryNames.toSet(),
        );
        final bytes = _encode(snapshot);
        await inspect(bytes);
        return bytes;
      });

  Future<Uint8List> exportBytesOnWorker({Set<String>? categories}) =>
      StorageAccess.run(() {
        final filePaths = {
          for (final entry in files.entries) entry.key: entry.value.path,
        };
        final backupPath = backupDirectory.path;
        final selectedCategories = (categories ?? categoryNames.toSet())
            .toList();
        return Isolate.run(
          () => _exportBackupInWorker({
            'files': filePaths,
            'backupDirectory': backupPath,
            'categories': selectedCategories,
          }),
        );
      });

  /// Captures the underlying stores for incremental cloud synchronization.
  /// The caller must keep the map within one StorageAccess lease.
  Future<Map<String, Uint8List?>> exportStoreFiles() =>
      _snapshot(consistentDatabase: true);

  Future<Uint8List> encodeStoreFiles(Map<String, Uint8List?> snapshot) async {
    if (snapshot.length != names.length ||
        !snapshot.keys.toSet().containsAll(names)) {
      throw ArgumentError('Unvollständige Speicherorte');
    }
    final bytes = _encode(snapshot);
    await inspect(bytes);
    return bytes;
  }

  Future<void> exportTo(
    File destination, {
    Set<String>? categories,
  }) => StorageAccess.run(() async {
    // A save dialog must not be able to replace live stores or recovery files.
    final parent = await destination.parent.resolveSymbolicLinks();
    for (final store in files.values) {
      await store.parent.create(recursive: true);
      final root = await store.parent.resolveSymbolicLinks();
      if (path.equals(root, parent) || path.isWithin(root, parent)) {
        throw const FormatException(
          'Bitte außerhalb des App-Datenordners speichern.',
        );
      }
    }

    final bytes = await exportBytes(categories: categories);
    final temporary = File('${destination.path}.tmp');
    await temporary.writeAsBytes(bytes, flush: true);
    await temporary.rename(destination.path);
  });

  Future<Map<String, Uint8List?>> _snapshot({
    bool consistentDatabase = false,
    Set<String>? categories,
  }) async {
    final result = <String, Uint8List?>{};
    for (final entry in files.entries) {
      if (categories != null &&
          !categories.contains(entry.key) &&
          !(entry.key == 'tournaments.json.v22.bak' &&
              categories.contains('tournaments.json'))) {
        continue;
      }
      if (!await entry.value.exists()) {
        result[entry.key] = null;
      } else if (consistentDatabase && entry.key == 'app_database.sqlite') {
        final temporary = await Directory.systemTemp.createTemp(
          'dart_backup_sqlite_',
        );
        try {
          final database = sqlite3.open(
            entry.value.path,
            mode: OpenMode.readOnly,
          );
          try {
            final copy = File(path.join(temporary.path, 'snapshot.sqlite'));
            database.execute('VACUUM INTO ?', [copy.path]);
            result[entry.key] = await copy.readAsBytes();
          } finally {
            database.close();
          }
        } finally {
          await temporary.delete(recursive: true);
        }
      } else {
        result[entry.key] = await entry.value.readAsBytes();
      }
    }
    return result;
  }

  Uint8List _encode(Map<String, Uint8List?> snapshot) {
    final bytes = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'app': 'dart-tournament-backup',
          'version': 1,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
          'files': {
            for (final entry in snapshot.entries)
              entry.key: entry.value == null
                  ? null
                  : {
                      'sha256': sha256.convert(entry.value!).toString(),
                      'data': base64Encode(entry.value!),
                    },
          },
        }),
      ),
    );
    if (bytes.length > maximumBytes) {
      throw const FormatException('Backup ist größer als 128 MB.');
    }
    return bytes;
  }

  Map<String, Uint8List?> _decode(List<int> bytes) {
    if (bytes.length > maximumBytes) {
      throw const FormatException('Backup ist größer als 128 MB.');
    }
    final json = jsonDecode(utf8.decode(bytes));
    if (json is! Map ||
        json['app'] != 'dart-tournament-backup' ||
        json['version'] != 1 ||
        json['createdAt'] is! String ||
        DateTime.tryParse(json['createdAt'] as String) == null ||
        json['files'] is! Map) {
      throw const FormatException('Unbekanntes oder neueres Backupformat.');
    }
    final entries = json['files'] as Map;
    final keys = entries.keys.cast<String>().toSet();
    final validKeys = keys.isNotEmpty && keys.every((k) => names.contains(k));
    if (!validKeys) {
      throw const FormatException(
        'Backup enthält keine oder unbekannte Dateien.',
      );
    }
    final result = <String, Uint8List?>{};
    for (final name in names) {
      if (!entries.containsKey(name)) {
        result[name] = null;
        continue;
      }
      final entry = entries[name];
      if (entry == null) {
        result[name] = null;
        continue;
      }
      if (entry is! Map ||
          entry['data'] is! String ||
          entry['sha256'] is! String) {
        throw const FormatException('Ungültiger Backupeintrag.');
      }
      final data = base64Decode(entry['data'] as String);
      if (sha256.convert(data).toString() != entry['sha256']) {
        throw FormatException('Prüfsumme stimmt nicht: $name');
      }
      result[name] = data;
    }
    return result;
  }

  Future<BackupPreview> inspect(List<int> bytes) => StorageAccess.run(() async {
    final snapshot = _decode(bytes);
    final temporary = await Directory.systemTemp.createTemp(
      'dart_backup_check_',
    );
    var count = 0;
    var inventory = const BackupInventory();
    try {
      for (final entry in snapshot.entries) {
        if (entry.value == null) continue;
        final file = File(path.join(temporary.path, entry.key));
        await file.writeAsBytes(entry.value!, flush: true);
      }
      for (final entry in snapshot.entries) {
        if (entry.value == null) continue;
        final file = File(path.join(temporary.path, entry.key));
        switch (entry.key) {
          case 'tournaments.json':
            final tournaments = await TournamentStorage(
              file: file,
            ).loadTournaments();
            for (final tournament in tournaments) {
              for (final stage in tournament.runStages) {
                final matchCount = switch (stage) {
                  GroupTournamentRunStage(:final groups) => groups.fold<int>(
                    0,
                    (total, group) => total + group.matches.length,
                  ),
                  KnockoutTournamentRunStage() => stage.matches.length,
                  _ => throw FormatException(
                    'Unbekannter Phasentyp im Turnier "${tournament.name}".',
                  ),
                };
                if (matchCount > TournamentEngine.maximumMatchesPerPhase) {
                  throw FormatException(
                    'Turnier "${tournament.name}", Phase "${stage.name}" '
                    'überschreitet die Grenze von '
                    '${TournamentEngine.maximumMatchesPerPhase} Begegnungen.',
                  );
                }
              }
            }
            count = tournaments.length;
            inventory = BackupInventory(
              players: inventory.players,
              performanceStatRecords: inventory.performanceStatRecords,
              rankings: inventory.rankings,
              calendarEntries: inventory.calendarEntries,
              completedLeagueMatches: tournaments
                  .where(
                    (tournament) =>
                        tournament.finishedAt != null &&
                        tournament.leagueMatch != null,
                  )
                  .length,
              completedTournaments: tournaments
                  .where((tournament) => tournament.finishedAt != null)
                  .length,
              rankingSettings: inventory.rankingSettings,
            );
          case 'tournaments.json.v22.bak':
            break;
          case 'planning_settings.json':
            await PlanningSettingsStorage(file: file).load();
          case 'app_database.sqlite':
            final database = sqlite3.open(file.path, mode: OpenMode.readOnly);
            try {
              final version =
                  database.select('PRAGMA user_version').first.values.single
                      as int;
              if (version < 1 ||
                  version > LocalAppDatabase.schemaVersion ||
                  database.select('PRAGMA quick_check').single.values.single !=
                      'ok') {
                throw const FormatException(
                  'Datenbank beschädigt oder aus neuerer App-Version.',
                );
              }
            } finally {
              database.close();
            }
            // Exercise actual migrations and queries on an isolated copy only.
            final store = LocalAppDatabase(baseDirectory: temporary);
            await store.loadPlayerProfiles();
            final migratedDatabase = sqlite3.open(
              file.path,
              mode: OpenMode.readOnly,
            );
            try {
              int tableCount(String table) {
                final exists = migratedDatabase.select(
                  "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?",
                  [table],
                );
                if (exists.isEmpty) return 0;
                return migratedDatabase
                        .select('SELECT COUNT(*) AS count FROM "$table"')
                        .single['count']
                    as int;
              }

              final rankingRows = migratedDatabase.select(
                'SELECT id, name, ranking_type, config_json, updated_at '
                'FROM local_rankings '
                'ORDER BY custom_order, name COLLATE NOCASE',
              );
              inventory = BackupInventory(
                players: tableCount('player_profiles'),
                performanceStatRecords:
                    tableCount('monthly_player_statistics') +
                    tableCount('player_monthly_performance') +
                    tableCount('player_performance_snapshot'),
                rankings: tableCount('local_rankings'),
                calendarEntries: tableCount('calendar_events'),
                completedLeagueMatches: inventory.completedLeagueMatches,
                completedTournaments: inventory.completedTournaments,
                rankingSettings: List.unmodifiable(
                  rankingRows.map((row) {
                    final config = jsonDecode(row['config_json'] as String);
                    return RankingInventoryEntry(
                      id: row['id'] as String,
                      name: row['name'] as String,
                      type: row['ranking_type'] as String,
                      updatedAt: DateTime.tryParse(
                        row['updated_at'] as String? ?? '',
                      ),
                      settingsFingerprint: sha256
                          .convert(
                            utf8.encode(jsonEncode(_canonicalize(config))),
                          )
                          .toString(),
                    );
                  }),
                ),
              );
            } finally {
              migratedDatabase.close();
            }
        }
      }
      final json = jsonDecode(utf8.decode(bytes)) as Map;
      return BackupPreview(
        createdAt: DateTime.parse(json['createdAt'] as String),
        tournaments: count,
        files: List.unmodifiable(
          snapshot.keys.where((key) => snapshot[key] != null),
        ),
        inventory: inventory,
        storeHashes: Map.unmodifiable({
          for (final entry in snapshot.entries)
            if (entry.value != null)
              entry.key: sha256.convert(entry.value!).toString(),
        }),
        bytes: bytes,
      );
    } finally {
      await temporary.delete(recursive: true);
    }
  });

  /// Original bytes are kept even if the current store is damaged.
  /// A journal allows startup to undo an interrupted multi-file replacement.
  Future<File> restore(
    BackupPreview preview, {
    bool restartApp = true,
    Set<String>? selectedCategories,
  }) => StorageAccess.run(() async {
    await inspect(preview._bytes);
    final replacement = _decode(preview._bytes);
    await recoverInterruptedRestore();
    final original = await _snapshot();
    await backupDirectory.create(recursive: true);
    final safety = File(
      path.join(
        backupDirectory.path,
        'before_restore_${DateTime.now().microsecondsSinceEpoch}.dartbackup',
      ),
    );
    await safety.writeAsBytes(_encode(original), flush: true);
    await _transaction.create(recursive: true);
    final journal = File(path.join(_transaction.path, 'original.dartbackup'));
    final journalTemporary = File('${journal.path}.tmp');
    await journalTemporary.writeAsBytes(_encode(original), flush: true);
    await journalTemporary.rename(journal.path);
    try {
      final selectedNames = selectedCategories == null
          ? null
          : Set<String>.from(selectedCategories);
      if (selectedNames != null &&
          selectedNames.contains('tournaments.json') &&
          replacement['tournaments.json.v22.bak'] != null) {
        selectedNames.add('tournaments.json.v22.bak');
      }
      await _install(replacement, selectedNames: selectedNames);
      if (selectedNames != null &&
          selectedNames.contains('tournaments.json') &&
          !selectedNames.contains('app_database.sqlite')) {
        await LocalAppDatabase().clearActiveTournamentCopies();
      }
      final committed = File(path.join(_transaction.path, 'committed.tmp'));
      await committed.writeAsString('1', flush: true);
      await committed.rename(path.join(_transaction.path, 'committed'));
    } catch (_) {
      try {
        await _install(original);
        await _transaction.delete(recursive: true);
      } catch (_) {
        StorageAccess.requireRestart(
          'Wiederherstellung unterbrochen. Bitte App schließen. '
          'Beim nächsten Start wird der vorherige Stand wiederhergestellt. '
          'Die Sicherung liegt unter ${safety.path}.',
        );
        rethrow;
      }
      rethrow;
    }
    if (restartApp) {
      StorageAccess.requireRestart(
        'Backup wiederhergestellt. Bitte schließe die App und starte sie neu. '
        'Sicherung des vorherigen Stands:\n${safety.path}',
      );
    } else {
      StorageAccess.replaceSession();
    }
    // A committed journal is safe to clean up at the next startup as well.
    try {
      await _transaction.delete(recursive: true);
    } on FileSystemException {
      /* retry at startup */
    }
    return safety;
  });

  Future<void> recoverInterruptedRestore() => StorageAccess.run(() async {
    final journal = File(path.join(_transaction.path, 'original.dartbackup'));
    if (!await journal.exists()) return;
    if (!await File(path.join(_transaction.path, 'committed')).exists()) {
      await _install(_decode(await journal.readAsBytes()));
    }
    await _transaction.delete(recursive: true);
  });

  Future<void> _install(
    Map<String, Uint8List?> snapshot, {
    Set<String>? selectedNames,
  }) async {
    for (final name in names) {
      if (selectedNames != null && !selectedNames.contains(name)) {
        continue;
      }
      final target = files[name]!;
      final data = snapshot[name];
      if (data == null) {
        if (await target.exists()) await target.delete();
      } else {
        await target.parent.create(recursive: true);
        final temporary = File('${target.path}.restore.tmp');
        await temporary.writeAsBytes(data, flush: true);
        await temporary.rename(target.path);
      }
    }
  }
}

Future<Uint8List> _exportBackupInWorker(Map<String, Object?> arguments) async {
  final filePaths = Map<String, String>.from(arguments['files']! as Map);
  final service = BackupService(
    files: {
      for (final entry in filePaths.entries) entry.key: File(entry.value),
    },
    backupDirectory: Directory(arguments['backupDirectory']! as String),
  );
  final categoriesValue = arguments['categories'];
  final snapshot = await service._snapshot(
    consistentDatabase: true,
    categories: categoriesValue == null
        ? null
        : Set<String>.from(categoriesValue as List),
  );
  final bytes = service._encode(snapshot);
  await service.inspect(bytes);
  return bytes;
}
