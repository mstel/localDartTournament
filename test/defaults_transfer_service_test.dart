import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_tournament_manager/app/theme_controller.dart';
import 'package:dart_tournament_manager/features/rankings/application/ranking_order.dart';
import 'package:dart_tournament_manager/features/settings/data/app_presentation_preferences.dart';
import 'package:dart_tournament_manager/features/settings/data/defaults_transfer_service.dart';
import 'package:dart_tournament_manager/features/settings/data/director_mode_defaults.dart';
import 'package:dart_tournament_manager/features/settings/data/general_defaults_storage.dart';
import 'package:dart_tournament_manager/features/settings/data/kratzer_defaults_storage.dart';
import 'package:dart_tournament_manager/features/settings/data/second_screen_layout_defaults_storage.dart';
import 'package:dart_tournament_manager/features/settings/data/planning_settings_storage.dart';
import 'package:dart_tournament_manager/features/tournaments/data/tournament_storage.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/director_schedule_modes.dart';
import 'package:dart_tournament_manager/features/tournaments/application/group_tie_breaker_preferences.dart';
import 'package:dart_tournament_manager/features/tournaments/application/player_insight_preferences.dart';
import 'package:dart_tournament_manager/features/tournaments/application/tournament_flow_priority_preferences.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_flow_priority_settings.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/player_insight.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/second_screen_widget_placement.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_planning_parameters.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'defaults export and import round-trip every standard-default area',
    () async {
      SharedPreferences.setMockInitialValues({});
      final directory = await Directory.systemTemp.createTemp(
        'defaults_transfer_test_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final general = const GeneralDefaultsStorage();
      final planning = PlanningSettingsStorage(
        file: File('${directory.path}\\planning_settings.json'),
      );
      final tournamentStorage = TournamentStorage(
        file: File('${directory.path}\\tournaments.json'),
      );
      final service = DefaultsTransferService(
        planningStorage: planning,
        tournamentStorage: tournamentStorage,
      );
      final insightsStorage = PlayerInsightPreferencesStorage();
      final tieBreakers = GroupTieBreakerPreferences();
      const kratzerDefaults = KratzerDefaults(
        pairingMode: KratzerPairingMode.groupsUntilElimination,
        startingLives: 5,
        playersPerBoard: 4,
        lifeDisplayStyle: KratzerLifeDisplayStyle.scratches,
        tieBehavior: KratzerTieBehavior.lastPlayerWithHighestScore,
        gameFormat: TournamentGameFormat(
          x01Score: 701,
          checkoutType: 'master_out',
          doubleIn: true,
          bestOfLegs: 3,
          bestOfSets: 5,
        ),
      );
      await const KratzerDefaultsStorage().save(kratzerDefaults);
      await tournamentStorage.saveTournament(
        CreatedTournament(
          name: 'Layout-Test',
          players: const [],
          stages: const [],
          runStages: const [],
          secondScreenLayouts: {
            'knockout::Mein KO-Layout': [
              const SecondScreenWidgetPlacement(
                widgetId: 'bracket',
                widthUnits: 4,
                startsNewRow: true,
              ),
            ],
          },
          secondScreenDefaultLayouts: {'knockout': 'knockout::Mein KO-Layout'},
        ),
      );
      final insights = PlayerInsightPreferences.defaults()
          .withEnabled(PlayerInsightType.momentum, false)
          .withThreshold(PlayerInsightType.giantKiller, 600);
      final planningValues = TournamentPlanningParameters.fromValues({
        for (final parameter in PlanningParameter.values)
          parameter: parameter == PlanningParameter.minutes501DoubleOut
              ? 3.5
              : parameter.defaultValue,
      });
      const searchDefaults = TournamentPlanningSearchDefaults(
        enabledModes: {'groups:swiss', 'single_knockout'},
        minimumDurationMinutes: 75,
        maximumDurationMinutes: 210,
        targetDurationMinutes: 160,
        requireGroupPhase: true,
        maximumStages: 4,
        preferredFinalStage: 'groups',
      );

      await general.save(const GeneralDefaults(defaultBoardCount: 6));
      await AppThemeController.instance.setThemeMode(ThemeMode.dark);
      await AppThemeController.instance.setThemeStyle(AppThemeStyle.christmas);
      await AppThemeController.instance.setBrandLogo(
        Uint8List.fromList([1, 2, 3, 4]),
      );
      await saveRankingSortMode(RankingSortMode.custom);
      await TournamentFlowPriorityPreferences().save(
        const TournamentFlowPrioritySettings(
          playerMatchDeficitThreshold: 4,
          groupMatchDeficitThreshold: 7,
          usePercentageForGroups: true,
        ),
      );
      await AppPresentationPreferences.load().then(
        (settings) => settings.save(
          dynamicDashboardEnabled: false,
          dashboardIntervalSeconds: 13,
          pdfShowDate: false,
          pdfShowSignatures: true,
          pdfShowAdvancement: false,
          pdfLandscape: false,
          pdfShowNotes: true,
          pdfShowBestPerformances: false,
        ),
      );
      await insightsStorage.save(insights);
      await const DirectorModeDefaultsStorage().save(
        const DirectorModeDefaults(
          tournamentsEnabled: false,
          tournamentScheduleMode: 'fixed_schedule',
          tournamentBoardAssignment: 'global',
          scheduleDefaultsByStage: {
            DirectorScheduleModes.swissMultiple: DirectorScheduleDefault(
              scheduleMode: 'fixed_schedule',
              boardAssignment: 'group',
            ),
          },
          tournamentPlayerInsights: true,
        ),
      );
      await planning.save(planningValues, searchDefaults: searchDefaults);
      await tieBreakers.save(defaultGroupTieBreakers.reversed.toList());
      final activeGroupRules = defaultGroupTieBreakers.take(2).toList();
      final activeSwissRules = defaultSwissTieBreakers.take(3).toList();
      await tieBreakers.saveActive(activeGroupRules);
      await tieBreakers.save(
        defaultSwissTieBreakers.reversed.toList(),
        swiss: true,
      );
      await tieBreakers.saveActive(activeSwissRules, swiss: true);
      final exported = await service.exportBytes();
      final cloudExport = await service.exportCloudBytes();
      final repeatedCloudExport = await service.exportCloudBytes();
      expect(repeatedCloudExport, cloudExport);
      final json = jsonDecode(utf8.decode(exported)) as Map<String, dynamic>;
      expect(json['format'], 'dart-tournament-defaults');
      expect(json['schemaVersion'], DefaultsTransferService.schemaVersion);
      expect(
        (json['defaults'] as Map)['appearance'],
        containsPair('themeMode', 'dark'),
      );
      expect(
        (json['defaults'] as Map)['appearance'],
        containsPair('style', 'christmas'),
      );
      expect((json['defaults'] as Map)['rankingSortMode'], 'custom');
      expect(
        (json['defaults'] as Map)['flowPriority'],
        containsPair('groupMatchDeficitThreshold', 7),
      );
      expect(
        (json['defaults'] as Map)['planning'],
        containsPair('minutes501DoubleOut', 3.5),
      );
      expect(
        (json['defaults'] as Map)['planningSearchDefaults'],
        containsPair('preferredFinalStage', 'groups'),
      );
      expect(
        (json['defaults'] as Map)['kratzer'],
        containsPair('startingLives', 5),
      );
      expect(
        ((json['defaults'] as Map)['secondScreenLayouts']
            as Map)['defaultLayouts'],
        containsPair('knockout', 'knockout::Mein KO-Layout'),
      );

      await general.save(const GeneralDefaults());
      await AppThemeController.instance.setThemeMode(ThemeMode.system);
      await AppThemeController.instance.setThemeStyle(AppThemeStyle.club);
      await AppThemeController.instance.setBrandLogo(null);
      await saveRankingSortMode(RankingSortMode.alphabetical);
      await TournamentFlowPriorityPreferences().save(
        const TournamentFlowPrioritySettings(),
      );
      await AppPresentationPreferences.load().then(
        (settings) => settings.save(
          dynamicDashboardEnabled: true,
          dashboardIntervalSeconds: 5,
          pdfShowDate: true,
          pdfShowSignatures: false,
          pdfShowAdvancement: true,
          pdfLandscape: true,
          pdfShowNotes: false,
          pdfShowBestPerformances: true,
        ),
      );
      await insightsStorage.save(PlayerInsightPreferences.defaults());
      await const DirectorModeDefaultsStorage().save(
        DirectorModeDefaults.defaults,
      );
      await planning.save(const TournamentPlanningParameters());
      await tieBreakers.save(defaultGroupTieBreakers);
      await tieBreakers.saveActive(defaultGroupTieBreakers);
      await tieBreakers.save(defaultSwissTieBreakers, swiss: true);
      await tieBreakers.saveActive(defaultSwissTieBreakers, swiss: true);
      await const KratzerDefaultsStorage().save(const KratzerDefaults());

      await service.importBytes(exported);

      expect((await general.load()).defaultBoardCount, 6);
      expect(AppThemeController.instance.themeMode, ThemeMode.dark);
      expect(
        AppThemeController.instance.themeStyleNotifier.value,
        AppThemeStyle.christmas,
      );
      expect(AppThemeController.instance.logoBytesNotifier.value, [1, 2, 3, 4]);
      expect(await loadRankingSortMode(), RankingSortMode.custom);
      expect(
        await TournamentFlowPriorityPreferences().load(),
        const TournamentFlowPrioritySettings(
          playerMatchDeficitThreshold: 4,
          groupMatchDeficitThreshold: 7,
          usePercentageForGroups: true,
        ),
      );
      final presentation = await AppPresentationPreferences.load();
      expect(presentation.dynamicDashboardEnabled, isFalse);
      expect(presentation.dashboardIntervalSeconds, 13);
      expect(presentation.pdfShowDate, isFalse);
      expect(presentation.pdfLandscape, isFalse);
      expect(presentation.pdfShowBestPerformances, isFalse);
      final restoredInsights = await insightsStorage.load();
      expect(restoredInsights.isEnabled(PlayerInsightType.momentum), isFalse);
      expect(restoredInsights.thresholdFor(PlayerInsightType.giantKiller), 600);
      expect(
        (await const DirectorModeDefaultsStorage().load()).tournamentsEnabled,
        isFalse,
      );
      expect(
        (await const DirectorModeDefaultsStorage().load())
            .scheduleDefaultsByStage[DirectorScheduleModes.swissMultiple]
            ?.boardAssignment,
        'group',
      );
      expect((await planning.load()).minutes501DoubleOut, 3.5);
      final restoredSearchDefaults = await planning.loadSearchDefaults();
      expect(restoredSearchDefaults.enabledModes, searchDefaults.enabledModes);
      expect(
        restoredSearchDefaults.minimumDurationMinutes,
        searchDefaults.minimumDurationMinutes,
      );
      expect(
        restoredSearchDefaults.maximumDurationMinutes,
        searchDefaults.maximumDurationMinutes,
      );
      expect(
        restoredSearchDefaults.targetDurationMinutes,
        searchDefaults.targetDurationMinutes,
      );
      expect(restoredSearchDefaults.requireGroupPhase, isTrue);
      expect(restoredSearchDefaults.maximumStages, 4);
      expect(restoredSearchDefaults.preferredFinalStage, 'groups');
      expect(
        await tieBreakers.load(),
        defaultGroupTieBreakers.reversed.toList(),
      );
      expect(
        (await tieBreakers.loadActive()).toSet(),
        activeGroupRules.toSet(),
      );
      expect(
        await tieBreakers.load(swiss: true),
        defaultSwissTieBreakers.reversed.toList(),
      );
      expect(
        (await tieBreakers.loadActive(swiss: true)).toSet(),
        activeSwissRules.toSet(),
      );
      final restoredKratzer = await const KratzerDefaultsStorage().load();
      expect(restoredKratzer.pairingMode, kratzerDefaults.pairingMode);
      expect(restoredKratzer.startingLives, kratzerDefaults.startingLives);
      expect(restoredKratzer.playersPerBoard, kratzerDefaults.playersPerBoard);
      expect(
        restoredKratzer.lifeDisplayStyle,
        kratzerDefaults.lifeDisplayStyle,
      );
      expect(restoredKratzer.tieBehavior, kratzerDefaults.tieBehavior);
      expect(
        restoredKratzer.gameFormat.toJson(),
        kratzerDefaults.gameFormat.toJson(),
      );
      final importedLayouts = await const SecondScreenLayoutDefaultsStorage()
          .load();
      expect(
        importedLayouts.defaultLayouts['knockout'],
        'knockout::Mein KO-Layout',
      );
      expect(
        importedLayouts.layouts['knockout::Mein KO-Layout']!.single.widgetId,
        'bracket',
      );
    },
  );

  test(
    'invalid defaults file is rejected before changing saved values',
    () async {
      SharedPreferences.setMockInitialValues({});
      final directory = await Directory.systemTemp.createTemp(
        'defaults_transfer_invalid_test_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final general = const GeneralDefaultsStorage();
      await general.save(const GeneralDefaults(defaultBoardCount: 5));
      final service = DefaultsTransferService(
        planningStorage: PlanningSettingsStorage(
          file: File('${directory.path}\\planning_settings.json'),
        ),
        tournamentStorage: TournamentStorage(
          file: File('${directory.path}\\tournaments.json'),
        ),
      );
      final invalid = utf8.encode(
        jsonEncode({
          'format': 'dart-tournament-defaults',
          'schemaVersion': DefaultsTransferService.schemaVersion,
          'defaults': {
            'general': {'schemaVersion': 1, 'defaultBoardCount': 100},
          },
        }),
      );

      await expectLater(
        service.importBytes(invalid),
        throwsA(isA<FormatException>()),
      );
      expect((await general.load()).defaultBoardCount, 5);
    },
  );
}
