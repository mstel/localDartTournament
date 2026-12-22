import 'dart:async';
import 'dart:math' as math;

import '../../league/application/league_board_runtime.dart';
import '../../statistics/domain/best_performance.dart';
import '../domain/player_withdrawal.dart';
import '../domain/tournament_models.dart';
import '../domain/match_result_policy.dart';
import '../domain/tournament_planning_parameters.dart';
import '../domain/tournament_format_planner.dart';
import 'order_of_play/order_of_play_controller.dart';
import 'player_withdrawal_service.dart';
import 'tournament_simulation_runtime.dart';

enum TournamentSimulationMode { fixedStep, randomStep }

enum TournamentSimulationDropoutMode {
  loseOpen,
  loseAll,
  ignoreOpen,
  ignoreAll,
  disqualified,
}

typedef TournamentSimulationRuntimeFactory =
    TournamentSimulationRuntime Function(CreatedTournament tournament);

class TournamentRunSimulation {
  static const _simulatedBestPerformanceDetails = 'Simuliert nachgetragen';

  static int generateRandomSeed({int? differentFrom}) {
    final random = math.Random.secure();
    var seed = random.nextInt(1 << 31);
    while (seed == differentFrom) {
      seed = random.nextInt(1 << 31);
    }
    return seed;
  }

  TournamentRunSimulation({
    required CreatedTournament source,
    required TournamentPlanningParameters planningParameters,
    required int seed,
    required TournamentSimulationMode mode,
    required int minimumMinutes,
    required int maximumMinutes,
    required TournamentSimulationRuntimeFactory runtimeFactory,
    double dropoutProbabilityPercent = 0.5,
    TournamentSimulationDropoutMode dropoutMode =
        TournamentSimulationDropoutMode.loseOpen,
    double unexpectedEventProbabilityPercent = 1,
    bool autoStartMatches = true,
    bool stopAtStageBoundary = false,
  }) : _tournament = CreatedTournament.fromJson(source.toJson()),
       _planningParameters = planningParameters,
       _seed = seed,
       _mode = mode,
       _minimumMinutes = minimumMinutes,
       _maximumMinutes = maximumMinutes,
       _dropoutProbabilityPercent = dropoutProbabilityPercent,
       _dropoutMode = dropoutMode,
       _unexpectedEventProbabilityPercent = unexpectedEventProbabilityPercent,
       _autoStartMatches = autoStartMatches,
       _stopAtStageBoundary = stopAtStageBoundary,
       _runtimeFactory = runtimeFactory,
       _random = _SimulationRandom(seed) {
    if (minimumMinutes < 1 ||
        maximumMinutes < minimumMinutes ||
        maximumMinutes > 120) {
      throw ArgumentError('Ungültiger Bereich für die Spieldauer.');
    }
    _validateDropoutProbability(dropoutProbabilityPercent);
    _validateUnexpectedEventProbability(unexpectedEventProbabilityPercent);
    if (_tournament.leagueMatch != null) {
      _leagueRuntime = LeagueBoardRuntime(_tournament)..installOn(_tournament);
    }
    _runtime = _runtimeFactory(_tournament);
    if (_tournament.runStages.isEmpty) {
      if (_tournament.stages.isEmpty) {
        throw StateError('Für dieses Turnier ist keine Simulation verfügbar.');
      }
      _tournament.runStages.add(
        _runtime.build(_tournament.stages.first, _tournament.players),
      );
    }
    _tournament
      ..activeStageIndex = _tournament.activeStageIndex.clamp(
        0,
        _tournament.runStages.length - 1,
      )
      ..startedAt = _origin
      ..finishedAt = null
      ..pausedAt = null
      ..totalPausedSeconds = 0
      ..completedStageIndexes.clear();
    _activateStage(_tournament.activeStageIndex);
    for (var index = 0; index < _tournament.runStages.length; index++) {
      for (final match in _runtime.matches(_tournament.runStages[index])) {
        if (match.hasResult || match.isAnnulled) continue;
        match
          ..boardNumber = null
          ..startedAt = null
          ..finishedAt = null
          ..startedPlayers = null;
      }
    }
    _leagueRuntime?.writeTo(_tournament);
    _appendLog('Simulation gestartet.');
    _initialResolvedMatchCount = _allMatches()
        .where((match) => match.isResolved)
        .length;
    _initialSnapshot = _takeSnapshot();
  }

  static final DateTime _origin = DateTime.utc(2000, 1, 1);
  final TournamentPlanningParameters _planningParameters;
  final TournamentSimulationRuntimeFactory _runtimeFactory;
  final OrderOfPlayController _orderOfPlay = const OrderOfPlayController();
  final List<_SimulationSnapshot> _undoStack = [];
  final List<String> _eventLog = [];
  final List<String> _unexpectedEventPopups = [];
  final Map<String, int> _durationByMatch = {};
  final Map<int, int> _boardAvailableAt = {};
  late _SimulationSnapshot _initialSnapshot;
  late final int _initialResolvedMatchCount;
  late CreatedTournament _tournament;
  late TournamentSimulationRuntime _runtime;
  LeagueBoardRuntime? _leagueRuntime;
  _SimulationRandom _random;
  int _seed;
  TournamentSimulationMode _mode;
  int _minimumMinutes;
  int _maximumMinutes;
  double _dropoutProbabilityPercent;
  TournamentSimulationDropoutMode _dropoutMode;
  double _unexpectedEventProbabilityPercent;
  int _elapsedSeconds = 0;
  bool _autoStartMatches;
  final bool _stopAtStageBoundary;
  bool _isComplete = false;
  bool _isStageComplete = false;

