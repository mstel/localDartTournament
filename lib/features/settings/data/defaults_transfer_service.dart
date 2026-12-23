import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../app/theme_controller.dart';
import '../../rankings/application/ranking_order.dart';
import '../../tournaments/application/group_tie_breaker_preferences.dart';
import '../../tournaments/application/player_insight_preferences.dart';
import '../../tournaments/application/tournament_flow_priority_preferences.dart';
import '../../tournaments/domain/tournament_flow_priority_settings.dart';
import '../../tournaments/domain/player_insight.dart';
import '../../tournaments/domain/tournament_models.dart';
import '../../tournaments/domain/second_screen_widget_placement.dart';
import '../../tournaments/domain/tournament_planning_parameters.dart';
import '../../tournaments/domain/director_schedule_modes.dart';
import '../../tournaments/domain/tournament_settings.dart';
import 'app_presentation_preferences.dart';
import 'director_mode_defaults.dart';
import 'general_defaults_storage.dart';
import 'planning_settings_storage.dart';
import 'kratzer_defaults_storage.dart';
import 'second_screen_layout_defaults_storage.dart';
import '../../tournaments/data/tournament_storage.dart';

class DefaultsTransferService {
  DefaultsTransferService({
    GeneralDefaultsStorage? generalStorage,
    PlanningSettingsStorage? planningStorage,
    DirectorModeDefaultsStorage? directorStorage,
    GroupTieBreakerPreferences? tieBreakerPreferences,
    PlayerInsightPreferencesStorage? insightStorage,
    KratzerDefaultsStorage? kratzerStorage,
    SecondScreenLayoutDefaultsStorage? layoutDefaultsStorage,
    TournamentStorage? tournamentStorage,
  }) : generalStorage = generalStorage ?? const GeneralDefaultsStorage(),
       planningStorage = planningStorage ?? PlanningSettingsStorage(),
       directorStorage = directorStorage ?? const DirectorModeDefaultsStorage(),
       tieBreakerPreferences =
           tieBreakerPreferences ?? GroupTieBreakerPreferences(),
       insightStorage = insightStorage ?? PlayerInsightPreferencesStorage(),
       kratzerStorage = kratzerStorage ?? const KratzerDefaultsStorage(),
       layoutDefaultsStorage =
           layoutDefaultsStorage ?? const SecondScreenLayoutDefaultsStorage(),
       tournamentStorage = tournamentStorage ?? TournamentStorage();

  static const schemaVersion = 3;
  static const maximumBytes = 2 * 1024 * 1024;

  final GeneralDefaultsStorage generalStorage;
  final PlanningSettingsStorage planningStorage;
  final DirectorModeDefaultsStorage directorStorage;
  final GroupTieBreakerPreferences tieBreakerPreferences;
  final PlayerInsightPreferencesStorage insightStorage;
  final KratzerDefaultsStorage kratzerStorage;
  final SecondScreenLayoutDefaultsStorage layoutDefaultsStorage;
  final TournamentStorage tournamentStorage;

