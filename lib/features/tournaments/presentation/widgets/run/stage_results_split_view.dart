import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../application/order_of_play/order_of_play_controller.dart';
import '../../../application/tournament_flow_priority.dart';
import '../../../domain/tournament_flow_priority_settings.dart';
import '../../../domain/knockout_round_names.dart';
import '../../../domain/tournament_models.dart';
import '../../../domain/tournament_activity_entry.dart';
import '../../../domain/engines/group_tie_breaker_engine.dart';
import '../../../domain/engines/general_tie_resolution_engine.dart';
import '../../../application/result_entry_performance_trace.dart';
import 'best_of_comparison_table.dart';
import 'brackets/knockout_seeding_mode_label.dart';
import 'knockout_run_section.dart';
import 'result_entry.dart';
import 'kratzer_life_indicator.dart';
import 'recent_match_result_card.dart';
import 'standings_table.dart';
import '../../../../league/presentation/league_overview.dart';

enum MatchCategoryFilter { open, finished, all, standings }

class StageResultsSplitView extends StatefulWidget {
  const StageResultsSplitView({
    super.key,
    required this.stage,
    required this.standingsFor,
    required this.onEditResult,
    this.onUndoLastMatch,
    required this.canEditResults,
    this.tournament,
    this.bracketBuilder,
    this.onEditBracketResult,
    this.onPreviewBracket,
    this.qualifyingRank = 1,
    this.isBracketEditMode = false,
    this.canEditBracket = false,
    this.onSwapSlot,
    this.onOpenMatch,
    this.onStartSimulationMatch,
    this.onResolveGeneralTie,
    this.onResolveCrossGroupTie,
    this.phaseActions,
    this.focusMatch,
    this.runningMatches = const {},
    this.initialFilter,
  });

  final TournamentRunStage stage;
  final List<PlayerStanding> Function(
    TournamentGroup group,
    List<String> tieBreakers,
  )
  standingsFor;
  final FutureOr<void> Function(GroupMatch match) onEditResult;
  final VoidCallback? onUndoLastMatch;
  final bool canEditResults;
  final CreatedTournament? tournament;
  final KnockoutBracketBuilder? bracketBuilder;
  final FutureOr<void> Function(GroupMatch match, VoidCallback onUpdated)?
  onEditBracketResult;
  final VoidCallback? onPreviewBracket;
  final int qualifyingRank;
  final bool isBracketEditMode;
  final bool canEditBracket;
  final void Function(int fromSlotIndex, int toSlotIndex)? onSwapSlot;
  final ValueChanged<GroupMatch>? onOpenMatch;
  final FutureOr<void> Function(GroupMatch match)? onStartSimulationMatch;
  final Future<void> Function(
    TournamentGroup group,
    List<TournamentPlayer> participants,
  )?
  onResolveGeneralTie;
  final Future<void> Function(
    GroupTournamentRunStage stage,
    List<BestOfCandidate> candidates,
  )?
  onResolveCrossGroupTie;
  final Widget? phaseActions;
  final GroupMatch? focusMatch;
  final Set<GroupMatch> runningMatches;
  final MatchCategoryFilter? initialFilter;

  @override
  State<StageResultsSplitView> createState() => _StageResultsSplitViewState();
}

class _StageResultsSplitViewState extends State<StageResultsSplitView> {
  // Default is "Offene Begegnungen" (always visible on initial load, finished and all matches hidden by default)
  late MatchCategoryFilter _filter =
      widget.initialFilter ?? MatchCategoryFilter.open;
  TournamentPlayer? _filteredPlayer;
  final Map<GroupMatch, GlobalKey> _matchTileKeys = {};
  final Map<TournamentGroup, int> _visibleGroupMatchCounts = {};
  final Map<int, int> _visibleKnockoutMatchCounts = {};
  static const _initialVisibleMatchCount = 8;
  static const _matchPageSize = 8;
  bool _focusScheduled = false;
  bool _showTeamComparison = false;
  String _standingsGroupFilter = '';
  final TextEditingController _standingsSearchController =
      TextEditingController();

  int? get _maxLegsPerMatch {
    final tournament = widget.tournament;
    if (tournament == null) return null;
    final stageIndex = tournament.runStages.indexOf(widget.stage);
    if (stageIndex < 0 || stageIndex >= tournament.stages.length) return null;
    return tournament.stages[stageIndex].gameFormat.maximumLegsPerMatch;
  }