  CreatedTournament get tournament => _tournament;
  int get seed => _seed;
  TournamentSimulationMode get mode => _mode;
  int get minimumMinutes => _minimumMinutes;
  int get maximumMinutes => _maximumMinutes;
  double get dropoutProbabilityPercent => _dropoutProbabilityPercent;
  TournamentSimulationDropoutMode get dropoutMode => _dropoutMode;
  double get unexpectedEventProbabilityPercent =>
      _unexpectedEventProbabilityPercent;
  bool get isComplete => _isComplete;
  bool get isStageComplete => _isStageComplete;
  bool get canUndo => _undoStack.isNotEmpty;
  bool get autoStartMatches => _autoStartMatches;
  List<String> get eventLog => List.unmodifiable(_eventLog);
  List<String> takeUnexpectedEventPopups() {
    if (_unexpectedEventPopups.isEmpty) return const [];
    final items = List<String>.of(_unexpectedEventPopups);
    _unexpectedEventPopups.clear();
    return items;
  }
  Duration get elapsed => Duration(seconds: _elapsedSeconds);
  int get stepCount => math.max(
    0,
    _allMatches().where((match) => match.isResolved).length -
        _initialResolvedMatchCount,
  );

  TournamentRunStage stageForAdoption(int stageIndex) {
    if (stageIndex < 0 || stageIndex >= _tournament.runStages.length) {
      throw RangeError.index(stageIndex, _tournament.runStages);
    }
    final stage = _tournament.runStages[stageIndex];
    for (final match in _runtime.matches(stage)) {
      match.bestPerformances = match.bestPerformances
          .where(
            (performance) =>
                performance.details != _simulatedBestPerformanceDetails,
          )
          .toList();
    }
    return stage;
  }

  int get totalSteps {
    final entries = _orderOfPlay.entries(_tournament);
    final relevantEntries = _stopAtStageBoundary
        ? entries
              .where(
                (entry) => entry.stageIndex == _tournament.activeStageIndex,
              )
              .length
        : entries.length;
    return math.max(stepCount, relevantEntries);
  }

  void setAutoStartMatches(bool value) {
    if (_autoStartMatches == value) return;
    _autoStartMatches = value;
    _appendLog(
      value
          ? 'Automatischer Start der Partien aktiviert.'
          : 'Partien werden nur noch manuell gestartet.',
    );
  }

  void updateOptions({
    required int seed,
    required TournamentSimulationMode mode,
    required int minimumMinutes,
    required int maximumMinutes,
    double? dropoutProbabilityPercent,
    TournamentSimulationDropoutMode? dropoutMode,
    double? unexpectedEventProbabilityPercent,
  }) {
    if (_undoStack.isNotEmpty || stepCount > 0) {
      throw StateError(
        'Simulationsparameter sind nach dem ersten Schritt fixiert.',
      );
    }
    if (minimumMinutes < 1 ||
        maximumMinutes < minimumMinutes ||
        maximumMinutes > 120) {
      throw ArgumentError('Ungültiger Bereich für die Spieldauer.');
    }
    final dropoutPercent =
        dropoutProbabilityPercent ?? _dropoutProbabilityPercent;
    final unexpectedEventPercent =
        unexpectedEventProbabilityPercent ?? _unexpectedEventProbabilityPercent;
    _validateDropoutProbability(dropoutPercent);
    _validateUnexpectedEventProbability(unexpectedEventPercent);
    _seed = seed;
    _mode = mode;
    _minimumMinutes = minimumMinutes;
    _maximumMinutes = maximumMinutes;
    _dropoutProbabilityPercent = dropoutPercent;
    _unexpectedEventProbabilityPercent = unexpectedEventPercent;
    if (dropoutMode != null) _dropoutMode = dropoutMode;
    _random = _SimulationRandom(seed);
  }

  static void _validateDropoutProbability(double value) {
    if (!value.isFinite || value < 0 || value > 100) {
      throw ArgumentError('Ausstiegswahrscheinlichkeit muss 0–100 % sein.');
    }
  }

  static void _validateUnexpectedEventProbability(double value) {
    if (!value.isFinite || value < 0 || value > 100) {
      throw ArgumentError(
        'Wahrscheinlichkeit für unvorhergesehene Ereignisse muss 0–100 % sein.',
      );
    }
  }

  bool nextStep() {
    return _nextStep(recordUndo: true);
  }

