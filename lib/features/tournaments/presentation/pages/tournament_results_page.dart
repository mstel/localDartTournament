import 'dart:convert';
import 'dart:math';

import '../../../../shared/widgets/sport_menu.dart';
import 'package:dart_tournament_manager/tournament_workspace.dart'
    show ProductionTournamentRuntime, TournamentRunPage;
import 'package:dart_tournament_manager/shared/widgets/adaptive_content.dart';
import '../../../../shared/theme/tournament_display_palette.dart';
import '../../domain/engines/placement_engine.dart';
import '../../domain/engines/group_standings_engine.dart';
import '../../domain/engines/general_tie_resolution_engine.dart';
import '../../domain/knockout_round_names.dart';
import '../../domain/tournament_format_planner.dart';
import '../../domain/tournament_planning_parameters.dart';
import 'package:flutter/material.dart';

import '../../domain/tournament_models.dart';
import '../../domain/qualification_decision_record.dart';
import 'package:crypto/crypto.dart';
import '../../data/app_database.dart';
import '../../data/tournament_storage.dart';
import '../../data/tournament_trash.dart';
import '../../../league/domain/league_match.dart';
import '../../../league/presentation/league_overview.dart';
import '../../../rankings/application/tournament_match_elo_service.dart';
import '../../../rankings/domain/local_elo_calculator.dart';
import '../../../statistics/domain/best_performance.dart';
import '../widgets/run/best_performance_editor.dart';
import '../widgets/run/tournament_timing_panel.dart';
import 'challonge_archive_page.dart';
import 'tournament_phase_results_page.dart';
import '../../application/tournament_timing.dart';
import '../../application/tournament_run_controller.dart';
import '../../application/tournament_duration_range.dart';
import '../../application/tournament_completion_image_generator.dart';
import '../widgets/results/tournament_ranking_assignment.dart';
import '../widgets/results/tournament_ranking_changes_section.dart';
import '../widgets/tournament_export_dialog.dart';

class TournamentResultsPage extends StatefulWidget {
  const TournamentResultsPage({
    super.key,
    required this.tournament,
    this.database,
    this.storage,
  });

  final CreatedTournament tournament;
  final LocalAppDatabase? database;
  final TournamentStorage? storage;

  @override
  State<TournamentResultsPage> createState() => _TournamentResultsPageState();
}

class _TournamentResultsPageState extends State<TournamentResultsPage> {
  CreatedTournament get tournament => widget.tournament;

