import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../tournaments/domain/director_schedule_modes.dart';
import '../../tournaments/domain/tournament_models.dart';
import '../../tournaments/domain/tournament_settings.dart';

class DirectorAudioDefaults {
  const DirectorAudioDefaults({
    this.soundModeEnabled = false,
    this.nameFormat = AnnouncementNameFormat.fullName,
    this.speakNicknameWhenAvailable = false,
    this.readAlternativeRecommendations = false,
    this.alternativeRecommendationCount = 3,
  });

  final bool soundModeEnabled;
  final AnnouncementNameFormat nameFormat;
  final bool speakNicknameWhenAvailable;
  final bool readAlternativeRecommendations;
  final int alternativeRecommendationCount;

  static const defaults = DirectorAudioDefaults();

  DirectorAudioDefaults copyWith({
    bool? soundModeEnabled,
    AnnouncementNameFormat? nameFormat,
    bool? speakNicknameWhenAvailable,
    bool? readAlternativeRecommendations,
    int? alternativeRecommendationCount,
  }) => DirectorAudioDefaults(
    soundModeEnabled: soundModeEnabled ?? this.soundModeEnabled,
    nameFormat: nameFormat ?? this.nameFormat,
    speakNicknameWhenAvailable:
        speakNicknameWhenAvailable ?? this.speakNicknameWhenAvailable,
    readAlternativeRecommendations:
        readAlternativeRecommendations ?? this.readAlternativeRecommendations,
    alternativeRecommendationCount:
        alternativeRecommendationCount ?? this.alternativeRecommendationCount,
  );

  factory DirectorAudioDefaults.fromJson(Map<String, dynamic> json) =>
      DirectorAudioDefaults(
        soundModeEnabled: json['soundModeEnabled'] as bool? ?? false,
        nameFormat: AnnouncementNameFormat.values.firstWhere(
          (format) => format.name == json['nameFormat'],
          orElse: () => AnnouncementNameFormat.fullName,
        ),
        speakNicknameWhenAvailable:
            json['speakNicknameWhenAvailable'] as bool? ?? false,
        readAlternativeRecommendations:
            json['readAlternativeRecommendations'] as bool? ?? false,
        alternativeRecommendationCount:
            ((json['alternativeRecommendationCount'] as num?)?.toInt() ?? 3)
                .clamp(0, 3),
      );

  Map<String, dynamic> toJson() => {
    'soundModeEnabled': soundModeEnabled,
    'nameFormat': nameFormat.name,
    'speakNicknameWhenAvailable': speakNicknameWhenAvailable,
    'readAlternativeRecommendations': readAlternativeRecommendations,
    'alternativeRecommendationCount': alternativeRecommendationCount,
  };

  TournamentSettings applyTo(TournamentSettings settings) => settings.copyWith(
    soundModeEnabled: soundModeEnabled,
    announcementNameFormat: nameFormat,
    speakNicknameWhenAvailable: speakNicknameWhenAvailable,
    readAlternativeRecommendations: readAlternativeRecommendations,
    alternativeRecommendationCount: alternativeRecommendationCount,
  );
}

class DirectorModeDefaults {
  const DirectorModeDefaults({
    this.tournamentsEnabled = true,
    this.tournamentScheduleMode = 'fixed_schedule',
    this.tournamentBoardAssignment = 'group',
    this.scheduleDefaultsByStage = const {},
    this.tournamentAudio = DirectorAudioDefaults.defaults,
    this.tournamentPlayerInsights = false,
    this.leagueScheduleMode = 'fixed_schedule',
    this.leagueSuggestionMode = 'assigned',
    this.leagueAudio = DirectorAudioDefaults.defaults,
  });

  final bool tournamentsEnabled;
  final String tournamentScheduleMode;
  final String tournamentBoardAssignment;
  final Map<String, DirectorScheduleDefault> scheduleDefaultsByStage;
  final DirectorAudioDefaults tournamentAudio;
  final bool tournamentPlayerInsights;
  final String leagueScheduleMode;
  final String leagueSuggestionMode;
  final DirectorAudioDefaults leagueAudio;

  static const defaults = DirectorModeDefaults();
  static const schemaVersion = 2;

