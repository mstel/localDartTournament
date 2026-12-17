import '../../domain/knockout_round_names.dart';
import '../../domain/tournament_models.dart';
import '../../domain/engines/board_scheduling_engine.dart';
import '../../domain/engines/global_waitlist_engine.dart';
import '../../domain/engines/group_board_assignment.dart';
import '../../domain/engines/schedule_priority_engine.dart';
import 'fixed_global_suggestions.dart';
export '../../domain/engines/board_scheduling_engine.dart';

String tournamentGroupBoardKey(int stageIndex, String groupName) =>
    '$stageIndex:${groupName.trim()}';

/// Only the regular-tournament modes `expand` and `merge` allow a group to
/// spread across boards. `mirror` and the league/friendly `assigned` mode keep
/// one group on its reserved boards so the fixed queue stays predictable.
bool allowsGroupBoardExpansion(String behavior) =>
    behavior == 'expand' || behavior == 'merge';

/// Deterministic greedy scheduling: fill boards, then prefer rested players.
/// No predictions of winners: unresolved future pairings stay in the waiting list.
class OrderOfPlayController {
  const OrderOfPlayController();

  List<PlayEntry> entries(CreatedTournament tournament) {
    final result = <PlayEntry>[];
    for (var index = 0; index < tournament.runStages.length; index++) {
      final stage = tournament.runStages[index];
      if (stage is GroupTournamentRunStage) {
        for (final group in stage.groups) {
          final matches = group.knockoutRounds.isEmpty
              ? group.matches
              : <GroupMatch>[
                  for (final round in group.knockoutRounds) ...round,
                  ...group.placementMatches,
                  ...group.matches.where((match) => match.isDecider),
                ];
          for (final match in matches) {
            result.add(
              PlayEntry(
                match,
                index,
                '${stage.name} · ${group.name} · ${stageMatchName(stage, match)}',
                tournamentGroupBoardKey(index, group.name),
              ),
            );
          }
        }
      } else if (stage is KnockoutTournamentRunStage) {
        for (final match in stage.matches) {
          result.add(
            PlayEntry(
              match,
              index,
              '${stage.name} · ${stageMatchName(stage, match)}',
            ),
          );
        }
      }
    }
    return result;
  }

  List<PlayEntry> orderedEntriesForStage(
    CreatedTournament tournament,
    int stageIndex, {
    Set<GroupMatch> prioritizedMatches = const {},
    Set<GroupMatch> deprioritizedMatches = const {},
  }) {
    final stageEntries = entries(
      tournament,
    ).where((entry) => entry.stageIndex == stageIndex).toList();
    if (tournament.directorPlayOrderMode != 'dynamic') {
      final originalOrder = {
        for (var index = 0; index < stageEntries.length; index++)
          stageEntries[index]: index,
      };
      stageEntries.sort((a, b) {
        final scheduleOrder = (a.match.fixedScheduleOrder ?? 1 << 30).compareTo(
          b.match.fixedScheduleOrder ?? 1 << 30,
        );
        return scheduleOrder != 0
            ? scheduleOrder
            : originalOrder[a]!.compareTo(originalOrder[b]!);
      });
      return stageEntries;
    }

    final schedule = plan(tournament, stageIndex);
    final blockForMatch = <GroupMatch, int>{
      for (final entry in schedule.running) entry.match: -1,
      for (final assignment in schedule.planned)
        assignment.entry.match: assignment.block,
    };
    final scheduledEntries = [
      ...schedule.running,
      ...schedule.planned.map((assignment) => assignment.entry),
      ...schedule.finished.where((entry) => entry.stageIndex == stageIndex),
      ...schedule.waiting.where((entry) => entry.stageIndex == stageIndex),
    ];
    final scheduleOrder = {
      for (var index = 0; index < scheduledEntries.length; index++)
        scheduledEntries[index].match: index,
    };
    final originalOrder = {
      for (var index = 0; index < stageEntries.length; index++)
        stageEntries[index].match: index,
    };
    stageEntries.sort((a, b) {
      final aBlock = blockForMatch[a.match] ?? 1 << 30;
      final bBlock = blockForMatch[b.match] ?? 1 << 30;
      if (aBlock != bBlock) return aBlock.compareTo(bBlock);
      final aPriority = prioritizedMatches.contains(a.match);
      final bPriority = prioritizedMatches.contains(b.match);
      if (aPriority != bPriority) return aPriority ? -1 : 1;
      final aDeprioritized = deprioritizedMatches.contains(a.match);
      final bDeprioritized = deprioritizedMatches.contains(b.match);
      if (aDeprioritized != bDeprioritized) return aDeprioritized ? 1 : -1;
      final aOrder = scheduleOrder[a.match] ?? 1 << 30;
      final bOrder = scheduleOrder[b.match] ?? 1 << 30;
      return aOrder != bOrder
          ? aOrder.compareTo(bOrder)
          : originalOrder[a.match]!.compareTo(originalOrder[b.match]!);
    });
    return stageEntries;
  }