  Future<int> simulateCurrentStage({
    void Function()? onProgress,
    bool Function()? shouldContinue,
  }) async {
    if (_isComplete || _isStageComplete) return 0;
    final snapshot = _takeSnapshot();
    _undoStack.add(snapshot);
    final previousAutoStart = _autoStartMatches;
    _autoStartMatches = true;
    _appendLog('Phasensimulation gestartet.');
    var steps = 0;
    try {
      while (!_isComplete && !_isStageComplete) {
        if (shouldContinue != null && !shouldContinue()) {
          _appendLog('Phasensimulation unterbrochen.');
          break;
        }
        if (!_nextStep(recordUndo: false)) {
          throw StateError(
            'Die aktuelle Phase konnte nicht vollständig simuliert werden.',
          );
        }
        steps++;
        if (steps % 8 == 0) {
          onProgress?.call();
          await Future<void>.delayed(Duration.zero);
        }
      }
      _appendLog('Phasensimulation beendet ($steps Schritte).');
      onProgress?.call();
      return steps;
    } catch (_) {
      _restoreSnapshot(snapshot);
      _undoStack.removeLast();
      rethrow;
    } finally {
      _autoStartMatches = previousAutoStart;
    }
  }

  bool _nextStep({required bool recordUndo}) {
    if (_isComplete || _isStageComplete) return false;
    final snapshot = recordUndo ? _takeSnapshot() : null;
    if (snapshot != null) _undoStack.add(snapshot);
    try {
      _prepareCurrentStage();
      if (_isComplete || _isStageComplete) return true;

      _startAvailableMatches();
      var schedule = _currentSchedule();
      if (schedule.running.isEmpty) {
        final nextBoardTime = _boardAvailableAt.values
            .where((time) => time > _elapsedSeconds)
            .fold<int?>(
              null,
              (next, time) => next == null || time < next ? time : next,
            );
        if (nextBoardTime != null) {
          _elapsedSeconds = nextBoardTime;
          _appendLog('Board-Leerstand beendet.');
          if (_autoStartMatches) {
            _startAvailableMatches();
            schedule = _currentSchedule();
          } else {
            return true;
          }
        }
      }
      if (schedule.running.isEmpty) {
        if (_isComplete || _isStageComplete) return true;
        if (!_autoStartMatches) {
          if (snapshot != null) _undoStack.removeLast();
          _appendLog(
            'Keine laufende Partie. Bitte eine Partie manuell starten.',
          );
          return false;
        }
        throw StateError('Die Simulation kann keine nächste Partie starten.');
      }

      final finishTimes = <GroupMatch, int>{};
      for (final entry in schedule.running) {
        final key = _keyForMatch(entry.match);
        final duration = _durationByMatch[key];
        if (duration == null) {
          throw StateError(
            'Für eine laufende Partie fehlt die Simulationsdauer.',
          );
        }
        finishTimes[entry.match] =
            entry.match.startedAt!.difference(_origin).inSeconds + duration;
      }
      final nextFinish = finishTimes.values.reduce((a, b) => a < b ? a : b);
      _elapsedSeconds = math.max(_elapsedSeconds, nextFinish);
      final finishedAt = _simulationTime;
      final finishedEntries = schedule.running
          .where((entry) => finishTimes[entry.match] == nextFinish)
          .toList();
      for (final entry in finishedEntries) {
        _recordResult(entry.match, entry.stageIndex);
        entry.match.finishedAt = finishedAt;
        _appendLog(
          'Partie beendet: ${entry.match.participantShortLabel}'
          '${entry.match.boardNumber == null ? '' : ' auf ${_tournament.boardDisplayName(entry.match.boardNumber!)}'}.',
        );
        final board = entry.match.boardNumber;
        if (board != null) {
          _boardAvailableAt[board] =
              _elapsedSeconds +
              (_planningParameters.boardIdleMinutes * 60).round();
        }
      }
      for (final entry in finishedEntries) {
        _maybeWithdrawPlayer(entry.stageIndex);
        _maybeApplyUnexpectedEvent(entry.stageIndex);
      }
      _prepareCurrentStage();
      _leagueRuntime?.writeTo(_tournament);
      if (!_isComplete && !_isStageComplete) _startAvailableMatches();
      _appendLog('Simulationsschritt abgeschlossen.');
      return true;
    } catch (_) {
      if (snapshot != null) {
        _restoreSnapshot(snapshot);
        _undoStack.removeLast();
      }
      rethrow;
    }
  }

  List<int> availableBoardsFor(GroupMatch match) {
    final stageIndex = _tournament.activeStageIndex;
    if (_isComplete ||
        stageIndex < 0 ||
        stageIndex >= _tournament.runStages.length) {
      return const [];
    }
    final entries = _orderOfPlay.entries(_tournament);
    final entry = entries
        .where(
          (entry) =>
              entry.stageIndex == stageIndex &&
              identical(entry.match, match) &&
              entry.match.hasPlayers &&
              !entry.match.isResolved &&
              !entry.match.isAnnulled,
        )
        .firstOrNull;
    final schedule = _currentSchedule();
    if (entry == null ||
        schedule.running.any(
          (running) => running.players.any(entry.players.contains),
        )) {
      return const [];
    }
    final runningBoards = {
      for (final running in schedule.running) ?running.match.boardNumber,
    };
    final available = [
      for (var board = 1; board <= _tournament.boardCount; board++)
        if (!_tournament.blockedBoards.contains(board) &&
            !runningBoards.contains(board))
          board,
    ];
    final recommendedBoard = schedule.planned
        .where((assignment) => identical(assignment.entry.match, match))
        .map((assignment) => assignment.board)
        .firstOrNull;
    if (recommendedBoard != null && available.remove(recommendedBoard)) {
      available.insert(0, recommendedBoard);
    }
    return available;
  }