  Future<List<int>> exportBytes() async {
    final general = await generalStorage.load();
    final appearance = await AppThemeController.instance.exportUserSettings();
    final rankingSortMode = await loadRankingSortMode();
    final flowPriority = await TournamentFlowPriorityPreferences().load();
    final presentation = await AppPresentationPreferences.load();
    final insights = await insightStorage.load();
    final director = await directorStorage.load();
    final planning = await planningStorage.load();
    final planningSearchDefaults = await planningStorage.loadSearchDefaults();
    final tieBreakers = {
      'groupOrder': await tieBreakerPreferences.load(),
      'groupActive': await tieBreakerPreferences.loadActive(),
      'swissOrder': await tieBreakerPreferences.load(swiss: true),
      'swissActive': await tieBreakerPreferences.loadActive(swiss: true),
    };
    final kratzer = await kratzerStorage.load();
    final storedLayouts = await layoutDefaultsStorage.load();
    final layouts = <String, List<SecondScreenWidgetPlacement>>{
      for (final entry in storedLayouts.layouts.entries)
        entry.key: List.of(entry.value),
    };
    final defaultLayouts = Map<String, String>.of(storedLayouts.defaultLayouts);
    for (final tournament in await tournamentStorage.loadTournaments()) {
      layouts.addAll(tournament.secondScreenLayouts);
      defaultLayouts.addAll(tournament.secondScreenDefaultLayouts);
    }
    final availableDefaultLayouts = {
      for (final entry in defaultLayouts.entries)
        if (layouts.containsKey(entry.value)) entry.key: entry.value,
    };
    final document = <String, Object?>{
      'format': 'dart-tournament-defaults',
      'schemaVersion': schemaVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'defaults': {
        'general': general.toJson(),
        'appearance': appearance,
        'rankingSortMode': rankingSortMode.name,
        'flowPriority': {
          'playerMatchDeficitThreshold':
              flowPriority.playerMatchDeficitThreshold,
          'groupMatchDeficitThreshold': flowPriority.groupMatchDeficitThreshold,
          'usePercentageForGroups': flowPriority.usePercentageForGroups,
        },
        'presentation': {
          'dynamicDashboardEnabled': presentation.dynamicDashboardEnabled,
          'dashboardIntervalSeconds': presentation.dashboardIntervalSeconds,
          'pdfShowDate': presentation.pdfShowDate,
          'pdfShowSignatures': presentation.pdfShowSignatures,
          'pdfShowAdvancement': presentation.pdfShowAdvancement,
          'pdfLandscape': presentation.pdfLandscape,
          'pdfShowNotes': presentation.pdfShowNotes,
          'pdfShowBestPerformances': presentation.pdfShowBestPerformances,
        },
        'insights': {
          'enabledTypes': [
            for (final type in PlayerInsightType.values)
              if (insights.isEnabled(type)) type.name,
          ],
          'thresholds': {
            for (final type in PlayerInsightType.values)
              if (type.hasThreshold) type.name: insights.thresholdFor(type),
          },
        },
        'directorMode': director.toJson(),
        'planning': planning.toJson(),
        'planningSearchDefaults': planningSearchDefaults.toJson(),
        'tieBreakers': tieBreakers,
        'kratzer': kratzer.toJson(),
        'secondScreenLayouts': SecondScreenLayoutDefaults(
          layouts: layouts,
          defaultLayouts: availableDefaultLayouts,
        ).toJson(),
      },
    };
    final bytes = utf8.encode(
      const JsonEncoder.withIndent('  ').convert(document),
    );
    if (bytes.length > maximumBytes) {
      throw const FormatException(
        'Die Einstellungsdatei mit Zweitmonitor-Layouts ist zu groß.',
      );
    }
    return bytes;
  }

  Future<void> importBytes(List<int> bytes) async {
    if (bytes.length > maximumBytes) {
      throw const FormatException('Die Einstellungsdatei ist zu groß.');
    }
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map ||
        decoded['format'] != 'dart-tournament-defaults' ||
        ![1, 2, schemaVersion].contains(decoded['schemaVersion']) ||
        decoded['defaults'] is! Map) {
      throw const FormatException(
        'Die Datei ist kein unterstützter Export der Standardwerte.',
      );
    }
    final defaults = Map<String, dynamic>.from(decoded['defaults'] as Map);
    final appearance = defaults.containsKey('appearance')
        ? _parseAppearance(defaults['appearance'])
        : null;
    final rankingSortMode = defaults.containsKey('rankingSortMode')
        ? _parseRankingSortMode(defaults['rankingSortMode'])
        : null;
    final flowPriority = defaults.containsKey('flowPriority')
        ? _parseFlowPriority(defaults['flowPriority'])
        : null;
    final general = GeneralDefaults.fromJson(
      _object(defaults['general'], 'Allgemein'),
    );
    final presentation = _parsePresentation(defaults['presentation']);
    final insights = _parseInsights(defaults['insights']);
    final directorJson = _object(
      defaults['directorMode'],
      'Turnierleitermodus',
    );
    _validateDirector(directorJson);
    final director = DirectorModeDefaults.fromJson(directorJson);
    final planning = _parsePlanning(defaults['planning']);
    final planningSearchDefaults =
        defaults.containsKey('planningSearchDefaults')
        ? TournamentPlanningSearchDefaults.fromJson(
            _object(defaults['planningSearchDefaults'], 'Turnierformsuche'),
          )
        : const TournamentPlanningSearchDefaults();
    final tieBreakers = _parseTieBreakers(defaults['tieBreakers']);
    final kratzer = defaults.containsKey('kratzer')
        ? KratzerDefaults.fromJson(_object(defaults['kratzer'], 'Kratzer'))
        : const KratzerDefaults();
    final layoutDefaults = defaults.containsKey('secondScreenLayouts')
        ? SecondScreenLayoutDefaults.fromJson(
            _object(defaults['secondScreenLayouts'], 'Zweitmonitor-Layouts'),
          )
        : const SecondScreenLayoutDefaults();