  @override
  void dispose() {
    _standingsSearchController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant StageResultsSplitView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialFilter != widget.initialFilter) {
      _filter = widget.initialFilter ?? MatchCategoryFilter.open;
    }
    if (oldWidget.focusMatch != widget.focusMatch) {
      _filter = MatchCategoryFilter.finished;
      _focusScheduled = false;
    }
  }

  GlobalKey _keyForMatch(GroupMatch match) =>
      _matchTileKeys.putIfAbsent(match, GlobalKey.new);

  int _focusedMatchIndex(List<GroupMatch> matches) =>
      matches.indexWhere((match) => identical(match, widget.focusMatch));

  void _scheduleFocusScroll() {
    final match = widget.focusMatch;
    if (match == null || _focusScheduled) return;
    _focusScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _matchTileKeys[match]?.currentContext;
      if (context != null) {
        Scrollable.ensureVisible(
          context,
          duration: const Duration(milliseconds: 250),
          alignment: 0.2,
        );
      }
    });
  }

  void _selectPlayer(TournamentPlayer player) {
    setState(() {
      _filteredPlayer = player;
      if (_filter == MatchCategoryFilter.standings) {
        _filter = MatchCategoryFilter.open;
      }
    });
  }

  Future<void> _editResult(GroupMatch match) async {
    if (_filteredPlayer != null) {
      setState(() => _filteredPlayer = null);
    }
    await widget.onEditResult(match);
  }

  bool _matchesPlayerFilter(GroupMatch match) {
    final player = _filteredPlayer;
    if (player == null) return true;
    final selectedIds = player.individuals
        .map((individual) => individual.profileId)
        .whereType<String>()
        .toSet();
    final selectedNames = player.individuals
        .map((individual) => individual.name.trim().toLowerCase())
        .toSet();
    bool includesSelectedPlayer(TournamentPlayer participant) =>
        participant.individuals.any(
          (individual) =>
              (individual.profileId != null &&
                  selectedIds.contains(individual.profileId)) ||
              selectedNames.contains(individual.name.trim().toLowerCase()),
        );

    if (match.isKratzer || (match.isDecider && match.players.isNotEmpty)) {
      return match.players.any(includesSelectedPlayer);
    }
    return (match.homePlayer != null &&
            includesSelectedPlayer(match.homePlayer!)) ||
        (match.awayPlayer != null && includesSelectedPlayer(match.awayPlayer!));
  }

  @override
  Widget build(BuildContext context) {
    return ResultEntryPerformanceTrace.measureSync('stage_results_build', () {
      _scheduleFocusScroll();
      final stage = widget.stage;

      if (stage is GroupTournamentRunStage) {
        return _buildGroupStageResults(context, stage);
      } else if (stage is KnockoutTournamentRunStage) {
        return _buildKnockoutStageResults(context, stage);
      }

      return const SizedBox.shrink();
    });
  }

  Widget _buildGroupStageResults(
    BuildContext context,
    GroupTournamentRunStage stage,
  ) {
    final standingsByGroup = {
      for (final group in stage.groups)
        if (['round_robin', 'swiss'].contains(group.playType))
          group: widget.standingsFor(group, stage.tieBreakers),
    };

    // Calculate match counts for filter segments
    int openCount = 0;
    int finishedCount = 0;
    int totalCount = 0;

    for (final group in stage.groups) {
      for (final match in group.matches) {
        if (!match.hasPlayers) continue;
        totalCount++;
        if (match.hasResult) {
          finishedCount++;
        } else {
          openCount++;
        }
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;
        final showStandingsTab =
            stage.groups.length >= 3 &&
            stage.groups.length % 3 == 0 &&
            constraints.maxWidth >= 1200;

        final standingsSection = _buildGroupStandingsColumn(
          context: context,
          stage: stage,
          standingsByGroup: standingsByGroup,
        );

        final matchesSection = _buildGroupMatchesColumn(
          context: context,
          stage: stage,
          openCount: openCount,
          finishedCount: finishedCount,
          totalCount: totalCount,
          standingsSection: standingsSection,
          showStandingsTab: showStandingsTab,
          standingsByGroup: standingsByGroup,
          orderedMatchesByGroup: _orderedMatchesByGroup(stage),
        );

        if (showStandingsTab) {
          return SingleChildScrollView(child: matchesSection);
        }

        if (isWide) {
          return SingleChildScrollView(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 2/3 column on the left for matches (unfolded, direct access)
                Expanded(flex: 2, child: matchesSection),
                const SizedBox(width: 16),
                // 1/3 column on the right for standings / tables
                Expanded(flex: 1, child: standingsSection),
              ],
            ),
          );
        }

        // On mobile / narrow screens, stack vertically
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              matchesSection,
              const SizedBox(height: 20),
              standingsSection,
            ],
          ),
        );
      },
    );
  }

  List<(int, List<TournamentPlayer>)> _generalTieClusters(
    GroupTournamentRunStage stage,
    TournamentGroup group,
    int groupNumber,
    List<PlayerStanding> standings,
  ) {
    if (group.matches.any((match) => match.hasPlayers && !match.isResolved)) {
      return const [];
    }

    final clusters = <(int, List<TournamentPlayer>)>[];
    var start = 0;
    while (start < standings.length) {
      var end = start + 1;
      while (end < standings.length &&
          const GroupTieBreakerEngine().compare(
                standings[start],
                standings[end],
                stage.tieBreakers,
                matches: group.matches,
                group: group,
                standings: standings,
              ) ==
              0) {
        end++;
      }
      if (end - start > 1) {
        final participants = standings
            .sublist(start, end)
            .map((standing) => standing.player)
            .toList();
        final alreadyResolved = participants.every(
          (player) => group.tieManualOrder.contains(player.tournamentIdentity),
        );
        final sameAdvancementStatus =
            stage.qualificationPlan == null ||
            Iterable<int>.generate(end - start - 1).every(
              (offset) =>
                  stage.qualificationPlan!.statusFor(
                    groupNumber,
                    start + offset + 1,
                  ) ==
                  stage.qualificationPlan!.statusFor(
                    groupNumber,
                    start + offset + 2,
                  ),
            );
        if (sameAdvancementStatus && !alreadyResolved) {
          clusters.add((start + 1, participants));
        }
      }
      start = end;
    }
    return clusters;
  }

  Map<TournamentGroup, List<GroupMatch>> _orderedMatchesByGroup(
    GroupTournamentRunStage stage,
  ) {
    final tournament = widget.tournament;
    final stageIndex = tournament?.runStages.indexOf(stage) ?? -1;
    if (tournament == null || stageIndex < 0) {
      return {for (final group in stage.groups) group: group.matches};
    }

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
    return {
      for (final group in stage.groups)
        group: [
          for (final entry in orderedEntries)
            if (group.matches.contains(entry.match)) entry.match,
          for (final match in group.matches)
            if (!orderedEntries.any((entry) => identical(entry.match, match)))
              match,
        ],
    };
  }

  Widget _buildGroupMatchesColumn({
    required BuildContext context,
    required GroupTournamentRunStage stage,
    required int openCount,
    required int finishedCount,
    required int totalCount,
    required Widget standingsSection,
    required bool showStandingsTab,
    required Map<TournamentGroup, List<PlayerStanding>> standingsByGroup,
    required Map<TournamentGroup, List<GroupMatch>> orderedMatchesByGroup,
  }) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.phaseActions != null) ...[
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: widget.phaseActions!,
          ),
          const SizedBox(height: 12),
        ],
        // Category Filter Segmented Button: "Offene Begegnungen" (default), "Bereits gespielt", "Alle Begegnungen"
        LayoutBuilder(
          builder: (context, constraints) {
            final selectedFilter =
                _filter == MatchCategoryFilter.standings && !showStandingsTab
                ? MatchCategoryFilter.open
                : _filter;
            if (constraints.maxWidth < 600) {
              return DropdownButtonFormField<MatchCategoryFilter>(
                key: ValueKey('match-category-filter-$selectedFilter'),
                initialValue: selectedFilter,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Begegnungen anzeigen',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem(
                    value: MatchCategoryFilter.open,
                    child: Text('Offene Begegnungen ($openCount)'),
                  ),
                  DropdownMenuItem(
                    value: MatchCategoryFilter.finished,
                    child: Text('Bereits gespielt ($finishedCount)'),
                  ),
                  DropdownMenuItem(
                    value: MatchCategoryFilter.all,
                    child: Text('Alle Begegnungen ($totalCount)'),
                  ),
                ],
                onChanged: (selected) {
                  if (selected != null) {
                    setState(() => _filter = selected);
                  }
                },
              );
            }
            return SizedBox(
              width: double.infinity,
              child: SegmentedButton<MatchCategoryFilter>(
                segments: [
                  ButtonSegment<MatchCategoryFilter>(
                    value: MatchCategoryFilter.open,
                    label: Text('Offene Begegnungen ($openCount)'),
                    icon: const Icon(Icons.play_circle_outline, size: 18),
                  ),
                  ButtonSegment<MatchCategoryFilter>(
                    value: MatchCategoryFilter.finished,
                    label: Text('Bereits gespielt ($finishedCount)'),
                    icon: const Icon(Icons.check_circle_outline, size: 18),
                  ),
                  ButtonSegment<MatchCategoryFilter>(
                    value: MatchCategoryFilter.all,
                    label: Text('Alle Begegnungen ($totalCount)'),
                    icon: const Icon(Icons.list_alt, size: 18),
                  ),
                  if (showStandingsTab)
                    const ButtonSegment<MatchCategoryFilter>(
                      value: MatchCategoryFilter.standings,
                      label: Text('Tabellen & Zwischenstände'),
                      icon: Icon(Icons.table_chart_outlined, size: 18),
                    ),
                ],
                selected: {selectedFilter},
                onSelectionChanged: (selected) {
                  if (selected.isNotEmpty) {
                    setState(() => _filter = selected.first);
                  }
                },
              ),
            );
          },
        ),
        const SizedBox(height: 12),

        if (stage.groups.any((g) => g.playType == 'swiss'))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Swiss: Nächste Runde erst nach allen Ergebnissen der vorherigen Runde.',
              style: theme.textTheme.bodySmall?.copyWith(
                fontStyle: FontStyle.italic,
              ),
            ),
          ),

        if (_filteredPlayer case final player?) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Chip(
                  avatar: const Icon(Icons.filter_alt_outlined, size: 18),
                  label: Text('Begegnungen von ${player.name}'),
                ),
                TextButton.icon(
                  onPressed: () => setState(() => _filteredPlayer = null),
                  icon: const Icon(Icons.clear),
                  label: const Text('Filter aufheben'),
                ),
              ],
            ),
          ),
        ],

        LayoutBuilder(
          builder: (context, constraints) {
            final columns = showStandingsTab
                ? 3
                : constraints.maxWidth >= 1200
                ? math.min(4, stage.groups.length)
                : constraints.maxWidth >= 900 && stage.groups.length > 1
                ? 2
                : 1;
            final groupWidth = columns == 1
                ? constraints.maxWidth
                : (constraints.maxWidth - 12 * (columns - 1)) / columns;

            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (var index = 0; index < stage.groups.length; index++)
                  SizedBox(
                    width: groupWidth,
                    child:
                        showStandingsTab &&
                            _filter == MatchCategoryFilter.standings &&
                            index == 2
                        ? standingsSection
                        : _buildGroupMatchList(
                            context: context,
                            group: stage.groups[index],
                            orderedMatches:
                                orderedMatchesByGroup[stage.groups[index]]!,
                            showGroupHeader: true,
                            compact: columns > 1,
                          ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        _buildRecentResultsSection(
          context,
          stage.groups
              .expand((group) => orderedMatchesByGroup[group]!)
              .toList(),
        ),
      ],
    );
  }

  Widget _buildRecentResultsSection(
    BuildContext context,
    List<GroupMatch> matches,
  ) {
    final tournament = widget.tournament;
    if (tournament == null) return const SizedBox.shrink();
    final events =
        <
          ({
            DateTime timestamp,
            GroupMatch? match,
            TournamentActivityEntry? activity,
          })
        >[];
    for (final match in matches) {
      if (!match.hasResult &&
          !(match.finishedAt != null &&
              (match.isAnnulled ||
                  match.matchOutcome == MatchOutcome.voided ||
                  match.matchOutcome == MatchOutcome.abandoned))) {
        continue;
      }
      events.add((
        timestamp: match.finishedAt ?? match.startedAt ?? tournament.createdAt,
        match: match,
        activity: null,
      ));
    }
    const activityTypes = {
      'result_annulled',
      'result_adjusted',
      'result_undone',
      'player_withdrawn',
      'player_reinstated',
      'best_performance_added',
      'tie_break_scheduled',
      'kratzer_scratch_adjusted',
      'kratzer_settings_changed',
      'kratzer_encounters_created',
    };
    for (final activity in tournament.activityLog) {
      if (activityTypes.contains(activity.type)) {
        events.add((
          timestamp: activity.timestamp,
          match: null,
          activity: activity,
        ));
      }
    }
    events.sort((left, right) => right.timestamp.compareTo(left.timestamp));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Live Ticker - Zuletzt beendete Matches & Neuigkeiten',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            if (widget.onUndoLastMatch != null &&
                events.any((event) => event.match != null))
              TextButton.icon(
                key: const ValueKey('recent-results-undo-last-match'),
                onPressed: widget.onUndoLastMatch,
                icon: const Icon(Icons.undo, size: 18),
                label: const Text('Letzte Partie rückgängig'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (events.isEmpty)
          const Text('Noch keine beendeten Partien vorhanden.')
        else
          for (final event in events.take(8))
            if (event.activity case final activity?)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: const Icon(Icons.info_outline),
                title: Text(activity.message),
                subtitle: Text(
                  '${activity.timestamp.hour.toString().padLeft(2, '0')}:'
                  '${activity.timestamp.minute.toString().padLeft(2, '0')}',
                ),
              )
            else if (event.match case final match?)
              RecentMatchResultLogEntry(
                tournament: tournament,
                match: match,
                eloChanges: const [],
                showBoardNumber: tournament.directorModeEnabled,
                onTap: widget.onOpenMatch == null
                    ? null
                    : () => widget.onOpenMatch!(match),
              ),
      ],
    );
  }

  Widget _buildGroupMatchList({
    required BuildContext context,
    required TournamentGroup group,
    required List<GroupMatch> orderedMatches,
    required bool showGroupHeader,
    required bool compact,
  }) {
    final theme = Theme.of(context);

    final filteredMatches = orderedMatches.where((m) {
      if (!m.hasPlayers) return false;
      if (!_matchesPlayerFilter(m)) return false;
      switch (_filter) {
        case MatchCategoryFilter.open:
          return !m.hasResult;
        case MatchCategoryFilter.finished:
          return m.hasResult;
        case MatchCategoryFilter.all:
          return true;
        case MatchCategoryFilter.standings:
          return !m.hasResult;
      }
    }).toList();
    final focusedIndex = _focusedMatchIndex(filteredMatches);
    final visibleCount = math
        .min(
          filteredMatches.length,
          math.max(
            _visibleGroupMatchCounts[group] ?? _initialVisibleMatchCount,
            focusedIndex + 1,
          ),
        )
        .toInt();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showGroupHeader) ...[
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  group.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${filteredMatches.length} Partien',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onPrimaryContainer,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (filteredMatches.isEmpty)
          Card(
            elevation: 0,
            color: theme.colorScheme.surfaceContainerLowest,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: Text(
                  _filteredPlayer != null
                      ? 'Keine Begegnungen von ${_filteredPlayer!.name} in dieser Ansicht.'
                      : _filter == MatchCategoryFilter.open
                      ? 'Alle Begegnungen in ${group.name} sind abgeschlossen.'
                      : _filter == MatchCategoryFilter.finished
                      ? 'Noch keine gespielten Partien in ${group.name}.'
                      : 'Keine Begegnungen vorhanden.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 560 ? 2 : 1;
              final width =
                  (constraints.maxWidth - (columns - 1) * 8) / columns;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final match in filteredMatches.take(visibleCount))
                        SizedBox(
                          width: width,
                          child: MatchResultTile(
                            key: _keyForMatch(match),
                            match: match,
                            tournament: widget.tournament,
                            onEditResult: _editResult,
                            canEditResult: widget.canEditResults,
                            leadingLabel: match.isDecider ? match.label : null,
                            showRoundLabel: match.isDecider,
                            compact: compact,
                            onPlayerTap: _selectPlayer,
                            isRunning: widget.runningMatches.contains(match),
                            isFocused: identical(widget.focusMatch, match),
                            onStartSimulation:
                                widget.onStartSimulationMatch == null
                                ? null
                                : () => widget.onStartSimulationMatch!(match),
                          ),
                        ),
                    ],
                  ),
                  if (visibleCount < filteredMatches.length)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: () => setState(() {
                          _visibleGroupMatchCounts[group] = math.min(
                            filteredMatches.length,
                            visibleCount + _matchPageSize,
                          );
                        }),
                        icon: const Icon(Icons.expand_more),
                        label: Text(
                          visibleCount + _matchPageSize >=
                                  filteredMatches.length
                              ? 'Alle ${filteredMatches.length} Begegnungen anzeigen'
                              : 'Weitere $_matchPageSize Begegnungen anzeigen ($visibleCount von ${filteredMatches.length})',
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }

  Widget _buildGroupStandingsColumn({
    required BuildContext context,
    required GroupTournamentRunStage stage,
    required Map<TournamentGroup, List<PlayerStanding>> standingsByGroup,
  }) {
    final theme = Theme.of(context);
    final visibleGroups = stage.groups
        .where(
          (group) =>
              standingsByGroup.containsKey(group) &&
              (_standingsGroupFilter.isEmpty ||
                  group.name == _standingsGroupFilter),
        )
        .toList();
    final query = _standingsSearchController.text.trim().toLowerCase();
    final hasStandingsFilter =
        _standingsGroupFilter.isNotEmpty || query.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final filterWidth = constraints.maxWidth >= 600
                  ? null
                  : constraints.maxWidth;
              final compact = constraints.maxWidth < 900;
              return Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  Row(
                    mainAxisSize: compact ? MainAxisSize.max : MainAxisSize.min,
                    children: [
                      const Icon(Icons.table_chart_outlined, size: 20),
                      const SizedBox(width: 8),
                      if (compact)
                        Expanded(
                          child: Text(
                            'Tabellen & Zwischenstände',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        )
                      else
                        Text(
                          'Tabellen & Zwischenstände',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                    ],
                  ),
                  if (standingsByGroup.length > 1)
                    SizedBox(
                      width: filterWidth ?? 180,
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('standings-group-$_standingsGroupFilter'),
                        initialValue: _standingsGroupFilter,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Gruppe',
                          border: OutlineInputBorder(),
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: '',
                            child: Text('Alle Gruppen'),
                          ),
                          for (final group in stage.groups)
                            if (standingsByGroup.containsKey(group))
                              DropdownMenuItem(
                                value: group.name,
                                child: Text(group.name),
                              ),
                        ],
                        onChanged: (value) =>
                            setState(() => _standingsGroupFilter = value ?? ''),
                      ),
                    ),
                  SizedBox(
                    width: filterWidth ?? 220,
                    child: TextField(
                      key: const ValueKey('standings-player-filter'),
                      controller: _standingsSearchController,
                      decoration: InputDecoration(
                        labelText: 'Teilnehmer filtern',
                        border: const OutlineInputBorder(),
                        isDense: true,
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Filter aufheben',
                                onPressed: () {
                                  _standingsSearchController.clear();
                                  setState(() {});
                                },
                                icon: const Icon(Icons.clear),
                              ),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  if (hasStandingsFilter)
                    TextButton.icon(
                      onPressed: () {
                        _standingsSearchController.clear();
                        setState(() => _standingsGroupFilter = '');
                      },
                      icon: const Icon(Icons.filter_alt_off_outlined),
                      label: const Text('Filter aufheben'),
                    ),
                ],
              );
            },
          ),
        ),
        if (widget.tournament?.leagueMatch case final league?) ...[
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: false,
                label: Text('Tabellen & Zwischenstände'),
              ),
              ButtonSegment(value: true, label: Text('Mannschaftsvergleich')),
            ],
            selected: {_showTeamComparison},
            onSelectionChanged: (selected) =>
                setState(() => _showTeamComparison = selected.single),
          ),
          const SizedBox(height: 10),
          if (_showTeamComparison) LeagueOverview(league: league),
        ],
        for (var index = 0; index < stage.groups.length; index++)
          if ((_showTeamComparison && widget.tournament?.leagueMatch == null) ||
              !_showTeamComparison &&
                  visibleGroups.contains(stage.groups[index]))
            Card(
              clipBehavior: Clip.antiAlias,
              margin: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    color: theme.colorScheme.surfaceContainerHigh,
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          stage.groups[index].name,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          groupMatchProgressLabel(stage.groups[index]),
                          style: theme.textTheme.bodySmall,
                        ),
                        Text(
                          groupAdvancementLabel(
                            stage.qualificationPlan,
                            index + 1,
                          ),
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (!_showTeamComparison &&
                      query.isEmpty &&
                      widget.canEditResults &&
                      widget.onResolveGeneralTie != null &&
                      standingsByGroup.containsKey(stage.groups[index]))
                    Builder(
                      builder: (context) {
                        final clusters = _generalTieClusters(
                          stage,
                          stage.groups[index],
                          index + 1,
                          standingsByGroup[stage.groups[index]]!,
                        );
                        final stageIndex =
                            widget.tournament?.runStages.indexOf(stage) ?? -1;
                        final mode =
                            stageIndex >= 0 &&
                                stageIndex < widget.tournament!.stages.length
                            ? widget
                                  .tournament!
                                  .stages[stageIndex]
                                  .generalTieResolutionMode
                            : 'random';
                        if (clusters.isEmpty) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final cluster in clusters)
                                OutlinedButton.icon(
                                  key: ValueKey(
                                    'general-tie-${index + 1}-${cluster.$1}',
                                  ),
                                  onPressed: () => widget.onResolveGeneralTie!(
                                    stage.groups[index],
                                    cluster.$2,
                                  ),
                                  icon: Icon(switch (mode) {
                                    'manual' => Icons.reorder,
                                    'direct_decider' => Icons.sports,
                                    _ => Icons.shuffle,
                                  }),
                                  label: Text(switch (mode) {
                                    'manual' =>
                                      'Gleichstand auf Platz ${cluster.$1} ordnen',
                                    'direct_decider' =>
                                      'Stechen um Platz ${cluster.$1} ansetzen',
                                    _ =>
                                      'Gleichstand auf Platz ${cluster.$1} auslosen',
                                  }),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  if (query.isNotEmpty &&
                      standingsByGroup[stage.groups[index]]!.where((standing) {
                        final player = standing.player;
                        return player.name.toLowerCase().contains(query) ||
                            player.individuals.any(
                              (person) =>
                                  person.name.toLowerCase().contains(query),
                            );
                      }).isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('Keine passenden Teilnehmer gefunden.'),
                    )
                  else
                    StandingsTable(
                      standings: query.isEmpty
                          ? standingsByGroup[stage.groups[index]]!
                          : standingsByGroup[stage.groups[index]]!.where((
                              standing,
                            ) {
                              final player = standing.player;
                              return player.name.toLowerCase().contains(
                                    query,
                                  ) ||
                                  player.individuals.any(
                                    (person) => person.name
                                        .toLowerCase()
                                        .contains(query),
                                  );
                            }).toList(),
                      group: stage.groups[index],
                      groupNumber: index + 1,
                      qualificationPlan: stage.qualificationPlan,
                      tieBreakers: stage.tieBreakers,
                      maxLegsPerMatch: _maxLegsPerMatch,
                      showDraws: _showDrawsForStage(),
                      onPlayerTap: _selectPlayer,
                    ),
                ],
              ),
            ),
        if (!_showTeamComparison &&
            stage.qualificationPlan != null &&
            stage.qualificationPlan!.extraCount > 0 &&
            stage.groups.every(
              (group) => ['round_robin', 'swiss'].contains(group.playType),
            ))
          BestOfComparisonTable(
            stage: stage,
            standingsByGroup: standingsByGroup,
            savedCrossGroupTieOrder: _savedCrossGroupTieOrderFor(stage),
            generalTieResolutionMode: _generalTieResolutionModeFor(stage),
            onResolveGeneralTie: widget.onResolveCrossGroupTie,
          ),
      ],
    );
  }

  String _generalTieResolutionModeFor(GroupTournamentRunStage stage) {
    final tournament = widget.tournament;
    final stageIndex = tournament?.runStages.indexOf(stage) ?? -1;
    if (tournament == null ||
        stageIndex < 0 ||
        stageIndex >= tournament.stages.length) {
      return 'random';
    }

    return tournament.stages[stageIndex].generalTieResolutionMode;
  }

  List<String> _savedCrossGroupTieOrderFor(GroupTournamentRunStage stage) {
    final tournament = widget.tournament;
    final stageIndex = tournament?.runStages.indexOf(stage) ?? -1;
    if (tournament == null ||
        stageIndex < 0 ||
        stageIndex >= tournament.runStages.length) {
      return const [];
    }
    return const GeneralTieResolutionEngine().crossGroupOrder(
      decisionLog: tournament.qualificationDecisionLog,
      stageIndex: stageIndex,
      stage: stage,
    );
  }

  bool _showDrawsForStage() {
    final tournament = widget.tournament;
    if (tournament == null) return true;
    final index = tournament.runStages.indexOf(widget.stage);
    return index < 0 ||
        index >= tournament.stages.length ||
        tournament.stages[index].gameFormat.allowsDraws;
  }

  String? get _drawMethodLabel =>
      knockoutSeedingModeLabelForStage(widget.tournament, widget.stage);

  Widget _buildKnockoutStageResults(
    BuildContext context,
    KnockoutTournamentRunStage stage,
  ) {
    // Gather all KO matches
    final allRounds = stage.rounds;
    final allMatches = [
      for (final round in allRounds) ...round,
      ...stage.placementMatches,
    ];

    int openCount = 0;
    int finishedCount = 0;
    int totalCount = 0;

    for (final match in allMatches) {
      if (!match.hasPlayers) continue;
      totalCount++;
      if (match.hasResult) {
        finishedCount++;
      } else {
        openCount++;
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;

        final matchesSection = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.phaseActions != null) ...[
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: widget.phaseActions!,
              ),
              const SizedBox(height: 12),
            ],
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<MatchCategoryFilter>(
                segments: [
                  ButtonSegment<MatchCategoryFilter>(
                    value: MatchCategoryFilter.open,
                    label: Text('Offene Begegnungen ($openCount)'),
                    icon: const Icon(Icons.play_circle_outline, size: 18),
                  ),
                  ButtonSegment<MatchCategoryFilter>(
                    value: MatchCategoryFilter.finished,
                    label: Text('Bereits gespielt ($finishedCount)'),
                    icon: const Icon(Icons.check_circle_outline, size: 18),
                  ),
                  ButtonSegment<MatchCategoryFilter>(
                    value: MatchCategoryFilter.all,
                    label: Text('Alle Begegnungen ($totalCount)'),
                    icon: const Icon(Icons.list_alt, size: 18),
                  ),
                ],
                selected: {_filter},
                onSelectionChanged: (selected) {
                  if (selected.isNotEmpty) {
                    setState(() => _filter = selected.first);
                  }
                },
              ),
            ),
            const SizedBox(height: 12),
            _buildKnockoutMatchList(stage),
            const SizedBox(height: 20),
            _buildRecentResultsSection(context, allMatches),
          ],
        );

        final bracketCard = stage.isKratzer
            ? _buildKratzerLifePanel(context, stage)
            : widget.bracketBuilder != null
            ? Card(
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(Icons.account_tree_outlined, size: 28),
                      const SizedBox(height: 8),
                      Text(
                        'Turnierbaum',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed:
                            widget.onPreviewBracket ??
                            () => _openFullBracketPreview(context, stage),
                        icon: const Icon(Icons.open_in_full),
                        label: const Text('KO Baum öffnen'),
                      ),
                      if (_drawMethodLabel case final label?) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Auslosungsmethode: $label',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ],
                    ],
                  ),
                ),
              )
            : const SizedBox.shrink();

        final rightColumn = stage.isKratzer
            ? bracketCard
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  bracketCard,
                  const SizedBox(height: 16),
                  _buildKnockoutStandingsCard(context, stage),
                ],
              );

        if (isWide) {
          return SingleChildScrollView(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: matchesSection),
                const SizedBox(width: 16),
                Expanded(flex: 1, child: rightColumn),
              ],
            ),
          );
        }

        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              matchesSection,
              const SizedBox(height: 20),
              rightColumn,
            ],
          ),
        );
      },
    );
  }

  Widget _buildKnockoutStandingsCard(
    BuildContext context,
    KnockoutTournamentRunStage stage,
  ) {
    final rows = _computeKnockoutStandings(stage);
    final theme = Theme.of(context);
    return Card(
      key: const ValueKey('knockout-standings-card'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.table_chart_outlined, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Tabellen & Zwischenstände',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (rows.isEmpty)
              const Text('Noch keine Teilnehmer im KO-Baum.')
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columnSpacing: 12,
                  horizontalMargin: 4,
                  headingRowHeight: 34,
                  dataRowMinHeight: 34,
                  dataRowMaxHeight: 40,
                  columns: const [
                    DataColumn(label: Text('#')),
                    DataColumn(label: Text('Teilnehmer')),
                    DataColumn(label: Text('Status')),
                    DataColumn(label: Text('S'), numeric: true),
                    DataColumn(label: Text('Legs'), numeric: true),
                  ],
                  rows: [
                    for (final row in rows)
                      DataRow(
                        cells: [
                          DataCell(Text(row.rankLabel)),
                          DataCell(
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 150),
                              child: Text(
                                row.player.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          DataCell(Text(row.statusLabel)),
                          DataCell(Text('${row.wins}')),
                          DataCell(Text('${row.legsFor}:${row.legsAgainst}')),
                        ],
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<_KoStandingRow> _computeKnockoutStandings(
    KnockoutTournamentRunStage stage,
  ) {
    final participantsById = <String, TournamentPlayer>{};
    for (final match in [
      for (final round in stage.rounds) ...round,
      ...stage.placementMatches,
    ]) {
      if (match.homePlayer != null) {
        participantsById[match.homePlayer!.tournamentIdentity] =
            match.homePlayer!;
      }
      if (match.awayPlayer != null) {
        participantsById[match.awayPlayer!.tournamentIdentity] =
            match.awayPlayer!;
      }
    }
    if (participantsById.isEmpty) return const [];

    final fixedPlace = <String, int>{};
    if (stage.rounds.isNotEmpty && stage.rounds.last.length == 1) {
      final finalMatch = stage.rounds.last.single;
      if (finalMatch.hasResult && finalMatch.winner != null) {
        fixedPlace[finalMatch.winner!.tournamentIdentity] = 1;
        if (finalMatch.loser != null) {
          fixedPlace[finalMatch.loser!.tournamentIdentity] = 2;
        }
      }
    }
    for (final placement in stage.placementMatches) {
      final rank = placement.placementRank;
      if (rank == null || !placement.hasResult || placement.winner == null) {
        continue;
      }
      fixedPlace.putIfAbsent(placement.winner!.tournamentIdentity, () => rank);
      if (placement.loser != null) {
        fixedPlace.putIfAbsent(
          placement.loser!.tournamentIdentity,
          () => rank + 1,
        );
      }
    }

    // Vorrunden-Wertung aus vorheriger Gruppen-/Swiss-Phase für Gleichstände.
    final priorGroupOrder = <String, int>{};
    final tournament = widget.tournament;
    if (tournament != null) {
      final currentIndex = tournament.runStages.indexOf(stage);
      final searchLimit = currentIndex >= 0
          ? currentIndex
          : tournament.runStages.length;
      for (var s = searchLimit - 1; s >= 0; s--) {
        final prev = tournament.runStages[s];
        if (prev is! GroupTournamentRunStage) continue;
        final combined = <({int place, PlayerStanding standing})>[];
        for (final group in prev.groups) {
          final table = widget.standingsFor(group, prev.tieBreakers);
          for (var i = 0; i < table.length; i++) {
            combined.add((place: i, standing: table[i]));
          }
        }
        combined.sort((a, b) {
          final p = a.place.compareTo(b.place);
          if (p != 0) return p;
          final pts = b.standing.points.compareTo(a.standing.points);
          if (pts != 0) return pts;
          final diff = b.standing.legDifference.compareTo(
            a.standing.legDifference,
          );
          if (diff != 0) return diff;
          return b.standing.legsFor.compareTo(a.standing.legsFor);
        });
        for (var i = 0; i < combined.length; i++) {
          priorGroupOrder.putIfAbsent(
            combined[i].standing.player.tournamentIdentity,
            () => i,
          );
        }
        break;
      }
    }

    final wins = <String, int>{};
    final losses = <String, int>{};
    final legsFor = <String, int>{};
    final legsAgainst = <String, int>{};
    final highestRound = <String, int>{};
    for (var r = 0; r < stage.rounds.length; r++) {
      for (final match in stage.rounds[r]) {
        for (final p in [match.homePlayer, match.awayPlayer]) {
          if (p != null) {
            final id = p.tournamentIdentity;
            highestRound[id] = math.max(highestRound[id] ?? 0, r);
          }
        }
        if (!match.hasResult) continue;
        final hId = match.homePlayer?.tournamentIdentity;
        final aId = match.awayPlayer?.tournamentIdentity;
        final hLegs = match.homeLegs ?? 0;
        final aLegs = match.awayLegs ?? 0;
        if (hId != null) {
          legsFor[hId] = (legsFor[hId] ?? 0) + hLegs;
          legsAgainst[hId] = (legsAgainst[hId] ?? 0) + aLegs;
        }
        if (aId != null) {
          legsFor[aId] = (legsFor[aId] ?? 0) + aLegs;
          legsAgainst[aId] = (legsAgainst[aId] ?? 0) + hLegs;
        }
        final winnerId = match.winner?.tournamentIdentity;
        final loserId = match.loser?.tournamentIdentity;
        if (winnerId != null) wins[winnerId] = (wins[winnerId] ?? 0) + 1;
        if (loserId != null) losses[loserId] = (losses[loserId] ?? 0) + 1;
      }
    }
    for (final match in stage.placementMatches) {
      if (!match.hasResult) continue;
      final hId = match.homePlayer?.tournamentIdentity;
      final aId = match.awayPlayer?.tournamentIdentity;
      if (hId != null) {
        legsFor[hId] = (legsFor[hId] ?? 0) + (match.homeLegs ?? 0);
        legsAgainst[hId] = (legsAgainst[hId] ?? 0) + (match.awayLegs ?? 0);
      }
      if (aId != null) {
        legsFor[aId] = (legsFor[aId] ?? 0) + (match.awayLegs ?? 0);
        legsAgainst[aId] = (legsAgainst[aId] ?? 0) + (match.homeLegs ?? 0);
      }
      final winnerId = match.winner?.tournamentIdentity;
      if (winnerId != null) wins[winnerId] = (wins[winnerId] ?? 0) + 1;
    }

    final players = participantsById.values.toList();
    players.sort((a, b) {
      final aId = a.tournamentIdentity;
      final bId = b.tournamentIdentity;
      final aFixed = fixedPlace[aId];
      final bFixed = fixedPlace[bId];
      if (aFixed != null && bFixed != null) return aFixed.compareTo(bFixed);
      if (aFixed != null) return -1;
      if (bFixed != null) return 1;

      final aOut = (losses[aId] ?? 0) >= stage.eliminationLossLimit;
      final bOut = (losses[bId] ?? 0) >= stage.eliminationLossLimit;
      if (aOut != bOut) return aOut ? 1 : -1;

      final roundCmp = (highestRound[bId] ?? 0).compareTo(
        highestRound[aId] ?? 0,
      );
      if (roundCmp != 0) return roundCmp;

      final winCmp = (wins[bId] ?? 0).compareTo(wins[aId] ?? 0);
      if (winCmp != 0) return winCmp;

      final lossCmp = (losses[aId] ?? 0).compareTo(losses[bId] ?? 0);
      if (lossCmp != 0) return lossCmp;

      final aPrior = priorGroupOrder[aId];
      final bPrior = priorGroupOrder[bId];
      if (aPrior != null && bPrior != null && aPrior != bPrior) {
        return aPrior.compareTo(bPrior);
      }

      final aDiff = (legsFor[aId] ?? 0) - (legsAgainst[aId] ?? 0);
      final bDiff = (legsFor[bId] ?? 0) - (legsAgainst[bId] ?? 0);
      if (aDiff != bDiff) return bDiff.compareTo(aDiff);

      return a.name.compareTo(b.name);
    });

    final totalRounds = stage.rounds.length;
    return [
      for (var i = 0; i < players.length; i++)
        () {
          final player = players[i];
          final id = player.tournamentIdentity;
          final place = fixedPlace[id];
          final roundIdx = highestRound[id] ?? 0;
          final roundLabel = stage.eliminationLossLimit == 1 && totalRounds > 0
              ? knockoutRoundName(roundIdx, totalRounds)
              : 'Runde ${roundIdx + 1}';
          final isEliminated = (losses[id] ?? 0) >= stage.eliminationLossLimit;
          final status = place == 1
              ? 'Turniersieger'
              : place != null
              ? 'Ausgeschieden · $place. Platz'
              : isEliminated
              ? 'Ausgeschieden ($roundLabel)'
              : 'Im Turnier ($roundLabel)';
          return _KoStandingRow(
            rankLabel: '${place ?? (i + 1)}.',
            player: player,
            statusLabel: status,
            wins: wins[id] ?? 0,
            legsFor: legsFor[id] ?? 0,
            legsAgainst: legsAgainst[id] ?? 0,
          );
        }(),
    ];
  }

  Widget _buildKratzerLifePanel(
    BuildContext context,
    KnockoutTournamentRunStage stage,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Lebensstand',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            for (final player in stage.participants)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Tooltip(
                  message: player.name,
                  child: Text(
                    player.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                subtitle: Text('${stage.scratchesFor(player)} Kratzer'),
                trailing: KratzerLifeIndicator(
                  lives: stage.livesRemainingFor(player),
                  maximumLives: stage.eliminationLossLimit,
                  style: stage.kratzerLifeDisplayStyle,
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _openFullBracketPreview(
    BuildContext context,
    KnockoutTournamentRunStage stage,
  ) {
    final bracketBuilder = widget.bracketBuilder;
    if (bracketBuilder == null) return;
    var bracketRevision = 0;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => Dialog.fullscreen(
          child: Scaffold(
            appBar: AppBar(
              title: Text('${stage.name} · Turnierbaum'),
              leading: IconButton(
                tooltip: 'Zurück zu Partien & Ergebnisse',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back),
              ),
            ),
            body: SafeArea(
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: KeyedSubtree(
                    key: ValueKey(bracketRevision),
                    child: bracketBuilder(
                      stage,
                      widget.qualifyingRank,
                      (match) async {
                        void refreshBracket() {
                          if (dialogContext.mounted) {
                            setDialogState(() => bracketRevision++);
                          }
                        }

                        final editBracketResult = widget.onEditBracketResult;
                        if (editBracketResult == null) {
                          await widget.onEditResult(match);
                          refreshBracket();
                        } else {
                          await editBracketResult(match, refreshBracket);
                        }
                      },
                      widget.canEditResults,
                      widget.isBracketEditMode && widget.canEditBracket,
                      widget.onSwapSlot ?? (a, b) {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKnockoutMatchList(KnockoutTournamentRunStage stage) {
    final theme = Theme.of(context);
    final allRounds = stage.rounds;

    final visibleRounds = <int, List<GroupMatch>>{};
    for (var i = 0; i < allRounds.length; i++) {
      final matches = allRounds[i].where((m) {
        if (!m.hasPlayers) return false;
        switch (_filter) {
          case MatchCategoryFilter.open:
            return !m.hasResult;
          case MatchCategoryFilter.finished:
            return m.hasResult;
          case MatchCategoryFilter.all:
            return true;
          case MatchCategoryFilter.standings:
            return false;
        }
      }).toList();
      if (matches.isNotEmpty) {
        visibleRounds[i] = matches;
      }
    }

    final placementFiltered = stage.placementMatches.where((m) {
      if (!m.hasPlayers) return false;
      switch (_filter) {
        case MatchCategoryFilter.open:
          return !m.hasResult;
        case MatchCategoryFilter.finished:
          return m.hasResult;
        case MatchCategoryFilter.all:
          return true;
        case MatchCategoryFilter.standings:
          return false;
      }
    }).toList();

    if (visibleRounds.isEmpty && placementFiltered.isEmpty) {
      return Card(
        elevation: 0,
        color: theme.colorScheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: Text(
              _filter == MatchCategoryFilter.open
                  ? 'Keine offenen KO-Begegnungen.'
                  : _filter == MatchCategoryFilter.finished
                  ? 'Noch keine KO-Begegnungen beendet.'
                  : 'Keine KO-Begegnungen vorhanden.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in visibleRounds.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 6),
            child: Text(
              stage.eliminationLossLimit == 1
                  ? knockoutRoundName(entry.key, stage.rounds.length)
                  : 'Runde ${entry.key + 1}',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          for (final match in entry.value.take(
            math
                .min(
                  entry.value.length,
                  math.max(
                    _visibleKnockoutMatchCounts[entry.key] ??
                        _initialVisibleMatchCount,
                    _focusedMatchIndex(entry.value) + 1,
                  ),
                )
                .toInt(),
          ))
            MatchResultTile(
              key: _keyForMatch(match),
              match: match,
              tournament: widget.tournament,
              onEditResult: widget.onEditResult,
              canEditResult: widget.canEditResults,
              leadingLabel: match.label,
              isRunning: widget.runningMatches.contains(match),
              isFocused: identical(widget.focusMatch, match),
              onStartSimulation: widget.onStartSimulationMatch == null
                  ? null
                  : () => widget.onStartSimulationMatch!(match),
            ),
          if (entry.value.length >
              math.max(
                _visibleKnockoutMatchCounts[entry.key] ??
                    _initialVisibleMatchCount,
                _focusedMatchIndex(entry.value) + 1,
              ))
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => setState(() {
                  _visibleKnockoutMatchCounts[entry.key] = math.min(
                    entry.value.length,
                    math.max(
                          _visibleKnockoutMatchCounts[entry.key] ??
                              _initialVisibleMatchCount,
                          _focusedMatchIndex(entry.value) + 1,
                        ) +
                        _matchPageSize,
                  );
                }),
                icon: const Icon(Icons.expand_more),
                label: const Text('Weitere Begegnungen anzeigen'),
              ),
            ),
          const SizedBox(height: 8),
        ],
        if (placementFiltered.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 6),
            child: Text(
              'Platzierungsspiele',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          for (final match in placementFiltered)
            MatchResultTile(
              key: ValueKey(match),
              match: match,
              tournament: widget.tournament,
              onEditResult: widget.onEditResult,
              canEditResult: widget.canEditResults,
              leadingLabel: match.label,
              onStartSimulation: widget.onStartSimulationMatch == null
                  ? null
                  : () => widget.onStartSimulationMatch!(match),
            ),
        ],
      ],
    );
  }
}

class _KoStandingRow {
  const _KoStandingRow({
    required this.rankLabel,
    required this.player,
    required this.statusLabel,
    required this.wins,
    required this.legsFor,
    required this.legsAgainst,
  });

  final String rankLabel;
  final TournamentPlayer player;
  final String statusLabel;
  final int wins;
  final int legsFor;
  final int legsAgainst;
}