  bool startMatch(GroupMatch match, int board) {
    final availableBoards = availableBoardsFor(match);
    if (!availableBoards.contains(board)) return false;
    final stageIndex = _tournament.activeStageIndex;
    final snapshot = _takeSnapshot();
    _undoStack.add(snapshot);
    try {
      if (!_orderOfPlay.start(
        _tournament,
        stageIndex,
        match,
        board,
        startedAt: _simulationTime,
      )) {
        _undoStack.removeLast();
        return false;
      }
      _boardAvailableAt.remove(board);
      _durationByMatch[_keyForMatch(match)] = _matchDurationSeconds(
        stageIndex,
        match,
      );
      _appendLog(
        'Partie manuell gestartet: ${match.participantShortLabel} auf '
        '${_tournament.boardDisplayName(board)}.',
      );
      return true;
    } catch (_) {
      _restoreSnapshot(snapshot);
      _undoStack.removeLast();
      rethrow;
    }
  }

  void reset({int? seed}) {
    final autoStartMatches = _autoStartMatches;
    _undoStack.clear();
    _restoreSnapshot(_initialSnapshot);
    _autoStartMatches = autoStartMatches;
    if (seed != null) {
      updateOptions(
        seed: seed,
        mode: _mode,
        minimumMinutes: _minimumMinutes,
        maximumMinutes: _maximumMinutes,
        dropoutProbabilityPercent: _dropoutProbabilityPercent,
        dropoutMode: _dropoutMode,
        unexpectedEventProbabilityPercent: _unexpectedEventProbabilityPercent,
      );
      _initialSnapshot = _takeSnapshot();
    }
    _appendLog('Simulation zurückgesetzt.');
  }

  bool undoLastStep() {
    if (_undoStack.isEmpty) return false;
    _restoreSnapshot(_undoStack.removeLast());
    _appendLog('Letzter Simulationsschritt rückgängig gemacht.');
    return true;
  }

  void _prepareCurrentStage() {
    var transitions = 0;
    while (!_isComplete && !_isStageComplete) {
      final stageIndex = _tournament.activeStageIndex;
      if (stageIndex < 0 || stageIndex >= _tournament.stages.length) {
        _isComplete = true;
        _tournament.finishedAt = _simulationTime;
        return;
      }
      if (stageIndex >= _tournament.runStages.length) {
        final previous = _tournament.runStages[stageIndex - 1];
        final nextStage = _runtime.build(
          _tournament.stages[stageIndex],
          _runtime.qualifiers(previous),
        );
        _tournament.runStages.add(nextStage);
      }
      final stage = _tournament.runStages[stageIndex];
      _activateStage(stageIndex);
      const PlayerWithdrawalService().reconcile(_tournament);
      _runtime.advance(now: _simulationTime);
      if (_runtime.hasOpen(stage)) return;

      _tournament.completedStageIndexes.add(stageIndex);
      if (_stopAtStageBoundary) {
        _isStageComplete = true;
        _leagueRuntime?.writeTo(_tournament);
        _appendLog(
          'Phase abgeschlossen: ${_tournament.stages[stageIndex].name}.',
        );
        return;
      }
      if (stageIndex == _tournament.stages.length - 1) {
        _isComplete = true;
        _tournament.finishedAt = _simulationTime;
        _leagueRuntime?.writeTo(_tournament);
        return;
      }
      final nextIndex = stageIndex + 1;
      final nextStage = _runtime.build(
        _tournament.stages[nextIndex],
        _runtime.qualifiers(stage),
      );
      if (_tournament.runStages.length > nextIndex) {
        _tournament.runStages[nextIndex] = nextStage;
        _tournament.runStages.removeRange(
          nextIndex + 1,
          _tournament.runStages.length,
        );
      } else {
        _tournament.runStages.add(nextStage);
      }
      _tournament.activeStageIndex = nextIndex;
      _appendLog('Phase gestartet: ${_tournament.stages[nextIndex].name}.');
      if (++transitions > _tournament.stages.length) {
        throw StateError('Die Phasenfolge ist in der Simulation blockiert.');
      }
    }
  }

  void _startAvailableMatches() {
    if (!_autoStartMatches) return;
    var attempts = 0;
    while (!_isComplete && attempts++ <= _tournament.boardCount) {
      final stageIndex = _tournament.activeStageIndex;
      final unavailableBoards = {
        for (final entry in _boardAvailableAt.entries)
          if (entry.value > _elapsedSeconds) entry.key,
      };
      final schedule = _orderOfPlay.plan(
        _tournament,
        stageIndex,
        additionalBlockedBoards: unavailableBoards,
      );
      var startedCount = 0;
      for (final assignment in schedule.planned.where(
        (assignment) => assignment.block == 0,
      )) {
        final match = assignment.entry.match;
        final startTime = _simulationTime;
        if (!_orderOfPlay.start(
          _tournament,
          stageIndex,
          match,
          assignment.board,
          startedAt: startTime,
        )) {
          continue;
        }
        _durationByMatch[_keyForMatch(match)] = _matchDurationSeconds(
          assignment.entry.stageIndex,
          match,
        );
        _appendLog(
          'Partie automatisch gestartet: ${match.participantShortLabel} auf '
          '${_tournament.boardDisplayName(assignment.board)}.',
        );
        startedCount++;
      }
      if (startedCount > 0 || schedule.running.isNotEmpty) return;
      final nextBoardTime = _boardAvailableAt.values
          .where((time) => time > _elapsedSeconds)
          .fold<int?>(
            null,
            (next, time) => next == null || time < next ? time : next,
          );
      if (nextBoardTime == null) return;
      _elapsedSeconds = nextBoardTime;
    }
  }

