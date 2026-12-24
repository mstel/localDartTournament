import '../../../shared/persistence/storage_access.dart';
import 'dart:convert';
import 'dart:io';

import '../../../shared/persistence/app_data_directory.dart';

import '../../tournaments/domain/tournament_planning_parameters.dart';

class PlanningSettingsStorage {
  PlanningSettingsStorage({this.file});
  final File? file;

  Future<File> storageFile() => _file();

  Future<File> _file() async {
    if (file != null) return file!;
    final directory = await appDataDirectory();
    return File(
      '${directory.path}${Platform.pathSeparator}planning_settings.json',
    );
  }

  Future<TournamentPlanningParameters> load() async {
    return StorageAccess.run(() async {
      final target = await _file();
      if (!await target.exists()) return const TournamentPlanningParameters();
      final json = await _readDocument(target);
      // Version 1 fixed leg counts are retired; retain all other parameters.
      return TournamentPlanningParameters.fromJson(
        json['parameters'] as Map<String, dynamic>,
      );
    });
  }

  Future<TournamentPlanningSearchDefaults> loadSearchDefaults() async {
    return StorageAccess.run(() async {
      final target = await _file();
      if (!await target.exists()) {
        return const TournamentPlanningSearchDefaults();
      }
      final json = await _readDocument(target);
      final searchDefaults = json['searchDefaults'];
      if (searchDefaults == null) {
        return const TournamentPlanningSearchDefaults();
      }
      if (searchDefaults is! Map<String, dynamic>) {
        throw const FormatException(
          'Ungültige Standardwerte für die Turnierformsuche.',
        );
      }
      return TournamentPlanningSearchDefaults.fromJson(searchDefaults);
    });
  }

  Future<void> save(
    TournamentPlanningParameters parameters, {
    TournamentPlanningSearchDefaults? searchDefaults,
  }) async {
    return StorageAccess.run(() async {
      final target = await _file();
      await target.parent.create(recursive: true);
      var storedSearchDefaults =
          searchDefaults ?? const TournamentPlanningSearchDefaults();
      if (await target.exists()) {
        await load();
        if (searchDefaults == null) {
          storedSearchDefaults = await loadSearchDefaults();
        }
        await target.copy('${target.path}.bak');
      }
      await _writeDocument(target, parameters, storedSearchDefaults);
      StorageAccess.markLocalDataChanged();
    });
  }

  Future<void> saveSearchDefaults(
    TournamentPlanningSearchDefaults searchDefaults,
  ) async {
    return StorageAccess.run(() async {
      final target = await _file();
      await target.parent.create(recursive: true);
      var parameters = const TournamentPlanningParameters();
      if (await target.exists()) {
        parameters = await load();
        await target.copy('${target.path}.bak');
      }
      await _writeDocument(target, parameters, searchDefaults);
      StorageAccess.markLocalDataChanged();
    });
  }

  Future<Map<String, dynamic>> _readDocument(File target) async {
    final json = jsonDecode(await target.readAsString());
    if (json is! Map<String, dynamic> ||
        ![1, 2, 3, 4, 5].contains(json['schemaVersion']) ||
        json['parameters'] is! Map<String, dynamic>) {
      throw FormatException(
        'Unbekanntes Einstellungsformat '
        '(Version ${json is Map ? json['schemaVersion'] ?? 'fehlt' : 'ungültig'}). '
        'Die Originaldatei wurde nicht verändert.',
      );
    }
    return json;
  }

  Future<void> _writeDocument(
    File target,
    TournamentPlanningParameters parameters,
    TournamentPlanningSearchDefaults searchDefaults,
  ) async {
    final temporary = File('${target.path}.tmp');
    await temporary.writeAsString(
      jsonEncode({
        'schemaVersion': 5,
        'parameters': parameters.toJson(),
        'searchDefaults': searchDefaults.toJson(),
      }),
      flush: true,
    );
    await temporary.rename(target.path);
  }
}
