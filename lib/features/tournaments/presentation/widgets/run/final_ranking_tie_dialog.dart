import 'package:flutter/material.dart';

import '../../../application/final_ranking_tie_service.dart';
import '../../../domain/tournament_models.dart';

enum FinalTieResolutionOutcome { proceedToFinish, scheduledDecider, cancelled }

class FinalRankingTieDialog {
  static Future<FinalTieResolutionOutcome> resolveBeforeFinish({
    required BuildContext context,
    required CreatedTournament tournament,
    required int stageIndex,
    required KnockoutTournamentRunStage stage,
  }) async {
    final ties = FinalRankingTieService.unresolvedTies(
      tournament,
      stageIndex,
      stage,
    );
    if (ties.isEmpty) return FinalTieResolutionOutcome.proceedToFinish;

    final precedingGroup = FinalRankingTieService.precedingGroupStage(
      tournament,
      stageIndex,
    );

    for (final tie in ties) {
      if (!context.mounted) return FinalTieResolutionOutcome.cancelled;
      final action = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Offener Gleichstand vor Turnierabschluss'),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Zwischen folgenden Teilnehmern besteht aktuell ein '
                    'Gleichstand in der Endplatzierung:',
                    style: Theme.of(dialogContext).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tie.map((p) => p.name).join(' · '),
                    style: Theme.of(dialogContext).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Wie soll dieser Gleichstand vor dem Abschließen des '
                    'Turniers aufgelöst werden?',
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop('cancel'),
              child: const Text('Abbrechen'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop('keep'),
              child: const Text('Gleichstand belassen'),
            ),
            if (precedingGroup != null)
              OutlinedButton.icon(
                onPressed: () => Navigator.of(dialogContext).pop('group'),
                icon: const Icon(Icons.table_chart_outlined),
                label: const Text('Vorherige Gruppenphase'),
              ),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(dialogContext).pop('decider'),
              icon: const Icon(Icons.sports),
              label: const Text('Stechen ansetzen'),
            ),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(dialogContext).pop('manual'),
              icon: const Icon(Icons.reorder),
              label: const Text('Manuell ordnen'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.of(dialogContext).pop('random'),
              icon: const Icon(Icons.shuffle),
              label: const Text('Auslosen'),
            ),
          ],
        ),
      );

      if (action == null || action == 'cancel' || !context.mounted) {
        return FinalTieResolutionOutcome.cancelled;
      }
      if (action == 'keep') continue;
      if (action == 'decider') {
        FinalRankingTieService.scheduleDecider(
          tournament: tournament,
          stage: stage,
          participants: tie,
        );
        return FinalTieResolutionOutcome.scheduledDecider;
      }
      if (action == 'random') {
        final seed = FinalRankingTieService.nextRandomSeed();
        final ordered = FinalRankingTieService.randomOrder(tie, seed);
        FinalRankingTieService.recordDecision(
          tournament: tournament,
          stageIndex: stageIndex,
          stage: stage,
          participants: tie,
          orderedIds: ordered,
          reason: 'Auslosung der Endplatzierung vor Turnierabschluss',
          seed: seed,
        );
        continue;
      }
      if (action == 'manual') {
        final ordered = await _chooseManualOrder(context, tie);
        if (ordered == null) return FinalTieResolutionOutcome.cancelled;
        FinalRankingTieService.recordDecision(
          tournament: tournament,
          stageIndex: stageIndex,
          stage: stage,
          participants: tie,
          orderedIds: ordered,
          reason: 'Manuelle Endplatzierung vor Turnierabschluss',
        );
        continue;
      }
      if (action == 'group' && precedingGroup != null) {
        final criterion = await _chooseGroupCriterion(context, precedingGroup);
        if (criterion == null) return FinalTieResolutionOutcome.cancelled;
        final ordered = FinalRankingTieService.orderByPrecedingGroupStage(
          tournament: tournament,
          groupStage: precedingGroup,
          participants: tie,
          customTieBreakers: criterion.isEmpty ? null : [criterion],
        );
        FinalRankingTieService.recordDecision(
          tournament: tournament,
          stageIndex: stageIndex,
          stage: stage,
          participants: tie,
          orderedIds: ordered,
          reason: criterion.isEmpty
              ? 'Auflösung über vorherige Gruppenphase'
              : 'Auflösung über vorherige Gruppenphase ($criterion)',
        );
      }
    }

    return FinalTieResolutionOutcome.proceedToFinish;
  }

  static Future<String?> _chooseGroupCriterion(
    BuildContext context,
    GroupTournamentRunStage groupStage,
  ) {
    const options = <(String, String)>[
      ('', 'Aktive Tie-Breaker der Gruppenphase (Standard)'),
      ('match_points', 'Matchpunkte'),
      ('leg_difference', 'Legdifferenz'),
      ('legs_won', 'Gewonnene Legs'),
      ('direct_comparison', 'Direkter Vergleich'),
      ('buchholz', 'Buchholz'),
      ('median_buchholz', 'Median-Buchholz'),
      ('elo', 'Elo-Wertung'),
    ];
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Kriterium aus vorheriger Gruppenphase'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final option in options)
                  ListTile(
                    title: Text(option.$2),
                    onTap: () => Navigator.of(dialogContext).pop(option.$1),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Abbrechen'),
          ),
        ],
      ),
    );
  }

  static Future<List<String>?> _chooseManualOrder(
    BuildContext context,
    List<TournamentPlayer> participants,
  ) {
    final ordered = List<TournamentPlayer>.of(participants);
    return showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Endplatzierung manuell ordnen'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var index = 0; index < ordered.length; index++)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(child: Text('${index + 1}')),
                    title: Text(ordered[index].name),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Nach oben',
                          onPressed: index == 0
                              ? null
                              : () => setDialogState(() {
                                  final item = ordered.removeAt(index);
                                  ordered.insert(index - 1, item);
                                }),
                          icon: const Icon(Icons.arrow_upward),
                        ),
                        IconButton(
                          tooltip: 'Nach unten',
                          onPressed: index == ordered.length - 1
                              ? null
                              : () => setDialogState(() {
                                  final item = ordered.removeAt(index);
                                  ordered.insert(index + 1, item);
                                }),
                          icon: const Icon(Icons.arrow_downward),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(
                ordered.map((p) => p.tournamentIdentity).toList(),
              ),
              child: const Text('Übernehmen'),
            ),
          ],
        ),
      ),
    );
  }
}