  Future<void> _saveTimingEdits(
    DateTime? startedAt,
    DateTime? finishedAt,
  ) async {
    if (startedAt != null &&
        finishedAt != null &&
        finishedAt.isBefore(startedAt)) {
      throw ArgumentError('Die Endzeit muss nach der Startzeit liegen.');
    }
    final oldStartedAt = tournament.startedAt;
    final oldFinishedAt = tournament.finishedAt;
    tournament
      ..startedAt = startedAt
      ..finishedAt = finishedAt;
    try {
      await TournamentRunController(
        storage: widget.storage ?? TournamentStorage(),
      ).saveProgressWithIntent(
        tournament: tournament,
        activeStageIndex: tournament.activeStageIndex,
        completedStageIndexes: tournament.completedStageIndexes,
        allowUnfinishingCompleted: finishedAt == null,
        trashReason: finishedAt == null ? TournamentTrashReason.replaced : null,
      );
      if (mounted) setState(() {});
    } catch (_) {
      tournament
        ..startedAt = oldStartedAt
        ..finishedAt = oldFinishedAt;
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (tournament.importedArchive != null &&
        !tournament.importedArchive!.usesNativeLogic) {
      return ChallongeArchivePage(tournament: tournament);
    }
    final summary = _TournamentResultSummary.fromTournament(tournament);
    final podium = summary.ranking.take(3).toList();
    if (tournament.runStages.isNotEmpty &&
        tournament.runStages.last is KnockoutTournamentRunStage &&
        !(tournament.runStages.last as KnockoutTournamentRunStage).isKratzer) {
      final finalStage =
          tournament.runStages.last as KnockoutTournamentRunStage;
      final playedThirdPlaceMatch = finalStage.placementMatches.any(
        (match) => match.label == 'Spiel um Platz 3' && match.hasResult,
      );
      if (!playedThirdPlaceMatch && podium.length > 2) {
        podium.removeRange(2, podium.length);
      }
    }
    final performances = [
      for (final entry in _resultMatches(tournament))
        ...entry.match.bestPerformances,
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Turnierergebnisse'),
        actions: [
          if (tournament.importedArchive != null)
            IconButton(
              tooltip: 'Mit Challonge vergleichen',
              icon: const Icon(Icons.compare_arrows),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ChallongeArchivePage(tournament: tournament),
                ),
              ),
            ),
          if (tournament.stages.isNotEmpty &&
              (tournament.importedArchive == null ||
                  tournament.importedArchive!.usesNativeLogic))
            IconButton(
              tooltip: 'Einstellungen',
              icon: const Icon(Icons.settings_outlined),
              onPressed: _showSettings,
            ),
        ],
      ),
      body: SafeArea(
        child: AdaptiveContentList(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              clipBehavior: Clip.antiAlias,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: TournamentDisplayPalette.heroGradient,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Text(
                        tournament.name,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Turnier abgeschlossen',
                        style: TextStyle(color: Colors.white),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Art: ${_tournamentTypeLabel(tournament)}',
                        style: const TextStyle(color: Colors.white),
                      ),
                      Builder(
                        builder: (context) {
                          final timing = TournamentTiming.durationSummary(
                            tournament,
                          );
                          final averageLegsPerMatch = summary.matchCount == 0
                              ? 0.0
                              : summary.legCount / summary.matchCount;
                          final expectedRange = _expectedDurationRangeText();
                          return Column(
                            children: [
                              const SizedBox(height: 10),
                              Wrap(
                                alignment: WrapAlignment.center,
                                spacing: 16,
                                runSpacing: 6,
                                children: [
                                  _CompletionMetric(
                                    label: 'Teilnehmer',
                                    value: '${summary.playerCount}',
                                  ),
                                  _CompletionMetric(
                                    label: 'Begegnungen',
                                    value: '${summary.matchCount}',
                                  ),
                                  _CompletionMetric(
                                    label: tournament.isKratzerTournament
                                        ? 'Eingetragene Kratzer'
                                        : 'Gespielte Legs',
                                    value: tournament.isKratzerTournament
                                        ? '${_totalKratzerScratches(tournament)}'
                                        : '${summary.legCount}',
                                  ),
                                  if (!tournament.isKratzerTournament)
                                    _CompletionMetric(
                                      label: 'Legs / Match',
                                      value: averageLegsPerMatch
                                          .toStringAsFixed(1),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              DefaultTextStyle(
                                style:
                                    Theme.of(
                                      context,
                                    ).textTheme.bodySmall?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                    ) ??
                                    const TextStyle(color: Colors.white),
                                child: Wrap(
                                  alignment: WrapAlignment.center,
                                  spacing: 8,
                                  runSpacing: 4,
                                  children: [
                                    if (timing != null)
                                      Text(
                                        TournamentDurationRange.actualDurationLabel(
                                          timing.totalDuration,
                                        ),
                                      ),
                                    if (expectedRange != null)
                                      Tooltip(
                                        message:
                                            'Erwartete Spanne der Turnierdauer: $expectedRange',
                                        child: Text(
                                          expectedRange,
                                          key: const ValueKey(
                                            'expected-duration-range',
                                          ),
                                        ),
                                      ),
                                    if (timing == null && expectedRange == null)
                                      const Text('Dauer: nicht erfasst'),
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      if (tournament.stages.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          tournament.stages
                              .map(
                                (stage) =>
                                    '${stage.name}: ${stage.gameFormat.label}',
                              )
                              .join('\n'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            TournamentTimingPanel(
              tournament: tournament,
              onStart: () async {},
              onEditTimes: _saveTimingEdits,
              allowManualStart: false,
              allowStartTimeEdit: true,
              belowDetails: _planningAssumptionDetails(context),
            ),
            const SizedBox(height: 16),
            if (tournament.tournamentNotes.trim().isNotEmpty) ...[
              Card(
                key: const ValueKey('tournament-notes-results'),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Turniernotizen',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      SelectableText(tournament.tournamentNotes),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            SportMenuGroup(
              title: 'Ergebnisse ansehen',
              actions: [
                SportMenuAction(
                  label: 'Teilnehmerergebnisse',
                  icon: Icons.groups_outlined,
                  onTap: () => _openPlayerList(context, summary),
                ),
                SportMenuAction(
                  label: 'Einzelne Turnierphasen anzeigen',
                  icon: Icons.account_tree_outlined,
                  onTap: () => _openPhaseResults(context),
                ),
                SportMenuAction(
                  label: 'Alle Begegnungen',
                  icon: Icons.sports_score,
                  onTap: () => _openMatches(context),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (tournament.isKratzerTournament) ...[
              Text(
                'Lebenstand',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              _KratzerLifeSummary(tournament: tournament),
            ] else if (tournament.leagueMatch != null) ...[
              Text(
                'Mannschaftsvergleich',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              LeagueOverview(league: tournament.leagueMatch!),
            ] else ...[
              Text(
                'Podium',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              if (podium.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Es liegen noch keine Ergebnisse vor.'),
                  ),
                )
              else
                _Podium(
                  ranking: podium,
                  onPlayerTap: (stats) => _openPlayer(context, stats.player),
                ),
              if (summary.unresolvedFinalRankingTies.isNotEmpty) ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Offene Gleichstände in der Endplatzierung',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        for (final tie in summary.unresolvedFinalRankingTies)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: OutlinedButton.icon(
                              onPressed: () => _resolveFinalRankingTie(tie),
                              icon: Icon(
                                tournament.stages.isNotEmpty &&
                                        tournament
                                                .stages
                                                .last
                                                .generalTieResolutionMode ==
                                            'manual'
                                    ? Icons.reorder
                                    : tournament.stages.isNotEmpty &&
                                          tournament
                                                  .stages
                                                  .last
                                                  .generalTieResolutionMode ==
                                              'direct_decider'
                                    ? Icons.sports
                                    : Icons.shuffle,
                              ),
                              label: Text(
                                '${_finalTieActionLabel(tie)}: '
                                '${tie.map((player) => player.name).join(' · ')}',
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              TournamentRankingAssignment(
                tournament: tournament,
                database: widget.database,
                storage: widget.storage,
                onSaved: () {
                  if (mounted) setState(() {});
                },
              ),
              if (tournament.countsForRanking &&
                  tournament.rankingIds.isNotEmpty) ...[
                const SizedBox(height: 12),
                TournamentRankingChangesSection(
                  tournament: tournament,
                  database: widget.database,
                  storage: widget.storage,
                ),
              ],
            ],
            const SizedBox(height: 16),
            if (performances.isNotEmpty) ...[
              const SizedBox(height: 12),
              _BestPerformancesSummary(performances: performances),
            ],
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => TournamentExportDialog.show(
                context,
                tournament,
                resultSummary: _exportSummary(summary),
                completionImageData: _completionImageData(
                  summary,
                  podium,
                  performances,
                ),
                database: widget.database,
                storage: widget.storage,
              ),
              icon: const Icon(Icons.ios_share),
              label: const Text('Turnier exportieren'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _reopenTournament() async {
    final lastStageIndex = tournament.stages.length - 1;
    if (lastStageIndex < 0 || tournament.reopenedForCorrections) return;

    final previousFinishedAt = tournament.finishedAt;
    final previousPausedAt = tournament.pausedAt;
    final previousActiveStageIndex = tournament.activeStageIndex;
    final previousCompletedStages = Set<int>.from(
      tournament.completedStageIndexes,
    );
    final controller = TournamentRunController(storage: widget.storage);
    tournament
      ..finishedAt = null
      ..pausedAt ??= DateTime.now()
      ..reopenedForCorrections = true;

    try {
      await controller.saveProgressWithIntent(
        tournament: tournament,
        activeStageIndex: lastStageIndex,
        completedStageIndexes: {...previousCompletedStages}
          ..remove(lastStageIndex),
        allowUnfinishingCompleted: true,
        trashReason: TournamentTrashReason.reopened,
      );
    } catch (error) {
      tournament
        ..finishedAt = previousFinishedAt
        ..pausedAt = previousPausedAt
        ..reopenedForCorrections = false
        ..activeStageIndex = previousActiveStageIndex;
      tournament.completedStageIndexes
        ..clear()
        ..addAll(previousCompletedStages);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Turnier konnte nicht geöffnet werden: $error'),
          ),
        );
      }
      return;
    }

    if (!mounted) return;
    Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute<void>(
        builder: (_) => TournamentRunPage(
          tournament: tournament,
          runController: controller,
        ),
      ),
    );
  }

  Future<void> _showSettings() async {
    final reopen = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Einstellungen'),
        content: const Text(
          'Das Turnier wird mit allen Ergebnissen erneut geöffnet. '
          'Die Turnieruhr bleibt pausiert.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Abbrechen'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.replay),
            label: const Text('Turnier erneut öffnen'),
          ),
        ],
      ),
    );
    if (reopen == true) await _reopenTournament();
  }

  Map<String, Object?> _exportSummary(_TournamentResultSummary summary) {
    final timing = TournamentTiming.durationSummary(tournament);
    final expectedRange = _expectedDurationRange();
    final activity = TournamentTiming.activitySummary(tournament);
    final planningSnapshot = tournament.planningParameterSnapshot;
    final timeEstimateAccuracy = activity == null || planningSnapshot == null
        ? null
        : _timeEstimateAccuracyPercent(
            activity,
            TournamentFormatPlanner(
              parameters: TournamentPlanningParameters.fromJson(
                planningSnapshot,
              ),
            ),
          );
    return {
      'participantCount': summary.playerCount,
      'matchCount': summary.matchCount,
      'legCount': summary.legCount,
      'averageLegsPerMatch': summary.matchCount == 0
          ? 0
          : summary.legCount / summary.matchCount,
      'actualDurationSeconds': timing?.totalDuration.inSeconds,
      'expectedMinimumMinutes': expectedRange?.minimumMinutes,
      'expectedMaximumMinutes': expectedRange?.maximumMinutes,
      'timeEstimateAccuracyPercent': timeEstimateAccuracy,
      'podium': [
        for (final stats in summary.ranking.take(3))
          {
            'name': stats.player.name,
            'wins': stats.wins,
            'losses': stats.losses,
            'legsFor': stats.legsFor,
            'legsAgainst': stats.legsAgainst,
          },
      ],
    };
  }

  TournamentCompletionImageData _completionImageData(
    _TournamentResultSummary summary,
    List<_PlayerResultStats> podium,
    List<BestPerformance> performances,
  ) {
    final timing = TournamentTiming.durationSummary(tournament);
    final league = tournament.leagueMatch;
    final expectedRange = _expectedDurationRange();
    final durationParts = [
      if (timing != null)
        TournamentDurationRange.actualDurationLabel(timing.totalDuration),
      if (expectedRange != null)
        TournamentDurationRange.estimatedDurationLabel(
          minimumMinutes: expectedRange.minimumMinutes,
          maximumMinutes: expectedRange.maximumMinutes,
        ),
    ];
    return TournamentCompletionImageData(
      tournamentName: tournament.name,
      tournamentType: _tournamentTypeLabel(tournament),
      participantCount: summary.playerCount,
      matchCount: summary.matchCount,
      legCount: summary.legCount,
      averageLegsPerMatch: summary.matchCount == 0
          ? 0
          : summary.legCount / summary.matchCount,
      durationSummary: durationParts.join('\n'),
      podium: [
        for (var index = 0; index < podium.length; index++)
          TournamentCompletionPodiumEntry(
            place: index + 1,
            playerName: podium[index].player.name,
            wins: podium[index].wins,
            losses: podium[index].losses,
            legsFor: podium[index].legsFor,
            legsAgainst: podium[index].legsAgainst,
          ),
      ],
      rankingChanges: const [],
      bestPerformances: performances,
      tournamentDate: tournament.effectiveDate,
      teamComparison: league == null
          ? null
          : '${league.homeTeam}  ${league.homePoints}:${league.awayPoints}  ${league.awayTeam} · ${league.outcome}',
    );
  }

  ({int minimumMinutes, int maximumMinutes})? _expectedDurationRange() {
    final estimate = tournament.plannedMinutes;
    if (estimate == null) return null;
    final stages = <({int bestOfLegs, int matchCount})>[];
    for (var index = 0; index < tournament.stages.length; index++) {
      final stage = tournament.stages[index];
      final matchCount = index < tournament.runStages.length
          ? _matchesForRunStage(
              tournament.runStages[index],
            ).where((match) => match.hasPlayers).length
          : 0;
      stages.add((
        bestOfLegs: stage.gameFormat.bestOfLegs,
        matchCount: matchCount > 0 ? matchCount : 1,
      ));
    }
    if (stages.isEmpty) return null;
    return TournamentDurationRange.forEstimate(
      estimatedMinutes: estimate,
      matches: stages,
    );
  }

  List<GroupMatch> _matchesForRunStage(TournamentRunStage stage) =>
      switch (stage) {
        GroupTournamentRunStage() => [
          for (final group in stage.groups) ...[
            ...group.matches,
            ...group.knockoutRounds.expand((round) => round),
            ...group.placementMatches,
          ],
        ],
        KnockoutTournamentRunStage() => stage.matches,
        _ => const [],
      };

  String? _expectedDurationRangeText() {
    final range = _expectedDurationRange();
    if (range == null) return null;
    return TournamentDurationRange.estimatedDurationLabel(
      minimumMinutes: range.minimumMinutes,
      maximumMinutes: range.maximumMinutes,
    );
  }

  Widget? _planningAssumptionDetails(BuildContext context) {
    final saved = tournament.planningParameterSnapshot;
    if (saved == null || saved.isEmpty) return null;

    final parameters = TournamentPlanningParameters.fromJson(saved);
    final planner = TournamentFormatPlanner(parameters: parameters);
    final activity = TournamentTiming.activitySummary(tournament);
    final accuracy = activity == null
        ? null
        : _timeEstimateAccuracyPercent(activity, planner);
    final formats = <String, TournamentGameFormat>{};
    if (tournament.stages.isEmpty) {
      formats['501-double-out'] = const TournamentGameFormat(
        x01Score: 501,
        checkoutType: 'double_out',
      );
    }
    for (final stage in tournament.stages) {
      final format = stage.gameFormat;
      final key =
          '${format.gameType}:${format.x01Score}:${format.checkoutType}:${format.doubleIn}';
      formats.putIfAbsent(key, () => format);
    }
    if (formats.isEmpty) return null;

    return Column(
      key: const ValueKey('tournament-planning-assumptions'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Zeitannahmen aus den Turniereinstellungen',
          key: const ValueKey('duration-parameter-summary'),
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
        ),
        if (accuracy != null) ...[
          const SizedBox(height: 4),
          Text(
            'Genauigkeit der Leg-Zeitannahmen: ${accuracy.toStringAsFixed(1).replaceAll('.', ',')} % '
            '(${activity!.formatObservations.fold<int>(0, (sum, item) => sum + item.matches)} Begegnungen, '
            '${activity.formatObservations.fold<int>(0, (sum, item) => sum + item.legs)} Legs)',
            key: const ValueKey('tournament-time-estimate-accuracy'),
          ),
        ],
        const SizedBox(height: 4),
        for (final format in formats.values)
          Text(
            '${format.gameType == 'cricket' ? 'Cricket' : '${format.x01Score} ${format.doubleIn ? 'Double In / ' : ''}${format.checkoutLabel}'}: '
            '${formatPlanningMinutes(planner.estimatedMinutesPerLeg(format))} min/Leg',
          ),
        Text(
          'Board-Leerstand: '
          '${formatPlanningMinutes(parameters.boardIdleMinutes)} min je Wechsel',
        ),
        if (activity != null) ...[
          const SizedBox(height: 8),
          const Text(
            'Tatsächliche Board-Nutzung',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          Text(
            'Gemessene Partiezeit von Aktivierung bis Ergebniseingabe (Summe): '
            '${_formatActivityDuration(activity.activeBoardTime)} '
            'in ${activity.measuredMatches} zeitgemessenen Begegnungen',
          ),
          if (activity.averageBoardIdle != null)
            Text(
              'Mittlerer Abstand von Ergebniseingabe bis zur nächsten Aktivierung '
              '(enthält Lauf- und Eingabezeiten, kein physischer Board-Leerstand): '
              '${formatPlanningMinutes(activity.averageBoardIdle!.inSeconds / 60)} min '
              '(${activity.boardTransitions} Boardwechsel)',
            ),
          const SizedBox(height: 8),
          const Text(
            'Empfohlene Maßnahmen zur Zeitoptimierung',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          ..._timeOptimizationRecommendations(activity, planner, parameters),
        ],
      ],
    );
  }

  List<Widget> _timeOptimizationRecommendations(
    TournamentActivitySummary activity,
    TournamentFormatPlanner planner,
    TournamentPlanningParameters parameters,
  ) {
    final recommendations = <Widget>[];
    for (final observation in activity.formatObservations) {
      if (observation.matches < 3 || observation.legs < 6) continue;
      final current = planner.estimatedMinutesPerLeg(observation.format);
      final suggested = (observation.minutesPerLeg * 10).round() / 10;
      if ((suggested - current).abs() < 0.1) continue;
      final format = observation.format;
      final formatLabel = format.gameType == 'cricket'
          ? 'Cricket'
          : '${format.x01Score} ${format.doubleIn ? 'Double In / ' : ''}${format.checkoutLabel}';
      recommendations.add(
        Text(
          '$formatLabel: ca. ${formatPlanningMinutes(suggested)} min/Leg '
          'statt ${formatPlanningMinutes(current)} min einstellen '
          '(gemessen: ${observation.legs} Legs in ${observation.matches} Begegnungen).',
        ),
      );
    }

    if (recommendations.isNotEmpty) return recommendations;
    if (activity.formatObservations.isEmpty && activity.boardTransitions < 3) {
      return const [
        Text(
          'Noch zu wenige verwertbare Zeitmessungen für belastbare Empfehlungen.',
        ),
      ];
    }
    return const [
      Text(
        'Die gemessenen Werte liegen nahe an den eingestellten Zeitannahmen.',
      ),
    ];
  }

  double? _timeEstimateAccuracyPercent(
    TournamentActivitySummary activity,
    TournamentFormatPlanner planner,
  ) {
    var actualSeconds = 0.0;
    var expectedSeconds = 0.0;
    for (final observation in activity.formatObservations) {
      if (observation.legs <= 0) continue;
      actualSeconds += observation.activeBoardTime.inSeconds;
      expectedSeconds +=
          planner.estimatedMinutesPerLeg(observation.format) *
          observation.legs *
          60;
    }
    if (actualSeconds <= 0 || expectedSeconds <= 0) return null;
    return (100 *
            (actualSeconds < expectedSeconds
                ? actualSeconds / expectedSeconds
                : expectedSeconds / actualSeconds))
        .clamp(0, 100)
        .toDouble();
  }

  String _formatActivityDuration(Duration duration) {
    final minutes = duration.inMinutes;
    final hours = minutes ~/ 60;
    final remainingMinutes = minutes % 60;
    return hours == 0
        ? '$remainingMinutes min'
        : '$hours h $remainingMinutes min';
  }

  void _openPlayer(BuildContext context, TournamentPlayer player) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            TournamentPlayerResultsPage(tournament: tournament, player: player),
      ),
    );
  }

  String _finalTieActionLabel(List<TournamentPlayer> participants) {
    final mode = tournament.stages.isEmpty
        ? 'random'
        : tournament.stages.last.generalTieResolutionMode;
    if (mode == 'manual') return 'Gleichstand manuell ordnen';
    if (mode == 'direct_decider') {
      final stage = tournament.runStages.lastOrNull;
      if (stage is KnockoutTournamentRunStage &&
          _finalRankingDecidersComplete(stage, participants)) {
        return 'Stechen blieb gleich · manuell ordnen';
      }
      return 'Stechen ansetzen';
    }
    return 'Gleichstand auslosen';
  }

  Future<void> _resolveFinalRankingTie(
    List<TournamentPlayer> participants,
  ) async {
    final stageIndex = tournament.runStages.length - 1;
    if (stageIndex < 0 ||
        stageIndex >= tournament.stages.length ||
        tournament.runStages[stageIndex] is! KnockoutTournamentRunStage) {
      return;
    }
    final stage =
        tournament.runStages[stageIndex] as KnockoutTournamentRunStage;
    final currentSummary = _TournamentResultSummary.fromTournament(tournament);
    final participantIds = participants
        .map((player) => player.tournamentIdentity)
        .toSet();
    final stillTied = currentSummary.unresolvedFinalRankingTies.any(
      (tie) =>
          tie.length == participantIds.length &&
          tie.every(
            (player) => participantIds.contains(player.tournamentIdentity),
          ),
    );
    if (!stillTied) return;

    final mode = tournament.stages[stageIndex].generalTieResolutionMode;
    if (mode == 'direct_decider' &&
        !_finalRankingDecidersComplete(stage, participants)) {
      if (tournament.reopenedForCorrections) return;
      final label = 'Allgemeines Stechen · Endplatz';
      for (var first = 0; first < participants.length; first++) {
        for (var second = first + 1; second < participants.length; second++) {
          final home = participants[first];
          final away = participants[second];
          final alreadyExists = stage.placementMatches.any(
            (match) =>
                match.isDecider &&
                match.label == label &&
                ((match.homePlayer == home && match.awayPlayer == away) ||
                    (match.homePlayer == away && match.awayPlayer == home)),
          );
          if (alreadyExists) continue;
          stage.placementMatches.add(
            GroupMatch(
              homePlayer: home,
              awayPlayer: away,
              round: 100 + stage.rounds.length,
              label: label,
              isDecider: true,
            ),
          );
        }
      }
      tournament.addActivity(
        'tie_break_scheduled',
        'Stechen um die Endplatzierung für '
            '${participants.map((player) => player.name).join(', ')} angesetzt.',
      );
      await _reopenTournament();
      return;
    }

    final engine = const GeneralTieResolutionEngine();
    final seed = mode == 'random'
        ? Random.secure().nextInt(0x7fffffff) + 1
        : null;
    final orderedIds = mode == 'random'
        ? engine
              .randomOrder(
                candidates: participants,
                seed: seed!,
                identity: (player) => player.tournamentIdentity,
              )
              .map((player) => player.tournamentIdentity)
              .toList()
        : await _chooseFinalTieOrder(participants);
    if (orderedIds == null || !mounted) return;

    final previousRecords = List<QualificationDecisionRecord>.of(
      tournament.qualificationDecisionLog,
    );
    final currentOrder = _TournamentResultSummary.finalRankingOrderFor(
      tournament,
      stageIndex,
      stage,
    );
    final mergedOrder = [
      ...currentOrder.where((id) => !participantIds.contains(id)),
      ...orderedIds,
    ];
    tournament.qualificationDecisionLog.removeWhere(
      (record) =>
          record.stageIndex == stageIndex &&
          record.action == 'general_final_rank',
    );
    tournament.qualificationDecisionLog.add(
      QualificationDecisionRecord(
        id: 'final-rank-${DateTime.now().toUtc().microsecondsSinceEpoch}',
        createdAt: DateTime.now().toUtc(),
        stageIndex: stageIndex,
        stageName: stage.name,
        action: 'general_final_rank',
        reason: mode == 'random'
            ? 'Gespeicherte Auslosung der Endplatzierung'
            : 'Manuelle Reihenfolge der Endplatzierung',
        tieBreakers: const [],
        participants: [
          for (final player in participants)
            QualificationDecisionParticipant(
              playerId: player.tournamentIdentity,
              playerName: player.name,
              groupName: '',
              place: 0,
              activeValues: const {},
            ),
        ],
        sourceFingerprint: _TournamentResultSummary.finalRankingFingerprint(
          stage,
        ),
        seed: seed,
        resolvedOrder: mergedOrder,
      ),
    );
    try {
      await TournamentRunController(
        storage: widget.storage ?? TournamentStorage(),
      ).saveProgressWithIntent(
        tournament: tournament,
        activeStageIndex: tournament.activeStageIndex,
        completedStageIndexes: tournament.completedStageIndexes,
      );
      if (mounted) setState(() {});
    } catch (error) {
      tournament.qualificationDecisionLog
        ..clear()
        ..addAll(previousRecords);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Gleichstand konnte nicht gespeichert werden: $error',
            ),
          ),
        );
      }
    }
  }

  Future<List<String>?> _chooseFinalTieOrder(
    List<TournamentPlayer> participants,
  ) {
    final ordered = List<TournamentPlayer>.of(participants);
    return showDialog<List<String>>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Endplatzierung manuell ordnen'),
          content: SizedBox(
            width: min(560, MediaQuery.sizeOf(context).width - 32),
            height: min(480, MediaQuery.sizeOf(context).height * 0.6),
            child: ReorderableListView.builder(
              itemCount: ordered.length,
              onReorderItem: (oldIndex, newIndex) {
                setDialogState(() {
                  final player = ordered.removeAt(oldIndex);
                  ordered.insert(newIndex, player);
                });
              },
              itemBuilder: (context, index) => ListTile(
                key: ValueKey(ordered[index].tournamentIdentity),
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
                              final player = ordered.removeAt(index);
                              ordered.insert(index - 1, player);
                            }),
                      icon: const Icon(Icons.arrow_upward),
                    ),
                    IconButton(
                      tooltip: 'Nach unten',
                      onPressed: index == ordered.length - 1
                          ? null
                          : () => setDialogState(() {
                              final player = ordered.removeAt(index);
                              ordered.insert(index + 1, player);
                            }),
                      icon: const Icon(Icons.arrow_downward),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(
                ordered.map((player) => player.tournamentIdentity).toList(),
              ),
              child: const Text('Reihenfolge übernehmen'),
            ),
          ],
        ),
      ),
    );
  }

  bool _finalRankingDecidersComplete(
    KnockoutTournamentRunStage stage,
    List<TournamentPlayer> participants,
  ) {
    const label = 'Allgemeines Stechen · Endplatz';
    for (var first = 0; first < participants.length; first++) {
      for (var second = first + 1; second < participants.length; second++) {
        final home = participants[first];
        final away = participants[second];
        final matches = stage.placementMatches.where(
          (match) =>
              match.isDecider &&
              match.label == label &&
              ((match.homePlayer == home && match.awayPlayer == away) ||
                  (match.homePlayer == away && match.awayPlayer == home)),
        );
        if (matches.isEmpty || matches.any((match) => !match.hasResult)) {
          return false;
        }
      }
    }
    return true;
  }

  void _openPlayerList(BuildContext context, _TournamentResultSummary summary) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _TournamentPlayerListPage(
          tournament: tournament,
          ranking: summary.ranking,
        ),
      ),
    );
  }

