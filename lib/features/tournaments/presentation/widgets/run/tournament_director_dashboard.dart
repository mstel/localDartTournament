import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import '../../../../../app/app_theme.dart';
import '../../../../../shared/theme/tournament_display_palette.dart';
import '../../../application/order_of_play/order_of_play_controller.dart';
import '../../../../rankings/application/tournament_match_elo_service.dart';
import '../../../../rankings/domain/local_elo_calculator.dart';
import '../../../application/tournament_flow_priority.dart';
import '../../../domain/tournament_flow_priority_settings.dart';
import '../../../application/tournament_director_snapshot.dart';
import '../../../application/tournament_timing.dart';
import '../../../application/tournament_audio_announcement_service.dart';
import '../../../application/result_entry_performance_trace.dart';
import '../../../domain/tournament_models.dart';
import '../../../domain/director_schedule_modes.dart';
import 'tournament_timing_panel.dart';
import 'tournament_second_screen_view.dart';
import 'recommended_matches_table.dart';
import 'global_waitlist_panel.dart';
import 'recent_match_result_card.dart';
import 'kratzer_life_indicator.dart';
import '../../../../league/domain/league_match.dart';
import '../../../../league/presentation/league_overview.dart';

/// Embedded tournament controls for match scheduling and result entry.
class TournamentDirectorDashboard extends StatefulWidget {
  const TournamentDirectorDashboard({
    super.key,
    required this.tournament,
    required this.activeStage,
    required this.onChange,
    required this.onResult,
    required this.onBlock,
    this.directorModeEnabled = false,
    this.showBoardNumber,
    this.onStartOnBoard,
    this.onResetMatch,
    this.onMoveRunningMatch,
    this.onDeferScheduleMatch,
    this.onPromoteScheduleMatch,
    this.onChooseSchedulePosition,
    this.onReorderScheduleMatch,
    this.onOpenMatch,
    this.onStartClock,
    this.onPauseClock,
    this.onEditTimes,
    this.onResetClock,
    this.onChangeTournamentDate,
    this.onShiftMatchDates,
    this.saveError,
    this.canOperate = true,
    this.onCompleteStage,
    this.onCreateKratzerEncounters,
    this.onAutomaticallyCreateKratzerEncounters,
    this.onFinishEarly,
    this.canCompleteStage = false,
    this.isLastStage = false,
    this.onReopenPreviousStage,
    this.canReopenPreviousStage = false,
    this.onResetCurrentStage,
    this.canResetCurrentStage = false,
    // Callback plumbing for the parent session's undo feature. No undo UI is
    // rendered here; the live ticker is owned by that session.
    this.onUndoLastMatch,
    this.canUndoLastMatch = false,
    this.simulationControls,
    this.onRecomputeSchedule,
    this.onEditFixedSchedulePerBoard,
    this.onEditFixedScheduleOverall,
    this.onShowStandings,
    this.phaseActions,
    this.isSimulationMode = false,
    this.canStartSimulationMatch,
  });
  final CreatedTournament tournament;
  final int activeStage;
  final Future<void> Function() onChange;
  final Future<void> Function(GroupMatch) onResult;
  final Future<void> Function(int) onBlock;
  final bool directorModeEnabled;
  final bool? showBoardNumber;
  final Future<void> Function(int board, {GroupMatch? match})? onStartOnBoard;
  final Future<void> Function(GroupMatch match)? onResetMatch;
  final Future<void> Function(GroupMatch match, int board)? onMoveRunningMatch;
  final Future<void> Function(GroupMatch match)? onDeferScheduleMatch;
  final Future<void> Function(GroupMatch match)? onPromoteScheduleMatch;
  final Future<void> Function(GroupMatch match)? onChooseSchedulePosition;
  final Future<void> Function(GroupMatch match, GroupMatch target)?
  onReorderScheduleMatch;
  final ValueChanged<GroupMatch>? onOpenMatch;
  final Future<void> Function()? onStartClock;
  final Future<void> Function()? onPauseClock;
  final Future<void> Function(DateTime? startedAt, DateTime? finishedAt)?
  onEditTimes;
  final Future<void> Function()? onResetClock;
  final ValueChanged<DateTime>? onChangeTournamentDate;
  final Future<int> Function(DateTime date)? onShiftMatchDates;
  final String? saveError;
  final bool canOperate;
  final VoidCallback? onCompleteStage;
  final Future<void> Function()? onCreateKratzerEncounters;
  final Future<void> Function()? onAutomaticallyCreateKratzerEncounters;
  final VoidCallback? onFinishEarly;
  final bool canCompleteStage;
  final bool isLastStage;
  final VoidCallback? onReopenPreviousStage;
  final bool canReopenPreviousStage;
  final VoidCallback? onResetCurrentStage;
  final bool canResetCurrentStage;
  final Future<void> Function()? onUndoLastMatch;
  final bool canUndoLastMatch;
  final Widget? simulationControls;
  final VoidCallback? onRecomputeSchedule;
  final VoidCallback? onEditFixedSchedulePerBoard;
  final VoidCallback? onEditFixedScheduleOverall;
  final VoidCallback? onShowStandings;
  final Widget? phaseActions;
  final bool isSimulationMode;
  final bool Function(GroupMatch match, int board)? canStartSimulationMatch;
  @override
  State<TournamentDirectorDashboard> createState() =>
      _TournamentDirectorDashboardState();
}