  BoardSchedule _currentSchedule() {
    final unavailableBoards = {
      for (final entry in _boardAvailableAt.entries)
        if (entry.value > _elapsedSeconds) entry.key,
    };
    return _orderOfPlay.plan(
      _tournament,
      _tournament.activeStageIndex,
      additionalBlockedBoards: unavailableBoards,
    );
  }

  int _matchDurationSeconds(int stageIndex, GroupMatch match) {
    if (_mode == TournamentSimulationMode.randomStep) {
      final minimumSeconds = _minimumMinutes * 60;
      final maximumSeconds = _maximumMinutes * 60;
      return minimumSeconds +
          _random.nextInt(maximumSeconds - minimumSeconds + 1);
    }
    final format =
        _tournament.leagueMatch?.gameFormat ??
        _tournament.stages[stageIndex].gameFormat;
    final minutes = TournamentFormatPlanner(
      parameters: _planningParameters,
    ).estimatedMatchMinutes(format);
    return math.max(1, (minutes * 60).round()).toInt();
  }

  void _recordResult(GroupMatch match, int stageIndex) {
    _populateResult(match, stageIndex);
    if (match.isKratzer) return;
    final stage = _tournament.runStages[stageIndex];
    final format =
        _tournament.leagueMatch?.gameFormat ??
        _tournament.stages[stageIndex].gameFormat;
    final winnerRequired = MatchResultPolicy.requiresWinner(
      match: match,
      stage: stage,
    );
    final resultError = MatchResultPolicy.validateCompletedMatch(
      match: match,
      format: format,
      winnerRequired: winnerRequired,
    );
    if (resultError != null) throw StateError(resultError);
  }

  void _populateResult(GroupMatch match, int stageIndex) {
    if (match.isKratzer) {
      final eligible = match.scratchEligiblePlayers.isEmpty
          ? match.players
          : match.scratchEligiblePlayers;
      if (eligible.isEmpty) {
        throw StateError('Für ein Kratzer-Match fehlen Teilnehmer.');
      }
      match.scratchedPlayer = eligible[_random.nextInt(eligible.length)];
      return;
    }
    final format =
        _tournament.leagueMatch?.gameFormat ??
        _tournament.stages[stageIndex].gameFormat;
    final homeWins = _random.nextInt(2) == 0;
    final isGroupStage =
        _tournament.runStages[stageIndex] is GroupTournamentRunStage;
    if (format.allowsDraws &&
        isGroupStage &&
        !match.isDecider &&
        _random.nextInt(3) == 0) {
      final drawScore = format.bestOfLegs ~/ 2;
      match
        ..homeLegs = drawScore
        ..awayLegs = drawScore
        ..homeSets = null
        ..awaySets = null
        ..matchOutcome = MatchOutcome.draw
        ..outcomeWinnerParticipantId = null;
      return;
    }
    final legsToWin = format.bestOfLegs ~/ 2 + 1;
    if (format.bestOfSets > 1) {
      final setsToWin = format.bestOfSets ~/ 2 + 1;
      final setsLost = _random.nextInt(setsToWin);
      final homeSets = homeWins ? setsToWin : setsLost;
      final awaySets = homeWins ? setsLost : setsToWin;
      match
        ..homeSets = homeSets
        ..awaySets = awaySets
        ..homeLegs =
            homeSets * legsToWin + _extraLegsForSets(awaySets, legsToWin)
        ..awayLegs =
            awaySets * legsToWin + _extraLegsForSets(homeSets, legsToWin);
      match.clearOutcome();
      return;
    }
    final maximumLost = format.allowsDraws && !match.isDecider
        ? (legsToWin - 2).clamp(0, legsToWin - 1)
        : legsToWin - 1;
    final lostLegs = _random.nextInt(maximumLost + 1);
    match
      ..homeLegs = homeWins ? legsToWin : lostLegs
      ..awayLegs = homeWins ? lostLegs : legsToWin
      ..homeSets = null
      ..awaySets = null
      ..clearOutcome();
  }

  int _extraLegsForSets(int sets, int legsToWin) => List.generate(
    sets,
    (_) => _random.nextInt(legsToWin),
  ).fold<int>(0, (total, value) => total + value);

  void _maybeWithdrawPlayer(int stageIndex) {
    final threshold = (_dropoutProbabilityPercent * 1000).round();
    if (threshold == 0 || _random.nextInt(100000) >= threshold) return;
    final activePlayers = _tournament.players
        .where(
          (player) =>
              PlayerWithdrawalService.policy(_tournament, player) == null,
        )
        .toList();
    if (activePlayers.isEmpty) return;
    final player = activePlayers[_random.nextInt(activePlayers.length)];
    _tournament.withdrawals.add(
      PlayerWithdrawal(
        playerKey: PlayerWithdrawalService.key(player),
        mode: _withdrawalResultMode(_dropoutMode),
        createdAt: _simulationTime,
        stageIndex: stageIndex,
        isDisqualified:
            _dropoutMode == TournamentSimulationDropoutMode.disqualified,
      ),
    );
    const PlayerWithdrawalService().reconcile(_tournament);
    _runtime.advance(now: _simulationTime);
    _appendLog(
      '${player.name} scheidet simuliert aus '
      '(${_withdrawalModeLabel(_dropoutMode)}).',
    );
  }