  void _openPhaseResults(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TournamentPhaseResultsPage(tournament: tournament),
      ),
    );
  }

  Future<void> _openMatches(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TournamentMatchesPage(tournament: tournament),
      ),
    );
    if (mounted) setState(() {});
  }
}

class _Podium extends StatelessWidget {
  const _Podium({required this.ranking, required this.onPlayerTap});

  final List<_PlayerResultStats> ranking;
  final ValueChanged<_PlayerResultStats> onPlayerTap;

  @override
  Widget build(BuildContext context) {
    const medals = [Icons.looks_one, Icons.looks_two, Icons.looks_3];
    const colors = [Color(0xffffc107), Color(0xffb0bec5), Color(0xffcd7f32)];
    return AdaptiveTileLayout(
      minTileWidth: 220,
      children: [
        for (var index = 0; index < ranking.length; index++)
          InkWell(
            onTap: () => onPlayerTap(ranking[index]),
            borderRadius: BorderRadius.circular(12),
            child: Card(
              color: colors[index].withValues(alpha: .18),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 14,
                ),
                child: Column(
                  children: [
                    Icon(medals[index], size: 34, color: colors[index]),
                    const SizedBox(height: 6),
                    Text(
                      '${index + 1}. Platz',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ranking[index].player.name,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${ranking[index].wins} Siege · ${ranking[index].losses} Niederlagen · '
                      '${ranking[index].legsFor}:${ranking[index].legsAgainst} Legs',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _CompletionMetric extends StatelessWidget {
  const _CompletionMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        value,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: 16,
        ),
      ),
      Text(label, style: const TextStyle(color: Colors.white)),
    ],
  );
}

class _KratzerLifeSummary extends StatelessWidget {
  const _KratzerLifeSummary({required this.tournament});

  final CreatedTournament tournament;

  @override
  Widget build(BuildContext context) {
    final stage = tournament.stages.lastWhere(
      (stage) => stage.type == 'kratzer',
    );
    KnockoutTournamentRunStage? runStage;
    for (final candidate
        in tournament.runStages.whereType<KnockoutTournamentRunStage>()) {
      if (candidate.isKratzer) {
        runStage = candidate;
        break;
      }
    }
    int livesRemaining(TournamentPlayer player) {
      final remaining =
          stage.lossLimit -
          _playerScratches(tournament, player) +
          (runStage?.bonusLivesFor(player) ?? 0);
      return remaining < 0 ? 0 : remaining;
    }

    return Card(
      child: Column(
        children: [
          for (final player in tournament.players)
            ListTile(
              leading: Icon(
                livesRemaining(player) == 0
                    ? Icons.person_off_outlined
                    : Icons.favorite_outline,
              ),
              title: Text(player.name),
              subtitle: Text(
                '${_playerScratches(tournament, player)} Kratzer · '
                '${livesRemaining(player)} Leben übrig',
              ),
            ),
        ],
      ),
    );
  }
}

class _BestPerformancesSummary extends StatelessWidget {
  const _BestPerformancesSummary({required this.performances});

  final List<BestPerformance> performances;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Bestleistungen',
        style: Theme.of(
          context,
        ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 8),
      Card(
        child: Column(
          children: [
            for (final performance in performances)
              ListTile(
                leading: const Icon(Icons.military_tech_outlined),
                title: Text('${performance.playerName} · ${performance.label}'),
                trailing: performance.value == null
                    ? (performance.details == null
                          ? null
                          : Text(performance.details!))
                    : Text('${performance.value}'),
              ),
          ],
        ),
      ),
    ],
  );
}

class _RankingRow extends StatelessWidget {
  const _RankingRow({
    required this.place,
    required this.stats,
    required this.maxLegs,
    required this.onTap,
  });

  final int place;
  final _PlayerResultStats stats;
  final int maxLegs;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final value = maxLegs == 0 ? 0.0 : stats.legsFor / maxLegs;
    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(child: Text('$place')),
      title: Text(stats.player.name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${stats.wins} Siege · ${stats.losses} Niederlagen · ${stats.legsFor}:${stats.legsAgainst} Legs',
          ),
          const SizedBox(height: 5),
          LinearProgressIndicator(value: value),
        ],
      ),
      isThreeLine: true,
    );
  }
}

