import 'dart:convert';

import '../../settings/data/director_mode_defaults.dart';
import '../data/tournament_storage.dart';
import '../domain/second_screen_dialog_requests.dart';
import '../domain/tournament_models.dart';
import 'tournament_info_summary.dart';

class TournamentCreationController {
  const TournamentCreationController({
    TournamentStorage? storage,
    this.defaults = DirectorModeDefaults.defaults,
  }) : _storage = storage;

  final TournamentStorage? _storage;
  final DirectorModeDefaults defaults;

  static List<TournamentStage> assignSwissPairingSeeds(
    List<TournamentStage> stages, {
    required int Function() seedGenerator,
  }) => List.unmodifiable([
    for (final stage in stages)
      if (stage.isGroupStage &&
          (stage.groupPlayType == 'swiss' ||
              stage.groupPlayTypes.contains('swiss')) &&
          stage.swissFirstRoundSeed == 0)
        stage.copyWith(
          swissFirstRoundSeed: _nextSwissSeed(seedGenerator),
          swissFirstRoundAlgorithmVersion: 2,
        )
      else
        stage,
  ]);

  static int _nextSwissSeed(int Function() seedGenerator) {
    final seed = seedGenerator();
    if (seed <= 0) {
      throw ArgumentError.value(
        seed,
        'seedGenerator',
        'Seed muss positiv sein.',
      );
    }
    return seed;
  }

  bool hasRecordedResults(CreatedTournament tournament) =>
      tournament.runStages.any((stage) {
        if (stage is GroupTournamentRunStage) {
          return stage.groups.any(
            (group) => [
              ...group.matches,
              ...group.knockoutRounds.expand((round) => round),
              ...group.placementMatches,
            ].any((match) => match.hasResult),
          );
        }
        if (stage is KnockoutTournamentRunStage) {
          return [
            ...stage.rounds.expand((round) => round),
            ...stage.placementMatches,
          ].any((match) => match.hasResult);
        }
        return false;
      });

  static String? finalStageAdvancementError(List<TournamentStage> stages) {
    if (stages.isEmpty) return null;
    final finalStage = stages.last;
    final advancingCount = finalStage.qualifiedParticipantCount ?? 0;
    if (!finalStage.isGroupStage || advancingCount <= 0) return null;
    return 'Die letzte Phase „${finalStage.name}“ hat $advancingCount '
        'Weiterkommende, aber keine Folgephase. Füge eine Folgephase hinzu '
        'oder ändere die Weiterkommenszahl.';
  }

  Future<CreatedTournament> createTournament({
    int boardCount = 4,
    bool countsForRanking = false,
    List<String> rankingIds = const [],
    Map<String, int> tieBreakEloRatings = const {},
    required String name,
    required List<TournamentPlayer> players,
    required List<TournamentStage> stages,
    required List<TournamentRunStage> runStages,
    DateTime? tournamentDate,
    int? plannedMinimumMinutes,
    int? plannedMinutes,
    int? plannedMatches,
    Map<String, num>? planningParameterSnapshot,
  }) async {
    final tournament = defaults.applyToTournament(
      _buildTournament(
        boardCount: boardCount,
        name: name,
        players: players,
        stages: stages,
        runStages: runStages,
        countsForRanking: countsForRanking,
        rankingIds: rankingIds,
        tieBreakEloRatings: tieBreakEloRatings,
        tournamentDate: tournamentDate,
        plannedMinimumMinutes: plannedMinimumMinutes,
        plannedMinutes: plannedMinutes,
        plannedMatches: plannedMatches,
        planningParameterSnapshot: planningParameterSnapshot,
      ),
    );
    tournament.secondScreenGroupAssignment = _initialGroupAssignmentRequest(
      tournament,
    );
    await (_storage ?? TournamentStorage()).saveTournament(tournament);
    return tournament;
  }

  SecondScreenGroupAssignmentRequest? _initialGroupAssignmentRequest(
    CreatedTournament tournament,
  ) {
    final stageIndex = tournament.activeStageIndex;
    if (stageIndex < 0 ||
        stageIndex >= tournament.stages.length ||
        stageIndex >= tournament.runStages.length) {
      return null;
    }
    final stage = tournament.stages[stageIndex];
    final runStage = tournament.runStages[stageIndex];
    if (!stage.isGroupStage ||
        stage.groupAssignmentMode == 'manual' ||
        runStage is! GroupTournamentRunStage ||
        runStage.groups.length < 2) {
      return null;
    }
    return SecondScreenGroupAssignmentRequest.create(
      modeLabel: TournamentInfoSummary.groupAssignmentModeLabel(
        stage.groupAssignmentMode,
      ),
      groups: [
        for (final group in runStage.groups)
          SecondScreenAssignmentGroup(
            name: group.name,
            members: [for (final player in group.players) player.name],
          ),
      ],
    );
  }