  void _maybeApplyUnexpectedEvent(int stageIndex) {
    final threshold = (_unexpectedEventProbabilityPercent * 1000).round();
    if (threshold == 0 || _random.nextInt(100000) >= threshold) return;
    if (stageIndex < 0 || stageIndex >= _tournament.runStages.length) return;

    final stage = _tournament.runStages[stageIndex];
    final matches = _runtime.matches(stage);
    final completed = matches
        .where(
          (match) =>
              match.hasResult &&
              !match.isKratzer &&
              !match.isDecider &&
              (match.matchOutcome == MatchOutcome.regular ||
                  match.matchOutcome == MatchOutcome.draw),
        )
        .toList();
    final actions = <void Function()>[];

    if (completed.isNotEmpty) {
      actions.add(() {
        final match = completed[_random.nextInt(completed.length)];
        _populateResult(match, stageIndex);
        match.finishedAt = _simulationTime;
        _runtime.advance(now: _simulationTime);
        _appendLog(
          'Unvorhergesehenes Ereignis: Ergebnis korrigiert '
          '(${match.participantShortLabel}).',
        );
        _unexpectedEventPopups.add(
          'In Runde ${_roundLabel(match, stageIndex)} wurde das Ergebnis von '
          '${match.participantShortLabel} korrigiert.',
        );
      });
      actions.add(() {
        final match = completed[_random.nextInt(completed.length)];
        _resetSimulatedResult(match);
        _runtime.advance(now: _simulationTime);
        _appendLog(
          'Unvorhergesehenes Ereignis: Ergebnis zurückgesetzt '
          '(${match.participantShortLabel}).',
        );
        _unexpectedEventPopups.add(
          'In Runde ${_roundLabel(match, stageIndex)} wurde das Ergebnis von '
          '${match.participantShortLabel} zurückgesetzt.',
        );
      });
    }

    final outcomeCandidates = matches
        .where(
          (match) =>
              match.hasPlayers &&
              !match.isResolved &&
              !match.isKratzer &&
              !match.isDecider &&
              match.homePlayer != null &&
              match.awayPlayer != null,
        )
        .toList();
    if (outcomeCandidates.isNotEmpty) {
      actions.add(
        () => _applyUnexpectedOutcome(
          outcomeCandidates[_random.nextInt(outcomeCandidates.length)],
          stageIndex,
          MatchOutcome.walkover,
        ),
      );
      actions.add(
        () => _applyUnexpectedOutcome(
          outcomeCandidates[_random.nextInt(outcomeCandidates.length)],
          stageIndex,
          MatchOutcome.forfeit,
        ),
      );
      actions.add(
        () => _applyUnexpectedOutcome(
          outcomeCandidates[_random.nextInt(outcomeCandidates.length)],
          stageIndex,
          MatchOutcome.disqualified,
        ),
      );
      actions.add(() {
        final match =
            outcomeCandidates[_random.nextInt(outcomeCandidates.length)];
        _resetSimulatedResult(match);
        match.matchOutcome = MatchOutcome.abandoned;
        final round = _roundLabel(match, stageIndex);
        final message =
            'In Runde $round wurde die Partie ${match.participantShortLabel} '
            'unterbrochen (Wiederholung offen).';
        _appendLog('Unvorhergesehenes Ereignis: $message');
        _unexpectedEventPopups.add(message);
      });
      final voidableCandidates = outcomeCandidates
          .where(
            (match) => !MatchResultPolicy.requiresWinner(
              match: match,
              stage: stage,
            ),
          )
          .toList();
      if (voidableCandidates.isNotEmpty) {
        actions.add(() {
          final match =
              voidableCandidates[_random.nextInt(voidableCandidates.length)];
          _resetSimulatedResult(match);
          match
            ..isAnnulled = true
            ..matchOutcome = MatchOutcome.voided
            ..finishedAt = _simulationTime;
          _runtime.advance(now: _simulationTime);
          final round = _roundLabel(match, stageIndex);
          final message =
              'In Runde $round wurde die Partie '
              '${match.participantShortLabel} annulliert.';
          _appendLog('Unvorhergesehenes Ereignis: $message');
          _unexpectedEventPopups.add(message);
        });
      }
    }

    final availableBoards = [
      for (var board = 1; board <= _tournament.boardCount; board++)
        if (!_tournament.blockedBoards.contains(board) &&
            !_currentSchedule().blockingRunning.any(
              (entry) => entry.match.boardNumber == board,
            ))
          board,
    ];
    final playable = _orderOfPlay
        .entries(_tournament)
        .where(
          (entry) =>
              entry.stageIndex == stageIndex &&
              entry.match.hasPlayers &&
              !entry.match.isResolved &&
              entry.match.startedAt == null,
        )
        .toList();
    if (availableBoards.isNotEmpty && playable.isNotEmpty) {
      actions.add(() {
        final matchOffset = _random.nextInt(playable.length);
        final boardOffset = _random.nextInt(availableBoards.length);
        for (var matchIndex = 0; matchIndex < playable.length; matchIndex++) {
          final entry = playable[(matchOffset + matchIndex) % playable.length];
          for (
            var boardIndex = 0;
            boardIndex < availableBoards.length;
            boardIndex++
          ) {
            final board =
                availableBoards[(boardOffset + boardIndex) %
                    availableBoards.length];
            if (!_orderOfPlay.start(
              _tournament,
              stageIndex,
              entry.match,
              board,
              startedAt: _simulationTime,
            )) {
              continue;
            }
            _boardAvailableAt.remove(board);
            _durationByMatch[_keyForMatch(entry.match)] = _matchDurationSeconds(
              stageIndex,
              entry.match,
            );
            _appendLog(
              'Unvorhergesehenes Ereignis: Partie vorgezogen '
              '(${entry.match.participantShortLabel} auf '
              '${_tournament.boardDisplayName(board)}).',
            );
            return;
          }
        }
      });
    }

    final performanceEligible = completed
        .where(
          (match) =>
              match.homePlayer?.isTeam != true &&
              match.awayPlayer?.isTeam != true &&
              match.homePlayer != null &&
              match.awayPlayer != null,
        )
        .toList();
    if (performanceEligible.isNotEmpty) {
      actions.add(() {
        final match =
            performanceEligible[_random.nextInt(performanceEligible.length)];
        final players = [match.homePlayer!, match.awayPlayer!];
        final player = players[_random.nextInt(players.length)];
        match.bestPerformances = [
          ...match.bestPerformances,
          BestPerformance(
            type: BestPerformanceType.score180,
            playerName: player.name,
            playerProfileId: player.profileId,
            participantId: player.tournamentIdentity,
            value: 180,
            details: _simulatedBestPerformanceDetails,
          ),
        ];
        _appendLog(
          'Unvorhergesehenes Ereignis: Bestleistung 180 für '
          '${player.name} nachgetragen.',
        );
      });
    }

    if (actions.isEmpty) return;
    actions[_random.nextInt(actions.length)]();
  }