class _TournamentPlayerListPage extends StatelessWidget {
  const _TournamentPlayerListPage({
    required this.tournament,
    required this.ranking,
  });

  final CreatedTournament tournament;
  final List<_PlayerResultStats> ranking;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Teilnehmerübersicht')),
    body: AdaptiveContentList(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Teilnehmer auswählen, um alle Begegnungen und Ergebnisse zu sehen.',
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              if (tournament.isKratzerTournament)
                for (final player in tournament.players)
                  ListTile(
                    title: Text(player.name),
                    subtitle: Text(
                      '${_playerScratches(tournament, player)} Kratzer',
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => TournamentPlayerResultsPage(
                          tournament: tournament,
                          player: player,
                        ),
                      ),
                    ),
                  )
              else
                for (var index = 0; index < ranking.length; index++)
                  _RankingRow(
                    place: index + 1,
                    stats: ranking[index],
                    maxLegs: ranking.fold<int>(
                      0,
                      (maxLegs, entry) =>
                          entry.legsFor > maxLegs ? entry.legsFor : maxLegs,
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => TournamentPlayerResultsPage(
                          tournament: tournament,
                          player: ranking[index].player,
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ],
    ),
  );
}

class TournamentPlayerResultsPage extends StatefulWidget {
  const TournamentPlayerResultsPage({
    super.key,
    required this.tournament,
    required this.player,
  });