  Future<CreatedTournament> createTournamentCopy({
    int boardCount = 4,
    bool countsForRanking = false,
    List<String> rankingIds = const [],
    Map<String, int> tieBreakEloRatings = const {},
    required String name,
    required List<TournamentPlayer> players,
    required List<TournamentStage> stages,
    required List<TournamentRunStage> runStages,
    DateTime? tournamentDate,
    int? plannedMinimumMinutes,
    int? plannedMinutes,
    int? plannedMatches,
    Map<String, num>? planningParameterSnapshot,
  }) async {
    final cleanDraft = CreatedTournament.fromJson({
      'name': name,
      'players': players.map((player) => player.toJson()).toList(),
      'stages': stages.map((stage) => stage.toJson()).toList(),
      'runStages': runStages.map(_runStageWithoutResults).toList(),
      'boardCount': boardCount,
      'countsForRanking': countsForRanking,
      'rankingIds': rankingIds,
      'tieBreakEloRatings': tieBreakEloRatings,
      'tournamentDate': ?tournamentDate?.toIso8601String(),
      'plannedMinimumMinutes': ?plannedMinimumMinutes,
      'plannedMinutes': ?plannedMinutes,
      'plannedMatches': ?plannedMatches,
      ...?planningParameterSnapshot == null
          ? null
          : {'planningParameterSnapshot': planningParameterSnapshot},
    });
    return createTournament(
      boardCount: boardCount,
      countsForRanking: countsForRanking,
      rankingIds: rankingIds,
      tieBreakEloRatings: tieBreakEloRatings,
      name: name,
      players: players,
      stages: stages,
      runStages: cleanDraft.runStages,
      tournamentDate: tournamentDate,
      plannedMinimumMinutes: plannedMinimumMinutes,
      plannedMinutes: plannedMinutes,
      plannedMatches: plannedMatches,
      planningParameterSnapshot: planningParameterSnapshot,
    );
  }

  Future<CreatedTournament> updateTournament(
    CreatedTournament existing, {
    required int boardCount,
    required bool countsForRanking,
    required List<String> rankingIds,
    Map<String, int> tieBreakEloRatings = const {},
    required String name,
    required List<TournamentPlayer> players,
    required List<TournamentStage> stages,
    required List<TournamentRunStage> runStages,
    required bool settingsChanged,
    DateTime? tournamentDate,
    int? plannedMinimumMinutes,
    int? plannedMinutes,
    int? plannedMatches,
    Map<String, num>? planningParameterSnapshot,
  }) async {
    if (hasRecordedResults(existing)) {
      throw StateError(
        'Ein Turnier mit eingetragenen Ergebnissen kann nicht überschrieben werden.',
      );
    }
    final updated = CreatedTournament.fromJson({
      ...existing.toJson(),
      'name': name,
      'players': players.map((player) => player.toJson()).toList(),
      'stages': stages.map((stage) => stage.toJson()).toList(),
      'runStages': runStages.map(_runStageToJson).toList(),
      'boardCount': boardCount,
      'countsForRanking': countsForRanking,
      'rankingIds': rankingIds,
      'tieBreakEloRatings': tieBreakEloRatings,
      'tournamentDate': ?tournamentDate?.toIso8601String(),
      'plannedMinimumMinutes': ?plannedMinimumMinutes,
      'plannedMinutes': ?plannedMinutes,
      'plannedMatches': ?plannedMatches,
      ...?planningParameterSnapshot == null
          ? null
          : {'planningParameterSnapshot': planningParameterSnapshot},
      if (settingsChanged) 'activeStageIndex': 0,
      if (settingsChanged) 'completedStageIndexes': const <int>[],
      if (settingsChanged) 'startedAt': null,
      if (settingsChanged) 'finishedAt': null,
      if (settingsChanged) 'pausedAt': null,
      if (settingsChanged) 'blockedBoards': const <int>[],
      if (settingsChanged) 'totalPausedSeconds': 0,
    });
    if (existing.name != updated.name) {
      updated.addActivity(
        'tournament_name_changed',
        'Turniername geändert: ${existing.name} → ${updated.name}',
      );
    }
    if (tournamentDate != null &&
        (existing.tournamentDate == null ||
            existing.tournamentDate!.year != tournamentDate.year ||
            existing.tournamentDate!.month != tournamentDate.month ||
            existing.tournamentDate!.day != tournamentDate.day)) {
      updated.addActivity(
        'tournament_date_changed',
        'Turnierdatum geändert: ${DateTime(tournamentDate.year, tournamentDate.month, tournamentDate.day)}',
      );
    }
    for (var index = 0; index < existing.players.length; index++) {
      if (index >= players.length) break;
      final oldPlayer = existing.players[index];
      final newPlayer = players[index];
      if (oldPlayer.name != newPlayer.name) {
        updated.addActivity(
          'player_renamed',
          'Teilnehmer umbenannt: ${oldPlayer.name} → ${newPlayer.name}',
        );
      }
    }
    for (var index = 0; index < existing.stages.length; index++) {
      if (index >= stages.length) break;
      final oldStage = existing.stages[index];
      final newStage = stages[index];
      if (oldStage.isGroupStage &&
          newStage.isGroupStage &&
          jsonEncode(oldStage.toJson()) != jsonEncode(newStage.toJson())) {
        updated.addActivity(
          'groups_changed',
          'Gruppen in Phase „${oldStage.name}“ verändert',
        );
      }
      if (oldStage.groupTieBreakers.join('|') !=
          newStage.groupTieBreakers.join('|')) {
        updated.addActivity(
          'tiebreakers_changed',
          'Tie-Breaker-Einstellungen in Phase „${oldStage.name}“ geändert',
        );
      }
    }
    await (_storage ?? TournamentStorage()).saveTournament(updated);
    return updated;
  }