  DirectorModeDefaults copyWith({
    bool? tournamentsEnabled,
    String? tournamentScheduleMode,
    String? tournamentBoardAssignment,
    Map<String, DirectorScheduleDefault>? scheduleDefaultsByStage,
    DirectorAudioDefaults? tournamentAudio,
    bool? tournamentPlayerInsights,
    String? leagueScheduleMode,
    String? leagueSuggestionMode,
    DirectorAudioDefaults? leagueAudio,
  }) => DirectorModeDefaults(
    tournamentsEnabled: tournamentsEnabled ?? this.tournamentsEnabled,
    tournamentScheduleMode:
        tournamentScheduleMode ?? this.tournamentScheduleMode,
    tournamentBoardAssignment:
        tournamentBoardAssignment ?? this.tournamentBoardAssignment,
    scheduleDefaultsByStage:
        scheduleDefaultsByStage ?? this.scheduleDefaultsByStage,
    tournamentAudio: tournamentAudio ?? this.tournamentAudio,
    tournamentPlayerInsights:
        tournamentPlayerInsights ?? this.tournamentPlayerInsights,
    leagueScheduleMode: leagueScheduleMode ?? this.leagueScheduleMode,
    leagueSuggestionMode: leagueSuggestionMode ?? this.leagueSuggestionMode,
    leagueAudio: leagueAudio ?? this.leagueAudio,
  );