  final CreatedTournament tournament;
  final TournamentPlayer player;

  @override
  State<TournamentPlayerResultsPage> createState() =>
      _TournamentPlayerResultsPageState();
}

class _TournamentPlayerResultsPageState
    extends State<TournamentPlayerResultsPage> {
  late final Future<Map<String, List<TournamentMatchEloChange>>> _eloChanges =
      _loadTournamentEloChanges(widget.tournament);

  @override
  Widget build(BuildContext context) {
    final matches = _resultMatches(widget.tournament)
        .where(
          (entry) =>
              entry.match.isKratzer ||
                  (entry.match.isDecider && entry.match.players.isNotEmpty)
              ? entry.match.players.contains(widget.player)
              : entry.match.homePlayer?.name == widget.player.name ||
                    entry.match.awayPlayer?.name == widget.player.name,
        )
        .toList();
    final played = matches.where((entry) => entry.match.hasResult).toList();
    final wins = played
        .where((entry) => entry.match.winner?.name == widget.player.name)
        .length;
    final scratches = _playerScratches(widget.tournament, widget.player);
    return Scaffold(
      appBar: AppBar(title: Text(widget.player.name)),
      body: AdaptiveContentList(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Ergebnisse von ${widget.player.name}',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            widget.tournament.isKratzerTournament
                ? '$scratches Kratzer aus ${played.length} Partien'
                : '$wins Siege aus ${played.length} gewerteten Begegnungen',
          ),
          const SizedBox(height: 16),
          FutureBuilder<Map<String, List<TournamentMatchEloChange>>>(
            future: _eloChanges,
            builder: (context, snapshot) => Column(
              children: [
                if (snapshot.hasError) const _EloChangesLoadError(),
                if (matches.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'Für diesen Teilnehmer liegen keine Begegnungen vor.',
                      ),
                    ),
                  )
                else
                  for (final entry in matches)
                    _ResultMatchCard(
                      entry: entry,
                      highlightPlayer: widget.player,
                      eloChanges: _eloChangesForMatch(
                        widget.tournament,
                        entry.match,
                        snapshot.data ?? const {},
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class TournamentMatchesPage extends StatefulWidget {
  const TournamentMatchesPage({super.key, required this.tournament});

  final CreatedTournament tournament;

  @override
  State<TournamentMatchesPage> createState() => _TournamentMatchesPageState();
}

class _TournamentMatchesPageState extends State<TournamentMatchesPage> {
  bool _saving = false;
  late final Future<Map<String, List<TournamentMatchEloChange>>> _eloChanges =
      _loadTournamentEloChanges(widget.tournament);

  String _bestPerformanceKey(BestPerformance performance) => [
    performance.normalizedType.name,
    performance.playerName,
    performance.playerProfileId ?? '',
    performance.participantId ?? '',
    performance.value?.toString() ?? '',
    performance.details ?? '',
  ].join('|');

  Future<void> _editBestPerformances(GroupMatch match) async {
    var items = [...match.bestPerformances];
    final editorKey = GlobalKey<BestPerformanceEditorState>();
    final result = await showDialog<List<BestPerformance>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Bestleistungen erfassen'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: BestPerformanceEditor(
                key: editorKey,
                match: match,
                initial: items,
                onChanged: (value) {
                  items = value;
                  setDialogState(() {});
                },
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () {
                if (editorKey.currentState?.commitPending() ?? true) {
                  Navigator.pop(context, items);
                }
              },
              child: const Text('Speichern'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _saving = true);
    try {
      final previousPerformanceKeys = {
        for (final performance in match.bestPerformances)
          _bestPerformanceKey(performance),
      };
      match.bestPerformances = result;
      for (final performance in result) {
        if (previousPerformanceKeys.contains(
          _bestPerformanceKey(performance),
        )) {
          continue;
        }
        widget.tournament.addActivity(
          'best_performance_added',
          '${performance.label} für ${performance.playerName} wurde nachgetragen',
        );
      }
      await TournamentStorage().saveTournament(widget.tournament);
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Bestleistungen konnten nicht gespeichert werden: $error',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final matches = _resultMatches(widget.tournament);
    return Scaffold(
      appBar: AppBar(title: const Text('Alle Begegnungen')),
      body: AdaptiveContentList(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '${matches.where((entry) => entry.match.hasResult).length} gewertete Begegnungen',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          if (_saving) const LinearProgressIndicator(),
          FutureBuilder<Map<String, List<TournamentMatchEloChange>>>(
            future: _eloChanges,
            builder: (context, snapshot) => Column(
              children: [
                if (snapshot.hasError) const _EloChangesLoadError(),
                if (matches.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Es wurden noch keine Begegnungen angelegt.'),
                    ),
                  )
                else
                  for (final entry in matches)
                    _ResultMatchCard(
                      entry: entry,
                      eloChanges: _eloChangesForMatch(
                        widget.tournament,
                        entry.match,
                        snapshot.data ?? const {},
                      ),
                      onEditBestPerformances: entry.match.isKratzer
                          ? null
                          : () => _editBestPerformances(entry.match),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ResultMatchCard extends StatelessWidget {
  const _ResultMatchCard({
    required this.entry,
    this.highlightPlayer,
    this.eloChanges = const [],
    this.onEditBestPerformances,
  });

  final _ResultMatch entry;
  final TournamentPlayer? highlightPlayer;
  final List<TournamentMatchEloChange> eloChanges;
  final VoidCallback? onEditBestPerformances;

  @override
  Widget build(BuildContext context) {
    final match = entry.match;
    final home = match.isKratzer
        ? match.participantLabel
        : match.homePlayer?.name ?? 'Noch offen';
    final away = match.isKratzer ? '' : match.awayPlayer?.name ?? 'Noch offen';
    final score = match.isAnnulled
        ? 'Annulliert'
        : match.hasResult
        ? match.scoreLabel
        : 'Noch nicht gespielt';
    final highlightHome = match.isKratzer
        ? match.players.contains(highlightPlayer)
        : highlightPlayer?.name == home;
    final highlightAway = highlightPlayer?.name == away;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${entry.stageName} · ${entry.roundName}',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 6),
            Text(
              match.isKratzer ? '$home · $score' : '$home  $score  $away',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            if (!match.isKratzer)
              for (final change in eloChanges)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: '${change.rankingName}: $home '),
                        _eloDeltaSpan(context, change.homeDelta),
                        const TextSpan(text: ' · '),
                        TextSpan(text: '$away '),
                        _eloDeltaSpan(context, change.awayDelta),
                      ],
                    ),
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
            if (!match.isKratzer && (highlightHome || highlightAway))
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  highlightHome
                      ? '$home spielte zuhause'
                      : '$away spielte auswärts',
                ),
              ),
            if (!match.isKratzer && onEditBestPerformances != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onEditBestPerformances,
                  icon: const Icon(Icons.military_tech_outlined),
                  label: Text(
                    entry.match.bestPerformances.isEmpty
                        ? 'Bestleistung erfassen'
                        : 'Bestleistungen bearbeiten (${entry.match.bestPerformances.length})',
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Future<Map<String, List<TournamentMatchEloChange>>> _loadTournamentEloChanges(
  CreatedTournament tournament,
) {
  if (!tournament.countsForRanking || tournament.rankingIds.isEmpty) {
    return Future.value(const {});
  }
  return TournamentMatchEloService().calculate(tournament);
}

List<TournamentMatchEloChange> _eloChangesForMatch(
  CreatedTournament tournament,
  GroupMatch match,
  Map<String, List<TournamentMatchEloChange>> changes,
) {
  final key = const LocalEloCalculator().matchKey(tournament, match);
  return key == null ? const [] : changes[key] ?? const [];
}

String _formatEloDelta(int? delta) {
  if (delta == null) return '—';
  return delta > 0 ? '+$delta Elo' : '$delta Elo';
}

TextSpan _eloDeltaSpan(BuildContext context, int? delta) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final color = delta == null || delta == 0
      ? Theme.of(context).colorScheme.onSurface
      : delta > 0
      ? isDark
            ? const Color(0xFF86EFAC)
            : const Color(0xFF0B6B45)
      : isDark
      ? const Color(0xFFEF9A9A)
      : const Color(0xFFC62828);
  return TextSpan(
    text: _formatEloDelta(delta),
    style: TextStyle(color: color, fontWeight: FontWeight.w600),
  );
}

class _EloChangesLoadError extends StatelessWidget {
  const _EloChangesLoadError();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(bottom: 12),
    child: Text('Ranglistenänderungen konnten nicht geladen werden.'),
  );
}

String _tournamentTypeLabel(CreatedTournament tournament) {
  if (tournament.leagueMatch != null) {
    return tournament.leagueMatch!.variant == LeagueMatchVariant.adjusted
        ? 'Angepasstes Liga-/Freundschaftsspiel'
        : 'Traditionelles Ligaspiel';
  }
  if (tournament.importedArchive != null) return 'Challonge-Turnier';
  if (tournament.isKratzerTournament) return 'Kratzer Turnier';
  if (tournament.countsForRanking && tournament.rankingIds.isNotEmpty) {
    return 'Ranglistenturnier';
  }
  return 'Normales Turnier';
}

class _ResultMatch {
  const _ResultMatch(this.stageName, this.match, this.roundName);
  final String stageName;
  final String roundName;
  final GroupMatch match;
}

List<_ResultMatch> _resultMatches(CreatedTournament tournament) => [
  for (final stage in tournament.runStages)
    if (stage is KnockoutTournamentRunStage)
      for (final match in stage.matches)
        _ResultMatch(stage.name, match, stageMatchName(stage, match))
    else if (stage is GroupTournamentRunStage)
      for (final group in stage.groups)
        for (final match in <GroupMatch>{
          ...group.matches,
          ...group.knockoutRounds.expand((round) => round),
          ...group.placementMatches,
        })
          _ResultMatch(
            '${stage.name} · ${group.name}',
            match,
            stageMatchName(stage, match),
          ),
];

int _playerScratches(CreatedTournament tournament, TournamentPlayer player) {
  for (final stage in tournament.runStages) {
    if (stage is KnockoutTournamentRunStage && stage.isKratzer) {
      final total = stage.scratchesFor(player);
      return total < 0 ? 0 : total;
    }
  }
  return player.kratzerStartingScratches;
}

int _totalKratzerScratches(CreatedTournament tournament) => tournament.runStages
    .whereType<KnockoutTournamentRunStage>()
    .where((stage) => stage.isKratzer)
    .fold<int>(
      0,
      (total, stage) =>
          total +
          stage.participants.fold<int>(
            0,
            (sum, player) =>
                sum +
                (stage.scratchesFor(player) - player.kratzerStartingScratches)
                    .clamp(0, 1 << 30)
                    .toInt(),
          ),
    );

class _TournamentResultSummary {
  _TournamentResultSummary({
    required this.ranking,
    required this.matchCount,
    required this.legCount,
    required this.playerCount,
    required this.rankingHint,
    required this.unresolvedFinalRankingTies,
  });

  final List<_PlayerResultStats> ranking;
  final int matchCount;
  final int legCount;
  final int playerCount;
  final String rankingHint;
  final List<List<TournamentPlayer>> unresolvedFinalRankingTies;

  int get maxLegs =>
      ranking.fold(0, (max, item) => item.legsFor > max ? item.legsFor : max);

  factory _TournamentResultSummary.fromTournament(
    CreatedTournament tournament,
  ) {
    final stats = {
      for (final player in tournament.players)
        player.name: _PlayerResultStats(player),
    };
    var matchCount = 0;
    var legCount = 0;

    for (final stage in tournament.runStages) {
      for (final match in _matchesFor(stage)) {
        if (!match.hasResult || match.manualScratchAdjustment != 0) continue;
        matchCount++;
        if (match.isKratzer) continue;
        final home = match.homePlayer!;
        final away = match.awayPlayer!;
        final homeStats = stats.putIfAbsent(
          home.name,
          () => _PlayerResultStats(home),
        );
        final awayStats = stats.putIfAbsent(
          away.name,
          () => _PlayerResultStats(away),
        );
        final homeLegs = match.homeLegs!;
        final awayLegs = match.awayLegs!;
        legCount += homeLegs + awayLegs;
        homeStats.legsFor += homeLegs;
        homeStats.legsAgainst += awayLegs;
        awayStats.legsFor += awayLegs;
        awayStats.legsAgainst += homeLegs;
        if (match.winner == match.homePlayer) {
          homeStats.wins++;
          awayStats.losses++;
        } else if (match.winner == match.awayPlayer) {
          awayStats.wins++;
          homeStats.losses++;
        }
      }
    }

    final finalStage = tournament.runStages.isEmpty
        ? null
        : tournament.runStages.last;
    final native = tournament.importedArchive?.usesNativeLogic == true;
    final runtime = native ? ProductionTournamentRuntime(tournament) : null;
    var finalStageRanking = finalStage is KnockoutTournamentRunStage
        ? PlacementEngine.applyRanking(
            runtime?.ranking(finalStage, const []) ??
                _knockoutRanking(finalStage),
            finalStage.placementMatches,
          )
        : native &&
              finalStage is GroupTournamentRunStage &&
              finalStage.groups.length == 1
        ? runtime!
              .standings(finalStage.groups.single, finalStage.tieBreakers)
              .map((s) => s.player)
              .toList()
        : finalStage is GroupTournamentRunStage && finalStage.groups.length == 1
        ? const GroupStandingsEngine()
              .calculate(
                finalStage.groups.single,
                finalStage.tieBreakers,
                tournament: tournament,
              )
              .map((standing) => standing.player)
              .toList()
        : const <TournamentPlayer>[];
    var unresolvedFinalRankingTies = <List<TournamentPlayer>>[];
    if (finalStage is KnockoutTournamentRunStage) {
      final tieResolution = _knockoutRankingTies(finalStage, finalStageRanking);
      finalStageRanking = _applyFinalRankingOrder(
        tieResolution.ranking,
        tieResolution.unresolved,
        finalRankingOrderFor(
          tournament,
          tournament.runStages.length - 1,
          finalStage,
        ),
      );
      unresolvedFinalRankingTies = tieResolution.unresolved.where((tie) {
        final order = finalRankingOrderFor(
          tournament,
          tournament.runStages.length - 1,
          finalStage,
        );
        return !tie.every(
          (player) => order.contains(player.tournamentIdentity),
        );
      }).toList();
    }
    final ranking = <_PlayerResultStats>[];
    for (final player in finalStageRanking) {
      final entry = stats[player.name];
      if (entry != null) ranking.add(entry);
    }
    final remaining =
        stats.values.where((entry) => !ranking.contains(entry)).toList()
          ..sort(_compareStats);
    ranking.addAll(remaining);

    return _TournamentResultSummary(
      ranking: ranking,
      matchCount: matchCount,
      legCount: legCount,
      playerCount: tournament.players.length,
      unresolvedFinalRankingTies: unresolvedFinalRankingTies,
      rankingHint: finalStage is KnockoutTournamentRunStage
          ? 'Die Platzierung folgt dem finalen KO-Baum; die Balken zeigen gewonnene Legs im gesamten Turnier.'
          : finalStage is GroupTournamentRunStage &&
                finalStage.groups.length == 1
          ? 'Die Platzierung folgt den Tie-Breaker-Einstellungen der finalen Gruppenphase.'
          : 'Die Platzierung folgt den Gesamtwerten aus allen eingetragenen Spielen.',
    );
  }

  static int _compareStats(_PlayerResultStats a, _PlayerResultStats b) {
    final wins = b.wins.compareTo(a.wins);
    if (wins != 0) return wins;
    final difference = b.legDifference.compareTo(a.legDifference);
    if (difference != 0) return difference;
    final legs = b.legsFor.compareTo(a.legsFor);
    if (legs != 0) return legs;
    return a.player.name.compareTo(b.player.name);
  }

  static String finalRankingFingerprint(TournamentRunStage stage) {
    final stageJson = switch (stage) {
      GroupTournamentRunStage groupStage => groupStage.toJson(),
      KnockoutTournamentRunStage knockoutStage => knockoutStage.toJson(),
      _ => const <String, dynamic>{},
    };
    return sha256.convert(utf8.encode(jsonEncode(stageJson))).toString();
  }

  static List<String> finalRankingOrderFor(
    CreatedTournament tournament,
    int stageIndex,
    TournamentRunStage stage,
  ) {
    final fingerprint = finalRankingFingerprint(stage);
    for (
      var index = tournament.qualificationDecisionLog.length - 1;
      index >= 0;
      index--
    ) {
      final record = tournament.qualificationDecisionLog[index];
      if (record.stageIndex == stageIndex &&
          record.action == 'general_final_rank' &&
          record.sourceFingerprint == fingerprint) {
        return record.resolvedOrder;
      }
    }
    return const [];
  }

  static ({
    List<TournamentPlayer> ranking,
    List<List<TournamentPlayer>> unresolved,
  })
  _knockoutRankingTies(
    KnockoutTournamentRunStage stage,
    List<TournamentPlayer> baseRanking,
  ) {
    if (stage.isKratzer) {
      final groups = <int, List<TournamentPlayer>>{};
      for (final player in stage.participants) {
        groups
            .putIfAbsent(stage.livesRemainingFor(player), () => [])
            .add(player);
      }
      return (
        ranking: baseRanking,
        unresolved: groups.values.where((group) => group.length > 1).toList(),
      );
    }

    final losses = <String, int>{};
    final lastRound = <String, int>{};
    final playersById = <String, TournamentPlayer>{};
    for (final match in stage.rounds.expand((round) => round)) {
      if (!match.hasResult) continue;
      final home = match.homePlayer;
      final away = match.awayPlayer;
      if (home != null) playersById[home.tournamentIdentity] = home;
      if (away != null) playersById[away.tournamentIdentity] = away;
      final winner = match.winner;
      final loser = match.loser;
      if (winner != null) lastRound[winner.tournamentIdentity] = match.round;
      if (loser != null) {
        final id = loser.tournamentIdentity;
        losses[id] = (losses[id] ?? 0) + 1;
        lastRound[id] = match.round;
      }
    }

    final finalMatch =
        stage.rounds.isNotEmpty &&
            stage.rounds.last.length == 1 &&
            stage.rounds.last.single.hasResult
        ? stage.rounds.last.single
        : null;
    final decidedByPlacement = stage.placementMatches
        .where((match) => match.isResolved && match.placementRank != null)
        .expand(
          (match) => [
            if (match.homePlayer != null) match.homePlayer!,
            if (match.awayPlayer != null) match.awayPlayer!,
          ],
        )
        .map((player) => player.tournamentIdentity)
        .toSet();
    final finalists = {
      if (finalMatch?.homePlayer != null)
        finalMatch!.homePlayer!.tournamentIdentity,
      if (finalMatch?.awayPlayer != null)
        finalMatch!.awayPlayer!.tournamentIdentity,
    };
    final cohorts = <String, List<TournamentPlayer>>{};
    for (final entry in playersById.entries) {
      final id = entry.key;
      if (finalists.contains(id) ||
          decidedByPlacement.contains(id) ||
          (losses[id] ?? 0) < stage.eliminationLossLimit) {
        continue;
      }
      final key = '${losses[id]}|${lastRound[id] ?? 0}';
      cohorts.putIfAbsent(key, () => []).add(entry.value);
    }

    final ranking = List<TournamentPlayer>.of(baseRanking);
    final unresolved = <List<TournamentPlayer>>[];
    for (final cohort in cohorts.values.where((group) => group.length > 1)) {
      final deciderResults = _finalRankingDeciderResults(stage, cohort);
      if (deciderResults.isEmpty) {
        unresolved.add(cohort);
        continue;
      }
      final ordered = [...cohort]
        ..sort((a, b) {
          final aStats = deciderResults[a.tournamentIdentity]!;
          final bStats = deciderResults[b.tournamentIdentity]!;
          final points = bStats.$1.compareTo(aStats.$1);
          if (points != 0) return points;
          final legDifference = bStats.$2.compareTo(aStats.$2);
          if (legDifference != 0) return legDifference;
          final legsFor = bStats.$3.compareTo(aStats.$3);
          if (legsFor != 0) return legsFor;
          return a.name.compareTo(b.name);
        });
      var start = 0;
      while (start < ordered.length) {
        var end = start + 1;
        while (end < ordered.length &&
            deciderResults[ordered[start].tournamentIdentity] ==
                deciderResults[ordered[end].tournamentIdentity]) {
          end++;
        }
        if (end - start > 1) unresolved.add(ordered.sublist(start, end));
        start = end;
      }
      _replaceRankingPositions(ranking, cohort, ordered);
    }
    return (ranking: ranking, unresolved: unresolved);
  }

  static Map<String, (int, int, int)> _finalRankingDeciderResults(
    KnockoutTournamentRunStage stage,
    List<TournamentPlayer> participants,
  ) {
    const label = 'Allgemeines Stechen · Endplatz';
    final ids = participants.map((player) => player.tournamentIdentity).toSet();
    final points = <String, int>{for (final id in ids) id: 0};
    final legsFor = <String, int>{for (final id in ids) id: 0};
    final legsAgainst = <String, int>{for (final id in ids) id: 0};
    var hasMatches = false;
    for (final match in stage.placementMatches.where(
      (match) => match.isDecider && match.label == label,
    )) {
      final home = match.homePlayer;
      final away = match.awayPlayer;
      if (home == null ||
          away == null ||
          !ids.contains(home.tournamentIdentity) ||
          !ids.contains(away.tournamentIdentity)) {
        continue;
      }
      hasMatches = true;
      if (!match.hasResult) return const {};
      final homeId = home.tournamentIdentity;
      final awayId = away.tournamentIdentity;
      final homeLegs = match.homeLegs ?? 0;
      final awayLegs = match.awayLegs ?? 0;
      legsFor[homeId] = legsFor[homeId]! + homeLegs;
      legsAgainst[homeId] = legsAgainst[homeId]! + awayLegs;
      legsFor[awayId] = legsFor[awayId]! + awayLegs;
      legsAgainst[awayId] = legsAgainst[awayId]! + homeLegs;
      if (match.winner == home) {
        points[homeId] = points[homeId]! + 3;
      } else if (match.winner == away) {
        points[awayId] = points[awayId]! + 3;
      } else {
        points[homeId] = points[homeId]! + 1;
        points[awayId] = points[awayId]! + 1;
      }
    }
    if (!hasMatches) return const {};
    for (var first = 0; first < participants.length; first++) {
      for (var second = first + 1; second < participants.length; second++) {
        final a = participants[first];
        final b = participants[second];
        if (!stage.placementMatches.any(
          (match) =>
              match.isDecider &&
              match.label == label &&
              ((match.homePlayer == a && match.awayPlayer == b) ||
                  (match.homePlayer == b && match.awayPlayer == a)) &&
              match.hasResult,
        )) {
          return const {};
        }
      }
    }
    return {
      for (final id in ids)
        id: (points[id]!, legsFor[id]! - legsAgainst[id]!, legsFor[id]!),
    };
  }

  static void _replaceRankingPositions(
    List<TournamentPlayer> ranking,
    List<TournamentPlayer> cohort,
    List<TournamentPlayer> ordered,
  ) {
    final ids = cohort.map((player) => player.tournamentIdentity).toSet();
    final positions = [
      for (var index = 0; index < ranking.length; index++)
        if (ids.contains(ranking[index].tournamentIdentity)) index,
    ];
    for (
      var index = 0;
      index < positions.length && index < ordered.length;
      index++
    ) {
      ranking[positions[index]] = ordered[index];
    }
  }

  static List<TournamentPlayer> _applyFinalRankingOrder(
    List<TournamentPlayer> ranking,
    List<List<TournamentPlayer>> ties,
    List<String> resolvedOrder,
  ) {
    final ordered = [...ranking];
    for (final tie in ties) {
      final tieIds = tie.map((player) => player.tournamentIdentity).toSet();
      if (!tieIds.every(resolvedOrder.contains)) continue;
      final tieOrder = [
        for (final id in resolvedOrder)
          for (final player in tie)
            if (player.tournamentIdentity == id) player,
      ];
      _replaceRankingPositions(ordered, tie, tieOrder);
    }
    return ordered;
  }

  static List<GroupMatch> _matchesFor(TournamentRunStage stage) {
    if (stage is KnockoutTournamentRunStage) return stage.matches;
    if (stage is GroupTournamentRunStage) {
      return [for (final group in stage.groups) ...group.matches];
    }
    return const [];
  }

  static List<TournamentPlayer> _knockoutRanking(
    KnockoutTournamentRunStage stage,
  ) {
    if (stage.isKratzer) {
      final players = [...stage.participants];
      players.sort((a, b) {
        final livesComparison = stage
            .livesRemainingFor(b)
            .compareTo(stage.livesRemainingFor(a));
        return livesComparison != 0
            ? livesComparison
            : a.name.compareTo(b.name);
      });
      return players;
    }

    final ranking = <TournamentPlayer>[];
    void add(TournamentPlayer? player) {
      if (player != null &&
          !ranking.any((entry) => entry.name == player.name)) {
        ranking.add(player);
      }
    }

    if (stage.eliminationLossLimit > 1) {
      final losses = <String, int>{};
      final lastRound = <String, int>{};
      final players = <TournamentPlayer>[];
      for (final round in stage.rounds) {
        for (final match in round) {
          addUnique(players, match.homePlayer);
          addUnique(players, match.awayPlayer);
          if (!match.hasResult) continue;
          final loser = match.loser;
          final winner = match.winner;
          if (loser != null) losses[loser.name] = (losses[loser.name] ?? 0) + 1;
          if (loser != null) lastRound[loser.name] = match.round;
          if (winner != null) lastRound[winner.name] = match.round;
        }
      }
      players.sort((a, b) {
        final lossComparison = (losses[a.name] ?? 0).compareTo(
          losses[b.name] ?? 0,
        );
        if (lossComparison != 0) return lossComparison;
        final roundComparison = (lastRound[b.name] ?? 0).compareTo(
          lastRound[a.name] ?? 0,
        );
        if (roundComparison != 0) return roundComparison;
        return a.name.compareTo(b.name);
      });
      if (stage.finalEndsTournament &&
          stage.rounds.isNotEmpty &&
          stage.rounds.last.length == 1 &&
          stage.rounds.last.single.hasResult) {
        final last = stage.rounds.last.single;
        players.removeWhere(
          (p) => p.name == last.winner?.name || p.name == last.loser?.name,
        );
        players.insertAll(0, [
          if (last.winner != null) last.winner!,
          if (last.loser != null) last.loser!,
        ]);
      }
      return PlacementEngine.applyRanking(players, stage.placementMatches);
    }

    if (stage.rounds.isNotEmpty) {
      final finalRound = stage.rounds.last;
      if (finalRound.length == 1) {
        add(finalRound.first.winner);
        add(finalRound.first.loser);
      } else {
        for (final match in finalRound) {
          add(match.winner);
        }
      }
      for (final match in stage.placementMatches.where(
        (match) => match.label == 'Spiel um Platz 3',
      )) {
        add(match.winner);
        add(match.loser);
      }
      for (
        var roundIndex = stage.rounds.length - 2;
        roundIndex >= 0;
        roundIndex--
      ) {
        for (final match in stage.rounds[roundIndex]) {
          add(match.loser);
        }
      }
    }
    return PlacementEngine.applyRanking(ranking, stage.placementMatches);
  }

  static void addUnique(
    List<TournamentPlayer> players,
    TournamentPlayer? player,
  ) {
    if (player != null && !players.any((entry) => entry.name == player.name)) {
      players.add(player);
    }
  }
}

class _PlayerResultStats {
  _PlayerResultStats(this.player);

  final TournamentPlayer player;
  int wins = 0;
  int losses = 0;
  int legsFor = 0;
  int legsAgainst = 0;

  int get legDifference => legsFor - legsAgainst;
}
