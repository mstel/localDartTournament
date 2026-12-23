import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';

import 'package:dart_tournament_manager/features/settings/data/director_mode_defaults.dart';
import 'package:dart_tournament_manager/features/settings/presentation/director_mode_defaults_dialog.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/director_schedule_modes.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';

CreatedTournament _tournament() => CreatedTournament(
  name: 'Modi-Test',
  players: const [],
  stages: const [],
  runStages: const [],
);

TournamentGroup _group(String name, String playType) => TournamentGroup(
  name: name,
  playType: playType,
  players: const [],
  matches: const [],
);

CreatedTournament _tournamentWithStage({
  required String type,
  required int groupCount,
  String groupPlayType = 'round_robin',
}) {
  final groups = [
    for (var index = 0; index < groupCount; index++)
      _group('Gruppe ${index + 1}', groupPlayType),
  ];
  final stage = TournamentStage(
    name: 'Phase',
    type: type,
    groupCount: groupCount,
    groupSizes: List.filled(groupCount, 0),
    groupPlayType: groupPlayType,
  );
  return CreatedTournament(
    name: 'Modi-Test',
    players: const [],
    stages: [stage],
    runStages: [
      GroupTournamentRunStage(
        name: 'Phase',
        groupPlayType: groupPlayType,
        groups: groups,
        qualificationPlan: null,
        tieBreakers: const [],
      ),
    ],
  );
}