  BoardSchedule plan(
    CreatedTournament tournament,
    int activeStage, {
    Set<int> additionalBlockedBoards = const {},
  }) {
    if (tournament.boardCount < 1 || tournament.boardCount > 64) {
      throw ArgumentError.value(tournament.boardCount, 'boardCount');
    }
    final all = entries(tournament);
    if (tournament.directorPlayOrderMode != 'dynamic') {
      all.sort((a, b) {
        final order = (a.match.fixedScheduleOrder ?? 1 << 30).compareTo(
          b.match.fixedScheduleOrder ?? 1 << 30,
        );
        return order != 0 ? order : a.stageIndex.compareTo(b.stageIndex);
      });
    }
    final finished =
        all
            .where((e) => e.stageIndex <= activeStage && e.match.isResolved)
            .toList()
          ..sort(
            (a, b) => (a.match.finishedAt ?? DateTime(1970)).compareTo(
              b.match.finishedAt ?? DateTime(1970),
            ),
          );
    final blockingRunning =
        all
            .where(
              (e) =>
                  !e.match.isResolved &&
                  e.match.hasPlayers &&
                  e.match.startedAt != null &&
                  e.match.finishedAt == null &&
                  e.match.startedPlayers == e.playerSignature &&
                  e.match.boardNumber != null,
            )
            .toList()
          ..sort((a, b) => a.match.startedAt!.compareTo(b.match.startedAt!));
    final running = blockingRunning
        .where((entry) => entry.stageIndex == activeStage)
        .toList(growable: false);
    final pending = all
        .where(
          (e) =>
              e.stageIndex == activeStage &&
              e.match.hasPlayers &&
              !e.match.isResolved &&
              !blockingRunning.contains(e),
        )
        .toList();
    final waiting = all
        .where(
          (e) =>
              !finished.contains(e) &&
              !pending.contains(e) &&
              !blockingRunning.contains(e),
        )
        .toList();
    // "global" means tournament-wide: group board reservations are ignored so
    // the queue is flat and any free board can be used. Dynamic play order is
    // always global; a persisted legacy "dynamic + group" is normalised by the
    // model layer, but treating it as global here keeps old data consistent.
    final isDynamic = tournament.directorPlayOrderMode == 'dynamic';
    final useGlobalStrategy =
        tournament.directorModeEnabled &&
        (isDynamic || tournament.directorSchedulingStrategy == 'global');
    final engineStrategy = isDynamic
        ? (tournament.directorModeEnabled ? 'global' : 'group')
        : 'sequence';
    final priorityContext = engineStrategy == 'sequence'
        ? null
        : SchedulePriorityContext.build(
            all: all,
            finished: finished,
            running: blockingRunning,
          );
    // In fixed + group the board assignment is part of the persisted plan, so
    // a group may never fall back onto another group's reserved board.
    final bindGroupBoards =
        tournament.directorModeEnabled &&
        !isDynamic &&
        tournament.directorSchedulingStrategy == 'group';
    final planned = const BoardSchedulingEngine().schedule(
      all: all,
      ready: pending,
      running: blockingRunning,
      finished: finished,
      boardCount: tournament.boardCount,
      blockedBoards: {
        if (tournament.directorModeEnabled) ...tournament.blockedBoards,
        ...additionalBlockedBoards,
      },
      preferredBoardsByGroup: useGlobalStrategy
          ? const <String, List<int>>{}
          : tournament.groupBoardAssignments,
      strategy: engineStrategy,
      priorityContext: priorityContext,
      bindGroupBoards: bindGroupBoards,
      assignGroupsToBoards:
          tournament.directorModeEnabled &&
          !isDynamic &&
          tournament.directorSchedulingStrategy == 'group',
      groupBoardAssignments: {
        for (final entry in tournament.directorGroupBoardAssignments.entries)
          entry.key: entry.value.toSet(),
      },
      allowGroupBoardExpansion: allowsGroupBoardExpansion(
        tournament.directorMultiBoardAssignmentBehavior,
      ),
    );
    return BoardSchedule(
      planned,
      running,
      finished,
      waiting,
      blockingRunning: blockingRunning,
    );
  }

