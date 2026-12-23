part of '../../../../tournament_workspace.dart';

String _bestPerformanceActivityKey(Map<String, dynamic> performance) =>
    jsonEncode(performance);

enum _TieResolutionChoice { random, deciderRoundRobin, deciderShared, manual }

enum _KoCorrectionPolicy { transfer, reset }

const _randomKratzerHandicapSelection = '__random_kratzer_handicap__';

class TournamentRunPage extends StatelessWidget {
  const TournamentRunPage({
    super.key,
    required this.tournament,
    this.runController,
    this.tournamentStorage,
  });

  final CreatedTournament tournament;
  final TournamentRunController? runController;
  final TournamentStorage? tournamentStorage;

  @override
  Widget build(BuildContext context) =>
      tournament.importedArchive != null &&
          !tournament.importedArchive!.usesNativeLogic
      ? ChallongeArchivePage(tournament: tournament)
      : _LiveTournamentRunPage(
          tournament: tournament,
          runController: runController,
          tournamentStorage: tournamentStorage,
        );
}

class _LiveTournamentRunPage extends StatefulWidget {
  const _LiveTournamentRunPage({
    required this.tournament,
    this.runController,
    this.tournamentStorage,
  });
  final CreatedTournament tournament;
  final TournamentRunController? runController;
  final TournamentStorage? tournamentStorage;
  @override
  State<_LiveTournamentRunPage> createState() => _TournamentRunPageState();
}

class _TournamentRunPageState extends State<_LiveTournamentRunPage>
    with WidgetsBindingObserver {
  bool _leaving = false;
  bool _allowPop = false;
  bool _backgrounded = false;
  bool _savingRankingSelection = false;
  bool _savingLeagueSettings = false;
  bool _savingTieBreakerSettings = false;
  bool _savingRunningRulesSettings = false;
  RunningRulesDraft? _runningRulesDraft;
  int? _runningRulesDraftStageIndex;
  bool _tieBreakEloRatingsLoaded = false;
  Map<String, int> _tieBreakEloRatings = const {};
  bool _savingKratzerHandicapSettings = false;
  Process? _secondScreenProcess;
  bool _secondScreenFallbackActive = false;
  bool _openingSecondScreen = false;
  int _secondScreenLaunchGeneration = 0;
  Timer? _secondScreenInfoPollTimer;
  bool _secondScreenInfoVisible = false;
  bool _secondScreenDetected = false;
  bool _groupEndReviewDialogOpen = false;
  String? _groupEndReviewRequestId;
  bool _groupEndReviewCancelledRemotely = false;
  bool _groupEndReviewConfirmedRemotely = false;
  int? _tieBreakerDraftStageIndex;
  List<String> _tieBreakerDraft = const [];
  Future<void> _checkpoint() {
    _leagueRuntime?.writeTo(widget.tournament);
    return _runController.saveProgress(
      tournament: widget.tournament,
      activeStageIndex: _activeStageIndex,
      completedStageIndexes: _completedStageIndexes,
    );
  }

  Future<void> _leaveTournament({bool home = false}) async {
    if (_leaving) return;
    _leaving = true;
    try {
      await _checkpoint();
      if (!mounted) return;
      setState(() => _allowPop = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (home) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        } else {
          Navigator.of(context).pop(widget.tournament);
        }
      });
    } catch (_) {
      _leaving = false;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Speichern fehlgeschlagen. Bitte erneut zurückgehen.',
            ),
          ),
        );
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _backgrounded = state != AppLifecycleState.resumed;
    if (_backgrounded) {
      unawaited(
        _checkpoint().catchError((Object error) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Turnier konnte nicht zwischengespeichert werden.',
                ),
              ),
            );
          }
        }),
      );
    } else if (!_leaving) {
      unawaited(_saveTournamentProgress());
    }
  }

  int _activeStageIndex = 0;
  int _viewStageIndex = 0;
  StageViewMode _stageViewMode = StageViewMode.dashboard;
  final Map<TournamentGroup, (String, List<PlayerStanding>)> _standingsCache =
      {};
  String? _directorSaveError;
  GroupMatch? _requestedResultMatch;

  int _stageIndexForMatch(GroupMatch match) {
    final tournament = _simulation?.tournament ?? widget.tournament;
    for (var index = 0; index < tournament.runStages.length; index++) {
      final stage = tournament.runStages[index];
      if (stage is GroupTournamentRunStage &&
          stage.groups.any(
            (group) =>
                group.matches.contains(match) ||
                group.placementMatches.contains(match) ||
                group.knockoutRounds.any((round) => round.contains(match)),
          )) {
        return index;
      }
      if (stage is KnockoutTournamentRunStage &&
          (stage.rounds.any((round) => round.contains(match)) ||
              stage.placementMatches.contains(match))) {
        return index;
      }
    }
    return _activeStageIndex;
  }

  void _openPlayedMatch(GroupMatch match) {
    setState(() {
      _requestedResultMatch = match;
      _viewStageIndex = _stageIndexForMatch(match);
      _stageViewMode = StageViewMode.results;
    });
  }

  void _showNextStagePreview() {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        child: TournamentSecondScreenView(
          tournament: widget.tournament,
          isStandaloneWindow: true,
          showNextStagePreviewInitially: true,
          onClose: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }

  void _showStandings() {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        child: TournamentSecondScreenView(
          tournament: widget.tournament,
          isStandaloneWindow: true,
          standingsOnly: true,
          onClose: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }

  Future<void> _renamePlayer(TournamentPlayer player) async {
    if (player.profileId != null) return;
    final controller = TextEditingController(text: player.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Teilnehmer umbenennen'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Neuer Name',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Speichern'),
          ),
        ],
      ),
    );
    if (newName != null && newName.isNotEmpty && newName != player.name) {
      final oldName = player.name;
      final updatedPlayer = player.copyWith(name: newName);
      setState(() {
        final t = widget.tournament;
        final pIdx = t.players.indexOf(player);
        if (pIdx != -1) {
          t.players[pIdx] = updatedPlayer;
          final league = t.leagueMatch;
          if (league != null) {
            final homeCount = league.homePlayers.length;
            if (pIdx < homeCount) {
              league.homePlayers[pIdx] = newName;
            } else if (pIdx < homeCount + league.awayPlayers.length) {
              league.awayPlayers[pIdx - homeCount] = newName;
            }
          }
        }
        for (final stage in t.runStages) {
          if (stage is GroupTournamentRunStage) {
            for (final g in stage.groups) {
              final gIdx = g.players.indexOf(player);
              if (gIdx != -1) {
                g.players[gIdx] = updatedPlayer;
              }
              for (final m in g.matches) {
                if (m.homePlayer == player) m.homePlayer = updatedPlayer;
                if (m.awayPlayer == player) m.awayPlayer = updatedPlayer;
              }
            }
          } else if (stage is KnockoutTournamentRunStage) {
            for (final round in stage.rounds) {
              for (final m in round) {
                if (m.homePlayer == player) m.homePlayer = updatedPlayer;
                if (m.awayPlayer == player) m.awayPlayer = updatedPlayer;
              }
            }
            for (final m in stage.placementMatches) {
              if (m.homePlayer == player) m.homePlayer = updatedPlayer;
              if (m.awayPlayer == player) m.awayPlayer = updatedPlayer;
            }
          }
        }
        t.addActivity(
          'player_renamed',
          'Teilnehmer umbenannt: $oldName → $newName',
        );
      });
      await _saveTournamentProgress();
    }
  }

  bool get _canReorderTournamentPlayers =>
      _canAdjustParticipants &&
      widget.tournament.stages.isNotEmpty &&
      widget.tournament.runStages.isNotEmpty &&
      widget.tournament.stages.every((stage) => !stage.isGroupStage) &&
      widget.tournament.runStages.every(
        (stage) => stage is KnockoutTournamentRunStage,
      ) &&
      _isKnockoutStageType(widget.tournament.stages.first.type) &&
      widget.tournament.runStages.first is KnockoutTournamentRunStage;

  Future<void> _reorderTournamentPlayers(int oldIndex, int newIndex) async {
    if (!_canReorderTournamentPlayers) return;
    final players = List<TournamentPlayer>.of(widget.tournament.players);
    if (oldIndex == newIndex ||
        oldIndex < 0 ||
        oldIndex >= players.length ||
        newIndex < 0 ||
        newIndex > players.length) {
      return;
    }

    final movedPlayer = players.removeAt(oldIndex);
    final insertionIndex = newIndex.clamp(0, players.length);
    players.insert(insertionIndex, movedPlayer);
    setState(() {
      widget.tournament.players = players;
      widget.tournament.runStages[0] = _buildRunStageFromPlayers(
        widget.tournament.stages.first,
        players,
      );
      widget.tournament.addActivity(
        'players_reseeded',
        'Teilnehmerreihenfolge für die Setzung angepasst',
      );
    });
    await _saveTournamentProgress();
  }

  Widget _playerManagementTile(
    TournamentPlayer player, {
    Key? key,
    Widget? leading,
  }) {
    final canWithdrawDuringRun =
        widget.tournament.finishedAt == null &&
        PlayerWithdrawalService.policy(widget.tournament, player) == null &&
        !_canAdjustParticipants &&
        _simulation == null &&
        (_hasRecordedTournamentResults() || _hasStartedMatches);
    final activeStage = _activeStageIndex < widget.tournament.runStages.length
        ? widget.tournament.runStages[_activeStageIndex]
        : null;
    final eliminatedInKratzer =
        activeStage is KnockoutTournamentRunStage &&
        activeStage.isKratzer &&
        activeStage.participants.contains(player) &&
        activeStage.livesRemainingFor(player) <= 0;
    return ListTile(
      key: key,
      leading: leading,
      contentPadding: EdgeInsets.zero,
      title: Text(player.name),
      subtitle: Wrap(
        spacing: 8,
        runSpacing: 2,
        children: [
          if (PlayerWithdrawalService.policy(widget.tournament, player) != null)
            const Text(
              'Ausgeschieden / Zurückgezogen',
              style: TextStyle(color: Colors.red),
            ),
          if (eliminatedInKratzer)
            const Text('Ausgeschieden', style: TextStyle(color: Colors.red)),
          if (player.profileId != null)
            const Text('Name aus Spielerkatalog · Umbenennen gesperrt'),
        ],
      ),
      trailing: Wrap(
        spacing: 4,
        children: [
          if (widget.tournament.finishedAt == null &&
              _restorableWithdrawal(player) != null)
            IconButton(
              tooltip: 'Teilnehmer in dieser Phase wieder aufnehmen',
              icon: const Icon(Icons.person_add_alt_1_outlined, size: 20),
              onPressed: () {
                final withdrawal = _restorableWithdrawal(player);
                if (withdrawal != null) {
                  _restoreWithdrawnPlayer(player, withdrawal);
                }
              },
            ),
          if (player.profileId == null)
            IconButton(
              tooltip: 'Teilnehmer umbenennen',
              icon: const Icon(Icons.edit_outlined, size: 20),
              onPressed: () => _renamePlayer(player),
            ),
          if (widget.tournament.finishedAt == null &&
              PlayerWithdrawalService.policy(widget.tournament, player) ==
                  null &&
              _canAdjustParticipants)
            IconButton(
              tooltip: 'Teilnehmer entfernen',
              icon: const Icon(
                Icons.person_remove_outlined,
                size: 20,
                color: Colors.red,
              ),
              onPressed: () => _removeParticipant(player),
            ),
          if (canWithdrawDuringRun)
            Tooltip(
              message:
                  'Teilnehmer zurückziehen; bereits eingetragene Ergebnisse bleiben erhalten.',
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  foregroundColor: Colors.red,
                ),
                icon: const Icon(
                  Icons.person_off_outlined,
                  size: 18,
                  color: Colors.red,
                ),
                onPressed: () => _withdrawPlayer(player),
                label: const Text('Zurückziehen'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _playerManagementCard({
    required String title,
    required List<TournamentPlayer> players,
  }) => Card(
    child: ExpansionTile(
      leading: const Icon(Icons.people_alt_outlined),
      title: Text(title),
      subtitle: const Text(
        'Vor dem ersten Spiel entfernen; nach Spielstart über das Person-minus-Symbol zurückziehen.',
      ),
      childrenPadding: const EdgeInsets.symmetric(horizontal: 16),
      children: [
        if (_canReorderTournamentPlayers)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Teilnehmer ziehen, um die Setzung festzulegen.'),
            ),
          ),
        if (_canAdjustParticipants || _canAddKratzerParticipant)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _addParticipantFromPlayersSection,
                icon: const Icon(Icons.person_add_alt_1_outlined),
                label: const Text('Teilnehmer hinzufügen'),
              ),
            ),
          ),
        if (_canReorderTournamentPlayers)
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: players.length,
            onReorderItem: _reorderTournamentPlayers,
            itemBuilder: (context, index) {
              final player = players[index];
              return _playerManagementTile(
                player,
                key: ValueKey(player),
                leading: ReorderableDragStartListener(
                  index: index,
                  child: const Tooltip(
                    message: 'Teilnehmer ziehen, um die Setzung zu ändern',
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Icon(Icons.drag_handle),
                    ),
                  ),
                ),
              );
            },
          )
        else
          for (final player in players) _playerManagementTile(player),
      ],
    ),
  );

  List<Widget> _playerManagementSections() {
    final league = widget.tournament.leagueMatch;
    if (league == null) {
      return [
        _playerManagementCard(
          title: 'Teilnehmer (${widget.tournament.players.length})',
          players: widget.tournament.players,
        ),
      ];
    }

    return [
      LeagueTournamentPlayerSections(
        leagueMatch: league,
        players: widget.tournament.players,
        playerTileBuilder: (player) => _playerManagementTile(player),
        onAddReservePlayer: _savingLeagueSettings
            ? null
            : (teamSide) => _addLeagueReservePlayer(teamSide),
      ),
    ];
  }

  Widget _leagueTeamSettingsCard() {
    final league = widget.tournament.leagueMatch!;
    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.groups_outlined),
        title: const Text('Teamoptionen'),
        subtitle: const Text('Auswechselungen und Doppelaufstellungen'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          for (var teamSide = 0; teamSide < 2; teamSide++) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                teamSide == 0 ? league.homeTeam : league.awayTeam,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                '${league.substitutionBudgetRemaining(teamSide)} von '
                '${league.substitutionLimitFor(teamSide)} Auswechselungen '
                'verfügbar',
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: ValueKey(
                    teamSide == 0
                        ? 'league-substitutions-home'
                        : 'league-substitutions-away',
                  ),
                  onPressed: _savingLeagueSettings
                      ? null
                      : () => _substituteLeagueTeam(teamSide),
                  icon: const Icon(Icons.swap_horiz),
                  label: const Text('Auswechselungen'),
                ),
                OutlinedButton.icon(
                  onPressed: _savingLeagueSettings
                      ? null
                      : () => _assignLeagueDoublePartners(teamSide),
                  icon: const Icon(Icons.group_add_outlined),
                  label: const Text('Doppelpartner zuweisen'),
                ),
                if (league.variant == LeagueMatchVariant.adjusted) ...[
                  OutlinedButton.icon(
                    key: ValueKey(
                      teamSide == 0
                          ? 'league-add-substitution-home'
                          : 'league-add-substitution-away',
                    ),
                    onPressed:
                        _savingLeagueSettings ||
                            !league.canAddSubstitutionBudget(teamSide)
                        ? null
                        : () => _addLeagueSubstitution(teamSide),
                    icon: const Icon(Icons.swap_vert_outlined),
                    label: Text(
                      league.canAddSubstitutionBudget(teamSide)
                          ? 'Auswechselung hinzufügen'
                          : 'Maximum erreicht',
                    ),
                  ),
                ],
              ],
            ),
            if (teamSide == 0) const Divider(height: 24),
          ],
        ],
      ),
    );
  }

  Future<void> _withdrawPlayer([TournamentPlayer? selectedPlayer]) async {
    final rule = await showDialog<PlayerWithdrawal>(
      context: context,
      builder: (_) => PlayerWithdrawalDialog(
        tournament: widget.tournament,
        stageIndex: _activeStageIndex,
        initialPlayer: selectedPlayer,
      ),
    );
    if (rule == null || !mounted) return;
    try {
      setState(() {
        final affected =
            const OrderOfPlayController()
                .entries(widget.tournament)
                .where(
                  (e) => [e.match.homePlayer, e.match.awayPlayer].any(
                    (p) =>
                        p != null &&
                        PlayerWithdrawalService.key(p) == rule.playerKey,
                  ),
                )
                .map((e) => e.stageIndex)
                .toList()
              ..sort();
        widget.tournament.withdrawals.add(rule);
        _advanceKnockoutWinners();
        if (rule.retroactive &&
            affected.isNotEmpty &&
            affected.first < _activeStageIndex) {
          _activeStageIndex = affected.first;
          _viewStageIndex = _activeStageIndex;
          _ensureRunningRulesDraft();
          _completedStageIndexes.removeWhere((i) => i >= _activeStageIndex);
          widget.tournament.completedStageIndexes.removeWhere(
            (i) => i >= _activeStageIndex,
          );
          widget.tournament.finishedAt = null;
          for (
            var i = _activeStageIndex + 1;
            i < widget.tournament.runStages.length;
            i++
          ) {
            final incoming = _advancingPlayersFromStage(
              widget.tournament.runStages[i - 1],
            );
            widget.tournament.runStages[i] = _buildRunStageFromPlayers(
              widget.tournament.stages[i],
              incoming,
            );
          }
        }
        _ensureGroupDeciders();
      });
      await _runController.saveProgressWithIntent(
        tournament: widget.tournament,
        activeStageIndex: _activeStageIndex,
        completedStageIndexes: _completedStageIndexes,
        allowUnfinishingCompleted: rule.retroactive,
        trashReason: rule.retroactive ? TournamentTrashReason.reopened : null,
      );
      _queueAchievementRefresh(null, forceHistoricalUnlockRefresh: true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Ausstieg konnte nicht sicher gespeichert werden. Bitte Berechtigung prüfen und erneut speichern.',
            ),
          ),
        );
      }
    }
  }

  PlayerWithdrawal? _restorableWithdrawal(TournamentPlayer player) {
    final withdrawal = PlayerWithdrawalService.policy(
      widget.tournament,
      player,
    );
    if (withdrawal == null ||
        !const PlayerWithdrawalService().canRestore(
          withdrawal,
          _activeStageIndex,
        )) {
      return null;
    }
    return withdrawal;
  }

  Future<void> _restoreWithdrawnPlayer(
    TournamentPlayer player,
    PlayerWithdrawal withdrawal,
  ) async {
    final annulResults = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Teilnehmer wieder aufnehmen?'),
        content: Text(
          '„${player.name}“ wird wieder in das Turnier aufgenommen. '
          'Sollen alle durch den Ausstieg eingetragenen Partien annulliert '
          'und ihre vorherigen Ergebnisse, Zeiten und Auszeichnungen '
          'wiederhergestellt werden?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Ergebnisse beibehalten'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Annullieren und aufnehmen'),
          ),
        ],
      ),
    );
    if (annulResults == null || !mounted) return;
    final service = const PlayerWithdrawalService();
    if (!service.canRestore(withdrawal, _activeStageIndex)) return;
    setState(() {
      if (!service.remove(
        widget.tournament,
        withdrawal,
        annulResults: annulResults,
      )) {
        return;
      }
      _advanceKnockoutWinners(startStageIndex: withdrawal.stageIndex ?? 0);
      _ensureGroupDeciders(startStageIndex: withdrawal.stageIndex ?? 0);
      widget.tournament.addActivity(
        'player_reinstated',
        'Teilnehmer ${player.name} wieder aufgenommen; '
            'durch Ausstieg eingetragene Partien '
            '${annulResults ? 'annulliert' : 'beibehalten'}',
      );
    });
    await _saveTournamentProgress(checkAchievementInputs: true);
  }

  bool get _hasStartedMatches => widget.tournament.runStages.any(
    (stage) => _matchesForStage(stage).any((match) => match.startedAt != null),
  );

  bool get _canAdjustParticipants =>
      widget.tournament.finishedAt == null &&
      _simulation == null &&
      !_hasRecordedTournamentResults() &&
      !_hasStartedMatches;

  bool get _canAddKratzerParticipant {
    final stageIndex = _activeStageIndex;
    if (widget.tournament.finishedAt != null ||
        _simulation != null ||
        _savingKratzerHandicapSettings ||
        stageIndex < 0 ||
        stageIndex >= widget.tournament.runStages.length) {
      return false;
    }
    final stage = widget.tournament.runStages[stageIndex];
    return stage is KnockoutTournamentRunStage && stage.isKratzer;
  }

  Future<void> _addParticipantFromPlayersSection() async {
    if (_canAddKratzerParticipant) {
      final stage = widget.tournament.runStages[_activeStageIndex];
      if (stage is KnockoutTournamentRunStage) {
        await _addKratzerParticipant(stage);
      }
      return;
    }
    await _addParticipantToTournament();
  }

  Set<String> _enabledPlannerModes() {
    final modes = <String>{};
    for (final stage in widget.tournament.stages) {
      if (stage.isGroupStage) {
        final groupTypes = stage.groupPlayTypes.isEmpty
            ? [stage.groupPlayType]
            : stage.groupPlayTypes;
        modes.addAll(groupTypes.map((type) => 'groups:$type'));
      } else {
        modes.add(stage.type);
      }
    }
    return modes
        .where(TournamentPlanningRequest.modeLabels.containsKey)
        .toSet();
  }

  Future<String?> _promptParticipantName() async {
    return showDialog<String>(
      context: context,
      builder: (context) => const _ParticipantNameDialog(),
    );
  }

  Future<bool?> _confirmParticipantFormatAdjustment({
    required String action,
    required String title,
    String? message,
  }) => showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(
        message ??
            'Möchtest du das Turnierformat für die neue Teilnehmerzahl automatisch anpassen?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );

  Future<void> _addParticipantToTournament() async {
    if (!_canAdjustParticipants) return;
    final source = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Teilnehmer hinzufügen'),
        content: const Text(
          'Wähle aus, ob du einen neuen Namen eingeben oder einen Teilnehmer aus dem Katalog übernehmen möchtest.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'catalog'),
            child: const Text('Aus Spielerkatalog auswählen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'manual'),
            child: const Text('Neuen Namen'),
          ),
        ],
      ),
    );
    if (source == null || !mounted) return;

    if (source == 'manual') {
      final name = (await _promptParticipantName())?.trim();
      if (name == null || name.isEmpty || !mounted) return;
      if (widget.tournament.players.any(
        (player) => player.name.trim().toLowerCase() == name.toLowerCase(),
      )) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Dieser Teilnehmer ist bereits eingetragen.'),
          ),
        );
        return;
      }
      final confirmed = await _confirmParticipantFormatAdjustment(
        action: 'Turnierformat anpassen',
        title: 'Teilnehmer hinzufügen',
      );
      if (confirmed != true || !mounted || !_canAdjustParticipants) return;
      await _planParticipantChange([
        ...widget.tournament.players,
        TournamentPlayer.create(name: name, isGenerated: false),
      ]);
      return;
    }

    final profiles = await LocalAppDatabase().loadPlayerProfiles();
    if (!mounted) return;
    // ignore: use_build_context_synchronously
    final selectedProfiles = await showDialog<List<PlayerProfile>>(
      context: context,
      barrierDismissible: false,
      builder: (context) => PlayerProfilePickerDialog(
        profiles: profiles,
        selectedProfileIds: {
          for (final player in widget.tournament.players)
            if (player.profileId != null) player.profileId!,
        },
        createPlayer: (firstName, lastName) => LocalAppDatabase()
            .createPlayerProfile(firstName: firstName, lastName: lastName),
      ),
    );
    if (selectedProfiles == null || !mounted) return;

    final candidates = selectedProfiles
        .where(
          (profile) => !widget.tournament.players.any(
            (player) => player.profileId == profile.id,
          ),
        )
        .map(
          (profile) => TournamentPlayer.create(
            profileId: profile.id,
            name: profile.displayName,
            isGenerated: false,
            compactName: profile.compactDisplayName,
          ),
        )
        .toList();
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Keine neuen Teilnehmer ausgewählt.')),
      );
      return;
    }
    final confirmed = await _confirmParticipantFormatAdjustment(
      action: 'Turnierformat anpassen',
      title: 'Teilnehmer aus Katalog hinzufügen',
    );
    if (confirmed != true || !mounted || !_canAdjustParticipants) return;
    await _planParticipantChange([...widget.tournament.players, ...candidates]);
  }

  Future<void> _addKratzerParticipant(KnockoutTournamentRunStage stage) async {
    final stageIndex = _activeStageIndex;
    if (_savingKratzerHandicapSettings ||
        widget.tournament.finishedAt != null ||
        stageIndex >= widget.tournament.runStages.length ||
        !identical(widget.tournament.runStages[stageIndex], stage) ||
        !stage.isKratzer) {
      return;
    }

    final source = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Teilnehmer zum Kratzer-Turnier hinzufügen'),
        content: const Text(
          'Neue Teilnehmer können mit dem gewählten Lebensstand ab der nächsten Begegnung mitspielen.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'catalog'),
            child: const Text('Aus Spielerkatalog auswählen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'manual'),
            child: const Text('Neuen Namen'),
          ),
        ],
      ),
    );
    if (source == null || !mounted) return;

    List<TournamentPlayer> candidates;
    if (source == 'manual') {
      final name = (await _promptParticipantName())?.trim();
      if (name == null || name.isEmpty || !mounted) return;
      if (_isDuplicateTournamentPlayer(name: name)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Dieser Teilnehmer ist bereits eingetragen.'),
          ),
        );
        return;
      }
      candidates = [TournamentPlayer.create(name: name, isGenerated: false)];
    } else {
      final profiles = await LocalAppDatabase().loadPlayerProfiles();
      if (!mounted) return;
      final selectedProfiles = await showDialog<List<PlayerProfile>>(
        context: context,
        barrierDismissible: false,
        builder: (context) => PlayerProfilePickerDialog(
          profiles: profiles,
          selectedProfileIds: {
            for (final player in widget.tournament.players)
              if (player.profileId != null) player.profileId!,
          },
          createPlayer: (firstName, lastName) => LocalAppDatabase()
              .createPlayerProfile(firstName: firstName, lastName: lastName),
        ),
      );
      if (selectedProfiles == null || !mounted) return;
      candidates = [
        for (final profile in selectedProfiles)
          if (!_isDuplicateTournamentPlayer(profileId: profile.id))
            TournamentPlayer.create(
              profileId: profile.id,
              name: profile.displayName,
              isGenerated: false,
              compactName: profile.compactDisplayName,
            ),
      ];
    }
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Keine neuen Teilnehmer ausgewählt.')),
      );
      return;
    }
    if (stage.participants.length + candidates.length >
        KratzerEngine.maximumParticipants) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Ein Kratzer-Turnier darf höchstens 500 Teilnehmer enthalten.',
          ),
        ),
      );
      return;
    }

    final currentLives = stage.participants.isEmpty
        ? const <int>[]
        : [
            for (final player in stage.participants)
              stage.livesRemainingFor(player),
          ];
    final averageLives = currentLives.isEmpty
        ? stage.eliminationLossLimit
        : (currentLives.reduce((left, right) => left + right) /
                  currentLives.length)
              .round()
              .clamp(1, stage.eliminationLossLimit)
              .toInt();
    var selectedStartingLives = averageLives;
    final startingLives = await showDialog<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Lebensstand beim Einstieg'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${candidates.length} neue ${candidates.length == 1 ? 'Person steigt' : 'Personen steigen'} mit dem gewählten Lebensstand ab der nächsten Begegnung ein.',
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: KratzerLifeIndicator(
                  lives: selectedStartingLives,
                  maximumLives: stage.eliminationLossLimit,
                  style: stage.kratzerLifeDisplayStyle,
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                initialValue: selectedStartingLives,
                decoration: const InputDecoration(
                  labelText: 'Leben beim Einstieg',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (
                    var lives = 1;
                    lives <= stage.eliminationLossLimit;
                    lives++
                  )
                    DropdownMenuItem(
                      value: lives,
                      child: Text('$lives ${lives == 1 ? 'Leben' : 'Leben'}'),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setDialogState(() => selectedStartingLives = value);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, selectedStartingLives),
              child: const Text('Hinzufügen'),
            ),
          ],
        ),
      ),
    );
    if (startingLives == null || !mounted) return;

    final entrants = [
      for (final player in candidates)
        player.copyWith(
          kratzerStartingScratches: stage.eliminationLossLimit - startingLives,
        ),
    ];
    final previousPlayers = widget.tournament.players;
    final previousStage = stage;
    final updatedStage = _copyKratzerRunStage(
      stage,
      rounds: stage.rounds,
      participants: [...stage.participants, ...entrants],
    );
    setState(() {
      _savingKratzerHandicapSettings = true;
      widget.tournament.players = [...previousPlayers, ...entrants];
      widget.tournament.runStages[stageIndex] = updatedStage;
      widget.tournament.addActivity(
        'kratzer_participant_joined',
        '${entrants.map((player) => player.name).join(', ')} '
            'steigt mit $startingLives ${startingLives == 1 ? 'Leben' : 'Leben'} ins Kratzer-Turnier ein',
      );
    });
    try {
      await _saveTournamentProgress(propagateError: true);
      if (mounted) setState(() => _savingKratzerHandicapSettings = false);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _savingKratzerHandicapSettings = false;
        widget.tournament.players = previousPlayers;
        widget.tournament.runStages[stageIndex] = previousStage;
        widget.tournament.activityLog.removeLast();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Teilnehmer konnten nicht gespeichert werden: $error'),
        ),
      );
    }
  }

  bool _isDuplicateTournamentPlayer({String? name, String? profileId}) =>
      widget.tournament.players.any(
        (player) =>
            profileId != null && player.profileId == profileId ||
            name != null &&
                player.name.trim().toLowerCase() == name.toLowerCase(),
      );

  Future<void> _removeParticipant(TournamentPlayer player) async {
    if (!_canAdjustParticipants) return;
    final confirmed = await _confirmParticipantFormatAdjustment(
      action: 'Turnierformat anpassen',
      title: 'Teilnehmer entfernen',
      message:
          '„${player.name}“ wird aus dem Turnier entfernt. Dafür muss das '
          'Turnierformat an die neue Teilnehmerzahl angepasst werden. '
          'Möchtest du fortfahren?',
    );
    if (confirmed != true || !mounted || !_canAdjustParticipants) return;

    final players = widget.tournament.players
        .where((entry) => entry != player)
        .toList();
    if (players.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ein Turnier benötigt mindestens zwei Teilnehmer.'),
        ),
      );
      return;
    }
    await _planParticipantChange(players);
  }

  Future<void> _planParticipantChange(
    List<TournamentPlayer> proposedPlayers,
  ) async {
    if (!_canAdjustParticipants) return;
    final tournament = widget.tournament;
    final baselineMinutes =
        tournament.plannedMinutes ??
        tournament.plannedMinimumMinutes ??
        const Duration(minutes: 180).inMinutes;
    final minimumDurationMinutes = (baselineMinutes - 60).clamp(0, 10000);
    final maximumDurationMinutes = baselineMinutes + 60;
    final suggestion = await showDialog<TournamentFormatSuggestion>(
      context: context,
      builder: (_) => TournamentFormatPlannerDialog(
        initialPlayerCount: proposedPlayers.length,
        initialBoardCount: tournament.boardCount,
        initialMinimumMatches: 3,
        initialTargetMinutes: tournament.plannedMinutes,
        initialMinimumDurationMinutes: minimumDurationMinutes,
        initialMaximumDurationMinutes: maximumDurationMinutes,
        initialEnabledModes: _enabledPlannerModes(),
        initialMaximumStages: tournament.stages.length,
        initialRequireGroupPhase: tournament.stages.any(
          (stage) => stage.isGroupStage,
        ),
        initialPreferredFinalStage:
            tournament.stages.isNotEmpty &&
                tournament.stages.last.type == 'single_knockout'
            ? 'single_knockout'
            : null,
        lockBoardCount: true,
        initialGameFormat: tournament.stages.isEmpty
            ? null
            : tournament.stages.first.gameFormat,
      ),
    );
    if (suggestion == null || !mounted || !_canAdjustParticipants) return;
    if (suggestion.configurations.isEmpty ||
        suggestion.participantCount != proposedPlayers.length) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Der Vorschlag enthält keine gültige Turnierstruktur.'),
        ),
      );
      return;
    }

    final previousStages = tournament.stages;
    final groupSettings = previousStages.where((stage) => stage.isGroupStage);
    final previousGroup = groupSettings.isEmpty ? null : groupSettings.first;
    final previousKnockoutStages = previousStages
        .where((stage) => _isKnockoutStageType(stage.type))
        .toList();
    final adjustedStages = [
      for (final proposed in suggestion.configurations)
        if (proposed.isGroupStage && previousGroup != null)
          TournamentStage.fromJson({
            ...proposed.toJson(),
            'groupTieBreakers': previousGroup.groupTieBreakers,
            'groupDrawOnStart': previousGroup.groupDrawOnStart,
            'groupDrawCompleted': false,
            'groupSlotOrder': const <int?>[],
            'qualificationAutoAdjust': previousGroup.qualificationAutoAdjust,
          })
        else if (_isKnockoutStageType(proposed.type) &&
            previousKnockoutStages.isNotEmpty)
          TournamentStage.fromJson({
            ...proposed.toJson(),
            'knockoutSeedingMode': previousKnockoutStages
                .firstWhere(
                  (stage) => stage.type == proposed.type,
                  orElse: () => previousKnockoutStages.first,
                )
                .knockoutSeedingMode,
            'knockoutDrawOnStart': previousKnockoutStages
                .firstWhere(
                  (stage) => stage.type == proposed.type,
                  orElse: () => previousKnockoutStages.first,
                )
                .knockoutDrawOnStart,
            'knockoutSlotOrder': const <int?>[],
          })
        else
          proposed,
    ];

    try {
      final candidate = CreatedTournament.fromJson(tournament.toJson());
      candidate.players = List<TournamentPlayer>.of(proposedPlayers);
      candidate.stages = List<TournamentStage>.of(adjustedStages);
      candidate.runStages = <TournamentRunStage>[];
      candidate.activeStageIndex = 0;
      candidate.completedStageIndexes.clear();
      candidate.plannedMatchEndSeconds = [];

      final runtime = ProductionTournamentRuntime(candidate);
      var incomingPlayers = candidate.players;
      for (var index = 0; index < candidate.stages.length; index++) {
        final stage = candidate.stages[index];
        final runStage = runtime.build(stage, incomingPlayers);
        candidate.runStages.add(runStage);
        runtime.activate(index);
        runtime.advance();
        if (index + 1 < candidate.stages.length) {
          incomingPlayers = runtime.qualifiers(runStage);
        }
      }

      candidate
        ..plannedMinimumMinutes = suggestion.durationSpan.minimumMinutes
        ..plannedMinutes = suggestion.estimatedMinutes
        ..plannedMatches = suggestion.totalMatches;

      await _runController.saveProgress(
        tournament: candidate,
        activeStageIndex: 0,
        completedStageIndexes: const {},
      );
      if (!mounted) return;
      setState(() {
        tournament.players = List<TournamentPlayer>.of(candidate.players);
        tournament.stages = List<TournamentStage>.of(candidate.stages);
        tournament.runStages = List<TournamentRunStage>.of(candidate.runStages);
        tournament
          ..activeStageIndex = candidate.activeStageIndex
          ..updatedAt = candidate.updatedAt
          ..syncRevision = candidate.syncRevision
          ..plannedMinimumMinutes = candidate.plannedMinimumMinutes
          ..plannedMinutes = candidate.plannedMinutes
          ..plannedMatches = candidate.plannedMatches
          ..plannedMatchEndSeconds = candidate.plannedMatchEndSeconds;
        tournament.completedStageIndexes.clear();
        _activeStageIndex = 0;
        _viewStageIndex = 0;
        _ensureRunningRulesDraft();
        _completedStageIndexes.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Teilnehmer und Turnierformat wurden übernommen. Bitte eine neue Gruppenauslosung durchführen, falls sie zuvor bereits feststand.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Teilnehmeränderung konnte nicht gespeichert werden: $error',
            ),
          ),
        );
      }
    }
  }

  Future<void> _exportTournament() async {
    final data = TournamentExport.encode(widget.tournament);
    final html = TournamentExport.html(widget.tournament);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Turnierdaten exportieren'),
        content: SizedBox(
          width: 760,
          child: SingleChildScrollView(
            child: SelectableText(data, style: const TextStyle(fontSize: 12)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Schließen'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: data));
              if (context.mounted) Navigator.pop(context);
              if (mounted) {
                ScaffoldMessenger.of(this.context).showSnackBar(
                  const SnackBar(content: Text('Turnierdaten kopiert.')),
                );
              }
            },
            icon: const Icon(Icons.copy),
            label: const Text('JSON kopieren'),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: html));
              if (context.mounted) Navigator.pop(context);
              if (mounted) {
                ScaffoldMessenger.of(this.context).showSnackBar(
                  const SnackBar(content: Text('HTML-Übersicht kopiert.')),
                );
              }
            },
            icon: const Icon(Icons.language),
            label: const Text('HTML kopieren'),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleBoardBlock(int board) async {
    if (_simulation != null) return;
    if (!mounted) return;
    if (board < 1 || board > widget.tournament.boardCount) {
      throw StateError('Board nicht mehr verfügbar.');
    }
    final wasBlocked = widget.tournament.blockedBoards.contains(board);
    final previousWaitlist = widget.tournament.directorGlobalWaitlist.copy();
    if (!wasBlocked &&
        TournamentDirectorSnapshot(
          widget.tournament,
          _activeStageIndex,
        ).mergedGroupBoards().values.any((boards) => boards.contains(board))) {
      throw StateError(
        'Ein Board in einer zusammengeführten Board-Zuweisung kann nicht gesperrt werden.',
      );
    }
    final schedule = const OrderOfPlayController().plan(
      widget.tournament,
      _activeStageIndex,
    );
    if (schedule.blockingRunning.any((e) => e.match.boardNumber == board)) {
      throw StateError('Ein laufendes Board kann nicht gesperrt werden.');
    }
    setState(() {
      if (wasBlocked) {
        widget.tournament.blockedBoards.remove(board);
      } else {
        widget.tournament.blockedBoards.add(board);
      }
      final activeStage = _activeStageIndex < widget.tournament.runStages.length
          ? widget.tournament.runStages[_activeStageIndex]
          : null;
      if (wasBlocked &&
          activeStage is KnockoutTournamentRunStage &&
          activeStage.isKratzer &&
          activeStage.rounds.isNotEmpty &&
          activeStage.rounds.last.isEmpty) {
        _advanceKratzerRound(activeStage);
      }
      _initializeGlobalWaitlist();
    });
    try {
      await _checkpoint();
    } catch (_) {
      if (wasBlocked) {
        widget.tournament.blockedBoards.add(board);
      } else {
        widget.tournament.blockedBoards.remove(board);
      }
      widget.tournament.directorGlobalWaitlist = previousWaitlist;
      if (mounted) setState(() {});
      rethrow;
    }
  }

  Future<void> _startRecommendedMatchOnBoard(
    int board, {
    GroupMatch? match,
  }) async {
    if (_simulation != null) return;
    final targetMatch =
        match ??
        const OrderOfPlayController()
            .suggestForBoard(widget.tournament, _activeStageIndex, board)
            ?.entry
            .match;
    if (targetMatch == null || !mounted) return;
    final acknowledgementNeeded = _needsUnassignedGroupsAcknowledgement();
    if (!await _confirmUnassignedGroupsBeforeFirstMatch()) return;
    final previousBoard = targetMatch.boardNumber;
    final previousStartedAt = targetMatch.startedAt;
    final previousStartedPlayers = targetMatch.startedPlayers;
    final previousFinishedAt = targetMatch.finishedAt;
    final started = const OrderOfPlayController().start(
      widget.tournament,
      _activeStageIndex,
      targetMatch,
      board,
    );
    if (!started) {
      if (acknowledgementNeeded) {
        await _saveTournamentProgress(propagateError: true);
      }
      return;
    }
    setState(() {});
    try {
      await _saveTournamentProgress(propagateError: true);
    } catch (_) {
      targetMatch
        ..boardNumber = previousBoard
        ..startedAt = previousStartedAt
        ..startedPlayers = previousStartedPlayers
        ..finishedAt = previousFinishedAt;
      if (mounted) setState(() {});
      rethrow;
    }
  }

  bool _hasPendingManualGroupAssignment(int stageIndex) {
    if (stageIndex < 0 || stageIndex >= widget.tournament.stages.length) {
      return false;
    }
    return widget.tournament.stages[stageIndex].hasPendingManualGroupAssignment;
  }

  Future<bool> _confirmUnassignedGroupsBeforeFirstMatch() async {
    final stageIndex = _activeStageIndex;
    if (!_needsUnassignedGroupsAcknowledgement()) return true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Gruppen noch nicht zugewiesen'),
        content: const Text(
          'Sind Sie sicher, dass Sie eine Partie zuweisen möchten? '
          'Die Gruppen werden dann automatisch zugewiesen.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Nein'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Ja'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return false;
    final acknowledgementTimestamp = DateTime.now();
    setState(() {
      if (stageIndex >= 0 && stageIndex < widget.tournament.stages.length) {
        widget.tournament.stages[stageIndex] = widget
            .tournament
            .stages[stageIndex]
            .copyWith(groupDrawCompleted: true);
      }
      if (stageIndex >= 0 && stageIndex < widget.tournament.runStages.length) {
        final runStage = widget.tournament.runStages[stageIndex];
        if (runStage is GroupTournamentRunStage) {
          _persistGroupArrangementInDrawOrder(runStage, confirmed: true);
          if (runStage.groups.length > 1) {
            widget.tournament.secondScreenGroupAssignment =
                SecondScreenGroupAssignmentRequest.create(
                  modeLabel: TournamentInfoSummary.groupAssignmentModeLabel(
                    widget.tournament.stages[stageIndex].groupAssignmentMode,
                  ),
                  groups: [
                    for (final group in runStage.groups)
                      SecondScreenAssignmentGroup(
                        name: group.name,
                        members: [
                          for (final player in group.players) player.name,
                        ],
                      ),
                  ],
                );
          }
        }
      }
      widget.tournament.updatedAt = acknowledgementTimestamp;
      widget.tournament.addActivity(
        'group_assignment_acknowledged:$stageIndex',
        'Gruppenzuweisung für Phase ${stageIndex + 1} automatisch bestätigt.',
        timestamp: acknowledgementTimestamp,
      );
    });
    return true;
  }

  bool _needsUnassignedGroupsAcknowledgement() {
    final stageIndex = _activeStageIndex;
    return _hasPendingManualGroupAssignment(stageIndex) &&
        !widget.tournament.activityLog.any(
          (entry) => entry.type == 'group_assignment_acknowledged:$stageIndex',
        );
  }

  Future<void> _resetRunningMatch(GroupMatch match) async {
    if (_simulation != null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Partie zurücksetzen?'),
        content: const Text(
          'Das Board wird freigegeben und der noch nicht eingetragene '
          'Ergebnis verworfen.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Zurücksetzen'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final previousBoard = match.boardNumber;
    final previousStartedAt = match.startedAt;
    final previousStartedPlayers = match.startedPlayers;
    final previousFinishedAt = match.finishedAt;
    final previousHomeLegs = match.homeLegs;
    final previousAwayLegs = match.awayLegs;
    final previousHomeSets = match.homeSets;
    final previousAwaySets = match.awaySets;
    final previousBestPerformances = [...match.bestPerformances];
    if (!const OrderOfPlayController().resetRunningMatch(
      widget.tournament,
      _activeStageIndex,
      match,
    )) {
      throw StateError(
        'Nur eine laufende Partie ohne Ergebnis kann zurückgesetzt werden.',
      );
    }
    setState(() {});
    try {
      await _saveTournamentProgress(propagateError: true);
    } catch (_) {
      match
        ..boardNumber = previousBoard
        ..startedAt = previousStartedAt
        ..startedPlayers = previousStartedPlayers
        ..finishedAt = previousFinishedAt
        ..homeLegs = previousHomeLegs
        ..awayLegs = previousAwayLegs
        ..homeSets = previousHomeSets
        ..awaySets = previousAwaySets
        ..bestPerformances = previousBestPerformances;
      if (mounted) setState(() {});
      rethrow;
    }
  }

  /// Verschiebt eine laufende Partie auf ein anderes Board oder tauscht sie
  /// mit der dort laufenden Partie. Bei einem Speicherfehler werden beide
  /// Boardzuordnungen zurückgesetzt.
  Future<void> _moveRunningMatch(GroupMatch match, int board) async {
    if (_simulation != null || !mounted) return;
    final change = const OrderOfPlayController().moveOrSwapRunningMatch(
      widget.tournament,
      _activeStageIndex,
      match,
      board,
    );
    if (!change.moved) {
      throw StateError(
        'Boardwechsel nicht möglich. Das Zielboard ist gesperrt oder belegt.',
      );
    }
    final partner = change.swappedWith;
    final previousBoard = change.previousBoard;
    final previousOtherBoard = change.previousOtherBoard;
    setState(() {});
    try {
      await _saveTournamentProgress(propagateError: true);
    } catch (_) {
      if (previousBoard != null) match.boardNumber = previousBoard;
      if (partner != null && previousOtherBoard != null) {
        partner.boardNumber = previousOtherBoard;
      }
      if (mounted) setState(() {});
      rethrow;
    }
  }

  /// Letzte manuell eingetragene Partie der aktiven Phase.
  ///
  /// Kampflos entschiedene Partien werden übersprungen: ihr Ergebnis stammt
  /// aus der Ausstiegsregel und kann nicht über die Ergebniseingabe geändert
  /// werden.
  GroupMatch? _lastUndoableMatch() {
    if (_simulation != null ||
        _activeStageIndex >= widget.tournament.runStages.length) {
      return null;
    }
    final stage = widget.tournament.runStages[_activeStageIndex];
    final candidates = _matchesForStage(stage)
        .where(
          (match) =>
              match.hasResult &&
              match.hasPlayers &&
              match.withdrawalSignature == null,
        )
        .toList();
    if (candidates.isEmpty) return null;
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    candidates.sort((a, b) {
      final timeComparison = (b.finishedAt ?? b.startedAt ?? epoch).compareTo(
        a.finishedAt ?? a.startedAt ?? epoch,
      );
      if (timeComparison != 0) return timeComparison;
      return b.round.compareTo(a.round);
    });
    return candidates.first;
  }

  bool get _canUndoLastMatch => _lastUndoableMatch() != null;

  void _clearGroupTieResolution(int stageIndex) {
    if (stageIndex < 0 ||
        stageIndex >= widget.tournament.runStages.length ||
        widget.tournament.runStages[stageIndex] is! GroupTournamentRunStage) {
      return;
    }

    final stage =
        widget.tournament.runStages[stageIndex] as GroupTournamentRunStage;
    for (final group in stage.groups) {
      group
        ..tieResolutionSeed = 0
        ..tieResolutionMode = null
        ..tieManualOrder = []
        ..matches.removeWhere((match) => match.isDecider);
    }
    widget.tournament.runStages[stageIndex] = GroupTournamentRunStage(
      name: stage.name,
      groupPlayType: stage.groupPlayType,
      groups: stage.groups,
      qualificationPlan: stage.qualificationPlan,
      tieBreakers: stage.tieBreakers,
      tieBreakGameFormat: stage.tieBreakGameFormat,
    );
    if (stageIndex < widget.tournament.stages.length) {
      widget.tournament.stages[stageIndex] = widget
          .tournament
          .stages[stageIndex]
          .copyWith(allowGroupTieBreakDeciders: false);
    }
    widget.tournament.qualificationDecisionLog.removeWhere(
      (record) => record.stageIndex == stageIndex,
    );
    _standingsCache.clear();
  }

  void _allowAnotherQualificationDecider(int stageIndex) {
    if (stageIndex < 0 ||
        stageIndex >= widget.tournament.runStages.length ||
        widget.tournament.runStages[stageIndex] is! GroupTournamentRunStage) {
      return;
    }

    final stage =
        widget.tournament.runStages[stageIndex] as GroupTournamentRunStage;
    for (final group in stage.groups) {
      group.matches.removeWhere(
        (match) => match.isDecider && !match.isResolved,
      );
    }
    widget.tournament.runStages[stageIndex] = GroupTournamentRunStage(
      name: stage.name,
      groupPlayType: stage.groupPlayType,
      groups: stage.groups,
      qualificationPlan: stage.qualificationPlan,
      tieBreakers: stage.tieBreakers,
      allowTieBreakDeciders: true,
      tieResolutionMode: null,
      tieDeciderMode: stage.tieDeciderMode,
      tieBreakGameFormat: stage.tieBreakGameFormat,
    );
    if (stageIndex < widget.tournament.stages.length) {
      widget.tournament.stages[stageIndex] = widget
          .tournament
          .stages[stageIndex]
          .copyWith(allowGroupTieBreakDeciders: true);
    }
    _standingsCache.clear();
  }

  Future<void> _undoLastMatch() async {
    if (_simulation != null) return;
    final match = _lastUndoableMatch();
    if (match == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Letzte Partie rückgängig?'),
        content: const Text(
          'Das Ergebnis der zuletzt eingetragenen Partie wird entfernt. '
          'Board, Bestleistungen und Ergebnis können danach erneut erfasst '
          'und gespeichert werden.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Rückgängig'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final preUndo = CreatedTournament.fromJson(widget.tournament.toJson());
    try {
      await _tournamentStorage.snapshotTournament(
        preUndo,
        reason: TournamentTrashReason.reset,
        note: 'Vor dem Rückgängigmachen der letzten Partie.',
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Sicherung vor dem Rückgängigmachen fehlgeschlagen: $error',
            ),
          ),
        );
      }
      return;
    }

    final stage = widget.tournament.runStages[_activeStageIndex];
    setState(() {
      match
        ..homeLegs = null
        ..awayLegs = null
        ..homeSets = null
        ..awaySets = null
        ..clearOutcome()
        ..isAnnulled = false
        ..scratchedPlayer = null
        ..kratzerLifeChanges = const []
        ..kratzerBonusLives = const []
        ..finishedAt = null
        ..startedAt = null
        ..startedPlayers = null
        ..boardNumber = null
        ..achievementNotifications = const [];
      if (match.isDecider && stage is GroupTournamentRunStage) {
        for (final group in stage.groups) {
          group.matches.removeWhere((item) => identical(item, match));
        }
      }
      _completedStageIndexes.remove(_activeStageIndex);
      widget.tournament.completedStageIndexes.remove(_activeStageIndex);
      widget.tournament.finishedAt = null;
      _clearGroupTieResolution(_activeStageIndex);
      GroupEndReviewService.clearAcknowledgementsFrom(
        widget.tournament,
        _activeStageIndex,
      );
      widget.tournament.addActivity(
        'result_undone',
        'Letzte Partie rückgängig: ${match.participantLabel}',
      );
      widget.tournament.updatedAt = DateTime.now();
    });
    _advanceKnockoutWinners(startStageIndex: _activeStageIndex);
    _ensureGroupDeciders(startStageIndex: _activeStageIndex);
    if (mounted) setState(() {});
    try {
      await _saveTournamentProgress(
        propagateError: true,
        checkAchievementInputs: true,
        allowUnfinishingCompleted: true,
        trashReason: TournamentTrashReason.reset,
      );
    } catch (error) {
      if (!mounted) return;
      final restored = CreatedTournament.fromJson(preUndo.toJson());
      setState(() {
        widget.tournament
          ..players = restored.players
          ..runStages = restored.runStages
          ..activeStageIndex = restored.activeStageIndex
          ..updatedAt = restored.updatedAt
          ..finishedAt = restored.finishedAt;
        widget.tournament.completedStageIndexes
          ..clear()
          ..addAll(restored.completedStageIndexes);
        widget.tournament.activityLog
          ..clear()
          ..addAll(restored.activityLog);
        widget.tournament.acknowledgedGroupEndReviews
          ..clear()
          ..addAll(restored.acknowledgedGroupEndReviews);
        _completedStageIndexes
          ..clear()
          ..addAll(restored.completedStageIndexes);
        _activeStageIndex = restored.activeStageIndex;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Partie konnte nicht zurückgesetzt werden: $error'),
          ),
        );
      }
    }
  }

  Future<void> _changeDirectorBoardCount(int boardCount) async {
    final tournament = widget.tournament;
    if (boardCount < 1 || boardCount > 64) return;
    if (const OrderOfPlayController()
        .plan(tournament, _activeStageIndex)
        .running
        .any((entry) => (entry.match.boardNumber ?? 0) > boardCount)) {
      throw StateError('Ein laufendes Board kann nicht entfernt werden.');
    }
    final previousCount = tournament.boardCount;
    final previousBlocked = Set<int>.from(tournament.blockedBoards);
    final previousNames = Map<int, String>.from(tournament.directorBoardNames);
    final previousUrls = Map<int, String>.from(
      tournament.directorBoardLiveUrls,
    );
    final previousAssignments = {
      for (final entry in tournament.directorGroupBoardAssignments.entries)
        entry.key: List<int>.from(entry.value),
    };
    final previousOrders = _fixedScheduleOrders();
    final previousWaitlist = tournament.directorGlobalWaitlist.copy();
    setState(() {
      tournament.boardCount = boardCount;
      tournament.blockedBoards.removeWhere((board) => board > boardCount);
      tournament.directorGroupBoardAssignments.updateAll(
        (_, boards) => boards.where((board) => board <= boardCount).toList(),
      );
      tournament.directorBoardNames.removeWhere(
        (board, _) => board > boardCount,
      );
      tournament.directorBoardLiveUrls.removeWhere(
        (board, _) => board > boardCount,
      );
      _reinitializeFixedSchedule();
      _initializeGlobalWaitlist();
    });
    try {
      await _saveTournamentProgress(propagateError: true);
    } catch (_) {
      tournament.directorGlobalWaitlist = previousWaitlist;
      tournament.boardCount = previousCount;
      tournament.blockedBoards
        ..clear()
        ..addAll(previousBlocked);
      tournament.directorGroupBoardAssignments
        ..clear()
        ..addAll(previousAssignments);
      tournament.directorBoardNames
        ..clear()
        ..addAll(previousNames);
      tournament.directorBoardLiveUrls
        ..clear()
        ..addAll(previousUrls);
      _restoreFixedScheduleOrders(previousOrders);
      if (mounted) setState(() {});
      rethrow;
    }
  }

  Future<void> _setDirectorGroupBoard(
    int stageIndex,
    String groupName,
    int board,
    bool selected,
  ) async {
    final assignments = widget.tournament.directorGroupBoardAssignments;
    final key = GroupBoardAssignment.keyFor(stageIndex, groupName);
    final previous = assignments.containsKey(key)
        ? List<int>.from(assignments[key]!)
        : null;
    final previousOrders = _fixedScheduleOrders();
    final stage = widget.tournament.runStages[stageIndex];
    if (stage is! GroupTournamentRunStage) return;
    final defaults = GroupBoardAssignment.defaultsForStage(
      stageIndex: stageIndex,
      groupNames: stage.groups.map((group) => group.name).toList(),
      boardCount: widget.tournament.boardCount,
    );
    final current = (assignments[key] ?? defaults[key] ?? const <int>{})
        .toSet();
    if (selected) {
      current.add(board);
    } else {
      current.remove(board);
    }
    setState(() {
      assignments[key] = current.toList()..sort();
      _reinitializeFixedSchedule();
    });
    try {
      await _saveTournamentProgress(propagateError: true);
    } catch (_) {
      if (previous == null) {
        assignments.remove(key);
      } else {
        assignments[key] = previous;
      }
      _restoreFixedScheduleOrders(previousOrders);
      if (mounted) setState(() {});
      rethrow;
    }
  }

  Map<GroupMatch, int?> _fixedScheduleOrders() => {
    for (final entry in const OrderOfPlayController().entries(
      widget.tournament,
    ))
      entry.match: entry.match.fixedScheduleOrder,
  };

  void _restoreFixedScheduleOrders(Map<GroupMatch, int?> orders) {
    for (final entry in orders.entries) {
      entry.key.fixedScheduleOrder = entry.value;
    }
  }

  Future<bool> _confirmFixedScheduleRebuild() async {
    if (!widget.tournament.fixedScheduleManuallyAdjusted) return true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Manuell angepassten Spielplan neu berechnen?'),
        content: const Text(
          'Die aktuelle Reihenfolge wurde manuell angepasst und wird durch die automatische Berechnung ersetzt.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Neu berechnen'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  void _reinitializeFixedSchedule() {
    final activeStage = _activeStageIndex < widget.tournament.runStages.length
        ? widget.tournament.runStages[_activeStageIndex]
        : null;
    if (activeStage is KnockoutTournamentRunStage && activeStage.isKratzer) {
      for (final match in activeStage.matches) {
        match.fixedScheduleOrder = null;
      }
      widget.tournament.directorPlayOrderMode = 'dynamic';
      widget.tournament.fixedScheduleManuallyAdjusted = false;
      return;
    }
    if (widget.tournament.directorPlayOrderMode != 'fixed_schedule') return;
    final controller = const OrderOfPlayController();
    for (final entry in controller.entries(widget.tournament)) {
      entry.match.fixedScheduleOrder = null;
    }
    widget.tournament.fixedScheduleManuallyAdjusted = false;
    controller.initializeFixedSchedule(widget.tournament);
  }

  /// Persists the compact dynamic preview explicitly. Reading a snapshot never
  /// writes tournament state, so every lifecycle change that can alter the
  /// preview calls this method instead.
  void _initializeGlobalWaitlist() {
    final tournament = widget.tournament;
    if (tournament.leagueMatch != null ||
        !tournament.directorModeEnabled ||
        tournament.directorPlayOrderMode != 'dynamic') {
      return;
    }
    const controller = OrderOfPlayController();
    final stage = _activeStageIndex;
    final entries = controller.entries(tournament);
    final previewGate = TournamentDirectorSnapshot(tournament, stage);
    controller.initializeGlobalWaitlist(
      tournament,
      stage,
      allEntries: entries,
      schedule: controller.plan(tournament, stage),
      isPreviewable: previewGate.isPreviewableMatch,
    );
  }

  Future<void> _setMultiBoardAssignmentBehavior(String behavior) async {
    if (!await _confirmFixedScheduleRebuild()) return;
    final previous = widget.tournament.directorMultiBoardAssignmentBehavior;
    final previousOrders = _fixedScheduleOrders();
    final previousManuallyAdjusted =
        widget.tournament.fixedScheduleManuallyAdjusted;
    setState(() {
      widget.tournament.directorMultiBoardAssignmentBehavior = behavior;
      _reinitializeFixedSchedule();
    });
    try {
      await _saveTournamentProgress(propagateError: true);
    } catch (_) {
      widget.tournament.directorMultiBoardAssignmentBehavior = previous;
      widget.tournament.fixedScheduleManuallyAdjusted =
          previousManuallyAdjusted;
      _restoreFixedScheduleOrders(previousOrders);
      if (mounted) setState(() {});
      rethrow;
    }
  }

  String? _stageTypeAtIndex(int index) =>
      index >= 0 && index < widget.tournament.stages.length
      ? widget.tournament.stages[index].type
      : null;

  bool _activeStageAllowsGroupBoardAssignment() {
    if (!DirectorScheduleModes.allowsGroupBoardAssignment(
      _stageTypeAtIndex(_activeStageIndex) ?? '',
    )) {
      return false;
    }
    if (_activeStageIndex < 0 ||
        _activeStageIndex >= widget.tournament.runStages.length) {
      return false;
    }
    final runStage = widget.tournament.runStages[_activeStageIndex];
    return runStage is GroupTournamentRunStage && runStage.groups.length > 1;
  }

  void _syncBoardAssignmentForStageIndex(int index) {
    final strategy = DirectorScheduleModes.strategyForStage(
      widget.tournament.directorSchedulingStrategy,
      widget.tournament.directorPlayOrderMode,
      _stageTypeAtIndex(index) ?? '',
    );
    if (strategy != widget.tournament.directorSchedulingStrategy) {
      widget.tournament.directorSchedulingStrategy = strategy;
      _reinitializeFixedSchedule();
    }
  }

  Future<void> _applyScheduleDefaultsForStageIndex(int index) async {
    final defaults = await const DirectorModeDefaultsStorage().load();
    if (!mounted) return;
    setState(() {
      if (!defaults.applyScheduleForStage(widget.tournament, index)) {
        _syncBoardAssignmentForStageIndex(index);
      }
      _reinitializeFixedSchedule();
      _initializeGlobalWaitlist();
    });
  }

  Future<void> _setDirectorSchedulingStrategy(String strategy) async {
    if (strategy == DirectorScheduleModes.group &&
        !_activeStageAllowsGroupBoardAssignment()) {
      return;
    }
    if (!await _confirmFixedScheduleRebuild()) return;
    final previous = widget.tournament.directorSchedulingStrategy;
    final previousOrders = _fixedScheduleOrders();
    final previousManuallyAdjusted =
        widget.tournament.fixedScheduleManuallyAdjusted;
    setState(() {
      widget.tournament.directorSchedulingStrategy = strategy;
      _reinitializeFixedSchedule();
    });
    try {
      await _saveTournamentProgress(propagateError: true);
    } catch (_) {
      widget.tournament.directorSchedulingStrategy = previous;
      widget.tournament.fixedScheduleManuallyAdjusted =
          previousManuallyAdjusted;
      _restoreFixedScheduleOrders(previousOrders);
      if (mounted) setState(() {});
      rethrow;
    }
  }

  Future<void> _setGlobalWaitlistFixedCount(int count) async {
    final previous = widget.tournament.directorGlobalWaitlist.copy();
    if (previous.fixedCount == count) return;
    setState(() {
      widget.tournament.directorGlobalWaitlist.fixedCount = count;
      _initializeGlobalWaitlist();
    });
    try {
      await _saveTournamentProgress(propagateError: true);
    } catch (_) {
      widget.tournament.directorGlobalWaitlist = previous;
      if (mounted) {
        _initializeGlobalWaitlist();
        setState(() {});
      }
      rethrow;
    }
  }

  Future<void> _handleDirectorSettings(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Einstellung konnte nicht gespeichert werden: $error'),
        ),
      );
    }
  }

  bool _isBracketEditMode = false;
  bool _isApplyingStartDraw = false;
  bool _tieBreakNoticeScheduled = false;
  final List<String> _pendingTieBreakNotices = [];
  final Set<int> _completedStageIndexes = {};
  LeagueBoardRuntime? _leagueRuntime;
  TournamentAudioAnnouncementService? _audioAnnouncementService;
  TournamentRunController get _runController =>
      widget.runController ?? TournamentRunController();
  final _tournamentNameController = TextEditingController();
  final _tournamentNotesController = TextEditingController();
  final _simulationSeedController = TextEditingController(text: '42');
  final _simulationMinimumMinutesController = TextEditingController(text: '4');
  final _simulationMaximumMinutesController = TextEditingController(text: '15');
  final _simulationDropoutPercentController = TextEditingController(
    text: '0.5',
  );
  final _simulationUnexpectedEventPercentController = TextEditingController(
    text: '1',
  );
  TournamentRunSimulation? _simulation;
  TournamentSimulationMode _simulationMode = TournamentSimulationMode.fixedStep;
  TournamentSimulationDropoutMode _simulationDropoutMode =
      TournamentSimulationDropoutMode.loseOpen;
  bool _isSimulatingPhase = false;
  bool _savingTournamentNotes = false;
  late final TournamentStorage _tournamentStorage =
      widget.tournamentStorage ?? TournamentStorage();
  late final Future<List<LocalRanking>> _localRankings = LocalAppDatabase()
      .loadLocalRankings();
  late final LiveTournamentPublisher _livePublisher = LiveTournamentPublisher(
    uploader: SupabaseLiveTournamentUploader(),
  );
  Map<String, PlayerProfile> _liveProfiles = const {};
  bool _liveProfilesLoaded = false;
  Timer? _livePublishTimer;
  late String _lastAchievementResultSignature;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _secondScreenInfoPollTimer?.cancel();
    _livePublishTimer?.cancel();
    _tournamentNameController.dispose();
    _tournamentNotesController.dispose();
    _simulationSeedController.dispose();
    _simulationMinimumMinutesController.dispose();
    _simulationMaximumMinutesController.dispose();
    _simulationDropoutPercentController.dispose();
    _simulationUnexpectedEventPercentController.dispose();
    _runningRulesDraft?.dispose();
    final audioAnnouncementService = _audioAnnouncementService;
    if (audioAnnouncementService != null) {
      unawaited(audioAnnouncementService.dispose());
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final requiresKratzerDirectorMode = widget.tournament.runStages.any(
      (stage) => stage is KnockoutTournamentRunStage && stage.isKratzer,
    );
    final enableKratzerDirectorMode =
        requiresKratzerDirectorMode && !widget.tournament.directorModeEnabled;
    if (widget.tournament.leagueMatch != null || requiresKratzerDirectorMode) {
      widget.tournament.directorModeEnabled = true;
    }
    _stageViewMode = widget.tournament.directorModeEnabled
        ? StageViewMode.director
        : StageViewMode.dashboard;
    _tournamentNameController.text = widget.tournament.name;
    _tournamentNotesController.text = widget.tournament.tournamentNotes;
    _secondScreenInfoVisible =
        widget.tournament.secondScreenTournamentInfo?.visible ?? false;
    // Der Monitor kann auch nachträglich oder aus einer anderen App-Instanz
    // gestartet worden sein; deshalb wird unabhängig von einer lokalen
    // Prozess-Referenz gepollt.
    _startSecondScreenInfoPolling();
    if (widget.tournament.tournamentSettings.liveVisible) {
      unawaited(
        LiveTournamentWindowCloseGuard.instance.enable(
          _unpublishBeforeWindowClose,
        ),
      );
    }
    _livePublishTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_publishLiveIfEnabled()),
    );
    WidgetsBinding.instance.addObserver(this);
    if (widget.tournament.leagueMatch != null) {
      _leagueRuntime = LeagueBoardRuntime(widget.tournament)
        ..installOn(widget.tournament);
    }
    _activeStageIndex = widget.tournament.activeStageIndex.clamp(
      0,
      widget.tournament.runStages.isEmpty
          ? 0
          : widget.tournament.runStages.length - 1,
    );
    if (enableKratzerDirectorMode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_saveTournamentProgress());
      });
    }
    _viewStageIndex = _activeStageIndex;
    _syncBoardAssignmentForStageIndex(_activeStageIndex);
    _ensureRunningRulesDraft();
    _completedStageIndexes.addAll(widget.tournament.completedStageIndexes);
    _restoreCompletedGroupDrawForActiveStage();
    _advanceKnockoutWinners();
    _ensureGroupDeciders();
    final activeStage = _activeStageIndex < widget.tournament.runStages.length
        ? widget.tournament.runStages[_activeStageIndex]
        : null;
    if (activeStage is KnockoutTournamentRunStage && activeStage.isKratzer) {
      for (final match in activeStage.matches) {
        match.fixedScheduleOrder = null;
      }
      widget.tournament.directorPlayOrderMode = 'dynamic';
      widget.tournament.fixedScheduleManuallyAdjusted = false;
    } else {
      if (widget.tournament.directorPlayOrderMode == 'fixed_schedule') {
        const OrderOfPlayController().initializeFixedSchedule(
          widget.tournament,
        );
      } else {
        _initializeGlobalWaitlist();
      }
    }
    _lastAchievementResultSignature = _achievementResultSignature();
    unawaited(_loadTieBreakEloRatings());
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _applyPendingStartDrawForActiveStage();
      if (!mounted) return;
      await _saveTournamentProgress();
      if (widget.tournament.tournamentSettings.liveVisible) {
        unawaited(_publishLiveIfEnabled());
      }
    });
  }

  bool get _isSecondScreenActive =>
      _secondScreenProcess != null ||
      _secondScreenFallbackActive ||
      _secondScreenDetected;

  Future<void> _openSecondScreen() async {
    if (_openingSecondScreen ||
        _secondScreenProcess != null ||
        _secondScreenFallbackActive) {
      return;
    }
    final launchGeneration = ++_secondScreenLaunchGeneration;
    setState(() => _openingSecondScreen = true);
    try {
      // `ProcessStartMode.detached` stellt keinen `exitCode` bereit; der
      // Zugriff darauf wirft eine StateError und lässt den Fallback fälschlich
      // im Hauptfenster erscheinen. Mit dem normalen Modus und explizit
      // geleerten Pipes bleibt der Zweitmonitor eigenständig und das Schließen
      // lässt sich zuverlässig erkennen.
      final process = await Process.start(Platform.resolvedExecutable, [
        '--second-screen',
        widget.tournament.id,
        '--parent-pid=$pid',
      ]);
      unawaited(process.stdin.close());
      unawaited(process.stdout.drain<void>());
      unawaited(process.stderr.drain<void>());
      if (!mounted) {
        process.kill();
        return;
      }
      setState(() {
        _secondScreenProcess = process;
        _openingSecondScreen = false;
      });
      _startSecondScreenInfoPolling();
      unawaited(
        process.exitCode.then(
          (_) => _handleSecondScreenClosed(launchGeneration),
        ),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'TV-Anzeige im separaten Fenster geöffnet. Ziehe das Fenster auf den 2. Monitor und maximiere es.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _openingSecondScreen = false;
        _secondScreenFallbackActive = true;
      });
      _startSecondScreenInfoPolling();
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog.fullscreen(
          child: TournamentSecondScreenView(
            tournament: widget.tournament,
            isStandaloneWindow: true,
          ),
        ),
      );
      if (!mounted) return;
      setState(() => _secondScreenFallbackActive = false);
      await _handleSecondScreenClosed(launchGeneration);
    }
  }

  void _startSecondScreenInfoPolling() {
    _secondScreenInfoPollTimer?.cancel();
    _secondScreenInfoPollTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(_pollSecondScreenInfoState()),
    );
  }

  Future<void> _pollSecondScreenInfoState() async {
    try {
      final detected =
          _secondScreenProcess != null ||
          _secondScreenFallbackActive ||
          await SecondScreenSessionRegistry.isActive(widget.tournament.id);
      if (!mounted) return;
      if (detected != _secondScreenDetected) {
        setState(() => _secondScreenDetected = detected);
      }
      if (!detected) return;
      final stored = await _tournamentStorage.loadTournamentById(
        widget.tournament.id,
      );
      if (stored == null || !mounted) return;
      final visible = stored.secondScreenTournamentInfo?.visible ?? false;
      if (visible != _secondScreenInfoVisible) {
        setState(() => _secondScreenInfoVisible = visible);
      }

      // Wird der Abschluss-Dialog auf dem Monitor abgebrochen, verschwindet
      // der Request dort. Dann muss auch der noch offene Hauptdialog geschlossen
      // und der Phasenabschluss zurückgenommen werden.
      final reviewRequest = stored.secondScreenGroupEndReview;
      if (_groupEndReviewDialogOpen &&
          _groupEndReviewRequestId != null &&
          reviewRequest?.id == _groupEndReviewRequestId &&
          reviewRequest?.visible == false) {
        if (stored.acknowledgedGroupEndReviews.contains(
          reviewRequest!.reviewKey,
        )) {
          _groupEndReviewConfirmedRemotely = true;
        } else {
          _groupEndReviewCancelledRemotely = true;
        }
        final navigator = Navigator.of(context, rootNavigator: true);
        if (navigator.canPop()) navigator.pop();
      }
    } catch (_) {
      // Vorübergehende Lesefehler dürfen die laufende Anzeige nicht stören.
    }
  }

  Future<void> _handleSecondScreenClosed(int launchGeneration) async {
    if (!mounted || launchGeneration != _secondScreenLaunchGeneration) return;
    _secondScreenInfoPollTimer?.cancel();
    _secondScreenInfoPollTimer = null;
    setState(() {
      _secondScreenProcess = null;
      _secondScreenFallbackActive = false;
      _openingSecondScreen = false;
      _secondScreenDetected = false;
      _secondScreenInfoVisible = false;
    });
    final request = widget.tournament.secondScreenTournamentInfo;
    if (request == null || !request.visible) return;
    widget.tournament.secondScreenTournamentInfo = request.hide();
    widget.tournament.updatedAt = DateTime.now();
    await _saveTournamentProgress();
  }

  Future<void> _toggleSecondScreenInfo() async {
    final show = !_secondScreenInfoVisible;
    final previous = widget.tournament.secondScreenTournamentInfo;
    widget.tournament.secondScreenTournamentInfo = show
        ? SecondScreenTournamentInfoRequest.show()
        : (previous?.hide() ?? SecondScreenTournamentInfoRequest.show().hide());
    widget.tournament.updatedAt = DateTime.now();
    setState(() => _secondScreenInfoVisible = show);
    await _saveTournamentProgress();
  }

  bool get _canShowSecondScreenGroups {
    final index = _activeStageIndex;
    if (index < 0 || index >= widget.tournament.stages.length) return false;
    final stage = widget.tournament.stages[index];
    if (!stage.isGroupStage ||
        (stage.groupCount ?? stage.groupSizes.length) < 2 ||
        index >= widget.tournament.runStages.length) {
      return false;
    }
    final runStage = widget.tournament.runStages[index];
    return runStage is GroupTournamentRunStage && runStage.groups.length > 1;
  }

  Future<void> _showSecondScreenGroups() async {
    if (!_canShowSecondScreenGroups) return;
    final index = _activeStageIndex;
    final stage = widget.tournament.stages[index];
    final runStage =
        widget.tournament.runStages[index] as GroupTournamentRunStage;
    widget.tournament.secondScreenGroupAssignment =
        SecondScreenGroupAssignmentRequest.create(
          modeLabel: TournamentInfoSummary.groupAssignmentModeLabel(
            stage.groupAssignmentMode,
          ),
          groups: [
            for (final group in runStage.groups)
              SecondScreenAssignmentGroup(
                name: group.name,
                members: group.players.map((player) => player.name).toList(),
              ),
          ],
        );
    widget.tournament.updatedAt = DateTime.now();
    await _saveTournamentProgress();
  }

  Future<void> _toggleClockPause() async {
    final wasPaused = widget.tournament.isClockPaused;
    TournamentTiming.togglePause(widget.tournament);
    widget.tournament.addActivity(
      wasPaused ? 'clock_resumed' : 'clock_paused',
      wasPaused ? 'Turnieruhr fortgesetzt' : 'Turnieruhr pausiert',
    );
    try {
      await _saveTournamentProgress();
      if (mounted) setState(() {});
    } catch (_) {
      TournamentTiming.togglePause(widget.tournament);
      widget.tournament.activityLog.removeLast();
      rethrow;
    }
  }

  Future<void> _saveTournamentDate(DateTime date) async {
    final previous = widget.tournament.tournamentDate;
    final normalized = DateTime(date.year, date.month, date.day);
    if (previous != null &&
        previous.year == normalized.year &&
        previous.month == normalized.month &&
        previous.day == normalized.day) {
      return;
    }

    widget.tournament.tournamentDate = normalized;
    widget.tournament.addActivity(
      'tournament_date_changed',
      'Turnierdatum geändert: ${MaterialLocalizations.of(context).formatMediumDate(normalized)}',
    );
    try {
      await _saveTournamentProgress(
        propagateError: true,
        checkAchievementInputs: true,
      );
      if (mounted) setState(() {});
    } catch (_) {
      widget.tournament
        ..tournamentDate = previous
        ..activityLog.removeLast();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Turnierdatum konnte nicht gespeichert werden.'),
          ),
        );
        setState(() {});
      }
    }
  }

  Future<int> _shiftTournamentMatchDates(DateTime targetDate) async {
    final tournament = widget.tournament;
    final matches = TournamentTiming.matches(tournament).toSet();
    final previousTimestamps = {
      for (final match in matches)
        match: (startedAt: match.startedAt, finishedAt: match.finishedAt),
    };
    final changedMatches = TournamentTiming.shiftMatchDates(
      tournament,
      targetDate,
    );
    if (changedMatches == 0) return 0;
    final previousActivityCount = tournament.activityLog.length;
    tournament.addActivity(
      'match_dates_shifted',
      'Begegnungsdaten auf ${MaterialLocalizations.of(context).formatMediumDate(targetDate)} verschoben',
    );
    try {
      await _saveTournamentProgress(propagateError: true);
      if (mounted) setState(() {});
      return changedMatches;
    } catch (_) {
      for (final entry in previousTimestamps.entries) {
        entry.key
          ..startedAt = entry.value.startedAt
          ..finishedAt = entry.value.finishedAt;
      }
      if (tournament.activityLog.length > previousActivityCount) {
        tournament.activityLog.removeLast();
      }
      rethrow;
    }
  }

  Future<void> _saveAchievementNotificationSetting(bool enabled) async {
    final previous = widget.tournament.showAchievementNotifications;
    widget.tournament.showAchievementNotifications = enabled;
    try {
      await _saveTournamentProgress(propagateError: true);
      if (mounted) setState(() {});
    } catch (_) {
      widget.tournament.showAchievementNotifications = previous;
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Achievement-Anzeigeeinstellung konnte nicht gespeichert werden.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _savePlayerInsightsSetting(bool enabled) async {
    final previous = widget.tournament.showPlayerInsights;
    widget.tournament.showPlayerInsights = enabled;
    try {
      await _saveTournamentProgress(propagateError: true);
      if (mounted) setState(() {});
    } catch (error) {
      widget.tournament.showPlayerInsights = previous;
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Player-Insights konnten nicht gespeichert werden: $error',
          ),
        ),
      );
    }
  }

  Future<void> _saveTournamentSettings() async {
    await _saveTournamentProgress(propagateError: true);
    if (!widget.tournament.soundModeEnabled) {
      _audioAnnouncementService?.cancel();
    }
    if (mounted) setState(() {});
  }

  Future<void> _loadLiveProfilesIfNeeded() async {
    if (_liveProfilesLoaded) return;
    final profiles = await LocalAppDatabase().loadPlayerProfiles();
    _liveProfiles = {for (final profile in profiles) profile.id: profile};
    _liveProfilesLoaded = true;
  }

  Future<void> _publishLiveIfEnabled() async {
    if (!widget.tournament.tournamentSettings.liveVisible) return;
    try {
      await _loadLiveProfilesIfNeeded();
      final result = await _livePublisher.publish(
        widget.tournament,
        profiles: _liveProfiles,
      );
      if (result.isPublished) {
        if (result.credentialsChanged) await _saveTournamentProgress();
        return;
      }
      if (result.status == LivePublishStatus.notSignedIn) {
        return;
      }
      widget.tournament.tournamentSettings = widget
          .tournament
          .tournamentSettings
          .copyWith(liveVisible: false);
      await _saveTournamentProgress();
      if (result.remoteCleared ||
          result.status == LivePublishStatus.alreadyActive) {
        await LiveTournamentWindowCloseGuard.instance.disable();
      }
      if (mounted && result.message != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(result.message!)));
      }
    } catch (_) {
      // Periodic publishing must never disturb result entry; the settings
      // panel shows errors for an explicit publish.
    }
  }

  Future<void> _setLiveVisible(bool value) async {
    setState(() {
      widget.tournament.tournamentSettings = widget
          .tournament
          .tournamentSettings
          .copyWith(liveVisible: value);
    });
    if (value) await _loadLiveProfilesIfNeeded();
    await _saveTournamentSettings();
    if (value) {
      await LiveTournamentWindowCloseGuard.instance.enable(
        _unpublishBeforeWindowClose,
      );
    }
  }

  Future<bool> _unpublishBeforeWindowClose() async {
    try {
      await _checkpoint();
      final wasVisible = widget.tournament.tournamentSettings.liveVisible;
      widget.tournament.tournamentSettings = widget
          .tournament
          .tournamentSettings
          .copyWith(liveVisible: false);
      await _saveTournamentProgress(propagateError: true);
      final deleted = await _livePublisher.unpublish(widget.tournament);
      if (deleted) {
        await _saveTournamentProgress(propagateError: true);
      }
      if (!deleted) {
        widget.tournament.tournamentSettings = widget
            .tournament
            .tournamentSettings
            .copyWith(liveVisible: wasVisible);
        await _saveTournamentProgress(propagateError: true);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Live-Daten konnten nicht gelöscht werden. '
                'Das Fenster bleibt geöffnet.',
              ),
            ),
          );
        }
      }
      return deleted;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Live-Daten konnten vor dem Schließen nicht deaktiviert werden: '
              '$error',
            ),
          ),
        );
      }
      return false;
    }
  }

  bool get _canStartSimulation =>
      _simulation != null ||
      (widget.tournament.importedArchive == null &&
          !_hasRecordedResultsInActiveStage());

  bool _hasRecordedResultsInActiveStage() {
    final league = widget.tournament.leagueMatch;
    if (league != null) {
      return league.games.any((game) => game.complete);
    }
    final stageIndex = _activeStageIndex;
    if (stageIndex < 0 || stageIndex >= widget.tournament.runStages.length) {
      return false;
    }
    return _matchesForStage(
      widget.tournament.runStages[stageIndex],
    ).any((match) => match.hasResult);
  }

  Future<void> _setSimulationEnabled(bool enabled) async {
    if (!enabled) {
      _stopSimulation();
      return;
    }
    if (!_canStartSimulation || _simulation != null) return;
    final previousSeed = int.tryParse(_simulationSeedController.text);
    final seed = TournamentRunSimulation.generateRandomSeed(
      differentFrom: previousSeed,
    );
    _simulationSeedController.text = '$seed';
    final minimum = int.tryParse(_simulationMinimumMinutesController.text);
    final maximum = int.tryParse(_simulationMaximumMinutesController.text);
    final dropoutPercent = double.tryParse(
      _simulationDropoutPercentController.text.trim().replaceAll(',', '.'),
    );
    final unexpectedEventPercent = double.tryParse(
      _simulationUnexpectedEventPercentController.text.trim().replaceAll(
        ',',
        '.',
      ),
    );
    if (minimum == null ||
        maximum == null ||
        dropoutPercent == null ||
        unexpectedEventPercent == null) {
      _showSimulationError(
        'Bitte Simulationswahrscheinlichkeiten gültig eingeben.',
      );
      return;
    }
    try {
      final parameters = await PlanningSettingsStorage().load();
      final simulation = TournamentRunSimulation(
        source: widget.tournament,
        planningParameters: parameters,
        seed: seed,
        mode: _simulationMode,
        minimumMinutes: minimum,
        maximumMinutes: maximum,
        dropoutProbabilityPercent: dropoutPercent,
        dropoutMode: _simulationDropoutMode,
        unexpectedEventProbabilityPercent: unexpectedEventPercent,
        runtimeFactory: ProductionTournamentRuntime.new,
        stopAtStageBoundary: true,
      );
      if (!mounted) return;
      setState(() {
        _standingsCache.clear();
        _simulation = simulation;
        _viewStageIndex = simulation.tournament.activeStageIndex;
        _requestedResultMatch = null;
      });
    } catch (error) {
      _showSimulationError('Simulation konnte nicht gestartet werden: $error');
    }
  }

  Future<void> _startSimulationMatchOnBoard(
    int board, {
    GroupMatch? match,
  }) async {
    final simulation = _simulation;
    if (simulation == null || match == null) return;
    if (!simulation.startMatch(match, board)) {
      _showSimulationError('Diese Partie kann auf dem Board nicht starten.');
      return;
    }
    if (!mounted) return;
    setState(() {
      _viewStageIndex = simulation.tournament.activeStageIndex;
    });
  }

  Future<void> _startSimulationMatch(GroupMatch match) async {
    final simulation = _simulation;
    if (simulation == null) return;
    final boards = simulation.availableBoardsFor(match);
    if (boards.isEmpty) {
      _showSimulationError(
        'Für diese Partie ist aktuell kein Board verfügbar.',
      );
      return;
    }
    final board = boards.length == 1
        ? boards.single
        : await showDialog<int>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Board für die Simulation wählen'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final board in boards)
                    ListTile(
                      leading: const Icon(Icons.sports_score_outlined),
                      title: Text(
                        simulation.tournament.boardDisplayName(board),
                      ),
                      onTap: () => Navigator.of(context).pop(board),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Abbrechen'),
                ),
              ],
            ),
          );
    if (board == null || !mounted) return;
    await _startSimulationMatchOnBoard(board, match: match);
  }

  void _stopSimulation() {
    if (_simulation == null) return;
    _standingsCache.clear();
    setState(() {
      _simulation = null;
      _isSimulatingPhase = false;
      _viewStageIndex = _activeStageIndex;
      _requestedResultMatch = null;
    });
  }

  void _updateSimulationOptions({
    TournamentSimulationMode? mode,
    TournamentSimulationDropoutMode? dropoutMode,
  }) {
    final simulation = _simulation;
    if (simulation == null) return;
    final seed = int.tryParse(_simulationSeedController.text);
    final minimum = int.tryParse(_simulationMinimumMinutesController.text);
    final maximum = int.tryParse(_simulationMaximumMinutesController.text);
    final dropoutPercent = double.tryParse(
      _simulationDropoutPercentController.text.trim().replaceAll(',', '.'),
    );
    final unexpectedEventPercent = double.tryParse(
      _simulationUnexpectedEventPercentController.text.trim().replaceAll(
        ',',
        '.',
      ),
    );
    if (seed == null ||
        minimum == null ||
        maximum == null ||
        dropoutPercent == null ||
        unexpectedEventPercent == null) {
      _showSimulationError(
        'Bitte Seed, Spieldauer und Simulationswahrscheinlichkeiten gültig eingeben.',
      );
      return;
    }
    try {
      simulation.updateOptions(
        seed: seed,
        mode: mode ?? _simulationMode,
        minimumMinutes: minimum,
        maximumMinutes: maximum,
        dropoutProbabilityPercent: dropoutPercent,
        unexpectedEventProbabilityPercent: unexpectedEventPercent,
        dropoutMode: dropoutMode ?? _simulationDropoutMode,
      );
      setState(() {
        if (mode != null) _simulationMode = mode;
        if (dropoutMode != null) _simulationDropoutMode = dropoutMode;
      });
    } catch (error) {
      _showSimulationError('Simulationseinstellungen ungültig: $error');
    }
  }

  void _stepSimulation() {
    final simulation = _simulation;
    if (simulation == null) return;
    try {
      if (!simulation.canUndo) _updateSimulationOptions();
      final advanced = simulation.nextStep();
      _standingsCache.clear();
      setState(() {
        _viewStageIndex = simulation.tournament.activeStageIndex;
      });
      _showUnexpectedSimulationPopups(simulation);
      if (!advanced && !simulation.isComplete) return;
    } catch (error) {
      _showSimulationError('Simulationsschritt fehlgeschlagen: $error');
    }
  }

  void _showUnexpectedSimulationPopups(TournamentRunSimulation simulation) {
    final messages = simulation.takeUnexpectedEventPopups();
    if (messages.isEmpty || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
        content: Text(messages.join('\n')),
      ),
    );
  }

  Future<void> _simulateCurrentPhase() async {
    final simulation = _simulation;
    if (simulation == null || _isSimulatingPhase) return;
    if (simulation.isStageComplete) {
      final minimum = int.tryParse(_simulationMinimumMinutesController.text);
      final maximum = int.tryParse(_simulationMaximumMinutesController.text);
      if (minimum == null ||
          maximum == null ||
          minimum < 1 ||
          maximum < minimum ||
          maximum > 120) {
        _showSimulationError('Bitte Spieldauer gültig eingeben.');
        return;
      }
      final seed = TournamentRunSimulation.generateRandomSeed(
        differentFrom: int.tryParse(_simulationSeedController.text),
      );
      simulation.reset(seed: seed);
      _simulationSeedController.text = '$seed';
      _standingsCache.clear();
    } else if (!simulation.canUndo) {
      _updateSimulationOptions();
    }
    _standingsCache.clear();
    setState(() => _isSimulatingPhase = true);
    try {
      await simulation.simulateCurrentStage(
        onProgress: () {
          if (!mounted || !identical(_simulation, simulation)) return;
          _standingsCache.clear();
          setState(() {
            _viewStageIndex = simulation.tournament.activeStageIndex;
          });
          _showUnexpectedSimulationPopups(simulation);
        },
        shouldContinue: () =>
            mounted && identical(_simulation, simulation) && _isSimulatingPhase,
      );
    } catch (error) {
      _showSimulationError('Phasensimulation fehlgeschlagen: $error');
    } finally {
      if (mounted && identical(_simulation, simulation)) {
        setState(() => _isSimulatingPhase = false);
      }
    }
  }

  void _undoSimulationStep() {
    final simulation = _simulation;
    if (simulation == null || !simulation.undoLastStep()) return;
    _standingsCache.clear();
    setState(() {
      _viewStageIndex = simulation.tournament.activeStageIndex;
    });
  }

  void _resetSimulation() {
    final simulation = _simulation;
    if (simulation == null) return;
    simulation.reset();
    _standingsCache.clear();
    setState(() {
      _viewStageIndex = simulation.tournament.activeStageIndex;
      _requestedResultMatch = null;
    });
  }

  Future<void> _adoptSimulationResults() async {
    final simulation = _simulation;
    if (simulation == null || !simulation.isStageComplete) return;
    final stageIndex = simulation.tournament.activeStageIndex;
    if (stageIndex < 0 ||
        stageIndex >= simulation.tournament.runStages.length ||
        stageIndex >= widget.tournament.runStages.length) {
      _showSimulationError('Die simulierte Phase ist nicht mehr verfügbar.');
      return;
    }
    final now = DateTime.now();
    final simulatedEnd = DateTime.utc(2000).add(simulation.elapsed);
    final timeOffset = now.difference(simulatedEnd);
    final adoptedStage = simulation.stageForAdoption(stageIndex);
    for (final match in _matchesForStage(adoptedStage)) {
      if (!match.hasResult) continue;
      if (match.startedAt != null) {
        match.startedAt = match.startedAt!.add(timeOffset);
      }
      if (match.finishedAt != null) {
        match.finishedAt = match.finishedAt!.add(timeOffset);
      }
      match
        ..boardNumber = null
        ..startedPlayers = null;
    }
    setState(() {
      widget.tournament.runStages[stageIndex] = adoptedStage;
      widget.tournament.activeStageIndex = stageIndex;
      widget.tournament.completedStageIndexes.add(stageIndex);
      _activeStageIndex = stageIndex;
      _viewStageIndex = stageIndex;
      _simulation = null;
      _requestedResultMatch = null;
    });
    _standingsCache.clear();
    await _saveTournamentProgress();
    await _completeCurrentStage();
  }

  void _showSimulationError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _simulationControls() {
    final simulation = _simulation!;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: TournamentSimulationControls(
          mode: _simulationMode,
          onModeChanged: (mode) => _updateSimulationOptions(mode: mode),
          seedController: _simulationSeedController,
          minimumMinutesController: _simulationMinimumMinutesController,
          maximumMinutesController: _simulationMaximumMinutesController,
          dropoutPercentController: _simulationDropoutPercentController,
          unexpectedEventPercentController:
              _simulationUnexpectedEventPercentController,
          onProbabilityFieldsSubmitted: _updateSimulationOptions,
          dropoutMode: simulation.dropoutMode,
          onDropoutModeChanged: (mode) =>
              _updateSimulationOptions(dropoutMode: mode),
          autoStartMatches: simulation.autoStartMatches,
          onAutoStartMatchesChanged: (enabled) {
            simulation.setAutoStartMatches(enabled);
            setState(() {});
          },
          optionsEnabled: simulation.stepCount == 0 && !simulation.canUndo,
          completedSteps: simulation.stepCount,
          totalSteps: simulation.totalSteps,
          elapsed: simulation.elapsed,
          canUndo: simulation.canUndo,
          isComplete: simulation.isComplete,
          isStageComplete: simulation.isStageComplete,
          isBulkSimulating: _isSimulatingPhase,
          eventLog: simulation.eventLog,
          onNextStep: _stepSimulation,
          onSimulateStage: _simulateCurrentPhase,
          onUndo: _undoSimulationStep,
          onStop: _stopSimulation,
          onReset: _resetSimulation,
          onAdoptResults: _adoptSimulationResults,
        ),
      ),
    );
  }

  Future<void> _saveTournamentNotes() async {
    if (_savingTournamentNotes) return;
    final previous = widget.tournament.tournamentNotes;
    final notes = _tournamentNotesController.text.trim();
    if (notes == previous) return;
    setState(() => _savingTournamentNotes = true);
    widget.tournament.tournamentNotes = notes;
    try {
      await _saveTournamentProgress(propagateError: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Turniernotizen gespeichert.')),
      );
    } catch (error) {
      widget.tournament.tournamentNotes = previous;
      _tournamentNotesController.text = previous;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Notizen konnten nicht gespeichert werden: $error'),
        ),
      );
    } finally {
      if (mounted) setState(() => _savingTournamentNotes = false);
    }
  }

  Widget _tournamentNotesEditor() => Card(
    key: const ValueKey('tournament-notes-editor'),
    child: ExpansionTile(
      initiallyExpanded: false,
      leading: const Icon(Icons.notes_outlined),
      title: const Text('Turniernotizen'),
      subtitle: Text(
        _tournamentNotesController.text.trim().isEmpty
            ? 'Notizen hinzufügen'
            : 'Gespeicherte Notizen bearbeiten',
      ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _tournamentNotesController,
              minLines: 3,
              maxLines: 8,
              maxLength: 4000,
              decoration: const InputDecoration(
                hintText:
                    'Beobachtungen, Auffälligkeiten oder Verbesserungsideen festhalten',
                border: OutlineInputBorder(),
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.icon(
                onPressed: _savingTournamentNotes ? null : _saveTournamentNotes,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Notizen speichern'),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _achievementSettingsCard() => Card(
    child: SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      title: const Text('Errungenschaften'),
      subtitle: const Text(
        'Hinweise zu freigeschalteten Errungenschaften während des Turniers anzeigen.',
      ),
      value: widget.tournament.showAchievementNotifications,
      onChanged: _saveAchievementNotificationSetting,
    ),
  );

  Widget _hintSettingsCard() => Card(
    child: ExpansionTile(
      key: const ValueKey('tournament-hint-settings'),
      leading: const Icon(Icons.notifications_active),
      title: const Text('Hinweiseinstellungen'),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        TournamentRunSettingsPanel(
          tournament: widget.tournament,
          onChanged: _saveTournamentSettings,
          showAudioSettings: false,
          showPrioritySettings: true,
          showHintAudioSettings: widget.tournament.directorModeEnabled,
        ),
      ],
    ),
  );

  Widget _tournamentTimingSettingsCard() => Card(
    child: ExpansionTile(
      key: const ValueKey('tournament-timing-settings'),
      leading: const Icon(Icons.schedule),
      title: const Text('Uhr & Zeiteinstellungen'),
      childrenPadding: const EdgeInsets.all(16),
      children: [
        TournamentTimingPanel(
          tournament: widget.tournament,
          onStart: _startTournamentClock,
          onPauseToggle: _toggleClockPause,
          onEditTimes: _editTournamentTimes,
          onResetClock: _resetTournamentClock,
          onChangeTournamentDate: _saveTournamentDate,
          onShiftMatchDates: _shiftTournamentMatchDates,
          showCollapsibleHeader: false,
        ),
      ],
    ),
  );

  Widget _liveVisibilitySettingsCard() => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: LiveTournamentSettingsPanel(
        tournament: widget.tournament,
        publisher: _livePublisher,
        profiles: _liveProfiles,
        onLiveVisibleChanged: _setLiveVisible,
      ),
    ),
  );

  Widget _secondScreenSettingsCard() => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.tv),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Zweitbildschirm-Modus (TV-Anzeige)',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final buttons = <Widget>[
                FilledButton.icon(
                  key: const ValueKey('second-screen-open'),
                  onPressed: _openingSecondScreen ? null : _openSecondScreen,
                  icon: const Icon(Icons.open_in_new),
                  label: Text(
                    _openingSecondScreen
                        ? 'Infobildschirm wird geöffnet …'
                        : 'Infobildschirm öffnen',
                  ),
                ),
                FilledButton.tonalIcon(
                  key: const ValueKey('second-screen-info-toggle'),
                  onPressed: _isSecondScreenActive
                      ? _toggleSecondScreenInfo
                      : null,
                  icon: const Icon(Icons.info_outline),
                  label: Text(
                    _secondScreenInfoVisible
                        ? 'Turnierinfos ausblenden'
                        : 'Turnierinfos einblenden',
                  ),
                ),
                if (_canShowSecondScreenGroups)
                  FilledButton.tonalIcon(
                    key: const ValueKey('second-screen-groups-toggle'),
                    onPressed: _isSecondScreenActive
                        ? _showSecondScreenGroups
                        : null,
                    icon: const Icon(Icons.groups_outlined),
                    label: const Text('Gruppenzuweisung einblenden'),
                  ),
              ];
              if (constraints.maxWidth >= 680) {
                return Row(
                  children: [
                    for (var index = 0; index < buttons.length; index++) ...[
                      if (index > 0) const SizedBox(width: 8),
                      Expanded(child: buttons[index]),
                    ],
                  ],
                );
              }
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var index = 0; index < buttons.length; index++) ...[
                      if (index > 0) const SizedBox(width: 8),
                      buttons[index],
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ),
    ),
  );

  Widget _groupBoardAssignmentsSettings() => ExpansionTile(
    key: const ValueKey('group-board-assignments'),
    leading: const Icon(Icons.grid_view_outlined),
    title: const Text('Board Zuweisung'),
    subtitle: const Text('Boards für einzelne Gruppen festlegen'),
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: DropdownButtonFormField<String>(
          key: ValueKey(widget.tournament.directorMultiBoardAssignmentBehavior),
          initialValue: widget.tournament.directorMultiBoardAssignmentBehavior,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Verhalten bei Mehrfachzuweisung',
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(value: 'mirror', child: Text('Spiegeln')),
            DropdownMenuItem(value: 'expand', child: Text('Erweitern')),
            DropdownMenuItem(value: 'merge', child: Text('Zusammenführen')),
          ],
          onChanged: (value) {
            if (value != null) {
              _handleDirectorSettings(
                () => _setMultiBoardAssignmentBehavior(value),
              );
            }
          },
        ),
      ),
      for (
        var stageIndex = 0;
        stageIndex < widget.tournament.runStages.length;
        stageIndex++
      )
        if (widget.tournament.runStages[stageIndex]
            case final GroupTournamentRunStage stage)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Divider(height: 24),
                Text(stage.name, style: Theme.of(context).textTheme.titleSmall),
                for (final group in stage.groups)
                  Builder(
                    builder: (context) {
                      final key = GroupBoardAssignment.keyFor(
                        stageIndex,
                        group.name,
                      );
                      final defaults = GroupBoardAssignment.defaultsForStage(
                        stageIndex: stageIndex,
                        groupNames: stage.groups
                            .map((item) => item.name)
                            .toList(),
                        boardCount: widget.tournament.boardCount,
                      );
                      final selected =
                          (widget
                                      .tournament
                                      .directorGroupBoardAssignments[key] ??
                                  defaults[key] ??
                                  const <int>{})
                              .toSet();
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${group.name} wird gespielt auf Board:'),
                            Wrap(
                              spacing: 4,
                              runSpacing: 2,
                              children: [
                                for (
                                  var board = 1;
                                  board <= widget.tournament.boardCount;
                                  board++
                                )
                                  FilterChip(
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.padded,
                                    label: Text(
                                      widget.tournament.boardDisplayName(board),
                                    ),
                                    selected: selected.contains(board),
                                    onSelected: (value) =>
                                        _handleDirectorSettings(
                                          () => _setDirectorGroupBoard(
                                            stageIndex,
                                            group.name,
                                            board,
                                            value,
                                          ),
                                        ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
    ],
  );

  Future<void> _announceRecommendationForBoard(int board) async {
    try {
      if (!mounted ||
          !widget.tournament.soundModeEnabled ||
          !widget.tournament.directorModeEnabled ||
          _stageViewMode != StageViewMode.director) {
        return;
      }
      final stageIndex = _activeStageIndex;
      final snapshot = TournamentDirectorSnapshot(
        widget.tournament,
        stageIndex,
      );
      final count =
          snapshot.tournament.tournamentSettings.alternativeRecommendationCount;
      final boardAssignments = snapshot.suggestionsForBoard(
        board,
        limit: 1 + count,
      );
      if (boardAssignments.isEmpty) return;
      final nextMatch = boardAssignments.first.entry.match;
      final boardName = widget.tournament.boardDisplayName(board);
      final tournamentSettings = widget.tournament.tournamentSettings;
      final settings = AudioAnnouncementPreferences(
        nameFormat: switch (tournamentSettings.announcementNameFormat) {
          tournament_settings.AnnouncementNameFormat.fullName =>
            AnnouncementNameFormat.fullName,
          tournament_settings.AnnouncementNameFormat.firstNameLastInitial =>
            AnnouncementNameFormat.firstNameLastInitial,
        },
        speakNicknameWhenAvailable:
            tournamentSettings.speakNicknameWhenAvailable,
        readAlternativeRecommendations:
            tournamentSettings.readAlternativeRecommendations,
        alternativeRecommendationCount:
            tournamentSettings.alternativeRecommendationCount,
      );
      final profiles = await LocalAppDatabase().loadPlayerProfiles();
      if (!mounted || !widget.tournament.soundModeEnabled) return;
      final profilesById = {
        for (final profile in profiles) profile.id: profile,
      };
      final alternativeMatches = settings.readAlternativeRecommendations
          ? boardAssignments
                .skip(1)
                .where(
                  (assignment) =>
                      assignment.entry.match.hasPlayers &&
                      !assignment.entry.match.isResolved,
                )
                .take(settings.alternativeRecommendationCount)
                .map(
                  (assignment) =>
                      'Alternativ: ${spokenMatchLabel(assignment.entry.match, settings, profilesById)} an ${_spokenBoardName(boardName)}.',
                )
                .toList()
          : const <String>[];
      final audioService = _audioAnnouncementService ??=
          TournamentAudioAnnouncementService();
      final primaryText =
          'Nächste Partie: ${spokenMatchLabel(nextMatch, settings, profilesById)} an '
          '${_spokenBoardName(boardName)}.';
      unawaited(
        audioService.announce(
          text: primaryText,
          alternativeText: alternativeMatches.isNotEmpty
              ? alternativeMatches.first
              : null,
          alternativeTexts: alternativeMatches.length > 1
              ? alternativeMatches.sublist(1)
              : null,
          isStillCurrent: () {
            if (!mounted ||
                !widget.tournament.soundModeEnabled ||
                !widget.tournament.directorModeEnabled ||
                _stageViewMode != StageViewMode.director ||
                _activeStageIndex != stageIndex) {
              return false;
            }
            final refreshed = TournamentDirectorSnapshot(
              widget.tournament,
              stageIndex,
            );
            final refreshedAssignments = refreshed.suggestionsForBoard(
              board,
              limit: 1 + count,
            );
            final refreshedNext = refreshedAssignments.firstOrNull;
            final refreshedAlternativeTexts =
                settings.readAlternativeRecommendations
                ? refreshedAssignments
                      .skip(1)
                      .where(
                        (assignment) =>
                            assignment.entry.match.hasPlayers &&
                            !assignment.entry.match.isResolved,
                      )
                      .take(settings.alternativeRecommendationCount)
                      .map(
                        (assignment) =>
                            'Alternativ: ${spokenMatchLabel(assignment.entry.match, settings, profilesById)} an ${_spokenBoardName(boardName)}.',
                      )
                      .toList()
                : const <String>[];
            return refreshedNext != null &&
                widget.tournament.boardDisplayName(board) == boardName &&
                identical(refreshedNext.entry.match, nextMatch) &&
                refreshedAlternativeTexts.length == alternativeMatches.length &&
                List.generate(
                  alternativeMatches.length,
                  (index) =>
                      refreshedAlternativeTexts[index] ==
                      alternativeMatches[index],
                ).every((matches) => matches);
          },
        ),
      );
    } catch (error) {
      debugPrint('Turnierempfehlung konnte nicht angesagt werden: $error');
    }
  }

  String _spokenBoardName(String boardName) {
    final match = RegExp(r'^Board\s+(\d+)$').firstMatch(boardName);
    return match == null ? boardName : 'Board Nummer ${match.group(1)}';
  }

  Future<void> _startTournamentClock() async {
    if (widget.tournament.startedAt != null) return;
    final previous = widget.tournament.startedAt;
    widget.tournament.startedAt = DateTime.now();
    try {
      await _saveTournamentProgress(propagateError: true);
      if (mounted) setState(() {});
    } catch (_) {
      widget.tournament.startedAt = previous;
      rethrow;
    }
  }

  Future<void> _editTournamentTimes(
    DateTime? startedAt,
    DateTime? finishedAt,
  ) async {
    if (startedAt != null &&
        finishedAt != null &&
        finishedAt.isBefore(startedAt)) {
      throw ArgumentError('Die Endzeit muss nach der Startzeit liegen.');
    }
    final previousStart = widget.tournament.startedAt;
    final previousEnd = widget.tournament.finishedAt;
    final previousPausedAt = widget.tournament.pausedAt;
    final previousTotalPausedSeconds = widget.tournament.totalPausedSeconds;
    widget.tournament
      ..startedAt = startedAt
      ..finishedAt = finishedAt;
    if (startedAt != previousStart) {
      widget.tournament
        ..pausedAt = null
        ..totalPausedSeconds = 0;
    }
    try {
      await _saveTournamentProgress(propagateError: true);
      if (mounted) setState(() {});
    } catch (_) {
      widget.tournament
        ..startedAt = previousStart
        ..finishedAt = previousEnd
        ..pausedAt = previousPausedAt
        ..totalPausedSeconds = previousTotalPausedSeconds;
      rethrow;
    }
  }

  Future<void> _resetTournamentClock() async {
    final tournament = widget.tournament;
    if (tournament.startedAt == null || tournament.finishedAt != null) return;
    final previousStart = tournament.startedAt;
    final previousEnd = tournament.finishedAt;
    final previousPausedAt = tournament.pausedAt;
    final previousTotalPausedSeconds = tournament.totalPausedSeconds;
    TournamentTiming.resetClock(tournament, DateTime.now());
    try {
      await _saveTournamentProgress(propagateError: true);
      if (mounted) setState(() {});
    } catch (_) {
      tournament
        ..startedAt = previousStart
        ..finishedAt = previousEnd
        ..pausedAt = previousPausedAt
        ..totalPausedSeconds = previousTotalPausedSeconds;
      rethrow;
    }
  }

  Future<void> _saveTournamentProgress({
    bool propagateError = false,
    GroupMatch? achievementMatch,
    bool checkAchievementInputs = false,
    bool forceHistoricalAchievementRefresh = false,
    bool allowUnfinishingCompleted = false,
    TournamentTrashReason? trashReason,
  }) async {
    _standingsCache.clear();
    var achievementInputsChanged = false;
    try {
      _leagueRuntime?.writeTo(widget.tournament);
      await _runController.saveProgressWithIntent(
        tournament: widget.tournament,
        activeStageIndex: _activeStageIndex,
        completedStageIndexes: _completedStageIndexes,
        allowUnfinishingCompleted: allowUnfinishingCompleted,
        trashReason: trashReason,
      );
      if (checkAchievementInputs) {
        final signature = _achievementResultSignature();
        achievementInputsChanged = signature != _lastAchievementResultSignature;
        _lastAchievementResultSignature = signature;
      }
      if (achievementMatch != null) achievementInputsChanged = true;
      if (mounted && _directorSaveError != null) {
        setState(() => _directorSaveError = null);
      }
    } catch (error, stackTrace) {
      debugPrint(
        'Turnierstand konnte nicht gespeichert werden: $error\n$stackTrace',
      );
      if (!mounted) return;
      setState(
        () => _directorSaveError =
            'Änderungen sind noch nicht sicher gespeichert. Bitte erneut speichern.\n$error',
      );
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Änderungen konnten nicht gespeichert werden.\n$error'),
          duration: const Duration(seconds: 6),
          showCloseIcon: true,
          closeIconColor: Theme.of(context).colorScheme.onInverseSurface,
        ),
      );
      if (propagateError) rethrow;
    }
    if (achievementInputsChanged) {
      try {
        _queueAchievementRefresh(
          achievementMatch,
          forceHistoricalUnlockRefresh:
              forceHistoricalAchievementRefresh ||
              (checkAchievementInputs && achievementMatch == null),
        );
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Achievement-Fortschritt konnte nicht aktualisiert werden: $error',
              ),
            ),
          );
        }
      }
    }
  }

  Future<void> _substituteLeagueTeam(int teamSide) async {
    final league = widget.tournament.leagueMatch;
    if (league == null || _savingLeagueSettings) return;
    final remaining = league.substitutionsRemaining(teamSide);
    if (remaining < 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Für dieses Team sind keine Auswechselungen mehr verfügbar.',
          ),
        ),
      );
      return;
    }
    final teamName = teamSide == 0 ? league.homeTeam : league.awayTeam;
    final roster = teamSide == 0 ? league.homePlayers : league.awayPlayers;
    final choice = await showDialog<(int, int)>(
      context: context,
      builder: (context) => LeagueSubstitutionDialog(
        league: league,
        teamSide: teamSide,
        teamName: teamName,
      ),
    );
    if (choice == null || !mounted || _savingLeagueSettings) return;
    _leagueRuntime?.writeTo(widget.tournament);
    setState(() => _savingLeagueSettings = true);
    try {
      league.substitute(
        teamSide: teamSide,
        outPlayerIndex: choice.$1,
        inPlayerIndex: choice.$2,
      );
      final remainingAfter = league.substitutionBudgetRemaining(teamSide);
      widget.tournament.addActivity(
        'substitution',
        '$teamName hat ${roster[choice.$1]} gegen ${roster[choice.$2]} '
            'ausgewechselt. Übrige Auswechselungen: $remainingAfter',
      );
      _leagueRuntime = LeagueBoardRuntime(widget.tournament)
        ..installOn(widget.tournament);
      setState(() {});
      await _saveTournamentProgress(propagateError: true);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Auswechselung fehlgeschlagen: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingLeagueSettings = false);
    }
  }

  Future<void> _assignLeagueDoublePartners(int teamSide) async {
    final league = widget.tournament.leagueMatch;
    if (league == null || _savingLeagueSettings) return;
    final assignments = await showDialog<Map<int, List<int>>>(
      context: context,
      builder: (context) =>
          LeagueTeamPairingsDialog(league: league, teamSide: teamSide),
    );
    if (assignments == null || !mounted || _savingLeagueSettings) return;
    _leagueRuntime?.writeTo(widget.tournament);
    setState(() => _savingLeagueSettings = true);
    try {
      for (final entry in assignments.entries) {
        if (entry.key < 0 ||
            entry.key >= league.games.length ||
            !league.games[entry.key].isDouble) {
          throw const FormatException('Ungültige Doppelaufstellung.');
        }
        if (teamSide == 0) {
          league.games[entry.key].home = List<int>.from(entry.value);
        } else {
          league.games[entry.key].away = List<int>.from(entry.value);
        }
      }
      league.validate();
      widget.tournament.addActivity(
        'doubles_pairings_confirmed',
        '${teamSide == 0 ? league.homeTeam : league.awayTeam} hat die Doppelpartner festgelegt.',
      );
      _leagueRuntime = LeagueBoardRuntime(widget.tournament)
        ..installOn(widget.tournament);
      setState(() {});
      await _saveTournamentProgress(propagateError: true);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Doppelaufstellung fehlgeschlagen: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingLeagueSettings = false);
    }
  }

  Future<void> _addLeagueReservePlayer(int teamSide) async {
    final league = widget.tournament.leagueMatch;
    if (league == null ||
        league.variant != LeagueMatchVariant.adjusted ||
        _savingLeagueSettings) {
      return;
    }
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _ParticipantNameDialog(),
    );
    if (name == null || name.trim().isEmpty || !mounted) return;
    _leagueRuntime?.writeTo(widget.tournament);
    setState(() => _savingLeagueSettings = true);
    try {
      final oldHomeCount = league.homePlayers.length;
      league.addReservePlayers(teamSide: teamSide, names: [name]);
      final player = TournamentPlayer.create(
        name: name.trim(),
        isGenerated: false,
      );
      final insertAt = teamSide == 0
          ? min(oldHomeCount, widget.tournament.players.length)
          : widget.tournament.players.length;
      widget.tournament.players.insert(insertAt, player);
      final teamName = teamSide == 0 ? league.homeTeam : league.awayTeam;
      widget.tournament.addActivity(
        'reserve_added',
        '$teamName hat ${player.name} als Ersatzspieler hinzugefügt.',
      );
      _leagueRuntime = LeagueBoardRuntime(widget.tournament)
        ..installOn(widget.tournament);
      setState(() {});
      await _saveTournamentProgress(propagateError: true);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ersatzspieler fehlgeschlagen: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingLeagueSettings = false);
    }
  }

  Future<void> _addLeagueSubstitution(int teamSide) async {
    final league = widget.tournament.leagueMatch;
    if (league == null ||
        league.variant != LeagueMatchVariant.adjusted ||
        _savingLeagueSettings) {
      return;
    }
    final teamName = teamSide == 0 ? league.homeTeam : league.awayTeam;
    // Vorab prüfen, damit eine abgelehnte Änderung keine Runtime-Rebuilds und
    // kein Flackern der Mannschaftslisten auslöst.
    if (!league.canAddSubstitutionBudget(teamSide)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Maximale Auswechselungen für $teamName erreicht '
            '(${league.maximumSubstitutionBudget(teamSide)}).',
          ),
        ),
      );
      return;
    }
    // Kontingentänderungen berühren keine Partie-Ergebnisse; ein Write-Back
    // würde nur die bereits projizierten Boards unnötig neu erzeugen.
    setState(() => _savingLeagueSettings = true);
    try {
      league.addSubstitutionBudget(teamSide: teamSide);
      final budgetRemaining = league.substitutionBudgetRemaining(teamSide);
      widget.tournament.addActivity(
        'substitution_budget',
        'Auswechselung hinzugefügt: $teamName hat eine zusätzliche '
            'Auswechselung erhalten. Verfügbar: $budgetRemaining',
      );
      // Nur das Kontingent hat sich geändert: Keine neue LeagueBoardRuntime
      // erzeugen und keine Boards neu installieren, sonst flackern die
      // Heim-/Gastteam-Listen bei jedem Klick auf „Auswechselung hinzufügen“.
      setState(() {});
      await _saveTournamentProgress(propagateError: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Auswechselung hinzugefügt. Für $teamName sind noch '
              '$budgetRemaining verfügbar.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Zusätzliche Auswechselung fehlgeschlagen: $error'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _savingLeagueSettings = false);
    }
  }

  String _achievementResultSignature() {
    final matches = <GroupMatch>{};
    for (final stage in widget.tournament.runStages) {
      matches.addAll(_achievementMatchesForStage(stage));
    }
    final source = jsonEncode({
      'rankingIds': [...widget.tournament.rankingIds]..sort(),
      'countsForRanking': widget.tournament.countsForRanking,
      'effectiveDate': widget.tournament.effectiveDate.toIso8601String(),
      'finishedAt': widget.tournament.finishedAt?.toIso8601String(),
      'completedStages': widget.tournament.completedStageIndexes.toList()
        ..sort(),
      'players': [
        for (final player in widget.tournament.players)
          for (final individual in player.individuals)
            individual.profileId ?? individual.name,
      ],
      'matches': [
        for (final match in matches)
          if (match.hasResult)
            {
              'participants': [
                for (final player in [
                  if (match.homePlayer != null) match.homePlayer!,
                  if (match.awayPlayer != null) match.awayPlayer!,
                  ...match.players,
                ])
                  for (final individual in player.individuals)
                    individual.profileId ?? individual.name,
              ],
              'scratchedPlayer':
                  match.scratchedPlayer?.profileId ??
                  match.scratchedPlayer?.name,
              'kratzerLifeChanges': [
                for (final change in match.kratzerLifeChanges)
                  [
                    change.player.profileId ?? change.player.name,
                    change.amount,
                  ],
              ],
              'homeLegs': match.homeLegs,
              'awayLegs': match.awayLegs,
              'homeSets': match.homeSets,
              'awaySets': match.awaySets,
              'startedAt': match.startedAt?.toIso8601String(),
              'finishedAt': match.finishedAt?.toIso8601String(),
              'annulled': match.isAnnulled,
              'withdrawalIgnored': match.withdrawalIgnored,
              'bestPerformances': [
                for (final performance in match.bestPerformances)
                  performance.toJson(),
              ],
            },
      ],
    });
    var hash = 0x811c9dc5;
    for (final codeUnit in source.codeUnits) {
      hash = ((hash ^ codeUnit) * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16);
  }

  Future<void> _refreshAchievementsForTournament(
    GroupMatch? achievementMatch, {
    bool forceHistoricalUnlockRefresh = false,
  }) async {
    final tournament = widget.tournament;
    if (tournament.players.any((player) => player.isTeam) ||
        !tournament.countsForRanking ||
        tournament.rankingIds.isEmpty) {
      return;
    }
    final rankings =
        (await ResultEntryPerformanceTrace.measureAsync(
          'achievement_load_rankings',
          () => _localRankings,
        )).where(
          (ranking) =>
              ranking.achievementsEnabled &&
              !(ranking.isCompleted && tournament.finishedAt == null) &&
              tournament.rankingIds.contains(ranking.id),
        );
    if (rankings.isEmpty) return;
    final database = LocalAppDatabase();
    final catalogPlayerIds = (await ResultEntryPerformanceTrace.measureAsync(
      'achievement_load_catalog_players',
      database.loadPlayerProfiles,
    )).map((profile) => profile.id).toSet();
    final service = RankingAchievementService(
      database: database,
      tournamentStorage: _tournamentStorage,
    );
    final achievementNotices =
        <({TournamentAchievementNotice notice, DateTime? unlockedAt})>[];
    final allTournamentMatches = {
      for (final stage in tournament.runStages)
        ..._achievementMatchesForStage(stage),
    };
    final tournamentPlayerIds = {
      for (final player in tournament.players.expand(
        (player) => player.individuals,
      ))
        if (player.profileId != null) player.profileId!,
    };
    final matchPlayerIds = {
      if (achievementMatch != null)
        for (final player in [
          if (achievementMatch.homePlayer != null) achievementMatch.homePlayer!,
          if (achievementMatch.awayPlayer != null) achievementMatch.awayPlayer!,
          ...achievementMatch.players,
        ])
          for (final individual in player.individuals)
            if (individual.profileId != null) individual.profileId!,
    };
    for (final ranking in rankings) {
      final tournaments = await ResultEntryPerformanceTrace.measureAsync(
        'achievement_load_ranking_tournaments',
        () => _tournamentStorage.loadTournamentsForRanking(
          ranking.id,
          from:
              ranking.validFromDate ??
              (ranking.validFromYear == null
                  ? null
                  : DateTime(ranking.validFromYear!, 1, 1)),
          through:
              ranking.validToDate ??
              (ranking.validToYear == null
                  ? null
                  : DateTime(ranking.validToYear!, 12, 31)),
        ),
      );
      final rankingPlayerIds = await ResultEntryPerformanceTrace.measureAsync(
        'achievement_load_ranking_players',
        () => database.loadRankingPlayerIds(ranking.id),
      );
      final affectedPlayerIds = rankingPlayerIds.where((playerId) {
        if (!catalogPlayerIds.contains(playerId)) return false;
        final refreshTournament =
            achievementMatch == null || tournament.finishedAt != null;
        return refreshTournament
            ? tournamentPlayerIds.contains(playerId)
            : matchPlayerIds.contains(playerId);
      }).toList();
      if (affectedPlayerIds.isEmpty) continue;
      final defaultLiveMetrics = <AchievementMetric>{
        ...RankingAchievementService.liveMatchMetrics,
      }..removeAll(RankingAchievementService.bestPerformanceMetrics);
      final snapshots = <String, RankingAchievementSnapshot>{};
      final previousProgress = <String, Map<String, Map<String, Object?>>>{};
      for (final (index, playerId) in affectedPlayerIds.indexed) {
        previousProgress[playerId] =
            await ResultEntryPerformanceTrace.measureAsync(
              'achievement_load_previous_progress_$index',
              () =>
                  database.loadRankingAchievementProgress(ranking.id, playerId),
            );
      }
      final eloRefreshPlayerIds = affectedPlayerIds.where(
        (playerId) =>
            achievementMatch == null ||
            forceHistoricalUnlockRefresh ||
            tournament.finishedAt == null ||
            matchPlayerIds.contains(playerId),
      );
      final needsEloRefresh =
          ranking.type == RankingType.elo &&
          eloRefreshPlayerIds.any((playerId) {
            final eloProgress = previousProgress[playerId]?['elo_upset'];
            return eloProgress?['status'] != AchievementStatus.completed.name;
          });
      final eloSnapshot = needsEloRefresh
          ? await ResultEntryPerformanceTrace.measureAsync(
              'achievement_calculate_elo',
              () => LocalRankingEloService(
                database: database,
                tournamentStorage: _tournamentStorage,
              ).calculate(ranking, tournaments: tournaments),
            )
          : null;
      for (final (index, playerId) in affectedPlayerIds.indexed) {
        snapshots[playerId] = await ResultEntryPerformanceTrace.measureAsync(
          'achievement_refresh_player_$index',
          () {
            final isFullRefresh =
                achievementMatch == null || forceHistoricalUnlockRefresh;
            final isLiveMatchPlayer = matchPlayerIds.contains(playerId);
            final metricsToRefresh = <AchievementMetric>{};
            if (isFullRefresh) {
              metricsToRefresh.addAll(AchievementMetric.values);
            } else {
              if (tournament.finishedAt != null) {
                metricsToRefresh.addAll(
                  RankingAchievementService.tournamentOutcomeMetrics,
                );
              }
              if (isLiveMatchPlayer) {
                metricsToRefresh.addAll(defaultLiveMetrics);
              }
              if (isLiveMatchPlayer &&
                  achievementMatch.bestPerformances.isNotEmpty) {
                metricsToRefresh.addAll(
                  RankingAchievementService.bestPerformanceMetrics,
                );
              }
              final hasPreviousEncounter =
                  !isLiveMatchPlayer ||
                  allTournamentMatches.any((match) {
                    if (identical(match, achievementMatch) ||
                        !match.hasResult) {
                      return false;
                    }
                    return [
                      if (match.homePlayer != null) match.homePlayer!,
                      if (match.awayPlayer != null) match.awayPlayer!,
                      ...match.players,
                    ].any(
                      (player) => player.individuals.any(
                        (individual) => individual.profileId == playerId,
                      ),
                    );
                  });
              if (!hasPreviousEncounter) {
                metricsToRefresh.addAll(
                  RankingAchievementService.participationMetrics,
                );
              }
            }
            return service.refreshPlayer(
              ranking: ranking,
              playerProfileId: playerId,
              tournaments: tournaments,
              eloSnapshot: eloSnapshot,
              forceHistoricalUnlockRefresh: forceHistoricalUnlockRefresh,
              metricsToRefresh: metricsToRefresh,
            );
          },
        );
      }
      for (final entry in snapshots.entries) {
        final previous = previousProgress[entry.key] ?? const {};
        for (final progress in entry.value.evaluation.progress.values) {
          if (progress.isCompleted &&
              previous[progress.definition.id]?['status'] != 'completed' &&
              _shouldNotifyAchievement(progress.definition)) {
            achievementNotices.add((
              notice: TournamentAchievementNotice(
                playerProfileId: entry.key,
                playerName: _tournamentPlayerName(tournament, entry.key),
                achievementName: progress.definition.name,
                explanation: service.notificationExplanation(progress),
                rankingName: ranking.name,
              ),
              unlockedAt: progress.unlockedAt,
            ));
          }
        }
      }
    }
    final matchNotices = <TournamentAchievementNotice>[];
    var changed = false;
    for (final unlock in achievementNotices) {
      final targetMatch = const AchievementMatchResolver().resolve(
        playerProfileId: unlock.notice.playerProfileId,
        unlockedAt: unlock.unlockedAt,
        matches: allTournamentMatches,
        tournamentDate: tournament.effectiveDate,
        tournamentFinishedAt: tournament.finishedAt,
        fallbackMatch: achievementMatch,
      );
      if (targetMatch == null) continue;
      final notice = unlock.notice;
      final alreadyRecorded = targetMatch.achievementNotifications.any(
        (existing) =>
            existing.playerProfileId == notice.playerProfileId &&
            existing.playerName == notice.playerName &&
            existing.achievementName == notice.achievementName &&
            existing.rankingName == notice.rankingName,
      );
      if (alreadyRecorded) continue;
      targetMatch.achievementNotifications.add(notice);
      changed = true;
      if (identical(targetMatch, achievementMatch)) {
        matchNotices.add(notice);
      }
    }
    if (changed) {
      await _runController.saveProgress(
        tournament: tournament,
        activeStageIndex: _activeStageIndex,
        completedStageIndexes: _completedStageIndexes,
      );
    }
    if (!tournament.showAchievementNotifications ||
        matchNotices.isEmpty ||
        !mounted) {
      return;
    }
    final achievementNames = matchNotices
        .map((notice) => notice.achievementName)
        .toSet()
        .toList();
    final names = achievementNames.take(3).join(', ');
    final remainder =
        achievementNames.length - achievementNames.length.clamp(0, 3);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Achievement freigeschaltet: $names'
          '${remainder > 0 ? ' und $remainder weitere' : ''}',
        ),
      ),
    );
  }

  Future<void> _achievementRefreshQueue = Future<void>.value();

  bool _shouldNotifyAchievement(AchievementDefinition definition) =>
      switch (definition.metric) {
        AchievementMetric.monthlyCheckoutRate ||
        AchievementMetric.monthlyAverage ||
        AchievementMetric.monthlyScoring ||
        AchievementMetric.rankingGold ||
        AchievementMetric.rankingSilver ||
        AchievementMetric.rankingBronze ||
        AchievementMetric.rankingMvp => false,
        _ => true,
      };

  void _queueAchievementRefresh(
    GroupMatch? match, {
    bool forceHistoricalUnlockRefresh = false,
  }) {
    _achievementRefreshQueue = _achievementRefreshQueue.then((_) async {
      if (!mounted) return;
      try {
        await ResultEntryPerformanceTrace.measureAsync(
          'achievement_refresh',
          () => _refreshAchievementsForTournament(
            match,
            forceHistoricalUnlockRefresh: forceHistoricalUnlockRefresh,
          ),
        );
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Achievement-Fortschritt konnte nicht aktualisiert werden: $error',
              ),
              duration: const Duration(seconds: 6),
              showCloseIcon: true,
            ),
          );
        }
      }
    });
  }

  String _tournamentPlayerName(CreatedTournament tournament, String profileId) {
    for (final player in tournament.players) {
      for (final individual in player.individuals) {
        if ((individual.profileId ?? individual.name) == profileId) {
          return individual.name;
        }
      }
    }
    return profileId;
  }

  List<GroupMatch> _achievementMatchesForStage(TournamentRunStage stage) {
    final matches = <GroupMatch>{};
    if (stage is GroupTournamentRunStage) {
      for (final group in stage.groups) {
        matches
          ..addAll(group.matches)
          ..addAll(group.knockoutRounds.expand((round) => round))
          ..addAll(group.placementMatches);
      }
    } else if (stage is KnockoutTournamentRunStage) {
      matches.addAll(stage.matches);
    }
    return matches.toList();
  }

  String _tournamentTypeLabel() {
    final tournament = widget.tournament;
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

  Future<void> _saveTournamentName() async {
    final name = _tournamentNameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Der Turniername darf nicht leer sein.')),
      );
      return;
    }

    final previousName = widget.tournament.name;
    widget.tournament.name = name;
    if (name != previousName) {
      widget.tournament.addActivity(
        'tournament_name_changed',
        'Turniername geändert: $previousName → $name',
      );
    }
    try {
      await _saveTournamentProgress(propagateError: true);
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Turniername gespeichert.'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (_) {
      widget.tournament.name = previousName;
      if (name != previousName) widget.tournament.activityLog.removeLast();
      _tournamentNameController.text = previousName;
    }
  }

  Future<void> _editTournamentConfiguration() async {
    if (widget.tournament.leagueMatch != null) {
      final updatedTournament = await Navigator.of(context)
          .push<CreatedTournament>(
            MaterialPageRoute<CreatedTournament>(
              builder: (_) => LeagueMatchPage(
                tournament: widget.tournament,
                storage: _tournamentStorage,
                editConfigurationOnly: true,
              ),
            ),
          );
      if (!mounted || updatedTournament == null) return;
      Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute<void>(
          builder: (_) => TournamentRunPage(
            tournament: updatedTournament,
            tournamentStorage: _tournamentStorage,
          ),
        ),
      );
      return;
    }
    final updatedTournament = await Navigator.of(context)
        .push<CreatedTournament>(
          MaterialPageRoute<CreatedTournament>(
            builder: (_) => TournamentCreationPage(
              tournamentStorage: _tournamentStorage,
              existingTournament: widget.tournament,
            ),
          ),
        );
    if (!mounted || updatedTournament == null) return;
    Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute<void>(
        builder: (_) => TournamentRunPage(
          tournament: updatedTournament,
          tournamentStorage: _tournamentStorage,
        ),
      ),
    );
  }

  Future<void> _pickTournamentName() async {
    try {
      final tournaments =
          (await _tournamentStorage.loadTournaments())
              .where((tournament) => tournament.id != widget.tournament.id)
              .toList()
            ..sort((a, b) {
              final aDate = a.effectiveDate;
              final bDate = b.effectiveDate;
              return bDate.compareTo(aDate);
            });
      if (!mounted) return;
      final selected = await showDialog<CreatedTournament>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Name eines anderen Turniers öffnen'),
          content: SizedBox(
            width: 480,
            height: 360,
            child: tournaments.isEmpty
                ? const Center(
                    child: Text('Keine anderen Turniere gespeichert.'),
                  )
                : ListView.separated(
                    itemCount: tournaments.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final tournament = tournaments[index];
                      return ListTile(
                        title: Text(tournament.name),
                        subtitle: Text(
                          tournament.effectiveDate
                              .toLocal()
                              .toString()
                              .split(' ')
                              .first,
                        ),
                        onTap: () => Navigator.pop(context, tournament),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Schließen'),
            ),
          ],
        ),
      );
      if (selected == null || !mounted) return;
      _tournamentNameController.text = selected.name;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Turniere konnten nicht geladen werden: $error'),
          ),
        );
      }
    }
  }

  Future<void> _saveDirectorMode({
    required bool enabled,
    String strategy = 'group',
  }) async {
    if (enabled && !await _confirmFixedScheduleRebuild()) return;
    final previousEnabled = widget.tournament.directorModeEnabled;
    final previousStrategy = widget.tournament.directorSchedulingStrategy;
    final previousViewMode = _stageViewMode;
    final previousOrders = _fixedScheduleOrders();
    final previousWaitlist = widget.tournament.directorGlobalWaitlist.copy();
    final previousManuallyAdjusted =
        widget.tournament.fixedScheduleManuallyAdjusted;
    setState(() {
      widget.tournament.directorModeEnabled = enabled;
      widget.tournament.directorSchedulingStrategy = enabled
          ? strategy
          : previousStrategy;
      if (_stageViewMode == StageViewMode.director && !enabled) {
        _stageViewMode = StageViewMode.dashboard;
      }
      if (enabled && _stageViewMode == StageViewMode.dashboard) {
        _stageViewMode = StageViewMode.director;
      }
      _reinitializeFixedSchedule();
      _initializeGlobalWaitlist();
    });
    try {
      await _saveTournamentProgress(propagateError: true);
    } catch (_) {
      widget.tournament.directorModeEnabled = previousEnabled;
      widget.tournament.directorSchedulingStrategy = previousStrategy;
      widget.tournament.fixedScheduleManuallyAdjusted =
          previousManuallyAdjusted;
      widget.tournament.directorGlobalWaitlist = previousWaitlist;
      _stageViewMode = previousViewMode;
      _restoreFixedScheduleOrders(previousOrders);
      if (mounted) setState(() {});
      rethrow;
    }
  }

  Future<void> _saveDirectorPlayOrderMode(String mode) async {
    if (mode == 'fixed_schedule' &&
        widget.tournament.fixedScheduleManuallyAdjusted &&
        !await _confirmFixedScheduleRebuild()) {
      return;
    }
    final previous = widget.tournament.directorPlayOrderMode;
    final previousStrategy = widget.tournament.directorSchedulingStrategy;
    final previousWaitlist = widget.tournament.directorGlobalWaitlist.copy();
    final entries = const OrderOfPlayController().entries(widget.tournament);
    final previousOrders = {
      for (final entry in entries) entry.match: entry.match.fixedScheduleOrder,
    };
    setState(() {
      widget.tournament.directorPlayOrderMode = mode;
      widget.tournament.directorSchedulingStrategy =
          DirectorScheduleModes.schedulingStrategy(previousStrategy, mode);
    });
    if (mode != 'dynamic') {
      widget.tournament.fixedScheduleManuallyAdjusted = false;
      const OrderOfPlayController().initializeFixedSchedule(widget.tournament);
    } else {
      _initializeGlobalWaitlist();
    }
    try {
      await _saveTournamentProgress(propagateError: true);
    } catch (_) {
      widget.tournament.directorPlayOrderMode = previous;
      widget.tournament.directorSchedulingStrategy = previousStrategy;
      widget.tournament.directorGlobalWaitlist = previousWaitlist;
      for (final entry in entries) {
        entry.match.fixedScheduleOrder = previousOrders[entry.match];
      }
      if (mounted) setState(() {});
      rethrow;
    }
  }

  Future<void> _moveFixedScheduleMatch(
    GroupMatch match, {
    required bool first,
    int? targetIndex,
  }) async {
    final controller = const OrderOfPlayController();
    final entries = controller.entries(widget.tournament);
    final previous = {
      for (final entry in entries) entry.match: entry.match.fixedScheduleOrder,
    };
    final stageIndex = entries
        .where((entry) => identical(entry.match, match))
        .firstOrNull
        ?.stageIndex;
    if (stageIndex == null) return;
    final moved = targetIndex != null || first
        ? controller.moveFixedScheduleMatch(
            widget.tournament,
            match,
            targetIndex: targetIndex ?? 0,
          )
        : controller.deferFixedScheduleMatch(widget.tournament, match);
    if (!moved) return;
    widget.tournament.fixedScheduleManuallyAdjusted = true;
    setState(() {});
    try {
      await _saveTournamentProgress(propagateError: true);
    } catch (_) {
      if (!mounted) return;
      for (final entry in entries) {
        entry.match.fixedScheduleOrder = previous[entry.match];
      }
      setState(() {});
    }
  }

  Future<void> _chooseFixedSchedulePosition(GroupMatch match) async {
    final entries = const OrderOfPlayController().entries(widget.tournament);
    final stageIndex = entries
        .where((entry) => identical(entry.match, match))
        .firstOrNull
        ?.stageIndex;
    if (stageIndex == null) return;
    final pending =
        entries
            .where(
              (entry) =>
                  entry.stageIndex == stageIndex && !entry.match.isResolved,
            )
            .toList()
          ..sort(
            (a, b) => (a.match.fixedScheduleOrder ?? 1 << 30).compareTo(
              b.match.fixedScheduleOrder ?? 1 << 30,
            ),
          );
    final selectedPosition = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Neue Position auswählen'),
        children: [
          for (var index = 0; index < pending.length; index++)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, index),
              child: Text('${index + 1} · ${pending[index].origin}'),
            ),
        ],
      ),
    );
    if (selectedPosition == null || !mounted) return;
    final targetMatch = pending[selectedPosition].match;
    final stageSchedule =
        entries.where((entry) => entry.stageIndex == stageIndex).toList()..sort(
          (a, b) => (a.match.fixedScheduleOrder ?? 1 << 30).compareTo(
            b.match.fixedScheduleOrder ?? 1 << 30,
          ),
        );
    final targetIndex = stageSchedule.indexWhere(
      (entry) => identical(entry.match, targetMatch),
    );
    if (targetIndex < 0) return;
    await _moveFixedScheduleMatch(
      match,
      first: false,
      targetIndex: targetIndex,
    );
  }

  Future<void> _reorderFixedScheduleMatch(
    GroupMatch match,
    GroupMatch target,
  ) async {
    final entries = const OrderOfPlayController().entries(widget.tournament);
    final stageIndex = entries
        .where((entry) => identical(entry.match, match))
        .firstOrNull
        ?.stageIndex;
    if (stageIndex == null) return;
    final stageSchedule =
        entries.where((entry) => entry.stageIndex == stageIndex).toList()..sort(
          (a, b) => (a.match.fixedScheduleOrder ?? 1 << 30).compareTo(
            b.match.fixedScheduleOrder ?? 1 << 30,
          ),
        );
    final targetIndex = stageSchedule.indexWhere(
      (entry) => identical(entry.match, target),
    );
    if (targetIndex < 0) return;
    await _moveFixedScheduleMatch(
      match,
      first: false,
      targetIndex: targetIndex,
    );
  }

  Future<void> _recomputeFixedSchedule() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Spielplan neu berechnen?'),
        content: const Text(
          'Die aktuelle Reihenfolge wird ersetzt. Bereits gespielte Partien behalten ihre Ergebnisse.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Neu berechnen'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final entries = const OrderOfPlayController().entries(widget.tournament);
    final previous = {
      for (final entry in entries) entry.match: entry.match.fixedScheduleOrder,
    };
    final previousManuallyAdjusted =
        widget.tournament.fixedScheduleManuallyAdjusted;
    for (final entry in entries) {
      entry.match.fixedScheduleOrder = null;
    }
    widget.tournament.fixedScheduleManuallyAdjusted = false;
    const OrderOfPlayController().initializeFixedSchedule(widget.tournament);
    setState(() {});
    try {
      await _saveTournamentProgress(propagateError: true);
    } catch (_) {
      if (!mounted) return;
      for (final entry in entries) {
        entry.match.fixedScheduleOrder = previous[entry.match];
      }
      widget.tournament.fixedScheduleManuallyAdjusted =
          previousManuallyAdjusted;
      setState(() {});
    }
  }

  Future<void> _openFixedScheduleEditor(FixedScheduleEditorScope scope) async {
    if (widget.tournament.directorPlayOrderMode != 'fixed_schedule') return;
    final previousOrders = _fixedScheduleOrders();
    final previousManuallyAdjusted =
        widget.tournament.fixedScheduleManuallyAdjusted;
    final applied = await showDialog<bool>(
      context: context,
      builder: (context) => FixedScheduleEditorDialog(
        tournament: widget.tournament,
        stageIndex: _activeStageIndex.clamp(
          0,
          widget.tournament.runStages.isEmpty
              ? 0
              : widget.tournament.runStages.length - 1,
        ),
        scope: scope,
        onApply: () => _saveTournamentProgress(propagateError: true),
      ),
    );
    if (applied == true && mounted) {
      widget.tournament.fixedScheduleManuallyAdjusted = true;
    } else if (mounted) {
      _restoreFixedScheduleOrders(previousOrders);
      widget.tournament.fixedScheduleManuallyAdjusted =
          previousManuallyAdjusted;
    }
    if (mounted) setState(() {});
  }

  Future<void> _saveRankingSelection({
    required bool countsForRanking,
    required List<String> rankingIds,
  }) async {
    if (widget.tournament.players.any((player) => player.isTeam)) return;
    if (_savingRankingSelection) return;
    final previousCounts = widget.tournament.countsForRanking;
    final previousIds = List<String>.from(widget.tournament.rankingIds);
    final previousLayouts = {
      for (final entry in widget.tournament.secondScreenLayouts.entries)
        entry.key: List<SecondScreenWidgetPlacement>.from(entry.value),
    };
    setState(() {
      _savingRankingSelection = true;
      widget.tournament.countsForRanking = countsForRanking;
      widget.tournament.rankingIds
        ..clear()
        ..addAll(countsForRanking ? rankingIds : const []);
      if (!countsForRanking || rankingIds.isEmpty) {
        for (final placements in widget.tournament.secondScreenLayouts.values) {
          placements.removeWhere(
            (placement) => placement.widgetId == 'ranking',
          );
        }
      }
    });
    try {
      await _saveTournamentProgress(
        propagateError: true,
        checkAchievementInputs: true,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        widget.tournament.countsForRanking = previousCounts;
        widget.tournament.rankingIds
          ..clear()
          ..addAll(previousIds);
        widget.tournament.secondScreenLayouts
          ..clear()
          ..addAll(previousLayouts);
      });
    } finally {
      if (mounted) {
        setState(() => _savingRankingSelection = false);
      }
    }
  }

  Future<void> _toggleRankingInclusion(bool enabled) async {
    var rankingIds = List<String>.from(widget.tournament.rankingIds);
    if (enabled) {
      final rankings = await _localRankings;
      final selected =
          rankings
              .where(
                (ranking) =>
                    !ranking.isCompleted && rankingIds.contains(ranking.id),
              )
              .firstOrNull ??
          rankings
              .where(
                (ranking) =>
                    !ranking.isCompleted && ranking.isDefaultForStatistics,
              )
              .firstOrNull;
      rankingIds = selected == null ? const [] : [selected.id];
    } else {
      rankingIds = const [];
    }
    await _saveRankingSelection(
      countsForRanking: enabled,
      rankingIds: rankingIds,
    );
  }

  Widget _rankingSettingsCard() => Card(
    child: ExpansionTile(
      initiallyExpanded: false,
      leading: const Icon(Icons.leaderboard_outlined),
      title: const Text('Ranglistenoptionen'),
      subtitle: const Text('Wertung und zugewiesene Ranglisten'),
      childrenPadding: const EdgeInsets.symmetric(horizontal: 16),
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Für Rangliste berücksichtigen'),
          subtitle: const Text(
            'Nur ausgewählte Ranglisten erhalten Ergebnisse dieses Turniers.',
          ),
          value: widget.tournament.countsForRanking,
          onChanged: _savingRankingSelection ? null : _toggleRankingInclusion,
        ),
        if (_savingRankingSelection) const LinearProgressIndicator(),
        if (widget.tournament.countsForRanking)
          FutureBuilder<List<LocalRanking>>(
            future: _localRankings,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text(
                  'Ranglisten konnten nicht geladen werden: ${snapshot.error}',
                );
              }
              if (!snapshot.hasData) {
                return const LinearProgressIndicator();
              }
              final rankings = snapshot.data!
                  .where((ranking) => !ranking.isCompleted)
                  .toList();
              if (rankings.isEmpty) {
                return const Text(
                  'Es gibt keine offene Rangliste zur Auswahl.',
                );
              }
              final selectedRankingId = widget.tournament.rankingIds
                  .where((id) => rankings.any((item) => item.id == id))
                  .firstOrNull;
              return RadioGroup<String>(
                groupValue: selectedRankingId,
                onChanged: (selected) {
                  if (selected == null || _savingRankingSelection) return;
                  _saveRankingSelection(
                    countsForRanking: true,
                    rankingIds: [selected],
                  );
                },
                child: Column(
                  children: [
                    for (final ranking in rankings)
                      RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        title: Text(ranking.name),
                        value: ranking.id,
                      ),
                  ],
                ),
              );
            },
          ),
      ],
    ),
  );

  int _nextKnockoutStageIndexForRules(int fromIndex) {
    for (
      var index = fromIndex + 1;
      index < widget.tournament.stages.length;
      index++
    ) {
      if (_isKnockoutStageType(widget.tournament.stages[index].type) &&
          widget.tournament.stages[index].type != 'qualification_playoff') {
        return index;
      }
    }
    return -1;
  }

  int get _runningRulesControlStageIndex {
    final activeIndex = _activeStageIndex;
    if (activeIndex > 0 &&
        activeIndex < widget.tournament.stages.length &&
        widget.tournament.stages[activeIndex].type == 'qualification_playoff' &&
        widget.tournament.stages[activeIndex - 1].isGroupStage) {
      return activeIndex - 1;
    }
    return activeIndex;
  }

  void _ensureRunningRulesDraft() {
    final index = _runningRulesControlStageIndex;
    if (index < 0 || index >= widget.tournament.stages.length) {
      _runningRulesDraft?.dispose();
      _runningRulesDraft = null;
      _runningRulesDraftStageIndex = null;
      return;
    }
    final knockoutIndex = _nextKnockoutStageIndexForRules(index);
    if (_runningRulesDraft != null &&
        _runningRulesDraftStageIndex == index &&
        _runningRulesDraft!.knockoutStageIndex == knockoutIndex) {
      return;
    }
    _runningRulesDraft?.dispose();
    _runningRulesDraft = RunningRulesDraft.fromStage(
      widget.tournament.stages[index],
      knockoutStage: knockoutIndex >= 0
          ? widget.tournament.stages[knockoutIndex]
          : null,
      knockoutStageIndex: knockoutIndex,
    );
    _runningRulesDraftStageIndex = index;
  }

  bool _runStageHasProgress(TournamentRunStage stage) =>
      _matchesForStage(stage).any((match) {
        final isAutoBye =
            match.allowsBye &&
            !match.isAnnulled &&
            match.startedAt == null &&
            match.finishedAt == null &&
            match.homeLegs == null &&
            match.awayLegs == null &&
            match.homeSets == null &&
            match.awaySets == null &&
            (match.winner != null || match.hasResult);
        if (isAutoBye) return false;
        return match.isResolved ||
            match.isAnnulled ||
            match.startedAt != null ||
            match.homeLegs != null ||
            match.awayLegs != null ||
            match.homeSets != null ||
            match.awaySets != null;
      });

  String? _runningRulesDisabledReasonForStage(int index) {
    if (widget.tournament.leagueMatch != null) {
      return 'Regeln sind in Ligaspielen nicht änderbar.';
    }
    if (widget.tournament.importedArchive != null) {
      return 'Regeln sind in importierten Archiv-Turnieren nicht änderbar.';
    }
    if (widget.tournament.isKratzerTournament) {
      return 'Regeln sind in Kratzer-Turnieren nicht änderbar.';
    }
    if (widget.tournament.players.any((player) => player.isTeam)) {
      return 'Regeln sind in Team-Turnieren hier nicht änderbar.';
    }
    if (index < 0 ||
        index >= widget.tournament.stages.length ||
        index >= widget.tournament.runStages.length) {
      return 'Phase nicht gefunden.';
    }
    final isUnplayedPlayoffSetup =
        index + 1 == _activeStageIndex &&
        _activeStageIndex < widget.tournament.stages.length &&
        widget.tournament.stages[_activeStageIndex].type ==
            'qualification_playoff' &&
        !_runStageHasProgress(widget.tournament.runStages[_activeStageIndex]);
    if (_completedStageIndexes.contains(index) && !isUnplayedPlayoffSetup) {
      return 'Diese Phase ist abgeschlossen und kann nicht mehr geändert werden.';
    }
    final stage = widget.tournament.stages[index];
    if (!stage.isGroupStage && !_isKnockoutStageType(stage.type)) {
      return 'Für diesen Phasentyp sind laufende Regeländerungen nicht verfügbar.';
    }
    return null;
  }

  bool _canEditRunningRulesForStage(int index) =>
      _runningRulesDisabledReasonForStage(index) == null;

  List<TournamentPlayer> _playersForRunStage(TournamentRunStage stage) {
    final players = <TournamentPlayer>[];
    void add(TournamentPlayer? player) {
      if (player != null && !players.contains(player)) players.add(player);
    }

    if (stage is GroupTournamentRunStage) {
      for (final group in stage.groups) {
        for (final player in group.players) {
          add(player);
        }
      }
    } else if (stage is KnockoutTournamentRunStage) {
      if (stage.participants.isNotEmpty) {
        for (final player in stage.participants) {
          add(player);
        }
      } else {
        for (final match in stage.matches) {
          add(match.homePlayer);
          add(match.awayPlayer);
          for (final player in match.players) {
            add(player);
          }
        }
      }
    }
    return players;
  }

  Future<void> _applyRunningRulesDraft() async {
    final draft = _runningRulesDraft;
    final index = _runningRulesDraftStageIndex ?? _activeStageIndex;
    if (draft == null ||
        _runningRulesDraftStageIndex != _runningRulesControlStageIndex ||
        _savingRunningRulesSettings) {
      return;
    }
    final disabledReason = _runningRulesDisabledReasonForStage(index);
    if (disabledReason != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(disabledReason)));
      return;
    }

    final previousStage = widget.tournament.stages[index];
    final previousRunStage = widget.tournament.runStages[index];
    final isLastStage = index == widget.tournament.stages.length - 1;
    final updatedStage = draft.applyTo(previousStage);
    var players = _playersForRunStage(previousRunStage);
    if (players.isEmpty && index > 0) {
      players = _advancingPlayersFromStage(
        widget.tournament.runStages[index - 1],
      );
    }

    if (!isLastStage && updatedStage.isGroupStage) {
      if (draft.parsedQualifierCount == null ||
          draft.parsedQualifierCount! < 1) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Bitte mindestens eine weiterkommende Person angeben.',
            ),
          ),
        );
        return;
      }
      final plan = draft.planFor(updatedStage.groupSizes);
      final validation = plan == null
          ? const <String>[]
          : const QualificationPlanEngine().validationMessages(
              plan,
              groupSizes: updatedStage.groupSizes,
            );
      if (validation.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Bitte die Weiterkommensregeln zuerst korrigieren.'),
          ),
        );
        return;
      }
    } else if (!isLastStage &&
        _isKnockoutStageType(updatedStage.type) &&
        !draft.playsKnockoutFully) {
      final advancing = draft.parsedKnockoutAdvancingCount;
      final participants =
          updatedStage.knockoutParticipantCount ?? players.length;
      if (advancing == null || advancing < 4 || advancing >= participants) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Bitte eine Weiterkommenszahl zwischen 4 und '
              '${participants - 1} angeben.',
            ),
          ),
        );
        return;
      }
    }

    final isEditingBeforeUnplayedPlayoff =
        index + 1 == _activeStageIndex &&
        _activeStageIndex < widget.tournament.stages.length &&
        widget.tournament.stages[_activeStageIndex].type ==
            'qualification_playoff' &&
        !_runStageHasProgress(widget.tournament.runStages[_activeStageIndex]);
    final updatedRunStage =
        updatedStage.isGroupStage && previousRunStage is GroupTournamentRunStage
        ? GroupTournamentRunStage(
            name: previousRunStage.name,
            groupPlayType: previousRunStage.groupPlayType,
            groups: previousRunStage.groups,
            qualificationPlan: _qualificationPlanForStage(updatedStage),
            tieBreakers: updatedStage.groupTieBreakers,
            allowTieBreakDeciders: updatedStage.allowGroupTieBreakDeciders,
            tieDeciderMode: previousRunStage.tieDeciderMode,
            tieBreakGameFormat: updatedStage.tieBreakGameFormat,
          )
        : _buildRunStageFromPlayers(updatedStage, players);
    final followUpIndex = draft.knockoutStageIndex;
    final followUpStage =
        followUpIndex > index && followUpIndex < widget.tournament.stages.length
        ? widget.tournament.stages[followUpIndex]
        : null;
    final followUpPlayers = updatedStage.isGroupStage
        ? _advancingPlayersFromGroupStage(
            updatedRunStage as GroupTournamentRunStage,
          )
        : _advancingPlayersFromStage(updatedRunStage);
    final plannedFinalCount = updatedStage.isGroupStage
        ? draft.parsedQualifierCount ?? followUpPlayers.length
        : followUpPlayers.length;
    final updatedFollowUpStage =
        updatedStage.isGroupStage &&
            followUpStage != null &&
            _isKnockoutStageType(followUpStage.type)
        ? RunningRulesPropagation()
              .adaptStage(followUpStage, incomingPlayers: plannedFinalCount)
              .withKnockoutRunningRules(
                advancingCount: draft.parsedKnockoutAdvancingCount,
                seedingMode: draft.knockoutSeedingMode,
                placementPlaces: List<int>.from(draft.placementPlaces),
                generalTieResolutionMode: draft.generalTieResolutionMode,
                bracketSize: draft.knockoutBracketSize,
              )
        : null;
    if (updatedFollowUpStage != null && !draft.playsKnockoutFully) {
      final advancing = draft.parsedKnockoutAdvancingCount;
      final participants =
          updatedFollowUpStage.knockoutParticipantCount ??
          followUpPlayers.length;
      if (advancing == null || advancing < 4 || advancing >= participants) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Bitte eine Weiterkommenszahl zwischen 4 und '
              '${participants - 1} angeben.',
            ),
          ),
        );
        return;
      }
    }
    final propagatedStages = <int, TournamentStage>{};
    final propagatedRunStages = <int, TournamentRunStage>{};
    final cascadeResetIndexes = [
      for (
        var stageIndex = index + 1;
        stageIndex < widget.tournament.runStages.length;
        stageIndex++
      )
        if (_runStageHasProgress(widget.tournament.runStages[stageIndex]))
          stageIndex,
    ];
    if (isEditingBeforeUnplayedPlayoff &&
        updatedRunStage is GroupTournamentRunStage) {
      final playoffPlayers = _qualificationPlayoffPlayers(updatedRunStage)
          .where(
            (player) =>
                PlayerWithdrawalService.policy(widget.tournament, player) ==
                null,
          )
          .toList();
      if (playoffPlayers.length < 2 ||
          playoffPlayers.length.isOdd ||
          updatedRunStage.qualificationPlan?.playoffWinnerCount == 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Vor Beginn der Playoffs müssen mindestens zwei Personen paarweise qualifiziert sein.',
            ),
          ),
        );
        return;
      }
      final playoffStage = _qualificationPlayoffStageConfig(
        updatedRunStage,
        followUpPlayers.length,
        playoffPlayers.length,
      );
      final playoffIndex = index + 1;
      propagatedStages[playoffIndex] = playoffStage;
      propagatedRunStages[playoffIndex] = _buildRunStageFromPlayers(
        playoffStage,
        [...followUpPlayers, ...playoffPlayers],
      );
    }
    if (updatedFollowUpStage != null) {
      propagatedStages[followUpIndex] = updatedFollowUpStage;
      final finalIncomingPlayers =
          isEditingBeforeUnplayedPlayoff &&
              propagatedRunStages.containsKey(index + 1)
          ? _advancingPlayersFromStage(propagatedRunStages[index + 1]!)
          : followUpPlayers;
      propagatedRunStages[followUpIndex] = _buildRunStageFromPlayers(
        updatedFollowUpStage,
        finalIncomingPlayers,
      );
      var incomingPlayersForStage = _advancingPlayersFromStage(
        propagatedRunStages[followUpIndex]!,
      );
      var incomingCount = incomingPlayersForStage.length;
      for (
        var stageIndex = followUpIndex + 1;
        stageIndex < widget.tournament.stages.length;
        stageIndex++
      ) {
        final currentStage = widget.tournament.stages[stageIndex];
        final adapted = RunningRulesPropagation().adaptStage(
          currentStage,
          incomingPlayers: incomingCount,
        );
        final changed = adapted != currentStage;
        if (changed) {
          propagatedStages[stageIndex] = adapted;
        }
        final canRebuildRunStage =
            stageIndex > _activeStageIndex &&
            stageIndex < widget.tournament.runStages.length &&
            (cascadeResetIndexes.contains(stageIndex) ||
                (!_completedStageIndexes.contains(stageIndex) &&
                    !_runStageHasProgress(
                      widget.tournament.runStages[stageIndex],
                    )));
        if (canRebuildRunStage &&
            (changed || propagatedRunStages.containsKey(stageIndex - 1))) {
          propagatedRunStages[stageIndex] = _buildRunStageFromPlayers(
            adapted,
            incomingPlayersForStage,
          );
          incomingPlayersForStage = _advancingPlayersFromStage(
            propagatedRunStages[stageIndex]!,
          );
          incomingCount = incomingPlayersForStage.length;
        } else {
          incomingCount = adapted.isGroupStage
              ? (adapted.qualifiedParticipantCount ?? incomingCount)
              : adapted.knockoutParticipantCount ?? incomingCount;
          incomingPlayersForStage = const <TournamentPlayer>[];
        }
      }
    }

    final previousStages = <int, TournamentStage>{};
    final previousRunStages = <int, TournamentRunStage>{};
    for (final entry in propagatedStages.entries) {
      previousStages[entry.key] = widget.tournament.stages[entry.key];
    }
    for (final entry in propagatedRunStages.entries) {
      previousRunStages[entry.key] = widget.tournament.runStages[entry.key];
    }
    final previousCompletedStageIndexes = Set<int>.from(_completedStageIndexes);
    if (cascadeResetIndexes.isNotEmpty) {
      final confirmed = await _confirmRunningRulesCascadeReset(
        cascadeResetIndexes,
        propagatedRunStages,
      );
      if (!mounted || confirmed != true) return;
      try {
        await _tournamentStorage.snapshotTournament(
          widget.tournament,
          reason: TournamentTrashReason.reset,
          note:
              'Kaskaden-Reset durch Regeländerung in Phase „${previousStage.name}“',
        );
      } catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Sicherung vor dem Reset fehlgeschlagen: $error'),
          ),
        );
        return;
      }
    }
    var activityAdded = false;
    setState(() {
      _savingRunningRulesSettings = true;
      widget.tournament.stages[index] = updatedStage;
      widget.tournament.runStages[index] = updatedRunStage;
      for (final entry in propagatedStages.entries) {
        widget.tournament.stages[entry.key] = entry.value;
      }
      for (final entry in propagatedRunStages.entries) {
        widget.tournament.runStages[entry.key] = entry.value;
      }
      _completedStageIndexes.removeWhere(
        (stageIndex) => cascadeResetIndexes.contains(stageIndex),
      );
      widget.tournament.addActivity(
        'running_rules_changed',
        cascadeResetIndexes.isEmpty
            ? 'Regeln in Phase „${previousStage.name}“ geändert'
            : 'Regeln in Phase „${previousStage.name}“ geändert; Folgephasen zurückgesetzt',
      );
      activityAdded = true;
    });
    try {
      await _runController
          .saveProgress(
            tournament: widget.tournament,
            activeStageIndex: _activeStageIndex,
            completedStageIndexes: _completedStageIndexes,
          )
          .timeout(const Duration(seconds: 60));
      if (!mounted) return;
      setState(() {
        _savingRunningRulesSettings = false;
        _runningRulesDraft?.dispose();
        _runningRulesDraft = null;
        _runningRulesDraftStageIndex = null;
      });
      _ensureRunningRulesDraft();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Regeln übernommen. Die Phase wurde neu geplant.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _savingRunningRulesSettings = false;
        widget.tournament.stages[index] = previousStage;
        widget.tournament.runStages[index] = previousRunStage;
        for (final entry in previousStages.entries) {
          widget.tournament.stages[entry.key] = entry.value;
        }
        for (final entry in previousRunStages.entries) {
          widget.tournament.runStages[entry.key] = entry.value;
        }
        _completedStageIndexes
          ..clear()
          ..addAll(previousCompletedStageIndexes);
        if (activityAdded && widget.tournament.activityLog.isNotEmpty) {
          widget.tournament.activityLog.removeLast();
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Regeln konnten nicht gespeichert werden: $error'),
        ),
      );
    } finally {
      if (mounted && _savingRunningRulesSettings) {
        setState(() => _savingRunningRulesSettings = false);
      }
    }
  }

  Future<bool?> _confirmRunningRulesCascadeReset(
    List<int> stageIndexes,
    Map<int, TournamentRunStage> proposedRunStages,
  ) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Folgephasen neu aufsetzen?'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Die Regeländerung verändert die Weiterkommenden. '
                'Die folgenden Phasen werden aus den neuen Ergebnissen '
                'neu aufgebaut; ihre bisherigen Ergebnisse gehen verloren. '
                'Vorher wird eine wiederherstellbare Sicherung angelegt.',
              ),
              const SizedBox(height: 12),
              for (final stageIndex in stageIndexes) ...[
                Text(
                  widget.tournament.stages[stageIndex].name,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(
                  'Bisherige Ergebnisse: '
                  '${_matchesForStage(widget.tournament.runStages[stageIndex]).where((match) => match.hasResult || match.isAnnulled).length}',
                ),
                ..._matchesForStage(proposedRunStages[stageIndex]!)
                    .where((match) => match.hasPlayers)
                    .take(8)
                    .map(
                      (match) => Text(
                        '${match.homePlayer?.name ?? 'Freilos'} – '
                        '${match.awayPlayer?.name ?? 'Freilos'}',
                      ),
                    ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Folgephasen zurücksetzen'),
        ),
      ],
    ),
  );

  List<String> _tieBreakersForActiveStage() {
    if (_activeStageIndex >= widget.tournament.stages.length) {
      return const [];
    }
    final configured = _tieBreakerDraftStageIndex == _activeStageIndex
        ? _tieBreakerDraft
        : widget.tournament.stages[_activeStageIndex].groupTieBreakers;
    return configured
        .where(_availableTieBreakersForRun.contains)
        .toList(growable: false);
  }

  bool get _hasPendingTieBreakerChanges {
    if (_tieBreakerDraftStageIndex != _activeStageIndex ||
        _activeStageIndex >= widget.tournament.stages.length) {
      return false;
    }
    final saved = widget.tournament.stages[_activeStageIndex].groupTieBreakers;
    final draft = _tieBreakerDraft;
    return saved.length != draft.length ||
        List.generate(
          saved.length,
          (index) => index,
        ).any((index) => saved[index] != draft[index]);
  }

  Future<void> _moveGroupTieBreakerDraft(int index, int direction) async {
    if (_viewStageIndex != _activeStageIndex ||
        _activeStageIndex >= widget.tournament.stages.length ||
        _savingTieBreakerSettings ||
        _completedStageIndexes.contains(_activeStageIndex)) {
      return;
    }
    final stage = widget.tournament.stages[_activeStageIndex];
    if (!stage.isGroupStage) return;
    final target = index + direction;
    final current = _tieBreakersForActiveStage();
    if (index < 0 ||
        index >= current.length ||
        target < 0 ||
        target >= current.length) {
      return;
    }
    final tieBreakers = List<String>.from(current);
    final moved = tieBreakers.removeAt(index);
    tieBreakers.insert(target, moved);
    setState(() {
      _tieBreakerDraftStageIndex = _activeStageIndex;
      _tieBreakerDraft = List.unmodifiable(tieBreakers);
    });
  }

  Future<void> _addGroupTieBreakerDraft(String tieBreaker) async {
    if (_viewStageIndex != _activeStageIndex ||
        _activeStageIndex >= widget.tournament.stages.length ||
        _savingTieBreakerSettings ||
        _completedStageIndexes.contains(_activeStageIndex)) {
      return;
    }
    final stage = widget.tournament.stages[_activeStageIndex];
    if (!stage.isGroupStage ||
        _tieBreakersForActiveStage().contains(tieBreaker) ||
        !_availableTieBreakersForRun.contains(tieBreaker)) {
      return;
    }

    final current = _tieBreakersForActiveStage();
    setState(() {
      _tieBreakerDraftStageIndex = _activeStageIndex;
      _tieBreakerDraft = List.unmodifiable([...current, tieBreaker]);
    });
  }

  List<String> get _availableTieBreakersForRun {
    final hasElo =
        widget.tournament.countsForRanking &&
        widget.tournament.rankingIds.isNotEmpty &&
        widget.tournament.tieBreakEloRatings.isNotEmpty;
    return availableGroupTieBreakers
        .where((rule) => rule != 'elo' || hasElo)
        .toList(growable: false);
  }

  Future<void> _removeGroupTieBreakerDraft(String tieBreaker) async {
    if (_viewStageIndex != _activeStageIndex ||
        _activeStageIndex >= widget.tournament.stages.length ||
        _savingTieBreakerSettings ||
        _completedStageIndexes.contains(_activeStageIndex)) {
      return;
    }
    final stage = widget.tournament.stages[_activeStageIndex];
    if (!stage.isGroupStage ||
        !_tieBreakersForActiveStage().contains(tieBreaker)) {
      return;
    }
    final current = _tieBreakersForActiveStage();
    setState(() {
      _tieBreakerDraftStageIndex = _activeStageIndex;
      _tieBreakerDraft = List.unmodifiable(
        current.where((item) => item != tieBreaker),
      );
    });
  }

  Future<void> _applyGroupTieBreakerDraft() async {
    final stageIndex = _activeStageIndex;
    if (!_hasPendingTieBreakerChanges ||
        _savingTieBreakerSettings ||
        stageIndex >= widget.tournament.runStages.length ||
        _viewStageIndex != stageIndex ||
        _completedStageIndexes.contains(stageIndex)) {
      return;
    }
    final previousStage = widget.tournament.stages[stageIndex];
    final previousRunStage = widget.tournament.runStages[stageIndex];
    if (previousRunStage is! GroupTournamentRunStage) return;
    final tieBreakers = List<String>.unmodifiable(_tieBreakerDraft);
    final updatedStage = previousStage.copyWith(groupTieBreakers: tieBreakers);
    final updatedRunStage = GroupTournamentRunStage(
      name: previousRunStage.name,
      groupPlayType: previousRunStage.groupPlayType,
      groups: previousRunStage.groups,
      qualificationPlan: _qualificationPlanForStage(updatedStage),
      tieBreakers: tieBreakers,
      allowTieBreakDeciders: previousRunStage.allowTieBreakDeciders,
      tieDeciderMode: previousRunStage.tieDeciderMode,
      tieBreakGameFormat: previousRunStage.tieBreakGameFormat,
    );
    setState(() {
      _savingTieBreakerSettings = true;
      widget.tournament.stages[stageIndex] = updatedStage;
      widget.tournament.runStages[stageIndex] = updatedRunStage;
      widget.tournament.addActivity(
        'tiebreakers_changed',
        'Tie-Breaker-Einstellungen in Phase „${previousStage.name}“ geändert',
      );
    });
    try {
      await _runController
          .saveProgress(
            tournament: widget.tournament,
            activeStageIndex: _activeStageIndex,
            completedStageIndexes: _completedStageIndexes,
          )
          .timeout(const Duration(seconds: 60));
      if (!mounted) return;
      setState(() => _savingTieBreakerSettings = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Tie-Breaker übernommen. Tabelle und Prognose wurden aktualisiert.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _savingTieBreakerSettings = false;
        widget.tournament.stages[stageIndex] = previousStage;
        widget.tournament.runStages[stageIndex] = previousRunStage;
        widget.tournament.activityLog.removeLast();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Tie-Breaker konnten nicht gespeichert werden: $error'),
        ),
      );
    }
  }

  Future<void> _saveKratzerHandicapSettings({
    required KnockoutTournamentRunStage runStage,
    required bool enabled,
    required List<String> handicaps,
    required Map<int, String> assignments,
    bool? bonusLifeFor180,
    bool? bonusLifeForHighFinish,
    int? playersPerBoard,
    bool useAutomaticPlayersPerBoard = false,
    bool? preferSameScratchCount,
    bool? playUntilElimination,
    bool? avoidRepeatedEncounters,
    KratzerLifeDisplayStyle? lifeDisplayStyle,
    KratzerTieBehavior? tieBehavior,
    String? activityMessage,
  }) async {
    final stageIndex = _activeStageIndex;
    final currentRunStage = stageIndex < widget.tournament.runStages.length
        ? widget.tournament.runStages[stageIndex]
        : null;
    if (_savingKratzerHandicapSettings ||
        currentRunStage is! KnockoutTournamentRunStage ||
        !currentRunStage.isKratzer) {
      return;
    }

    final previousRunStage = currentRunStage;
    final previousStage = stageIndex < widget.tournament.stages.length
        ? widget.tournament.stages[stageIndex]
        : null;
    final updatedHandicaps = List<String>.unmodifiable(
      handicaps
          .map((handicap) => handicap.trim())
          .where((handicap) => handicap.isNotEmpty),
    );
    final updatedAssignments = Map<int, String>.unmodifiable({
      for (final entry in assignments.entries)
        if (entry.key >= 0 &&
            entry.value.trim().isNotEmpty &&
            updatedHandicaps.contains(entry.value.trim()))
          entry.key: entry.value.trim(),
    });
    final updatedRunStage = KnockoutTournamentRunStage(
      name: currentRunStage.name,
      rounds: currentRunStage.rounds,
      placementMatches: currentRunStage.placementMatches,
      administrativeMatches: currentRunStage.administrativeMatches,
      eliminationLossLimit: currentRunStage.eliminationLossLimit,
      finalEndsTournament: currentRunStage.finalEndsTournament,
      isKratzer: currentRunStage.isKratzer,
      kratzerPlayersPerBoard: useAutomaticPlayersPerBoard
          ? null
          : playersPerBoard ?? currentRunStage.kratzerPlayersPerBoard,
      kratzerPreferSameScratchCount:
          preferSameScratchCount ??
          currentRunStage.kratzerPreferSameScratchCount,
      kratzerPlayUntilElimination:
          playUntilElimination ?? currentRunStage.kratzerPlayUntilElimination,
      kratzerAvoidRepeatedEncounters:
          avoidRepeatedEncounters ??
          currentRunStage.kratzerAvoidRepeatedEncounters,
      kratzerLifeDisplayStyle:
          lifeDisplayStyle ?? currentRunStage.kratzerLifeDisplayStyle,
      kratzerTieBehavior: tieBehavior ?? currentRunStage.kratzerTieBehavior,
      kratzerBonusLifeFor180:
          bonusLifeFor180 ?? currentRunStage.kratzerBonusLifeFor180,
      kratzerBonusLifeForHighFinish:
          bonusLifeForHighFinish ??
          currentRunStage.kratzerBonusLifeForHighFinish,
      kratzerHandicapsEnabled: enabled,
      kratzerHandicaps: updatedHandicaps,
      kratzerHandicapAssignments: updatedAssignments,
      participants: currentRunStage.participants,
    );
    final updatedStage = previousStage?.copyWith(
      kratzerPlayersPerBoard: updatedRunStage.kratzerPlayersPerBoard,
      resetKratzerPlayersPerBoard: useAutomaticPlayersPerBoard,
      kratzerPreferSameScratchCount:
          updatedRunStage.kratzerPreferSameScratchCount,
      kratzerPlayUntilElimination: updatedRunStage.kratzerPlayUntilElimination,
      kratzerAvoidRepeatedEncounters:
          updatedRunStage.kratzerAvoidRepeatedEncounters,
      kratzerLifeDisplayStyle: updatedRunStage.kratzerLifeDisplayStyle,
      kratzerTieBehavior: updatedRunStage.kratzerTieBehavior,
      kratzerBonusLifeFor180: updatedRunStage.kratzerBonusLifeFor180,
      kratzerBonusLifeForHighFinish:
          updatedRunStage.kratzerBonusLifeForHighFinish,
      kratzerHandicapsEnabled: enabled,
      kratzerHandicaps: updatedHandicaps,
      kratzerHandicapAssignments: updatedAssignments,
    );
    setState(() {
      _savingKratzerHandicapSettings = true;
      widget.tournament.runStages[stageIndex] = updatedRunStage;
      if (updatedStage != null) {
        widget.tournament.stages[stageIndex] = updatedStage;
      }
      widget.tournament.addActivity(
        'kratzer_settings_changed',
        activityMessage ??
            'Kratzer-Einstellungen in Phase „${currentRunStage.name}“ geändert',
      );
    });
    try {
      await _runController
          .saveProgress(
            tournament: widget.tournament,
            activeStageIndex: _activeStageIndex,
            completedStageIndexes: _completedStageIndexes,
          )
          .timeout(const Duration(seconds: 60));
      if (!mounted) return;
      setState(() => _savingKratzerHandicapSettings = false);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _savingKratzerHandicapSettings = false;
        widget.tournament.runStages[stageIndex] = previousRunStage;
        if (previousStage != null) {
          widget.tournament.stages[stageIndex] = previousStage;
        }
        widget.tournament.activityLog.removeLast();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Handicaps konnten nicht gespeichert werden: $error'),
        ),
      );
    }
  }

  Future<void> _addKratzerHandicap(KnockoutTournamentRunStage stage) async {
    var enteredLabel = '';
    final label = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Handicap hinzufügen'),
        content: TextField(
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Bezeichnung'),
          onChanged: (value) => enteredLabel = value,
          onSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, enteredLabel.trim()),
            child: const Text('Hinzufügen'),
          ),
        ],
      ),
    );
    if (label == null || label.isEmpty || !mounted) return;
    if (stage.kratzerHandicaps.any(
      (handicap) => handicap.toLowerCase() == label.toLowerCase(),
    )) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Dieses Handicap gibt es bereits.')),
      );
      return;
    }
    await _saveKratzerHandicapSettings(
      runStage: stage,
      enabled: stage.kratzerHandicapsEnabled,
      handicaps: [...stage.kratzerHandicaps, label],
      assignments: stage.kratzerHandicapAssignments,
    );
  }

  Future<void> _assignRandomKratzerHandicaps(
    KnockoutTournamentRunStage stage,
  ) async {
    if (!stage.kratzerHandicapsEnabled || stage.kratzerHandicaps.isEmpty) {
      return;
    }
    final random = Random();
    final assignments = <int, String>{
      for (var index = 0; index < stage.participants.length; index++)
        index: stage
            .kratzerHandicaps[random.nextInt(stage.kratzerHandicaps.length)],
    };
    await _saveKratzerHandicapSettings(
      runStage: stage,
      enabled: true,
      handicaps: stage.kratzerHandicaps,
      assignments: assignments,
      activityMessage: 'Allen Teilnehmern neue zufällige Handicaps zugewiesen',
    );
  }

  Future<void> _assignRandomKratzerHandicapToPlayer(
    KnockoutTournamentRunStage stage,
    int playerIndex,
    String participantName,
  ) async {
    if (!stage.kratzerHandicapsEnabled || stage.kratzerHandicaps.isEmpty) {
      return;
    }
    final previous = stage.kratzerHandicapAssignments[playerIndex];
    final candidates = stage.kratzerHandicaps.length > 1
        ? stage.kratzerHandicaps.where((item) => item != previous).toList()
        : stage.kratzerHandicaps;
    final assignments = Map<int, String>.from(stage.kratzerHandicapAssignments)
      ..[playerIndex] = candidates[Random().nextInt(candidates.length)];
    await _saveKratzerHandicapSettings(
      runStage: stage,
      enabled: true,
      handicaps: stage.kratzerHandicaps,
      assignments: assignments,
      activityMessage: 'Handicap für $participantName neu ausgelost',
    );
  }

  Future<void> _saveBestPerformancesOnly(
    GroupMatch match,
    List<BestPerformance> performances,
  ) async {
    final previousPerformanceKeys = {
      for (final performance in match.bestPerformances)
        _bestPerformanceActivityKey(performance.toJson()),
    };
    match.bestPerformances = [...performances];
    for (final performance in performances) {
      if (previousPerformanceKeys.contains(
        _bestPerformanceActivityKey(performance.toJson()),
      )) {
        continue;
      }
      widget.tournament.addActivity(
        'best_performance_added',
        '${performance.label} für ${performance.playerName} wurde nachgetragen',
      );
    }
    await _saveTournamentProgress(achievementMatch: match);
    if (mounted) setState(() {});
  }

  Future<void> _captureBestPerformance({
    required bool preferRunningMatches,
  }) async {
    final matches = TournamentTiming.matches(widget.tournament)
        .where((match) => match.homePlayer != null && match.awayPlayer != null)
        .toList();
    if (matches.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Keine passenden Begegnungen vorhanden.')),
      );
      return;
    }

    final runningMatches = matches
        .where((match) => !match.hasResult && match.startedAt != null)
        .toList();
    final choices = preferRunningMatches && runningMatches.isNotEmpty
        ? runningMatches
        : matches;
    final match = preferRunningMatches && runningMatches.length == 1
        ? runningMatches.single
        : await _chooseMatchForBestPerformance(choices);
    if (match == null || !mounted) return;

    await _editMatchBestPerformances(match);
  }

  Future<GroupMatch?> _chooseMatchForBestPerformance(
    List<GroupMatch> matches,
  ) => showDialog<GroupMatch>(
    context: context,
    builder: (context) {
      final media = MediaQuery.sizeOf(context);
      return AlertDialog(
        title: const Text('Begegnung für Bestleistung wählen'),
        content: SizedBox(
          width: (media.width * 0.88).clamp(280.0, 560.0),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: media.height * 0.65),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: matches.length,
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final match = matches[index];
                final stageIndex = _stageIndexForMatch(match);
                final stageName =
                    stageIndex >= 0 &&
                        stageIndex < widget.tournament.runStages.length
                    ? widget.tournament.runStages[stageIndex].name
                    : 'Turnierphase';
                final status = match.hasResult
                    ? 'Bereits gespielt · ${match.scoreLabel}'
                    : match.startedAt != null
                    ? 'Läuft${match.boardNumber == null ? '' : ' · ${widget.tournament.boardDisplayName(match.boardNumber!)}'}'
                    : 'Offen';
                return ListTile(
                  title: Text(
                    '${match.homePlayer!.name} – ${match.awayPlayer!.name}',
                  ),
                  subtitle: Text('$stageName · $status'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).pop(match),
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
      );
    },
  );

  Future<void> _editMatchBestPerformances(GroupMatch match) async {
    var performances = [...match.bestPerformances];
    final editorKey = GlobalKey<BestPerformanceEditorState>();
    final result = await showDialog<List<BestPerformance>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Bestleistungen erfassen'),
          content: SizedBox(
            width: (MediaQuery.sizeOf(context).width * 0.88).clamp(
              280.0,
              560.0,
            ),
            child: SingleChildScrollView(
              child: BestPerformanceEditor(
                key: editorKey,
                match: match,
                initial: performances,
                onChanged: (value) {
                  performances = value;
                  setDialogState(() {});
                },
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () {
                if (editorKey.currentState?.commitPending() ?? true) {
                  Navigator.of(context).pop(performances);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Bitte prüfe den Wert der Bestleistung.'),
                    ),
                  );
                }
              },
              child: const Text('Speichern'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    await _saveBestPerformancesOnly(match, result);
  }

  Future<void> _editResult(
    GroupMatch match, {
    VoidCallback? onLocalUpdate,
    VoidCallback? onSaved,
  }) async {
    if (_simulation != null) return;
    if (match.manualScratchAdjustment != 0) return;
    final correctingExistingResult = match.hasResult;
    final previousScore = correctingExistingResult ? match.scoreLabel : null;
    final matchDescription = match.isKratzer
        ? match.participantLabel
        : '${match.homePlayer?.name ?? 'Heim'} vs '
              '${match.awayPlayer?.name ?? 'Gast'}';
    final previousPerformanceKeys = {
      for (final performance in match.bestPerformances)
        _bestPerformanceActivityKey(performance.toJson()),
    };
    final acknowledgementNeeded =
        !correctingExistingResult && _needsUnassignedGroupsAcknowledgement();
    if (!correctingExistingResult &&
        !await _confirmUnassignedGroupsBeforeFirstMatch()) {
      return;
    }
    if (!mounted) return;
    if (match.withdrawalSignature != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Dieses Ergebnis wurde durch die Ausstiegsregel festgelegt.',
          ),
        ),
      );
      return;
    }
    final activeRunStage = widget.tournament.runStages[_activeStageIndex];
    final result = await showDialog<MatchResult>(
      context: context,
      builder: (context) => match.isKratzer
          ? KratzerResultDialog(
              match: match,
              currentLives: {
                for (final player in match.scratchEligiblePlayers)
                  player: activeRunStage is KnockoutTournamentRunStage
                      ? activeRunStage.livesRemainingFor(player)
                      : 0,
              },
              maximumLives: activeRunStage is KnockoutTournamentRunStage
                  ? activeRunStage.eliminationLossLimit
                  : 1,
              displayStyle: activeRunStage is KnockoutTournamentRunStage
                  ? activeRunStage.kratzerLifeDisplayStyle
                  : KratzerLifeDisplayStyle.minimalist,
              tieBehavior: activeRunStage is KnockoutTournamentRunStage
                  ? activeRunStage.kratzerTieBehavior
                  : KratzerTieBehavior.allPlayersWithHighestScore,
            )
          : ResultDialog(
              match: match,
              format:
                  match.isDecider && activeRunStage is GroupTournamentRunStage
                  ? activeRunStage.tieBreakGameFormat
                  : widget.tournament.stages[_activeStageIndex].gameFormat,
              allowAdministration: true,
              requiresWinner: MatchResultPolicy.requiresWinner(
                match: match,
                stage: activeRunStage,
              ),
            ),
    );

    if (result == null) {
      if (acknowledgementNeeded && mounted) {
        await _saveTournamentProgress(propagateError: true);
      }
      return;
    }
    if (!mounted) return;
    if (!match.isKratzer && !result.isAnnulled) {
      final homeLegs = result.homeLegs;
      final awayLegs = result.awayLegs;
      if (homeLegs == null || awayLegs == null) return;
      final resultError = MatchResultPolicy.validateResult(
        format: match.isDecider && activeRunStage is GroupTournamentRunStage
            ? activeRunStage.tieBreakGameFormat
            : widget.tournament.stages[_activeStageIndex].gameFormat,
        homeLegs: homeLegs,
        awayLegs: awayLegs,
        homeSets: result.homeSets,
        awaySets: result.awaySets,
        winnerRequired: MatchResultPolicy.requiresWinner(
          match: match,
          stage: activeRunStage,
        ),
      );
      if (resultError != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(resultError)));
        return;
      }
    }
    final lifeReturns = result.kratzerLifeChanges
        .where((change) => change.amount < 0)
        .toList();
    if (match.isKratzer && lifeReturns.isNotEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Leben zurückgeben?'),
          content: Text(
            'Sind Sie sicher, dass das korrekt ist?\n\n${lifeReturns.map((change) => '${change.player.name} erhält ${change.amount.abs()} ${change.amount.abs() == 1 ? 'Leben' : 'Leben'}.').join('\n')}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Bestätigen'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    final currentStage = widget.tournament.runStages[_activeStageIndex];
    if (currentStage is GroupTournamentRunStage &&
        currentStage.groups.any(
          (group) =>
              group.playType == 'swiss' &&
              group.matches.contains(match) &&
              group.matches.any(
                (later) =>
                    later.round > match.round &&
                    (later.hasResult || later.startedAt != null),
              ),
        )) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Spätere Swiss-Runden zurücksetzen?'),
          content: const Text(
            'Die Paarungen späterer Runden hängen von diesem Ergebnis ab. Ihre Ergebnisse und laufenden Begegnungen werden zurückgesetzt und die nächste Runde neu gepaart.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Zurücksetzen'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    _KoCorrectionPolicy? koCorrectionPolicy;
    final previousKoWinner = match.winner;
    final previousKoLoser = match.loser;
    if (correctingExistingResult &&
        currentStage is KnockoutTournamentRunStage &&
        !currentStage.isKratzer) {
      final nextKoWinner = _predictKnockoutWinner(match, result);
      if (previousKoWinner != nextKoWinner &&
          _hasDownstreamKnockoutActivity(
            currentStage,
            match,
            previousKoWinner,
            previousKoLoser,
          )) {
        koCorrectionPolicy = await showDialog<_KoCorrectionPolicy>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('KO-Folgepartien anpassen?'),
            content: const Text(
              'Durch das geänderte Ergebnis rückt ein anderer Teilnehmer '
              'weiter, obwohl bereits Folgepartien gestartet oder beendet '
              'wurden.\n\n'
              '• Ergebnisse übertragen: Der neue Teilnehmer übernimmt die '
              'bestehenden Folgepartien und deren Ergebnisse.\n'
              '• KO-Strang zurücksetzen: Betroffene Folgepartien werden neu '
              'ausgespielt; der vorherige Stand wird im Papierkorb gesichert.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Abbrechen'),
              ),
              OutlinedButton(
                onPressed: () =>
                    Navigator.pop(context, _KoCorrectionPolicy.reset),
                child: const Text('KO-Strang zurücksetzen'),
              ),
              FilledButton(
                onPressed: () =>
                    Navigator.pop(context, _KoCorrectionPolicy.transfer),
                child: const Text('Ergebnisse übertragen'),
              ),
            ],
          ),
        );
        if (koCorrectionPolicy == null || !mounted) return;
        if (koCorrectionPolicy == _KoCorrectionPolicy.reset) {
          final snapshot = CreatedTournament.fromJson(
            widget.tournament.toJson(),
          );
          try {
            await _tournamentStorage.snapshotTournament(
              snapshot,
              reason: TournamentTrashReason.reset,
              note: 'Vor KO-Korrektur: $matchDescription',
            );
          } catch (_) {
            // Checkpoint rollback below still guards local state.
          }
        }
      }
    }

    final checkpoint = ResultEntryPerformanceTrace.measureSync(
      'runtime_checkpoint',
      () => TournamentRuntimeCheckpoint.capture(widget.tournament),
    );
    ResultEntryPerformanceTrace.trackNextFrame('first_frame_after_result');
    ResultEntryPerformanceTrace.measureSync('apply_result_and_advance', () {
      setState(() {
        match.finishedAt =
            result.isAnnulled ||
                result.outcome == MatchOutcome.abandoned ||
                (match.isKratzer
                    ? result.kratzerLifeChanges.isEmpty &&
                          result.scratchedPlayer == null
                    : result.homeLegs == null &&
                          result.outcome != MatchOutcome.walkover &&
                          result.outcome != MatchOutcome.forfeit &&
                          result.outcome != MatchOutcome.disqualified &&
                          result.outcome != MatchOutcome.sharedDecider &&
                          result.outcome != MatchOutcome.voided)
            ? null
            : match.finishedAt ?? DateTime.now();
        final stage = widget.tournament.runStages[_activeStageIndex];
        if (stage is GroupTournamentRunStage) {
          for (final group in stage.groups) {
            if (group.matches.contains(match)) {
              if (!match.isDecider &&
                  (group.tieManualOrder.isNotEmpty ||
                      group.matches.any(
                        (entry) =>
                            entry.isDecider &&
                            (entry.label?.startsWith('Allgemeines Stechen ·') ??
                                false),
                      ))) {
                group
                  ..tieManualOrder = []
                  ..tieResolutionMode = null
                  ..tieResolutionSeed = 0
                  ..matches.removeWhere(
                    (entry) =>
                        entry.isDecider &&
                        (entry.label?.startsWith('Allgemeines Stechen ·') ??
                            false),
                  );
                _standingsCache.remove(group);
              }
            }
            if (group.playType == 'swiss' && group.matches.contains(match)) {
              SwissEngine.invalidateAfter(group, match.round);
            }
          }
        }
        final winnerRequired = MatchResultPolicy.requiresWinner(
          match: match,
          stage: stage,
        );
        match.isAnnulled = result.isAnnulled && !winnerRequired;
        match.matchOutcome = result.isAnnulled
            ? winnerRequired
                  ? MatchOutcome.abandoned
                  : MatchOutcome.voided
            : result.outcome == MatchOutcome.regular &&
                  !match.isKratzer &&
                  result.homeLegs != null &&
                  (result.homeSets ?? result.homeLegs) ==
                      (result.awaySets ?? result.awayLegs)
            ? MatchOutcome.draw
            : result.outcome;
        match.outcomeWinnerParticipantId = result.outcomeWinnerParticipantId;
        match.outcomeReason = result.outcomeReason;
        match.bestPerformances = result.bestPerformances;
        if (match.isKratzer) {
          match.kratzerLifeChanges = result.isAnnulled
              ? []
              : result.kratzerLifeChanges;
          match.scratchedPlayer = result.isAnnulled
              ? null
              : result.kratzerLifeChanges
                        .where((change) => change.amount > 0)
                        .firstOrNull
                        ?.player ??
                    result.scratchedPlayer;
          match.kratzerBonusLives = result.isAnnulled
              ? []
              : result.kratzerBonusLives;
          match.homeLegs = null;
          match.awayLegs = null;
          match.homeSets = null;
          match.awaySets = null;
        } else if (result.isAnnulled ||
            result.outcome != MatchOutcome.regular &&
                result.outcome != MatchOutcome.draw) {
          match.homeLegs = null;
          match.homeSets = null;
          match.awaySets = null;
          match.awayLegs = null;
        } else {
          match.homeSets = result.homeSets;
          match.awaySets = result.awaySets;
          match.homeLegs = result.homeLegs;
          match.awayLegs = result.awayLegs;
        }
        if (stage is GroupTournamentRunStage) {
          final group = stage.groups
              .where((entry) => entry.matches.contains(match))
              .firstOrNull;
          if (group != null &&
              match.isDecider &&
              (match.label?.startsWith('Allgemeines Stechen ·') ?? false)) {
            _updateGeneralTieDeciderOrder(stage, group, match);
          }
        }
        if (stage is KnockoutTournamentRunStage && stage.isKratzer) {
          final roundIndex = stage.rounds.indexWhere(
            (round) => round.contains(match),
          );
          if (roundIndex >= 0 && roundIndex < stage.rounds.length - 1) {
            stage.rounds.removeRange(roundIndex + 1, stage.rounds.length);
          }
          _advanceKratzerRound(stage);
        }
        if (correctingExistingResult) {
          if (koCorrectionPolicy == _KoCorrectionPolicy.transfer &&
              currentStage is KnockoutTournamentRunStage) {
            final nextKoWinner = match.winner;
            final nextKoLoser = match.loser;
            _transferKnockoutDownstreamPlayer(
              currentStage,
              match,
              previousPlayer: previousKoWinner,
              nextPlayer: nextKoWinner,
            );
            _transferKnockoutDownstreamPlayer(
              currentStage,
              match,
              previousPlayer: previousKoLoser,
              nextPlayer: nextKoLoser,
            );
          }
          _invalidateDownstreamRunStages(_activeStageIndex);
        }
        _advanceKnockoutWinners(startStageIndex: _activeStageIndex);
        if (correctingExistingResult &&
            !match.isDecider &&
            stage is GroupTournamentRunStage) {
          _invalidateStaleQualificationDecisions(_activeStageIndex, stage);
        }
        _ensureGroupDeciders(startStageIndex: _activeStageIndex);
        const OrderOfPlayController().resultRecorded(match);
        _initializeGlobalWaitlist();
        final stageName = widget.tournament.runStages[_activeStageIndex].name;
        final description = match.isKratzer
            ? 'Kratzer/Leben: ${match.scoreLabel}'
                  '${result.kratzerBonusLives.isEmpty ? '' : ' · ${result.kratzerBonusLives.length} Bonusleben'}'
            : '${match.homePlayer?.name ?? 'Heim'} ${result.homeLegs ?? 0}:${result.awayLegs ?? 0} ${match.awayPlayer?.name ?? 'Gast'}';
        final hasNewResult = match.isKratzer
            ? result.kratzerLifeChanges.isNotEmpty ||
                  result.scratchedPlayer != null
            : match.hasResult;
        if (result.isAnnulled ||
            result.outcome == MatchOutcome.voided ||
            (correctingExistingResult && !hasNewResult)) {
          widget.tournament.addActivity(
            'result_annulled',
            '$matchDescription wurde annulliert',
          );
        } else if (correctingExistingResult &&
            previousScore != match.scoreLabel) {
          widget.tournament.addActivity(
            'result_adjusted',
            '$matchDescription - Ergebnis angepasst ${match.scoreLabel} '
                '(vorher $previousScore)',
          );
        } else if (!correctingExistingResult && hasNewResult) {
          widget.tournament.addActivity(
            'result_entered',
            'Ergebnis eingetragen · $stageName'
                '${match.boardNumber == null ? '' : ' · ${widget.tournament.boardDisplayName(match.boardNumber!)}'}'
                ' · $description',
          );
        }
        for (final performance in match.bestPerformances) {
          if (previousPerformanceKeys.contains(
            _bestPerformanceActivityKey(performance.toJson()),
          )) {
            continue;
          }
          widget.tournament.addActivity(
            'best_performance_added',
            '${performance.label} für ${performance.playerName} wurde nachgetragen',
          );
        }
      });
    });
    ResultEntryPerformanceTrace.measureSync(
      'local_view_update_callback',
      () => onLocalUpdate?.call(),
    );
    try {
      await ResultEntryPerformanceTrace.measureAsync(
        'save_progress',
        () => _saveTournamentProgress(
          propagateError: true,
          achievementMatch: match,
          forceHistoricalAchievementRefresh: correctingExistingResult,
        ),
      );
    } catch (_) {
      checkpoint.restoreInto(widget.tournament);
      _completedStageIndexes
        ..clear()
        ..addAll(widget.tournament.completedStageIndexes);
      _standingsCache.clear();
      if (mounted) setState(() {});
      return;
    }
    onSaved?.call();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Ergebnis gespeichert · Partie ist gespielt.'),
          duration: const Duration(seconds: 2),
          backgroundColor: Theme.of(context).colorScheme.primary,
        ),
      );
    }
  }

  Future<void> _resolveGeneralTie(
    TournamentGroup group,
    List<TournamentPlayer> participants,
  ) async {
    if (_simulation != null ||
        _activeStageIndex < 0 ||
        _activeStageIndex >= widget.tournament.runStages.length ||
        widget.tournament.runStages[_activeStageIndex]
            is! GroupTournamentRunStage) {
      return;
    }
    final stage =
        widget.tournament.runStages[_activeStageIndex]
            as GroupTournamentRunStage;
    final config = widget.tournament.stages[_activeStageIndex];
    if (group.matches.any((match) => match.hasPlayers && !match.isResolved)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Gleichstände können erst nach allen Gruppenspielen entschieden werden.',
          ),
        ),
      );
      return;
    }

    final ids = participants.map((player) => player.tournamentIdentity).toSet();
    if (ids.length < 2) return;
    final engine = const GeneralTieResolutionEngine();
    if (config.generalTieResolutionMode == 'manual') {
      final orderedIds = await _chooseGeneralTieOrder(participants);
      if (orderedIds == null || !mounted) return;
      _storeGeneralTieOrder(group, participants, orderedIds, mode: 'manual');
      widget.tournament.addActivity(
        'general_tie_resolved',
        'Gleichstand in ${stage.name}, ${group.name} manuell entschieden.',
      );
    } else if (config.generalTieResolutionMode == 'direct_decider') {
      final standings = _standingsFor(group, stage.tieBreakers);
      final tiePlace =
          standings.indexWhere(
            (standing) => ids.contains(standing.player.tournamentIdentity),
          ) +
          1;
      if (tiePlace < 1) return;
      final label = 'Allgemeines Stechen · Platz $tiePlace';
      final existing = group.matches.where((match) => match.label == label);
      if (existing.isEmpty) {
        final orderedPlayers = List<TournamentPlayer>.of(
          participants,
        )..sort((a, b) => a.tournamentIdentity.compareTo(b.tournamentIdentity));
        final round = _nextDeciderRound(group);
        for (var first = 0; first < orderedPlayers.length; first++) {
          for (
            var second = first + 1;
            second < orderedPlayers.length;
            second++
          ) {
            group.matches.add(
              GroupMatch(
                homePlayer: orderedPlayers[first],
                awayPlayer: orderedPlayers[second],
                round: round,
                label: label,
                isDecider: true,
              ),
            );
          }
        }
        widget.tournament.addActivity(
          'tie_break_scheduled',
          'Stechen um die Platzierung in ${stage.name}, ${group.name} angesetzt.',
        );
        _queueTieBreakNotice(
          '${participants.map((player) => player.name).join(', ')} · ${group.name}',
        );
      }
      group.tieResolutionMode = 'direct_decider';
    } else {
      final seed = Random.secure().nextInt(0x7fffffff) + 1;
      final orderedIds = engine
          .randomOrder(
            candidates: participants,
            seed: seed,
            identity: (player) => player.tournamentIdentity,
          )
          .map((player) => player.tournamentIdentity)
          .toList();
      group.tieResolutionSeed = seed;
      _storeGeneralTieOrder(group, participants, orderedIds, mode: 'random');
      widget.tournament.addActivity(
        'general_tie_resolved',
        'Gleichstand in ${stage.name}, ${group.name} mit gespeichertem Seed ausgelost.',
      );
    }
    _standingsCache.remove(group);
    if (mounted) setState(() {});
    await _saveTournamentProgress();
  }

  Future<void> _resolveCrossGroupTie(
    GroupTournamentRunStage stage,
    List<BestOfCandidate> candidates,
  ) async {
    if (_simulation != null || candidates.length < 2) return;
    final stageIndex = widget.tournament.runStages.indexOf(stage);
    if (stageIndex < 0 ||
        stageIndex >= widget.tournament.stages.length ||
        !identical(widget.tournament.runStages[stageIndex], stage)) {
      return;
    }
    final groups = candidates
        .map((candidate) => stage.groups[candidate.groupNumber - 1])
        .toSet();
    if (groups.any(
      (group) => group.matches.any(
        (match) =>
            match.label != 'Beste-N Decider' &&
            match.hasPlayers &&
            !match.isResolved,
      ),
    )) {
      return;
    }

    final participants = candidates
        .map((candidate) => candidate.standing.player)
        .toList();
    final ids = participants.map((player) => player.tournamentIdentity).toSet();
    if (ids.length < 2) return;

    final config = widget.tournament.stages[stageIndex];
    final engine = const GeneralTieResolutionEngine();
    final decidersComplete = _bestOfDeciderMatrixComplete(candidates, stage);
    if (config.generalTieResolutionMode == 'direct_decider' &&
        !decidersComplete) {
      for (var first = 0; first < candidates.length; first++) {
        for (var second = first + 1; second < candidates.length; second++) {
          _addBestOfDeciderIfMissing(
            stage,
            candidates[first],
            candidates[second],
          );
        }
      }
      if (mounted) setState(() {});
      await _saveTournamentProgress();
      return;
    }

    if (config.generalTieResolutionMode == 'manual' ||
        config.generalTieResolutionMode == 'direct_decider') {
      final orderedIds = await _chooseGeneralTieOrder(participants);
      if (orderedIds == null || !mounted) return;
      engine.storeCrossGroupOrder(
        decisionLog: widget.tournament.qualificationDecisionLog,
        stageIndex: widget.tournament.runStages.indexOf(stage),
        stage: stage,
        participants: participants,
        orderedIds: orderedIds,
        mode: config.generalTieResolutionMode,
      );
      widget.tournament.addActivity(
        'general_tie_resolved',
        'Gruppenübergreifender Gleichstand in ${stage.name} manuell entschieden.',
      );
    } else {
      final seed = Random.secure().nextInt(0x7fffffff) + 1;
      final orderedIds = engine
          .randomOrder(
            candidates: participants,
            seed: seed,
            identity: (player) => player.tournamentIdentity,
          )
          .map((player) => player.tournamentIdentity)
          .toList();
      engine.storeCrossGroupOrder(
        decisionLog: widget.tournament.qualificationDecisionLog,
        stageIndex: widget.tournament.runStages.indexOf(stage),
        stage: stage,
        participants: participants,
        orderedIds: orderedIds,
        mode: 'random',
        seed: seed,
      );
      widget.tournament.addActivity(
        'general_tie_resolved',
        'Gruppenübergreifender Gleichstand in ${stage.name} mit gespeichertem Seed ausgelost.',
      );
    }

    _standingsCache.clear();
    if (mounted) setState(() {});
    await _saveTournamentProgress();
  }

  bool _bestOfDeciderMatrixComplete(
    List<BestOfCandidate> candidates,
    GroupTournamentRunStage stage,
  ) {
    for (var first = 0; first < candidates.length; first++) {
      for (var second = first + 1; second < candidates.length; second++) {
        final a = candidates[first].standing.player;
        final b = candidates[second].standing.player;
        final deciders = stage.groups
            .expand((group) => group.matches)
            .where(
              (match) =>
                  match.isDecider &&
                  match.label == 'Beste-N Decider' &&
                  ((match.homePlayer == a && match.awayPlayer == b) ||
                      (match.homePlayer == b && match.awayPlayer == a)),
            );
        if (deciders.isEmpty || deciders.any((match) => !match.hasResult)) {
          return false;
        }
      }
    }
    return true;
  }

  Future<List<String>?> _chooseGeneralTieOrder(
    List<TournamentPlayer> participants,
  ) {
    final ordered = List<TournamentPlayer>.of(participants);
    return showDialog<List<String>>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Gleichstand manuell entscheiden'),
          content: SizedBox(
            width: min(560, MediaQuery.sizeOf(context).width - 32),
            height: min(480, MediaQuery.sizeOf(context).height * 0.6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Ordne die betroffenen Teilnehmer. Die Reihenfolge gilt nur für diesen Gleichstand.',
                ),
                const SizedBox(height: 12),
                Expanded(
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
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              key: const ValueKey('general-tie-manual-confirm'),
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

  void _storeGeneralTieOrder(
    TournamentGroup group,
    List<TournamentPlayer> participants,
    List<String> orderedIds, {
    required String mode,
  }) {
    final participantIds = participants
        .map((player) => player.tournamentIdentity)
        .toSet();
    group
      ..tieResolutionMode = mode
      ..tieManualOrder = [
        ...group.tieManualOrder.where((id) => !participantIds.contains(id)),
        ...orderedIds,
      ];
  }

  void _updateGeneralTieDeciderOrder(
    GroupTournamentRunStage stage,
    TournamentGroup group,
    GroupMatch changedMatch,
  ) {
    final label = changedMatch.label;
    if (label == null) return;
    final matches = group.matches
        .where((match) => match.label == label)
        .toList();
    final participantIds = matches
        .expand(
          (match) => match.players.isNotEmpty
              ? match.players
              : [
                  if (match.homePlayer != null) match.homePlayer!,
                  if (match.awayPlayer != null) match.awayPlayer!,
                ],
        )
        .map((player) => player.tournamentIdentity)
        .toSet();
    group.tieManualOrder = group.tieManualOrder
        .where((id) => !participantIds.contains(id))
        .toList();
    if (matches.every((match) => match.isResolved)) {
      final standings = const GroupStandingsEngine().calculate(
        group,
        stage.tieBreakers,
        tournament: widget.tournament,
      );
      final comparisonMatches = group.matches
          .where((match) => !match.isDecider || match.label == label)
          .toList();
      final tied =
          standings
              .where(
                (standing) =>
                    participantIds.contains(standing.player.tournamentIdentity),
              )
              .toList()
            ..sort((a, b) {
              final comparison = const GroupTieBreakerEngine().compare(
                a,
                b,
                stage.tieBreakers,
                matches: comparisonMatches,
                group: group,
                standings: standings,
                includeDeciders: true,
              );
              return comparison != 0
                  ? comparison
                  : a.player.tournamentIdentity.compareTo(
                      b.player.tournamentIdentity,
                    );
            });
      group.tieManualOrder = [
        ...group.tieManualOrder,
        ...tied.map((standing) => standing.player.tournamentIdentity),
      ];
      widget.tournament.addActivity(
        'general_tie_resolved',
        'Stechen in ${stage.name}, ${group.name} abgeschlossen.',
      );
    }
    group.tieResolutionMode = 'direct_decider';
    _standingsCache.remove(group);
  }

  bool _canEditKnockoutBracket(KnockoutTournamentRunStage stage) {
    return stage.rounds.isNotEmpty &&
        stage.rounds.first.isNotEmpty &&
        stage.matches.every(
          (match) =>
              !match.hasScore && !match.isAnnulled && match.startedAt == null,
        );
  }

  bool _hasRecordedTournamentResults() {
    final league = widget.tournament.leagueMatch;
    if (league != null && league.games.any((game) => game.complete)) {
      return true;
    }
    return widget.tournament.runStages.any(
      (stage) => _matchesForStage(stage).any((match) => match.hasResult),
    );
  }

  bool _canEditGroupPositions(GroupTournamentRunStage stage, int stageIndex) {
    return stageIndex == _activeStageIndex &&
        _simulation == null &&
        !_isApplyingStartDraw &&
        !_hasRecordedTournamentResults() &&
        GroupPositionEditor.canEdit(stage);
  }

  Future<void> _editGroupPositions(GroupTournamentRunStage stage) async {
    if (!_canEditGroupPositions(stage, _activeStageIndex) ||
        widget.tournament.runStages[_activeStageIndex] != stage) {
      return;
    }
    final result = await showDialog<GroupPositionsResult>(
      context: context,
      builder: (_) => GroupPositionsDialog(
        stage: stage,
        loadRatings: () => GroupPlayerRatingService().calculate(
          tournament: widget.tournament,
          stage: stage,
        ),
        loadCatalogProfiles: () => LocalAppDatabase().loadPlayerProfiles(),
        onGroupDrawProgress: (request) async {
          widget.tournament.secondScreenGroupDraw = request;
          widget.tournament.updatedAt = DateTime.now();
          await _saveTournamentProgress();
        },
      ),
    );
    if (!mounted ||
        result == null ||
        !_canEditGroupPositions(stage, _activeStageIndex) ||
        widget.tournament.runStages[_activeStageIndex] != stage ||
        _completedStageIndexes.contains(_activeStageIndex) &&
            _hasRecordedTournamentResults()) {
      return;
    }
    var changed = false;
    var clearsCompletion = false;
    setState(() {
      changed = GroupPositionEditor.reassign(
        stage,
        result.assignments,
        playerReplacements: result.playerReplacements,
      );
      widget.tournament.secondScreenGroupAssignment =
          SecondScreenGroupAssignmentRequest.create(
            modeLabel: TournamentInfoSummary.groupAssignmentModeLabel(
              result.mode.name,
            ),
            groups: [
              for (final group in stage.groups)
                SecondScreenAssignmentGroup(
                  name: group.name,
                  members: [for (final player in group.players) player.name],
                ),
            ],
          );
      widget.tournament.updatedAt = DateTime.now();
      if (_activeStageIndex < widget.tournament.stages.length) {
        widget.tournament.stages[_activeStageIndex] = widget
            .tournament
            .stages[_activeStageIndex]
            .copyWith(
              groupAssignmentMode: result.mode.name,
              groupDrawCompleted: true,
            );
      }
      final acknowledgementKey =
          'group_assignment_acknowledged:$_activeStageIndex';
      if (!widget.tournament.activityLog.any(
        (entry) => entry.type == acknowledgementKey,
      )) {
        widget.tournament.addActivity(
          acknowledgementKey,
          'Gruppenzuweisung für Phase ${_activeStageIndex + 1} bestätigt.',
        );
      }
      if (changed) {
        _replaceTournamentPlayerReferences(result.playerReplacements);
        widget.tournament.addActivity(
          'groups_changed',
          'Gruppen in Phase „${stage.name}“ verändert',
        );
        _completedStageIndexes.remove(_activeStageIndex);
        widget.tournament.completedStageIndexes.remove(_activeStageIndex);
        if (_activeStageIndex == widget.tournament.runStages.length - 1) {
          clearsCompletion = true;
          widget.tournament.finishedAt = null;
        }
        _advanceKnockoutWinners();
        _ensureGroupDeciders();
      }
      _persistGroupArrangementInDrawOrder(stage, confirmed: true);
    });
    await _saveTournamentProgress(
      allowUnfinishingCompleted: clearsCompletion,
      trashReason: clearsCompletion ? TournamentTrashReason.reopened : null,
    );
  }

  void _replaceTournamentPlayerReferences(
    Map<TournamentPlayer, TournamentPlayer> replacements,
  ) {
    if (replacements.isEmpty) return;
    TournamentPlayer? replace(TournamentPlayer? player) =>
        player == null ? null : replacements[player] ?? player;
    final tournament = widget.tournament;
    for (var index = 0; index < tournament.players.length; index++) {
      tournament.players[index] =
          replacements[tournament.players[index]] ?? tournament.players[index];
    }
    for (final stage in tournament.runStages) {
      if (stage is GroupTournamentRunStage) {
        for (final group in stage.groups) {
          for (var index = 0; index < group.players.length; index++) {
            group.players[index] =
                replacements[group.players[index]] ?? group.players[index];
          }
          for (final match in [
            ...group.matches,
            ...group.knockoutRounds.expand((round) => round),
            ...group.placementMatches,
          ]) {
            match.homePlayer = replace(match.homePlayer);
            match.awayPlayer = replace(match.awayPlayer);
            match.scratchedPlayer = replace(match.scratchedPlayer);
            match.players = match.players
                .map((player) => replacements[player] ?? player)
                .toList();
            match.scratchEligiblePlayers = match.scratchEligiblePlayers
                .map((player) => replacements[player] ?? player)
                .toList();
          }
        }
      } else if (stage is KnockoutTournamentRunStage) {
        for (var index = 0; index < stage.participants.length; index++) {
          stage.participants[index] =
              replacements[stage.participants[index]] ??
              stage.participants[index];
        }
        for (final match in stage.matches) {
          match.homePlayer = replace(match.homePlayer);
          match.awayPlayer = replace(match.awayPlayer);
          match.scratchedPlayer = replace(match.scratchedPlayer);
          match.players = match.players
              .map((player) => replacements[player] ?? player)
              .toList();
          match.scratchEligiblePlayers = match.scratchEligiblePlayers
              .map((player) => replacements[player] ?? player)
              .toList();
        }
      }
    }
  }

  void _persistGroupArrangementInDrawOrder(
    GroupTournamentRunStage runStage, {
    bool confirmed = false,
  }) {
    final stageIndex = _activeStageIndex;
    if (stageIndex >= widget.tournament.stages.length) return;
    final stage = widget.tournament.stages[stageIndex];
    final isStartDraw = stage.groupDrawOnStart && stage.groupDrawCompleted;
    final isManualAssignment = stage.groupAssignmentMode == 'manual';
    if (!stage.isGroupStage ||
        (!confirmed && !isStartDraw && !isManualAssignment)) {
      return;
    }
    void markConfirmedWithoutDrawOrder() {
      if (confirmed && !stage.groupDrawCompleted) {
        widget.tournament.stages[stageIndex] = stage.copyWith(
          groupDrawCompleted: true,
        );
      }
    }

    final incomingPlayers = _incomingPlayersForStage(stageIndex);
    if (stage.groupSizes.length != runStage.groups.length) {
      markConfirmedWithoutDrawOrder();
      return;
    }
    final slotOrder = <int?>[];
    for (
      var groupIndex = 0;
      groupIndex < runStage.groups.length;
      groupIndex++
    ) {
      final group = runStage.groups[groupIndex];
      final groupSize = stage.groupSizes[groupIndex];
      if (group.players.length > groupSize) {
        markConfirmedWithoutDrawOrder();
        return;
      }
      for (final player in group.players) {
        final playerIndex = incomingPlayers.indexOf(player);
        if (playerIndex < 0) {
          markConfirmedWithoutDrawOrder();
          return;
        }
        slotOrder.add(playerIndex + 1);
      }
      slotOrder.addAll(
        List<int?>.filled(groupSize - group.players.length, null),
      );
    }
    widget.tournament.stages[stageIndex] = stage.copyWith(
      groupSlotOrder: List.unmodifiable(slotOrder),
      groupDrawCompleted: true,
    );
  }

  void _restoreCompletedGroupDrawForActiveStage() {
    final stageIndex = _activeStageIndex;
    if (stageIndex >= widget.tournament.stages.length ||
        stageIndex >= widget.tournament.runStages.length) {
      return;
    }
    var stage = widget.tournament.stages[stageIndex];
    final runStage = widget.tournament.runStages[stageIndex];
    if (!stage.isGroupStage ||
        !stage.groupDrawOnStart ||
        stage.groupSlotOrder.isEmpty ||
        runStage is! GroupTournamentRunStage) {
      return;
    }
    if (!stage.groupDrawCompleted) {
      stage = stage.copyWith(groupDrawCompleted: true);
      widget.tournament.stages[stageIndex] = stage;
    }
    if (!GroupPositionEditor.canEdit(runStage)) return;

    final expected = _buildRunStageFromPlayers(
      stage,
      _incomingPlayersForStage(stageIndex),
    );
    if (expected is! GroupTournamentRunStage ||
        expected.groups.length != runStage.groups.length) {
      return;
    }
    final hasDifferentAssignments = List.generate(expected.groups.length, (
      groupIndex,
    ) {
      final expectedPlayers = expected.groups[groupIndex].players;
      final savedPlayers = runStage.groups[groupIndex].players;
      return expectedPlayers.length != savedPlayers.length ||
          List.generate(
            expectedPlayers.length,
            (playerIndex) => playerIndex,
          ).any(
            (playerIndex) =>
                expectedPlayers[playerIndex] != savedPlayers[playerIndex],
          );
    }).any((different) => different);
    if (hasDifferentAssignments) {
      widget.tournament.runStages[stageIndex] = expected;
    }
  }

  Future<void> _swapKnockoutRunSlots(
    KnockoutTournamentRunStage stage,
    int fromSlotIndex,
    int toSlotIndex,
  ) async {
    if (!_canEditKnockoutBracket(stage) ||
        fromSlotIndex == toSlotIndex ||
        fromSlotIndex < 0 ||
        toSlotIndex < 0) {
      return;
    }

    final firstRound = stage.rounds.first;
    final maxSlotIndex = firstRound.length * 2 - 1;
    if (fromSlotIndex > maxSlotIndex || toSlotIndex > maxSlotIndex) {
      return;
    }

    setState(() {
      final fromPlayer = _playerAtFirstRoundSlot(firstRound, fromSlotIndex);
      final toPlayer = _playerAtFirstRoundSlot(firstRound, toSlotIndex);
      _setPlayerAtFirstRoundSlot(firstRound, fromSlotIndex, toPlayer);
      _setPlayerAtFirstRoundSlot(firstRound, toSlotIndex, fromPlayer);
      _clearKnockoutProgress(stage.rounds);
      _clearPlacementMatches(stage.placementMatches);
      _advanceKnockoutWinners();
    });
    await _saveTournamentProgress(checkAchievementInputs: true);
  }

  TournamentPlayer? _playerAtFirstRoundSlot(
    List<GroupMatch> firstRound,
    int slotIndex,
  ) {
    final match = firstRound[slotIndex ~/ 2];
    return slotIndex.isEven ? match.homePlayer : match.awayPlayer;
  }

  void _setPlayerAtFirstRoundSlot(
    List<GroupMatch> firstRound,
    int slotIndex,
    TournamentPlayer? player,
  ) {
    final match = firstRound[slotIndex ~/ 2];
    if (slotIndex.isEven) {
      match.homePlayer = player;
    } else {
      match.awayPlayer = player;
    }
  }

  void _clearKnockoutProgress(List<List<GroupMatch>> rounds) {
    for (var roundIndex = 0; roundIndex < rounds.length; roundIndex++) {
      for (final match in rounds[roundIndex]) {
        match.homeLegs = null;
        match.homeSets = null;
        match.awaySets = null;
        match.awayLegs = null;
        match.clearOutcome();
        match.isAnnulled = false;
        if (roundIndex > 0) {
          match.homePlayer = null;
          match.awayPlayer = null;
        }
      }
    }
  }

  void _clearPlacementMatches(List<GroupMatch> matches) {
    for (final match in matches) {
      match.homePlayer = null;
      match.awayPlayer = null;
      match.homeLegs = null;
      match.homeSets = null;
      match.awaySets = null;
      match.awayLegs = null;
      match.clearOutcome();
      match.isAnnulled = false;
    }
  }

  void _invalidateDownstreamRunStages(int sourceStageIndex) {
    const TournamentDependencyInvalidator().invalidateAfterCorrection(
      widget.tournament,
      sourceStageIndex,
    );
    _completedStageIndexes.removeWhere((index) => index >= sourceStageIndex);
    _standingsCache.clear();
    _viewStageIndex = sourceStageIndex;
    _groupEndReviewDialogOpen = false;
    _groupEndReviewRequestId = null;
  }

  void _advanceKnockoutWinners({int startStageIndex = 0}) {
    if (widget.tournament.withdrawals.isEmpty) {
      _advanceWithoutWithdrawals(startStageIndex: startStageIndex);
      return;
    }
    // Propagate forfeits through newly populated rounds until stable.
    final limit = widget.tournament.players.length * 8 + 32;
    for (var i = 0; i < limit; i++) {
      final changed = const PlayerWithdrawalService().reconcile(
        widget.tournament,
      );
      _advanceWithoutWithdrawals();
      if (!changed &&
          !const PlayerWithdrawalService().reconcile(widget.tournament)) {
        break;
      }
    }
  }

  void _advanceWithoutWithdrawals({int startStageIndex = 0}) {
    for (final stage in widget.tournament.runStages.skip(startStageIndex)) {
      if (stage is KnockoutTournamentRunStage && !stage.isKratzer) {
        if (stage.eliminationLossLimit == 2) {
          if (_preserveCompletedImportedDoubleElimination(stage)) continue;
          final settled = _advanceDoubleEliminationRounds(
            stage.rounds,
            finalEndsTournament: stage.finalEndsTournament,
          );
          PlacementEngine.advanceDoubleElimination(
            stage.rounds,
            stage.placementMatches,
            settledSources: settled,
          );
        } else if (stage.eliminationLossLimit >= 3) {
          TripleKoEngine.advance(
            stage.rounds,
            lossLimit: stage.eliminationLossLimit,
            finalEndsTournament: stage.finalEndsTournament,
          );
          PlacementEngine.advanceTripleElimination(
            stage.rounds,
            stage.placementMatches,
            lossLimit: stage.eliminationLossLimit,
          );
        } else {
          if (stage.isQualificationPlayoff) {
            const QualificationPlayoffBracketEngine().advanceWinners(
              stage.rounds,
            );
          } else {
            _advanceWinnersInRounds(stage.rounds);
          }
          _advancePlacementMatches(stage.rounds, stage.placementMatches);
        }
      }

      if (stage is GroupTournamentRunStage) {
        for (final group in stage.groups) {
          if (group.playType == 'swiss') {
            SwissEngine.advance(
              group,
              tieBreakers: stage.tieBreakers,
              eloRatings: widget.tournament.countsForRanking
                  ? widget.tournament.tieBreakEloRatings
                  : const {},
            );
          }
          if (_isEliminationGroupPlayType(group.playType)) {
            if (group.eliminationLossLimit == 2) {
              _advanceDoubleEliminationRounds(
                group.knockoutRounds,
                finalEndsTournament: group.finalEndsTournament,
              );
              group.matches
                ..clear()
                ..addAll([
                  for (final round in group.knockoutRounds) ...round,
                  ...group.placementMatches,
                ]);
              continue;
            }
            if (group.eliminationLossLimit == 3) {
              TripleKoEngine.advance(
                group.knockoutRounds,
                lossLimit: group.eliminationLossLimit,
                finalEndsTournament: group.finalEndsTournament,
              );
              group.matches
                ..clear()
                ..addAll([
                  for (final round in group.knockoutRounds) ...round,
                  ...group.placementMatches,
                ]);
              continue;
            }
            _advanceWinnersInRounds(group.knockoutRounds);
            _advancePlacementMatches(
              group.knockoutRounds,
              group.placementMatches,
            );
          }
        }
      }
    }
  }

  bool _preserveCompletedImportedDoubleElimination(
    KnockoutTournamentRunStage stage,
  ) {
    final archive = widget.tournament.importedArchive;
    return archive?.usesNativeLogic == true &&
        archive?.mode == 'double elimination' &&
        stage.matches.every((match) => match.isResolved);
  }

  TournamentPlayer? _predictKnockoutWinner(
    GroupMatch match,
    MatchResult result,
  ) {
    if (result.isAnnulled || result.outcome == MatchOutcome.voided) {
      return null;
    }
    if (result.outcomeWinnerParticipantId != null) {
      if (match.homePlayer?.tournamentIdentity ==
          result.outcomeWinnerParticipantId) {
        return match.homePlayer;
      }
      if (match.awayPlayer?.tournamentIdentity ==
          result.outcomeWinnerParticipantId) {
        return match.awayPlayer;
      }
    }
    final homeScore = result.homeSets ?? result.homeLegs;
    final awayScore = result.awaySets ?? result.awayLegs;
    if (homeScore == null || awayScore == null || homeScore == awayScore) {
      return null;
    }
    return homeScore > awayScore ? match.homePlayer : match.awayPlayer;
  }

  bool _hasDownstreamKnockoutActivity(
    KnockoutTournamentRunStage stage,
    GroupMatch sourceMatch,
    TournamentPlayer? previousWinner,
    TournamentPlayer? previousLoser,
  ) {
    final trackedIds = <String>{
      if (previousWinner != null) previousWinner.tournamentIdentity,
      if (previousLoser != null) previousLoser.tournamentIdentity,
    };
    if (trackedIds.isEmpty) return false;
    final downstream = <GroupMatch>[
      for (final round in stage.rounds)
        for (final candidate in round)
          if (!identical(candidate, sourceMatch) &&
              candidate.round > sourceMatch.round)
            candidate,
      ...stage.placementMatches,
    ];
    for (final candidate in downstream) {
      if (!candidate.hasResult && candidate.startedAt == null) continue;
      final homeId = candidate.homePlayer?.tournamentIdentity;
      final awayId = candidate.awayPlayer?.tournamentIdentity;
      if ((homeId != null && trackedIds.contains(homeId)) ||
          (awayId != null && trackedIds.contains(awayId))) {
        return true;
      }
    }
    return false;
  }

  void _transferKnockoutDownstreamPlayer(
    KnockoutTournamentRunStage stage,
    GroupMatch sourceMatch, {
    required TournamentPlayer? previousPlayer,
    required TournamentPlayer? nextPlayer,
  }) {
    if (previousPlayer == null ||
        nextPlayer == null ||
        previousPlayer.tournamentIdentity == nextPlayer.tournamentIdentity) {
      return;
    }
    final oldId = previousPlayer.tournamentIdentity;
    final newId = nextPlayer.tournamentIdentity;
    final downstream = <GroupMatch>[
      for (final round in stage.rounds)
        for (final candidate in round)
          if (!identical(candidate, sourceMatch) &&
              candidate.round > sourceMatch.round)
            candidate,
      ...stage.placementMatches,
    ];
    for (final candidate in downstream) {
      final homeMatches = candidate.homePlayer?.tournamentIdentity == oldId;
      final awayMatches = candidate.awayPlayer?.tournamentIdentity == oldId;
      if (!homeMatches && !awayMatches) continue;
      if (homeMatches) {
        if (candidate.awayPlayer?.tournamentIdentity == newId) continue;
        candidate.homePlayer = nextPlayer;
      }
      if (awayMatches) {
        if (candidate.homePlayer?.tournamentIdentity == newId) continue;
        candidate.awayPlayer = nextPlayer;
      }
      if (candidate.outcomeWinnerParticipantId == oldId) {
        candidate.outcomeWinnerParticipantId = newId;
      }
      if (candidate.bestPerformances.isNotEmpty) {
        candidate.bestPerformances = [
          for (final perf in candidate.bestPerformances)
            if (perf.playerName == previousPlayer.name &&
                perf.playerProfileId ==
                    previousPlayer.individuals.firstOrNull?.profileId)
              BestPerformance(
                type: perf.type,
                playerName: nextPlayer.name,
                playerProfileId: nextPlayer.individuals.firstOrNull?.profileId,
                participantId: nextPlayer.tournamentIdentity,
                value: perf.value,
                details: perf.details,
              )
            else
              perf,
        ];
      }
    }
  }

  void _advanceWinnersInRounds(List<List<GroupMatch>> rounds) {
    for (var roundIndex = 0; roundIndex < rounds.length - 1; roundIndex++) {
      final currentRound = rounds[roundIndex];
      final nextRound = rounds[roundIndex + 1];
      for (var matchIndex = 0; matchIndex < currentRound.length; matchIndex++) {
        final winner = currentRound[matchIndex].winner;
        final targetMatch = nextRound[matchIndex ~/ 2];
        if (matchIndex.isEven) {
          if (targetMatch.homePlayer != winner) {
            targetMatch.homeLegs = null;
            targetMatch.homeSets = null;
            targetMatch.awaySets = null;
            targetMatch.awayLegs = null;
            targetMatch.clearOutcome();
            targetMatch.isAnnulled = false;
          }
          targetMatch.homePlayer = winner;
        } else {
          if (targetMatch.awayPlayer != winner) {
            targetMatch.homeLegs = null;
            targetMatch.homeSets = null;
            targetMatch.awaySets = null;
            targetMatch.awayLegs = null;
            targetMatch.clearOutcome();
            targetMatch.isAnnulled = false;
          }
          targetMatch.awayPlayer = winner;
        }
      }
      if (widget.tournament.withdrawals.isNotEmpty) {
        for (var i = 0; i < nextRound.length; i++) {
          final sources = currentRound.skip(i * 2).take(2).toList();
          final target = nextRound[i];
          final resolved =
              sources.length == 2 && sources.every((m) => m.isResolved);
          target.allowsBye = resolved && !target.hasPlayers;
          if (resolved &&
              target.homePlayer == null &&
              target.awayPlayer == null) {
            target.isAnnulled = true;
          }
        }
      }
    }
  }

  void _ensureGroupDeciders({int startStageIndex = 0}) {
    for (final stage in widget.tournament.runStages.skip(startStageIndex)) {
      if (stage is! GroupTournamentRunStage) {
        continue;
      }
      if (stage.tieResolutionMode == null &&
          _groupsWithUnresolvedQualificationTie(stage).isNotEmpty) {
        continue;
      }
      if (!stage.allowTieBreakDeciders) continue;

      for (final group in stage.groups) {
        _ensureDecidersForGroup(stage, group);
      }
      _ensureBestOfDecidersForStage(stage);
    }
  }

  Future<void> _loadTieBreakEloRatings() async {
    var ratingsChanged = false;
    try {
      final tournament = widget.tournament;
      if (!tournament.players.any((player) => player.isTeam) &&
          tournament.countsForRanking &&
          tournament.rankingIds.isNotEmpty) {
        final rankings = (await _localRankings).where(
          (ranking) =>
              ranking.type == RankingType.elo &&
              tournament.rankingIds.contains(ranking.id),
        );
        final ratings = <String, List<int>>{};
        for (final ranking in rankings) {
          final snapshot =
              await LocalRankingEloService(
                database: LocalAppDatabase(),
                tournamentStorage: _tournamentStorage,
              ).calculateThroughTournament(
                ranking,
                tournament,
                includeTournament: false,
              );
          for (final player in snapshot.entries) {
            ratings.putIfAbsent(player.id, () => []).add(player.rating);
          }
        }
        _tieBreakEloRatings = {
          for (final entry in ratings.entries)
            entry.key:
                (entry.value.reduce((sum, rating) => sum + rating) /
                        entry.value.length)
                    .round(),
        };
        final savedRatings = <String, int>{
          ..._tieBreakEloRatings,
          for (final player in tournament.players)
            if (player.profileId != null &&
                _tieBreakEloRatings[player.profileId] != null) ...{
              player.name: _tieBreakEloRatings[player.profileId]!,
              player.name.trim().toLowerCase():
                  _tieBreakEloRatings[player.profileId]!,
            },
        };
        ratingsChanged =
            jsonEncode(widget.tournament.tieBreakEloRatings) !=
            jsonEncode(savedRatings);
        widget.tournament.tieBreakEloRatings = savedRatings;
      }
    } catch (_) {
      // The tournament can still resolve ties through a configured decider.
    } finally {
      _tieBreakEloRatingsLoaded = true;
      if (mounted) {
        final before = _groupDeciderCount();
        _ensureGroupDeciders();
        if (_groupDeciderCount() != before) {
          setState(() {});
          unawaited(_saveTournamentProgress());
        } else if (ratingsChanged) {
          setState(() {});
          unawaited(_saveTournamentProgress());
        }
      }
    }
  }

  int _groupDeciderCount() => widget.tournament.runStages
      .whereType<GroupTournamentRunStage>()
      .expand((stage) => stage.groups)
      .expand((group) => group.matches)
      .where((match) => match.isDecider)
      .length;

  List<TournamentGroup> _groupsWithUnresolvedQualificationTie(
    GroupTournamentRunStage stage,
  ) {
    final plan = stage.qualificationPlan;
    if (plan == null) return const [];
    for (final group in stage.groups) {
      if (group.playType != 'round_robin' && group.playType != 'swiss') {
        continue;
      }
      if (group.matches.any(
        (match) => !match.isDecider && match.hasPlayers && !match.isResolved,
      )) {
        return const [];
      }
    }

    final tiedGroups = <TournamentGroup>{};
    const standingsEngine = GroupStandingsEngine();
    for (var groupIndex = 0; groupIndex < stage.groups.length; groupIndex++) {
      final group = stage.groups[groupIndex];
      if (group.playType != 'round_robin' && group.playType != 'swiss') {
        continue;
      }
      final standings = _standingsFor(group, stage.tieBreakers);
      for (var index = 0; index + 1 < standings.length; index++) {
        final firstStatus = plan.statusFor(groupIndex + 1, index + 1);
        final secondStatus = plan.statusFor(groupIndex + 1, index + 2);
        if (_qualificationStatusForDecider(firstStatus) !=
                _qualificationStatusForDecider(secondStatus) &&
            standingsEngine.compare(
                  standings[index],
                  standings[index + 1],
                  stage.tieBreakers,
                  matches: group.matches,
                  group: group,
                  standings: standings,
                ) ==
                0) {
          tiedGroups.add(group);
        }
      }
    }

    if (plan.extraCount > 0) {
      final candidates = List<BestOfCandidate>.from(
        _bestOfCandidatesForStage(stage),
      )..sort((a, b) => _compareBestOfTieBreakersOnly(stage, a, b));
      final boundaryIndex = plan.extraCount - 1;
      if (boundaryIndex >= 0 && boundaryIndex < candidates.length) {
        final boundary = candidates[boundaryIndex];
        final tiedIndexes = [
          for (var index = 0; index < candidates.length; index++)
            if (_compareBestOfTieBreakersOnly(
                  stage,
                  candidates[index],
                  boundary,
                ) ==
                0)
              index,
        ];
        if (tiedIndexes.length > 1 &&
            tiedIndexes.first <= boundaryIndex &&
            tiedIndexes.last > boundaryIndex) {
          tiedGroups.addAll(
            tiedIndexes.map(
              (index) => stage.groups[candidates[index].groupNumber - 1],
            ),
          );
        }
      }
    }
    return tiedGroups.toList();
  }

  int _qualificationStatusForDecider(QualificationPlaceStatus status) =>
      switch (status) {
        QualificationPlaceStatus.fixed ||
        QualificationPlaceStatus.comparison => 0,
        QualificationPlaceStatus.playoff => 1,
        QualificationPlaceStatus.eliminated => 2,
      };

  Future<_TieResolutionChoice?> _chooseTieResolution({
    required GroupTournamentRunStage stage,
    required List<TournamentGroup> tiedGroups,
  }) {
    final participants = [
      for (final group in tiedGroups)
        ..._qualificationDecisionParticipants(stage, [group]),
    ];
    final clusters = [
      for (final group in tiedGroups)
        ..._qualificationTieBoundaryClusters(stage, group),
    ];
    final hasMultiPlayerTie = clusters.any((cluster) => cluster.length > 2);
    final hasSharedDeciderTie = clusters.any(
      (cluster) => cluster.length >= 3 && cluster.length <= 4,
    );
    return showDialog<_TieResolutionChoice>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Gleichstand an der Weiterkommensgrenze'),
        content: SizedBox(
          width: min(560, MediaQuery.sizeOf(context).width - 64),
          height: min(440, MediaQuery.sizeOf(context).height * 0.55),
          child: ListView(
            children: [
              Text(
                'Die aktiven Tie-Breaker entscheiden ${tiedGroups.length == 1 ? 'diesen Gleichstand' : 'diese Gleichstände'} '
                'nicht eindeutig. Wie soll ${tiedGroups.length == 1 ? 'die Platzierung' : 'sollen die Platzierungen'} '
                'in „${stage.name}“ entschieden werden?',
              ),
              const SizedBox(height: 12),
              for (final group in tiedGroups) ...[
                Text(group.name, style: Theme.of(context).textTheme.titleSmall),
                for (final participant in participants.where(
                  (participant) => participant.groupName == group.name,
                ))
                  _qualificationTieParticipantSummary(
                    stage: stage,
                    group: group,
                    participant: participant,
                  ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            key: const ValueKey('qualification-tie-cancel'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Später entscheiden'),
          ),
          OutlinedButton.icon(
            key: const ValueKey('qualification-tie-random'),
            onPressed: () =>
                Navigator.of(context).pop(_TieResolutionChoice.random),
            icon: const Icon(Icons.shuffle),
            label: const Text('Zufall entscheiden'),
          ),
          OutlinedButton.icon(
            key: const ValueKey('qualification-tie-manual'),
            onPressed: () =>
                Navigator.of(context).pop(_TieResolutionChoice.manual),
            icon: const Icon(Icons.person_search_outlined),
            label: const Text('Manuell auswählen'),
          ),
          if (hasMultiPlayerTie)
            FilledButton.icon(
              key: const ValueKey('qualification-tie-round-robin'),
              onPressed: () => Navigator.of(
                context,
              ).pop(_TieResolutionChoice.deciderRoundRobin),
              icon: const Icon(Icons.groups_outlined),
              label: const Text('Mini-Round-Robin spielen'),
            )
          else
            FilledButton.icon(
              key: const ValueKey('qualification-tie-decider'),
              onPressed: () => Navigator.of(
                context,
              ).pop(_TieResolutionChoice.deciderRoundRobin),
              icon: const Icon(Icons.sports),
              label: const Text('Stechen spielen'),
            ),
          if (hasSharedDeciderTie)
            FilledButton.tonalIcon(
              key: const ValueKey('qualification-tie-shared'),
              onPressed: () =>
                  Navigator.of(context).pop(_TieResolutionChoice.deciderShared),
              icon: const Icon(Icons.sports_score),
              label: const Text('Gemeinsames Stechen (bis 4)'),
            ),
        ],
      ),
    );
  }

  Widget _qualificationTieParticipantSummary({
    required GroupTournamentRunStage stage,
    required TournamentGroup group,
    required QualificationDecisionParticipant participant,
  }) {
    final standing = _standingsFor(group, stage.tieBreakers)
        .where(
          (standing) =>
              _qualificationDecisionPlayerId(standing.player) ==
              participant.playerId,
        )
        .firstOrNull;
    if (standing == null) return const SizedBox.shrink();
    final results = <String>[];
    for (final match in group.matches.where(
      (match) => !match.isDecider && match.hasResult,
    )) {
      final home = match.homePlayer;
      final away = match.awayPlayer;
      if (home == null || away == null) continue;
      final isHome =
          _qualificationDecisionPlayerId(home) == participant.playerId;
      final isAway =
          _qualificationDecisionPlayerId(away) == participant.playerId;
      if (!isHome && !isAway) continue;
      final opponent = isHome ? away : home;
      final ownLegs = isHome ? match.homeLegs ?? 0 : match.awayLegs ?? 0;
      final opponentLegs = isHome ? match.awayLegs ?? 0 : match.homeLegs ?? 0;
      results.add('${opponent.name} $ownLegs:$opponentLegs');
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${participant.place}. ${participant.playerName} · '
            '${standing.points} Punkte · ${standing.wins} S / '
            '${standing.draws} U / ${standing.losses} N · '
            'Legs ${standing.legsFor}:${standing.legsAgainst}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (results.isNotEmpty)
            Text(
              'Ergebnisse: ${results.join(', ')}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }

  Future<List<String>?> _chooseManualTieOrder({
    required GroupTournamentRunStage stage,
    required List<QualificationDecisionParticipant> participants,
  }) {
    final orderedParticipants = List<QualificationDecisionParticipant>.of(
      participants,
    );
    return showDialog<List<String>>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Gleichstand manuell entscheiden'),
          content: SizedBox(
            width: min(560, MediaQuery.sizeOf(context).width - 64),
            height: min(460, MediaQuery.sizeOf(context).height * 0.6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ordne die betroffenen Spieler in „${stage.name}“ nach '
                  'deiner gewünschten Reihenfolge. Die Tie-Breaker bleiben '
                  'unverändert; diese Reihenfolge entscheidet nur die '
                  'betroffenen Gleichstände.',
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ReorderableListView.builder(
                    itemCount: orderedParticipants.length,
                    onReorderItem: (oldIndex, newIndex) {
                      setDialogState(() {
                        final participant = orderedParticipants.removeAt(
                          oldIndex,
                        );
                        orderedParticipants.insert(newIndex, participant);
                      });
                    },
                    itemBuilder: (context, index) {
                      final participant = orderedParticipants[index];
                      return ListTile(
                        key: ValueKey(participant.playerId),
                        leading: CircleAvatar(child: Text('${index + 1}')),
                        title: Text(participant.playerName),
                        subtitle: Text(
                          '${participant.groupName} · bisher Platz '
                          '${participant.place}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Nach oben',
                              onPressed: index == 0
                                  ? null
                                  : () => setDialogState(() {
                                      final participant = orderedParticipants
                                          .removeAt(index);
                                      orderedParticipants.insert(
                                        index - 1,
                                        participant,
                                      );
                                    }),
                              icon: const Icon(Icons.arrow_upward),
                            ),
                            IconButton(
                              tooltip: 'Nach unten',
                              onPressed: index == orderedParticipants.length - 1
                                  ? null
                                  : () => setDialogState(() {
                                      final participant = orderedParticipants
                                          .removeAt(index);
                                      orderedParticipants.insert(
                                        index + 1,
                                        participant,
                                      );
                                    }),
                              icon: const Icon(Icons.arrow_downward),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              key: const ValueKey('qualification-tie-manual-confirm'),
              onPressed: () => Navigator.of(context).pop(
                orderedParticipants
                    .map((participant) => participant.playerId)
                    .toList(),
              ),
              child: const Text('Reihenfolge übernehmen'),
            ),
          ],
        ),
      ),
    );
  }

  Future<bool> _resolveQualificationTie(GroupTournamentRunStage stage) async {
    if (stage.tieResolutionMode == 'manual' ||
        stage.tieResolutionMode == 'random') {
      setState(() {
        _invalidateStaleQualificationDecisions(_activeStageIndex, stage);
      });
      final currentStage = widget.tournament.runStages[_activeStageIndex];
      if (currentStage is GroupTournamentRunStage &&
          currentStage.tieResolutionMode == null) {
        await _saveTournamentProgress();
        return false;
      }
    }
    if (stage.tieResolutionMode != null) {
      if (stage.tieResolutionMode == 'decider') {
        final unresolved = _groupsWithUnresolvedQualificationTie(stage);
        if (unresolved.isEmpty) {
          await _completeQualificationDecisionRecords(stage);
          return true;
        }
        final pendingDecider = unresolved.any(
          (group) => group.matches.any(
            (match) => match.isDecider && match.hasPlayers && !match.isResolved,
          ),
        );
        if (pendingDecider) return false;

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Das Stechen hat den Gleichstand nicht vollständig aufgelöst. '
              'Die verbleibenden Spieler können erneut entscheiden oder '
              'die Tie-Breaker anpassen.',
            ),
          ),
        );
        setState(() {
          _allowAnotherQualificationDecider(_activeStageIndex);
        });
        await _saveTournamentProgress();
        return false;
      }
      return true;
    }
    final tiedGroups = _groupsWithUnresolvedQualificationTie(stage);
    if (tiedGroups.isEmpty) return true;
    final choice = await _chooseTieResolution(
      stage: stage,
      tiedGroups: tiedGroups,
    );
    if (choice == null || !mounted) return false;

    if (choice == _TieResolutionChoice.manual) {
      final participants = _qualificationDecisionParticipants(
        stage,
        tiedGroups,
      );
      if (participants.isEmpty) return false;
      final manualOrder = await _chooseManualTieOrder(
        stage: stage,
        participants: participants,
      );
      if (manualOrder == null || !mounted) return false;

      final updatedStage = GroupTournamentRunStage(
        name: stage.name,
        groupPlayType: stage.groupPlayType,
        groups: stage.groups,
        qualificationPlan: stage.qualificationPlan,
        tieBreakers: stage.tieBreakers,
        tieResolutionMode: 'manual',
        tieBreakGameFormat: stage.tieBreakGameFormat,
      );
      final decisionRecord = QualificationDecisionRecord(
        id: '${widget.tournament.id}-${DateTime.now().microsecondsSinceEpoch}-manual',
        createdAt: DateTime.now(),
        stageIndex: _activeStageIndex,
        stageName: stage.name,
        action: 'manual',
        reason:
            'Die Turnierleitung hat den Gleichstand an der Weiterkommensgrenze manuell entschieden.',
        tieBreakers: List<String>.of(stage.tieBreakers),
        participants: participants,
        sourceFingerprint: QualificationDecisionValidity.fingerprint(
          plan: stage.qualificationPlan!,
          tieBreakers: stage.tieBreakers,
          groups: tiedGroups,
        ),
        resolvedOrder: manualOrder,
      );
      setState(() {
        _standingsCache.clear();
        widget.tournament.runStages[_activeStageIndex] = updatedStage;
        if (_activeStageIndex < widget.tournament.stages.length) {
          widget.tournament.stages[_activeStageIndex] = widget
              .tournament
              .stages[_activeStageIndex]
              .copyWith(allowGroupTieBreakDeciders: false);
        }
        widget.tournament.qualificationDecisionLog.add(decisionRecord);
      });
      await _saveTournamentProgress();
      if (!mounted) return false;
      await _showQualificationOutcomeConfirmation(
        title: 'Manuelle Auswahl bestätigt',
        stage: updatedStage,
        records: [decisionRecord],
        manualOrder: manualOrder,
      );
      return mounted;
    }

    final useDeciders =
        choice == _TieResolutionChoice.deciderRoundRobin ||
        choice == _TieResolutionChoice.deciderShared;
    final updatedStage = GroupTournamentRunStage(
      name: stage.name,
      groupPlayType: stage.groupPlayType,
      groups: stage.groups,
      qualificationPlan: stage.qualificationPlan,
      tieBreakers: stage.tieBreakers,
      allowTieBreakDeciders: useDeciders,
      tieResolutionMode: useDeciders ? 'decider' : 'random',
      tieDeciderMode: choice == _TieResolutionChoice.deciderShared
          ? 'shared'
          : 'round_robin',
      tieBreakGameFormat: stage.tieBreakGameFormat,
    );
    if (!useDeciders) {
      final random = Random.secure();
      for (final group in tiedGroups) {
        group.tieResolutionSeed = random.nextInt(0x7fffffff) + 1;
      }
    }
    setState(() {
      _standingsCache.clear();
      widget.tournament.runStages[_activeStageIndex] = updatedStage;
      if (_activeStageIndex < widget.tournament.stages.length) {
        widget.tournament.stages[_activeStageIndex] = widget
            .tournament
            .stages[_activeStageIndex]
            .copyWith(allowGroupTieBreakDeciders: useDeciders);
      }
    });

    final decidersBefore = _groupDeciderCount();
    if (useDeciders) {
      _ensureGroupDeciders(startStageIndex: _activeStageIndex);
    }
    final decidersScheduled = _groupDeciderCount() > decidersBefore;
    final decisionLogStart = widget.tournament.qualificationDecisionLog.length;
    if (!useDeciders || decidersScheduled) {
      _appendQualificationDecisionRecords(
        stage: updatedStage,
        tiedGroups: tiedGroups,
        action: useDeciders ? 'decider' : 'random',
      );
    }
    await _saveTournamentProgress();
    if (!mounted) return false;
    if (!useDeciders) {
      await _showQualificationOutcomeConfirmation(
        title: 'Zufallsentscheid abgeschlossen',
        stage: updatedStage,
        records: widget.tournament.qualificationDecisionLog
            .skip(decisionLogStart)
            .toList(),
      );
      return mounted;
    }
    if (useDeciders && decidersScheduled) {
      return false;
    }
    if (useDeciders) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Für diesen Gleichstand existieren bereits Stechen. '
            'Wähle Zufall oder passe die Tie-Breaker an.',
          ),
        ),
      );
      return false;
    }
    return true;
  }

  Future<void> _showQualificationOutcomeConfirmation({
    required String title,
    required GroupTournamentRunStage stage,
    required List<QualificationDecisionRecord> records,
    List<String> manualOrder = const [],
  }) async {
    final advancingIds = _advancingPlayersFromGroupStage(
      stage,
    ).map(_qualificationDecisionPlayerId).toSet();
    final playoffIds = _qualificationPlayoffPlayers(
      stage,
    ).map(_qualificationDecisionPlayerId).toSet();

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Die Entscheidung wurde gespeichert. Das ist das Ergebnis:',
              ),
              const SizedBox(height: 12),
              if (manualOrder.isNotEmpty) ...[
                for (var index = 0; index < manualOrder.length; index++)
                  Builder(
                    builder: (context) {
                      final participant = records
                          .expand((record) => record.participants)
                          .where((item) => item.playerId == manualOrder[index])
                          .firstOrNull;
                      if (participant == null) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${index + 1}. ${participant.playerName} '
                          '(${participant.groupName}, bisher Platz ${participant.place}) — '
                          '${_qualificationOutcomeLabel(participant.playerId, advancingIds, playoffIds)}',
                        ),
                      );
                    },
                  ),
              ],
              for (final record in records) ...[
                if (manualOrder.isEmpty) ...[
                  Text(
                    record.participants.isEmpty
                        ? stage.name
                        : record.participants.first.groupName,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  for (final participant in record.participants)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '${participant.place}. ${participant.playerName} — '
                        '${_qualificationOutcomeLabel(participant.playerId, advancingIds, playoffIds)}',
                      ),
                    ),
                  const SizedBox(height: 10),
                ],
              ],
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Bestätigen und fortfahren'),
          ),
        ],
      ),
    );
  }

  String _qualificationOutcomeLabel(
    String playerId,
    Set<String> advancingIds,
    Set<String> playoffIds,
  ) => advancingIds.contains(playerId)
      ? 'qualifiziert'
      : playoffIds.contains(playerId)
      ? 'im Qualifikations-Playoff'
      : 'nicht qualifiziert';

  List<List<TournamentPlayer>> _qualificationTieBoundaryClusters(
    GroupTournamentRunStage stage,
    TournamentGroup group, {
    List<PlayerStanding>? standings,
  }) {
    final groupIndex = stage.groups.indexOf(group);
    final plan = stage.qualificationPlan;
    if (groupIndex < 0 || plan == null) return const [];
    final rawStandings =
        standings ??
        const GroupStandingsEngine().calculate(
          group,
          stage.tieBreakers,
          tournament: _simulation?.tournament ?? widget.tournament,
        );
    final clusters = const QualificationTieBoundaryEngine().clusters(
      plan: plan,
      groupNumber: groupIndex + 1,
      groupSize: rawStandings.length,
      standings: rawStandings,
      isTie: (a, b) =>
          _compareTieBreakersOnly(
            a,
            b,
            stage.tieBreakers,
            group.matches,
            group: group,
            standings: rawStandings,
            includeDeciders: true,
          ) ==
          0,
    );
    return clusters
        .map(
          (cluster) =>
              cluster.map((index) => rawStandings[index].player).toList(),
        )
        .toList();
  }

  List<QualificationDecisionParticipant> _qualificationDecisionParticipants(
    GroupTournamentRunStage stage,
    List<TournamentGroup> tiedGroups,
  ) {
    final participants = <QualificationDecisionParticipant>[];
    for (final group in tiedGroups) {
      final groupIndex = stage.groups.indexOf(group);
      if (groupIndex < 0) continue;
      // Decision validity must inspect raw standings. Calling `_standingsFor`
      // here would apply the saved manual order, which itself calls this
      // validity check while resolving that order.
      final standings = const GroupStandingsEngine().calculate(
        group,
        stage.tieBreakers,
        tournament: _simulation?.tournament ?? widget.tournament,
      );
      final tiedPlayers = <TournamentPlayer>{
        for (final cluster in _qualificationTieBoundaryClusters(
          stage,
          group,
          standings: standings,
        ))
          ...cluster,
      };
      final plan = stage.qualificationPlan;
      final comparisonPlace = plan?.extraRank ?? 0;
      final hasBestOfCandidate =
          plan != null &&
          plan.extraCount > 0 &&
          plan.extraGroups.contains(groupIndex + 1) &&
          comparisonPlace > 0 &&
          comparisonPlace <= standings.length;
      final decisionStandings = tiedPlayers.isEmpty
          ? [if (hasBestOfCandidate) standings[comparisonPlace - 1]]
          : standings
                .where((standing) => tiedPlayers.contains(standing.player))
                .toList();
      for (final standing in decisionStandings) {
        participants.add(
          QualificationDecisionParticipant(
            playerId: _qualificationDecisionPlayerId(standing.player),
            playerName: standing.player.name,
            groupName: group.name,
            place: standings.indexOf(standing) + 1,
            activeValues: {
              for (final tieBreaker in stage.tieBreakers)
                tieBreaker: _qualificationDecisionValue(tieBreaker, standing),
            },
          ),
        );
      }
    }
    return participants;
  }

  void _appendQualificationDecisionRecords({
    required GroupTournamentRunStage stage,
    required List<TournamentGroup> tiedGroups,
    required String action,
  }) {
    for (final group in tiedGroups) {
      final groupIndex = stage.groups.indexOf(group);
      if (groupIndex < 0) continue;
      final participants = _qualificationDecisionParticipants(stage, [group]);
      final seed = action == 'random' ? group.tieResolutionSeed : null;
      widget.tournament.qualificationDecisionLog.add(
        QualificationDecisionRecord(
          id: '${widget.tournament.id}-${DateTime.now().microsecondsSinceEpoch}-$groupIndex',
          createdAt: DateTime.now(),
          stageIndex: _activeStageIndex,
          stageName: stage.name,
          action: action,
          reason: action == 'random'
              ? 'Die aktiven Tie-Breaker ließen den Gleichstand an der Weiterkommensgrenze offen; die Entscheidung erfolgte mit gespeichertem Zufalls-Seed.'
              : 'Die aktiven Tie-Breaker ließen den Gleichstand an der Weiterkommensgrenze offen; es wurde ein Entscheidungsspiel angesetzt.',
          tieBreakers: List<String>.of(stage.tieBreakers),
          participants: participants,
          sourceFingerprint: QualificationDecisionValidity.fingerprint(
            plan: stage.qualificationPlan!,
            tieBreakers: stage.tieBreakers,
            groups: [group],
          ),
          seed: seed,
          resolvedOrder: action == 'random'
              ? participants.map((participant) => participant.playerId).toList()
              : const [],
        ),
      );
    }
  }

  String _qualificationDecisionPlayerId(TournamentPlayer player) =>
      player.profileId ?? player.participantId;

  String _qualificationDecisionValue(
    String tieBreaker,
    PlayerStanding standing,
  ) => switch (tieBreaker) {
    'points' => '${standing.points}',
    'legDifference' => '${standing.legDifference}',
    'legsFor' => '${standing.legsFor}',
    'headToHead' => 'Direkte Begegnungen siehe Matchhistorie',
    'buchholz' => '${standing.buchholz}',
    'medianBuchholz' => '${standing.medianBuchholz}',
    'elo' => standing.eloRating?.toString() ?? 'nicht verfügbar',
    _ => 'nicht verfügbar',
  };

  void _invalidateStaleQualificationDecisions(
    int stageIndex,
    GroupTournamentRunStage stage,
  ) {
    final decisions = widget.tournament.qualificationDecisionLog
        .where(
          (record) =>
              record.stageIndex == stageIndex &&
              (record.action == 'manual' || record.action == 'random'),
        )
        .toList();
    if (decisions.isEmpty) {
      if (stage.tieResolutionMode == 'manual' ||
          stage.tieResolutionMode == 'random') {
        _clearGroupTieResolution(stageIndex);
      }
      return;
    }

    for (final decision in decisions) {
      final groupNames = decision.participants
          .map((participant) => participant.groupName)
          .toSet();
      final groups = stage.groups
          .where((group) => groupNames.contains(group.name))
          .toList();
      final currentParticipants = _qualificationDecisionParticipants(
        stage,
        groups,
      );
      final plan = stage.qualificationPlan;
      if (plan == null ||
          groups.length != groupNames.length ||
          decision.sourceFingerprint.isEmpty ||
          decision.sourceFingerprint !=
              QualificationDecisionValidity.fingerprint(
                plan: plan,
                tieBreakers: stage.tieBreakers,
                groups: groups,
              ) ||
          !QualificationDecisionValidity.matchesCurrentParticipants(
            decision.participants,
            currentParticipants,
          )) {
        _clearGroupTieResolution(stageIndex);
        return;
      }
    }
  }

  Future<void> _completeQualificationDecisionRecords(
    GroupTournamentRunStage stage,
  ) async {
    var changed = false;
    for (
      var index = widget.tournament.qualificationDecisionLog.length - 1;
      index >= 0;
      index--
    ) {
      final record = widget.tournament.qualificationDecisionLog[index];
      if (record.stageIndex != _activeStageIndex ||
          record.action != 'decider') {
        continue;
      }
      final group = stage.groups
          .where(
            (entry) => entry.name == record.participants.firstOrNull?.groupName,
          )
          .firstOrNull;
      if (group == null) continue;
      final participantIds = record.participants
          .map((participant) => participant.playerId)
          .toSet();
      final matches = group.matches.where(
        (match) =>
            match.isDecider &&
            match.hasResult &&
            match.homePlayer != null &&
            match.awayPlayer != null &&
            participantIds.contains(
              _qualificationDecisionPlayerId(match.homePlayer!),
            ) &&
            participantIds.contains(
              _qualificationDecisionPlayerId(match.awayPlayer!),
            ),
      );
      final results = [
        for (final match in matches)
          '${match.homePlayer!.name} ${match.homeLegs ?? 0}-'
              '${match.awayLegs ?? 0} ${match.awayPlayer!.name}; '
              'Sieger: ${match.winner?.name ?? 'offen'}',
      ];
      if (results.isEmpty) {
        if (record.matchResults.isNotEmpty || record.resolvedOrder.isNotEmpty) {
          widget.tournament.qualificationDecisionLog.removeAt(index);
          changed = true;
        }
        continue;
      }
      _standingsCache.remove(group);
      final standings = _standingsFor(group, stage.tieBreakers);
      final resolvedOrder = standings
          .map((standing) => _qualificationDecisionPlayerId(standing.player))
          .where(participantIds.contains)
          .toList();
      if (!_sameStrings(record.matchResults, results) ||
          !_sameStrings(record.resolvedOrder, resolvedOrder)) {
        widget.tournament.qualificationDecisionLog[index] = record.copyWith(
          matchResults: results,
          resolvedOrder: resolvedOrder,
        );
        changed = true;
      }
    }
    if (changed) await _saveTournamentProgress();
  }

  bool _sameStrings(List<String> first, List<String> second) =>
      first.length == second.length &&
      Iterable<int>.generate(
        first.length,
      ).every((index) => first[index] == second[index]);

  void _ensureBestOfDecidersForStage(GroupTournamentRunStage stage) {
    final plan = stage.qualificationPlan;
    if (plan == null || plan.extraCount < 1 || plan.extraGroups.isEmpty) {
      return;
    }
    if (stage.tieResolutionMode == null &&
        _groupsWithUnresolvedQualificationTie(stage).isNotEmpty) {
      return;
    }
    if (widget.tournament.countsForRanking &&
        widget.tournament.rankingIds.isNotEmpty &&
        !_tieBreakEloRatingsLoaded) {
      return;
    }

    final candidates = _bestOfCandidatesForStage(stage);
    if (candidates.length <= plan.extraCount) {
      return;
    }

    for (final groupNumber in plan.extraGroups) {
      final groupIndex = groupNumber - 1;
      if (groupIndex < 0 || groupIndex >= stage.groups.length) {
        return;
      }
      final group = stage.groups[groupIndex];
      final baseMatches = group.matches.where(
        (match) => match.label != 'Beste-N Decider',
      );
      if (baseMatches.any((match) => match.hasPlayers && !match.isResolved)) {
        return;
      }
    }

    final sortedByTieBreakers = List<BestOfCandidate>.from(candidates)
      ..sort((a, b) => _compareBestOfTieBreakersOnly(stage, a, b));
    final boundaryIndex = plan.extraCount - 1;
    if (boundaryIndex < 0 || boundaryIndex >= sortedByTieBreakers.length) {
      return;
    }

    final boundaryCandidate = sortedByTieBreakers[boundaryIndex];
    final tiedAtBoundary = sortedByTieBreakers
        .where(
          (candidate) =>
              _compareBestOfTieBreakersOnly(
                stage,
                candidate,
                boundaryCandidate,
              ) ==
              0,
        )
        .toList();
    final firstTiedIndex = sortedByTieBreakers.indexWhere(
      (candidate) =>
          _compareBestOfTieBreakersOnly(stage, candidate, boundaryCandidate) ==
          0,
    );
    final lastTiedIndex = sortedByTieBreakers.lastIndexWhere(
      (candidate) =>
          _compareBestOfTieBreakersOnly(stage, candidate, boundaryCandidate) ==
          0,
    );

    if (tiedAtBoundary.length < 2 ||
        firstTiedIndex >= plan.extraCount ||
        lastTiedIndex < plan.extraCount) {
      return;
    }

    for (var first = 0; first < tiedAtBoundary.length; first++) {
      for (var second = first + 1; second < tiedAtBoundary.length; second++) {
        _addBestOfDeciderIfMissing(
          stage,
          tiedAtBoundary[first],
          tiedAtBoundary[second],
        );
      }
    }
  }

  List<BestOfCandidate> _bestOfCandidatesForStage(
    GroupTournamentRunStage stage,
  ) {
    final plan = stage.qualificationPlan;
    if (plan == null || plan.extraCount < 1) {
      return const [];
    }

    final candidates = <BestOfCandidate>[];
    for (var groupIndex = 0; groupIndex < stage.groups.length; groupIndex++) {
      final groupNumber = groupIndex + 1;
      if (!plan.extraGroups.contains(groupNumber)) {
        continue;
      }

      final group = stage.groups[groupIndex];
      if (group.playType != 'round_robin' && group.playType != 'swiss') {
        continue;
      }

      final candidateIndex = plan.extraRank - 1;
      final standings = _standingsFor(group, stage.tieBreakers);
      if (candidateIndex < 0 || candidateIndex >= standings.length) {
        continue;
      }

      candidates.add(
        BestOfCandidate(
          groupName: group.name,
          groupNumber: groupNumber,
          place: plan.extraRank,
          standing: standings[candidateIndex],
          buchholz: group.playType == 'swiss'
              ? SwissEngine.buchholz(
                  group,
                  standings[candidateIndex].player,
                  standings,
                )
              : 0,
          medianBuchholz: group.playType == 'swiss'
              ? SwissEngine.medianBuchholz(
                  group,
                  standings[candidateIndex].player,
                  standings,
                )
              : 0,
          tieResolutionSeed: stage.groups[groupIndex].tieResolutionSeed,
        ),
      );
    }

    return candidates;
  }

  int _compareBestOfTieBreakersOnly(
    GroupTournamentRunStage stage,
    BestOfCandidate a,
    BestOfCandidate b,
  ) {
    if (stage.tieBreakers.contains('elo') &&
        (!_tieBreakEloRatingsLoaded ||
            !widget.tournament.countsForRanking ||
            widget.tournament.rankingIds.isEmpty)) {
      return const GroupTieBreakerEngine().compareAcrossGroups(
        a.standing,
        b.standing,
        stage.tieBreakers.where((rule) => rule != 'elo').toList(),
      );
    }
    return const GroupTieBreakerEngine().compareAcrossGroups(
      a.standing,
      b.standing,
      stage.tieBreakers,
    );
  }

  int _compareBestOfCandidates(
    GroupTournamentRunStage stage,
    BestOfCandidate a,
    BestOfCandidate b,
  ) {
    final tieBreakerComparison = _compareBestOfTieBreakersOnly(stage, a, b);
    if (tieBreakerComparison != 0) {
      return tieBreakerComparison;
    }

    final deciderComparison = _compareBestOfDeciders(stage, a, b);
    if (deciderComparison != 0) {
      return deciderComparison;
    }

    final manualOrder = stage.tieResolutionMode == 'manual'
        ? _manualQualificationOrderForStage(stage)
        : const <String>[];
    final aManualIndex = manualOrder.indexOf(
      _qualificationDecisionPlayerId(a.standing.player),
    );
    final bManualIndex = manualOrder.indexOf(
      _qualificationDecisionPlayerId(b.standing.player),
    );
    if (aManualIndex >= 0 &&
        bManualIndex >= 0 &&
        aManualIndex != bManualIndex) {
      return aManualIndex.compareTo(bManualIndex);
    }

    final stageIndex = widget.tournament.runStages.indexOf(stage);
    final crossGroupOrder = stageIndex < 0
        ? const <String>[]
        : const GeneralTieResolutionEngine().crossGroupOrder(
            decisionLog: widget.tournament.qualificationDecisionLog,
            stageIndex: stageIndex,
            stage: stage,
          );
    final aCrossGroupIndex = crossGroupOrder.indexOf(
      a.standing.player.tournamentIdentity,
    );
    final bCrossGroupIndex = crossGroupOrder.indexOf(
      b.standing.player.tournamentIdentity,
    );
    if (aCrossGroupIndex >= 0 &&
        bCrossGroupIndex >= 0 &&
        aCrossGroupIndex != bCrossGroupIndex) {
      return aCrossGroupIndex.compareTo(bCrossGroupIndex);
    }

    final aKey =
        '${widget.tournament.id}|${a.tieResolutionSeed}|${a.groupNumber}|${a.standing.player.tournamentIdentity}';
    final bKey =
        '${widget.tournament.id}|${b.tieResolutionSeed}|${b.groupNumber}|${b.standing.player.tournamentIdentity}';
    return _stableTieDrawKey(aKey).compareTo(_stableTieDrawKey(bKey));
  }

  List<String> _manualQualificationOrderForStage(
    GroupTournamentRunStage stage, {
    CreatedTournament? tournament,
  }) {
    final source = tournament ?? widget.tournament;
    final stageIndex = source.runStages.indexOf(stage);
    if (stageIndex < 0) return const [];
    for (
      var index = source.qualificationDecisionLog.length - 1;
      index >= 0;
      index--
    ) {
      final record = source.qualificationDecisionLog[index];
      if (record.stageIndex == stageIndex && record.action == 'manual') {
        final groupNames = record.participants
            .map((participant) => participant.groupName)
            .toSet();
        final groups = stage.groups
            .where((entry) => groupNames.contains(entry.name))
            .toList();
        final plan = stage.qualificationPlan;
        if (groups.isEmpty ||
            groups.length != groupNames.length ||
            plan == null ||
            record.sourceFingerprint.isEmpty ||
            record.sourceFingerprint !=
                QualificationDecisionValidity.fingerprint(
                  plan: plan,
                  tieBreakers: stage.tieBreakers,
                  groups: groups,
                ) ||
            !QualificationDecisionValidity.matchesCurrentParticipants(
              record.participants,
              _qualificationDecisionParticipants(stage, groups),
            )) {
          return const [];
        }
        final currentIds = {
          for (final player in source.players)
            _qualificationDecisionPlayerId(player),
        };
        if (record.resolvedOrder.every(currentIds.contains)) {
          return record.resolvedOrder;
        }

        // Before participant IDs existed, local-player decision records used
        // the display name. Restore those orders only when every name maps to
        // exactly one participant in the recorded group.
        final legacyToCurrent = <String, String>{};
        for (final participant in record.participants) {
          if (currentIds.contains(participant.playerId)) {
            legacyToCurrent[participant.playerId] = participant.playerId;
            continue;
          }
          final runStage = stageIndex < source.runStages.length
              ? source.runStages[stageIndex]
              : null;
          final group = runStage is GroupTournamentRunStage
              ? runStage.groups
                    .where((entry) => entry.name == participant.groupName)
                    .firstOrNull
              : null;
          if (group == null) return const [];
          final candidates = group.players
              .where(
                (player) =>
                    player.name == participant.playerName &&
                    (player.profileId == null ||
                        player.profileId == participant.playerId),
              )
              .toList();
          if (candidates.length != 1) return const [];
          legacyToCurrent[participant.playerId] =
              _qualificationDecisionPlayerId(candidates.single);
        }
        if (!record.resolvedOrder.every(legacyToCurrent.containsKey)) {
          return const [];
        }
        return record.resolvedOrder
            .map((playerId) => legacyToCurrent[playerId]!)
            .toList();
      }
    }
    return const [];
  }

  int _stableTieDrawKey(String value) {
    var hash = 0x811c9dc5;
    for (final codeUnit in value.codeUnits) {
      hash = ((hash ^ codeUnit) * 0x01000193) & 0xffffffff;
    }
    return hash;
  }

  int _compareBestOfDeciders(
    GroupTournamentRunStage stage,
    BestOfCandidate a,
    BestOfCandidate b,
  ) {
    final candidateIds = _bestOfCandidatesForStage(
      stage,
    ).map((candidate) => candidate.standing.player.name).toSet();
    final points = <String, int>{};
    final legsFor = <String, int>{};
    final legsAgainst = <String, int>{};
    var hasResult = false;
    for (final group in stage.groups) {
      for (final match in group.matches.where(
        (match) =>
            match.isDecider &&
            match.label == 'Beste-N Decider' &&
            match.hasResult,
      )) {
        final home = match.homePlayer;
        final away = match.awayPlayer;
        if (home == null || away == null) continue;
        if (!candidateIds.contains(home.name) ||
            !candidateIds.contains(away.name)) {
          continue;
        }
        hasResult = true;
        final homeLegs = match.homeLegs ?? 0;
        final awayLegs = match.awayLegs ?? 0;
        legsFor[home.name] = (legsFor[home.name] ?? 0) + homeLegs;
        legsAgainst[home.name] = (legsAgainst[home.name] ?? 0) + awayLegs;
        legsFor[away.name] = (legsFor[away.name] ?? 0) + awayLegs;
        legsAgainst[away.name] = (legsAgainst[away.name] ?? 0) + homeLegs;
        if (match.winner == home) {
          points[home.name] = (points[home.name] ?? 0) + 3;
        } else if (match.winner == away) {
          points[away.name] = (points[away.name] ?? 0) + 3;
        } else {
          points[home.name] = (points[home.name] ?? 0) + 1;
          points[away.name] = (points[away.name] ?? 0) + 1;
        }
      }
    }
    if (!hasResult) return 0;
    final aId = a.standing.player.name;
    final bId = b.standing.player.name;
    final pointsComparison = (points[bId] ?? 0).compareTo(points[aId] ?? 0);
    if (pointsComparison != 0) return pointsComparison;
    final legDifference = ((legsFor[bId] ?? 0) - (legsAgainst[bId] ?? 0))
        .compareTo((legsFor[aId] ?? 0) - (legsAgainst[aId] ?? 0));
    if (legDifference != 0) return legDifference;
    return (legsFor[bId] ?? 0).compareTo(legsFor[aId] ?? 0);
  }

  void _addBestOfDeciderIfMissing(
    GroupTournamentRunStage stage,
    BestOfCandidate first,
    BestOfCandidate second,
  ) {
    final alreadyExists = stage.groups.any((group) {
      return group.matches.any((match) {
        if (!match.isDecider || match.label != 'Beste-N Decider') {
          return false;
        }
        final home = match.homePlayer;
        final away = match.awayPlayer;
        return (home == first.standing.player &&
                away == second.standing.player) ||
            (home == second.standing.player && away == first.standing.player);
      });
    });
    if (alreadyExists) {
      return;
    }

    final homeGroupIndex = first.groupNumber - 1;
    if (homeGroupIndex < 0 || homeGroupIndex >= stage.groups.length) {
      return;
    }

    final homeGroup = stage.groups[homeGroupIndex];
    homeGroup.matches.add(
      GroupMatch(
        homePlayer: first.standing.player,
        awayPlayer: second.standing.player,
        round: _nextDeciderRound(homeGroup),
        label: 'Beste-N Decider',
        isDecider: true,
      ),
    );
    widget.tournament.addActivity(
      'tie_break_scheduled',
      'Stechen angesetzt: ${first.standing.player.name} vs. '
          '${second.standing.player.name} '
          '(Beste-N-Entscheidungsspiel, ${stage.tieBreakGameFormat.x01Score} '
          '${stage.tieBreakGameFormat.checkoutType == 'double_out' ? 'Double Out' : 'Out'}, '
          'Best of ${stage.tieBreakGameFormat.bestOfLegs}).',
    );
    _queueTieBreakNotice(
      '${first.standing.player.name} vs. ${second.standing.player.name} · '
      'Beste-N-Entscheidungsspiel · ${stage.tieBreakGameFormat.x01Score} '
      '${stage.tieBreakGameFormat.checkoutType == 'double_out' ? 'Double Out' : 'Out'} · '
      'Best of ${stage.tieBreakGameFormat.bestOfLegs}',
    );
  }

  Map<GroupMatch, bool> _advanceDoubleEliminationRounds(
    List<List<GroupMatch>> rounds, {
    bool finalEndsTournament = false,
  }) {
    _repairDoubleEliminationRoundsIfNeeded(rounds);

    // A partially filled double-elimination match still carries `allowsBye`.
    // Only settled matches may feed the next rounds; otherwise a player would
    // appear in a later match before the match that decides that slot ended.
    final settled = _settledDoubleEliminationMatches(rounds);
    final winnersRoundCount = _doubleWinnersRoundCount(rounds);
    final losersRoundCount = _doubleLosersRoundCount(rounds);
    if (winnersRoundCount == 1 && losersRoundCount == 0) {
      final opening = rounds.first.single;
      final finalMatch = matchesWithLabel(
        rounds,
        _doubleGrandFinalLabel,
      ).single;
      final openingSettled = settled[opening] == true;
      _setMatchPlayers(
        finalMatch,
        openingSettled ? opening.winner : null,
        openingSettled ? opening.loser : null,
      );
      final resets = matchesWithLabel(rounds, _doubleResetFinalLabel);
      if (!finalEndsTournament &&
          finalMatch.hasResult &&
          finalMatch.winner == finalMatch.awayPlayer) {
        if (resets.isEmpty) {
          TournamentEngine.ensurePhaseCapacity(
            rounds.fold<int>(0, (total, round) => total + round.length) + 1,
          );
          rounds.add([
            GroupMatch(
              round: rounds.length + 1,
              label: _doubleResetFinalLabel,
              homePlayer: finalMatch.homePlayer,
              awayPlayer: finalMatch.awayPlayer,
            ),
          ]);
        } else {
          _setMatchPlayers(
            resets.single,
            finalMatch.homePlayer,
            finalMatch.awayPlayer,
          );
        }
      } else {
        rounds.removeWhere(
          (r) => r.isNotEmpty && r.first.label == _doubleResetFinalLabel,
        );
      }
      return settled;
    }
    if (winnersRoundCount == 0 || losersRoundCount == 0) {
      return settled;
    }

    for (var roundNumber = 1; roundNumber <= winnersRoundCount; roundNumber++) {
      final currentWinnersRound = _doubleWinnersRoundMatches(
        rounds,
        roundNumber,
        includeAutoAdvances: roundNumber == 1,
      );
      if (currentWinnersRound.isEmpty) {
        continue;
      }

      if (roundNumber < winnersRoundCount) {
        final nextWinnersRound = _doubleWinnersRoundMatches(
          rounds,
          roundNumber + 1,
        );
        _advancePairedWinners(
          currentWinnersRound,
          nextWinnersRound,
          settled: settled,
        );
      }

      final targetLosersRoundNumber = roundNumber == 1
          ? 1
          : roundNumber == winnersRoundCount
          ? losersRoundCount
          : roundNumber * 2 - 2;
      final targetLosersRound = matchesWithLabel(
        rounds,
        _doubleLosersLabel(targetLosersRoundNumber),
      );
      if (roundNumber == 1) {
        _dropFirstWinnersLosersToInitialLosersRound(
          currentWinnersRound,
          targetLosersRound,
          settled: settled,
        );
      } else {
        _dropWinnersLosersToLosersRound(
          currentWinnersRound,
          targetLosersRound,
          settled: settled,
        );
      }
    }

    for (var roundNumber = 1; roundNumber < losersRoundCount; roundNumber++) {
      final currentLosersRound = matchesWithLabel(
        rounds,
        _doubleLosersLabel(roundNumber),
      );
      final nextLosersRound = matchesWithLabel(
        rounds,
        _doubleLosersLabel(roundNumber + 1),
      );
      if (currentLosersRound.isEmpty || nextLosersRound.isEmpty) {
        continue;
      }

      if (nextLosersRound.length == currentLosersRound.length) {
        for (var index = 0; index < currentLosersRound.length; index++) {
          final source = currentLosersRound[index];
          _setMatchHomePlayer(
            nextLosersRound[index],
            settled[source] == true ? source.winner : null,
          );
        }
      } else {
        _advancePairedWinners(
          currentLosersRound,
          nextLosersRound,
          settled: settled,
        );
      }
    }

    final grandFinal = matchesWithLabel(rounds, _doubleGrandFinalLabel);
    if (grandFinal.isEmpty) {
      return settled;
    }

    final winnersFinal = matchesWithLabel(
      rounds,
      _doubleWinnersLabel(winnersRoundCount),
    );
    final losersFinal = matchesWithLabel(
      rounds,
      _doubleLosersLabel(losersRoundCount),
    );
    final winnersFinalMatch = winnersFinal.isEmpty ? null : winnersFinal.first;
    final losersFinalMatch = losersFinal.isEmpty ? null : losersFinal.first;
    _setMatchHomePlayer(
      grandFinal.first,
      winnersFinalMatch != null && settled[winnersFinalMatch] == true
          ? winnersFinalMatch.winner
          : null,
    );
    _setMatchAwayPlayer(
      grandFinal.first,
      losersFinalMatch != null && settled[losersFinalMatch] == true
          ? losersFinalMatch.winner
          : null,
    );

    if (!finalEndsTournament &&
        grandFinal.first.hasResult &&
        grandFinal.first.winner == grandFinal.first.awayPlayer &&
        matchesWithLabel(rounds, _doubleResetFinalLabel).isEmpty) {
      rounds.add([
        GroupMatch(
          round: rounds.length + 1,
          label: _doubleResetFinalLabel,
          homePlayer: grandFinal.first.homePlayer,
          awayPlayer: grandFinal.first.awayPlayer,
        ),
      ]);
    }
    return settled;
  }

  void _repairDoubleEliminationRoundsIfNeeded(List<List<GroupMatch>> rounds) {
    if (!_doubleEliminationRoundsNeedRepair(rounds)) {
      return;
    }

    final repairedRounds = _buildDoubleEliminationRoundsFromFirstRound(
      rounds.first,
    );
    rounds
      ..clear()
      ..addAll(repairedRounds);
  }

  void _advancePairedWinners(
    List<GroupMatch> currentRound,
    List<GroupMatch> nextRound, {
    required Map<GroupMatch, bool> settled,
  }) {
    if (nextRound.isEmpty) return;
    for (var matchIndex = 0; matchIndex < currentRound.length; matchIndex++) {
      final targetIndex = matchIndex ~/ 2;
      if (targetIndex >= nextRound.length) {
        continue;
      }
      final current = currentRound[matchIndex];
      final winner = settled[current] == true ? current.winner : null;
      final targetMatch = nextRound[targetIndex];
      if (matchIndex.isEven) {
        _setMatchHomePlayer(targetMatch, winner);
      } else {
        _setMatchAwayPlayer(targetMatch, winner);
      }
    }
  }

  void _dropFirstWinnersLosersToInitialLosersRound(
    List<GroupMatch> winnersRound,
    List<GroupMatch> losersRound, {
    required Map<GroupMatch, bool> settled,
  }) {
    if (losersRound.isEmpty) return;
    // Only matches with two seeded participants can produce a loser. A bye
    // never does. The slot is fixed per source match so a later result cannot
    // reshuffle losers that are already playing.
    final sources = <int>[];
    for (var index = 0; index < winnersRound.length; index++) {
      final match = winnersRound[index];
      if ((match.homePlayer != null && match.awayPlayer != null) ||
          (_doubleMatchHasFinalOutcome(match) && match.loser != null)) {
        sources.add(index);
      }
    }
    final slots = List<TournamentPlayer?>.filled(losersRound.length * 2, null);
    if (sources.isEmpty) {
      for (var i = 0; i < losersRound.length; i++) {
        _setMatchPlayers(losersRound[i], null, null);
      }
      return;
    }
    final usedSlots = <int>{};
    for (var rank = 0; rank < sources.length; rank++) {
      var slot = ((rank * losersRound.length) ~/ sources.length) * 2;
      while (usedSlots.contains(slot) && slot < slots.length) {
        slot++;
      }
      if (slot >= slots.length) continue;
      usedSlots.add(slot);
      final source = winnersRound[sources[rank]];
      if (settled[source] == true) {
        slots[slot] = source.loser;
      }
    }
    for (var i = 0; i < losersRound.length; i++) {
      _setMatchPlayers(losersRound[i], slots[i * 2], slots[i * 2 + 1]);
    }
  }

  void _dropWinnersLosersToLosersRound(
    List<GroupMatch> winnersRound,
    List<GroupMatch> losersRound, {
    required Map<GroupMatch, bool> settled,
  }) {
    for (var matchIndex = 0; matchIndex < winnersRound.length; matchIndex++) {
      if (matchIndex >= losersRound.length) {
        continue;
      }
      final source = winnersRound[matchIndex];
      _setMatchAwayPlayer(
        losersRound[matchIndex],
        settled[source] == true ? source.loser : null,
      );
    }
  }

  void _setMatchHomePlayer(GroupMatch match, TournamentPlayer? player) {
    if (match.homePlayer != player) {
      match.homeLegs = null;
      match.homeSets = null;
      match.awaySets = null;
      match.awayLegs = null;
      match.clearOutcome();
      match.isAnnulled = false;
    }
    match.homePlayer = player;
  }

  void _setMatchAwayPlayer(GroupMatch match, TournamentPlayer? player) {
    if (match.awayPlayer != player) {
      match.homeLegs = null;
      match.homeSets = null;
      match.awaySets = null;
      match.awayLegs = null;
      match.clearOutcome();
      match.isAnnulled = false;
    }
    match.awayPlayer = player;
  }

  List<TournamentPlayer> _playersInEliminationRounds(
    List<List<GroupMatch>> rounds,
  ) {
    final players = <TournamentPlayer>[];
    void add(TournamentPlayer? player) {
      if (player == null || players.any((entry) => entry.name == player.name)) {
        return;
      }
      players.add(player);
    }

    for (final round in rounds) {
      for (final match in round) {
        add(match.homePlayer);
        add(match.awayPlayer);
      }
    }

    return players;
  }

  Map<String, int> _lossCountsForElimination(List<List<GroupMatch>> rounds) {
    final losses = <String, int>{};
    for (final player in _playersInEliminationRounds(rounds)) {
      losses[player.name] = 0;
    }

    for (final round in rounds) {
      for (final match in round.where((match) => match.hasResult)) {
        final loser = match.loser;
        if (loser != null) {
          losses[loser.name] = (losses[loser.name] ?? 0) + 1;
        }
      }
    }

    return losses;
  }

  List<TournamentPlayer> _activeEliminationPlayers(
    List<List<GroupMatch>> rounds,
    int lossLimit,
  ) {
    final losses = _lossCountsForElimination(rounds);
    return [
      for (final player in _playersInEliminationRounds(rounds))
        if ((losses[player.name] ?? 0) < lossLimit) player,
    ];
  }

  void _ensureDecidersForGroup(
    GroupTournamentRunStage stage,
    TournamentGroup group,
  ) {
    final regularMatches = group.matches
        .where((match) => !match.isDecider)
        .toList();
    if (regularMatches.any((match) => match.hasPlayers && !match.isResolved)) {
      return;
    }

    final standings = const GroupStandingsEngine().calculate(
      group,
      stage.tieBreakers,
      tournament: _simulation?.tournament ?? widget.tournament,
    );
    final boundaryClusters = _qualificationTieBoundaryClusters(
      stage,
      group,
      standings: standings,
    );
    final format =
        '${stage.tieBreakGameFormat.x01Score} ${stage.tieBreakGameFormat.checkoutType == 'double_out' ? 'Double Out' : 'Out'}, '
        'Best of ${stage.tieBreakGameFormat.bestOfLegs}';
    for (final players in boundaryClusters) {
      if (stage.tieDeciderMode == 'shared' &&
          players.length >= 3 &&
          players.length <= 4) {
        _addSharedDeciderIfMissing(group, players, format: format);
        continue;
      }
      for (var first = 0; first < players.length; first++) {
        for (var second = first + 1; second < players.length; second++) {
          _addDeciderIfMissing(
            group,
            players[first],
            players[second],
            format: format,
          );
        }
      }
    }
  }

  int _compareTieBreakersOnly(
    PlayerStanding a,
    PlayerStanding b,
    List<String> tieBreakers,
    List<GroupMatch> matches, {
    TournamentGroup? group,
    List<PlayerStanding> standings = const [],
    bool includeDeciders = false,
  }) => const GroupTieBreakerEngine().compare(
    a,
    b,
    tieBreakers,
    matches: matches,
    group: group,
    standings: standings,
    includeDeciders: includeDeciders,
  );

  void _addDeciderIfMissing(
    TournamentGroup group,
    TournamentPlayer first,
    TournamentPlayer second, {
    String format = 'Entscheidungsspiel',
  }) {
    final alreadyExists = group.matches.any((match) {
      if (!match.isDecider || match.isResolved) {
        return false;
      }
      final home = match.homePlayer;
      final away = match.awayPlayer;
      return (home == first && away == second) ||
          (home == second && away == first);
    });
    if (alreadyExists) {
      return;
    }

    group.matches.add(
      GroupMatch(
        homePlayer: first,
        awayPlayer: second,
        round: _nextDeciderRound(group),
        label: 'Decider',
        isDecider: true,
      ),
    );
    widget.tournament.addActivity(
      'tie_break_scheduled',
      'Stechen angesetzt: ${first.name} vs. ${second.name} '
          '(Entscheidungsspiel, $format, ${group.name}).',
    );
    _queueTieBreakNotice(
      '${first.name} vs. ${second.name} · ${group.name} · $format',
    );
  }

  void _addSharedDeciderIfMissing(
    TournamentGroup group,
    List<TournamentPlayer> players, {
    required String format,
  }) {
    final participantIds = players
        .map((player) => player.tournamentIdentity)
        .toSet();
    final alreadyExists = group.matches.any(
      (match) =>
          match.isDecider &&
          !match.isResolved &&
          match.players.length == players.length &&
          match.players
              .map((player) => player.tournamentIdentity)
              .toSet()
              .containsAll(participantIds),
    );
    if (alreadyExists) return;

    group.matches.add(
      GroupMatch(
        players: List.of(players),
        round: _nextDeciderRound(group),
        label: 'Gemeinsames Stechen',
        isDecider: true,
      ),
    );
    final names = players.map((player) => player.name).join(', ');
    widget.tournament.addActivity(
      'tie_break_scheduled',
      'Gemeinsames Stechen angesetzt: $names ($format, ${group.name}).',
    );
    _queueTieBreakNotice('$names · ${group.name} · Gemeinsames Stechen');
  }

  void _queueTieBreakNotice(String details) {
    _pendingTieBreakNotices.add(details);
    if (_tieBreakNoticeScheduled) return;
    _scheduleTieBreakNoticeDialog();
  }

  void _scheduleTieBreakNoticeDialog() {
    _tieBreakNoticeScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) {
        _pendingTieBreakNotices.clear();
        _tieBreakNoticeScheduled = false;
        return;
      }
      final notices = List<String>.of(_pendingTieBreakNotices);
      _pendingTieBreakNotices.clear();
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Stechen angesetzt'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Diese Entscheidungsspiele müssen vor dem Weiterkommen gespielt werden:',
                ),
                const SizedBox(height: 12),
                for (final notice in notices)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(notice),
                  ),
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Verstanden'),
            ),
          ],
        ),
      );
      _tieBreakNoticeScheduled = false;
      if (_pendingTieBreakNotices.isNotEmpty && mounted) {
        _scheduleTieBreakNoticeDialog();
      }
    });
  }

  int _nextDeciderRound(TournamentGroup group) {
    final highestRound = group.matches.fold<int>(
      0,
      (highest, match) => match.round > highest ? match.round : highest,
    );
    return highestRound + 1;
  }

  void _advancePlacementMatches(
    List<List<GroupMatch>> rounds,
    List<GroupMatch> placementMatches,
  ) {
    if (placementMatches.any((m) => m.placementKey != null)) {
      PlacementEngine.advance(rounds, placementMatches);
      return;
    }
    if (rounds.length >= 2 && placementMatches.isNotEmpty) {
      final semifinalRound = rounds.last.length >= 2
          ? rounds.last
          : rounds[rounds.length - 2];
      final semifinalLosers = semifinalRound
          .map((match) => match.loser)
          .whereType<TournamentPlayer>()
          .toList();
      final thirdPlaceMatches = placementMatches
          .where((match) => match.label == 'Spiel um Platz 3')
          .toList();
      final thirdPlaceMatch = thirdPlaceMatches.isEmpty
          ? null
          : thirdPlaceMatches.first;
      if (thirdPlaceMatch != null && semifinalLosers.length >= 2) {
        _setMatchPlayers(
          thirdPlaceMatch,
          semifinalLosers[0],
          semifinalLosers[1],
        );
      }
    }

    final fifthSemis = placementMatches
        .where(
          (match) => match.label?.startsWith('Platz 5 Halbfinale') ?? false,
        )
        .toList();
    if (fifthSemis.isNotEmpty) {
      final quarterfinalRound = rounds.last.length >= 4
          ? rounds.last
          : rounds.length >= 3
          ? rounds[rounds.length - 3]
          : const <GroupMatch>[];
      final quarterfinalLosers = quarterfinalRound
          .map((match) => match.loser)
          .whereType<TournamentPlayer>()
          .toList();
      if (quarterfinalLosers.length >= 4 && fifthSemis.length >= 2) {
        _setMatchPlayers(
          fifthSemis[0],
          quarterfinalLosers[0],
          quarterfinalLosers[1],
        );
        _setMatchPlayers(
          fifthSemis[1],
          quarterfinalLosers[2],
          quarterfinalLosers[3],
        );
      }

      final fifthFinalMatches = placementMatches
          .where((match) => match.label == 'Spiel um Platz 5')
          .toList();
      final fifthFinal = fifthFinalMatches.isEmpty
          ? null
          : fifthFinalMatches.first;
      if (fifthFinal != null && fifthSemis.length >= 2) {
        _setMatchPlayers(
          fifthFinal,
          fifthSemis[0].winner,
          fifthSemis[1].winner,
        );
      }

      final seventhPlaceMatches = placementMatches
          .where((match) => match.label == 'Spiel um Platz 7')
          .toList();
      if (seventhPlaceMatches.isNotEmpty && fifthSemis.length >= 2) {
        _setMatchPlayers(
          seventhPlaceMatches.first,
          fifthSemis[0].loser,
          fifthSemis[1].loser,
        );
      }
    }
  }

  void _setMatchPlayers(
    GroupMatch match,
    TournamentPlayer? homePlayer,
    TournamentPlayer? awayPlayer,
  ) {
    if (match.homePlayer != homePlayer || match.awayPlayer != awayPlayer) {
      match.homeLegs = null;
      match.homeSets = null;
      match.awaySets = null;
      match.awayLegs = null;
      match.clearOutcome();
      match.isAnnulled = false;
    }
    match.homePlayer = homePlayer;
    match.awayPlayer = awayPlayer;
  }

  List<PlayerStanding> _standingsFor(
    TournamentGroup group,
    List<String> tieBreakers,
  ) {
    final tournament = _simulation?.tournament ?? widget.tournament;
    final runStage = tournament.runStages
        .whereType<GroupTournamentRunStage>()
        .where((stage) => stage.groups.contains(group))
        .firstOrNull;
    final manualOrder = [
      ...group.tieManualOrder,
      if (runStage?.tieResolutionMode == 'manual')
        ..._manualQualificationOrderForStage(runStage!, tournament: tournament),
    ];
    final cacheKey =
        '${tieBreakers.join('\u001f')}|'
        '${runStage?.allowTieBreakDeciders ?? false}|'
        '${runStage?.tieResolutionMode ?? ''}|${group.tieResolutionSeed}|'
        '${group.tieManualOrder.join('\u001f')}|'
        '${manualOrder.join('\u001f')}';
    final cached = _standingsCache[group];
    if (cached != null && cached.$1 == cacheKey) return cached.$2;
    final standings = ResultEntryPerformanceTrace.measureSync(
      'group_standings_calculate',
      () => const GroupStandingsEngine().calculate(
        group,
        tieBreakers,
        tournament: tournament,
      ),
    );
    if (!(runStage?.allowTieBreakDeciders ?? false)) {
      standings.sort((a, b) {
        final comparison = _compareTieBreakersOnly(
          a,
          b,
          tieBreakers,
          group.matches,
          group: group,
          standings: standings,
        );
        if (comparison != 0) return comparison;
        final aId = a.player.tournamentIdentity;
        final bId = b.player.tournamentIdentity;
        return _stableTieDrawKey(
          '${tournament.id}|${group.tieResolutionSeed}|${group.name}|$aId',
        ).compareTo(
          _stableTieDrawKey(
            '${tournament.id}|${group.tieResolutionSeed}|${group.name}|$bId',
          ),
        );
      });
    }
    if (manualOrder.isNotEmpty) {
      final manualPositions = {
        for (var index = 0; index < manualOrder.length; index++)
          manualOrder[index]: index,
      };
      var start = 0;
      while (start < standings.length) {
        var end = start + 1;
        while (end < standings.length &&
            _compareTieBreakersOnly(
                  standings[start],
                  standings[end],
                  tieBreakers,
                  group.matches,
                  group: group,
                  standings: standings,
                ) ==
                0) {
          end++;
        }
        if (end - start > 1) {
          final tiedStandings = standings.sublist(start, end);
          tiedStandings.sort((a, b) {
            final aIndex =
                manualPositions[_qualificationDecisionPlayerId(a.player)];
            final bIndex =
                manualPositions[_qualificationDecisionPlayerId(b.player)];
            if (aIndex != null && bIndex != null) {
              return aIndex.compareTo(bIndex);
            }
            if (aIndex != null) return -1;
            if (bIndex != null) return 1;
            return a.player.name.compareTo(b.player.name);
          });
          standings.replaceRange(start, end, tiedStandings);
        }
        start = end;
      }
    }
    final cachedStandings = List<PlayerStanding>.unmodifiable(standings);
    _standingsCache[group] = (cacheKey, cachedStandings);
    return cachedStandings;
  }

  bool _stageHasOpenMatches(TournamentRunStage stage) {
    if (stage is KnockoutTournamentRunStage) {
      return !_knockoutHasWinner(stage) ||
          _hasOpenPlacementMatches(stage.placementMatches);
    }
    if (stage is GroupTournamentRunStage) {
      return stage.groups.any((group) {
        if (_isEliminationGroupPlayType(group.playType)) {
          final groupIndex = stage.groups.indexOf(group);
          return !_eliminationGroupQualifiersKnown(stage, group, groupIndex);
        }

        return group.matches.any((match) => !match.isResolved);
      });
    }

    return _matchesForStage(stage).any((match) => !match.isResolved);
  }

  bool _hasOpenPlacementMatches(List<GroupMatch> matches) {
    return matches.any((match) => match.hasPlayers && !match.isResolved);
  }

  bool _knockoutHasWinner(KnockoutTournamentRunStage stage) {
    if (stage.isKratzer) {
      if (stage.participants.length == 1) return true;
      if (stage.rounds.isEmpty ||
          !stage.rounds.last.every((m) => m.isResolved)) {
        return false;
      }
      return const KratzerEngine()
              .activePlayers(
                players: stage.participants,
                completedMatches: stage.matches,
                lives: stage.eliminationLossLimit,
              )
              .length <=
          1;
    }
    final advancingCount = _knockoutAdvancingCount(stage);
    if (advancingCount != null &&
        advancingCount > 1 &&
        const KnockoutAdvancementPolicy().hasReachedAdvancingCount(
          rounds: stage.rounds,
          lossLimit: stage.eliminationLossLimit,
          advancingCount: advancingCount,
        )) {
      return true;
    }
    if (stage.finalEndsTournament &&
        stage.rounds.isNotEmpty &&
        stage.rounds.last.length == 1 &&
        stage.rounds.last.single.hasResult &&
        (stage.rounds.last.single.label == _doubleGrandFinalLabel ||
            stage.rounds.last.single.label == _tripleFinalLabel)) {
      return true;
    }
    if (stage.eliminationLossLimit > 1) {
      return stage.rounds.isNotEmpty &&
          stage.rounds.last.every((match) => match.isResolved) &&
          _activeEliminationPlayers(
                stage.rounds,
                stage.eliminationLossLimit,
              ).length <=
              1;
    }

    return stage.rounds.isNotEmpty &&
        stage.rounds.last.length == 1 &&
        stage.rounds.last.first.winner != null;
  }

  bool _eliminationGroupQualifiersKnown(
    GroupTournamentRunStage stage,
    TournamentGroup group,
    int groupIndex,
  ) {
    final requiredRank = _requiredRankForGroupStage(stage, groupIndex);
    if (group.placementMatches.any((m) => m.placementKey != null)) {
      return group.knockoutRounds.isNotEmpty &&
          group.knockoutRounds.last.single.isResolved &&
          !_hasOpenPlacementMatches(group.placementMatches);
    }
    if (requiredRank >= group.players.length) {
      return true;
    }
    if (group.knockoutRounds.isEmpty) {
      return false;
    }

    if (_hasOpenPlacementMatches(group.placementMatches)) return false;
    if (group.eliminationLossLimit > 1) {
      if (group.finalEndsTournament &&
          group.knockoutRounds.last.length == 1 &&
          group.knockoutRounds.last.single.hasResult &&
          (group.knockoutRounds.last.single.label == _doubleGrandFinalLabel ||
              group.knockoutRounds.last.single.label == _tripleFinalLabel)) {
        return true;
      }
      return _activeEliminationPlayers(
            group.knockoutRounds,
            group.eliminationLossLimit,
          ).length <=
          requiredRank;
    }

    return group.knockoutRounds.last.every((match) => match.isResolved) &&
        !_hasOpenPlacementMatches(group.placementMatches);
  }

  int _requiredRankForGroupStage(
    GroupTournamentRunStage stage,
    int groupIndex,
  ) {
    final plan = stage.qualificationPlan;
    if (plan == null) {
      return 1;
    }

    final fixedForGroup =
        groupIndex >= 0 && groupIndex < plan.fixedByGroup.length
        ? plan.fixedByGroup[groupIndex]
        : plan.fixedPerGroup;
    final groupNumber = groupIndex + 1;
    final extraRank = plan.extraGroups.contains(groupNumber)
        ? plan.extraRank
        : 0;
    final requiredRank = fixedForGroup > extraRank ? fixedForGroup : extraRank;
    return requiredRank < 1 ? 1 : requiredRank;
  }

  List<GroupMatch> _matchesForStage(TournamentRunStage stage) {
    if (stage is GroupTournamentRunStage) {
      return [for (final group in stage.groups) ...group.matches];
    }
    if (stage is KnockoutTournamentRunStage) {
      return stage.matches;
    }

    return const [];
  }

  int _requiredRankForRunStage(int stageIndex) {
    if (stageIndex >= widget.tournament.stages.length - 1) {
      return 1;
    }

    final stage = widget.tournament.runStages[stageIndex];
    final availablePlayers = _participantCountForRunStage(stage);
    final nextStage = widget.tournament.stages[stageIndex + 1];
    final requiredPlayers = nextStage.isGroupStage
        ? nextStage.groupSizes.fold<int>(0, (sum, size) => sum + size)
        : nextStage.knockoutParticipantCount ?? availablePlayers;
    return requiredPlayers.clamp(1, availablePlayers).toInt();
  }

  int _participantCountForRunStage(TournamentRunStage stage) {
    if (stage is KnockoutTournamentRunStage) {
      if (stage.isKratzer) return stage.participants.length;
      if (stage.rounds.isEmpty) {
        return 0;
      }
      return stage.rounds.first.fold<int>(
        0,
        (sum, match) =>
            sum +
            (match.homePlayer == null ? 0 : 1) +
            (match.awayPlayer == null ? 0 : 1),
      );
    }
    if (stage is GroupTournamentRunStage) {
      return stage.groups.fold<int>(
        0,
        (sum, group) => sum + group.players.length,
      );
    }
    return 0;
  }

  List<TournamentPlayer> _advancingPlayersFromStage(TournamentRunStage stage) {
    final eligible = _advancingPlayersIncludingWithdrawn(stage)
        .where(
          (p) => PlayerWithdrawalService.policy(widget.tournament, p) == null,
        )
        .toList();
    if (stage is KnockoutTournamentRunStage && stage.isQualificationPlayoff) {
      final qualified = stage.qualificationPlayoffQualifiedPlayers
          .where(
            (player) =>
                PlayerWithdrawalService.policy(widget.tournament, player) ==
                null,
          )
          .toList();
      final playoffRanking = eligible
          .where(
            (player) =>
                !stage.qualificationPlayoffQualifiedPlayers.contains(player),
          )
          .toList();
      return [
        ...qualified,
        ...const KnockoutAdvancementPolicy().limitAdvancingPlayers(
          playoffRanking,
          _knockoutAdvancingCount(stage),
        ),
      ];
    }
    return stage is KnockoutTournamentRunStage
        ? const KnockoutAdvancementPolicy().limitAdvancingPlayers(
            eligible,
            _knockoutAdvancingCount(stage),
          )
        : eligible;
  }

  int? _knockoutAdvancingCount(KnockoutTournamentRunStage stage) {
    final index = widget.tournament.runStages.indexOf(stage);
    if (index < 0 || index >= widget.tournament.stages.length) return null;
    return widget.tournament.stages[index].knockoutAdvancingCount;
  }

  List<TournamentPlayer> _advancingPlayersIncludingWithdrawn(
    TournamentRunStage stage,
  ) {
    if (stage is GroupTournamentRunStage) {
      return _advancingPlayersFromGroupStage(stage);
    }

    if (stage is KnockoutTournamentRunStage) {
      if (stage.isQualificationPlayoff) {
        return [
          ...stage.qualificationPlayoffQualifiedPlayers,
          ..._knockoutRanking(
            stage.rounds,
            stage.placementMatches,
            fallbackPlayers: stage.participants,
          ),
        ];
      }
      if (stage.isKratzer) {
        return const KratzerEngine().activePlayers(
          players: stage.participants,
          completedMatches: stage.matches,
          lives: stage.eliminationLossLimit,
        );
      }
      if (stage.eliminationLossLimit > 1) {
        return _multiEliminationRanking(
          stage.rounds,
          stage.eliminationLossLimit,
          fallbackPlayers: const [],
          finalEndsTournament: stage.finalEndsTournament,
          placementMatches: stage.placementMatches,
        );
      }
      return _knockoutRanking(
        stage.rounds,
        stage.placementMatches,
        fallbackPlayers: const [],
      );
    }

    return const [];
  }

  TournamentRunStage _stageForView(int stageIndex) {
    if (stageIndex <= _activeStageIndex) {
      return widget.tournament.runStages[stageIndex];
    }

    final sourceStage = widget.tournament.runStages[_activeStageIndex];
    var incomingPlayers = _advancingPlayersFromStage(sourceStage);
    late TournamentRunStage previewStage;

    for (
      var index = _activeStageIndex + 1;
      index <= stageIndex && index < widget.tournament.stages.length;
      index++
    ) {
      if (index == _activeStageIndex + 1) {
        previewStage =
            const GroupStagePreviewService().buildNextStage(
              tournament: widget.tournament,
              sourceStageIndex: _activeStageIndex,
              runtime: ProductionTournamentRuntime(widget.tournament),
            ) ??
            _buildRunStageFromPlayers(
              widget.tournament.stages[index],
              incomingPlayers,
            );
      } else {
        previewStage = _buildRunStageFromPlayers(
          widget.tournament.stages[index],
          incomingPlayers,
        );
      }
      if (index < stageIndex) {
        incomingPlayers = _advancingPlayersFromStage(previewStage);
      }
    }

    return previewStage;
  }

  List<TournamentPlayer> _advancingPlayersFromGroupStage(
    GroupTournamentRunStage stage,
  ) {
    if (stage.groups.any(
      (group) => _isEliminationGroupPlayType(group.playType),
    )) {
      return _advancingPlayersFromMixedGroups(stage);
    }

    final plan = stage.qualificationPlan;
    if (plan == null) {
      return [
        for (final group in stage.groups)
          for (final standing in _standingsFor(group, stage.tieBreakers))
            standing.player,
      ];
    }

    final advancingPlayers = <TournamentPlayer>[];
    final extraCandidates = <BestOfCandidate>[];

    for (var groupIndex = 0; groupIndex < stage.groups.length; groupIndex++) {
      final groupNumber = groupIndex + 1;
      final standings = _standingsFor(
        stage.groups[groupIndex],
        stage.tieBreakers,
      );

      final fixedForGroup = groupIndex < plan.fixedByGroup.length
          ? plan.fixedByGroup[groupIndex]
          : plan.fixedPerGroup;
      advancingPlayers.addAll(
        standings.take(fixedForGroup).map((standing) => standing.player),
      );

      final extraIndex = plan.extraRank - 1;
      if (plan.extraGroups.contains(groupNumber) &&
          extraIndex >= 0 &&
          extraIndex < standings.length) {
        extraCandidates.add(
          BestOfCandidate(
            groupName: stage.groups[groupIndex].name,
            groupNumber: groupNumber,
            place: plan.extraRank,
            standing: standings[extraIndex],
            buchholz: stage.groups[groupIndex].playType == 'swiss'
                ? SwissEngine.buchholz(
                    stage.groups[groupIndex],
                    standings[extraIndex].player,
                    standings,
                  )
                : 0,
            medianBuchholz: stage.groups[groupIndex].playType == 'swiss'
                ? SwissEngine.medianBuchholz(
                    stage.groups[groupIndex],
                    standings[extraIndex].player,
                    standings,
                  )
                : 0,
            tieResolutionSeed: stage.groups[groupIndex].tieResolutionSeed,
          ),
        );
      }
    }

    extraCandidates.sort((a, b) => _compareBestOfCandidates(stage, a, b));
    advancingPlayers.addAll(
      extraCandidates
          .take(plan.extraCount)
          .map((candidate) => candidate.standing.player),
    );

    return advancingPlayers;
  }

  List<TournamentPlayer> _qualificationPlayoffPlayers(
    GroupTournamentRunStage stage,
  ) {
    final plan = stage.qualificationPlan;
    if (plan == null || plan.playoffCandidateCount < 2) {
      return const [];
    }
    final candidates = <QualificationPlayoffCandidate<TournamentPlayer>>[];
    for (var groupIndex = 0; groupIndex < stage.groups.length; groupIndex++) {
      final groupNumber = groupIndex + 1;
      final standings = _standingsFor(
        stage.groups[groupIndex],
        stage.tieBreakers,
      );
      for (var place = 1; place <= standings.length; place++) {
        if (plan.statusFor(groupNumber, place) ==
            QualificationPlaceStatus.playoff) {
          candidates.add(
            QualificationPlayoffCandidate(
              groupNumber: groupNumber,
              place: place,
              value: standings[place - 1].player,
            ),
          );
        }
      }
    }
    return [
      for (final candidate
          in const QualificationPlayoffPairingEngine().orderCandidates(
            candidates,
          ))
        candidate.value,
    ];
  }

  TournamentStage _qualificationPlayoffStageConfig(
    GroupTournamentRunStage source,
    int qualifiedParticipantCount,
    int playoffParticipantCount,
  ) {
    final sourceIndex = widget.tournament.runStages.indexOf(source);
    final gameFormat =
        sourceIndex >= 0 && sourceIndex < widget.tournament.stages.length
        ? widget.tournament.stages[sourceIndex].gameFormat
        : const TournamentGameFormat();
    return const QualificationPlayoffPairingEngine().buildStageConfig(
      qualifiedParticipantCount: qualifiedParticipantCount,
      playoffParticipantCount: playoffParticipantCount,
      playoffWinnerCount:
          source.qualificationPlan?.playoffWinnerCount ??
          playoffParticipantCount ~/ 2,
      gameFormat: gameFormat,
    );
  }

  List<TournamentPlayer> _advancingPlayersFromMixedGroups(
    GroupTournamentRunStage stage,
  ) {
    final plan = stage.qualificationPlan;
    if (plan == null) {
      return [
        for (final group in stage.groups)
          ..._orderedPlayersForGroup(stage, group),
      ];
    }

    final advancingPlayers = <TournamentPlayer>[];
    final extraCandidates = <TournamentPlayer>[];

    for (var groupIndex = 0; groupIndex < stage.groups.length; groupIndex++) {
      final groupNumber = groupIndex + 1;
      final ranking = _orderedPlayersForGroup(stage, stage.groups[groupIndex]);

      final fixedForGroup = groupIndex < plan.fixedByGroup.length
          ? plan.fixedByGroup[groupIndex]
          : plan.fixedPerGroup;
      advancingPlayers.addAll(ranking.take(fixedForGroup));

      final extraIndex = plan.extraRank - 1;
      if (plan.extraGroups.contains(groupNumber) &&
          extraIndex >= 0 &&
          extraIndex < ranking.length) {
        extraCandidates.add(ranking[extraIndex]);
      }
    }

    advancingPlayers.addAll(extraCandidates.take(plan.extraCount));
    return advancingPlayers;
  }

  List<TournamentPlayer> _orderedPlayersForGroup(
    GroupTournamentRunStage stage,
    TournamentGroup group,
  ) {
    if (_isEliminationGroupPlayType(group.playType)) {
      return _miniKnockoutRankingForGroup(group);
    }

    return _standingsFor(
      group,
      stage.tieBreakers,
    ).map((standing) => standing.player).toList();
  }

  List<TournamentPlayer> _miniKnockoutRankingForGroup(TournamentGroup group) {
    if (group.eliminationLossLimit > 1) {
      return _multiEliminationRanking(
        group.knockoutRounds,
        group.eliminationLossLimit,
        fallbackPlayers: group.players,
        finalEndsTournament: group.finalEndsTournament,
      );
    }

    return _knockoutRanking(
      group.knockoutRounds,
      group.placementMatches,
      fallbackPlayers: group.players,
    );
  }

  List<TournamentPlayer> _multiEliminationRanking(
    List<List<GroupMatch>> rounds,
    int lossLimit, {
    bool finalEndsTournament = false,
    required List<TournamentPlayer> fallbackPlayers,
    List<GroupMatch> placementMatches = const [],
  }) {
    final players = _playersInEliminationRounds(rounds);
    final losses = _lossCountsForElimination(rounds);
    final lastResolvedRound = <String, int>{};
    for (final round in rounds) {
      for (final match in round.where((match) => match.hasResult)) {
        final loser = match.loser;
        final winner = match.winner;
        if (loser != null) {
          lastResolvedRound[loser.name] = match.round;
        }
        if (winner != null) {
          lastResolvedRound[winner.name] = match.round;
        }
      }
    }

    final ranked = [...players];
    ranked.sort((a, b) {
      if (finalEndsTournament &&
          rounds.isNotEmpty &&
          rounds.last.length == 1 &&
          rounds.last.single.hasResult &&
          (rounds.last.single.label == _doubleGrandFinalLabel ||
              rounds.last.single.label == _tripleFinalLabel)) {
        final finalMatch = rounds.last.single;
        if (a.name == finalMatch.winner?.name) return -1;
        if (b.name == finalMatch.winner?.name) return 1;
        if (a.name == finalMatch.loser?.name) return -1;
        if (b.name == finalMatch.loser?.name) return 1;
      }
      final aLosses = losses[a.name] ?? 0;
      final bLosses = losses[b.name] ?? 0;
      final lossCompare = aLosses.compareTo(bLosses);
      if (lossCompare != 0) {
        return lossCompare;
      }

      final roundCompare = (lastResolvedRound[b.name] ?? 0).compareTo(
        lastResolvedRound[a.name] ?? 0,
      );
      if (roundCompare != 0) {
        return roundCompare;
      }

      return a.name.compareTo(b.name);
    });

    for (final player in fallbackPlayers) {
      if (!ranked.any((entry) => entry.name == player.name)) {
        ranked.add(player);
      }
    }

    return PlacementEngine.applyRanking(ranked, placementMatches);
  }

  List<TournamentPlayer> _knockoutRanking(
    List<List<GroupMatch>> rounds,
    List<GroupMatch> placementMatches, {
    required List<TournamentPlayer> fallbackPlayers,
  }) {
    final rankedPlayers = <TournamentPlayer>[];

    void addPlayer(TournamentPlayer? player) {
      if (player == null) {
        return;
      }
      if (rankedPlayers.any((ranked) => ranked.name == player.name)) {
        return;
      }
      rankedPlayers.add(player);
    }

    if (rounds.isNotEmpty) {
      final isTruncatedQualificationRound = rounds.last.length > 1;
      if (isTruncatedQualificationRound) {
        for (final match in rounds.last) {
          addPlayer(match.winner);
        }
      } else {
        addPlayer(rounds.last.first.winner);
        addPlayer(rounds.last.first.loser);
      }

      final thirdPlaceMatches = placementMatches
          .where((match) => match.label == 'Spiel um Platz 3')
          .toList();
      if (thirdPlaceMatches.isNotEmpty) {
        addPlayer(thirdPlaceMatches.first.winner);
        addPlayer(thirdPlaceMatches.first.loser);
      } else if (rounds.length >= 2) {
        for (final match in rounds[rounds.length - 2]) {
          addPlayer(match.loser);
        }
      }

      final fifthPlaceMatches = placementMatches
          .where((match) => match.label == 'Spiel um Platz 5')
          .toList();
      if (fifthPlaceMatches.isNotEmpty) {
        addPlayer(fifthPlaceMatches.first.winner);
        addPlayer(fifthPlaceMatches.first.loser);
      }

      final seventhPlaceMatches = placementMatches
          .where((match) => match.label == 'Spiel um Platz 7')
          .toList();
      if (seventhPlaceMatches.isNotEmpty) {
        addPlayer(seventhPlaceMatches.first.winner);
        addPlayer(seventhPlaceMatches.first.loser);
      }

      for (var roundIndex = rounds.length - 1; roundIndex >= 0; roundIndex--) {
        for (final match in rounds[roundIndex]) {
          addPlayer(match.loser);
        }
      }
    }

    for (final player in fallbackPlayers) {
      addPlayer(player);
    }

    return PlacementEngine.applyRanking(rankedPlayers, placementMatches);
  }

  TournamentRunStage _buildRunStageFromPlayers(
    TournamentStage stage,
    List<TournamentPlayer> players,
  ) {
    if (stage.type == 'qualification_playoff') {
      final fixedCount = (stage.qualifiedParticipantCount ?? 0)
          .clamp(0, players.length)
          .toInt();
      final qualifiedPlayers = players.take(fixedCount).toList();
      final participantCount = (stage.knockoutParticipantCount ?? 0)
          .clamp(0, players.length - fixedCount)
          .toInt();
      final participants = players
          .skip(fixedCount)
          .take(participantCount)
          .toList();
      final winnerCount = (stage.knockoutAdvancingCount ?? 0)
          .clamp(0, participants.length)
          .toInt();
      final participantSet = participants.toSet();
      final priorMatchups = <String>{
        for (final source
            in widget.tournament.runStages.whereType<GroupTournamentRunStage>())
          for (final group in source.groups)
            for (final match in group.matches)
              if (match.countsForStatistics &&
                  !match.isDecider &&
                  match.hasResult &&
                  match.homePlayer != null &&
                  match.awayPlayer != null &&
                  participantSet.contains(match.homePlayer) &&
                  participantSet.contains(match.awayPlayer))
                QualificationPlayoffBracketEngine.matchupKey(
                  match.homePlayer!,
                  match.awayPlayer!,
                ),
      };
      final rounds = const QualificationPlayoffBracketEngine().buildRounds(
        seededPlayers: participants,
        advancingCount: winnerCount,
        priorMatchups: priorMatchups,
      );
      return KnockoutTournamentRunStage(
        name: stage.name,
        rounds: rounds,
        eliminationLossLimit: 1,
        finalEndsTournament: false,
        isQualificationPlayoff: true,
        qualificationPlayoffQualifiedPlayers: qualifiedPlayers,
        participants: participants,
      );
    }
    if (stage.type == 'kratzer') {
      final participantCount = stage.knockoutParticipantCount == null
          ? players.length
          : stage.knockoutParticipantCount!.clamp(0, players.length).toInt();
      final participants = List<TournamentPlayer>.unmodifiable(
        players.take(participantCount),
      );
      final availableBoards = [
        for (var board = 1; board <= widget.tournament.boardCount; board++)
          if (!widget.tournament.blockedBoards.contains(board)) board,
      ];
      final engine = const KratzerEngine();
      final activeParticipants = engine.activePlayers(
        players: participants,
        completedMatches: const [],
        lives: stage.lossLimit,
      );
      final eliminatedParticipants = participants
          .where((player) => !activeParticipants.contains(player))
          .toList();
      final assignments = engine.assignRound(
        players: activeParticipants,
        eliminatedFillers: eliminatedParticipants,
        availableBoards: availableBoards,
        round: 1,
        playersPerBoard: stage.kratzerPlayersPerBoard,
        preferSameScratchCount: stage.kratzerPreferSameScratchCount,
        avoidRepeatedEncounters: stage.kratzerAvoidRepeatedEncounters,
      );
      return KnockoutTournamentRunStage(
        name: stage.name,
        rounds: [
          [
            for (final assignment in assignments)
              GroupMatch(
                players: assignment.players,
                scratchEligiblePlayers: assignment.scratchEligiblePlayers,
                isKratzer: true,
                round: 1,
                boardNumber: assignment.boardNumber,
              ),
          ],
        ],
        eliminationLossLimit: stage.lossLimit,
        finalEndsTournament: false,
        isKratzer: true,
        kratzerPlayersPerBoard: stage.kratzerPlayersPerBoard,
        kratzerPreferSameScratchCount: stage.kratzerPreferSameScratchCount,
        kratzerPlayUntilElimination: stage.kratzerPlayUntilElimination,
        kratzerAvoidRepeatedEncounters: stage.kratzerAvoidRepeatedEncounters,
        kratzerLifeDisplayStyle: stage.kratzerLifeDisplayStyle,
        kratzerTieBehavior: stage.kratzerTieBehavior,
        kratzerBonusLifeFor180: stage.kratzerBonusLifeFor180,
        kratzerBonusLifeForHighFinish: stage.kratzerBonusLifeForHighFinish,
        kratzerHandicapsEnabled: stage.kratzerHandicapsEnabled,
        kratzerHandicaps: stage.kratzerHandicaps,
        kratzerHandicapAssignments: stage.kratzerHandicapAssignments,
        participants: participants,
      );
    }
    if (_isKnockoutStageType(stage.type)) {
      final participantCount = stage.knockoutParticipantCount == null
          ? players.length
          : stage.knockoutParticipantCount!.clamp(0, players.length).toInt();
      final participants = players.take(participantCount).toList();
      var slots = stage.knockoutSlotOrder;
      final stageIndex = widget.tournament.stages.indexOf(stage);
      if (stage.knockoutSeedingMode == 'cross' &&
          !stage.knockoutDrawOnStart &&
          stageIndex > 0 &&
          stageIndex - 1 < widget.tournament.runStages.length) {
        final source = widget.tournament.runStages[stageIndex - 1];
        if (source is GroupTournamentRunStage &&
            source.groups.every(
              (group) => !_isEliminationGroupPlayType(group.playType),
            )) {
          final candidates = <BestOfCandidate>[];
          for (var index = 0; index < source.groups.length; index++) {
            final standings = _standingsFor(
              source.groups[index],
              source.tieBreakers,
            );
            for (var place = 0; place < standings.length; place++) {
              candidates.add(
                BestOfCandidate(
                  groupName: source.groups[index].name,
                  groupNumber: index + 1,
                  place: place + 1,
                  standing: standings[place],
                  buchholz: source.groups[index].playType == 'swiss'
                      ? SwissEngine.buchholz(
                          source.groups[index],
                          standings[place].player,
                          standings,
                        )
                      : 0,
                  medianBuchholz: source.groups[index].playType == 'swiss'
                      ? SwissEngine.medianBuchholz(
                          source.groups[index],
                          standings[place].player,
                          standings,
                        )
                      : 0,
                  tieResolutionSeed: source.groups[index].tieResolutionSeed,
                ),
              );
            }
          }
          final defaultSlots = [
            for (final seed in _seedOrderForSize(
              _nextPowerOfTwo(participants.length),
            ))
              seed <= participants.length ? seed : null,
          ];
          slots = const GroupByeSeeding().assign(
            drawKey: '${widget.tournament.id}:group-byes:$stageIndex',
            slots: slots.isEmpty ? defaultSlots : slots,
            players: participants,
            candidates: candidates,
            tieBreakers: source.tieBreakers,
          );
        }
      }
      final lossLimit = stage.lossLimit;
      final rounds = lossLimit == 1
          ? _buildKnockoutRoundsForPlayers(participants, slotOrder: slots)
          : lossLimit == 2
          ? _buildDoubleEliminationRoundsForPlayers(
              participants,
              slotOrder: slots,
            )
          : _buildTripleEliminationRoundsForPlayers(
              participants,
              lossLimit: lossLimit,
              slotOrder: slots,
            );
      final placementMatches = lossLimit == 1
          ? stage.placementPlaces.isEmpty
                ? _buildPlacementMatchesForPlayers(participants.length, 1)
                : PlacementEngine.build(
                    rounds,
                    stage.placementPlaces.where(
                      (place) => place < participants.length,
                    ),
                  )
          : lossLimit == 2
          ? PlacementEngine.buildDoubleElimination(
              rounds,
              stage.placementPlaces.where(
                (place) => place < participants.length,
              ),
            )
          : lossLimit >= 3
          ? PlacementEngine.buildTripleElimination(
              rounds,
              stage.placementPlaces.where(
                (place) => place < participants.length,
              ),
              lossLimit: lossLimit,
            )
          : const <GroupMatch>[];
      return KnockoutTournamentRunStage(
        name: stage.name,
        rounds: rounds,
        placementMatches: placementMatches,
        eliminationLossLimit: lossLimit,
        finalEndsTournament: stage.finalEndsTournament,
      );
    }

    final groupParticipantCount = stage.groupSizes.fold<int>(
      0,
      (sum, size) => sum + size,
    );
    final groupPlayers = players.take(groupParticipantCount).toList();

    return GroupTournamentRunStage(
      name: stage.name,
      groupPlayType: stage.groupPlayType,
      groups: _buildTournamentGroupsForPlayers(
        stage,
        groupPlayers,
        requiredRankForGroup: _requiredRankForStageGroup,
      ),
      qualificationPlan: _qualificationPlanForStage(stage),
      tieBreakers: stage.groupTieBreakers,
      allowTieBreakDeciders: stage.allowGroupTieBreakDeciders,
      tieBreakGameFormat: stage.tieBreakGameFormat,
    );
  }

  void _advanceKratzerRound(KnockoutTournamentRunStage stage) {
    if (!stage.isKratzer || stage.rounds.isEmpty) return;
    if (stage.kratzerPlayUntilElimination) {
      _advanceKratzerGroups(stage);
      return;
    }
    final lastRound = stage.rounds.last;
    if (lastRound.isNotEmpty && !lastRound.every((match) => match.isResolved)) {
      return;
    }
    _continueKratzerRoundAdvance(stage, lastRound);
  }

  void _advanceKratzerGroups(KnockoutTournamentRunStage stage) {
    final engine = const KratzerEngine();
    final activePlayers = engine
        .activePlayers(
          players: stage.participants,
          completedMatches: stage.matches,
          lives: stage.eliminationLossLimit,
        )
        .toSet();
    if (activePlayers.length <= 1) return;

    final plan = engine.planGroupAdvance(
      matchHistory: stage.matches,
      activePlayers: activePlayers,
      nextRound: stage.rounds.length + 1,
    );
    if (plan.latestMatches.isEmpty) {
      _continueKratzerRoundAdvance(stage, stage.rounds.last);
      return;
    }
    if (plan.continuations.isNotEmpty ||
        plan.hasEliminatedGroup ||
        plan.shouldPairNewGroups) {
      _continueKratzerRoundAdvance(stage, plan.latestMatches);
    }
  }

  Future<void> _createKratzerEncounters({bool automaticOnly = false}) async {
    if (_savingKratzerHandicapSettings) return;
    final stageIndex = _activeStageIndex;
    if (stageIndex >= widget.tournament.runStages.length) return;
    final current = widget.tournament.runStages[stageIndex];
    if (current is! KnockoutTournamentRunStage ||
        !current.isKratzer ||
        _completedStageIndexes.contains(stageIndex)) {
      return;
    }

    final engine = const KratzerEngine();
    final activePlayers = engine.activePlayers(
      players: current.participants,
      completedMatches: current.matches,
      lives: current.eliminationLossLimit,
    );
    final runningMatches = current.matches
        .where((match) => match.startedAt != null && !match.isResolved)
        .toList();
    final busyPlayers = runningMatches.expand((match) => match.players).toSet();
    final freePlayers = activePlayers
        .where((player) => !busyPlayers.contains(player))
        .toList();
    final runningBoards = runningMatches
        .map((match) => match.boardNumber)
        .whereType<int>()
        .toSet();
    final availableBoards = [
      for (var board = 1; board <= widget.tournament.boardCount; board++)
        if (!widget.tournament.blockedBoards.contains(board) &&
            !runningBoards.contains(board))
          board,
    ];
    if (freePlayers.length < 2 || availableBoards.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Aktuell sind nicht genug freie Spieler oder Boards verfügbar.',
          ),
        ),
      );
      return;
    }

    final selection = automaticOnly
        ? (automatic: true, assignments: <int, List<TournamentPlayer>>{})
        : await showDialog<
            ({bool automatic, Map<int, List<TournamentPlayer>> assignments})
          >(
            context: context,
            builder: (context) {
              final selected = <int, Set<TournamentPlayer>>{
                for (final board in availableBoards)
                  board: <TournamentPlayer>{},
              };
              return StatefulBuilder(
                builder: (context, setDialogState) => AlertDialog(
                  title: const Text('Neue Kratzer-Begegnungen'),
                  content: SizedBox(
                    width: 640,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(context).height * 0.62,
                      ),
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Freie Teilnehmer: ${freePlayers.length}. Wähle je Board 2 bis 6 Spieler; eine Person kann nur auf einem Board stehen.',
                            ),
                            for (final board in availableBoards) ...[
                              const Divider(),
                              Text(
                                widget.tournament.boardDisplayName(board),
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              for (final player in freePlayers)
                                CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: Text(player.name),
                                  value: selected[board]!.contains(player),
                                  onChanged: (checked) {
                                    setDialogState(() {
                                      if (checked == true) {
                                        for (final group in selected.values) {
                                          group.remove(player);
                                        }
                                        selected[board]!.add(player);
                                      } else {
                                        selected[board]!.remove(player);
                                      }
                                    });
                                  },
                                ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Abbrechen'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.pop(context, (
                        automatic: true,
                        assignments: <int, List<TournamentPlayer>>{},
                      )),
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('Automatisch paaren'),
                    ),
                    FilledButton(
                      onPressed:
                          selected.values.any(
                                (players) =>
                                    players.isNotEmpty &&
                                    (players.length < 2 || players.length > 6),
                              ) ||
                              selected.values.every(
                                (players) => players.isEmpty,
                              )
                          ? null
                          : () => Navigator.pop(context, (
                              automatic: false,
                              assignments: {
                                for (final entry in selected.entries)
                                  if (entry.value.isNotEmpty)
                                    entry.key: entry.value.toList(),
                              },
                            )),
                      child: const Text('Begegnungen erstellen'),
                    ),
                  ],
                ),
              );
            },
          );
    if (selection == null || !mounted) return;

    final previousMatches = current.rounds.expand((round) => round).toList();
    final latestRound = previousMatches.isEmpty
        ? 0
        : previousMatches
              .map((match) => match.round)
              .reduce((left, right) => left > right ? left : right);
    final currentRound = latestRound == 0
        ? 1
        : current.rounds.isNotEmpty &&
              current.rounds.last.any((match) => !match.isResolved)
        ? latestRound
        : latestRound + 1;
    final assignments = selection.automatic
        ? engine.assignRound(
            players: freePlayers,
            availableBoards: availableBoards,
            round: currentRound,
            playersPerBoard: current.kratzerPlayersPerBoard,
            preferSameScratchCount: current.kratzerPreferSameScratchCount,
            avoidRepeatedEncounters: current.kratzerAvoidRepeatedEncounters,
            completedMatches: current.matches,
          )
        : [
            for (final entry in selection.assignments.entries)
              KratzerRoundAssignment(
                players: List.unmodifiable(entry.value),
                scratchEligiblePlayers: List.unmodifiable(entry.value),
                boardNumber: entry.key,
              ),
          ];
    if (assignments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Es konnten keine gültigen Begegnungen erstellt werden. Für automatische Kratzer-Paarungen werden mindestens zwei freie Spieler benötigt.',
          ),
        ),
      );
      return;
    }

    final previous = current;
    final rounds = [
      for (final round in current.rounds)
        round
            .where((match) => match.isResolved || match.startedAt != null)
            .toList(),
    ]..removeWhere((round) => round.isEmpty);
    final matches = [
      for (final assignment in assignments)
        GroupMatch(
          players: assignment.players,
          scratchEligiblePlayers: assignment.scratchEligiblePlayers,
          isKratzer: true,
          round: currentRound,
          boardNumber: assignment.boardNumber,
        ),
    ];
    if (current.matches.length + matches.length >
        KratzerEngine.maximumMatchesPerPhase) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Eine Kratzer-Phase darf höchstens 500 Begegnungen enthalten.',
          ),
        ),
      );
      return;
    }
    if (rounds.isNotEmpty && rounds.last.any((match) => !match.isResolved)) {
      rounds.last.addAll(matches);
    } else {
      rounds.add(matches);
    }
    final updated = _copyKratzerRunStage(current, rounds: rounds);
    setState(() {
      _savingKratzerHandicapSettings = true;
      widget.tournament.runStages[stageIndex] = updated;
      widget.tournament.addActivity(
        'kratzer_encounters_created',
        'Neue Kratzer-Begegnungen erstellt: ${matches.map((match) => match.participantLabel).join('; ')}',
      );
    });
    try {
      await _runController.saveProgress(
        tournament: widget.tournament,
        activeStageIndex: _activeStageIndex,
        completedStageIndexes: _completedStageIndexes,
      );
      if (mounted) {
        setState(() => _savingKratzerHandicapSettings = false);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _savingKratzerHandicapSettings = false;
        widget.tournament.runStages[stageIndex] = previous;
        widget.tournament.activityLog.removeLast();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Begegnungen konnten nicht gespeichert werden: $error'),
        ),
      );
    }
  }

  Future<void> _adjustKratzerScratches(
    KnockoutTournamentRunStage stage,
    TournamentPlayer player,
    int adjustment,
  ) async {
    if (_savingKratzerHandicapSettings ||
        _completedStageIndexes.contains(_activeStageIndex)) {
      return;
    }
    if (stage.matches.length >= KratzerEngine.maximumMatchesPerPhase) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Eine Kratzer-Phase darf höchstens 500 Begegnungen enthalten.',
          ),
        ),
      );
      return;
    }
    if (adjustment > 0 && stage.livesRemainingFor(player) <= 0) return;
    if (adjustment < 0 && stage.scratchesFor(player) <= 0) return;
    final stageIndex = _activeStageIndex;
    final previous = stage;
    final entry = GroupMatch(
      players: [player],
      scratchEligiblePlayers: [player],
      isKratzer: true,
      round: stage.rounds.isEmpty || stage.rounds.last.isEmpty
          ? 1
          : stage.rounds.last.first.round,
      manualScratchAdjustment: adjustment,
      finishedAt: DateTime.now(),
    );
    final updated = _copyKratzerRunStage(
      stage,
      rounds: stage.rounds,
      administrativeMatches: [...stage.administrativeMatches, entry],
    );
    final adjustmentLabel = adjustment > 0 ? 'hinzugefügt' : 'entfernt';
    setState(() {
      _savingKratzerHandicapSettings = true;
      widget.tournament.runStages[stageIndex] = updated;
      widget.tournament.addActivity(
        'kratzer_scratch_adjusted',
        'Kratzer-Verwaltung: ${player.name}: '
            '${adjustment.abs()} Kratzer $adjustmentLabel',
      );
    });
    try {
      await _runController.saveProgress(
        tournament: widget.tournament,
        activeStageIndex: _activeStageIndex,
        completedStageIndexes: _completedStageIndexes,
      );
      if (mounted) {
        setState(() => _savingKratzerHandicapSettings = false);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _savingKratzerHandicapSettings = false;
        widget.tournament.runStages[stageIndex] = previous;
        widget.tournament.activityLog.removeLast();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Kratzeränderung konnte nicht gespeichert werden: $error',
          ),
        ),
      );
    }
  }

  KnockoutTournamentRunStage _copyKratzerRunStage(
    KnockoutTournamentRunStage stage, {
    required List<List<GroupMatch>> rounds,
    List<GroupMatch>? administrativeMatches,
    List<TournamentPlayer>? participants,
  }) => KnockoutTournamentRunStage(
    name: stage.name,
    rounds: rounds,
    placementMatches: stage.placementMatches,
    administrativeMatches: administrativeMatches ?? stage.administrativeMatches,
    eliminationLossLimit: stage.eliminationLossLimit,
    finalEndsTournament: stage.finalEndsTournament,
    isKratzer: stage.isKratzer,
    kratzerPlayersPerBoard: stage.kratzerPlayersPerBoard,
    kratzerPreferSameScratchCount: stage.kratzerPreferSameScratchCount,
    kratzerPlayUntilElimination: stage.kratzerPlayUntilElimination,
    kratzerAvoidRepeatedEncounters: stage.kratzerAvoidRepeatedEncounters,
    kratzerLifeDisplayStyle: stage.kratzerLifeDisplayStyle,
    kratzerTieBehavior: stage.kratzerTieBehavior,
    kratzerBonusLifeFor180: stage.kratzerBonusLifeFor180,
    kratzerBonusLifeForHighFinish: stage.kratzerBonusLifeForHighFinish,
    kratzerHandicapsEnabled: stage.kratzerHandicapsEnabled,
    kratzerHandicaps: stage.kratzerHandicaps,
    kratzerHandicapAssignments: stage.kratzerHandicapAssignments,
    participants: participants ?? stage.participants,
  );
  void _continueKratzerRoundAdvance(
    KnockoutTournamentRunStage stage,
    List<GroupMatch> lastRound,
  ) {
    final engine = const KratzerEngine();
    final active = engine.activePlayers(
      players: stage.participants,
      completedMatches: stage.matches,
      lives: stage.eliminationLossLimit,
    );
    if (active.length <= 1) return;
    final eliminated = stage.participants
        .where((player) => !active.contains(player))
        .toList();
    final availableBoards = [
      for (var board = 1; board <= widget.tournament.boardCount; board++)
        if (!widget.tournament.blockedBoards.contains(board)) board,
    ];
    final assignments = engine.assignNextRound(
      activePlayers: active,
      eliminatedPlayers: eliminated,
      availableBoards: availableBoards,
      round: stage.rounds.length + 1,
      previousRound: lastRound,
      completedMatches: stage.matches,
      playersPerBoard: stage.kratzerPlayersPerBoard,
      preferSameScratchCount: stage.kratzerPreferSameScratchCount,
      avoidRepeatedEncounters: stage.kratzerAvoidRepeatedEncounters,
      playUntilElimination: stage.kratzerPlayUntilElimination,
    );
    if (assignments.isEmpty) return;
    final nextRound = [
      for (final assignment in assignments)
        GroupMatch(
          players: assignment.players,
          scratchEligiblePlayers: assignment.scratchEligiblePlayers,
          isKratzer: true,
          round: stage.rounds.length + 1,
          boardNumber: assignment.boardNumber,
        ),
    ];
    if (stage.matches.length + nextRound.length >
        KratzerEngine.maximumMatchesPerPhase) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Eine Kratzer-Phase darf höchstens 500 Begegnungen enthalten.',
          ),
        ),
      );
      return;
    }
    if (lastRound.isEmpty) {
      stage.rounds[stage.rounds.length - 1] = nextRound;
    } else {
      stage.rounds.add(nextRound);
    }
  }

  QualificationPlan? _qualificationPlanForStage(TournamentStage stage) {
    if (stage.groupSizes.isEmpty || stage.qualifiedParticipantCount == null) {
      return null;
    }

    return const QualificationPlanEngine().build(
      groupSizes: stage.groupSizes,
      totalQualifiers: stage.qualifiedParticipantCount!,
      autoAdjust: stage.qualificationAutoAdjust,
      advancementPolicy: stage.qualificationAdvancementPolicy,
      fixedByGroup: stage.fixedQualifiersByGroup.isEmpty
          ? null
          : stage.fixedQualifiersByGroup,
      manualExtraRank: stage.extraQualifierRank,
      manualExtraCount: stage.extraQualifierCount,
      selectedExtraGroups: stage.qualifiersByGroup,
      placeStatuses: parseQualificationPlaceStatuses(
        stage.qualificationPlaceStatuses,
      ),
    );
  }

  int _requiredRankForStageGroup(TournamentStage stage, int groupIndex) {
    final plan = _qualificationPlanForStage(stage);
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

  Future<void> _applyPendingStartDrawForActiveStage() async {
    if (!mounted ||
        _isApplyingStartDraw ||
        _activeStageIndex >= widget.tournament.stages.length ||
        _activeStageIndex >= widget.tournament.runStages.length) {
      return;
    }

    final stageConfig = widget.tournament.stages[_activeStageIndex];
    if (!_stageNeedsStartDraw(stageConfig)) {
      return;
    }

    final runStage = widget.tournament.runStages[_activeStageIndex];
    if (_matchesForStage(runStage).any((match) => match.hasResult)) {
      return;
    }

    final incomingPlayers = _incomingPlayersForStage(_activeStageIndex);
    final participantCount = _drawParticipantCount(
      stageConfig,
      incomingPlayers,
    );
    if (participantCount < 2) {
      return;
    }

    _isApplyingStartDraw = true;
    final slotCount = stageConfig.isGroupStage
        ? participantCount
        : _drawBracketSize(stageConfig, participantCount);
    final slotOrder = List<int?>.generate(
      slotCount,
      (index) => index < participantCount ? index + 1 : null,
    )..shuffle(Random());

    setState(() {
      final updatedStage = _copyStageWithStartDraw(stageConfig, slotOrder);
      widget.tournament.stages[_activeStageIndex] = updatedStage;
      widget.tournament.runStages[_activeStageIndex] =
          _buildRunStageFromPlayers(updatedStage, incomingPlayers);
      _advanceKnockoutWinners();
      _ensureGroupDeciders();
      _isApplyingStartDraw = false;
    });
    await _saveTournamentProgress();
  }

  bool _stageNeedsStartDraw(TournamentStage stage) {
    if (stage.isGroupStage) {
      return stage.groupDrawOnStart &&
          !stage.groupDrawCompleted &&
          stage.groupSlotOrder.isEmpty;
    }

    return _isKnockoutStageType(stage.type) &&
        (stage.knockoutSeedingMode == 'random' ||
            stage.knockoutSeedingMode == 'random_cross') &&
        stage.knockoutDrawOnStart &&
        stage.knockoutSlotOrder.isEmpty;
  }

  List<TournamentPlayer> _incomingPlayersForStage(int stageIndex) {
    if (stageIndex <= 0) {
      return List<TournamentPlayer>.from(widget.tournament.players);
    }

    return _advancingPlayersFromStage(
      widget.tournament.runStages[stageIndex - 1],
    );
  }

  int _drawParticipantCount(
    TournamentStage stage,
    List<TournamentPlayer> incomingPlayers,
  ) {
    if (stage.isGroupStage) {
      final groupParticipantCount = stage.groupSizes.fold<int>(
        0,
        (sum, size) => sum + size,
      );
      return groupParticipantCount.clamp(0, incomingPlayers.length).toInt();
    }

    final participantCount =
        stage.knockoutParticipantCount ?? incomingPlayers.length;
    return participantCount.clamp(0, incomingPlayers.length).toInt();
  }

  int _drawBracketSize(TournamentStage stage, int participantCount) {
    final storedBracketSize = stage.knockoutBracketSize;
    if (storedBracketSize != null && storedBracketSize == participantCount) {
      return storedBracketSize;
    }

    return _nextPowerOfTwo(participantCount);
  }

  TournamentStage _copyStageWithStartDraw(
    TournamentStage stage,
    List<int?> slotOrder,
  ) => stage.isGroupStage
      ? stage.copyWith(
          groupSlotOrder: List.unmodifiable(slotOrder),
          groupDrawCompleted: true,
        )
      : stage.copyWith(
          knockoutSlotOrder: List.unmodifiable(slotOrder),
          knockoutDrawOnStart: false,
        );

  Future<bool> _confirmAutomaticQualificationPlayoffFinal(
    int participantCount,
  ) async {
    final addFinal = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('qualification-playoff-missing-final-dialog'),
        title: const Text('Folgephase für Playoffs fehlt'),
        content: Text(
          'Die Playoffs ermitteln $participantCount Teilnehmende, aber es ist '
          'keine Folgephase geplant. Soll automatisch eine KO-Finalphase '
          'hinzugefügt werden?',
        ),
        actions: [
          TextButton(
            key: const ValueKey('qualification-playoff-cancel-final'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Zurück'),
          ),
          FilledButton(
            key: const ValueKey('qualification-playoff-add-final'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('KO-Finale hinzufügen'),
          ),
        ],
      ),
    );
    return addFinal == true;
  }

  TournamentStage _qualificationPlayoffFinalStageConfig(
    GroupTournamentRunStage source,
    int participantCount,
  ) {
    var bracketSize = 1;
    while (bracketSize < participantCount) {
      bracketSize *= 2;
    }
    return TournamentStage(
      name: 'KO-Finale',
      type: 'single_knockout',
      knockoutParticipantCount: participantCount,
      knockoutAdvancingCount: 1,
      knockoutBracketSize: bracketSize,
      knockoutByeCount: bracketSize - participantCount,
      knockoutLives: 1,
      finalEndsTournament: true,
      gameFormat: _gameFormatForRunStage(source),
    );
  }

  TournamentGameFormat _gameFormatForRunStage(GroupTournamentRunStage source) {
    final sourceIndex = widget.tournament.runStages.indexOf(source);
    if (sourceIndex >= 0 && sourceIndex < widget.tournament.stages.length) {
      return widget.tournament.stages[sourceIndex].gameFormat;
    }
    return source.tieBreakGameFormat;
  }

  Future<void> _completeCurrentStage({bool annulOpenMatches = false}) async {
    if (_simulation != null) return;
    var activeStage = widget.tournament.runStages[_activeStageIndex];
    if (!annulOpenMatches && activeStage is GroupTournamentRunStage) {
      final shouldContinue = await _resolveQualificationTie(activeStage);
      if (!shouldContinue || !mounted) return;
      activeStage = widget.tournament.runStages[_activeStageIndex];
    }
    final nextStageIndex = _activeStageIndex + 1;
    final hasNextStage = nextStageIndex < widget.tournament.runStages.length;
    final sourceGroupStage = activeStage is GroupTournamentRunStage
        ? activeStage
        : null;
    final playoffPlayers = sourceGroupStage == null
        ? const <TournamentPlayer>[]
        : _qualificationPlayoffPlayers(sourceGroupStage)
              .where(
                (player) =>
                    PlayerWithdrawalService.policy(widget.tournament, player) ==
                    null,
              )
              .toList();
    final shouldBuildPlayoffStage =
        sourceGroupStage != null &&
        playoffPlayers.length >= 2 &&
        playoffPlayers.length.isEven &&
        (sourceGroupStage.qualificationPlan?.playoffWinnerCount ?? 0) > 0;
    final configuredPlayoffCount =
        sourceGroupStage?.qualificationPlan?.playoffCandidateCount ?? 0;
    if (sourceGroupStage != null &&
        configuredPlayoffCount > 0 &&
        !shouldBuildPlayoffStage) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Die verbleibenden Playoff-Plätze lassen sich nach Rückzügen nicht '
            'paarweise besetzen. Passe die Weiterkommensregeln an, bevor du '
            'die Phase abschließt.',
          ),
        ),
      );
      return;
    }
    final hasExistingPlayoff =
        hasNextStage &&
        widget.tournament.stages[nextStageIndex].type ==
            'qualification_playoff';
    final hasConfiguredFinalAfterPlayoff =
        hasNextStage &&
        (!hasExistingPlayoff ||
            nextStageIndex + 1 < widget.tournament.runStages.length);
    final playoffQualifiedCount = sourceGroupStage == null
        ? 0
        : _advancingPlayersFromStage(sourceGroupStage).length +
              min(
                sourceGroupStage.qualificationPlan?.playoffWinnerCount ?? 0,
                playoffPlayers.length ~/ 2,
              ).toInt();
    final addFinalAfterPlayoff =
        shouldBuildPlayoffStage &&
        !hasConfiguredFinalAfterPlayoff &&
        playoffQualifiedCount > 1;
    if (addFinalAfterPlayoff) {
      final confirmed = await _confirmAutomaticQualificationPlayoffFinal(
        playoffQualifiedCount,
      );
      if (!confirmed || !mounted) return;
    }
    final hasPhaseAfterCompletion = hasNextStage || shouldBuildPlayoffStage;
    final insertPlayoffStage = shouldBuildPlayoffStage && !hasExistingPlayoff;
    List<
      ({
        GroupMatch match,
        bool isAnnulled,
        MatchOutcome outcome,
        String? outcomeWinnerParticipantId,
        int? homeLegs,
        int? homeSets,
        int? awayLegs,
        int? awaySets,
      })
    >?
    annulledSnapshot;
    if (activeStage is GroupTournamentRunStage &&
        GroupEndReviewService.shouldReviewCompletion(
          hasNextStage: hasPhaseAfterCompletion,
          tournament: widget.tournament,
          stage: activeStage,
        ) &&
        !GroupEndReviewService.isAcknowledged(
          widget.tournament,
          _activeStageIndex,
          activeStage,
        )) {
      if (annulOpenMatches) {
        annulledSnapshot = [];
        setState(() {
          for (final match in _matchesForStage(activeStage)) {
            if (!match.hasPlayers || match.isResolved) continue;
            annulledSnapshot!.add((
              match: match,
              isAnnulled: match.isAnnulled,
              outcome: match.matchOutcome,
              outcomeWinnerParticipantId: match.outcomeWinnerParticipantId,
              homeLegs: match.homeLegs,
              homeSets: match.homeSets,
              awayLegs: match.awayLegs,
              awaySets: match.awaySets,
            ));
            match.isAnnulled = true;
            match.matchOutcome = MatchOutcome.voided;
            match.homeLegs = null;
            match.homeSets = null;
            match.awaySets = null;
            match.awayLegs = null;
          }
          _advanceKnockoutWinners();
        });
      }

      final request = SecondScreenGroupEndReviewRequest.create(
        stageIndex: _activeStageIndex,
        reviewKey: GroupEndReviewService.key(_activeStageIndex, activeStage),
      );
      widget.tournament.secondScreenGroupEndReview = request;
      widget.tournament.updatedAt = DateTime.now();
      _groupEndReviewDialogOpen = true;
      _groupEndReviewRequestId = request.id;
      _groupEndReviewCancelledRemotely = false;
      _groupEndReviewConfirmedRemotely = false;
      await _saveTournamentProgress();
      if (!mounted) return;

      final confirmed = await GroupEndReviewDialog.show(
        context: context,
        tournament: widget.tournament,
        stageIndex: _activeStageIndex,
        stage: activeStage,
      );
      _groupEndReviewDialogOpen = false;
      _groupEndReviewRequestId = null;
      final remoteConfirmed = _groupEndReviewConfirmedRemotely;
      final cancelled = _groupEndReviewCancelledRemotely;
      _groupEndReviewConfirmedRemotely = false;
      _groupEndReviewCancelledRemotely = false;
      final proceed = confirmed == true || remoteConfirmed;
      if (!proceed || cancelled || !mounted) {
        if (annulledSnapshot != null) {
          setState(() {
            for (final snapshot in annulledSnapshot!) {
              snapshot.match
                ..isAnnulled = snapshot.isAnnulled
                ..matchOutcome = snapshot.outcome
                ..outcomeWinnerParticipantId =
                    snapshot.outcomeWinnerParticipantId
                ..homeLegs = snapshot.homeLegs
                ..homeSets = snapshot.homeSets
                ..awayLegs = snapshot.awayLegs
                ..awaySets = snapshot.awaySets;
            }
            _advanceKnockoutWinners();
          });
        }
        if (widget.tournament.secondScreenGroupEndReview?.id == request.id) {
          widget.tournament.secondScreenGroupEndReview = request.hide();
          widget.tournament.updatedAt = DateTime.now();
          await _saveTournamentProgress();
        }
        if (!mounted) return;
        setState(() {});
        return;
      }
      GroupEndReviewService.acknowledge(
        widget.tournament,
        _activeStageIndex,
        activeStage,
      );
      widget.tournament.secondScreenGroupEndReview = request.hide();
      widget.tournament.updatedAt = DateTime.now();
      await _saveTournamentProgress();
      if (!mounted) return;
      setState(() {});
    }
    final completedStageIndex = _activeStageIndex;
    final previousViewStageIndex = _viewStageIndex;
    final wasReopenedForCorrections = widget.tournament.reopenedForCorrections;
    if (!hasPhaseAfterCompletion && activeStage is KnockoutTournamentRunStage) {
      final outcome = await FinalRankingTieDialog.resolveBeforeFinish(
        context: context,
        tournament: widget.tournament,
        stageIndex: _activeStageIndex,
        stage: activeStage,
      );
      if (outcome == FinalTieResolutionOutcome.cancelled || !mounted) {
        if (annulledSnapshot != null) {
          setState(() {
            for (final snapshot in annulledSnapshot!) {
              snapshot.match
                ..isAnnulled = snapshot.isAnnulled
                ..matchOutcome = snapshot.outcome
                ..outcomeWinnerParticipantId =
                    snapshot.outcomeWinnerParticipantId
                ..homeLegs = snapshot.homeLegs
                ..homeSets = snapshot.homeSets
                ..awayLegs = snapshot.awayLegs
                ..awaySets = snapshot.awaySets;
            }
            _advanceKnockoutWinners();
          });
        }
        return;
      }
      if (outcome == FinalTieResolutionOutcome.scheduledDecider) {
        await _saveTournamentProgress();
        if (mounted) setState(() {});
        return;
      }
    }
    final advancingPlayers = hasPhaseAfterCompletion
        ? [
            ..._advancingPlayersFromStage(
              widget.tournament.runStages[_activeStageIndex],
            ),
            if (shouldBuildPlayoffStage) ...playoffPlayers,
          ]
        : const <TournamentPlayer>[];

    setState(() {
      if (shouldBuildPlayoffStage) {
        final nextStageConfig = shouldBuildPlayoffStage
            ? _qualificationPlayoffStageConfig(
                sourceGroupStage,
                advancingPlayers.length - playoffPlayers.length,
                playoffPlayers.length,
              )
            : widget.tournament.stages[nextStageIndex];
        final nextRunStage = _buildRunStageFromPlayers(
          nextStageConfig,
          advancingPlayers,
        );
        if (insertPlayoffStage) {
          widget.tournament.stages.insert(nextStageIndex, nextStageConfig);
          widget.tournament.runStages.insert(nextStageIndex, nextRunStage);
        } else {
          widget.tournament.stages[nextStageIndex] = nextStageConfig;
          widget.tournament.runStages[nextStageIndex] = nextRunStage;
        }
        if (addFinalAfterPlayoff) {
          final finalStageIndex = nextStageIndex + 1;
          final finalStage = _qualificationPlayoffFinalStageConfig(
            sourceGroupStage,
            playoffQualifiedCount,
          );
          widget.tournament.stages.insert(finalStageIndex, finalStage);
          widget.tournament.runStages.insert(
            finalStageIndex,
            _buildRunStageFromPlayers(finalStage, const []),
          );
        }
      } else if (hasNextStage) {
        final nextStageConfig = widget.tournament.stages[nextStageIndex];
        final nextRunStage = _buildRunStageFromPlayers(
          nextStageConfig,
          advancingPlayers,
        );
        widget.tournament.stages[nextStageIndex] = nextStageConfig;
        widget.tournament.runStages[nextStageIndex] = nextRunStage;
      }

      _completedStageIndexes.add(_activeStageIndex);
      final completedStageName =
          widget.tournament.runStages[_activeStageIndex].name;
      widget.tournament.addActivity(
        'stage_completed',
        'Phase beendet: $completedStageName',
      );
      // Nach einem erfolgreichen Turnierabschluss ist die Korrekturphase wieder
      // beendet. Bei einer Zwischenphase bleibt `reopenedForCorrections` aktiv,
      // solange im Archiv noch ein früheres Abschlussdatum steht.
      if (!hasPhaseAfterCompletion) {
        widget.tournament.reopenedForCorrections = false;
        widget.tournament.finishedAt ??= DateTime.now();
        widget.tournament.addActivity(
          'tournament_completed',
          'Turnier abgeschlossen',
        );
      }
      if (hasPhaseAfterCompletion) {
        _activeStageIndex++;
        widget.tournament.activeStageIndex = _activeStageIndex;
      }
      _viewStageIndex = _activeStageIndex;
      _ensureRunningRulesDraft();
    });
    if (hasPhaseAfterCompletion) {
      await _applyScheduleDefaultsForStageIndex(_activeStageIndex);
    }
    _advanceKnockoutWinners();
    try {
      await _saveTournamentProgress(
        propagateError: true,
        checkAchievementInputs: true,
      );
    } catch (_) {
      if (wasReopenedForCorrections && !hasPhaseAfterCompletion) {
        setState(() {
          widget.tournament.reopenedForCorrections = true;
          widget.tournament.finishedAt = null;
          _completedStageIndexes.remove(completedStageIndex);
          widget.tournament.completedStageIndexes.remove(completedStageIndex);
          _viewStageIndex = previousViewStageIndex;
        });
      }
      rethrow;
    }
    if (!mounted) {
      return;
    }
    if (!hasPhaseAfterCompletion) {
      if (widget.tournament.tournamentSettings.liveVisible) {
        await _publishLiveIfEnabled();
      }
      if (!mounted) {
        return;
      }
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => TournamentResultsPage(tournament: widget.tournament),
        ),
      );
      return;
    }
    await _applyPendingStartDrawForActiveStage();
    await _saveTournamentProgress();
  }

  void _finishCurrentStageEarly() {
    if (_simulation != null) return;
    // Das Annullieren offener Partien erst nach der Bestätigung vornehmen,
    // damit „Abbrechen“ den ursprünglichen Zustand exakt wiederherstellt.
    unawaited(_completeCurrentStage(annulOpenMatches: true));
  }

  bool get _canReopenPreviousStage {
    if (_activeStageIndex <= 0) return false;
    if (_activeStageIndex >= widget.tournament.runStages.length) return false;
    final currentMatches = _matchesForStage(
      widget.tournament.runStages[_activeStageIndex],
    );
    final hasAnyResult = currentMatches.any((m) => m.hasScore || m.isAnnulled);
    return !hasAnyResult;
  }

  Future<void> _reopenPreviousStage() async {
    if (_simulation != null) return;
    if (!_canReopenPreviousStage) return;
    final previousStageIndex = _activeStageIndex - 1;
    setState(() {
      _activeStageIndex = previousStageIndex;
      widget.tournament.activeStageIndex = previousStageIndex;
      _viewStageIndex = previousStageIndex;
      _ensureRunningRulesDraft();
      _completedStageIndexes.removeWhere((i) => i >= previousStageIndex);
      widget.tournament.completedStageIndexes.removeWhere(
        (i) => i >= previousStageIndex,
      );
      _clearGroupTieResolution(previousStageIndex);
      GroupEndReviewService.clearAcknowledgementsFrom(
        widget.tournament,
        previousStageIndex,
      );
      widget.tournament.reopenedForCorrections = true;
      widget.tournament.finishedAt = null;

      for (final match in _matchesForStage(
        widget.tournament.runStages[previousStageIndex],
      )) {
        if (match.isAnnulled && !match.hasScore) {
          match.isAnnulled = false;
        }
      }
    });
    await _applyScheduleDefaultsForStageIndex(previousStageIndex);
    _advanceKnockoutWinners(startStageIndex: previousStageIndex);
    _ensureGroupDeciders(startStageIndex: previousStageIndex);
    await _saveTournamentProgress(
      checkAchievementInputs: true,
      allowUnfinishingCompleted: true,
      trashReason: TournamentTrashReason.reopened,
    );
  }

  bool get _canResetCurrentStage {
    if (_activeStageIndex >= widget.tournament.runStages.length) return false;
    final currentMatches = _matchesForStage(
      widget.tournament.runStages[_activeStageIndex],
    );
    return currentMatches.any(
          (m) => m.hasScore || m.isAnnulled || m.isDecider,
        ) ||
        _completedStageIndexes.contains(_activeStageIndex);
  }

  Future<void> _resetCurrentStageWithConfirmation() async {
    if (_simulation != null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Phase zurücksetzen?'),
        content: const Text(
          'Möchten Sie die aktuelle Phase wirklich zurücksetzen? '
          'Alle in dieser Phase eingetragenen Ergebnisse werden gelöscht.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Zurücksetzen'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final resetStageIndex = _activeStageIndex;
    final resetStageName = widget.tournament.runStages[resetStageIndex].name;
    // Die zu sichernde Fassung wird vor der Veränderung kopiert. Das eigentliche
    // Schreiben darf erst danach erfolgen, damit die UI sofort reagiert.
    final preResetTournament = CreatedTournament.fromJson(
      widget.tournament.toJson(),
    );
    setState(() {
      final currentStage = widget.tournament.runStages[resetStageIndex];
      for (final match in _matchesForStage(currentStage)) {
        match.homeLegs = null;
        match.awayLegs = null;
        match.homeSets = null;
        match.awaySets = null;
        match
          ..clearOutcome()
          ..isAnnulled = false;
        match
          ..startedAt = null
          ..startedPlayers = null
          ..boardNumber = null
          ..finishedAt = null;
        if (currentStage is KnockoutTournamentRunStage &&
            currentStage.isKratzer &&
            match.isKratzer) {
          const KratzerEngine().resetMatchResult(match);
        }
      }
      if (currentStage is GroupTournamentRunStage) {
        _clearGroupTieResolution(resetStageIndex);
      }
      if (currentStage is KnockoutTournamentRunStage) {
        for (final round in currentStage.rounds.skip(1)) {
          for (final match in round) {
            match.homePlayer = null;
            match.awayPlayer = null;
            match.homeLegs = null;
            match.awayLegs = null;
            match.homeSets = null;
            match.awaySets = null;
            match.clearOutcome();
            match.isAnnulled = false;
          }
        }
      }
      _completedStageIndexes.remove(resetStageIndex);
      widget.tournament.completedStageIndexes.remove(resetStageIndex);
      GroupEndReviewService.clearAcknowledgementsFrom(
        widget.tournament,
        resetStageIndex,
      );
      widget.tournament.addActivity(
        'stage_reset',
        'Phase zurückgesetzt: $resetStageName',
      );
    });
    _advanceKnockoutWinners(startStageIndex: resetStageIndex);
    _ensureGroupDeciders(startStageIndex: resetStageIndex);
    try {
      await _tournamentStorage.snapshotTournament(
        preResetTournament,
        reason: TournamentTrashReason.reset,
        note: 'Vor dem Zurücksetzen von „$resetStageName“.',
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Sicherung vor dem Zurücksetzen fehlgeschlagen: $error',
            ),
          ),
        );
      }
      return;
    }
    // Ein Frame nach dem Storage-Durchlauf stellt sicher, dass Widget-Tests
    // und die UI die abgeschlossene Sicherung sehen, bevor weitergearbeitet
    // wird.
    if (mounted) setState(() {});
    await _saveTournamentProgress(
      checkAchievementInputs: true,
      allowUnfinishingCompleted: true,
      trashReason: TournamentTrashReason.reset,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ResultEntryPerformanceTrace.measureSync(
      'tournament_run_build',
      () => _buildAuthorized(context),
    );
  }

  Widget _buildAuthorized(BuildContext context) {
    final displayedTournament = _simulation?.tournament ?? widget.tournament;
    final displayedStageIndex =
        _simulation?.tournament.activeStageIndex ?? _viewStageIndex;
    final activeStage = _simulation == null
        ? _stageForView(_viewStageIndex)
        : displayedTournament.runStages[displayedStageIndex];
    final kratzerStage = activeStage is KnockoutTournamentRunStage
        ? activeStage
        : null;
    final isKratzerStage = kratzerStage?.isKratzer == true;
    final kratzerParticipants = activeStage is KnockoutTournamentRunStage
        ? activeStage.participants.isNotEmpty
              ? activeStage.participants
              : displayedTournament.players
        : const <TournamentPlayer>[];
    final isViewingActiveStage =
        _simulation != null ||
        _stageViewMode == StageViewMode.director ||
        _viewStageIndex == _activeStageIndex;
    final canCompleteStage =
        _simulation == null &&
        isViewingActiveStage &&
        !_stageHasOpenMatches(widget.tournament.runStages[_activeStageIndex]);
    final isLastStage = _simulation == null
        ? _activeStageIndex == widget.tournament.runStages.length - 1
        : displayedStageIndex == displayedTournament.runStages.length - 1;
    final canEditResults = isViewingActiveStage && _simulation == null;
    final canManageActiveStage = isViewingActiveStage && _simulation == null;
    final showPhaseActions =
        _simulation == null &&
        (_stageViewMode == StageViewMode.director ||
            _stageViewMode == StageViewMode.results);
    final Widget? phaseActions = showPhaseActions
        ? Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.end,
            children: [
              TournamentStageActionsMenu(
                onUndoLastMatch: canManageActiveStage ? _undoLastMatch : null,
                canUndoLastMatch: canManageActiveStage && _canUndoLastMatch,
                onResetStage: canManageActiveStage
                    ? _resetCurrentStageWithConfirmation
                    : null,
                canResetStage: canManageActiveStage && _canResetCurrentStage,
                onFinishStageEarly: canManageActiveStage
                    ? _finishCurrentStageEarly
                    : null,
                canFinishStageEarly: canManageActiveStage && !canCompleteStage,
                onCompleteStage: canManageActiveStage
                    ? _completeCurrentStage
                    : null,
                canCompleteStage: canCompleteStage,
                onPreviewNextStage:
                    canManageActiveStage &&
                        _activeStageIndex + 1 <
                            widget.tournament.runStages.length
                    ? _showNextStagePreview
                    : null,
                onReopenPreviousStage: _canReopenPreviousStage
                    ? _reopenPreviousStage
                    : null,
                canReopenPreviousStage:
                    canManageActiveStage && _canReopenPreviousStage,
              ),
              OutlinedButton.icon(
                key: const ValueKey('capture-best-performance'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () => unawaited(
                  _captureBestPerformance(
                    preferRunningMatches:
                        _stageViewMode == StageViewMode.director,
                  ),
                ),
                icon: const Icon(Icons.military_tech_outlined),
                label: const Text('Bestleistung erfassen'),
              ),
              if (_stageViewMode == StageViewMode.director)
                OutlinedButton.icon(
                  key: const ValueKey('director-show-standings'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: _showStandings,
                  icon: const Icon(Icons.table_chart_outlined),
                  label: const Text('Tabellen & Zwischenstände'),
                ),
            ],
          )
        : null;

    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) unawaited(_leaveTournament());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('${widget.tournament.name} (${_tournamentTypeLabel()})'),
          actions: [
            SportActionsMenu(
              label: 'Turnier',
              actions: [
                SportMenuAction(
                  label: 'Turnierdaten exportieren',
                  icon: Icons.ios_share,
                  onTap: _exportTournament,
                ),
                SportMenuAction(
                  label: 'Hauptmenü',
                  icon: Icons.home_outlined,
                  onTap: () => _leaveTournament(home: true),
                ),
              ],
            ),
          ],
        ),
        body: SafeArea(
          child: RepaintBoundary(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: TournamentRunHeader(
                    tournament: displayedTournament,
                    stageIndex: displayedStageIndex,
                    completedStages: _simulation == null
                        ? _completedStageIndexes
                        : displayedTournament.completedStageIndexes,
                    mode: _stageViewMode,
                    canLead: true,
                    directorModeEnabled:
                        displayedTournament.leagueMatch != null ||
                        displayedTournament.directorModeEnabled,
                    onStageChanged: (index) {
                      if (_simulation != null) return;
                      setState(() {
                        _viewStageIndex = index;
                        _isBracketEditMode = false;
                      });
                    },
                    onModeChanged: (mode) {
                      if (_simulation != null &&
                          (mode == StageViewMode.players ||
                              mode == StageViewMode.playOrder ||
                              mode == StageViewMode.orderOfPlay ||
                              mode == StageViewMode.overview)) {
                        return;
                      }
                      setState(() => _stageViewMode = mode);
                    },
                    showStageSwitcher: _stageViewMode != StageViewMode.settings,
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.all(16),
                  sliver: SliverList.list(
                    children: [
                      if (!isViewingActiveStage &&
                          _viewStageIndex > _activeStageIndex &&
                          _stageViewMode != StageViewMode.orderOfPlay &&
                          _stageViewMode != StageViewMode.director)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: Text(
                            'Vorschau: Teilnehmer und Setzung stehen erst nach Abschluss der vorherigen Phase fest.',
                          ),
                        ),
                      if (_stageViewMode == StageViewMode.dashboard ||
                          _stageViewMode == StageViewMode.director)
                        TournamentDirectorDashboard(
                          tournament: displayedTournament,
                          activeStage: displayedStageIndex,
                          saveError: _directorSaveError,
                          canOperate:
                              _simulation == null &&
                              !_isApplyingStartDraw &&
                              !_completedStageIndexes.contains(
                                _activeStageIndex,
                              ) &&
                              !_stageNeedsStartDraw(
                                widget.tournament.stages[_activeStageIndex],
                              ),
                          onResult: (match) {
                            if (_simulation != null) {
                              return Future<void>.value();
                            }
                            final board = match.boardNumber;
                            final announce =
                                _stageViewMode == StageViewMode.director &&
                                board != null;
                            return _editResult(
                              match,
                              onSaved: announce
                                  ? () => unawaited(
                                      _announceRecommendationForBoard(board),
                                    )
                                  : null,
                            );
                          },
                          onBlock: _simulation == null
                              ? _toggleBoardBlock
                              : (_) async {},
                          directorModeEnabled:
                              (displayedTournament.leagueMatch != null ||
                                  displayedTournament.directorModeEnabled) &&
                              _stageViewMode == StageViewMode.director,
                          showBoardNumber:
                              displayedTournament.leagueMatch != null ||
                              displayedTournament.directorModeEnabled,
                          onStartOnBoard: _simulation == null
                              ? _startRecommendedMatchOnBoard
                              : _startSimulationMatchOnBoard,
                          isSimulationMode: _simulation != null,
                          canStartSimulationMatch: (match, board) =>
                              _simulation
                                  ?.availableBoardsFor(match)
                                  .contains(board) ==
                              true,
                          onResetMatch: _simulation == null
                              ? _resetRunningMatch
                              : null,
                          onMoveRunningMatch: _simulation == null
                              ? _moveRunningMatch
                              : null,
                          phaseActions: phaseActions,
                          onPromoteScheduleMatch: _simulation == null
                              ? (match) =>
                                    _moveFixedScheduleMatch(match, first: true)
                              : null,
                          onDeferScheduleMatch: _simulation == null
                              ? (match) =>
                                    _moveFixedScheduleMatch(match, first: false)
                              : null,
                          onChooseSchedulePosition: _simulation == null
                              ? _chooseFixedSchedulePosition
                              : null,
                          onReorderScheduleMatch: _simulation == null
                              ? _reorderFixedScheduleMatch
                              : null,
                          onOpenMatch: _openPlayedMatch,
                          onStartClock: _simulation == null
                              ? _startTournamentClock
                              : null,
                          onPauseClock: _simulation == null
                              ? _toggleClockPause
                              : null,
                          onEditTimes: _simulation == null
                              ? _editTournamentTimes
                              : null,
                          onResetClock: _simulation == null
                              ? _resetTournamentClock
                              : null,
                          onChangeTournamentDate: _simulation == null
                              ? _saveTournamentDate
                              : null,
                          onShiftMatchDates: _simulation == null
                              ? _shiftTournamentMatchDates
                              : null,
                          onChange: () async {
                            if (_simulation != null) return;
                            setState(() {});
                            await _saveTournamentProgress(propagateError: true);
                          },
                          onCompleteStage: _simulation == null
                              ? _completeCurrentStage
                              : null,
                          onCreateKratzerEncounters:
                              _simulation == null &&
                                  displayedStageIndex == _activeStageIndex &&
                                  displayedTournament
                                          .runStages[displayedStageIndex]
                                      is KnockoutTournamentRunStage &&
                                  (displayedTournament
                                              .runStages[displayedStageIndex]
                                          as KnockoutTournamentRunStage)
                                      .isKratzer
                              ? _createKratzerEncounters
                              : null,
                          onAutomaticallyCreateKratzerEncounters:
                              _simulation == null &&
                                  displayedStageIndex == _activeStageIndex &&
                                  displayedTournament
                                          .runStages[displayedStageIndex]
                                      is KnockoutTournamentRunStage &&
                                  (displayedTournament
                                              .runStages[displayedStageIndex]
                                          as KnockoutTournamentRunStage)
                                      .isKratzer
                              ? () => _createKratzerEncounters(
                                  automaticOnly: true,
                                )
                              : null,
                          onFinishEarly: _simulation == null
                              ? _finishCurrentStageEarly
                              : null,
                          onReopenPreviousStage: _simulation == null
                              ? _reopenPreviousStage
                              : null,
                          canReopenPreviousStage:
                              _simulation == null && _canReopenPreviousStage,
                          onResetCurrentStage: _simulation == null
                              ? _resetCurrentStageWithConfirmation
                              : null,
                          canResetCurrentStage:
                              _simulation == null && _canResetCurrentStage,
                          onUndoLastMatch: _simulation == null
                              ? _undoLastMatch
                              : null,
                          canUndoLastMatch:
                              _simulation == null && _canUndoLastMatch,
                          canCompleteStage: canCompleteStage,
                          isLastStage: isLastStage,
                          simulationControls:
                              _stageViewMode == StageViewMode.director &&
                                  _simulation != null
                              ? _simulationControls()
                              : null,
                          onRecomputeSchedule:
                              _simulation == null &&
                                  (displayedTournament.leagueMatch != null ||
                                      displayedTournament.directorModeEnabled)
                              ? _recomputeFixedSchedule
                              : null,
                          onEditFixedSchedulePerBoard:
                              _simulation == null &&
                                  (displayedTournament.leagueMatch != null ||
                                      displayedTournament.directorModeEnabled)
                              ? () => _openFixedScheduleEditor(
                                  FixedScheduleEditorScope.perBoard,
                                )
                              : null,
                          onEditFixedScheduleOverall:
                              _simulation == null &&
                                  (displayedTournament.leagueMatch != null ||
                                      displayedTournament.directorModeEnabled)
                              ? () => _openFixedScheduleEditor(
                                  FixedScheduleEditorScope.overall,
                                )
                              : null,
                          onShowStandings:
                              _stageViewMode == StageViewMode.dashboard
                              ? _showStandings
                              : null,
                        )
                      else if (_stageViewMode == StageViewMode.settings)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Turniereinstellungen',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 12),
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Builder(
                                      builder: (context) {
                                        final field = TextField(
                                          controller: _tournamentNameController,
                                          maxLength: 100,
                                          decoration: const InputDecoration(
                                            labelText: 'Turniername',
                                            border: OutlineInputBorder(),
                                            counterText: '',
                                          ),
                                          onSubmitted: (_) =>
                                              _saveTournamentName(),
                                        );
                                        final pickNameButton = OutlinedButton.icon(
                                          onPressed: _pickTournamentName,
                                          icon: const Icon(
                                            Icons.folder_open_outlined,
                                          ),
                                          label: const Text(
                                            'Name eines anderen Turniers öffnen',
                                          ),
                                        );
                                        final saveButton = FilledButton.icon(
                                          onPressed: _saveTournamentName,
                                          icon: const Icon(Icons.save_outlined),
                                          label: const Text('Namen speichern'),
                                        );
                                        if (MediaQuery.sizeOf(context).width <
                                                900 ||
                                            MediaQuery.textScalerOf(
                                                  context,
                                                ).scale(16) >
                                                24) {
                                          return Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              field,
                                              const SizedBox(height: 8),
                                              Wrap(
                                                spacing: 8,
                                                runSpacing: 8,
                                                children: [
                                                  pickNameButton,
                                                  saveButton,
                                                ],
                                              ),
                                            ],
                                          );
                                        }
                                        return Row(
                                          children: [
                                            Expanded(child: field),
                                            const SizedBox(width: 12),
                                            pickNameButton,
                                            const SizedBox(width: 8),
                                            saveButton,
                                          ],
                                        );
                                      },
                                    ),
                                    const Divider(height: 28),
                                    if (widget.tournament.importedArchive ==
                                            null &&
                                        !_hasRecordedTournamentResults() &&
                                        (widget.tournament.leagueMatch ==
                                                null ||
                                            !widget
                                                .tournament
                                                .leagueMatch!
                                                .games
                                                .any((game) => game.complete)))
                                      Align(
                                        alignment:
                                            AlignmentDirectional.centerStart,
                                        child: OutlinedButton.icon(
                                          key: const ValueKey(
                                            'edit-tournament-configuration',
                                          ),
                                          onPressed:
                                              _editTournamentConfiguration,
                                          icon: const Icon(Icons.edit_outlined),
                                          label: Text(
                                            widget.tournament.leagueMatch ==
                                                    null
                                                ? 'Turnierkonfiguration bearbeiten'
                                                : 'Mannschaftsspiel-Einstellungen bearbeiten',
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            MediaQuery.sizeOf(context).width < 760
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _secondScreenSettingsCard(),
                                      const SizedBox(height: 12),
                                      TournamentSchedulePdfButton(
                                        tournament: widget.tournament,
                                      ),
                                    ],
                                  )
                                : Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        flex: 4,
                                        child: _secondScreenSettingsCard(),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        flex: 1,
                                        child: TournamentSchedulePdfButton(
                                          tournament: widget.tournament,
                                        ),
                                      ),
                                    ],
                                  ),
                            if (widget.tournament.leagueMatch != null) ...[
                              const SizedBox(height: 12),
                              _leagueTeamSettingsCard(),
                              const SizedBox(height: 12),
                              ..._playerManagementSections(),
                            ],
                            const SizedBox(height: 12),
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    ExpansionTile(
                                      key: const ValueKey('director-settings'),
                                      title: const Text(
                                        'Spielleiter-Modus Einstellungen',
                                      ),
                                      childrenPadding: const EdgeInsets.only(
                                        top: 8,
                                      ),
                                      children: [
                                        SwitchListTile(
                                          contentPadding: EdgeInsets.zero,
                                          title: const Text(
                                            'Spielleiter-Modus aktivieren',
                                          ),
                                          subtitle: Text(
                                            isKratzerStage
                                                ? 'Bei Kratzer-Turnieren dauerhaft aktiviert.'
                                                : 'Board-Management, Priorisierung und Leitungsansicht für den laufenden Spielbetrieb.',
                                          ),
                                          value:
                                              isKratzerStage ||
                                              widget
                                                  .tournament
                                                  .directorModeEnabled,
                                          onChanged:
                                              isKratzerStage ||
                                                  widget
                                                          .tournament
                                                          .leagueMatch !=
                                                      null
                                              ? null
                                              : (
                                                  enabled,
                                                ) => _handleDirectorSettings(
                                                  () => _saveDirectorMode(
                                                    enabled: enabled,
                                                    strategy: widget
                                                        .tournament
                                                        .directorSchedulingStrategy,
                                                  ),
                                                ),
                                        ),
                                        if (kratzerStage?.isKratzer ==
                                            true) ...[
                                          DropdownButtonFormField<String>(
                                            key: const ValueKey(
                                              'kratzer-pairing-mode',
                                            ),
                                            isExpanded: true,
                                            initialValue:
                                                kratzerStage!
                                                    .kratzerPlayUntilElimination
                                                ? 'play_until_elimination'
                                                : kratzerStage
                                                      .kratzerPreferSameScratchCount
                                                ? 'same_scratch_count'
                                                : 'dynamic',
                                            decoration: const InputDecoration(
                                              labelText:
                                                  'Kratzer-Spielplanmodus',
                                              border: OutlineInputBorder(),
                                              helperText:
                                                  'Automatisch werden neue Begegnungen erst erstellt, wenn alle Partien der Runde beendet sind. Für freie Teilnehmende kannst du vorher manuell neue Begegnungen starten.',
                                            ),
                                            items: const [
                                              DropdownMenuItem(
                                                value: 'dynamic',
                                                child: Text(
                                                  'Dynamisch mischen (abwechslungsreiche Begegnungen) · wartet auf alle Partien der Runde',
                                                ),
                                              ),
                                              DropdownMenuItem(
                                                value: 'same_scratch_count',
                                                child: Text(
                                                  'Teilnehmer mit gleichem Lebensstand bevorzugen (ausbalancierte Begegnungen) · wartet auf alle Partien der Runde',
                                                ),
                                              ),
                                              DropdownMenuItem(
                                                value: 'play_until_elimination',
                                                child: Text(
                                                  'Gruppen bis zum Ausscheiden eines Spielers beibehalten (weniger Boardwechsel und neue Begegnungen) · Runde abwarten, Gruppen beibehalten',
                                                ),
                                              ),
                                            ],
                                            onChanged:
                                                _savingKratzerHandicapSettings
                                                ? null
                                                : (mode) {
                                                    if (mode == null) return;
                                                    _saveKratzerHandicapSettings(
                                                      runStage: kratzerStage,
                                                      enabled: kratzerStage
                                                          .kratzerHandicapsEnabled,
                                                      handicaps: kratzerStage
                                                          .kratzerHandicaps,
                                                      assignments: kratzerStage
                                                          .kratzerHandicapAssignments,
                                                      preferSameScratchCount:
                                                          mode ==
                                                          'same_scratch_count',
                                                      playUntilElimination:
                                                          mode ==
                                                          'play_until_elimination',
                                                      activityMessage:
                                                          'Kratzer-Spielplanmodus geändert',
                                                    );
                                                  },
                                          ),
                                          const SizedBox(height: 12),
                                          SwitchListTile(
                                            key: const ValueKey(
                                              'kratzer-avoid-repeated-encounters',
                                            ),
                                            contentPadding: EdgeInsets.zero,
                                            title: const Text(
                                              'Doppelte Begegnungen vermeiden, wenn möglich',
                                            ),
                                            value: kratzerStage
                                                .kratzerAvoidRepeatedEncounters,
                                            onChanged:
                                                _savingKratzerHandicapSettings
                                                ? null
                                                : (
                                                    enabled,
                                                  ) => _saveKratzerHandicapSettings(
                                                    runStage: kratzerStage,
                                                    enabled: kratzerStage
                                                        .kratzerHandicapsEnabled,
                                                    handicaps: kratzerStage
                                                        .kratzerHandicaps,
                                                    assignments: kratzerStage
                                                        .kratzerHandicapAssignments,
                                                    avoidRepeatedEncounters:
                                                        enabled,
                                                    activityMessage:
                                                        'Doppelte Kratzer-Begegnungen ${enabled ? 'werden vermieden' : 'sind erlaubt'}',
                                                  ),
                                          ),
                                          DropdownButtonFormField<String>(
                                            key: ValueKey(
                                              'kratzer-players-per-board-${kratzerStage.kratzerPlayersPerBoard}',
                                            ),
                                            initialValue:
                                                kratzerStage
                                                    .kratzerPlayersPerBoard
                                                    ?.toString() ??
                                                'auto',
                                            decoration: const InputDecoration(
                                              labelText: 'Teilnehmer pro Board',
                                              border: OutlineInputBorder(),
                                              helperText:
                                                  'Automatisch verteilt die freien Teilnehmer gleichmäßig; Restgruppen mit zwei Personen sind möglich.',
                                            ),
                                            items: [
                                              const DropdownMenuItem(
                                                value: 'auto',
                                                child: Text('Automatisch'),
                                              ),
                                              const DropdownMenuItem(
                                                value: '2',
                                                child: Text('2 Teilnehmer'),
                                              ),
                                              for (
                                                var count = 3;
                                                count <= 6;
                                                count++
                                              )
                                                DropdownMenuItem(
                                                  value: '$count',
                                                  child: Text(
                                                    '$count Teilnehmer',
                                                  ),
                                                ),
                                            ],
                                            onChanged:
                                                _savingKratzerHandicapSettings
                                                ? null
                                                : (value) {
                                                    if (value == null) return;
                                                    final count = int.tryParse(
                                                      value,
                                                    );
                                                    _saveKratzerHandicapSettings(
                                                      runStage: kratzerStage,
                                                      enabled: kratzerStage
                                                          .kratzerHandicapsEnabled,
                                                      handicaps: kratzerStage
                                                          .kratzerHandicaps,
                                                      assignments: kratzerStage
                                                          .kratzerHandicapAssignments,
                                                      playersPerBoard: count,
                                                      useAutomaticPlayersPerBoard:
                                                          value == 'auto',
                                                      activityMessage:
                                                          value == 'auto'
                                                          ? 'Kratzer-Boards werden künftig automatisch verteilt'
                                                          : 'Teilnehmerzahl pro Kratzer-Board auf $count geändert',
                                                    );
                                                  },
                                          ),
                                          const SizedBox(height: 16),
                                        ],
                                        if ((widget
                                                    .tournament
                                                    .directorModeEnabled ||
                                                widget.tournament.leagueMatch !=
                                                    null) &&
                                            !isKratzerStage)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 8,
                                            ),
                                            child: DropdownButtonFormField<String>(
                                              initialValue: widget
                                                  .tournament
                                                  .directorPlayOrderMode,
                                              isExpanded: true,
                                              decoration: const InputDecoration(
                                                labelText:
                                                    'Reihenfolge der Partien',
                                                border: OutlineInputBorder(),
                                                helperText:
                                                    'Dynamisch sortiert offene Partien nach Verfügbarkeit. „Fester Spielplan“ fixiert die Reihenfolge bereits erstellter Partien; neue Paarungen kommen hinzu, sobald sie feststehen.',
                                              ),
                                              items: const [
                                                DropdownMenuItem(
                                                  value: 'dynamic',
                                                  child: Text('Dynamisch'),
                                                ),
                                                DropdownMenuItem(
                                                  value: 'fixed_schedule',
                                                  child: Text(
                                                    'Fester Spielplan',
                                                  ),
                                                ),
                                              ],
                                              onChanged: (mode) {
                                                if (mode != null) {
                                                  _handleDirectorSettings(
                                                    () =>
                                                        _saveDirectorPlayOrderMode(
                                                          mode,
                                                        ),
                                                  );
                                                }
                                              },
                                            ),
                                          ),
                                        if (widget.tournament.leagueMatch !=
                                                null &&
                                            widget
                                                    .tournament
                                                    .directorPlayOrderMode ==
                                                'fixed_schedule')
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 8,
                                            ),
                                            child: DropdownButtonFormField<String>(
                                              key: const ValueKey(
                                                'league-board-suggestion-mode',
                                              ),
                                              initialValue: widget
                                                  .tournament
                                                  .directorMultiBoardAssignmentBehavior,
                                              isExpanded: true,
                                              decoration: const InputDecoration(
                                                labelText: 'Partievorschläge',
                                                border: OutlineInputBorder(),
                                                helperText:
                                                    'Gespiegelt zeigt auf jedem Board die nächste freie Partie; fest zugewiesen verteilt die Partien der Reihe nach auf die Boards.',
                                              ),
                                              items: const [
                                                DropdownMenuItem(
                                                  value: 'mirror',
                                                  child: Text(
                                                    'Flexible Boardwahl - Gespiegelte Partievorschläge',
                                                  ),
                                                ),
                                                DropdownMenuItem(
                                                  value: 'assigned',
                                                  child: Text(
                                                    'Fest zugewiesene Partien - Keine Doppelungen',
                                                  ),
                                                ),
                                              ],
                                              onChanged: (behavior) {
                                                if (behavior != null) {
                                                  _handleDirectorSettings(
                                                    () =>
                                                        _setMultiBoardAssignmentBehavior(
                                                          behavior,
                                                        ),
                                                  );
                                                }
                                              },
                                            ),
                                          ),
                                        if (!isKratzerStage &&
                                            widget
                                                    .tournament
                                                    .directorPlayOrderMode ==
                                                'fixed_schedule')
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 8,
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                if (widget
                                                    .tournament
                                                    .fixedScheduleManuallyAdjusted)
                                                  const Padding(
                                                    padding: EdgeInsets.only(
                                                      bottom: 8,
                                                    ),
                                                    child: Text(
                                                      'Reihenfolge manuell angepasst',
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  ),
                                                Wrap(
                                                  spacing: 8,
                                                  runSpacing: 8,
                                                  children: [
                                                    OutlinedButton.icon(
                                                      onPressed:
                                                          _recomputeFixedSchedule,
                                                      icon: const Icon(
                                                        Icons.replay_outlined,
                                                      ),
                                                      label: const Text(
                                                        'Spielplan neu berechnen',
                                                      ),
                                                    ),
                                                    OutlinedButton.icon(
                                                      key: const ValueKey(
                                                        'edit-fixed-schedule-per-board',
                                                      ),
                                                      onPressed: () =>
                                                          _openFixedScheduleEditor(
                                                            FixedScheduleEditorScope
                                                                .perBoard,
                                                          ),
                                                      icon: const Icon(
                                                        Icons
                                                            .grid_view_outlined,
                                                      ),
                                                      label: const Text(
                                                        'Spielplan je Board bearbeiten',
                                                      ),
                                                    ),
                                                    OutlinedButton.icon(
                                                      key: const ValueKey(
                                                        'edit-fixed-schedule-overall',
                                                      ),
                                                      onPressed: () =>
                                                          _openFixedScheduleEditor(
                                                            FixedScheduleEditorScope
                                                                .overall,
                                                          ),
                                                      icon: const Icon(
                                                        Icons.list_alt,
                                                      ),
                                                      label: const Text(
                                                        'Gesamten Spielplan bearbeiten',
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                        if (widget
                                                .tournament
                                                .directorModeEnabled &&
                                            widget.tournament.leagueMatch ==
                                                null &&
                                            !isKratzerStage &&
                                            _activeStageAllowsGroupBoardAssignment() &&
                                            widget
                                                    .tournament
                                                    .directorPlayOrderMode ==
                                                DirectorScheduleModes
                                                    .fixedSchedule)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 8,
                                            ),
                                            child: DropdownButtonFormField<String>(
                                              initialValue: widget
                                                  .tournament
                                                  .directorSchedulingStrategy,
                                              isExpanded: true,
                                              decoration: const InputDecoration(
                                                labelText: 'Board Zuweisung',
                                                border: OutlineInputBorder(),
                                                suffixIcon: Tooltip(
                                                  message:
                                                      'Gruppenbasiert: Jede Gruppe '
                                                      'spielt nur auf den ihr '
                                                      'zugewiesenen Boards. Global '
                                                      'optimiert: Alle offenen '
                                                      'Partien werden gemeinsam '
                                                      'auf die Boards verteilt.',
                                                  child: Icon(
                                                    Icons.help_outline,
                                                  ),
                                                ),
                                              ),
                                              items: [
                                                DropdownMenuItem(
                                                  value: DirectorScheduleModes
                                                      .group,
                                                  enabled:
                                                      _activeStageAllowsGroupBoardAssignment(),
                                                  child: Text('Gruppenbasiert'),
                                                ),
                                                DropdownMenuItem(
                                                  value: DirectorScheduleModes
                                                      .global,
                                                  child: Text(
                                                    'Turnierweit optimiert',
                                                  ),
                                                ),
                                              ],
                                              onChanged: (value) {
                                                if (value != null) {
                                                  _handleDirectorSettings(
                                                    () =>
                                                        _setDirectorSchedulingStrategy(
                                                          value,
                                                        ),
                                                  );
                                                }
                                              },
                                            ),
                                          ),
                                        if (widget
                                                .tournament
                                                .directorModeEnabled &&
                                            widget.tournament.leagueMatch ==
                                                null &&
                                            !isKratzerStage &&
                                            _activeStageAllowsGroupBoardAssignment() &&
                                            widget
                                                    .tournament
                                                    .directorPlayOrderMode ==
                                                DirectorScheduleModes
                                                    .dynamicMode)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 8,
                                            ),
                                            child: DropdownButtonFormField<int>(
                                              key: ValueKey(
                                                'global-waitlist-fixed-count-${widget.tournament.directorGlobalWaitlist.fixedCount}',
                                              ),
                                              initialValue: widget
                                                  .tournament
                                                  .directorGlobalWaitlist
                                                  .fixedCount,
                                              isExpanded: true,
                                              decoration: const InputDecoration(
                                                labelText: 'Fixierte Vorschau',
                                                border: OutlineInputBorder(),
                                                helperText:
                                                    'Die ersten Begegnungen bleiben in dieser Reihenfolge fest; danach wird dynamisch optimiert.',
                                              ),
                                              items: [
                                                for (
                                                  var count = 1;
                                                  count <= 12;
                                                  count++
                                                )
                                                  DropdownMenuItem(
                                                    value: count,
                                                    child: Text(
                                                      '$count Begegnungen',
                                                    ),
                                                  ),
                                              ],
                                              onChanged: (value) {
                                                if (value != null) {
                                                  _handleDirectorSettings(
                                                    () =>
                                                        _setGlobalWaitlistFixedCount(
                                                          value,
                                                        ),
                                                  );
                                                }
                                              },
                                            ),
                                          ),
                                        if (widget
                                                .tournament
                                                .directorModeEnabled &&
                                            widget.tournament.leagueMatch ==
                                                null &&
                                            !isKratzerStage &&
                                            widget
                                                    .tournament
                                                    .directorSchedulingStrategy ==
                                                'group')
                                          _groupBoardAssignmentsSettings(),
                                        if (widget
                                            .tournament
                                            .directorModeEnabled)
                                          TournamentRunSettingsPanel(
                                            tournament: widget.tournament,
                                            onChanged: _saveTournamentSettings,
                                            showAudioSettings: true,
                                            showPrioritySettings: false,
                                            showHintAudioSettings: false,
                                          ),
                                        if (widget.tournament.leagueMatch ==
                                                null &&
                                            widget
                                                .tournament
                                                .directorModeEnabled &&
                                            !isKratzerStage)
                                          SwitchListTile(
                                            contentPadding: EdgeInsets.zero,
                                            title: const Text(
                                              'Player Insights anzeigen',
                                            ),
                                            subtitle: const Text(
                                              'Zeigt kompakte Merkmale neben Teilnehmernamen auf dem Zweitmonitor; die Erklärung steht im Tooltip.',
                                            ),
                                            value: widget
                                                .tournament
                                                .showPlayerInsights,
                                            onChanged:
                                                _savePlayerInsightsSetting,
                                          ),
                                        if (widget
                                            .tournament
                                            .directorModeEnabled)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 12,
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                Text(
                                                  'Boards: ${widget.tournament.boardCount}',
                                                  style: Theme.of(
                                                    context,
                                                  ).textTheme.titleMedium,
                                                ),
                                                const SizedBox(height: 8),
                                                Wrap(
                                                  spacing: 8,
                                                  runSpacing: 8,
                                                  children: [
                                                    OutlinedButton.icon(
                                                      onPressed:
                                                          widget
                                                                  .tournament
                                                                  .boardCount <=
                                                              1
                                                          ? null
                                                          : () => _handleDirectorSettings(
                                                              () => _changeDirectorBoardCount(
                                                                widget
                                                                        .tournament
                                                                        .boardCount -
                                                                    1,
                                                              ),
                                                            ),
                                                      icon: const Icon(
                                                        Icons.remove,
                                                      ),
                                                      label: const Text(
                                                        'Board entfernen',
                                                      ),
                                                    ),
                                                    OutlinedButton.icon(
                                                      onPressed:
                                                          widget
                                                                  .tournament
                                                                  .boardCount >=
                                                              64
                                                          ? null
                                                          : () => _handleDirectorSettings(
                                                              () => _changeDirectorBoardCount(
                                                                widget
                                                                        .tournament
                                                                        .boardCount +
                                                                    1,
                                                              ),
                                                            ),
                                                      icon: const Icon(
                                                        Icons.add,
                                                      ),
                                                      label: const Text(
                                                        'Board hinzufügen',
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 8),
                                              ],
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            if (isViewingActiveStage && isKratzerStage)
                              Card(
                                child: ExpansionTile(
                                  key: const ValueKey('kratzer-management'),
                                  leading: const Icon(Icons.favorite_outline),
                                  title: const Text('Kratzer-Verwaltung'),
                                  subtitle: const Text(
                                    'Lebensstände und Anzeigeformat anpassen',
                                  ),
                                  childrenPadding: const EdgeInsets.fromLTRB(
                                    16,
                                    0,
                                    16,
                                    16,
                                  ),
                                  children: [
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Text(
                                          'Lebensanzeige',
                                          style: Theme.of(
                                            context,
                                          ).textTheme.labelLarge,
                                        ),
                                        const SizedBox(height: 6),
                                        DropdownButtonFormField<
                                          KratzerLifeDisplayStyle
                                        >(
                                          key: ValueKey(
                                            'kratzer-life-display-${kratzerStage!.kratzerLifeDisplayStyle.name}',
                                          ),
                                          initialValue: kratzerStage
                                              .kratzerLifeDisplayStyle,
                                          decoration: const InputDecoration(
                                            border: OutlineInputBorder(),
                                          ),
                                          items: const [
                                            DropdownMenuItem(
                                              value: KratzerLifeDisplayStyle
                                                  .scratches,
                                              child: Text('Kratzer'),
                                            ),
                                            DropdownMenuItem(
                                              value: KratzerLifeDisplayStyle
                                                  .hearts,
                                              child: Text('Herzen'),
                                            ),
                                            DropdownMenuItem(
                                              value: KratzerLifeDisplayStyle
                                                  .minimalist,
                                              child: Text('Minimalistisch'),
                                            ),
                                          ],
                                          onChanged:
                                              _savingKratzerHandicapSettings
                                              ? null
                                              : (style) {
                                                  if (style == null) return;
                                                  _saveKratzerHandicapSettings(
                                                    runStage: kratzerStage,
                                                    enabled: kratzerStage
                                                        .kratzerHandicapsEnabled,
                                                    handicaps: kratzerStage
                                                        .kratzerHandicaps,
                                                    assignments: kratzerStage
                                                        .kratzerHandicapAssignments,
                                                    lifeDisplayStyle: style,
                                                    activityMessage:
                                                        'Lebensanzeige auf ${switch (style) {
                                                          KratzerLifeDisplayStyle.scratches => 'Kratzer',
                                                          KratzerLifeDisplayStyle.hearts => 'Herzen',
                                                          KratzerLifeDisplayStyle.minimalist => 'Minimalistisch',
                                                        }} geändert',
                                                  );
                                                },
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    DropdownButtonFormField<KratzerTieBehavior>(
                                      key: ValueKey(
                                        'kratzer-tie-behavior-${kratzerStage.kratzerTieBehavior.name}',
                                      ),
                                      initialValue:
                                          kratzerStage.kratzerTieBehavior,
                                      decoration: const InputDecoration(
                                        labelText: 'Verhalten bei Gleichstand',
                                        border: OutlineInputBorder(),
                                      ),
                                      items: const [
                                        DropdownMenuItem(
                                          value: KratzerTieBehavior
                                              .lastPlayerWithHighestScore,
                                          child: Text(
                                            'Letzter Spieler mit identischer Punktzahl erhält Kratzer',
                                          ),
                                        ),
                                        DropdownMenuItem(
                                          value: KratzerTieBehavior
                                              .allPlayersWithHighestScore,
                                          child: Text(
                                            'Alle Spieler mit höchster Punktzahl erhalten Kratzer',
                                          ),
                                        ),
                                      ],
                                      onChanged: _savingKratzerHandicapSettings
                                          ? null
                                          : (behavior) {
                                              if (behavior == null) return;
                                              _saveKratzerHandicapSettings(
                                                runStage: kratzerStage,
                                                enabled: kratzerStage
                                                    .kratzerHandicapsEnabled,
                                                handicaps: kratzerStage
                                                    .kratzerHandicaps,
                                                assignments: kratzerStage
                                                    .kratzerHandicapAssignments,
                                                tieBehavior: behavior,
                                                activityMessage:
                                                    'Verhalten bei Gleichstand geändert',
                                              );
                                            },
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      '${kratzerParticipants.fold<int>(0, (total, player) => total + kratzerStage.livesRemainingFor(player))} Leben insgesamt · '
                                      '${kratzerParticipants.isEmpty ? '0,0' : (kratzerParticipants.fold<int>(0, (total, player) => total + kratzerStage.livesRemainingFor(player)) / kratzerParticipants.length).toStringAsFixed(1)} Leben pro Spieler im Schnitt',
                                      key: const ValueKey(
                                        'kratzer-life-pool-summary',
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: OutlinedButton.icon(
                                        onPressed:
                                            _savingKratzerHandicapSettings
                                            ? null
                                            : () => _addKratzerParticipant(
                                                kratzerStage,
                                              ),
                                        icon: const Icon(
                                          Icons.person_add_alt_1_outlined,
                                        ),
                                        label: const Text(
                                          'Teilnehmer hinzufügen',
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    for (final player in kratzerParticipants)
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
                                        subtitle: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Text(
                                              '${kratzerStage.scratchesFor(player)} Kratzer',
                                            ),
                                            const SizedBox(height: 4),
                                            KratzerLifeIndicator(
                                              lives: kratzerStage
                                                  .livesRemainingFor(player),
                                              maximumLives: kratzerStage
                                                  .eliminationLossLimit,
                                              style: kratzerStage
                                                  .kratzerLifeDisplayStyle,
                                            ),
                                          ],
                                        ),
                                        trailing: Wrap(
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          spacing: 4,
                                          children: [
                                            IconButton(
                                              tooltip: 'Kratzer entfernen',
                                              onPressed:
                                                  _savingKratzerHandicapSettings ||
                                                      kratzerStage
                                                              .livesRemainingFor(
                                                                player,
                                                              ) >=
                                                          kratzerStage
                                                              .eliminationLossLimit
                                                  ? null
                                                  : () =>
                                                        _adjustKratzerScratches(
                                                          kratzerStage,
                                                          player,
                                                          -1,
                                                        ),
                                              icon: const Icon(
                                                Icons.remove_circle_outline,
                                              ),
                                            ),
                                            IconButton(
                                              tooltip: 'Kratzer hinzufügen',
                                              onPressed:
                                                  _savingKratzerHandicapSettings ||
                                                      kratzerStage
                                                              .livesRemainingFor(
                                                                player,
                                                              ) <=
                                                          0
                                                  ? null
                                                  : () =>
                                                        _adjustKratzerScratches(
                                                          kratzerStage,
                                                          player,
                                                          1,
                                                        ),
                                              icon: const Icon(
                                                Icons.add_circle_outline,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),

                            if (isViewingActiveStage &&
                                activeStage is KnockoutTournamentRunStage &&
                                activeStage.isKratzer)
                              Card(
                                child: ExpansionTile(
                                  key: const ValueKey(
                                    'kratzer-handicap-settings',
                                  ),
                                  leading: const Icon(
                                    Icons.rule_folder_outlined,
                                  ),
                                  title: const Text(
                                    'Sonderregel Einstellungen',
                                  ),
                                  subtitle: const Text(
                                    'Handicaps verwalten und Teilnehmern zuweisen',
                                  ),
                                  childrenPadding: const EdgeInsets.fromLTRB(
                                    16,
                                    0,
                                    16,
                                    16,
                                  ),
                                  children: [
                                    const Padding(
                                      padding: EdgeInsets.only(bottom: 8),
                                      child: Text(
                                        'Handicaps sind Hinweise ohne Einfluss auf Spiel oder Leben. Neue Zufallszuordnungen erfolgen nur auf Knopfdruck.',
                                      ),
                                    ),
                                    SwitchListTile(
                                      key: const ValueKey(
                                        'kratzer-handicaps-enabled',
                                      ),
                                      contentPadding: EdgeInsets.zero,
                                      title: const Text('Handicaps aktivieren'),
                                      value:
                                          activeStage.kratzerHandicapsEnabled,
                                      onChanged: _savingKratzerHandicapSettings
                                          ? null
                                          : (
                                              enabled,
                                            ) => _saveKratzerHandicapSettings(
                                              runStage: activeStage,
                                              enabled: enabled,
                                              handicaps:
                                                  activeStage.kratzerHandicaps,
                                              assignments: activeStage
                                                  .kratzerHandicapAssignments,
                                            ),
                                    ),
                                    if (activeStage
                                        .kratzerHandicapsEnabled) ...[
                                      if (activeStage
                                          .kratzerHandicaps
                                          .isNotEmpty)
                                        Align(
                                          alignment: Alignment.centerLeft,
                                          child: OutlinedButton.icon(
                                            key: const ValueKey(
                                              'kratzer-random-handicaps',
                                            ),
                                            onPressed:
                                                _savingKratzerHandicapSettings
                                                ? null
                                                : () =>
                                                      _assignRandomKratzerHandicaps(
                                                        activeStage,
                                                      ),
                                            icon: const Icon(
                                              Icons.casino_outlined,
                                            ),
                                            label: const Text(
                                              'Jedem Teilnehmer ein neues zufälliges Handicap zuweisen',
                                            ),
                                          ),
                                        ),
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          'Handicaps verwalten',
                                          style: Theme.of(
                                            context,
                                          ).textTheme.titleSmall,
                                        ),
                                      ),
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: OutlinedButton.icon(
                                          onPressed:
                                              _savingKratzerHandicapSettings
                                              ? null
                                              : () => _addKratzerHandicap(
                                                  activeStage,
                                                ),
                                          icon: const Icon(Icons.add),
                                          label: const Text(
                                            'Handicap hinzufügen',
                                          ),
                                        ),
                                      ),
                                      if (activeStage.kratzerHandicaps.isEmpty)
                                        const Padding(
                                          padding: EdgeInsets.symmetric(
                                            vertical: 8,
                                          ),
                                          child: Align(
                                            alignment: Alignment.centerLeft,
                                            child: Text(
                                              'Füge zuerst Handicaps hinzu, zum Beispiel „Wirf mit der linken Hand“. ',
                                            ),
                                          ),
                                        ),
                                      for (final handicap
                                          in activeStage.kratzerHandicaps)
                                        ListTile(
                                          key: ValueKey(
                                            'kratzer-handicap-$handicap',
                                          ),
                                          contentPadding: EdgeInsets.zero,
                                          title: Text(handicap),
                                          trailing: IconButton(
                                            tooltip: 'Handicap entfernen',
                                            onPressed:
                                                _savingKratzerHandicapSettings
                                                ? null
                                                : () {
                                                    final handicaps =
                                                        activeStage
                                                            .kratzerHandicaps
                                                            .where(
                                                              (item) =>
                                                                  item !=
                                                                  handicap,
                                                            )
                                                            .toList();
                                                    final assignments =
                                                        Map<int, String>.from(
                                                          activeStage
                                                              .kratzerHandicapAssignments,
                                                        )..removeWhere(
                                                          (_, assigned) =>
                                                              assigned ==
                                                              handicap,
                                                        );
                                                    _saveKratzerHandicapSettings(
                                                      runStage: activeStage,
                                                      enabled: true,
                                                      handicaps: handicaps,
                                                      assignments: assignments,
                                                    );
                                                  },
                                            icon: const Icon(
                                              Icons.delete_outline,
                                            ),
                                          ),
                                        ),
                                      if (activeStage
                                          .kratzerHandicaps
                                          .isNotEmpty) ...[
                                        Align(
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            'Handicaps zuweisen',
                                            style: Theme.of(
                                              context,
                                            ).textTheme.titleSmall,
                                          ),
                                        ),
                                        for (
                                          var playerIndex = 0;
                                          playerIndex <
                                              kratzerParticipants.length;
                                          playerIndex++
                                        )
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 12,
                                            ),
                                            child: DropdownButtonFormField<String>(
                                              key: ValueKey(
                                                'kratzer-handicap-assignment-$playerIndex',
                                              ),
                                              initialValue:
                                                  activeStage.kratzerHandicaps
                                                      .contains(
                                                        activeStage
                                                            .kratzerHandicapAssignments[playerIndex],
                                                      )
                                                  ? activeStage
                                                        .kratzerHandicapAssignments[playerIndex]!
                                                  : '',
                                              isExpanded: true,
                                              decoration: InputDecoration(
                                                labelText:
                                                    'Handicap für ${kratzerParticipants[playerIndex].name}',
                                              ),
                                              items: [
                                                const DropdownMenuItem(
                                                  value: '',
                                                  child: Text('Kein Handicap'),
                                                ),
                                                const DropdownMenuItem(
                                                  value:
                                                      _randomKratzerHandicapSelection,
                                                  child: Text(
                                                    'Zufälliges Handicap',
                                                  ),
                                                ),
                                                for (final handicap
                                                    in activeStage
                                                        .kratzerHandicaps)
                                                  DropdownMenuItem(
                                                    value: handicap,
                                                    child: Text(handicap),
                                                  ),
                                              ],
                                              onChanged:
                                                  _savingKratzerHandicapSettings
                                                  ? null
                                                  : (handicap) {
                                                      if (handicap ==
                                                          _randomKratzerHandicapSelection) {
                                                        _assignRandomKratzerHandicapToPlayer(
                                                          activeStage,
                                                          playerIndex,
                                                          kratzerParticipants[playerIndex]
                                                              .name,
                                                        );
                                                        return;
                                                      }
                                                      final assignments =
                                                          Map<int, String>.from(
                                                            activeStage
                                                                .kratzerHandicapAssignments,
                                                          );
                                                      if (handicap == null ||
                                                          handicap.isEmpty) {
                                                        assignments.remove(
                                                          playerIndex,
                                                        );
                                                      } else {
                                                        assignments[playerIndex] =
                                                            handicap;
                                                      }
                                                      _saveKratzerHandicapSettings(
                                                        runStage: activeStage,
                                                        enabled: true,
                                                        handicaps: activeStage
                                                            .kratzerHandicaps,
                                                        assignments:
                                                            assignments,
                                                      );
                                                    },
                                            ),
                                          ),
                                      ],
                                    ],
                                  ],
                                ),
                              ),
                            const SizedBox(height: 12),
                            // 3. Gruppen verwalten
                            if (widget.tournament.leagueMatch == null &&
                                activeStage is GroupTournamentRunStage)
                              Builder(
                                builder: (context) {
                                  final canEdit =
                                      isViewingActiveStage &&
                                      _canEditGroupPositions(
                                        activeStage,
                                        _viewStageIndex,
                                      );
                                  final disabledReason = _isApplyingStartDraw
                                      ? 'Die Gruppenauslosung wird gerade angewendet.'
                                      : !isViewingActiveStage
                                      ? 'Gruppen können nur in der aktiven Phase bearbeitet werden.'
                                      : _hasRecordedTournamentResults()
                                      ? 'Die Gruppen lassen sich nur bearbeiten, bevor Ergebnisse vorliegen oder nachdem alle Phasen zurückgesetzt wurden.'
                                      : 'Mindestens eine Partie wurde bereits gestartet oder zurückgesetzt.';
                                  return Card(
                                    child: LayoutBuilder(
                                      builder: (context, constraints) {
                                        final scale = MediaQuery.textScalerOf(
                                          context,
                                        ).scale(1);
                                        final compact =
                                            constraints.maxWidth < 560 ||
                                            (scale >= 1.5 &&
                                                constraints.maxWidth < 900);
                                        final action = Tooltip(
                                          message: canEdit
                                              ? 'Teilnehmerpositionen in den Gruppen tauschen'
                                              : disabledReason,
                                          child: OutlinedButton(
                                            onPressed: canEdit
                                                ? () => _editGroupPositions(
                                                    activeStage,
                                                  )
                                                : null,
                                            child: const Text('Bearbeiten'),
                                          ),
                                        );
                                        if (compact) {
                                          return Padding(
                                            padding: const EdgeInsets.all(16),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                Row(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    const Icon(Icons.grid_view),
                                                    const SizedBox(width: 16),
                                                    Expanded(
                                                      child: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          Text(
                                                            'Gruppen verwalten',
                                                            style:
                                                                Theme.of(
                                                                      context,
                                                                    )
                                                                    .textTheme
                                                                    .titleMedium,
                                                          ),
                                                          const SizedBox(
                                                            height: 4,
                                                          ),
                                                          const Text(
                                                            'Positionen der Teilnehmer in den Gruppen tauschen.',
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 8),
                                                Align(
                                                  alignment:
                                                      AlignmentDirectional
                                                          .centerEnd,
                                                  child: action,
                                                ),
                                              ],
                                            ),
                                          );
                                        }
                                        return ListTile(
                                          leading: const Icon(Icons.grid_view),
                                          title: const Text(
                                            'Gruppen verwalten',
                                          ),
                                          subtitle: const Text(
                                            'Positionen der Teilnehmer in den Gruppen tauschen.',
                                          ),
                                          trailing: action,
                                        );
                                      },
                                    ),
                                  );
                                },
                              ),
                            if (widget.tournament.leagueMatch == null &&
                                widget.tournament.importedArchive == null &&
                                !widget.tournament.isKratzerTournament &&
                                !widget.tournament.players.any(
                                  (player) => player.isTeam,
                                ) &&
                                _runningRulesDraft != null &&
                                _runningRulesDraftStageIndex ==
                                    _runningRulesControlStageIndex &&
                                _runningRulesControlStageIndex <
                                    widget.tournament.stages.length &&
                                _runningRulesControlStageIndex <
                                    widget.tournament.runStages.length) ...[
                              const SizedBox(height: 12),
                              RunningTournamentRulesPanel(
                                stage: widget
                                    .tournament
                                    .stages[_runningRulesControlStageIndex],
                                draft: _runningRulesDraft!,
                                followUpKnockoutStage:
                                    _runningRulesDraft!.knockoutStageIndex >=
                                            0 &&
                                        _runningRulesDraft!.knockoutStageIndex <
                                            widget.tournament.stages.length
                                    ? widget
                                          .tournament
                                          .stages[_runningRulesDraft!
                                          .knockoutStageIndex]
                                    : null,
                                followUpKnockoutStageIndex:
                                    _runningRulesDraft!.knockoutStageIndex,
                                enabled: _canEditRunningRulesForStage(
                                  _runningRulesControlStageIndex,
                                ),
                                isLastStage:
                                    _runningRulesControlStageIndex ==
                                    widget.tournament.stages.length - 1,
                                disabledReason:
                                    _runningRulesDisabledReasonForStage(
                                      _runningRulesControlStageIndex,
                                    ),
                                saving: _savingRunningRulesSettings,
                                onSave: _applyRunningRulesDraft,
                                onChanged: () => setState(() {}),
                              ),
                            ],
                            const SizedBox(height: 12),
                            if (widget.tournament.leagueMatch == null &&
                                _activeStageIndex <
                                    widget.tournament.stages.length &&
                                widget
                                    .tournament
                                    .stages[_activeStageIndex]
                                    .isGroupStage)
                              Card(
                                child: ExpansionTile(
                                  initiallyExpanded: false,
                                  leading: const Icon(Icons.swap_vert),
                                  title: const Text(
                                    'Tie Breaker Einstellungen',
                                  ),
                                  subtitle: const Text(
                                    'Reihenfolge für Gleichstände in dieser Phase',
                                  ),
                                  childrenPadding: const EdgeInsets.fromLTRB(
                                    16,
                                    0,
                                    16,
                                    16,
                                  ),
                                  children: [
                                    Text(
                                      'Tie-Breaker · ${widget.tournament.stages[_activeStageIndex].name}',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleSmall,
                                    ),
                                    const SizedBox(height: 8),
                                    GroupTieBreakerSetup(
                                      tieBreakers: _tieBreakersForActiveStage(),
                                      availableTieBreakers:
                                          _availableTieBreakersForRun,
                                      swiss:
                                          widget
                                              .tournament
                                              .stages[_activeStageIndex]
                                              .groupPlayType ==
                                          'swiss',
                                      onMoveTieBreaker:
                                          _moveGroupTieBreakerDraft,
                                      onAddTieBreaker: _addGroupTieBreakerDraft,
                                      onRemoveTieBreaker:
                                          _removeGroupTieBreakerDraft,
                                    ),
                                    const SizedBox(height: 8),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: FilledButton.icon(
                                        onPressed:
                                            _hasPendingTieBreakerChanges &&
                                                !_savingTieBreakerSettings &&
                                                _viewStageIndex ==
                                                    _activeStageIndex &&
                                                !_completedStageIndexes
                                                    .contains(_activeStageIndex)
                                            ? _applyGroupTieBreakerDraft
                                            : null,
                                        icon: _savingTieBreakerSettings
                                            ? const SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                              )
                                            : const Icon(Icons.check),
                                        label: const Text('Übernehmen'),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (widget
                                    .tournament
                                    .stages[_activeStageIndex]
                                    .isGroupStage &&
                                widget
                                    .tournament
                                    .qualificationDecisionLog
                                    .isNotEmpty)
                              Card(
                                        child: ExpansionTile(
                                          leading: const Icon(
                                            Icons.rule_outlined,
                                          ),
                                          title: const Text(
                                            'Qualifikationsentscheidungen',
                                          ),
                                          subtitle: Text(
                                            '${widget.tournament.qualificationDecisionLog.length} protokolliert',
                                          ),
                                          children: [
                                            for (final record
                                                in widget
                                                    .tournament
                                                    .qualificationDecisionLog
                                                    .reversed)
                                              Padding(
                                                padding:
                                                    const EdgeInsets.fromLTRB(
                                                      16,
                                                      8,
                                                      16,
                                                      16,
                                                    ),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      '${record.stageName} · ${record.action == 'decider' ? 'Stechen' : 'Zufallsentscheid'}',
                                                      style: Theme.of(
                                                        context,
                                                      ).textTheme.titleMedium,
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Text(record.reason),
                                                    Text(
                                                      'Tie-Breaker: ${record.tieBreakers.isEmpty ? 'keine' : record.tieBreakers.map(tieBreakerLabel).join(' → ')}',
                                                    ),
                                                    if (record.seed != null)
                                                      Text(
                                                        'Zufalls-Seed: ${record.seed}',
                                                      ),
                                                    const SizedBox(height: 8),
                                                    for (final participant
                                                        in record.participants)
                                                      Text(
                                                        '${participant.place}. ${participant.playerName} · ${participant.activeValues.entries.map((entry) => '${tieBreakerLabel(entry.key)}: ${entry.value}').join(' · ')}',
                                                      ),
                                                    for (final result
                                                        in record.matchResults)
                                                      Text(result),
                                                    if (record
                                                        .resolvedOrder
                                                        .isNotEmpty)
                                                      Text(
                                                        'Entschiedene Reihenfolge: ${record.resolvedOrder.map((id) => record.participants.where((participant) => participant.playerId == id).firstOrNull?.playerName ?? id).join(' → ')}',
                                                      ),
                                                  ],
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                            // 4. Teilnehmer verwalten
                            if (widget.tournament.leagueMatch == null) ...[
                              const SizedBox(height: 12),
                              ..._playerManagementSections(),
                            ],
                            if (widget.tournament.leagueMatch == null &&
                                !widget.tournament.isKratzerTournament &&
                                !widget.tournament.players.any(
                                  (player) => player.isTeam,
                                )) ...[
                              const SizedBox(height: 12),
                              _rankingSettingsCard(),
                            ],
                            if (widget.tournament.leagueMatch == null &&
                                widget.tournament.countsForRanking &&
                                !widget.tournament.players.any(
                                  (player) => player.isTeam,
                                ) &&
                                widget.tournament.rankingIds.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              _achievementSettingsCard(),
                            ],
                            if (!widget.tournament.isKratzerTournament) ...[
                              const SizedBox(height: 12),
                              _hintSettingsCard(),
                            ],
                            const SizedBox(height: 12),
                            _tournamentTimingSettingsCard(),
                            const SizedBox(height: 12),
                            _liveVisibilitySettingsCard(),
                            const SizedBox(height: 12),
                            if (_canStartSimulation) ...[
                              Card(
                                child: SwitchListTile(
                                  key: const ValueKey(
                                    'tournament-simulation-toggle',
                                  ),
                                  title: const Text('Simulationsmodus starten'),
                                  subtitle: const Text(
                                    'Die aktive Phase kann simuliert werden, solange dort noch keine regulären Ergebnisse vorliegen.',
                                  ),
                                  value: _simulation != null,
                                  onChanged: _setSimulationEnabled,
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                            _tournamentNotesEditor(),
                            const SizedBox(height: 12),
                            Card(
                              child: ExpansionTile(
                                leading: const Icon(Icons.history),
                                title: const Text('Turnierlog anzeigen'),
                                subtitle: Text(
                                  '${widget.tournament.activityLog.length} Einträge',
                                ),
                                children: widget.tournament.activityLog.isEmpty
                                    ? const [
                                        Padding(
                                          padding: EdgeInsets.all(16),
                                          child: Text(
                                            'Für dieses Turnier gibt es noch keine Protokolleinträge.',
                                          ),
                                        ),
                                      ]
                                    : [
                                        for (final entry
                                            in widget
                                                .tournament
                                                .activityLog
                                                .reversed)
                                          ListTile(
                                            dense: true,
                                            title: Text(entry.message),
                                            subtitle: Text(
                                              '${MaterialLocalizations.of(context).formatMediumDate(entry.timestamp.toLocal())} · '
                                              '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(entry.timestamp.toLocal()))}',
                                            ),
                                          ),
                                      ],
                              ),
                            ),
                          ],
                        )
                      else if (_stageViewMode == StageViewMode.players)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Teilnehmer',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                if (_canAdjustParticipants ||
                                    _canAddKratzerParticipant)
                                  FilledButton.icon(
                                    onPressed:
                                        _addParticipantFromPlayersSection,
                                    icon: const Icon(
                                      Icons.person_add_alt_1_outlined,
                                    ),
                                    label: const Text('Teilnehmer hinzufügen'),
                                  ),
                              ],
                            ),
                            const Padding(
                              padding: EdgeInsets.only(bottom: 8),
                              child: Text(
                                'Nach Spielstart kannst du Teilnehmer über „Zurückziehen“ aus dem Turnier nehmen. Bereits gespielte Ergebnisse bleiben erhalten.',
                              ),
                            ),
                            const SizedBox(height: 8),
                            for (final player in widget.tournament.players)
                              Card(child: _playerManagementTile(player)),
                          ],
                        )
                      else ...[
                        // Modus "Ergebnisse"
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_simulation != null) _simulationControls(),
                            StageResultsSplitView(
                              key: ValueKey(
                                'stage-results-${_requestedResultMatch?.hashCode ?? 'default'}',
                              ),
                              stage: activeStage,
                              tournament: displayedTournament,
                              focusMatch: _requestedResultMatch,
                              initialFilter: _requestedResultMatch == null
                                  ? null
                                  : MatchCategoryFilter.finished,
                              runningMatches:
                                  displayedTournament.directorModeEnabled
                                  ? const OrderOfPlayController()
                                        .plan(
                                          displayedTournament,
                                          displayedStageIndex,
                                        )
                                        .running
                                        .map((entry) => entry.match)
                                        .toSet()
                                  : const <GroupMatch>{},
                              onOpenMatch: _openPlayedMatch,
                              onStartSimulationMatch: _simulation == null
                                  ? null
                                  : _startSimulationMatch,
                              phaseActions: phaseActions,
                              onPreviewBracket:
                                  activeStage is KnockoutTournamentRunStage
                                  ? null
                                  : () => showDialog<void>(
                                      context: context,
                                      builder: (context) => Dialog.fullscreen(
                                        child: TournamentSecondScreenView(
                                          tournament: displayedTournament,
                                          isStandaloneWindow: true,
                                          showNextStagePreviewInitially: true,
                                          onClose: () =>
                                              Navigator.of(context).pop(),
                                        ),
                                      ),
                                    ),
                              standingsFor: _standingsFor,
                              onResolveGeneralTie: _resolveGeneralTie,
                              onResolveCrossGroupTie: _resolveCrossGroupTie,
                              onEditResult: _editResult,
                              onEditBracketResult: (match, onUpdated) =>
                                  _editResult(match, onLocalUpdate: onUpdated),
                              canEditResults: canEditResults,
                              qualifyingRank: _requiredRankForRunStage(
                                displayedStageIndex,
                              ),
                              isBracketEditMode:
                                  _isBracketEditMode && canEditResults,
                              canEditBracket:
                                  canEditResults &&
                                  (activeStage is KnockoutTournamentRunStage &&
                                      _canEditKnockoutBracket(activeStage)),
                              onSwapSlot: (fromSlotIndex, toSlotIndex) {
                                if (_simulation == null &&
                                    activeStage is KnockoutTournamentRunStage) {
                                  _swapKnockoutRunSlots(
                                    activeStage,
                                    fromSlotIndex,
                                    toSlotIndex,
                                  );
                                }
                              },
                              bracketBuilder:
                                  (
                                    stage,
                                    qualifyingRank,
                                    onEditResult,
                                    canEditResults,
                                    isEditMode,
                                    onSwapSlot,
                                  ) {
                                    return RepaintBoundary(
                                      child: KnockoutBracketView(
                                        stage: stage,
                                        placementMatches:
                                            stage.placementMatches,
                                        qualifyingRank: qualifyingRank,
                                        onEditResult: onEditResult,
                                        canEditResults: canEditResults,
                                        isEditMode: isEditMode,
                                        onSwapSlot: onSwapSlot,
                                        bracketFormatLabel:
                                            displayedStageIndex >= 0 &&
                                                displayedStageIndex <
                                                    displayedTournament
                                                        .stages
                                                        .length
                                            ? knockoutBracketFormatDescription(
                                                displayedTournament
                                                    .stages[displayedStageIndex],
                                              )
                                            : null,
                                        drawMethodLabel:
                                            knockoutSeedingModeLabelForStage(
                                              displayedTournament,
                                              stage,
                                            ),
                                      ),
                                    );
                                  },
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (_stageViewMode == StageViewMode.dashboard) ...[
                  SliverToBoxAdapter(
                    child: StageFooter(
                      canCompleteStage: canCompleteStage,
                      isLastStage: isLastStage,
                      isViewingActiveStage: isViewingActiveStage,
                      activeStageName:
                          widget.tournament.runStages[_activeStageIndex].name,
                      onCompleteStage: _completeCurrentStage,
                      onFinishEarly: _finishCurrentStageEarly,
                      onReopenPreviousStage: _reopenPreviousStage,
                      canReopenPreviousStage: _canReopenPreviousStage,
                      onResetCurrentStage: _resetCurrentStageWithConfirmation,
                      canResetCurrentStage: _canResetCurrentStage,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ParticipantNameDialog extends StatefulWidget {
  const _ParticipantNameDialog();

  @override
  State<_ParticipantNameDialog> createState() => _ParticipantNameDialogState();
}

class _ParticipantNameDialogState extends State<_ParticipantNameDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Teilnehmer hinzufügen'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      maxLength: 80,
      decoration: const InputDecoration(
        labelText: 'Teilnehmername',
        border: OutlineInputBorder(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Abbrechen'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _controller.text.trim()),
        child: const Text('Weiter'),
      ),
    ],
  );
}
