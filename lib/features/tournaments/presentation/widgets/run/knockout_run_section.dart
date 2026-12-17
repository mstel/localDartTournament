import 'dart:async';

import '../../../../../shared/widgets/sport_settings_section.dart';
import '../../../domain/knockout_round_names.dart';
import '../../../domain/engines/kratzer_fairness_audit.dart';
import 'round_match_list.dart';
import 'kratzer_fairness_summary.dart';
import 'package:flutter/material.dart';

import '../../../domain/tournament_models.dart';
import 'stage_surface.dart';

typedef KnockoutBracketBuilder =
    Widget Function(
      KnockoutTournamentRunStage stage,
      int qualifyingRank,
      FutureOr<void> Function(GroupMatch match) onEditResult,
      bool canEditResults,
      bool isEditMode,
      void Function(int fromSlotIndex, int toSlotIndex) onSwapSlot,
    );

class KnockoutRunSection extends StatelessWidget {
  const KnockoutRunSection({
    super.key,
    required this.stage,
    required this.qualifyingRank,
    required this.onEditResult,
    required this.canEditResults,
    required this.isEditMode,
    required this.canEditBracket,
    required this.onEditModeChanged,
    required this.onSwapSlot,
    required this.bracketBuilder,
  });

  final KnockoutTournamentRunStage stage;
  final int qualifyingRank;
  final FutureOr<void> Function(GroupMatch match) onEditResult;
  final bool canEditResults;
  final bool isEditMode;
  final bool canEditBracket;
  final ValueChanged<bool> onEditModeChanged;
  final void Function(int fromSlotIndex, int toSlotIndex) onSwapSlot;
  final KnockoutBracketBuilder bracketBuilder;

  Widget _editControls(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          onPressed: canEditBracket
              ? () => onEditModeChanged(!isEditMode)
              : null,
          icon: Icon(isEditMode ? Icons.check_circle_outline : Icons.open_with),
          label: Text(
            isEditMode ? 'Bearbeitung beenden' : 'Positionen bearbeiten',
          ),
        ),
      ),
      if (!canEditBracket) ...[
        const SizedBox(height: 8),
        Text(
          canEditResults
              ? 'Positionen können nur geändert werden, solange in dieser KO-Phase noch kein Ergebnis eingetragen ist.'
              : 'Positionen können nur in der aktuellen Phase bearbeitet werden.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ] else if (isEditMode) ...[
        const SizedBox(height: 8),
        Text(
          'Ziehe Teilnehmer in Runde 1 auf einen anderen Platz oder ein Freilos.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            constraints.maxWidth < 840 ||
            MediaQuery.textScalerOf(context).scale(16) > 24;
        if (stage.isKratzer) {
          final kratzerMatches = stage.rounds.expand((round) => round).toList();
          final fairnessParticipants = stage.participants.isNotEmpty
              ? stage.participants
              : kratzerMatches
                    .expand((match) => match.scratchEligiblePlayers)
                    .toSet()
                    .toList();
          final fairness = const KratzerFairnessAudit().evaluate(
            participants: fairnessParticipants,
            matches: kratzerMatches,
          );
          final activePlayers = stage.participants
              .where((player) => stage.livesRemainingFor(player) > 0)
              .toList();
          return StageSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  stage.name,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  '3–6 Teilnehmer pro Board spielen gleichzeitig. Es gibt keinen Sieger: pro Partie wird genau ein Kratzer eingetragen.',
                ),
                if (fairness.completedMatches > 0) ...[
                  const SizedBox(height: 8),
                  KratzerFairnessSummary(report: fairness),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final player in stage.participants)
                      Builder(
                        builder: (context) {
                          final lives = stage.livesRemainingFor(player);
                          return Chip(
                            avatar: Icon(
                              lives == 0
                                  ? Icons.person_off_outlined
                                  : Icons.favorite_outline,
                              size: 18,
                            ),
                            label: Text('${player.name} · $lives Leben'),
                          );
                        },
                      ),
                  ],
                ),
                if (activePlayers.length <= 1 && activePlayers.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Letzte Person im Turnier: ${activePlayers.single.name}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                if (stage.rounds.isEmpty || stage.rounds.first.isEmpty)
                  const Text(
                    'Für Kratzer werden mindestens drei Teilnehmende und ein freies Board benötigt.',
                  )
                else
                  RoundMatchList(
                    key: ValueKey(stage),
                    rounds: stage.rounds,
                    labels: [
                      for (var index = 0; index < stage.rounds.length; index++)
                        'Runde ${index + 1}',
                    ],
                    onEditResult: onEditResult,
                    canEditResults: canEditResults,
                  ),
              ],
            ),
          );
        }
        return StageSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                stage.name,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                stage.eliminationLossLimit == 1
                    ? (compact ? 'Partien' : 'Turnierbaum')
                    : 'Eliminationsplan - Aus nach ${stage.eliminationLossLimit} Niederlagen',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (stage.eliminationLossLimit > 1)
                Text(
                  stage.finalEndsTournament
                      ? 'Das große Finale entscheidet unabhängig von übrigen Leben.'
                      : 'Kratzer-Modus · ${stage.eliminationLossLimit} Leben · Auch im Finale zählen die verbleibenden Leben.',
                ),
              const SizedBox(height: 12),
              if (compact && stage.rounds.isNotEmpty) ...[
                RoundMatchList(
                  key: ValueKey(stage),
                  rounds: [
                    ...stage.rounds,
                    if (stage.placementMatches.isNotEmpty)
                      stage.placementMatches,
                  ],
                  labels: [
                    for (var i = 0; i < stage.rounds.length; i++)
                      stage.eliminationLossLimit == 1
                          ? knockoutRoundName(i, stage.rounds.length)
                          : 'Runde ${i + 1}',
                    if (stage.placementMatches.isNotEmpty) 'Platzierung',
                  ],
                  onEditResult: (match) => onEditResult(match),
                  canEditResults: canEditResults,
                ),
                SportSettingsSection(
                  title: 'Turnierbaum & Setzung',
                  summary: 'Gesamter Verlauf und Positionen',
                  icon: Icons.account_tree_outlined,
                  children: [
                    _editControls(context),
                    if (stage.rounds.isEmpty)
                      const Text('Keine Paarungen in dieser Phase.')
                    else
                      bracketBuilder(
                        stage,
                        qualifyingRank,
                        onEditResult,
                        canEditResults,
                        isEditMode && canEditBracket,
                        onSwapSlot,
                      ),
                  ],
                ),
              ] else ...[
                _editControls(context),
                if (stage.rounds.isEmpty)
                  const Text('Keine Paarungen in dieser Phase.')
                else
                  bracketBuilder(
                    stage,
                    qualifyingRank,
                    onEditResult,
                    canEditResults,
                    isEditMode && canEditBracket,
                    onSwapSlot,
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}