  /// Creates a persisted, complete queue once, including future pairing slots.
  void initializeFixedSchedule(CreatedTournament tournament) {
    final all = entries(tournament);
    final ordered = all
        .where((entry) => entry.match.fixedScheduleOrder != null)
        .toList();
    if (ordered.length == all.length) return;
    if (ordered.isNotEmpty) {
      var nextOrder =
          ordered
              .map((entry) => entry.match.fixedScheduleOrder!)
              .reduce((a, b) => a > b ? a : b) +
          1;
      for (final entry in all.where(
        (entry) => entry.match.fixedScheduleOrder == null,
      )) {
        entry.match.fixedScheduleOrder = nextOrder++;
      }
      return;
    }
    final schedule = <PlayEntry>[];
    final stageIndexes = all.map((entry) => entry.stageIndex).toSet().toList()
      ..sort();
    for (final stageIndex in stageIndexes) {
      final stageEntries = all
          .where((entry) => entry.stageIndex == stageIndex)
          .toList();
      final known = stageEntries
          .where((entry) => entry.match.hasPlayers)
          .toList();
      final groupKeys = stageEntries
          .map((entry) => entry.groupKey)
          .whereType<String>()
          .toSet()
          .toList();
      final defaultAssignments = GroupBoardAssignment.defaultsForStage(
        stageIndex: stageIndex,
        groupNames: groupKeys
            .map(
              (key) =>
                  key.contains(':') ? key.substring(key.indexOf(':') + 1) : key,
            )
            .toList(),
        boardCount: tournament.boardCount,
      );
      final groupAssignments = <String, Set<int>>{
        for (final groupKey in groupKeys)
          groupKey:
              (tournament.directorGroupBoardAssignments[groupKey] ??
                      defaultAssignments[groupKey] ??
                      const <int>{})
                  .toSet(),
      };
      final useGroupBoardRoundRobin =
          tournament.directorModeEnabled &&
          tournament.directorSchedulingStrategy == 'group' &&
          stageEntries.every((entry) => entry.groupKey != null);
      final priorityContext = SchedulePriorityContext.build(
        all: stageEntries,
        finished: const [],
        running: const [],
      );
      final orderedKnown = useGroupBoardRoundRobin
          ? _roundRobinKnownEntriesByBoard(
              stageIndex: stageIndex,
              stageEntries: stageEntries,
              known: known,
              groupAssignments: groupAssignments,
              boardCount: tournament.boardCount,
              blockedBoards: tournament.blockedBoards,
            )
          : const BoardSchedulingEngine()
                .schedule(
                  all: stageEntries,
                  ready: known,
                  boardCount: tournament.boardCount,
                  blockedBoards: tournament.blockedBoards,
                  preferredBoardsByGroup:
                      tournament.directorModeEnabled &&
                          tournament.directorSchedulingStrategy == 'global'
                      ? const <String, List<int>>{}
                      : tournament.groupBoardAssignments,
                  strategy:
                      tournament.directorModeEnabled &&
                          tournament.directorSchedulingStrategy == 'global'
                      ? 'global'
                      : 'sequence',
                  priorityContext:
                      tournament.directorModeEnabled &&
                          tournament.directorSchedulingStrategy == 'global'
                      ? priorityContext
                      : null,
                  bindGroupBoards: false,
                  assignGroupsToBoards: false,
                  groupBoardAssignments: groupAssignments,
                  allowGroupBoardExpansion: allowsGroupBoardExpansion(
                    tournament.directorMultiBoardAssignmentBehavior,
                  ),
                )
                .map((assignment) => assignment.entry)
                .toList();
      schedule.addAll(orderedKnown);
      schedule.addAll(stageEntries.where((entry) => !known.contains(entry)));
    }
    for (var index = 0; index < schedule.length; index++) {
      schedule[index].match.fixedScheduleOrder = index;
    }
  }

