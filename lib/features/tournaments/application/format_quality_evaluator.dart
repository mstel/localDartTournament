import 'dart:math';

import '../domain/tournament_format_planner.dart';

/// Deterministic, explainable quality scoring for format-finder candidates.
///
/// Lower scores are better. The ranking component weights structure and
/// fairness much more heavily than minute-level time differences.
class FormatQualityEvaluator {
  const FormatQualityEvaluator();

  TournamentFormatSuggestion evaluate(
    TournamentFormatSuggestion suggestion,
    TournamentPlanningRequest request,
  ) {
    final configurations = suggestion.configurations;
    final groupStages = configurations
        .where((stage) => stage.isGroupStage)
        .toList();
    final knockoutStages = configurations
        .where((stage) => stage.type.contains('knockout'))
        .toList();

    var repeatMatchCount = 0;
    var groupQualityScore = 0.0;
    var opponentDiversityScore = 0.0;
    var playBalanceScore = 0.0;
    var participantMinutes = 0.0;
    var participantCountForBalance = 0;

    for (final stage in groupStages) {
      final sizes = stage.groupSizes;
      final repeats = stage.groupRoundRobinRepeats;
      if (sizes.isEmpty) continue;
      final variance = _variance(sizes.map((size) => size.toDouble()).toList());
      final mean = sizes.reduce((a, b) => a + b) / sizes.length;
      final sizePenalty = mean > 0 ? variance / mean : 0;
      final smallGroupPenalty = sizes.where((size) => size < 4).length * 4;
      var stageRepeatMatches = 0;
      var stageDiversity = 0.0;
      for (var i = 0; i < sizes.length; i++) {
        final size = sizes[i];
        final repeat = i < repeats.length ? repeats[i] : 1;
        final pairs = size * (size - 1) ~/ 2;
        stageRepeatMatches += pairs * max(0, repeat - 1);
        if (size > 1) {
          stageDiversity += (size - 1) / max(1, repeat * (size - 1));
        }
      }
      stageDiversity = sizes.isEmpty ? 0 : stageDiversity / sizes.length;
      opponentDiversityScore += stageRepeatMatches == 0
          ? stageDiversity
          : stageDiversity * 0.65;
      repeatMatchCount += stageRepeatMatches;
      groupQualityScore +=
          sizePenalty * 8 +
          smallGroupPenalty +
          stageRepeatMatches * 1.5 +
          (1 - stageDiversity) * 12;

      final matchesPerPlayer = suggestion.stageMatchCounts.isEmpty
          ? 0
          : suggestion.stageMatchCounts.first /
                max(1, suggestion.participantCount);
      participantMinutes += matchesPerPlayer;
      participantCountForBalance += sizes.reduce((a, b) => a + b);
    }
    final fairnessSpread = participantCountForBalance > 0
        ? participantMinutes / max(1, groupStages.length)
        : 0.0;
    playBalanceScore = 10 - min(10.0, fairnessSpread);

    final isSwiss = groupStages.any((stage) => stage.groupPlayType == 'swiss');
    final isDoubleRoundRobin = groupStages.any(
      (stage) => (stage.groupRoundRobinRepeats).any((repeat) => repeat > 1),
    );
    final isLimitedRoundRobin = groupStages.any(
      (stage) => stage.groupMaxGamesPerPlayer.any((limit) => limit != null),
    );
    final hasPreferredGroupFinal =
        groupStages.isNotEmpty &&
        knockoutStages.isNotEmpty &&
        !isDoubleRoundRobin &&
        !isLimitedRoundRobin;

    var formatPriority = 2;
    if (configurations.any((stage) => stage.type == 'kratzer')) {
      formatPriority = 3;
    } else if (configurations.any((stage) => stage.type == 'triple_knockout')) {
      formatPriority = 3;
    } else if (configurations.any((stage) => stage.type == 'double_knockout')) {
      formatPriority = 2;
    } else if (hasPreferredGroupFinal || isSwiss && knockoutStages.isNotEmpty) {
      formatPriority = 0;
    } else if (groupStages.length > 1 &&
        knockoutStages.isEmpty &&
        request.considerKnockout) {
      formatPriority = 2;
    } else if (groupStages.isNotEmpty &&
        !isDoubleRoundRobin &&
        !isLimitedRoundRobin &&
        knockoutStages.isEmpty) {
      formatPriority = 1;
    } else if (knockoutStages.isNotEmpty &&
        groupStages.isEmpty &&
        configurations.length == 1) {
      formatPriority = 2;
    }

    var finalSizeScore = 0.0;
    if (knockoutStages.isNotEmpty) {
      final finalStage = knockoutStages.last;
      final finalParticipants =
          finalStage.knockoutParticipantCount ?? suggestion.participantCount;
      if (finalParticipants == 2) {
        finalSizeScore = 120;
      } else if ([3, 5, 7].contains(finalParticipants)) {
        finalSizeScore = 80;
      } else if (finalParticipants == 4) {
        finalSizeScore = request.players >= 12 ? 24 : 0;
      } else if (finalParticipants == 8) {
        finalSizeScore = request.boards >= 4 ? 1 : 3;
      } else if (finalParticipants == 16) {
        finalSizeScore = request.boards >= 8 ? 2 : 5;
      } else if (finalParticipants == 32) {
        finalSizeScore = request.boards >= 16 ? 3 : 8;
      } else if ([6, 10, 12].contains(finalParticipants)) {
        finalSizeScore = 40;
      } else if (finalParticipants > 32) {
        finalSizeScore = 100 + (finalParticipants - 32).toDouble();
      } else {
        finalSizeScore = 30;
      }
    }

    var distanceScore = 0.0;
    for (final stage in configurations) {
      final format = stage.gameFormat;
      if (format.bestOfLegs == 3 || format.bestOfLegs == 5) {
        distanceScore += 0;
      } else if (format.bestOfLegs == 1) {
        distanceScore += 80;
      } else {
        distanceScore += 30 + (format.bestOfLegs - 5).abs() * 2;
      }
    }

    var timeScore = 0.0;
    if (request.targetMinutes != null) {
      timeScore = (suggestion.estimatedMinutes - request.targetMinutes!)
          .abs()
          .toDouble();
    } else {
      final outsideLow = max(
        0,
        request.minimumMinutes - suggestion.estimatedMinutes,
      );
      final outsideHigh = max(
        0,
        suggestion.estimatedMinutes - request.maximumMinutes,
      );
      timeScore = (outsideLow + outsideHigh).toDouble();
    }

    // 1000 per format tier makes sports quality dominate a few minutes of
    // time deviation, while "very far" candidates remain visible only with
    // transparent time score.
    final qualityScore =
        formatPriority * 1000 +
        repeatMatchCount * 40 +
        groupQualityScore * 20 +
        playBalanceScore * 8 +
        finalSizeScore * 30 +
        distanceScore * 12 +
        timeScore * 0.25;

    final normalizedOpponentDiversity = groupStages.isEmpty
        ? 1.0
        : opponentDiversityScore / groupStages.length;
    final deduplicationParts = configurations.map((stage) {
      final sizes = stage.groupSizes.join(',');
      final repeats = stage.groupRoundRobinRepeats.join(',');
      final finalParticipants =
          stage.knockoutParticipantCount?.toString() ?? '0';
      return '${stage.type}:${stage.groupPlayType}:$sizes:$repeats:$finalParticipants';
    }).toList();

    return TournamentFormatSuggestion(
      title: suggestion.title,
      stages: suggestion.stages,
      minimumMatchesPerPlayer: suggestion.minimumMatchesPerPlayer,
      totalMatches: suggestion.totalMatches,
      estimatedMinutes: suggestion.estimatedMinutes,
      effectiveBoards: suggestion.effectiveBoards,
      participantCount: suggestion.participantCount,
      isClosestAlternative: suggestion.isClosestAlternative,
      qualifiersPerGroup: suggestion.qualifiersPerGroup,
      duration: suggestion.duration,
      boardCount: suggestion.boardCount,
      configurations: suggestion.configurations,
      stageMatchCounts: suggestion.stageMatchCounts,
      variableMatches: suggestion.variableMatches,
      knockoutPlacementPlaces: suggestion.knockoutPlacementPlaces,
      knockoutSeedingMode: suggestion.knockoutSeedingMode,
      qualityScore: qualityScore,
      formatPriority: formatPriority,
      groupQualityScore: groupQualityScore,
      opponentDiversityScore: normalizedOpponentDiversity,
      repeatMatchCount: repeatMatchCount,
      playBalanceScore: playBalanceScore,
      finalSizeScore: finalSizeScore,
      distanceScore: distanceScore,
      timeScore: timeScore,
      deduplicationKey: deduplicationParts.join('|'),
    );
  }

  double _variance(List<double> values) {
    if (values.isEmpty) return 0;
    final mean = values.reduce((a, b) => a + b) / values.length;
    return values.fold<double>(
          0,
          (sum, value) => sum + pow(value - mean, 2).toDouble(),
        ) /
        values.length;
  }
}