  factory DirectorModeDefaults.fromJson(Map<String, dynamic> json) {
    final version = json['version'];
    if (version != null && version != 1 && version != schemaVersion) {
      throw FormatException(
        'Turnierleiter-Standardwerte-Version $version wird nicht unterstützt.',
      );
    }
    final tournament = Map<String, dynamic>.from(
      json['tournaments'] as Map? ?? const {},
    );
    final league = Map<String, dynamic>.from(
      json['league'] as Map? ?? const {},
    );
    final scheduleMode = DirectorScheduleModes.playOrderMode(
      tournament['scheduleMode'],
    );
    return DirectorModeDefaults(
      tournamentsEnabled: tournament['enabled'] as bool? ?? true,
      tournamentScheduleMode: scheduleMode,
      tournamentBoardAssignment: DirectorScheduleModes.schedulingStrategy(
        tournament['boardAssignment'],
        scheduleMode,
      ),
      scheduleDefaultsByStage: _scheduleDefaultsFromJson(
        tournament['scheduleDefaultsByStage'],
      ),
      tournamentAudio: DirectorAudioDefaults.fromJson(
        Map<String, dynamic>.from(tournament['audio'] as Map? ?? const {}),
      ),
      tournamentPlayerInsights: tournament['playerInsights'] as bool? ?? false,
      leagueScheduleMode: _oneOf(league['scheduleMode'], const [
        'fixed_schedule',
        'dynamic',
      ], 'fixed_schedule'),
      leagueSuggestionMode: _oneOf(league['suggestionMode'], const [
        'mirror',
        'assigned',
      ], 'assigned'),
      leagueAudio: DirectorAudioDefaults.fromJson(
        Map<String, dynamic>.from(league['audio'] as Map? ?? const {}),
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'version': schemaVersion,
    'tournaments': {
      'enabled': tournamentsEnabled,
      'scheduleMode': tournamentScheduleMode,
      'boardAssignment': tournamentBoardAssignment,
      'scheduleDefaultsByStage': {
        for (final entry in scheduleDefaultsByStage.entries)
          entry.key: entry.value.toJson(),
      },
      'audio': tournamentAudio.toJson(),
      'playerInsights': tournamentPlayerInsights,
    },
    'league': {
      'scheduleMode': leagueScheduleMode,
      'suggestionMode': leagueSuggestionMode,
      'audio': leagueAudio.toJson(),
    },
  };

  /// Applies the defaults to a newly created regular tournament.
  CreatedTournament applyToTournament(CreatedTournament tournament) {
    tournament
      ..directorModeEnabled = tournamentsEnabled
      ..showPlayerInsights = tournamentPlayerInsights
      ..tournamentSettings = tournamentAudio.applyTo(
        tournament.tournamentSettings,
      );
    if (tournament.stages.isNotEmpty) {
      applyScheduleForStage(tournament, tournament.activeStageIndex);
    } else {
      tournament
        ..directorPlayOrderMode = tournamentScheduleMode
        ..directorSchedulingStrategy = DirectorScheduleModes.schedulingStrategy(
          tournamentBoardAssignment,
          tournamentScheduleMode,
        );
    }
    return tournament;
  }

  /// Applies the matching director schedule default to one phase.
  ///
  /// Kratzer has its own schedule behavior and is intentionally left alone.
  bool applyScheduleForStage(CreatedTournament tournament, int stageIndex) {
    if (stageIndex < 0 ||
        stageIndex >= tournament.stages.length ||
        stageIndex >= tournament.runStages.length) {
      return false;
    }
    final stage = tournament.stages[stageIndex];
    final runStage = tournament.runStages[stageIndex];
    final groupCount = runStage is GroupTournamentRunStage
        ? runStage.groups.length
        : stage.groupCount ?? stage.groupSizes.length;
    final profile = DirectorScheduleModes.profileForStage(
      stageType: stage.type,
      groupPlayType: stage.groupPlayType,
      groupCount: groupCount,
    );
    if (profile == null) return false;
    final value =
        scheduleDefaultsByStage[profile] ??
        DirectorScheduleDefault(
          scheduleMode: tournamentScheduleMode,
          boardAssignment: tournamentBoardAssignment,
        );
    tournament
      ..directorPlayOrderMode = value.scheduleMode
      ..directorSchedulingStrategy =
          DirectorScheduleModes.boardAssignmentForStage(
            value: value.boardAssignment,
            playOrderMode: value.scheduleMode,
            stageType: stage.type,
            groupCount: groupCount,
          );
    return true;
  }

  /// Applies the defaults to a newly created league/friendly match. The
  /// director mode is always forced on for this mode.
  CreatedTournament applyToLeagueMatch(CreatedTournament tournament) {
    tournament
      ..directorModeEnabled = true
      ..directorPlayOrderMode = leagueScheduleMode
      ..directorMultiBoardAssignmentBehavior = leagueSuggestionMode
      ..tournamentSettings = leagueAudio.applyTo(tournament.tournamentSettings);
    return tournament;
  }

  static String _oneOf(Object? value, List<String> allowed, String fallback) =>
      allowed.contains(value) ? value! as String : fallback;

  static Map<String, DirectorScheduleDefault> _scheduleDefaultsFromJson(
    Object? value,
  ) {
    if (value == null) return const {};
    if (value is! Map) {
      throw const FormatException('Ungültige phasenspezifische Spielpläne.');
    }
    final result = <String, DirectorScheduleDefault>{};
    for (final entry in value.entries) {
      final key = entry.key.toString();
      if (!DirectorScheduleModes.defaultProfiles.contains(key) ||
          entry.value is! Map) {
        throw const FormatException(
          'Ungültige phasenspezifische Spielplan-Auswahl.',
        );
      }
      result[key] = DirectorScheduleDefault.fromJson(
        Map<String, dynamic>.from(entry.value as Map),
      );
    }
    return Map.unmodifiable(result);
  }
}

class DirectorScheduleDefault {
  const DirectorScheduleDefault({
    this.scheduleMode = DirectorScheduleModes.fixedSchedule,
    this.boardAssignment = DirectorScheduleModes.group,
  });

  final String scheduleMode;
  final String boardAssignment;

  factory DirectorScheduleDefault.fromJson(Map<String, dynamic> json) {
    final scheduleMode = json['scheduleMode'];
    final boardAssignment = json['boardAssignment'];
    if (![
          DirectorScheduleModes.fixedSchedule,
          DirectorScheduleModes.dynamicMode,
        ].contains(scheduleMode) ||
        ![
          DirectorScheduleModes.group,
          DirectorScheduleModes.global,
        ].contains(boardAssignment)) {
      throw const FormatException(
        'Ungültige phasenspezifische Spielplan-Auswahl.',
      );
    }
    return DirectorScheduleDefault(
      scheduleMode: scheduleMode! as String,
      boardAssignment: DirectorScheduleModes.schedulingStrategy(
        boardAssignment,
        scheduleMode as String,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'scheduleMode': scheduleMode,
    'boardAssignment': boardAssignment,
  };
}

class DirectorModeDefaultsStorage {
  const DirectorModeDefaultsStorage();

  static const _key = 'director_mode_defaults_v1';

  Future<DirectorModeDefaults> load() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final raw = preferences.getString(_key);
      if (raw == null || raw.trim().isEmpty) {
        return DirectorModeDefaults.defaults;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return DirectorModeDefaults.defaults;
      return DirectorModeDefaults.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return DirectorModeDefaults.defaults;
    }
  }

  Future<void> save(DirectorModeDefaults value) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(_key, jsonEncode(value.toJson()));
    if (!saved) {
      throw StateError(
        'Turnierleiter-Standardwerte konnten nicht gespeichert werden.',
      );
    }
  }
}