  /// Materialises the compact fixed preview of the dynamic global waitlist.
  ///
  /// Planning itself is pure; persistence happens only here and in
  /// [GlobalWaitlistEngine.recordStart], so callers decide when keys are
  /// written (stage setup, stage start, board configuration changes).
  void initializeGlobalWaitlist(
    CreatedTournament tournament,
    int stage, {
    required List<PlayEntry> allEntries,
    required BoardSchedule schedule,
    bool Function(GroupMatch match)? isPreviewable,
  }) {
    const engine = GlobalWaitlistEngine();
    final waitlistPlan = engine.plan(
      tournament,
      stage,
      allEntries: allEntries,
      schedule: schedule,
      isPreviewable: isPreviewable,
    );
    engine.persistFixedKeys(
      tournament,
      stage,
      waitlistPlan,
      allEntries: allEntries,
    );
  }

  /// Builds the persisted fixed order in play blocks: the best match for each
  /// board comes first, then the second-best for each board, and so on. Boards
  /// remain assigned to their groups while those groups still have matches;
  /// groups with remaining matches can move onto boards whose groups are done.
  List<PlayEntry> _roundRobinKnownEntriesByBoard({
    required int stageIndex,
    required List<PlayEntry> stageEntries,
    required List<PlayEntry> known,
    required Map<String, Set<int>> groupAssignments,
    required int boardCount,
    required Set<int> blockedBoards,
  }) {
    final priorityContext = SchedulePriorityContext.build(
      all: stageEntries,
      finished: const [],
      running: const [],
    );
    const scorer = SchedulePriorityEngine();
    final groupOrder = <String, int>{};
    for (final entry in stageEntries) {
      final groupKey = entry.groupKey;
      if (groupKey != null) {
        groupOrder.putIfAbsent(groupKey, () => groupOrder.length);
      }
    }
    final remainingByGroup = <String, List<PlayEntry>>{
      for (final groupKey in groupOrder.keys)
        groupKey: scorer.sorted(
          known.where((entry) => entry.groupKey == groupKey),
          priorityContext,
        ),
    };
    final groupsByBoard = <int, List<String>>{};
    for (final entry in groupAssignments.entries) {
      if (!groupOrder.containsKey(entry.key)) continue;
      for (final board in entry.value) {
        if (board < 1 || board > boardCount || blockedBoards.contains(board)) {
          continue;
        }
        groupsByBoard.putIfAbsent(board, () => <String>[]).add(entry.key);
      }
    }
    final boards = [
      for (var board = 1; board <= boardCount; board++)
        if (!blockedBoards.contains(board)) board,
    ];
    final ordered = <PlayEntry>[];
    while (remainingByGroup.values.any((entries) => entries.isNotEmpty)) {
      final usedPlayers = <String>{};
      var addedInBlock = false;
      for (final board in boards) {
        // Fixed + group board assignments are binding: a board only ever
        // receives matches from the groups assigned to it. If every assigned
        // group is busy, the board stays idle for this block.
        final candidates =
            (groupsByBoard[board] ?? const <String>[])
                .where(
                  (groupKey) => remainingByGroup[groupKey]?.isNotEmpty == true,
                )
                .toSet()
                .toList()
              ..sort((a, b) {
                final remainingComparison = remainingByGroup[b]!.length
                    .compareTo(remainingByGroup[a]!.length);
                return remainingComparison != 0
                    ? remainingComparison
                    : groupOrder[a]!.compareTo(groupOrder[b]!);
              });
        for (final groupKey in candidates) {
          final entries = remainingByGroup[groupKey]!;
          final index = entries.indexWhere(
            (entry) => !entry.players.any(usedPlayers.contains),
          );
          if (index < 0) continue;
          final entry = entries.removeAt(index);
          ordered.add(entry);
          usedPlayers.addAll(entry.players);
          addedInBlock = true;
          break;
        }
      }
      if (!addedInBlock) break;
    }
    // Groups without a usable assignment keep their creation order at the end.
    final orderedSet = ordered.toSet();
    ordered.addAll(known.where((entry) => !orderedSet.contains(entry)));
    return ordered;
  }