void main() {
  testWidgets(
    'group board assignment defaults only appear for multiple groups',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: DirectorModeDefaultsDialog(
            initial: DirectorModeDefaults.defaults,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Boardzuweisung'), findsNWidgets(2));
      expect(find.text('Gruppenphase · eine Gruppe'), findsOneWidget);
      expect(find.text('Schweizer System · eine Gruppe'), findsOneWidget);
      expect(find.text('KO-Phase'), findsOneWidget);
    },
  );

  group('DirectorScheduleModes', () {
    test('legacy dynamic + group maps to plain dynamic', () {
      final json = _tournament().toJson()
        ..['directorPlayOrderMode'] = 'dynamic'
        ..['directorSchedulingStrategy'] = 'group';

      final tournament = CreatedTournament.fromJson(json);

      expect(tournament.directorPlayOrderMode, 'dynamic');
      expect(tournament.directorSchedulingStrategy, 'global');
    });

    test('missing flags map to dynamic + global', () {
      final json = _tournament().toJson()
        ..remove('directorPlayOrderMode')
        ..remove('directorSchedulingStrategy');

      final tournament = CreatedTournament.fromJson(json);

      expect(tournament.directorPlayOrderMode, 'dynamic');
      expect(tournament.directorSchedulingStrategy, 'global');
    });

    test('legacy fixed_order remains a fixed schedule', () {
      final json = _tournament().toJson()
        ..['directorPlayOrderMode'] = 'fixed_order'
        ..['directorSchedulingStrategy'] = 'group';

      final tournament = CreatedTournament.fromJson(json);

      expect(tournament.directorPlayOrderMode, 'fixed_schedule');
      expect(tournament.directorSchedulingStrategy, 'group');
    });

    test('settings defaults cannot persist dynamic + group', () {
      final defaults = DirectorModeDefaults.fromJson({
        'tournaments': {'scheduleMode': 'dynamic', 'boardAssignment': 'group'},
      });

      expect(defaults.tournamentScheduleMode, 'dynamic');
      expect(defaults.tournamentBoardAssignment, 'global');

      final applied = defaults.applyToTournament(_tournament());
      expect(applied.directorPlayOrderMode, 'dynamic');
      expect(applied.directorSchedulingStrategy, 'global');
    });

    test(
      'version 1 defaults remain readable and phase profiles round trip',
      () {
        final legacy = DirectorModeDefaults.fromJson({
          'version': 1,
          'tournaments': {
            'scheduleMode': 'fixed_schedule',
            'boardAssignment': 'global',
          },
        });
        expect(legacy.scheduleDefaultsByStage, isEmpty);

        final configured = legacy.copyWith(
          scheduleDefaultsByStage: const {
            DirectorScheduleModes.groupsMultiple: DirectorScheduleDefault(
              scheduleMode: 'fixed_schedule',
              boardAssignment: 'group',
            ),
            DirectorScheduleModes.knockout: DirectorScheduleDefault(
              scheduleMode: 'dynamic',
              boardAssignment: 'global',
            ),
          },
        );
        final restored = DirectorModeDefaults.fromJson(configured.toJson());
        expect(
          restored
              .scheduleDefaultsByStage[DirectorScheduleModes.groupsMultiple]
              ?.boardAssignment,
          'group',
        );
        expect(
          restored
              .scheduleDefaultsByStage[DirectorScheduleModes.knockout]
              ?.scheduleMode,
          'dynamic',
        );
      },
    );

    test('single group and knockout phases cannot use group assignment', () {
      final defaults = DirectorModeDefaults.defaults.copyWith(
        scheduleDefaultsByStage: const {
          DirectorScheduleModes.groupsSingle: DirectorScheduleDefault(
            scheduleMode: 'fixed_schedule',
            boardAssignment: 'group',
          ),
          DirectorScheduleModes.knockout: DirectorScheduleDefault(
            scheduleMode: 'fixed_schedule',
            boardAssignment: 'group',
          ),
        },
      );

      final singleGroup = _tournamentWithStage(type: 'groups', groupCount: 1);
      defaults.applyToTournament(singleGroup);
      expect(singleGroup.directorPlayOrderMode, 'fixed_schedule');
      expect(singleGroup.directorSchedulingStrategy, 'global');

      final knockout = _tournamentWithStage(
        type: 'single_knockout',
        groupCount: 1,
      );
      defaults.applyToTournament(knockout);
      expect(knockout.directorSchedulingStrategy, 'global');
    });

    test('phase default changes for multiple Swiss groups', () {
      final defaults = DirectorModeDefaults.defaults.copyWith(
        scheduleDefaultsByStage: const {
          DirectorScheduleModes.swissMultiple: DirectorScheduleDefault(
            scheduleMode: 'fixed_schedule',
            boardAssignment: 'group',
          ),
        },
      );
      final tournament = _tournamentWithStage(
        type: 'swiss',
        groupCount: 2,
        groupPlayType: 'swiss',
      );

      defaults.applyToTournament(tournament);

      expect(tournament.directorPlayOrderMode, 'fixed_schedule');
      expect(tournament.directorSchedulingStrategy, 'group');
    });

    test('phase transitions apply the profile for the newly active phase', () {
      final defaults = DirectorModeDefaults.defaults.copyWith(
        scheduleDefaultsByStage: const {
          DirectorScheduleModes.groupsMultiple: DirectorScheduleDefault(
            scheduleMode: 'dynamic',
            boardAssignment: 'global',
          ),
          DirectorScheduleModes.knockout: DirectorScheduleDefault(
            scheduleMode: 'fixed_schedule',
            boardAssignment: 'global',
          ),
        },
      );
      final tournament = _tournamentWithStage(type: 'groups', groupCount: 2);
      tournament.stages.add(
        const TournamentStage(name: 'KO', type: 'single_knockout'),
      );
      tournament.runStages.add(
        const KnockoutTournamentRunStage(name: 'KO', rounds: []),
      );

      defaults.applyToTournament(tournament);
      expect(tournament.directorPlayOrderMode, 'dynamic');
      expect(defaults.applyScheduleForStage(tournament, 1), isTrue);
      expect(tournament.directorPlayOrderMode, 'fixed_schedule');
      expect(tournament.directorSchedulingStrategy, 'global');
    });

    test('manual schedule marker survives a JSON round trip', () {
      final tournament = _tournament()
        ..directorPlayOrderMode = 'fixed_schedule'
        ..directorSchedulingStrategy = 'group'
        ..fixedScheduleManuallyAdjusted = true;

      final restored = CreatedTournament.fromJson(tournament.toJson());

      expect(restored.fixedScheduleManuallyAdjusted, isTrue);
    });

    test('normalizeJson exposes the canonical pair', () {
      final normalized = DirectorScheduleModes.normalizeJson({
        'directorPlayOrderMode': 'dynamic',
        'directorSchedulingStrategy': 'group',
      });

      expect(normalized['directorPlayOrderMode'], 'dynamic');
      expect(normalized['directorSchedulingStrategy'], 'global');
    });
  });
}
