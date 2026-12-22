import 'package:flutter/material.dart';

import '../../../../../shared/theme/tournament_display_palette.dart';
import '../../../../../shared/utils/match_display.dart';
import '../../../../rankings/application/tournament_match_elo_service.dart';
import '../../../application/player_withdrawal_service.dart';
import '../../../domain/engines/group_standings_engine.dart';
import '../../../domain/engines/qualification_certainty.dart';
import '../../../domain/knockout_round_names.dart';
import '../../../domain/tournament_models.dart';
import '../../../../statistics/domain/best_performance.dart';

class RecentMatchResultLogEntry extends StatelessWidget {
  const RecentMatchResultLogEntry({
    super.key,
    required this.tournament,
    required this.match,
    required this.eloChanges,
    this.eloError,
    this.showBoardNumber = true,
    this.onTap,
    this.onUndo,
    this.undoTooltip = 'Letzte Partie rückgängig',
  });

  final CreatedTournament tournament;
  final GroupMatch match;
  final List<TournamentMatchEloChange> eloChanges;
  final String? eloError;
  final bool showBoardNumber;
  final VoidCallback? onTap;
  final VoidCallback? onUndo;
  final String undoTooltip;

  @override
  Widget build(BuildContext context) {
    final palette = TournamentDisplayPalette.forColorScheme(
      Theme.of(context).colorScheme,
    );
    final homePlayer = match.homePlayer;
    final awayPlayer = match.awayPlayer;
    final homeIsWinner = homePlayer != null && match.winner == homePlayer;
    final awayIsWinner = awayPlayer != null && match.winner == awayPlayer;
    final homeColor = homeIsWinner
        ? const Color(0xFF4ED9A4)
        : homePlayer != null && match.loser == homePlayer
        ? const Color(0xFFFF7777)
        : palette.text;
    final awayColor = awayIsWinner
        ? const Color(0xFF4ED9A4)
        : awayPlayer != null && match.loser == awayPlayer
        ? const Color(0xFFFF7777)
        : palette.text;
    final homeStatus = homePlayer == null
        ? null
        : _recentPlayerStatus(tournament, match, homePlayer);
    final awayStatus = awayPlayer == null
        ? null
        : _recentPlayerStatus(tournament, match, awayPlayer);
    final time = match.finishedAt?.toLocal();
    final koContextLabel = _knockoutMatchContextLabel(tournament, match);
    final homeTextSpan = TextSpan(
      children: [
        TextSpan(
          text: homePlayer?.name ?? '?',
          style: TextStyle(color: homeColor, fontWeight: FontWeight.w600),
        ),
        if (homeStatus != null)
          TextSpan(
            text: ' ($homeStatus)',
            style: TextStyle(color: palette.mutedText, fontSize: 10),
          ),
      ],
    );
    final awayTextSpan = TextSpan(
      children: [
        TextSpan(
          text: awayPlayer?.name ?? '?',
          style: TextStyle(color: awayColor, fontWeight: FontWeight.w600),
        ),
        if (awayStatus != null)
          TextSpan(
            text: ' ($awayStatus)',
            style: TextStyle(color: palette.mutedText, fontSize: 10),
          ),
      ],
    );

    final content = Padding(
      key:
          key ??
          ValueKey(
            'recent-result-${match.round}-'
            '${match.isKratzer ? match.participantLabel : homePlayer?.tournamentIdentity}-'
            '${awayPlayer?.tournamentIdentity}',
          ),
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Tooltip(
                  message: match.participantLabel,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        if (match.isKratzer)
                          TextSpan(
                            text: match.participantLabel,
                            style: TextStyle(
                              color: palette.text,
                              fontWeight: FontWeight.w600,
                            ),
                          )
                        else ...[
                          if (awayIsWinner) awayTextSpan else homeTextSpan,
                          TextSpan(
                            text: homeIsWinner || awayIsWinner
                                ? ' besiegte '
                                : ' spielte gegen ',
                            style: TextStyle(color: palette.text),
                          ),
                          if (awayIsWinner) homeTextSpan else awayTextSpan,
                        ],
                        if (koContextLabel != null)
                          TextSpan(
                            text: ' · $koContextLabel',
                            style: TextStyle(
                              color: palette.mutedText,
                              fontSize: 12,
                            ),
                          ),
                        if (showBoardNumber && match.boardNumber != null)
                          TextSpan(
                            text:
                                ' an ${tournament.boardDisplayName(match.boardNumber!)}',
                            style: TextStyle(color: palette.mutedText),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              DecoratedBox(
                decoration: BoxDecoration(
                  color:
                      match.isKratzer ||
                          match.isAnnulled ||
                          match.matchOutcome == MatchOutcome.voided ||
                          match.matchOutcome == MatchOutcome.abandoned
                      ? const Color(0xFF4A2527)
                      : const Color(0xFF123D2D),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  child: Text(
                    _recentMatchBadgeText(match),
                    style: TextStyle(
                      color:
                          match.isKratzer ||
                              match.isAnnulled ||
                              match.matchOutcome == MatchOutcome.voided ||
                              match.matchOutcome == MatchOutcome.abandoned
                          ? const Color(0xFFFFAAAA)
                          : const Color(0xFF4ED9A4),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              if (time != null) ...[
                const SizedBox(width: 10),
                Text(
                  '${time.hour.toString().padLeft(2, '0')}:'
                  '${time.minute.toString().padLeft(2, '0')}',
                  style: TextStyle(color: palette.mutedText, fontSize: 11),
                ),
              ],
              if (onUndo != null) ...[
                const SizedBox(width: 4),
                Tooltip(
                  message: undoTooltip,
                  child: IconButton(
                    key: ValueKey(
                      'recent-result-undo-${match.round}-${match.homePlayer?.tournamentIdentity}-${match.awayPlayer?.tournamentIdentity}',
                    ),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 48,
                      height: 48,
                    ),
                    onPressed: onUndo,
                    icon: const Icon(Icons.undo, size: 20),
                  ),
                ),
              ],
            ],
          ),
          if (tournament.showAchievementNotifications)
            for (final notice in match.achievementNotifications)
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Tooltip(
                  message: notice.explanation,
                  child: Row(
                    children: [
                      const Icon(
                        Icons.emoji_events_outlined,
                        size: 16,
                        color: Color(0xFFFFD166),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${notice.playerName} hat „${notice.achievementName}“ '
                          'erzielt! · ${notice.rankingName}',
                          style: const TextStyle(
                            color: Color(0xFFFFD166),
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          if (eloError != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                eloError!,
                style: const TextStyle(color: Color(0xFFFFCC80), fontSize: 11),
              ),
            )
          else
            for (final change in eloChanges)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Row(
                  children: [
                    Expanded(
                      child: _eloRatingText(
                        change.homeDelta,
                        change.homeRatingBefore,
                        change.homeRatingAfter,
                        TextAlign.start,
                        hypothetical: change.homeHypothetical,
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        '${change.rankingName} · ${tournament.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: palette.mutedText,
                          fontSize: 10,
                        ),
                      ),
                    ),
                    Expanded(
                      child: _eloRatingText(
                        change.awayDelta,
                        change.awayRatingBefore,
                        change.awayRatingAfter,
                        TextAlign.end,
                        hypothetical: change.awayHypothetical,
                      ),
                    ),
                  ],
                ),
              ),
          if (match.bestPerformances.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Wrap(
                spacing: 4,
                runSpacing: 2,
                children: [
                  for (final performance in match.bestPerformances)
                    _RecentPerformanceBadge(performance: performance),
                ],
              ),
            ),
        ],
      ),
    );
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: content,
      ),
    );
  }
}

String? _knockoutMatchContextLabel(
  CreatedTournament tournament,
  GroupMatch match,
) {
  final rawLabel = match.label?.trim();
  if (rawLabel != null && rawLabel.isNotEmpty) {
    return rawLabel;
  }
  for (final stage in tournament.runStages) {
    if (stage is! KnockoutTournamentRunStage || stage.isKratzer) continue;
    if (stage.placementMatches.contains(match)) {
      final place = match.placementRank;
      if (place != null) {
        return place == 3
            ? 'Spiel um Platz 3'
            : 'Platz $place/${place + 1}';
      }
      return 'Platzierungsspiel';
    }
    for (var i = 0; i < stage.rounds.length; i++) {
      if (stage.rounds[i].contains(match)) {
        if (stage.eliminationLossLimit == 1) {
          return knockoutRoundName(i, stage.rounds.length);
        }
        return 'Runde ${i + 1}';
      }
    }
  }
  return null;
}

String _recentMatchBadgeText(GroupMatch match) {
  if (match.isAnnulled || match.matchOutcome == MatchOutcome.voided) {
    return 'annulliert';
  }
  if (match.matchOutcome == MatchOutcome.abandoned) {
    return 'abgebrochen';
  }
  if (match.isKratzer) {
    return _recentKratzerScoreLabel(match);
  }
  if (match.withdrawalIgnored) {
    return 'nicht gewertet';
  }
  switch (match.matchOutcome) {
    case MatchOutcome.walkover:
      if (match.homeScore != null && match.awayScore != null) {
        return '${winnerFirstScore(match)} · kampflos';
      }
      return 'Nichtantritt';
    case MatchOutcome.forfeit:
      return 'Aufgabe';
    case MatchOutcome.disqualified:
      return 'Disqualifiziert';
    case MatchOutcome.sharedDecider:
      return 'Stechen';
    case MatchOutcome.regular:
    case MatchOutcome.draw:
    case MatchOutcome.abandoned:
    case MatchOutcome.voided:
      if (match.withdrawalSignature != null && !match.withdrawalHadResult) {
        return '${winnerFirstScore(match)} · kampflos';
      }
      return winnerFirstScore(match);
  }
}

String _recentKratzerScoreLabel(GroupMatch match) {
  if (match.manualScratchAdjustment != 0) {
    final amount = match.manualScratchAdjustment;
    return 'Manuelle Kratzerkorrektur: '
        '${amount > 0 ? '+' : ''}$amount Kratzer';
  }
  if (match.kratzerLifeChanges.isNotEmpty) {
    return match.kratzerLifeChanges
        .map((change) {
          final amount = change.amount;
          return '${change.player.name} '
              '(${amount > 0 ? '+' : ''}$amount Kratzer)';
        })
        .join(' · ');
  }
  return match.scoreLabel;
}

String? _recentPlayerStatus(
  CreatedTournament tournament,
  GroupMatch match,
  TournamentPlayer player,
) {
  if (PlayerWithdrawalService.policy(tournament, player) != null) {
    return 'Ausgeschieden';
  }
  for (
    var stageIndex = 0;
    stageIndex < tournament.runStages.length;
    stageIndex++
  ) {
    final stage = tournament.runStages[stageIndex];
    if (stage is GroupTournamentRunStage) {
      final groupIndex = stage.groups.indexWhere(
        (group) => group.matches.contains(match),
      );
      if (groupIndex < 0) continue;
      final group = stage.groups[groupIndex];
      final standings = GroupStandingsEngine().calculate(
        group,
        stage.tieBreakers,
        tournament: tournament,
      );
      final place = standings.indexWhere(
        (standing) => standing.player == player,
      );
      if (place < 0) return null;
      final plan = stage.qualificationPlan;
      final status = plan?.statusFor(groupIndex + 1, place + 1);
      if (status == QualificationPlaceStatus.fixed) {
        final fixedPlaces = plan == null
            ? 2
            : plan.fixedForGroup(groupIndex + 1);
        if (const QualificationCertainty().isCertain(
          standing: standings[place],
          place: place + 1,
          fixedPlaces: fixedPlaces,
          standings: standings,
          matches: group.matches,
          tieBreakers: stage.tieBreakers,
        )) {
          return 'Kommt sicher weiter';
        }
      }
      if (status == QualificationPlaceStatus.comparison) {
        return 'Vergleich um Zusatzplatz';
      }
      if (status == QualificationPlaceStatus.playoff) {
        return 'Playoff um den Einzug in die nächste Phase';
      }
      if (status == QualificationPlaceStatus.eliminated && plan != null) {
        final fixedPlaces = plan.fixedForGroup(groupIndex + 1);
        if (const QualificationCertainty().isEliminatedCertain(
          standing: standings[place],
          place: place + 1,
          fixedPlaces: fixedPlaces,
          standings: standings,
          matches: group.matches,
          tieBreakers: stage.tieBreakers,
          maxLegsPerMatch: stageIndex < tournament.stages.length
              ? tournament.stages[stageIndex].gameFormat.maximumLegsPerMatch
              : null,
        )) {
          return 'Ausgeschieden';
        }
      }
      final groupComplete = group.matches
          .where((item) => item.hasPlayers)
          .every((item) => item.isResolved);
      if (groupComplete && status == QualificationPlaceStatus.eliminated) {
        return 'Scheidet nach aktuellem Stand aus';
      }
      return null;
    }
    if (stage is KnockoutTournamentRunStage && stage.matches.contains(match)) {
      final playerKey = PlayerWithdrawalService.key(player);
      final losses = stage.matches
          .where(
            (item) =>
                item.hasResult &&
                item.loser != null &&
                PlayerWithdrawalService.key(item.loser!) == playerKey,
          )
          .length;
      if (losses >= stage.eliminationLossLimit) return 'Ausgeschieden';
      return null;
    }
  }
  return null;
}

class _RecentPerformanceBadge extends StatelessWidget {
  const _RecentPerformanceBadge({required this.performance});