  bool moveFixedScheduleMatch(
    CreatedTournament tournament,
    GroupMatch match, {
    required int targetIndex,
  }) {
    final all = entries(tournament)
      ..sort(
        (a, b) => (a.match.fixedScheduleOrder ?? 1 << 30).compareTo(
          b.match.fixedScheduleOrder ?? 1 << 30,
        ),
      );
    final stageIndex = all
        .where((entry) => identical(entry.match, match))
        .firstOrNull
        ?.stageIndex;
    if (stageIndex == null || match.isResolved) return false;
    if (match.startedAt != null && match.finishedAt == null) return false;
    final stageEntries = all
        .where((entry) => entry.stageIndex == stageIndex)
        .toList();
    final running = stageEntries
        .where(
          (entry) =>
              entry.match.startedAt != null &&
              entry.match.finishedAt == null &&
              !entry.match.isResolved,
        )
        .toList();
    final pending = stageEntries
        .where((entry) => !running.contains(entry))
        .toList();
    final index = pending.indexWhere((entry) => identical(entry.match, match));
    if (index < 0) return false;
    final entry = pending.removeAt(index);
    final pendingTarget = (targetIndex - running.length).clamp(
      0,
      pending.length,
    );
    pending.insert(pendingTarget, entry);
    final reorderedStage = [...running, ...pending];
    final allIndex = all.indexWhere((item) => item.stageIndex == stageIndex);
    all.removeWhere((item) => item.stageIndex == stageIndex);
    all.insertAll(allIndex, reorderedStage);
    for (var position = 0; position < all.length; position++) {
      all[position].match.fixedScheduleOrder = position;
    }
    return true;
  }

  bool deferFixedScheduleMatch(CreatedTournament tournament, GroupMatch match) {
    final all = entries(tournament);
    final stageIndex = all
        .where((entry) => identical(entry.match, match))
        .firstOrNull
        ?.stageIndex;
    if (stageIndex == null) return false;
    final stageEntries = all
        .where((entry) => entry.stageIndex == stageIndex)
        .toList();
    return moveFixedScheduleMatch(
      tournament,
      match,
      targetIndex: stageEntries.length - 1,
    );
  }

  /// Uses the existing fair queue, but checks availability now, not in a future block.
  BoardAssignment? suggestForPlayer(
    CreatedTournament tournament,
    int stage,
    TournamentPlayer player,
  ) {
    final schedule = plan(tournament, stage);
    final busy = {
      for (final entry in schedule.blockingRunning) ...entry.players,
    };
    final identities = player.individuals
        .map((p) => p.tournamentIdentity)
        .toSet();
    if (identities.any(busy.contains)) return null;
    final occupied = {
      for (final entry in schedule.blockingRunning) entry.match.boardNumber!,
    };
    for (final assignment in schedule.planned) {
      final candidate = assignment.entry;
      if (candidate.players.any(identities.contains) &&
          !candidate.players.any(busy.contains) &&
          !occupied.contains(assignment.board) &&
          !tournament.blockedBoards.contains(assignment.board)) {
        return assignment;
      }
    }
    return null;
  }