  Map<String, dynamic> _runStageToJson(TournamentRunStage stage) {
    if (stage is GroupTournamentRunStage) return stage.toJson();
    if (stage is KnockoutTournamentRunStage) return stage.toJson();
    throw StateError('Nicht unterstützte Turnieretappe: ${stage.runtimeType}');
  }

  Map<String, dynamic> _runStageWithoutResults(TournamentRunStage stage) {
    final json = _runStageToJson(stage);
    if (stage is GroupTournamentRunStage) {
      for (final group in json['groups'] as List) {
        final groupJson = Map<String, dynamic>.from(group as Map);
        _clearMatchList(groupJson['matches'] as List);
        for (final round in groupJson['knockoutRounds'] as List) {
          _clearMatchList(round as List);
        }
        _clearMatchList(groupJson['placementMatches'] as List);
      }
    } else if (stage is KnockoutTournamentRunStage) {
      for (final round in json['rounds'] as List) {
        _clearMatchList(round as List);
      }
      _clearMatchList(json['placementMatches'] as List);
    }
    return json;
  }

  void _clearMatchList(List matches) {
    for (var index = 0; index < matches.length; index++) {
      final match = matches[index];
      final matchJson = Map<String, dynamic>.from(match as Map);
      matchJson
        ..['homeLegs'] = null
        ..['awayLegs'] = null
        ..['homeSets'] = null
        ..['awaySets'] = null
        ..['isAnnulled'] = false
        ..['boardNumber'] = null
        ..['startedAt'] = null
        ..['finishedAt'] = null
        ..['startedPlayers'] = null
        ..['withdrawalSignature'] = null
        ..['withdrawalIgnored'] = false
        ..['withdrawalHadResult'] = false
        ..['bestPerformances'] = const [];
      matches[index] = matchJson;
    }
  }

  CreatedTournament _buildTournament({
    int boardCount = 4,
    required String name,
    required List<TournamentPlayer> players,
    required List<TournamentStage> stages,
    required List<TournamentRunStage> runStages,
    bool countsForRanking = true,
    List<String> rankingIds = const [],
    Map<String, int> tieBreakEloRatings = const {},
    DateTime? tournamentDate,
    int? plannedMinimumMinutes,
    int? plannedMinutes,
    int? plannedMatches,
    Map<String, num>? planningParameterSnapshot,
  }) {
    return CreatedTournament(
      boardCount: boardCount.clamp(1, 64),
      name: name.trim().isEmpty ? 'Neues Turnier' : name.trim(),
      players: players,
      stages: stages,
      runStages: runStages,
      countsForRanking: countsForRanking,
      rankingIds: List.unmodifiable(rankingIds),
      tieBreakEloRatings: tieBreakEloRatings,
      tournamentDate: tournamentDate,
      plannedMinimumMinutes: plannedMinimumMinutes,
      plannedMinutes: plannedMinutes,
      plannedMatches: plannedMatches,
      planningParameterSnapshot: planningParameterSnapshot,
      directorModeEnabled: runStages.any(
        (stage) => stage is KnockoutTournamentRunStage && stage.isKratzer,
      ),
    );
  }
}
