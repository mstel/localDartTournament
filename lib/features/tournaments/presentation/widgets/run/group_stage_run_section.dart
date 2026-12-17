import 'package:flutter/material.dart';

import '../../../application/order_of_play/order_of_play_controller.dart';
import '../../../application/tournament_flow_priority.dart';
import '../../../domain/tournament_flow_priority_settings.dart';
import '../../../domain/tournament_models.dart';
import 'best_of_comparison_table.dart';
import 'group_run_section.dart';
import 'mini_knockout_group_run_section.dart';
import 'stage_surface.dart';

typedef MiniKnockoutBracketBuilder =
    Widget Function(
      TournamentGroup group,
      int qualifyingRank,
      void Function(GroupMatch match) onEditResult,
      bool canEditResults,
    );

class GroupStageRunSection extends StatefulWidget {
  const GroupStageRunSection({
    super.key,
    required this.stage,
    required this.standingsFor,
    required this.onEditResult,
    required this.canEditResults,
    required this.miniKnockoutBracketBuilder,
    this.onEditPositions,
    this.tournament,
  });

  final GroupTournamentRunStage stage;
  final List<PlayerStanding> Function(
    TournamentGroup group,
    List<String> tieBreakers,
  )
  standingsFor;
  final void Function(GroupMatch match) onEditResult;
  final bool canEditResults;
  final MiniKnockoutBracketBuilder miniKnockoutBracketBuilder;
  final VoidCallback? onEditPositions;
  final CreatedTournament? tournament;

  @override
  State<GroupStageRunSection> createState() => _GroupStageRunSectionState();
}

class _GroupStageRunSectionState extends State<GroupStageRunSection> {
  int _selectedGroup = 0;
  GroupTournamentRunStage get stage => widget.stage;
  List<PlayerStanding> Function(TournamentGroup, List<String>)
  get standingsFor => widget.standingsFor;
  void Function(GroupMatch) get onEditResult => widget.onEditResult;
  bool get canEditResults => widget.canEditResults;
  MiniKnockoutBracketBuilder get miniKnockoutBracketBuilder =>
      widget.miniKnockoutBracketBuilder;
  VoidCallback? get onEditPositions => widget.onEditPositions;
  int? get _maxLegsPerMatch {
    final tournament = widget.tournament;
    if (tournament == null) return null;
    final stageIndex = tournament.runStages.indexOf(stage);
    if (stageIndex < 0 || stageIndex >= tournament.stages.length) return null;
    return tournament.stages[stageIndex].gameFormat.maximumLegsPerMatch;
  }