  BoardAssignment? suggestForBoard(
    CreatedTournament tournament,
    int stage,
    int board,
  ) {
    if (board < 1 || board > tournament.boardCount) return null;
    if (tournament.blockedBoards.contains(board)) return null;
    final schedule = plan(tournament, stage);
    if (schedule.blockingRunning.any(
      (entry) => entry.match.boardNumber == board,
    )) {
      return null;
    }

    final isFixedGlobal =
        tournament.leagueMatch == null &&
        tournament.directorModeEnabled &&
        tournament.directorPlayOrderMode == 'fixed_schedule' &&
        tournament.directorSchedulingStrategy == 'global';
    if (isFixedGlobal) {
      final all = entries(tournament);
      final openSinglesRemain = all.any(
        (entry) =>
            entry.stageIndex == stage &&
            entry.match.hasPlayers &&
            !entry.match.isResolved &&
            !entry.match.hasTeamParticipant,
      );
      final suggestions = const FixedGlobalSuggestions().plan(
        tournament: tournament,
        stage: stage,
        entries: all,
        schedule: schedule,
        isPreviewable: (match) =>
            !match.hasTeamParticipant || !openSinglesRemain,
        limit: 1,
      );
      if (suggestions.isEmpty) return null;
      return BoardAssignment(
        suggestions.first.entry,
        suggestions.first.block,
        board,
      );
    }

    final busy = {
      for (final entry in schedule.blockingRunning) ...entry.players,
    };
    for (final assignment in schedule.planned) {
      final entry = assignment.entry;
      if (assignment.board != board || entry.players.any(busy.contains)) {
        continue;
      }
      if (schedule.blockingRunning.any(
        (runningEntry) =>
            runningEntry.match.boardNumber == board ||
            runningEntry.players.any(entry.players.contains),
      )) {
        continue;
      }
      return BoardAssignment(entry, assignment.block, board);
    }
    return null;
  }

  bool start(
    CreatedTournament tournament,
    int stage,
    GroupMatch match,
    int board, {
    DateTime? startedAt,
  }) {
    final all = entries(tournament);
    final schedule = plan(tournament, stage);
    // The planned order is a recommendation for the fixed global mode. Any
    // playable match of the active stage may be started on a free board; its
    // persisted fixedScheduleOrder is deliberately left untouched.
    final entry = all
        .where(
          (candidate) =>
              identical(candidate.match, match) &&
              candidate.stageIndex == stage &&
              candidate.match.hasPlayers,
        )
        .firstOrNull;
    if (entry == null ||
        match.isResolved ||
        schedule.blockingRunning.any((e) => identical(e.match, match)) ||
        board < 1 ||
        board > tournament.boardCount ||
        tournament.blockedBoards.contains(board) ||
        tournament.completedStageIndexes.contains(stage)) {
      return false;
    }
    if (schedule.blockingRunning.any(
      (e) =>
          e.match.boardNumber == board || e.players.any(entry.players.contains),
    )) {
      return false;
    }
    match.boardNumber = board;
    match.startedAt = startedAt ?? DateTime.now();
    match.startedPlayers = entry.playerSignature;
    match.finishedAt = null;

    final openSinglesRemain = all.any(
      (candidate) =>
          candidate.stageIndex == stage &&
          candidate.match.hasPlayers &&
          !candidate.match.isResolved &&
          !candidate.match.hasTeamParticipant,
    );
    const GlobalWaitlistEngine().recordStart(
      tournament,
      stage,
      match,
      allEntries: all,
      schedule: schedule,
      isPreviewable: (candidate) =>
          !candidate.hasTeamParticipant || !openSinglesRemain,
    );
    return true;
  }

  bool resetRunningMatch(
    CreatedTournament tournament,
    int stage,
    GroupMatch match,
  ) {
    if (match.hasResult ||
        !plan(
          tournament,
          stage,
        ).blockingRunning.any((entry) => entry.match == match)) {
      return false;
    }
    match
      ..boardNumber = null
      ..startedAt = null
      ..startedPlayers = null
      ..finishedAt = null
      ..homeLegs = null
      ..awayLegs = null
      ..homeSets = null
      ..awaySets = null
      ..clearOutcome()
      ..bestPerformances = [];
    return true;
  }

