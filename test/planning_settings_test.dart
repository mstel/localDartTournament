import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:dart_tournament_manager/features/settings/data/planning_settings_storage.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_planning_parameters.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_format_planner.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/planning_duration.dart';
import 'package:dart_tournament_manager/features/tournaments/application/tournament_creation_controller.dart';
import 'package:dart_tournament_manager/features/tournaments/data/tournament_storage.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';

void main() {
  test('new tournament drafts default to four boards', () async {
    final storage = _RecordingTournamentStorage();
    final tournament = await TournamentCreationController(storage: storage)
        .createTournament(
          name: 'Vier Boards',
          players: const [],
          stages: const [],
          runStages: const [],
        );
    expect(tournament.boardCount, 4);
    await storage.saveCompleted;
  });

  const request = TournamentPlanningRequest(
    requireGroupPhase: true,
    players: 8,
    boards: 2,
    minimumMatchesPerPlayer: 0,
    minimumMinutes: 0,
    maximumMinutes: 10000,
    x01Selection: '501',
    checkoutType: 'double_out',
  );

  test(
    'saved values survive a new storage instance and repeated saves',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'planning_settings_test_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/settings.json');
      final storage = PlanningSettingsStorage(file: file);
      final defaults = await storage.load();
      expect(defaults.minutes301DoubleOut, 3);
      expect(defaults.minutes501DoubleOut, 5);
      expect(defaults.minutes301SingleOut, 2);
      expect(defaults.minutes501SingleOut, 4);
      expect(defaults.boardIdleMinutes, 5);
      final searchDefaults = await storage.loadSearchDefaults();
      expect(searchDefaults.enabledModes, {
        'groups:round_robin',
        'groups:double_round_robin',
        'groups:swiss',
        'single_knockout',
      });
      expect(searchDefaults.minimumDurationMinutes, 120);
      expect(searchDefaults.maximumDurationMinutes, 240);
      expect(searchDefaults.targetDurationMinutes, 180);
      expect(searchDefaults.requireGroupPhase, isFalse);
      expect(searchDefaults.maximumStages, 2);
      expect(searchDefaults.preferredFinalStage, isNull);
      expect(searchDefaults.considerKnockout, isTrue);
      await storage.saveSearchDefaults(
        const TournamentPlanningSearchDefaults(
          enabledModes: {'groups:swiss', 'single_knockout'},
          minimumDurationMinutes: 150,
          maximumDurationMinutes: 300,
          targetDurationMinutes: 210,
          requireGroupPhase: true,
          maximumStages: 4,
          preferredFinalStage: 'groups',
        ),
      );
      await storage.save(
        TournamentPlanningParameters.fromValues({
          PlanningParameter.minutes501DoubleOut: 15,
        }),
      );
      expect(
        (await PlanningSettingsStorage(file: file).load()).minutes501DoubleOut,
        15,
      );
      expect(
        (await PlanningSettingsStorage(
          file: file,
        ).loadSearchDefaults()).preferredFinalStage,
        'groups',
      );
      await storage.save(const TournamentPlanningParameters());
      expect((await storage.load()).minutes501DoubleOut, 5);
      expect((await storage.loadSearchDefaults()).enabledModes, {
        'groups:swiss',
        'single_knockout',
      });
      await file.writeAsString('{"schemaVersion":99,"parameters":{}}');
      await expectLater(storage.load(), throwsFormatException);
      expect(await file.readAsString(), '{"schemaVersion":99,"parameters":{}}');
    },
  );

  test('schema 3 settings load and upgrade to schema 5 on save', () async {
    final directory = await Directory.systemTemp.createTemp(
      'planning_settings_schema3_test_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/settings.json');
    const original =
        '{"schemaVersion":3,"parameters":{"minutes501DoubleOut":17,'
        '"maximumSuggestions":7}}';
    await file.writeAsString(original);

    final storage = PlanningSettingsStorage(file: file);
    final parameters = await storage.load();
    expect(parameters.minutes501DoubleOut, 17);
    expect(parameters.maximumSuggestions, 7);
    expect(await file.readAsString(), original);

    await storage.save(parameters);
    final backup = File('${file.path}.bak');
    expect(await backup.readAsString(), original);
    final saved = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(saved['schemaVersion'], 5);
    final roundTripped = TournamentPlanningParameters.fromJson(
      saved['parameters'] as Map<String, dynamic>,
    );
    expect(roundTripped.minutes501DoubleOut, 17);
    expect(roundTripped.maximumSuggestions, 7);
    expect(saved['searchDefaults'], isA<Map<String, dynamic>>());
  });

  test('search defaults migrate considerKnockout with a safe default', () {
    final defaults = TournamentPlanningSearchDefaults.fromJson({
      'enabledModes': <String>['groups:round_robin', 'single_knockout'],
      'minimumDurationMinutes': 120,
      'maximumDurationMinutes': 240,
      'targetDurationMinutes': 180,
      'requireGroupPhase': false,
      'maximumStages': 2,
      'preferredFinalStage': null,
    });
    expect(defaults.considerKnockout, isTrue);

    final disabled = TournamentPlanningSearchDefaults.fromJson({
      ...defaults.toJson(),
      'considerKnockout': false,
    });
    expect(disabled.considerKnockout, isFalse);
  });

  test('old lockLegsFormat setting migrates by inversion', () async {
    final locked = TournamentPlanningSearchDefaults.fromJson({
      'enabledModes': <String>['groups:round_robin'],
      'minimumDurationMinutes': 120,
      'maximumDurationMinutes': 240,
      'targetDurationMinutes': 180,
      'requireGroupPhase': false,
      'maximumStages': 2,
      'preferredFinalStage': null,
      'lockLegsFormat': true,
    });
    expect(locked.shortenLegsFormat, isFalse);

    final unlocked = TournamentPlanningSearchDefaults.fromJson({
      'enabledModes': <String>['groups:round_robin'],
      'minimumDurationMinutes': 120,
      'maximumDurationMinutes': 240,
      'targetDurationMinutes': 180,
      'requireGroupPhase': false,
      'maximumStages': 2,
      'preferredFinalStage': null,
      'lockLegsFormat': false,
    });
    expect(unlocked.shortenLegsFormat, isTrue);
  });

  test('legacy settings schemas 1 and 2 retain parameter values', () async {
    final directory = await Directory.systemTemp.createTemp(
      'planning_settings_legacy_',
    );
    addTearDown(() => directory.delete(recursive: true));
    for (final version in [1, 2]) {
      final file = File('${directory.path}/settings-v$version.json');
      final content =
          '{"schemaVersion":$version,"parameters":{"minutes501DoubleOut":17}}';
      await file.writeAsString(content);

      final parameters = await PlanningSettingsStorage(file: file).load();
      expect(parameters.minutes501DoubleOut, 17);
      expect(await file.readAsString(), content);
    }
  });

  test(
    'fractional minute estimates persist and use one decimal place',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'planning_fractional_settings_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/settings.json');
      final storage = PlanningSettingsStorage(file: file);
      final parameters = TournamentPlanningParameters.fromValues({
        PlanningParameter.minutes501DoubleOut: 3.5,
        PlanningParameter.boardIdleMinutes: 3.5,
      });

      await storage.save(parameters);
      final restored = await PlanningSettingsStorage(file: file).load();
      expect(restored.minutes501DoubleOut, 3.5);
      expect(restored.boardIdleMinutes, 3.5);
      expect(formatPlanningMinutes(restored.minutes501DoubleOut), '3,5');
      expect(
        TournamentPlanningParameters.fromJson(
          restored.toJson(),
        ).minutes501DoubleOut,
        3.5,
      );
      expect(
        () => TournamentPlanningParameters.fromValues({
          PlanningParameter.minutes501DoubleOut: 3.55,
        }),
        throwsArgumentError,
      );

      final planner = TournamentFormatPlanner(parameters: restored);
      expect(planner.estimatedMinutesPerLeg(const TournamentGameFormat()), 3.5);
      expect(planner.estimatedMatchMinutes(const TournamentGameFormat()), 8.75);
    },
  );

  test(
    'invalid values are rejected and missing stored fields use defaults',
    () {
      expect(
        () => TournamentPlanningParameters.fromValues({
          PlanningParameter.maximumGroups: 0,
        }),
        throwsArgumentError,
      );
      final values = TournamentPlanningParameters.fromJson({
        'maximumGroups': -1,
        'minutes501DoubleOut': 12,
      });
      expect(values.maximumGroups, 4);
      expect(values.minutes501DoubleOut, 12);
      expect(values.maximumSuggestions, 3);
    },
  );

  test('leg duration changes actual planning time', () {
    final base = TournamentFormatPlanner(
      parameters: TournamentPlanningParameters.fromValues({
        PlanningParameter.maximumGroups: 1,
        PlanningParameter.boardIdleMinutes: 0,
      }),
    ).suggest(request).single;
    final slower = TournamentFormatPlanner(
      parameters: TournamentPlanningParameters.fromValues({
        PlanningParameter.maximumGroups: 1,
        PlanningParameter.minutes501DoubleOut: 20,
        PlanningParameter.boardIdleMinutes: 0,
      }),
    ).suggest(request).single;
    expect(slower.estimatedMinutes, base.estimatedMinutes * 4);
  });

  test('group block duration includes idle time between board waves', () {
    final estimate = PlanningDuration.calculate(
      groupSizes: const [4],
      qualifiers: 0,
      boards: 2,
      matchMinutes: 10,
      boardIdleMinutes: 4,
    );

    expect(estimate.groupSlots, 3);
    expect(estimate.groupMinutes, 38);
    expect(estimate.totalMinutes, 38);
  });

  test('group, suggestion and qualification parameters reach suggestions', () {
    final suggestions = TournamentFormatPlanner(
      parameters: TournamentPlanningParameters.fromValues({
        PlanningParameter.maximumGroups: 6,
        PlanningParameter.maximumSuggestions: 6,
        PlanningParameter.qualifiersPerGroup: 1,
      }),
    ).suggest(request);
    expect(suggestions.length, 2);
    expect(suggestions.map((s) => s.stages.first.groupCount), contains(2));
    final twoGroups = suggestions.firstWhere(
      (s) => s.stages.first.groupCount == 2,
    );
    expect(twoGroups.qualifiersPerGroup, 1);
    expect(twoGroups.totalMatches, 13);
  });
}

class _RecordingTournamentStorage extends TournamentStorage {
  CreatedTournament? savedTournament;
  final Completer<void> _completed = Completer<void>();

  Future<void> get saveCompleted => _completed.future;

  @override
  Future<void> saveTournament(CreatedTournament tournament) async {
    savedTournament = tournament;
    _completed.complete();
  }
}