  final BestPerformance performance;

  @override
  Widget build(BuildContext context) {
    final label = switch (performance.type) {
      BestPerformanceType.bigFish170 => '170',
      BestPerformanceType.score171Plus ||
      BestPerformanceType.score170 => '171+',
      BestPerformanceType.score180 => '180er',
      BestPerformanceType.highFinish =>
        'HF ${performance.value?.toString() ?? ''}',
      BestPerformanceType.bullseyeFinish => 'Bull',
      BestPerformanceType.shortLeg =>
        'SL ${performance.value?.toString() ?? ''}',
    };
    final detail = [
      performance.playerName,
      performance.label,
      if (performance.value != null) '${performance.value}',
      if (performance.details != null) performance.details!,
    ].where((part) => part.isNotEmpty).join(' · ');
    final palette = TournamentDisplayPalette.forColorScheme(
      Theme.of(context).colorScheme,
    );
    return Tooltip(
      message: detail,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.cardEmphasis,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: palette.border),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Text(
            label.trim(),
            style: const TextStyle(
              color: Color(0xFF70E0BA),
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

Widget _eloRatingText(
  int? delta,
  int? before,
  int? after,
  TextAlign align, {
  bool hypothetical = false,
}) {
  final color = delta == null || delta == 0
      ? const Color(0xFFB0BEC5)
      : delta > 0
      ? const Color(0xFF4ED9A4)
      : const Color(0xFFFF7777);
  final change = delta == null
      ? ''
      : delta > 0
      ? '+$delta'
      : '$delta';
  final rating = before != null && after != null ? ' ($before → $after)' : '';
  final suffix = hypothetical ? ' (hypothetisch)' : '';
  return Tooltip(
    message: hypothetical
        ? 'Hypothetische Projektion unter der Teilnahme-Schwelle.'
        : '',
    child: Text(
      '$change Elo$rating$suffix',
      key: ValueKey(
        hypothetical ? 'recent-elo-hypothetical-$align' : 'recent-elo-$align',
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: align,
      style: TextStyle(
        color: color,
        fontSize: 11,
        decoration: hypothetical ? TextDecoration.lineThrough : null,
      ),
    ),
  );
}