  @override
  Widget build(BuildContext context) {
    final standingsByGroup = {
      for (final group in stage.groups)
        if (['round_robin', 'swiss'].contains(group.playType))
          group: standingsFor(group, stage.tieBreakers),
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            constraints.maxWidth < 840 ||
            MediaQuery.textScalerOf(context).scale(16) > 24;
        final selected = _selectedGroup.clamp(
          0,
          stage.groups.isEmpty ? 0 : stage.groups.length - 1,
        );
        return StageSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!compact) ...[
                Text(
                  stage.name,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
              ],
              if (stage.groups.any((g) => g.playType == 'swiss'))
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Swiss: Die nächste Runde startet nach allen Ergebnissen der vorherigen Runde. '
                    'Tie-Breaker: ${stage.tieBreakers.isEmpty ? 'keine' : stage.tieBreakers.map(tieBreakerLabel).join(' → ')}. '
                    'Freilos: 3 Punkte, kein gespieltes Match.',
                  ),
                ),
              if (compact && stage.groups.length > 1) ...[
                DropdownButtonFormField<int>(
                  key: ValueKey('group-$selected'),
                  initialValue: selected,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Gruppe auswählen',
                  ),
                  items: [
                    for (var i = 0; i < stage.groups.length; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Text(stage.groups[i].name),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _selectedGroup = value);
                  },
                ),
                const SizedBox(height: 12),
              ],
              for (var index = 0; index < stage.groups.length; index++)
                if (!compact || index == selected)
                  if (_isEliminationGroupPlayType(stage.groups[index].playType))
                    MiniKnockoutGroupRunSection(
                      key: ValueKey(stage.groups[index]),
                      group: stage.groups[index],
                      onEditResult: onEditResult,
                      canEditResults: canEditResults,
                      bracket: miniKnockoutBracketBuilder(
                        stage.groups[index],
                        _requiredRankForMiniGroup(stage, index),
                        onEditResult,
                        canEditResults,
                      ),
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (stage.groups[index].playType == 'round_robin' &&
                            stage.groups[index].players.any(
                              (p) =>
                                  stage.groups[index].matches
                                      .where(
                                        (m) =>
                                            m.hasPlayers &&
                                            (m.homePlayer == p ||
                                                m.awayPlayer == p),
                                      )
                                      .length <
                                  stage.groups[index].players.length - 1,
                            ))
                          const Padding(
                            padding: EdgeInsets.only(bottom: 8),
                            child: Text(
                              'Begrenzte Gruppenphase · Es werden die geplanten Begegnungen gewertet.',
                            ),
                          ),
                        GroupRunSection(
                          key: ValueKey(stage.groups[index]),
                          group: stage.groups[index],
                          groupNumber: index + 1,
                          qualificationPlan: stage.qualificationPlan,
                          tieBreakers: stage.tieBreakers,
                          maxLegsPerMatch: _maxLegsPerMatch,
                          standings: standingsByGroup[stage.groups[index]]!,
                          orderedMatches: _orderedMatchesFor(
                            stage.groups[index],
                          ),
                          onEditResult: onEditResult,
                          canEditResults: canEditResults,
                        ),
                      ],
                    ),
              ExpansionTile(
                key: PageStorageKey('group-setup-${stage.name}'),
                title: const Text('Gruppen verwalten'),
                leading: const Icon(Icons.tune),
                childrenPadding: const EdgeInsets.only(bottom: 12),
                children: [
                  OutlinedButton(
                    onPressed: onEditPositions,
                    child: const Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Icon(Icons.open_with),
                        Text(
                          'Positionen bearbeiten',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                  const Text(
                    'Teilnehmer können vor der ersten Begegnung oder Ergebniseingabe getauscht werden.',
                  ),
                ],
              ),
              if (stage.qualificationPlan != null &&
                  stage.qualificationPlan!.extraCount > 0 &&
                  stage.groups.every(
                    (group) =>
                        ['round_robin', 'swiss'].contains(group.playType),
                  )) ...[
                const SizedBox(height: 4),
                BestOfComparisonTable(
                  stage: stage,
                  standingsByGroup: standingsByGroup,
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  List<GroupMatch> _orderedMatchesFor(TournamentGroup group) {
    final tournament = widget.tournament;
    final stageIndex = tournament?.runStages.indexOf(stage) ?? -1;
    if (tournament == null || stageIndex < 0) return group.matches;
    final priority = TournamentFlowPriority.forStage(
      stage,
      tournament: tournament,
      settings: TournamentFlowPrioritySettings(
        playerMatchDeficitThreshold:
            tournament.tournamentSettings.playerMatchDeficitThreshold,
        groupMatchDeficitThreshold:
            tournament.tournamentSettings.groupMatchDeficitThreshold,
        usePercentageForGroups:
            tournament.tournamentSettings.usePercentageForGroups,
        enabled: tournament.tournamentSettings.priorityHintsEnabled,
      ),
    );
    final orderedEntries = const OrderOfPlayController().orderedEntriesForStage(
      tournament,
      stageIndex,
      prioritizedMatches: priority.prioritizedMatches,
      deprioritizedMatches: priority.deprioritizedMatches,
    );
    final matches = group.matches.toSet();
    return [
      for (final entry in orderedEntries)
        if (matches.remove(entry.match)) entry.match,
      ...matches,
    ];
  }

  int _requiredRankForMiniGroup(GroupTournamentRunStage stage, int groupIndex) {
    final plan = stage.qualificationPlan;
    if (plan == null) {
      return 1;
    }

    final fixedForGroup = groupIndex < plan.fixedByGroup.length
        ? plan.fixedByGroup[groupIndex]
        : plan.fixedPerGroup;
    final groupNumber = groupIndex + 1;
    final extraRank = plan.extraGroups.contains(groupNumber)
        ? plan.extraRank
        : 0;
    final requiredRank = fixedForGroup > extraRank ? fixedForGroup : extraRank;
    return requiredRank < 1 ? 1 : requiredRank;
  }
}

bool _isEliminationGroupPlayType(String playType) {
  return playType == 'mini_knockout' ||
      playType == 'double_elimination' ||
      playType == 'triple_elimination';
}