  bool moveRunningMatch(
    CreatedTournament tournament,
    int stage,
    GroupMatch match,
    int board,
  ) {
    if (board < 1 ||
        board > tournament.boardCount ||
        tournament.blockedBoards.contains(board) ||
        tournament.completedStageIndexes.contains(stage)) {
      return false;
    }
    final schedule = plan(tournament, stage);
    final matchIsRunning = schedule.running.any(
      (entry) => identical(entry.match, match),
    );
    if (!matchIsRunning) return false;
    if (match.boardNumber == board) return true;
    // Turnierweit prüfen: auch eine laufende Partie einer anderen Phase darf
    // nicht auf dem Zielboard stehen.
    if (schedule.blockingRunning.any(
      (entry) =>
          !identical(entry.match, match) && entry.match.boardNumber == board,
    )) {
      return false;
    }
    match.boardNumber = board;
    return true;
  }

  /// Tauscht die Boards zweier laufender Partien. Startzeit, Spieler-Signatur
  /// und Ergebnisse bleiben bei beiden Partien unverändert.
  bool swapRunningMatches(
    CreatedTournament tournament,
    int stage,
    GroupMatch match,
    GroupMatch other,
  ) {
    if (identical(match, other) ||
        tournament.completedStageIndexes.contains(stage)) {
      return false;
    }
    final firstBoard = match.boardNumber;
    final secondBoard = other.boardNumber;
    if (firstBoard == null ||
        secondBoard == null ||
        firstBoard == secondBoard ||
        firstBoard < 1 ||
        firstBoard > tournament.boardCount ||
        secondBoard < 1 ||
        secondBoard > tournament.boardCount ||
        tournament.blockedBoards.contains(firstBoard) ||
        tournament.blockedBoards.contains(secondBoard)) {
      return false;
    }
    final running = plan(tournament, stage).blockingRunning;
    bool isRunning(GroupMatch candidate) =>
        running.any((entry) => identical(entry.match, candidate));
    if (!isRunning(match) || !isRunning(other)) return false;
    match.boardNumber = secondBoard;
    other.boardNumber = firstBoard;
    return true;
  }

  /// Verschiebt eine laufende Partie auf [board]. Ist das Zielboard belegt,
  /// tauschen die beiden laufenden Partien ihre Boards. Die alten Boardnummern
  /// werden für einen möglichen Rollback nach einem Speicherfehler geliefert.
  ({
    bool moved,
    GroupMatch? swappedWith,
    int? previousBoard,
    int? previousOtherBoard,
  })
  moveOrSwapRunningMatch(
    CreatedTournament tournament,
    int stage,
    GroupMatch match,
    int board,
  ) {
    final unchanged = (
      moved: false,
      swappedWith: null,
      previousBoard: null,
      previousOtherBoard: null,
    );
    if (board < 1 ||
        board > tournament.boardCount ||
        tournament.blockedBoards.contains(board) ||
        tournament.completedStageIndexes.contains(stage)) {
      return unchanged;
    }
    final schedule = plan(tournament, stage);
    if (!schedule.running.any((entry) => identical(entry.match, match))) {
      return unchanged;
    }
    final previousBoard = match.boardNumber;
    if (previousBoard == null) return unchanged;
    if (previousBoard == board) {
      return (
        moved: true,
        swappedWith: null,
        previousBoard: previousBoard,
        previousOtherBoard: null,
      );
    }
    final occupant = schedule.blockingRunning
        .where(
          (entry) =>
              !identical(entry.match, match) &&
              entry.match.boardNumber == board,
        )
        .firstOrNull
        ?.match;
    if (occupant == null) {
      if (!moveRunningMatch(tournament, stage, match, board)) return unchanged;
      return (
        moved: true,
        swappedWith: null,
        previousBoard: previousBoard,
        previousOtherBoard: null,
      );
    }
    final previousOtherBoard = occupant.boardNumber;
    if (!swapRunningMatches(tournament, stage, match, occupant)) {
      return unchanged;
    }
    return (
      moved: true,
      swappedWith: occupant,
      previousBoard: previousBoard,
      previousOtherBoard: previousOtherBoard,
    );
  }

  void resultRecorded(GroupMatch match) {
    if (match.isResolved) {
      match.finishedAt ??= DateTime.now();
    } else {
      match.finishedAt = null;
      match.startedAt = null;
      match.boardNumber = null;
      match.startedPlayers = null;
    }
  }
}