  String _roundLabel(GroupMatch match, int stageIndex) =>
      match.round > 0 ? '${match.round}' : (match.label ?? '${stageIndex + 1}');

  void _applyUnexpectedOutcome(
    GroupMatch match,
    int stageIndex,
    MatchOutcome outcome,
  ) {
    final home = match.homePlayer!;
    final away = match.awayPlayer!;
    final homeWins = _random.nextInt(2) == 0;
    final winner = homeWins ? home : away;
    final loser = homeWins ? away : home;
    final format =
        _tournament.leagueMatch?.gameFormat ??
        _tournament.stages[stageIndex].gameFormat;
    final legsToWin = format.bestOfLegs ~/ 2 + 1;
    final setsToWin = format.bestOfSets ~/ 2 + 1;

    if (format.bestOfSets > 1) {
      match
        ..homeSets = homeWins ? setsToWin : 0
        ..awaySets = homeWins ? 0 : setsToWin
        ..homeLegs = homeWins ? setsToWin * legsToWin : 0
        ..awayLegs = homeWins ? 0 : setsToWin * legsToWin;
    } else {
      match
        ..homeSets = null
        ..awaySets = null
        ..homeLegs = homeWins ? legsToWin : 0
        ..awayLegs = homeWins ? 0 : legsToWin;
    }
    if (outcome == MatchOutcome.forfeit) {
      match.startedAt ??= _simulationTime;
    } else {
      match.startedAt = null;
    }
    match
      ..isAnnulled = false
      ..matchOutcome = outcome
      ..outcomeWinnerParticipantId = winner.tournamentIdentity
      ..boardNumber = null
      ..finishedAt = _simulationTime;
    _durationByMatch.remove(_keyForMatch(match));
    _runtime.advance(now: _simulationTime);
    final round = _roundLabel(match, stageIndex);
    final message = switch (outcome) {
      MatchOutcome.walkover =>
        'In Runde $round ist ${loser.name} gegen ${winner.name} nicht angetreten.',
      MatchOutcome.forfeit =>
        'In Runde $round hat ${loser.name} während des Matches gegen '
            '${winner.name} aufgegeben.',
      MatchOutcome.disqualified =>
        'In Runde $round wurde ${loser.name} gegen ${winner.name} '
            'disqualifiziert.',
      _ =>
        'In Runde $round ist bei ${match.participantShortLabel} ein '
            'Ereignis aufgetreten.',
    };
    _appendLog('Unvorhergesehenes Ereignis: $message');
    _unexpectedEventPopups.add(message);
  }

  void _resetSimulatedResult(GroupMatch match) {
    match
      ..homeLegs = null
      ..awayLegs = null
      ..homeSets = null
      ..awaySets = null
      ..clearOutcome()
      ..isAnnulled = false
      ..startedAt = null
      ..startedPlayers = null
      ..boardNumber = null
      ..finishedAt = null
      ..bestPerformances = match.bestPerformances
          .where(
            (performance) =>
                performance.details != _simulatedBestPerformanceDetails,
          )
          .toList();
  }