class _TournamentDirectorDashboardState
    extends State<TournamentDirectorDashboard> {
  final _recentResultsController = ScrollController();
  bool _busy = false;
  String? _actionError;
  TournamentAudioAnnouncementService? _alertAudio;
  final Map<int, DateTime> _idleBoardSince = {};
  final Map<int, DateTime> _idleBoardLastAlert = {};
  Timer? _idleBoardTimer;
  List<String> _visibleNotices = const [];
  bool _hasObservedNotices = false;
  DateTime? _lastAlertAt;
  late Future<Map<String, List<TournamentMatchEloChange>>> _eloChanges;
  late String _eloInputFingerprint;

  TournamentAudioAnnouncementService get _audio =>
      _alertAudio ??= TournamentAudioAnnouncementService();

  TournamentDisplayColors get _palette =>
      TournamentDisplayPalette.forColorScheme(Theme.of(context).colorScheme);

  bool get _canRecomputeSchedule =>
      !widget.tournament.isKratzerTournament &&
      widget.tournament.directorPlayOrderMode == 'fixed_schedule' &&
      widget.onRecomputeSchedule != null;
  bool get _canEditFixedSchedule =>
      !widget.tournament.isKratzerTournament &&
      widget.tournament.directorPlayOrderMode == 'fixed_schedule' &&
      (widget.onEditFixedSchedulePerBoard != null ||
          widget.onEditFixedScheduleOverall != null);

  Widget _recomputeScheduleButton(String key) => OutlinedButton.icon(
    key: ValueKey(key),
    onPressed: widget.onRecomputeSchedule,
    icon: const Icon(Icons.replay_outlined),
    label: const Text('Spielplan neu berechnen'),
  );

  List<Widget> _fixedScheduleEditButtons(String suffix) => [
    if (widget.onEditFixedSchedulePerBoard != null)
      OutlinedButton.icon(
        key: ValueKey('edit-fixed-schedule-per-board-$suffix'),
        onPressed: widget.onEditFixedSchedulePerBoard,
        icon: const Icon(Icons.view_week_outlined),
        label: const Text('Spielplan je Board bearbeiten'),
      ),
    if (widget.onEditFixedScheduleOverall != null)
      OutlinedButton.icon(
        key: ValueKey('edit-fixed-schedule-overall-$suffix'),
        onPressed: widget.onEditFixedScheduleOverall,
        icon: const Icon(Icons.list_alt_outlined),
        label: const Text('Gesamten Spielplan bearbeiten'),
      ),
  ];

  Widget _fixedScheduleActions(String suffix) => Wrap(
    spacing: 12,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      if (_canRecomputeSchedule)
        _recomputeScheduleButton('recompute-fixed-schedule-$suffix'),
      ..._fixedScheduleEditButtons(suffix),
    ],
  );

  TournamentFlowPrioritySettings get _prioritySettings {
    final settings = widget.tournament.tournamentSettings;
    return TournamentFlowPrioritySettings(
      playerMatchDeficitThreshold: settings.playerMatchDeficitThreshold,
      groupMatchDeficitThreshold: settings.groupMatchDeficitThreshold,
      usePercentageForGroups: settings.usePercentageForGroups,
      enabled: settings.priorityHintsEnabled,
    );
  }

  @override
  void initState() {
    super.initState();
    _refreshEloChanges();
    _idleBoardTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _checkIdleBoardSound(),
    );
  }

  @override
  void didUpdateWidget(covariant TournamentDirectorDashboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final fingerprint = _eloFingerprint(widget.tournament);
    if (fingerprint != _eloInputFingerprint) {
      _refreshEloChanges(fingerprint: fingerprint);
    }
    if (oldWidget.tournament.id != widget.tournament.id ||
        oldWidget.activeStage != widget.activeStage) {
      _idleBoardSince.clear();
      _idleBoardLastAlert.clear();
      _visibleNotices = const [];
      _hasObservedNotices = false;
    }
  }

  String _displayGroupLabel(String? groupKey) {
    if (groupKey == null || groupKey.trim().isEmpty) return '';
    final cleaned = groupKey.trim();
    final separatorIndex = cleaned.indexOf(':');
    if (separatorIndex >= 0) {
      final prefix = cleaned.substring(0, separatorIndex).trim();
      if (prefix.isNotEmpty && int.tryParse(prefix) != null) {
        final remainder = cleaned.substring(separatorIndex + 1).trim();
        if (remainder.isNotEmpty) return remainder;
      }
    }
    return cleaned;
  }

  void _refreshEloChanges({String? fingerprint}) {
    _eloInputFingerprint = fingerprint ?? _eloFingerprint(widget.tournament);
    _eloChanges = TournamentMatchEloService().calculate(widget.tournament);
  }

  String _eloFingerprint(CreatedTournament tournament) {
    final matches = <GroupMatch>[];
    for (final stage in tournament.runStages) {
      if (stage is KnockoutTournamentRunStage) {
        matches.addAll(stage.matches);
      } else if (stage is GroupTournamentRunStage) {
        for (final group in stage.groups) {
          matches
            ..addAll(group.matches)
            ..addAll(group.knockoutRounds.expand((round) => round))
            ..addAll(group.placementMatches);
        }
      }
    }
    return jsonEncode([
      tournament.id,
      tournament.name,
      tournament.createdAt.toIso8601String(),
      tournament.tournamentDate?.toIso8601String(),
      tournament.startedAt?.toIso8601String(),
      tournament.finishedAt?.toIso8601String(),
      tournament.countsForRanking,
      tournament.rankingIds,
      tournament.withdrawals.map((withdrawal) => withdrawal.toJson()).toList(),
      for (final match in matches)
        [
          match.homePlayer?.profileId,
          match.homePlayer?.name,
          match.awayPlayer?.profileId,
          match.awayPlayer?.name,
          match.homeScore,
          match.awayScore,
          match.isAnnulled,
          match.startedAt?.toIso8601String(),
          match.finishedAt?.toIso8601String(),
        ],
    ]);
  }

  void _observeNotices(List<String> notices) {
    final previous = _visibleNotices.toSet();
    final current = notices.toSet();
    final newlyVisible = current.difference(previous);
    _visibleNotices = notices;
    if (!_hasObservedNotices) {
      _hasObservedNotices = true;
      return;
    }
    if (newlyVisible.isEmpty ||
        !widget.tournament.tournamentSettings.announceHintsAudibly) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          widget.tournament.tournamentSettings.announceHintsAudibly &&
          newlyVisible.any(_visibleNotices.contains)) {
        _playAlert();
      }
    });
  }

  void _checkIdleBoardSound() {
    if (!mounted) return;
    final settings = widget.tournament.tournamentSettings;
    if (!widget.directorModeEnabled || !settings.idleBoardSoundEnabled) {
      _idleBoardSince.clear();
      _idleBoardLastAlert.clear();
      return;
    }
    final snapshot = TournamentDirectorSnapshot(
      widget.tournament,
      widget.activeStage,
    );
    final hasPlayableMatches = snapshot.ready.any(snapshot.canStart);
    final freeBoards = hasPlayableMatches
        ? snapshot.freeBoards.toSet()
        : <int>{};
    final now = DateTime.now();
    _idleBoardSince.removeWhere((board, _) => !freeBoards.contains(board));
    _idleBoardLastAlert.removeWhere((board, _) => !freeBoards.contains(board));
    for (final board in freeBoards) {
      final lastBoardMatch = snapshot.entries
          .map((entry) => entry.match)
          .where(
            (match) =>
                match.boardNumber == board &&
                match.finishedAt != null &&
                !match.isAnnulled,
          )
          .map((match) => match.finishedAt!)
          .fold<DateTime?>(null, (latest, finishedAt) {
            if (latest == null || finishedAt.isAfter(latest)) {
              return finishedAt;
            }
            return latest;
          });
      final tournamentStart = widget.tournament.startedAt ?? now;
      final inferredSince =
          lastBoardMatch != null && lastBoardMatch.isAfter(tournamentStart)
          ? lastBoardMatch
          : tournamentStart;
      _idleBoardSince.putIfAbsent(board, () => inferredSince);
    }
    final dueBoards = freeBoards.where((board) {
      final since = _idleBoardSince[board]!;
      final firstAlertAt = since.add(
        Duration(minutes: settings.idleBoardSoundStartMinutes),
      );
      final lastAlert = _idleBoardLastAlert[board];
      return lastAlert == null
          ? !now.isBefore(firstAlertAt)
          : now.difference(lastAlert) >=
                Duration(minutes: settings.idleBoardSoundRepeatMinutes);
    }).toList();
    if (dueBoards.isEmpty) return;
    for (final board in dueBoards) {
      _idleBoardLastAlert[board] = now;
      final elapsed = now.difference(_idleBoardSince[board]!);
      unawaited(
        _audio.speakGerman(
          '${widget.tournament.boardDisplayName(board)} seit '
          '${elapsed.inMinutes} Minuten frei',
        ),
      );
    }
  }

  void _playAlert() {
    final now = DateTime.now();
    if (_lastAlertAt != null &&
        now.difference(_lastAlertAt!) < const Duration(seconds: 2)) {
      return;
    }
    _lastAlertAt = now;
    unawaited(_audio.playAlert());
  }

  @override
  void dispose() {
    _idleBoardTimer?.cancel();
    final alertAudio = _alertAudio;
    if (alertAudio != null) unawaited(alertAudio.dispose());
    _recentResultsController.dispose();
    super.dispose();
  }

  Future<void> _act(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted) {
        setState(
          () => _actionError =
              'Aktion fehlgeschlagen. Verbindung und Berechtigung prüfen und erneut versuchen.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showScheduleMatchMenu(
    BuildContext context,
    Offset globalPosition,
    GroupMatch match,
  ) async {
    final overlay = Overlay.of(context).context.findRenderObject();
    if (overlay is! RenderBox) return;
    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 0, 0),
        Offset.zero & overlay.size,
      ),
      items: const [
        PopupMenuItem(value: 'position', child: Text('Reihenfolge ändern …')),
        PopupMenuItem(value: 'promote', child: Text('Partie vorziehen')),
        PopupMenuItem(
          value: 'defer',
          child: Text('Vorübergehend überspringen'),
        ),
      ],
    );
    if (!context.mounted || action == null) return;
    final callback = switch (action) {
      'promote' => widget.onPromoteScheduleMatch,
      'position' => widget.onChooseSchedulePosition,
      'defer' => widget.onDeferScheduleMatch,
      _ => null,
    };
    if (callback != null) unawaited(_act(() => callback(match)));
  }

  bool _hasNextKnockoutStage(CreatedTournament tournament) {
    if (widget.activeStage < 0 ||
        widget.activeStage >= tournament.runStages.length ||
        tournament.runStages[widget.activeStage]
            is KnockoutTournamentRunStage) {
      return false;
    }
    return tournament.runStages
        .skip(widget.activeStage + 1)
        .any((stage) => stage is KnockoutTournamentRunStage);
  }

  Widget _box(List<Widget> children) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );

  Widget _button(
    String label,
    VoidCallback? action, {
    IconData icon = Icons.arrow_forward,
  }) => OutlinedButton.icon(
    style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
    onPressed: _busy ? null : action,
    icon: Icon(icon),
    label: Text(label),
  );
  bool get _showBoardNumber =>
      widget.showBoardNumber ?? widget.directorModeEnabled;

  /// Fixed + global: the board is freely selectable, so schedule tiles must
  /// not claim a board by showing a board label.
  bool get _hideScheduleBoardLabels {
    final t = widget.tournament;
    return t.leagueMatch == null &&
        !t.isKratzerTournament &&
        t.directorModeEnabled &&
        t.directorPlayOrderMode == 'fixed_schedule' &&
        t.directorSchedulingStrategy == 'global';
  }

  int? _quickStartBoard(PlayEntry entry) {
    if ((!widget.canOperate && !widget.isSimulationMode) ||
        widget.tournament.completedStageIndexes.contains(widget.activeStage)) {
      return null;
    }
    final snapshot = TournamentDirectorSnapshot(
      widget.tournament,
      widget.activeStage,
    );
    if (!snapshot.schedule.planned.any(
      (assignment) => identical(assignment.entry.match, entry.match),
    )) {
      return null;
    }
    if (snapshot.schedule.blockingRunning.any(
      (running) => running.players.any(entry.players.contains),
    )) {
      return null;
    }
    if (_hideScheduleBoardLabels &&
        widget.tournament.directorPlayOrderMode == 'fixed_schedule') {
      for (final board in snapshot.freeBoards) {
        if (widget.isSimulationMode) {
          final canStart = widget.canStartSimulationMatch;
          if (canStart == null) return null;
          if (canStart(entry.match, board)) return board;
        } else {
          return board;
        }
      }
      return null;
    }
    final assignment = snapshot.schedule.planned
        .where((assignment) => identical(assignment.entry.match, entry.match))
        .firstOrNull;
    if (widget.isSimulationMode) {
      final canStart = widget.canStartSimulationMatch;
      if (canStart == null) return null;
      if (assignment != null && canStart(entry.match, assignment.board)) {
        return assignment.board;
      }
      for (final board in snapshot.freeBoards) {
        if (canStart(entry.match, board)) return board;
      }
      return null;
    }
    return assignment != null && snapshot.freeBoards.contains(assignment.board)
        ? assignment.board
        : null;
  }

  Future<void> _chooseMatchForBoard(
    int board,
    TournamentDirectorSnapshot state,
  ) async {
    final startOnBoard = widget.onStartOnBoard;
    if (startOnBoard == null ||
        (!widget.canOperate && !widget.isSimulationMode) ||
        widget.tournament.completedStageIndexes.contains(widget.activeStage)) {
      return;
    }
    final choices = state
        .selectableForBoard(board)
        .where(
          (assignment) =>
              !widget.isSimulationMode ||
              widget.canStartSimulationMatch?.call(
                    assignment.entry.match,
                    board,
                  ) ==
                  true,
        )
        .toList();
    if (choices.isEmpty) return;

    final match = await showDialog<GroupMatch>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Partie für ${widget.tournament.boardDisplayName(board)} auswählen',
        ),
        content: SizedBox(
          width: 440,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.65,
            ),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: choices.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final assignment = choices[index];
                final entry = assignment.entry;
                return ListTile(
                  title: Text(entry.match.participantShortLabel),
                  subtitle: Text(
                    '${entry.origin} · Warteschritt ${assignment.block + 1}',
                  ),
                  onTap: () => Navigator.of(context).pop(entry.match),
                );
              },
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Abbrechen'),
          ),
        ],
      ),
    );
    if (match == null || !mounted) return;
    await startOnBoard(board, match: match);
  }

  /// Board-Auswahl für eine bereits laufende Partie. Freie Boards verschieben
  /// die Partie, belegte Boards tauschen sie mit der dort laufenden Partie.
  Future<void> _chooseBoardForRunningMatch(
    GroupMatch match,
    TournamentDirectorSnapshot state,
  ) async {
    final moveRunningMatch = widget.onMoveRunningMatch;
    if (moveRunningMatch == null ||
        !widget.canOperate ||
        widget.tournament.completedStageIndexes.contains(widget.activeStage) ||
        !mounted) {
      return;
    }
    final currentBoard = match.boardNumber;
    if (currentBoard == null) return;

    final options = <({int board, String label})>[
      for (final board in state.freeBoards)
        if (board != currentBoard)
          (
            board: board,
            label:
                'Auf ${widget.tournament.boardDisplayName(board)} verschieben',
          ),
      for (final entry in state.schedule.blockingRunning)
        if (!identical(entry.match, match) &&
            entry.match.boardNumber != null &&
            entry.match.boardNumber != currentBoard &&
            !widget.tournament.blockedBoards.contains(entry.match.boardNumber))
          (
            board: entry.match.boardNumber!,
            label:
                'Mit ${entry.match.participantShortLabel} auf '
                '${widget.tournament.boardDisplayName(entry.match.boardNumber!)} tauschen',
          ),
    ]..sort((a, b) => a.board.compareTo(b.board));
    if (options.isEmpty) return;

    final board = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Board für ${match.participantShortLabel} wählen'),
        content: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 400,
            maxHeight: MediaQuery.sizeOf(context).height * 0.65,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var index = 0; index < options.length; index++) ...[
                  if (index > 0) const Divider(height: 1),
                  ListTile(
                    title: Text(options[index].label, maxLines: 2),
                    onTap: () =>
                        Navigator.of(context).pop(options[index].board),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Abbrechen'),
          ),
        ],
      ),
    );
    if (board == null || !mounted || board == currentBoard) return;
    await moveRunningMatch(match, board);
  }

  Future<void> _setGlobalWaitlistCount(int count) async {
    if (count == widget.tournament.directorGlobalWaitlist.fixedCount) return;
    final previous = widget.tournament.directorGlobalWaitlist.copy();
    final snapshot = TournamentDirectorSnapshot(
      widget.tournament,
      widget.activeStage,
    );
    setState(() {
      widget.tournament.directorGlobalWaitlist.fixedCount = count;
      const controller = OrderOfPlayController();
      controller.initializeGlobalWaitlist(
        widget.tournament,
        widget.activeStage,
        allEntries: snapshot.entries,
        schedule: snapshot.schedule,
        isPreviewable: snapshot.isPreviewableMatch,
      );
    });
    try {
      await widget.onChange();
    } catch (_) {
      if (mounted) {
        setState(() {
          widget.tournament.directorGlobalWaitlist = previous;
          const controller = OrderOfPlayController();
          controller.initializeGlobalWaitlist(
            widget.tournament,
            widget.activeStage,
            allEntries: snapshot.entries,
            schedule: snapshot.schedule,
            isPreviewable: snapshot.isPreviewableMatch,
          );
        });
      } else {
        widget.tournament.directorGlobalWaitlist = previous;
      }
      rethrow;
    }
  }

  Widget _matchQueue(
    String title,
    List<PlayEntry> entries, {
    required String emptyMessage,
    bool showResult = false,
    int? maxColumns,
    Set<GroupMatch> prioritizedMatches = const {},
    Set<GroupMatch> lockedMatches = const {},
    Map<GroupMatch, int> plannedBoards = const {},
    bool hideBoardLabels = false,
    bool showTitle = true,
    VoidCallback? onUndoLastMatch,
    List<Widget> extraContent = const [],
  }) => _box([
    if (showTitle)
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          if (title == 'Spielplan' &&
              widget.tournament.fixedScheduleManuallyAdjusted)
            Text(
              'Manuell angepasst',
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          if (title == 'Spielplan' &&
              (_canRecomputeSchedule || _canEditFixedSchedule))
            _fixedScheduleActions('queue'),
          if (onUndoLastMatch != null && entries.isNotEmpty)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: const ValueKey('director-recent-results-undo-last-match'),
                onPressed: onUndoLastMatch,
                icon: const Icon(Icons.undo, size: 18),
                label: const Text('Letzte Partie rückgängig'),
              ),
            ),
        ],
      ),
    if (showTitle) const SizedBox(height: 8),
    if (entries.isEmpty)
      Text(emptyMessage)
    else
      LayoutBuilder(
        builder: (context, constraints) {
          if (showResult) {
            return FutureBuilder<Map<String, List<TournamentMatchEloChange>>>(
              future: _eloChanges,
              builder: (context, snapshot) => SizedBox(
                key: const ValueKey('director-recent-results-scroll'),
                height: 132,
                child: Scrollbar(
                  controller: _recentResultsController,
                  thumbVisibility: entries.length > 2,
                  child: ListView.separated(
                    controller: _recentResultsController,
                    padding: EdgeInsets.zero,
                    itemCount: entries.length,
                    separatorBuilder: (context, index) =>
                        Divider(height: 1, color: _palette.border),
                    itemBuilder: (context, index) => ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 66),
                      child: _recentMatchLogEntry(
                        entries[index].match,
                        snapshot.data,
                        eloError: snapshot.hasError
                            ? 'Ranglistenänderungen konnten nicht geladen werden.'
                            : null,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }
          final columns = maxColumns == null
              ? constraints.maxWidth >= 1100
                    ? 6
                    : constraints.maxWidth >= 700
                    ? 3
                    : 1
              : ((constraints.maxWidth + 8) / 228).floor().clamp(1, maxColumns);
          final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
          final canReorder =
              title == 'Spielplan' &&
              !widget.tournament.isKratzerTournament &&
              widget.tournament.directorPlayOrderMode == 'fixed_schedule' &&
              (widget.onReorderScheduleMatch != null ||
                  widget.onDeferScheduleMatch != null ||
                  widget.onPromoteScheduleMatch != null ||
                  widget.onChooseSchedulePosition != null);
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in entries)
                if (canReorder && !lockedMatches.contains(entry.match))
                  DragTarget<GroupMatch>(
                    onWillAcceptWithDetails: (details) =>
                        !identical(details.data, entry.match) &&
                        !lockedMatches.contains(details.data),
                    onAcceptWithDetails: (details) => unawaited(
                      widget.onReorderScheduleMatch!(details.data, entry.match),
                    ),
                    builder: (context, candidates, rejected) => _queueTile(
                      entry,
                      width: width,
                      showResult: showResult,
                      isPriority: prioritizedMatches.contains(entry.match),
                      plannedBoard: plannedBoards[entry.match],
                      showDragHandle: true,
                      hideBoardLabel: hideBoardLabels,
                    ),
                  )
                else
                  _queueTile(
                    entry,
                    width: width,
                    showResult: showResult,
                    isPriority: prioritizedMatches.contains(entry.match),
                    plannedBoard: plannedBoards[entry.match],
                    isRunning: lockedMatches.contains(entry.match),
                    hideBoardLabel: hideBoardLabels,
                  ),
            ],
          );
        },
      ),
    if (extraContent.isNotEmpty) ...[
      if (entries.isNotEmpty) const Divider(height: 24),
      ...extraContent,
    ],
  ]);

  List<Widget> _kratzerEncounterButtons(String suffix) => [
    if (widget.onCreateKratzerEncounters != null)
      OutlinedButton.icon(
        key: ValueKey('kratzer-create-encounters-$suffix'),
        onPressed: () => unawaited(widget.onCreateKratzerEncounters!()),
        icon: const Icon(Icons.groups_outlined),
        label: const Text('Neue Begegnungen erstellen'),
      ),
    if (widget.onAutomaticallyCreateKratzerEncounters != null)
      OutlinedButton.icon(
        key: ValueKey('kratzer-auto-pair-$suffix'),
        onPressed: () =>
            unawaited(widget.onAutomaticallyCreateKratzerEncounters!()),
        icon: const Icon(Icons.auto_awesome),
        label: const Text('Automatisch neu paaren'),
      ),
  ];

  Widget _recentMatchLogEntry(
    GroupMatch match,
    Map<String, List<TournamentMatchEloChange>>? changes, {
    String? eloError,
  }) {
    final matchKey = const LocalEloCalculator().matchKey(
      widget.tournament,
      match,
    );
    return RecentMatchResultLogEntry(
      key: ValueKey(
        'director-match-log-${match.round}-${match.participantLabel}',
      ),
      tournament: widget.tournament,
      match: match,
      eloChanges: matchKey == null
          ? const <TournamentMatchEloChange>[]
          : changes?[matchKey] ?? const <TournamentMatchEloChange>[],
      eloError: eloError,
      showBoardNumber: _showBoardNumber,
      onTap: widget.onOpenMatch == null
          ? null
          : () => widget.onOpenMatch!(match),
    );
  }

  Widget _queueTile(
    PlayEntry entry, {
    required double width,
    required bool showResult,
    required bool isPriority,
    int? plannedBoard,
    bool showDragHandle = false,
    bool isRunning = false,
    bool hideBoardLabel = false,
  }) {
    final match = entry.match;
    final startOnBoard = widget.onStartOnBoard;
    final quickStartBoard =
        widget.directorModeEnabled && !showResult && startOnBoard != null
        ? _quickStartBoard(entry)
        : null;
    if (showResult) {
      return FutureBuilder<Map<String, List<TournamentMatchEloChange>>>(
        future: _eloChanges,
        builder: (context, snapshot) {
          final matchKey = const LocalEloCalculator().matchKey(
            widget.tournament,
            match,
          );
          final changes = matchKey == null
              ? const <TournamentMatchEloChange>[]
              : snapshot.data?[matchKey] ?? const <TournamentMatchEloChange>[];
          return SizedBox(
            width: width,
            child: RecentMatchResultLogEntry(
              key: ValueKey(
                'director-match-tile-result-'
                '${match.round}-${match.participantLabel}',
              ),
              tournament: widget.tournament,
              match: match,
              eloChanges: changes,
              eloError: snapshot.hasError
                  ? 'Ranglistenänderungen konnten nicht geladen werden.'
                  : null,
              showBoardNumber: _showBoardNumber,
              onTap: widget.onOpenMatch == null
                  ? null
                  : () => widget.onOpenMatch!(match),
            ),
          );
        },
      );
    }
    final theme = Theme.of(context);
    return Container(
      key: ValueKey(
        'director-match-tile-${showResult ? 'result' : 'next'}-'
        '${match.round}-${match.participantLabel}',
      ),
      width: width,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isPriority ? _palette.cardEmphasis : _palette.card,
        border: Border.all(
          color: isRunning
              ? appAccentColor(context)
              : isPriority
              ? _palette.accent.withAlpha(180)
              : _palette.border.withAlpha(150),
          width: isRunning || isPriority ? 2 : 1,
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                showResult ? Icons.check_circle_outline : Icons.sports_score,
                size: 18,
                color: _palette.mutedText,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  showResult
                      ? entry.origin
                      : hideBoardLabel
                      ? isRunning
                            ? 'Läuft'
                            : 'Nächste Partie'
                      : _showBoardNumber
                      ? plannedBoard != null
                            ? widget.tournament.boardDisplayName(plannedBoard)
                            : match.boardNumber != null
                            ? widget.tournament.boardDisplayName(
                                match.boardNumber!,
                              )
                            : 'Wartet'
                      : 'Nächste Partie',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: _palette.mutedText,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isRunning)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    'aktiv',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: appAccentColor(context),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              if (isPriority)
                Tooltip(
                  message: 'Priorisierte Partie',
                  child: Text(
                    '!',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: _palette.accent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              if (quickStartBoard != null)
                Tooltip(
                  message:
                      'Partie auf ${widget.tournament.boardDisplayName(quickStartBoard)} starten',
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: () => _act(
                      () => startOnBoard!(quickStartBoard, match: match),
                    ),
                    child: const Text('Starten'),
                  ),
                ),
              if (showDragHandle && !isRunning)
                Draggable<GroupMatch>(
                  data: match,
                  feedback: Material(
                    elevation: 6,
                    child: Container(
                      width: 240,
                      padding: const EdgeInsets.all(12),
                      color: _palette.card,
                      child: Text(
                        match.participantShortLabel,
                        style: TextStyle(color: _palette.text),
                      ),
                    ),
                  ),
                  childWhenDragging: const SizedBox(width: 48, height: 48),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Builder(
                        builder: (handleContext) => GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onSecondaryTapDown: (details) {
                            if (widget.tournament.directorPlayOrderMode ==
                                    'dynamic' ||
                                widget.onDeferScheduleMatch == null ||
                                widget.onPromoteScheduleMatch == null ||
                                widget.onChooseSchedulePosition == null) {
                              return;
                            }
                            unawaited(
                              _showScheduleMatchMenu(
                                handleContext,
                                details.globalPosition,
                                match,
                              ),
                            );
                          },
                          onTap: () {
                            if (widget.tournament.directorPlayOrderMode ==
                                    'dynamic' ||
                                widget.onDeferScheduleMatch == null ||
                                widget.onPromoteScheduleMatch == null ||
                                widget.onChooseSchedulePosition == null) {
                              return;
                            }
                            final renderObject = handleContext
                                .findRenderObject();
                            if (renderObject is RenderBox) {
                              unawaited(
                                _showScheduleMatchMenu(
                                  handleContext,
                                  renderObject.localToGlobal(
                                    renderObject.size.bottomRight(Offset.zero),
                                  ),
                                  match,
                                ),
                              );
                            }
                          },
                          child: Tooltip(
                            message:
                                'Ziehen, um die Reihenfolge zu ändern; anklicken für weitere Aktionen',
                            child: Icon(
                              Icons.more_horiz,
                              size: 20,
                              color: _palette.mutedText,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Tooltip(
                  message: match.participantLabel,
                  child: Text(
                    match.participantLabel,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: _palette.text,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ResultEntryPerformanceTrace.measureSync(
    'director_dashboard_build',
    () => _build(context),
  );

  String _scheduleModeLabel() {
    final tournament = widget.tournament;
    final mode = tournament.directorPlayOrderMode;
    final playOrderLabel = DirectorScheduleModes.playOrderLabel(mode);
    if (mode == DirectorScheduleModes.dynamicMode) return playOrderLabel;
    final stageIndex = widget.activeStage;
    if (stageIndex < 0 ||
        stageIndex >= tournament.stages.length ||
        stageIndex >= tournament.runStages.length) {
      return playOrderLabel;
    }
    final stage = tournament.stages[stageIndex];
    final runStage = tournament.runStages[stageIndex];
    if (runStage is! GroupTournamentRunStage ||
        runStage.groups.length < 2 ||
        !DirectorScheduleModes.allowsGroupBoardAssignment(stage.type)) {
      return playOrderLabel;
    }
    final assignment = DirectorScheduleModes.strategyForStage(
      tournament.directorSchedulingStrategy,
      mode,
      stage.type,
    );
    return '$playOrderLabel · '
        '${DirectorScheduleModes.boardAssignmentLabel(assignment)}';
  }

  Widget _build(BuildContext context) {
    final t = widget.tournament;
    final effectiveDynamicOrder =
        t.isKratzerTournament || t.directorPlayOrderMode == 'dynamic';
    final isCustomLeague =
        t.leagueMatch?.variant == LeagueMatchVariant.adjusted;
    final state = TournamentDirectorSnapshot(t, widget.activeStage);
    final activeStageEntries = state.entries
        .where((entry) => entry.stageIndex == widget.activeStage)
        .toList();
    final active = activeStageEntries
        .where((entry) => entry.match.hasPlayers)
        .toList();
    final completed = activeStageEntries
        .where((entry) => entry.match.hasPlayers && entry.match.hasResult)
        .length;
    final totalCompleted = state.entries
        .where((entry) => entry.match.hasPlayers && entry.match.hasResult)
        .length;
    final waiting = state.schedule.waiting
        .where((e) => e.stageIndex == widget.activeStage && !e.match.isResolved)
        .length;
    final upcoming = state.schedule.planned
        .where(
          (assignment) =>
              assignment.entry.stageIndex == widget.activeStage &&
              assignment.entry.match.hasPlayers,
        )
        .toList();
    final directorPlan = activeStageEntries
        .where((entry) => entry.match.hasPlayers && !entry.match.isResolved)
        .toList();
    final displayedDirectorPlan = state.usesGlobalWaitlist
        ? state.globalWaitlist.queue
        : directorPlan;
    final runningMatches = state.schedule.running
        .map((entry) => entry.match)
        .toSet();
    final pendingMatches = directorPlan
        .map((entry) => entry.match)
        .where(state.isPreviewableMatch)
        .toList();
    final pendingOrder = {
      for (var index = 0; index < activeStageEntries.length; index++)
        activeStageEntries[index].match:
            activeStageEntries[index].match.fixedScheduleOrder ?? index,
    };
    final pendingMatchSet = pendingMatches.toSet();
    final flowPriority = TournamentFlowPriority.forStage(
      t.runStages[widget.activeStage],
      settings: _prioritySettings,
      tournament: t,
    );
    pendingMatches.sort((a, b) {
      if (!effectiveDynamicOrder) {
        return pendingOrder[a]!.compareTo(pendingOrder[b]!);
      }
      final aIsPriority = flowPriority.prioritizedMatches.contains(a);
      final bIsPriority = flowPriority.prioritizedMatches.contains(b);
      final priorityComparison = aIsPriority == bIsPriority
          ? 0
          : aIsPriority
          ? -1
          : 1;
      if (priorityComparison != 0) return priorityComparison;
      return pendingOrder[a]!.compareTo(pendingOrder[b]!);
    });
    if (!effectiveDynamicOrder) {
      directorPlan.sort((a, b) {
        final aRunning = runningMatches.contains(a.match);
        final bRunning = runningMatches.contains(b.match);
        if (aRunning != bRunning) return aRunning ? -1 : 1;
        return pendingOrder[a.match]!.compareTo(pendingOrder[b.match]!);
      });
    }
    final fixedGlobalSchedule =
        t.directorModeEnabled &&
        !t.isKratzerTournament &&
        t.directorPlayOrderMode == 'fixed_schedule' &&
        t.directorSchedulingStrategy == 'global';
    final fixedGlobalEntries = directorPlan
        .where(
          (entry) =>
              !runningMatches.contains(entry.match) &&
              state.isPreviewableMatch(entry.match),
        )
        .take(3)
        .toList();
    final boardAssignments = <int, List<BoardAssignment>>{
      for (var board = 1; board <= t.boardCount; board++)
        board: state.usesGlobalWaitlist
            ? state.suggestionsForBoard(board)
            : fixedGlobalSchedule
            ? [
                for (var index = 0; index < fixedGlobalEntries.length; index++)
                  BoardAssignment(fixedGlobalEntries[index], index, board),
              ]
            : state.suggestionsForBoard(board),
    };
    final mergedBoards = state
        .mergedGroupBoards()
        .values
        .expand((boards) => boards)
        .toSet();
    final boardCards = !widget.directorModeEnabled
        ? <Widget>[]
        : [
            for (var board = 1; board <= t.boardCount; board++)
              Builder(
                builder: (context) {
                  final running = state.runningOn(board);
                  final blocked = t.blockedBoards.contains(board);
                  final upcomingForBoard = boardAssignments[board]!;
                  final recommendation = state.recommendationForBoard(board);
                  final suggestion = recommendation?.next;
                  final alternative = recommendation?.alternative;
                  final boardSuggestions = <BoardAssignment>[];
                  if (suggestion != null) boardSuggestions.add(suggestion);
                  if (alternative != null &&
                      !boardSuggestions.any(
                        (item) => identical(
                          item.entry.match,
                          alternative.entry.match,
                        ),
                      )) {
                    boardSuggestions.add(alternative);
                  }
                  for (final assignment in upcomingForBoard) {
                    if (boardSuggestions.length >= 3) break;
                    if (!boardSuggestions.any(
                      (item) =>
                          identical(item.entry.match, assignment.entry.match),
                    )) {
                      boardSuggestions.add(assignment);
                    }
                  }
                  final label = running != null
                      ? 'Läuft'
                      : blocked
                      ? 'Gesperrt'
                      : state.usesGlobalWaitlist || suggestion != null
                      ? 'Frei'
                      : 'Reserve';
                  final accent = running != null
                      ? _palette.accent
                      : blocked
                      ? Theme.of(context).colorScheme.error
                      : state.usesGlobalWaitlist || suggestion != null
                      ? appAccentColor(context)
                      : _palette.mutedText;
                  final assignedGroups =
                      state.configuredGroupsByBoard()[board] ??
                            <String>{
                                  ?running?.groupKey,
                                  for (final assignment in upcomingForBoard)
                                    ?assignment.entry.groupKey,
                                }
                                .map(_displayGroupLabel)
                                .where((value) => value.isNotEmpty)
                                .toList()
                        ..sort();
                  return Container(
                    key: ValueKey('director-board-$board'),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _palette.card,
                      border: Border.all(
                        color: blocked
                            ? Theme.of(context).colorScheme.error.withAlpha(180)
                            : _palette.border,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              running != null
                                  ? Icons.sports_score
                                  : blocked
                                  ? Icons.block
                                  : Icons.dashboard_outlined,
                              size: 18,
                              color: accent,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                widget.tournament.boardDisplayName(board),
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          label,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: accent,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        if (widget.tournament.directorSchedulingStrategy ==
                                'group' &&
                            assignedGroups.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              assignedGroups.join(' · '),
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: _palette.mutedText),
                            ),
                          ),
                        if (running != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  running.match.participantShortLabel,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                if (widget.canOperate)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: LayoutBuilder(
                                      builder: (context, constraints) {
                                        final resultButton =
                                            OutlinedButton.icon(
                                              style: OutlinedButton.styleFrom(
                                                minimumSize: const Size(0, 48),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                    ),
                                              ),
                                              onPressed: () => _act(
                                                () => widget.onResult(
                                                  running.match,
                                                ),
                                              ),
                                              icon: const Icon(
                                                Icons.edit_note_rounded,
                                              ),
                                              label: const Text(
                                                'Ergebnis erfassen',
                                              ),
                                            );
                                        final resetButton =
                                            widget.onResetMatch == null
                                            ? null
                                            : OutlinedButton.icon(
                                                style: OutlinedButton.styleFrom(
                                                  minimumSize: const Size(
                                                    0,
                                                    48,
                                                  ),
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                      ),
                                                ),
                                                onPressed: () => _act(
                                                  () => widget.onResetMatch!(
                                                    running.match,
                                                  ),
                                                ),
                                                icon: const Icon(
                                                  Icons.refresh_rounded,
                                                ),
                                                label: const Text(
                                                  'Partie zurücksetzen',
                                                ),
                                              );
                                        final moveButton =
                                            widget.onMoveRunningMatch == null
                                            ? null
                                            : OutlinedButton.icon(
                                                style: OutlinedButton.styleFrom(
                                                  minimumSize: const Size(
                                                    0,
                                                    48,
                                                  ),
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                      ),
                                                ),
                                                onPressed: () => _act(
                                                  () =>
                                                      _chooseBoardForRunningMatch(
                                                        running.match,
                                                        state,
                                                      ),
                                                ),
                                                icon: const Icon(
                                                  Icons.swap_horiz_rounded,
                                                ),
                                                label: const Text(
                                                  'Board wechseln',
                                                ),
                                              );
                                        // Buttons umbrechen bei schmalen Boards
                                        // und langen deutschen Beschriftungen
                                        // statt Text zu verkleinern.
                                        return Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            SizedBox(
                                              width: constraints.maxWidth,
                                              child: resultButton,
                                            ),
                                            if (resetButton != null ||
                                                moveButton != null) ...[
                                              const SizedBox(height: 8),
                                              Row(
                                                children: [
                                                  if (resetButton != null)
                                                    Expanded(
                                                      child: resetButton,
                                                    ),
                                                  if (resetButton != null &&
                                                      moveButton != null)
                                                    const SizedBox(width: 8),
                                                  if (moveButton != null)
                                                    Expanded(child: moveButton),
                                                ],
                                              ),
                                            ],
                                          ],
                                        );
                                      },
                                    ),
                                  ),
                              ],
                            ),
                          )
                        else if (blocked)
                          const Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: Text('Für manuellen Betrieb gesperrt.'),
                          )
                        else if (suggestion != null)
                          const SizedBox.shrink(),
                        if (!blocked && boardSuggestions.isNotEmpty)
                          for (final assignment in boardSuggestions.take(3))
                            Builder(
                              builder: (context) {
                                final isPrimary = identical(
                                  assignment.entry.match,
                                  suggestion?.entry.match,
                                );
                                final prefix = assignment.isPlayabilityFallback
                                    ? 'Spielbare Alternative'
                                    : isPrimary
                                    ? 'Nächste Partie'
                                    : identical(
                                        assignment.entry.match,
                                        alternative?.entry.match,
                                      )
                                    ? 'Alternative'
                                    : 'Weitere';
                                final startEnabled = widget.isSimulationMode
                                    ? widget.canStartSimulationMatch?.call(
                                            assignment.entry.match,
                                            board,
                                          ) ==
                                          true
                                    : widget.canOperate &&
                                          state.canStart(assignment.entry);
                                final onStart = startEnabled
                                    ? () => _act(
                                        () => widget.onStartOnBoard!(
                                          board,
                                          match: assignment.entry.match,
                                        ),
                                      )
                                    : null;
                                return Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: isPrimary
                                      ? Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Text(
                                              prefix,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(
                                                    color: _palette.mutedText,
                                                  ),
                                            ),
                                            const SizedBox(height: 2),
                                            Tooltip(
                                              message: assignment
                                                  .entry
                                                  .match
                                                  .participantLabel,
                                              child: Text(
                                                assignment
                                                    .entry
                                                    .match
                                                    .participantShortLabel,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                              ),
                                            ),
                                            if (_prioritySettings.enabled &&
                                                effectiveDynamicOrder &&
                                                t.leagueMatch == null)
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                  top: 2,
                                                ),
                                                child: Text(
                                                  'Wenigste Spiele: ${state.fewestMatchesLabel(assignment.entry)}',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelSmall
                                                      ?.copyWith(
                                                        color:
                                                            _palette.mutedText,
                                                      ),
                                                ),
                                              ),
                                            if (widget.onStartOnBoard != null &&
                                                running == null) ...[
                                              const SizedBox(height: 6),
                                              Tooltip(
                                                message:
                                                    'Partie auf ${t.boardDisplayName(board)} starten',
                                                child: FilledButton.tonalIcon(
                                                  onPressed: onStart,
                                                  icon: const Icon(
                                                    Icons.play_arrow_rounded,
                                                    size: 18,
                                                  ),
                                                  label: Text(
                                                    t.boardDisplayName(board),
                                                  ),
                                                  style:
                                                      Theme.of(
                                                            context,
                                                          ).brightness ==
                                                          Brightness.light
                                                      ? FilledButton.styleFrom(
                                                          backgroundColor:
                                                              Theme.of(context)
                                                                  .colorScheme
                                                                  .surface,
                                                          foregroundColor:
                                                              Theme.of(context)
                                                                  .colorScheme
                                                                  .primary,
                                                        )
                                                      : null,
                                                ),
                                              ),
                                            ],
                                          ],
                                        )
                                      : Row(
                                          children: [
                                            Expanded(
                                              child: Tooltip(
                                                message: assignment
                                                    .entry
                                                    .match
                                                    .participantLabel,
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      prefix,
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .labelSmall
                                                          ?.copyWith(
                                                            color: _palette
                                                                .mutedText,
                                                          ),
                                                    ),
                                                    Text(
                                                      assignment
                                                          .entry
                                                          .match
                                                          .participantShortLabel,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: Theme.of(
                                                        context,
                                                      ).textTheme.bodySmall,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            if (widget.onStartOnBoard != null &&
                                                running == null) ...[
                                              const SizedBox(width: 8),
                                              Tooltip(
                                                message:
                                                    'Partie auf ${t.boardDisplayName(board)} starten',
                                                child: FilledButton.tonalIcon(
                                                  onPressed: onStart,
                                                  icon: const Icon(
                                                    Icons.play_arrow_rounded,
                                                    size: 16,
                                                  ),
                                                  label: const Text('Start'),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                );
                              },
                            ),
                        if (running == null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Row(
                              children: [
                                if (!blocked &&
                                    widget.onStartOnBoard != null &&
                                    (widget.canOperate ||
                                        widget.isSimulationMode)) ...[
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 48),
                                      ),
                                      onPressed: () =>
                                          _chooseMatchForBoard(board, state),
                                      icon: const Icon(
                                        Icons.swap_horiz_rounded,
                                      ),
                                      label: const Text('Partie wählen'),
                                    ),
                                  ),
                                  if (!mergedBoards.contains(board))
                                    const SizedBox(width: 8),
                                ],
                                if (!mergedBoards.contains(board))
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 48),
                                      ),
                                      onPressed: () =>
                                          _act(() => widget.onBlock(board)),
                                      icon: Icon(
                                        blocked
                                            ? Icons.lock_open_rounded
                                            : Icons.lock_rounded,
                                      ),
                                      label: Text(
                                        blocked ? 'Freigeben' : 'Sperren',
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
          ];
    final recommendedGroups = <RecommendedMatchGroup>[];
    final configuredBoards = state.configuredBoardsByGroup();
    final stage = t.runStages[widget.activeStage];
    final isKratzerStage =
        stage is KnockoutTournamentRunStage && stage.isKratzer;
    final orderedEntries = const OrderOfPlayController().orderedEntriesForStage(
      t,
      widget.activeStage,
      prioritizedMatches: flowPriority.prioritizedMatches,
      deprioritizedMatches: flowPriority.deprioritizedMatches,
    );
    if (stage is GroupTournamentRunStage) {
      for (final group in stage.groups) {
        final groupKey = tournamentGroupBoardKey(
          widget.activeStage,
          group.name,
        );
        final boards = (configuredBoards[groupKey] ?? const <int>{}).toList()
          ..sort();
        recommendedGroups.add(
          RecommendedMatchGroup(
            name: group.name,
            matches: [
              for (final entry in orderedEntries)
                if (entry.groupKey == groupKey &&
                    pendingMatchSet.contains(entry.match))
                  entry.match,
            ],
            isDelayed: flowPriority.delayedGroups.contains(group.name),
            boardLabel: boards.isEmpty
                ? null
                : boards.map(t.boardDisplayName).join(' & '),
            preferredCopies: boards.isEmpty ? 1 : boards.length,
          ),
        );
      }
    } else {
      recommendedGroups.add(
        RecommendedMatchGroup(
          name: stage.name,
          matches: [
            for (final entry in orderedEntries)
              if (pendingMatchSet.contains(entry.match)) entry.match,
          ],
        ),
      );
    }
    final resultEntryOrder = {
      for (var index = 0; index < state.entries.length; index++)
        state.entries[index].match: index,
    };
    final recentResults =
        state.entries
            .where(
              (entry) =>
                  entry.stageIndex == widget.activeStage &&
                  entry.match.hasPlayers &&
                  (entry.match.hasResult ||
                      (entry.match.finishedAt != null &&
                          (entry.match.isAnnulled ||
                              entry.match.matchOutcome == MatchOutcome.voided ||
                              entry.match.matchOutcome ==
                                  MatchOutcome.abandoned))),
            )
            .toList()
          ..sort((a, b) {
            final aTime =
                a.match.finishedAt ??
                a.match.startedAt ??
                t.startedAt ??
                t.createdAt;
            final bTime =
                b.match.finishedAt ??
                b.match.startedAt ??
                t.startedAt ??
                t.createdAt;
            final timeComparison = bTime.compareTo(aTime);
            if (timeComparison != 0) return timeComparison;
            return (resultEntryOrder[b.match] ?? 0).compareTo(
              resultEntryOrder[a.match] ?? 0,
            );
          });
    final latestResults = recentResults;
    const generalActivityTypes = {
      'result_annulled',
      'result_adjusted',
      'result_undone',
      'player_withdrawn',
      'player_reinstated',
      'best_performance_added',
      'tie_break_scheduled',
    };
    final kratzerActivity = t.activityLog.reversed
        .where(
          (entry) =>
              generalActivityTypes.contains(entry.type) ||
              (isKratzerStage &&
                  {
                    'kratzer_scratch_adjusted',
                    'kratzer_settings_changed',
                    'kratzer_encounters_created',
                  }.contains(entry.type)),
        )
        .take(8)
        .toList();
    final kratzerActivityWidgets = [
      if (kratzerActivity.isNotEmpty)
        Text('Neuigkeiten', style: Theme.of(context).textTheme.titleSmall),
      for (final entry in kratzerActivity)
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: const Icon(Icons.info_outline),
          title: Text(entry.message),
          subtitle: Text(
            '${entry.timestamp.hour.toString().padLeft(2, '0')}:'
            '${entry.timestamp.minute.toString().padLeft(2, '0')}',
          ),
        ),
    ];
    final flowNotices = flowPriority.notices;
    _observeNotices(flowNotices);
    String? tieBreakNotice;
    if (widget.activeStage >= 0 &&
        widget.activeStage < t.runStages.length &&
        t.runStages[widget.activeStage] is GroupTournamentRunStage) {
      final activeStage =
          t.runStages[widget.activeStage] as GroupTournamentRunStage;
      final pendingDeciders = [
        for (final group in activeStage.groups)
          ...group.matches.where(
            (match) => match.isDecider && !match.isResolved,
          ),
      ];
      if (pendingDeciders.isNotEmpty) {
        tieBreakNotice = pendingDeciders
            .map((match) {
              final names = [
                match.homePlayer?.name,
                match.awayPlayer?.name,
              ].whereType<String>().join(' vs. ');
              return names;
            })
            .where((message) => message.isNotEmpty)
            .join(' · ');
        if (tieBreakNotice.isEmpty) {
          tieBreakNotice = 'Entscheidungsspiele sind noch ausstehend';
        }
        tieBreakNotice = 'Stechen angesetzt: $tieBreakNotice';
      }
    }

    final hasOperationalNotice =
        widget.saveError != null ||
        _actionError != null ||
        tieBreakNotice != null ||
        waiting > 0 ||
        (state.freeBoards.isEmpty &&
            state.schedule.blockingRunning.isEmpty &&
            state.ready.isNotEmpty) ||
        (active.isNotEmpty && completed == active.length);
    final showNoticePanel =
        t.tournamentSettings.priorityHintsEnabled || hasOperationalNotice;

    final totalGames = active.length;
    final totalTournamentGames = state.entries
        .where((entry) => entry.match.hasPlayers)
        .length;

    final hasStageActions =
        widget.phaseActions != null ||
        widget.onShowStandings != null ||
        (widget.directorModeEnabled &&
            (widget.onCreateKratzerEncounters != null ||
                widget.onAutomaticallyCreateKratzerEncounters != null)) ||
        (widget.phaseActions == null &&
            (widget.onUndoLastMatch != null ||
                widget.onCompleteStage != null ||
                widget.onFinishEarly != null ||
                (widget.onReopenPreviousStage != null &&
                    widget.canReopenPreviousStage) ||
                (widget.onResetCurrentStage != null &&
                    widget.canResetCurrentStage) ||
                _hasNextKnockoutStage(t)));
    final Widget? stageActions = hasStageActions
        ? Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (widget.phaseActions != null) widget.phaseActions!,
              if (widget.directorModeEnabled)
                ..._kratzerEncounterButtons('director'),
              if (widget.phaseActions == null &&
                  widget.onReopenPreviousStage != null &&
                  widget.canReopenPreviousStage)
                OutlinedButton.icon(
                  onPressed: widget.onReopenPreviousStage,
                  icon: const Icon(Icons.undo),
                  label: const Text('Vorherige Phase wieder öffnen'),
                ),
              if (widget.phaseActions == null &&
                  widget.onUndoLastMatch != null &&
                  widget.canUndoLastMatch)
                OutlinedButton.icon(
                  key: const ValueKey('director-undo-last-match'),
                  onPressed: widget.onUndoLastMatch,
                  icon: const Icon(Icons.undo),
                  label: const Text('Letzte Partie rückgängig'),
                ),
              if (widget.phaseActions == null &&
                  widget.onResetCurrentStage != null &&
                  widget.canResetCurrentStage)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  onPressed: widget.onResetCurrentStage,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Phase zurücksetzen'),
                ),
              if (widget.phaseActions == null && widget.onFinishEarly != null)
                OutlinedButton.icon(
                  onPressed: !widget.canCompleteStage
                      ? widget.onFinishEarly
                      : null,
                  icon: const Icon(Icons.block_outlined),
                  label: const Text('Phase vorzeitig beenden'),
                ),
              if (widget.phaseActions == null && widget.onCompleteStage != null)
                FilledButton.icon(
                  onPressed: widget.canCompleteStage
                      ? widget.onCompleteStage
                      : null,
                  icon: Icon(
                    widget.isLastStage
                        ? Icons.check_circle_outline
                        : Icons.arrow_forward,
                  ),
                  label: Text(
                    widget.isLastStage
                        ? 'Turnier abschließen'
                        : 'Phase abschließen',
                  ),
                ),
              if (widget.phaseActions == null && _hasNextKnockoutStage(t))
                OutlinedButton.icon(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (context) => Dialog.fullscreen(
                      child: TournamentSecondScreenView(
                        tournament: t,
                        isStandaloneWindow: true,
                        showNextStagePreviewInitially: true,
                        showDrawMethodInNextStagePreview: false,
                        onClose: () => Navigator.of(context).pop(),
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.account_tree_outlined),
                  label: const Text('Vorschau nächste Phase'),
                ),
              if (widget.onShowStandings != null)
                OutlinedButton.icon(
                  key: const ValueKey('director-show-standings'),
                  onPressed: widget.onShowStandings,
                  icon: const Icon(Icons.table_chart_outlined),
                  label: const Text('Tabellen & Zwischenstände'),
                ),
            ],
          )
        : null;
    final status = _box([
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Übersicht',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ],
          ),
          ?stageActions,
        ],
      ),
      const SizedBox(height: 12),
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: totalGames > 0
              ? (completed / totalGames).clamp(0.0, 1.0)
              : 0.0,
          minHeight: 8,
        ),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 20,
        runSpacing: 12,
        children: [
          Text(
            '$completed/$totalGames Begegnungen in dieser Phase · '
            '$totalCompleted/$totalTournamentGames gesamt',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          _TournamentClockSummary(tournament: t),
        ],
      ),
      if (!widget.canOperate)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(
            'Start derzeit gesperrt: Phasenfreigabe oder Auslosung abwarten.',
          ),
        ),
    ]);

    final boardOverview = _box([
      if (widget.directorModeEnabled && stageActions != null) ...[
        stageActions,
        const Divider(height: 28),
      ],
      Text('Boards', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      LayoutBuilder(
        builder: (context, constraints) {
          final columns = ((constraints.maxWidth + 8) / 220).floor().clamp(
            1,
            t.boardCount,
          );
          final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
          final cards = [
            for (var index = 0; index < boardCards.length; index++)
              SizedBox(width: width, child: boardCards[index]),
          ];
          return Wrap(spacing: 8, runSpacing: 8, children: cards);
        },
      ),
    ]);
    final kratzerLivesPanel =
        stage is KnockoutTournamentRunStage && stage.isKratzer
        ? _box([
            ExpansionTile(
              key: const ValueKey('director-kratzer-life-stand'),
              initiallyExpanded: false,
              tilePadding: EdgeInsets.zero,
              title: Text(
                'Lebensstand',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              children: [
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
                    trailing: KratzerLifeIndicator(
                      lives: stage.livesRemainingFor(player),
                      maximumLives: stage.eliminationLossLimit,
                      style: stage.kratzerLifeDisplayStyle,
                    ),
                  ),
              ],
            ),
          ])
        : null;
    final clock = _box([
      TournamentTimingPanel(
        tournament: t,
        onStart: widget.onStartClock,
        onPauseToggle: widget.onPauseClock,
        onEditTimes: widget.onEditTimes,
        onResetClock: widget.onResetClock,
        onChangeTournamentDate: widget.onChangeTournamentDate,
        onShiftMatchDates: widget.onShiftMatchDates,
        allowManualStart: widget.onStartClock != null,
      ),
    ]);
    final notices = _box([
      Text(
        'Hinweise & Empfehlungen',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      if (widget.saveError != null) ...[
        Text(
          widget.saveError!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        _button(
          'Speichern erneut versuchen',
          () => _act(widget.onChange),
          icon: Icons.save_outlined,
        ),
      ],
      if (_actionError != null) Text(_actionError!),
      if (tieBreakNotice != null)
        Container(
          key: const ValueKey('persistent-tie-break-notice'),
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: _palette.card,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _palette.accent),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.sports_martial_arts_outlined, color: _palette.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tieBreakNotice,
                  style: TextStyle(
                    color: _palette.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      for (final notice in flowNotices)
        Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: _palette.card,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _palette.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.priority_high, color: _palette.accent, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  notice,
                  style: TextStyle(
                    color: _palette.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      if (waiting > 0)
        Text('$waiting Paarungen warten auf vorherige Ergebnisse.'),
      if (state.freeBoards.isEmpty &&
          state.schedule.blockingRunning.isEmpty &&
          state.ready.isNotEmpty)
        const Text(
          'Alle Boards sind gesperrt. Ein Board freigeben, um fortzufahren.',
        ),
      const SizedBox(height: 8),
      if (!widget.directorModeEnabled &&
          active.isNotEmpty &&
          completed == active.length &&
          waiting == 0)
        const Text(
          'Phase fertig: Buttons oben zum Abschließen oder vorzeitigen Beenden nutzen.',
        ),
      if (widget.saveError == null &&
          _actionError == null &&
          waiting == 0 &&
          flowNotices.isEmpty &&
          !(state.freeBoards.isEmpty && state.ready.isNotEmpty) &&
          !(active.isNotEmpty && completed == active.length))
        const Text(
          'Keine akuten Probleme erkannt. Der Turnierbetrieb läuft flüssig.',
        ),
    ]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.simulationControls != null)
          if (showNoticePanel)
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth >= 1100) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 2, child: widget.simulationControls!),
                      const SizedBox(width: 12),
                      Expanded(child: notices),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    widget.simulationControls!,
                    const SizedBox(height: 12),
                    notices,
                  ],
                );
              },
            )
          else
            widget.simulationControls!
        else ...[
          if (showNoticePanel) ...[notices, const SizedBox(height: 12)],
        ],
        if (!widget.directorModeEnabled) ...[
          status,
          const SizedBox(height: 12),
          if (t.leagueMatch case final league?) ...[
            LeagueOverview(league: league),
            const SizedBox(height: 12),
          ],
        ],
        if (widget.directorModeEnabled) ...[
          boardOverview,
          const SizedBox(height: 12),
          if (kratzerLivesPanel != null) ...[
            kratzerLivesPanel,
            const SizedBox(height: 12),
          ],
          if (!isKratzerStage && state.usesGlobalWaitlist) ...[
            _box([
              GlobalWaitlistPanel(
                snapshot: state,
                onFixedCountChanged: widget.isSimulationMode
                    ? null
                    : _setGlobalWaitlistCount,
              ),
            ]),
            const SizedBox(height: 12),
          ],
          if (!isCustomLeague)
            if (t.leagueMatch case final league?) ...[
              LeagueOverview(league: league),
              const SizedBox(height: 12),
              clock,
              const SizedBox(height: 12),
            ],
          if (isKratzerStage)
            const SizedBox.shrink()
          else if (state.usesGlobalWaitlist)
            _box([
              ExpansionTile(
                key: const ValueKey('dynamic-director-schedule-expansion'),
                initiallyExpanded: false,
                tilePadding: EdgeInsets.zero,
                title: Text(
                  'Spielplan · ${_scheduleModeLabel()}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                children: [
                  _matchQueue(
                    'Spielplan · ${_scheduleModeLabel()}',
                    displayedDirectorPlan,
                    showTitle: false,
                    emptyMessage:
                        'Keine weiteren Paarungen in der aktiven Phase.',
                    prioritizedMatches: flowPriority.prioritizedMatches,
                    lockedMatches: runningMatches,
                    hideBoardLabels: true,
                  ),
                ],
              ),
            ])
          else
            _matchQueue(
              'Spielplan',
              displayedDirectorPlan,
              emptyMessage: 'Keine weiteren Paarungen in der aktiven Phase.',
              prioritizedMatches: flowPriority.prioritizedMatches,
              lockedMatches: runningMatches,
              plannedBoards: _hideScheduleBoardLabels
                  ? const {}
                  : {
                      for (final assignment in upcoming)
                        assignment.entry.match: assignment.board,
                    },
              hideBoardLabels: _hideScheduleBoardLabels,
            ),
        ] else ...[
          _box([
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Text(
                  'Spielplan · ${_scheduleModeLabel()}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (isKratzerStage)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _kratzerEncounterButtons('overview'),
                  )
                else if (_canRecomputeSchedule || _canEditFixedSchedule)
                  _fixedScheduleActions('overview'),
              ],
            ),
            const SizedBox(height: 8),
            if (isKratzerStage)
              _matchQueue(
                'Spielplan',
                directorPlan,
                showTitle: false,
                plannedBoards: {
                  for (final assignment in upcoming)
                    assignment.entry.match: assignment.board,
                },
                lockedMatches: runningMatches,
                emptyMessage:
                    'Noch keine Begegnungen für die aktuelle Runde erstellt.',
              )
            else
              RecommendedMatchesTable(
                groups: recommendedGroups,
                prioritizedMatches: flowPriority.prioritizedMatches,
                deprioritizedMatches: flowPriority.deprioritizedMatches,
                prioritizeForDisplay: false,
                emptyMessage: 'Keine weiteren Paarungen in der aktiven Phase.',
                dense: true,
              ),
          ]),
        ],
        const SizedBox(height: 12),
        if (!(widget.directorModeEnabled && isCustomLeague))
          _matchQueue(
            'Live Ticker - Zuletzt beendete Matches & Neuigkeiten',
            latestResults,
            emptyMessage: 'Noch keine Ergebnisse in dieser Phase.',
            showResult: true,
            maxColumns: 4,
            onUndoLastMatch: widget.onUndoLastMatch,
            extraContent: kratzerActivityWidgets,
          ),
      ],
    );
  }
}