    await generalStorage.save(general);
    if (appearance != null) {
      await AppThemeController.instance.importUserSettings(
        themeMode: appearance.themeMode,
        style: appearance.style,
        brandLogo: appearance.brandLogo,
      );
    }
    if (rankingSortMode != null) await saveRankingSortMode(rankingSortMode);
    if (flowPriority != null) {
      await TournamentFlowPriorityPreferences().save(flowPriority);
    }
    await AppPresentationPreferences.load().then(
      (current) => current.save(
        dynamicDashboardEnabled: presentation.dynamicDashboardEnabled,
        dashboardIntervalSeconds: presentation.dashboardIntervalSeconds,
        pdfShowDate: presentation.pdfShowDate,
        pdfShowSignatures: presentation.pdfShowSignatures,
        pdfShowAdvancement: presentation.pdfShowAdvancement,
        pdfLandscape: presentation.pdfLandscape,
        pdfShowNotes: presentation.pdfShowNotes,
        pdfShowBestPerformances: presentation.pdfShowBestPerformances,
      ),
    );
    await insightStorage.save(insights);
    await directorStorage.save(director);
    await planningStorage.save(
      planning,
      searchDefaults: planningSearchDefaults,
    );
    await tieBreakerPreferences.save(tieBreakers.groupOrder);
    await tieBreakerPreferences.saveActive(tieBreakers.groupActive);
    await tieBreakerPreferences.save(tieBreakers.swissOrder, swiss: true);
    await tieBreakerPreferences.saveActive(
      tieBreakers.swissActive,
      swiss: true,
    );
    await kratzerStorage.save(kratzer);
    await layoutDefaultsStorage.save(layoutDefaults);
  }

  AppPresentationPreferences _parsePresentation(Object? value) {
    final json = _object(value, 'PDF-Spielplan Einstellungen');
    final interval = json['dashboardIntervalSeconds'];
    if (interval is! int || interval < 1 || interval > 300) {
      throw const FormatException('Ungültiges Dashboard-Intervall.');
    }
    return AppPresentationPreferences(
      dynamicDashboardEnabled: _boolean(json, 'dynamicDashboardEnabled'),
      dashboardIntervalSeconds: interval,
      pdfShowDate: _boolean(json, 'pdfShowDate'),
      pdfShowSignatures: _boolean(json, 'pdfShowSignatures'),
      pdfShowAdvancement: _boolean(json, 'pdfShowAdvancement'),
      pdfLandscape: _boolean(json, 'pdfLandscape'),
      pdfShowNotes: _boolean(json, 'pdfShowNotes'),
      pdfShowBestPerformances: _boolean(json, 'pdfShowBestPerformances'),
    );
  }

  ({ThemeMode themeMode, AppThemeStyle style, Uint8List? brandLogo})
  _parseAppearance(Object? value) {
    final json = _object(value, 'Darstellung und Design');
    final mode = ThemeMode.values.where(
      (item) => item.name == json['themeMode'],
    );
    final style = AppThemeStyle.values.where(
      (item) => item.name == json['style'],
    );
    final rawLogo = json['brandLogoBase64'];
    if (mode.isEmpty ||
        style.isEmpty ||
        (rawLogo != null && rawLogo is! String)) {
      throw const FormatException('Ungültige Darstellungseinstellungen.');
    }
    Uint8List? logo;
    if (rawLogo is String) {
      try {
        logo = Uint8List.fromList(base64Decode(rawLogo));
      } on FormatException {
        throw const FormatException(
          'Das gespeicherte Vereinslogo ist ungültig.',
        );
      }
      if (logo.lengthInBytes > 512 * 1024) {
        throw const FormatException('Das Vereinslogo ist größer als 512 KB.');
      }
    }
    return (themeMode: mode.first, style: style.first, brandLogo: logo);
  }

  RankingSortMode _parseRankingSortMode(Object? value) {
    if (value is! String) {
      throw const FormatException('Ungültige Ranglisten-Sortierung.');
    }
    return RankingSortMode.values.firstWhere(
      (mode) => mode.name == value,
      orElse: () =>
          throw const FormatException('Unbekannte Ranglisten-Sortierung.'),
    );
  }

  TournamentFlowPrioritySettings _parseFlowPriority(Object? value) {
    final json = _object(value, 'Prioritätshinweise');
    final playerThreshold = json['playerMatchDeficitThreshold'];
    final groupThreshold = json['groupMatchDeficitThreshold'];
    final percentage = json['usePercentageForGroups'];
    if (playerThreshold is! int ||
        groupThreshold is! int ||
        percentage is! bool) {
      throw const FormatException('Ungültige Prioritätshinweise.');
    }
    final settings = TournamentFlowPrioritySettings(
      playerMatchDeficitThreshold: playerThreshold,
      groupMatchDeficitThreshold: groupThreshold,
      usePercentageForGroups: percentage,
    );
    if (!settings.isValid) {
      throw const FormatException('Ungültige Prioritätsschwellen.');
    }
    return settings;
  }

  /// Omits the volatile export timestamp for stable cloud content hashes.
  Future<List<int>> exportCloudBytes() async {
    final exported = await exportBytes();
    final document = Map<String, dynamic>.from(
      jsonDecode(utf8.decode(exported)) as Map,
    )..remove('exportedAt');
    return utf8.encode(jsonEncode(_canonicalize(document)));
  }

  Object? _canonicalize(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((key) => key.toString()).toList()..sort();
      return {for (final key in keys) key: _canonicalize(value[key])};
    }
    if (value is List) return value.map(_canonicalize).toList();
    return value;
  }

  PlayerInsightPreferences _parseInsights(Object? value) {
    final json = _object(value, 'Insights Standardwerte');
    final rawEnabled = json['enabledTypes'];
    final rawThresholds = json['thresholds'];
    if (rawEnabled is! List || rawThresholds is! Map) {
      throw const FormatException('Ungültige Insights-Standardwerte.');
    }
    final enabled = <PlayerInsightType>{};
    for (final item in rawEnabled) {
      if (item is! String) {
        throw const FormatException('Ungültiger Insight-Schalter.');
      }
      final type = PlayerInsightType.values.where(
        (candidate) => candidate.name == item,
      );
      if (type.isEmpty || !enabled.add(type.first)) {
        throw const FormatException('Unbekannter oder doppelter Insight-Typ.');
      }
    }
    final thresholds = <PlayerInsightType, int>{};
    for (final type in PlayerInsightType.values.where(
      (item) => item.hasThreshold,
    )) {
      final raw = rawThresholds[type.name];
      if (raw is! int ||
          raw < type.minimumThreshold ||
          raw > type.maximumThreshold) {
        throw FormatException('Ungültige Schwelle für ${type.label}.');
      }
      thresholds[type] = raw;
    }
    if (rawThresholds.length != thresholds.length) {
      throw const FormatException('Unbekannte Insights-Schwelle.');
    }
    return PlayerInsightPreferences(
      enabledTypes: enabled,
      thresholds: thresholds,
    );
  }

  TournamentPlanningParameters _parsePlanning(Object? value) {
    final json = _object(value, 'Zeitberechnung & Standardwerte');
    final values = <PlanningParameter, num>{};
    for (final parameter in PlanningParameter.values) {
      final raw = json[parameter.name];
      if (raw is! num || !parameter.accepts(raw)) {
        throw FormatException('Ungültiger Wert für ${parameter.label}.');
      }
      values[parameter] = raw;
    }
    if (json.length != values.length) {
      throw const FormatException('Unbekannter Wert in der Turnierplanung.');
    }
    return TournamentPlanningParameters.fromValues(values);
  }

  ({
    List<String> groupOrder,
    List<String> groupActive,
    List<String> swissOrder,
    List<String> swissActive,
  })
  _parseTieBreakers(Object? value) {
    List<String> validate(Object? raw, List<String> available, String label) {
      if (raw is! List || raw.any((item) => item is! String)) {
        throw FormatException('Ungültige Tie-Breaker-$label.');
      }
      final result = raw.cast<String>();
      if (result.toSet().length != result.length ||
          !result.every(available.contains)) {
        throw FormatException('Ungültige Tie-Breaker-$label.');
      }
      return result;
    }

    if (value is List) {
      final groupOrder = validate(
        value,
        defaultGroupTieBreakers,
        'Reihenfolge',
      );
      if (groupOrder.length != defaultGroupTieBreakers.length) {
        throw const FormatException('Tie-Breaker müssen vollständig sein.');
      }
      return (
        groupOrder: groupOrder,
        groupActive: groupOrder,
        swissOrder: List<String>.from(defaultSwissTieBreakers),
        swissActive: List<String>.from(defaultSwissTieBreakers),
      );
    }
    if (value is! Map) {
      throw const FormatException('Ungültige Tie-Breaker-Einstellungen.');
    }
    final json = Map<String, dynamic>.from(value);
    final groupOrder = validate(
      json['groupOrder'],
      defaultGroupTieBreakers,
      'Reihenfolge',
    );
    final groupActive = validate(
      json['groupActive'],
      defaultGroupTieBreakers,
      'Aktivierung',
    );
    final swissOrder = validate(
      json['swissOrder'],
      defaultSwissTieBreakers,
      'Reihenfolge',
    );
    final swissActive = validate(
      json['swissActive'],
      defaultSwissTieBreakers,
      'Aktivierung',
    );
    if (groupOrder.length != defaultGroupTieBreakers.length ||
        swissOrder.length != defaultSwissTieBreakers.length) {
      throw const FormatException(
        'Die Tie-Breaker müssen vollständig und ohne Duplikate sein.',
      );
    }
    return (
      groupOrder: groupOrder,
      groupActive: groupActive,
      swissOrder: swissOrder,
      swissActive: swissActive,
    );
  }

  void _validateDirector(Map<String, dynamic> json) {
    if (json['version'] != 1 &&
        json['version'] != DirectorModeDefaults.schemaVersion) {
      throw const FormatException('Unbekannte Turnierleiter-Standardwerte.');
    }
    final tournaments = _object(json['tournaments'], 'Turnierleitermodus');
    final league = _object(json['league'], 'Ligaleitung');
    if (tournaments['enabled'] is! bool ||
        tournaments['playerInsights'] is! bool ||
        ![
          DirectorScheduleModes.fixedSchedule,
          DirectorScheduleModes.dynamicMode,
        ].contains(tournaments['scheduleMode']) ||
        ![
          DirectorScheduleModes.group,
          DirectorScheduleModes.global,
        ].contains(tournaments['boardAssignment']) ||
        ![
          DirectorScheduleModes.fixedSchedule,
          DirectorScheduleModes.dynamicMode,
        ].contains(league['scheduleMode']) ||
        !['mirror', 'assigned'].contains(league['suggestionMode'])) {
      throw const FormatException('Ungültige Turnierleiter-Auswahlwerte.');
    }
    _validateAudio(tournaments['audio']);
    _validateAudio(league['audio']);
  }

  void _validateAudio(Object? value) {
    final audio = _object(value, 'Sprachausgabe');
    if (audio['soundModeEnabled'] is! bool ||
        audio['speakNicknameWhenAvailable'] is! bool ||
        audio['readAlternativeRecommendations'] is! bool ||
        !AnnouncementNameFormat.values.any(
          (format) => format.name == audio['nameFormat'],
        ) ||
        audio['alternativeRecommendationCount'] is! int ||
        (audio['alternativeRecommendationCount'] as int) < 0 ||
        (audio['alternativeRecommendationCount'] as int) > 3) {
      throw const FormatException('Ungültige Sprachausgabe-Standardwerte.');
    }
  }

  Map<String, dynamic> _object(Object? value, String label) {
    if (value is! Map) {
      throw FormatException('Ungültige Daten für $label.');
    }
    return Map<String, dynamic>.from(value);
  }

  bool _boolean(Map<String, dynamic> values, String key) {
    final value = values[key];
    if (value is! bool) throw FormatException('Ungültiger Schalter: $key.');
    return value;
  }
}