  WithdrawalResultMode _withdrawalResultMode(
    TournamentSimulationDropoutMode mode,
  ) => switch (mode) {
    TournamentSimulationDropoutMode.loseOpen => WithdrawalResultMode.loseOpen,
    TournamentSimulationDropoutMode.loseAll => WithdrawalResultMode.loseAll,
    TournamentSimulationDropoutMode.ignoreOpen =>
      WithdrawalResultMode.ignoreOpen,
    TournamentSimulationDropoutMode.ignoreAll => WithdrawalResultMode.ignoreAll,
    TournamentSimulationDropoutMode.disqualified =>
      WithdrawalResultMode.loseOpen,
  };

  String _withdrawalModeLabel(TournamentSimulationDropoutMode mode) =>
      switch (mode) {
        TournamentSimulationDropoutMode.loseOpen =>
          'Rückzug: offene Spiele als Niederlage',
        TournamentSimulationDropoutMode.loseAll =>
          'Rückzug: alle Spiele als Niederlage',
        TournamentSimulationDropoutMode.ignoreOpen =>
          'Rückzug: offene Spiele ohne Wertung',
        TournamentSimulationDropoutMode.ignoreAll =>
          'Rückzug: alle Spiele ohne Wertung',
        TournamentSimulationDropoutMode.disqualified => 'Disqualifikation',
      };

  DateTime get _simulationTime =>
      _origin.add(Duration(seconds: _elapsedSeconds));

  List<GroupMatch> _allMatches() => [
    for (final stage in _tournament.runStages) ..._runtime.matches(stage),
  ];

  String _keyForMatch(GroupMatch match) {
    for (
      var stageIndex = 0;
      stageIndex < _tournament.runStages.length;
      stageIndex++
    ) {
      final matches = _runtime.matches(_tournament.runStages[stageIndex]);
      for (var matchIndex = 0; matchIndex < matches.length; matchIndex++) {
        if (identical(matches[matchIndex], match)) {
          return '$stageIndex:$matchIndex';
        }
      }
    }
    throw StateError('Simulationspartie ist keiner Turnierphase zugeordnet.');
  }

  void _activateStage(int index) {
    _runtime.activate(index);
    _tournament.activeStageIndex = index;
  }

  _SimulationSnapshot _takeSnapshot() => _SimulationSnapshot(
    tournament: _tournament.toJson(),
    elapsedSeconds: _elapsedSeconds,
    randomState: _random.state,
    boardAvailableAt: Map<int, int>.from(_boardAvailableAt),
    durationByMatch: Map<String, int>.from(_durationByMatch),
    eventLog: List<String>.from(_eventLog),
    isComplete: _isComplete,
    isStageComplete: _isStageComplete,
  );

  void _appendLog(String event) {
    final minutes = _elapsedSeconds ~/ 60;
    final hours = minutes ~/ 60;
    final time = hours > 0
        ? '${hours.toString().padLeft(2, '0')}:'
              '${(minutes % 60).toString().padLeft(2, '0')}'
        : '${minutes.toString().padLeft(2, '0')}:'
              '${(_elapsedSeconds % 60).toString().padLeft(2, '0')}';
    _eventLog.add('$time · $event');
  }

  void _restoreSnapshot(_SimulationSnapshot snapshot) {
    _tournament = CreatedTournament.fromJson(snapshot.tournament);
    _elapsedSeconds = snapshot.elapsedSeconds;
    _random = _SimulationRandom(_seed)..state = snapshot.randomState;
    _boardAvailableAt
      ..clear()
      ..addAll(snapshot.boardAvailableAt);
    _durationByMatch
      ..clear()
      ..addAll(snapshot.durationByMatch);
    _eventLog
      ..clear()
      ..addAll(snapshot.eventLog);
    _isComplete = snapshot.isComplete;
    _isStageComplete = snapshot.isStageComplete;
    if (_tournament.leagueMatch == null) {
      _leagueRuntime = null;
    } else {
      _leagueRuntime = LeagueBoardRuntime(_tournament)..installOn(_tournament);
    }
    _runtime = _runtimeFactory(_tournament);
    _activateStage(_tournament.activeStageIndex);
  }
}

class _SimulationSnapshot {
  const _SimulationSnapshot({
    required this.tournament,
    required this.elapsedSeconds,
    required this.randomState,
    required this.boardAvailableAt,
    required this.durationByMatch,
    required this.eventLog,
    required this.isComplete,
    required this.isStageComplete,
  });

  final Map<String, dynamic> tournament;
  final int elapsedSeconds;
  final int randomState;
  final Map<int, int> boardAvailableAt;
  final Map<String, int> durationByMatch;
  final List<String> eventLog;
  final bool isComplete;
  final bool isStageComplete;
}

class _SimulationRandom {
  _SimulationRandom(int seed) : state = seed & 0xFFFFFFFF {
    if (state == 0) state = 0x6D2B79F5;
  }

  int state;

  int nextInt(int maximum) {
    if (maximum < 1) throw ArgumentError.value(maximum, 'maximum');
    var value = state;
    value ^= (value << 13) & 0xFFFFFFFF;
    value ^= value >> 17;
    value ^= (value << 5) & 0xFFFFFFFF;
    state = value & 0xFFFFFFFF;
    return state % maximum;
  }
}