class _TournamentClockSummary extends StatefulWidget {
  const _TournamentClockSummary({required this.tournament});

  final CreatedTournament tournament;

  @override
  State<_TournamentClockSummary> createState() =>
      _TournamentClockSummaryState();
}

class _TournamentClockSummaryState extends State<_TournamentClockSummary> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant _TournamentClockSummary oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTimer();
  }

  void _syncTimer() {
    final tournament = widget.tournament;
    final shouldRun =
        tournament.startedAt != null &&
        tournament.finishedAt == null &&
        !tournament.isClockPaused;
    if (shouldRun == (_timer != null)) return;
    _timer?.cancel();
    _timer = shouldRun
        ? Timer.periodic(const Duration(minutes: 1), (_) {
            if (mounted) setState(() {});
          })
        : null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tournament = widget.tournament;
    if (tournament.startedAt == null) {
      return const Text('Turnieruhr nicht gestartet');
    }
    final timing = TournamentTiming.snapshot(tournament, DateTime.now());
    final localStart = tournament.startedAt!.toLocal();
    final start =
        '${localStart.hour.toString().padLeft(2, '0')}:'
        '${localStart.minute.toString().padLeft(2, '0')} Uhr';
    return Wrap(
      spacing: 20,
      runSpacing: 12,
      children: [
        Text(
          'Laufzeit: ${timing.elapsed.inHours} h '
          '${timing.elapsed.inMinutes.remainder(60)} min · Start $start',
        ),
        if (timing.forecast != null)
          Text(
            'Prognose Ende: '
            '${timing.forecast!.toLocal().hour.toString().padLeft(2, '0')}:'
            '${timing.forecast!.toLocal().minute.toString().padLeft(2, '0')}',
          ),
      ],
    );
  }
}
