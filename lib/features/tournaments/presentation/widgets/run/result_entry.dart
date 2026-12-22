import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../shared/theme/tournament_display_palette.dart';
import '../../../../../app/app_theme.dart';
import '../../../domain/tournament_models.dart';
import '../../utils/match_display_label.dart';
import '../../../domain/set_result_validation.dart';
import '../../../domain/match_result_policy.dart';
import '../../models/match_result.dart';
import 'set_result_dialog.dart';
import 'match_outcome_matrix_info.dart';
import 'kratzer_life_indicator.dart';
import 'best_performance_editor.dart';
import '../../../../statistics/domain/best_performance.dart';
import '../../../../statistics/presentation/tournament_match_statistics_page.dart';

class MatchResultTile extends StatelessWidget {
  const MatchResultTile({
    super.key,
    required this.match,
    required this.onEditResult,
    required this.canEditResult,
    this.tournament,
    this.originLabel,
    this.leadingLabel,
    this.showRoundLabel = true,
    this.compact = false,
    this.onPlayerTap,
    this.isRunning = false,
    this.isFocused = false,
    this.onStartSimulation,
  });

  final GroupMatch match;
  final void Function(GroupMatch match) onEditResult;
  final bool canEditResult;
  final CreatedTournament? tournament;
  final String? originLabel;
  final String? leadingLabel;
  final bool showRoundLabel;
  final bool compact;
  final ValueChanged<TournamentPlayer>? onPlayerTap;
  final bool isRunning;
  final bool isFocused;
  final VoidCallback? onStartSimulation;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final accent = appAccentColor(context);
    final canEdit = canEditResult && match.hasPlayers;
    String playerLabel(bool home) {
      return (home ? match.homePlayer : match.awayPlayer)?.name ??
          (match.allowsBye ? 'Freilos' : 'offen');
    }

    Widget playerName(bool home, {TextAlign textAlign = TextAlign.start}) {
      final player = home ? match.homePlayer : match.awayPlayer;
      final label = playerLabel(home);
      final winner = match.winner;
      final isWinner = match.hasResult && player != null && winner == player;
      final isLoser =
          match.hasResult && player != null && winner != null && !isWinner;
      final text = Align(
        alignment: textAlign == TextAlign.right
            ? Alignment.centerRight
            : Alignment.centerLeft,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: textAlign,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: isWinner
                ? const Color(0xFF4ED9A4)
                : isLoser
                ? const Color(0xFFFF7777)
                : null,
            fontWeight: isWinner ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      );
      if (player == null || onPlayerTap == null) {
        return SizedBox(height: 48, child: text);
      }
      return Tooltip(
        message: 'Begegnungen von ${player.name} anzeigen',
        child: InkWell(
          onTap: () => onPlayerTap!(player),
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(height: 48, child: text),
        ),
      );
    }

    final isLight = colorScheme.brightness == Brightness.light;
    final cardColor = isLight
        ? colorScheme.surfaceContainer
        : TournamentDisplayPalette.card;
    final borderColor = isRunning
        ? const Color(0xFF4ED9A4)
        : isFocused
        ? accent
        : isLight
        ? colorScheme.outlineVariant
        : colorScheme.outlineVariant.withAlpha(150);

    return MatchStatisticsTapTarget(
      match: match,
      tournament: tournament,
      child: Container(
        key: ValueKey(
          'match-result-tile-${match.round}-${match.homePlayer?.name}-'
          '${match.awayPlayer?.name}',
        ),
        decoration: BoxDecoration(
          color: cardColor,
          border: Border.all(
            color: borderColor,
            width: isRunning || isFocused ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 6 : 8,
            vertical: compact ? 0 : 2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isRunning)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF123D2D),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      match.boardNumber != null
                          ? 'Läuft an ${tournament?.boardDisplayName(match.boardNumber!) ?? 'Board ${match.boardNumber}'}'
                          : 'Läuft',
                      style: const TextStyle(
                        color: Color(0xFF4ED9A4),
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ),
              if (leadingLabel != null)
                Padding(
                  padding: const EdgeInsets.only(left: 2, top: 2),
                  child: Text(
                    matchDisplayLabel(leadingLabel, fallback: ''),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colorScheme.secondary,
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.only(bottom: compact ? 0 : 4),
                child: match.isKratzer
                    ? _KratzerPlayersRow(
                        match: match,
                        compact: compact,
                        onPlayerTap: onPlayerTap,
                        onResultTap: canEdit ? () => onEditResult(match) : null,
                      )
                    : match.isDecider && match.players.isNotEmpty
                    ? Column(
                        children: [
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              for (final player in match.players)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        match.hasResult &&
                                            match.winner == player
                                        ? const Color(0xFF174A36)
                                        : null,
                                    border: Border.all(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.outlineVariant,
                                    ),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Text(
                                    player.name,
                                    style: TextStyle(
                                      color:
                                          match.hasResult &&
                                              match.winner == player
                                          ? const Color(0xFF4ED9A4)
                                          : null,
                                      fontWeight:
                                          match.hasResult &&
                                              match.winner == player
                                          ? FontWeight.bold
                                          : null,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          _ScoreBadge(
                            match: match,
                            compact: compact,
                            onTap: canEdit
                                ? () => onEditResult(match)
                                : match.hasResult
                                ? () => MatchStatisticsTapTarget.open(
                                    context,
                                    match,
                                    tournament: tournament,
                                  )
                                : null,
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(child: playerName(true)),
                          _ScoreBadge(
                            match: match,
                            compact: compact,
                            onTap: canEdit
                                ? () => onEditResult(match)
                                : match.hasResult
                                ? () => MatchStatisticsTapTarget.open(
                                    context,
                                    match,
                                    tournament: tournament,
                                  )
                                : null,
                          ),
                          Expanded(
                            child: playerName(
                              false,
                              textAlign: TextAlign.right,
                            ),
                          ),
                        ],
                      ),
              ),
              if (onStartSimulation != null && !match.isResolved)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: onStartSimulation,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Simulation starten'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KratzerPlayersRow extends StatelessWidget {
  const _KratzerPlayersRow({
    required this.match,
    required this.compact,
    required this.onPlayerTap,
    required this.onResultTap,
  });

  final GroupMatch match;
  final bool compact;
  final ValueChanged<TournamentPlayer>? onPlayerTap;
  final VoidCallback? onResultTap;

  @override
  Widget build(BuildContext context) {
    final scratched = match.scratchedPlayer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final player in match.players)
              ActionChip(
                visualDensity: compact
                    ? VisualDensity.compact
                    : VisualDensity.standard,
                label: Text(
                  player.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                backgroundColor: player == scratched
                    ? Theme.of(context).colorScheme.errorContainer
                    : null,
                labelStyle: player == scratched
                    ? TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                        fontWeight: FontWeight.bold,
                      )
                    : null,
                onPressed: onPlayerTap == null
                    ? null
                    : () => onPlayerTap!(player),
              ),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: onResultTap,
            icon: Icon(
              scratched == null ? Icons.edit_outlined : Icons.warning_amber,
              size: 18,
            ),
            label: Text(
              scratched == null
                  ? 'Kratzer eintragen'
                  : 'Kratzer: ${scratched.name}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    );
  }
}

class KratzerResultDialog extends StatefulWidget {
  const KratzerResultDialog({
    super.key,
    required this.match,
    required this.currentLives,
    required this.maximumLives,
    this.displayStyle = KratzerLifeDisplayStyle.minimalist,
    this.tieBehavior = KratzerTieBehavior.allPlayersWithHighestScore,
  });

  final GroupMatch match;
  final Map<TournamentPlayer, int> currentLives;
  final int maximumLives;
  final KratzerLifeDisplayStyle displayStyle;
  final KratzerTieBehavior tieBehavior;

  @override
  State<KratzerResultDialog> createState() => _KratzerResultDialogState();
}

class _KratzerResultDialogState extends State<KratzerResultDialog> {
  late final Map<TournamentPlayer, int> _changes;
  late final Map<TournamentPlayer, int> _startingLives;

  List<TournamentPlayer> get _eligible =>
      widget.match.scratchEligiblePlayers.isEmpty
      ? widget.match.players
      : widget.match.scratchEligiblePlayers;

  @override
  void initState() {
    super.initState();
    final oldChanges = <TournamentPlayer, int>{
      for (final change in widget.match.kratzerLifeChanges)
        change.player: change.amount,
    };
    if (oldChanges.isEmpty && widget.match.scratchedPlayer != null) {
      oldChanges[widget.match.scratchedPlayer!] = 1;
    }
    for (final bonus in widget.match.kratzerBonusLives) {
      oldChanges.update(
        bonus.player,
        (amount) => amount - 1,
        ifAbsent: () => -1,
      );
    }
    _startingLives = {
      for (final player in _eligible)
        player:
            (widget.currentLives[player] ?? widget.maximumLives) +
            (oldChanges[player] ?? 0),
    };
    _changes = {
      for (final player in _eligible) player: oldChanges[player] ?? 0,
    };
  }

  int _previewLives(TournamentPlayer player) {
    final currentLives = widget.currentLives[player] ?? widget.maximumLives;
    final maximumDisplayLives = currentLives > widget.maximumLives
        ? currentLives
        : widget.maximumLives;
    return (_startingLives[player]! - _changes[player]!)
        .clamp(0, maximumDisplayLives)
        .toInt();
  }

  void _adjust(TournamentPlayer player, int amount) {
    final lives = _previewLives(player);
    if (amount > 0 && lives == 0) return;
    if (amount < 0 && lives >= widget.maximumLives) return;
    setState(() => _changes.update(player, (current) => current + amount));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    constraints: const BoxConstraints(maxWidth: 760),
    title: const Text('Kratzer eintragen'),
    content: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 720,
        maxHeight: MediaQuery.sizeOf(context).height * 0.65,
      ),
      child: SizedBox(
        width: (MediaQuery.sizeOf(context).width - 64)
            .clamp(0.0, 720.0)
            .toDouble(),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Passe den Lebensstand pro Teilnehmer an.'),
              const SizedBox(height: 4),
              Text(
                'Ausgewähltes Verhalten bei Gleichstand: ${switch (widget.tieBehavior) {
                  KratzerTieBehavior.lastPlayerWithHighestScore => 'Letzter Spieler mit identischer Punktzahl erhält Kratzer',
                  KratzerTieBehavior.allPlayersWithHighestScore => 'Alle Spieler mit höchster Punktzahl erhalten Kratzer',
                }}',
              ),
              const SizedBox(height: 8),
              for (final player in _eligible)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      SizedBox(
                        width: 130,
                        child: Tooltip(
                          message: player.name,
                          child: Text(
                            player.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      OutlinedButton(
                        key: ValueKey('kratzer-result-remove-${player.name}'),
                        onPressed: _previewLives(player) >= widget.maximumLives
                            ? null
                            : () => _adjust(player, -1),
                        child: const Text('-1 Kratzer'),
                      ),
                      KratzerLifeIndicator(
                        lives: _previewLives(player),
                        maximumLives: widget.maximumLives,
                        style: widget.displayStyle,
                        changed: _changes[player] != 0,
                      ),
                      OutlinedButton(
                        key: ValueKey('kratzer-result-add-${player.name}'),
                        onPressed: _previewLives(player) <= 0
                            ? null
                            : () => _adjust(player, 1),
                        child: const Text('+1 Kratzer'),
                      ),
                    ],
                  ),
                ),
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
      if (_changes.values.any((amount) => amount != 0))
        TextButton(
          onPressed: () => setState(() {
            for (final player in _eligible) {
              _changes[player] = 0;
            }
          }),
          child: const Text('Zurücksetzen'),
        ),
      if (widget.match.hasResult)
        TextButton(
          onPressed: () => Navigator.pop(context, const MatchResult.cleared()),
          child: const Text('Eintrag entfernen'),
        ),
      FilledButton(
        onPressed: () {
          final changes = [
            for (final entry in _changes.entries)
              if (entry.value != 0)
                KratzerLifeChange(player: entry.key, amount: entry.value),
          ];
          Navigator.pop(
            context,
            MatchResult.kratzer(
              changes.where((change) => change.amount > 0).firstOrNull?.player,
              kratzerLifeChanges: List.unmodifiable(changes),
            ),
          );
        },
        child: const Text('Kratzer speichern'),
      ),
    ],
  );
}

class ResultDialog extends StatefulWidget {
  const ResultDialog({
    super.key,
    required this.match,
    this.format = const TournamentGameFormat(),
    this.allowAdministration = true,
    this.requiresWinner = false,
  });

  final TournamentGameFormat format;
  final bool allowAdministration;
  final bool requiresWinner;

  final GroupMatch match;

  @override
  State<ResultDialog> createState() => _ResultDialogState();
}

class _ResultDialogState extends State<ResultDialog> {
  String? _error;
  MatchOutcome _selectedOutcome = MatchOutcome.regular;
  String? _selectedOutcomeWinner;
  int _nonRegularScoreTapCount = 0;
  bool _recordBestPerformances = false;
  List<BestPerformance> _bestPerformances = [];
  final _bestPerformanceKey = GlobalKey<BestPerformanceEditorState>();
  late final TextEditingController _homeLegsController;
  late final TextEditingController _awayLegsController;
  late final TextEditingController _outcomeReasonController;
  late final FocusNode _homeFocusNode;
  late final FocusNode _awayFocusNode;

  int get _maxLegs => widget.format.bestOfLegs ~/ 2 + 1;
  bool get _isSharedDecider =>
      widget.match.isDecider && widget.match.players.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _bestPerformances = [...widget.match.bestPerformances];
    _selectedOutcome = _isSharedDecider
        ? MatchOutcome.sharedDecider
        : widget.match.matchOutcome;
    _selectedOutcomeWinner = widget.match.outcomeWinnerParticipantId;
    _recordBestPerformances = _bestPerformances.isNotEmpty;
    _homeLegsController = TextEditingController(
      text: widget.match.homeLegs?.toString() ?? '0',
    );
    _awayLegsController = TextEditingController(
      text: widget.match.awayLegs?.toString() ?? '0',
    );
    _outcomeReasonController = TextEditingController(
      text: widget.match.outcomeReason ?? '',
    );
    _homeFocusNode = FocusNode();
    _awayFocusNode = FocusNode();
    _homeFocusNode.addListener(() {
      if (_homeFocusNode.hasFocus) {
        _selectInitialZero(_homeLegsController);
      }
    });
    _awayFocusNode.addListener(() {
      if (_awayFocusNode.hasFocus) {
        _selectInitialZero(_awayLegsController);
      }
    });
    _homeLegsController.addListener(_onLegsChanged);
    _awayLegsController.addListener(_onLegsChanged);
  }

  @override
  void dispose() {
    _homeLegsController.removeListener(_onLegsChanged);
    _awayLegsController.removeListener(_onLegsChanged);
    _homeFocusNode.dispose();
    _awayFocusNode.dispose();
    _homeLegsController.dispose();
    _awayLegsController.dispose();
    _outcomeReasonController.dispose();
    super.dispose();
  }

  void _onLegsChanged() {
    setState(() => _error = null);
  }

  String? _provisionalWinnerName() {
    final homeLegs = int.tryParse(_homeLegsController.text);
    final awayLegs = int.tryParse(_awayLegsController.text);
    if (homeLegs == null ||
        awayLegs == null ||
        homeLegs == awayLegs ||
        !isValidLegResult(
          widget.format,
          homeLegs: homeLegs,
          awayLegs: awayLegs,
        )) {
      return null;
    }
    return homeLegs > awayLegs
        ? (widget.match.homePlayer?.name ?? 'Heim')
        : (widget.match.awayPlayer?.name ?? 'Gast');
  }

  void _selectInitialZero(TextEditingController controller) {
    if (controller.text != '0') return;
    controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: controller.text.length,
    );
  }

  void _save() {
    if (_selectedOutcome != MatchOutcome.regular &&
        _selectedOutcome != MatchOutcome.draw) {
      if ((_selectedOutcome == MatchOutcome.walkover ||
              _selectedOutcome == MatchOutcome.forfeit ||
              _selectedOutcome == MatchOutcome.disqualified ||
              _selectedOutcome == MatchOutcome.sharedDecider) &&
          _selectedOutcomeWinner == null) {
        setState(() => _error = 'Bitte den Sieger auswählen.');
        return;
      }
      if (_selectedOutcome == MatchOutcome.disqualified &&
          _outcomeReasonController.text.trim().isEmpty) {
        setState(
          () =>
              _error = 'Bitte bei einer Disqualifikation einen Grund angeben.',
        );
        return;
      }
      final outcomeError = MatchResultPolicy.validateOutcome(
        outcome: _selectedOutcome,
        winnerParticipantId: _selectedOutcomeWinner,
        outcomeReason: _selectedOutcome == MatchOutcome.disqualified
            ? _outcomeReasonController.text.trim()
            : null,
        match: widget.match,
        winnerRequired: widget.requiresWinner || widget.match.isDecider,
      );
      if (outcomeError != null) {
        setState(() => _error = outcomeError);
        return;
      }
      Navigator.of(context).pop(
        MatchResult.outcomeStatus(
          outcome: _selectedOutcome,
          outcomeWinnerParticipantId: _selectedOutcomeWinner,
          outcomeReason: _selectedOutcome == MatchOutcome.disqualified
              ? _outcomeReasonController.text.trim()
              : null,
          bestPerformances: widget.match.bestPerformances,
        ),
      );
      return;
    }
    final homeLegs = int.tryParse(_homeLegsController.text);
    final awayLegs = int.tryParse(_awayLegsController.text);
    if (homeLegs == null || awayLegs == null) {
      setState(
        () => _error =
            'Das Ergebnis muss zum Spielformat passen; pro Seite sind höchstens $_maxLegs Legs möglich.',
      );
      return;
    }
    final resultError = MatchResultPolicy.validateLegResult(
      format: widget.format,
      homeLegs: homeLegs,
      awayLegs: awayLegs,
      winnerRequired: widget.requiresWinner || widget.match.isDecider,
    );
    if (resultError != null) {
      setState(() => _error = resultError);
      return;
    }
    if (_recordBestPerformances &&
        !(_bestPerformanceKey.currentState?.commitPending() ?? true)) {
      setState(
        () =>
            _error = 'Bitte einen gültigen Wert für die Bestleistung eingeben.',
      );
      return;
    }

    Navigator.of(context).pop(
      MatchResult(
        homeLegs: homeLegs,
        awayLegs: awayLegs,
        bestPerformances: _bestPerformances,
      ),
    );
  }

  Widget _stepperSuffix(TextEditingController controller, int max) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          canRequestFocus: false,
          onTap: () {
            final current = int.tryParse(controller.text) ?? 0;
            if (current < max) {
              controller.text = '${current + 1}';
              controller.selection = TextSelection(
                baseOffset: 0,
                extentOffset: controller.text.length,
              );
            }
          },
          child: const Icon(Icons.arrow_drop_up, size: 22),
        ),
        InkWell(
          canRequestFocus: false,
          onTap: () {
            final current = int.tryParse(controller.text) ?? 0;
            if (current > 0) {
              controller.text = '${current - 1}';
              controller.selection = TextSelection(
                baseOffset: 0,
                extentOffset: controller.text.length,
              );
            }
          },
          child: const Icon(Icons.arrow_drop_down, size: 22),
        ),
      ],
    );
  }

  void _recordNonRegularScoreAttempt() {
    if (_selectedOutcome == MatchOutcome.regular ||
        _selectedOutcome == MatchOutcome.draw) {
      return;
    }
    setState(() => _nonRegularScoreTapCount++);
  }

  void _showOutcomeInfoDialog() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Ergebnisarten und ihre Folgen'),
        content: const SingleChildScrollView(
          child: SizedBox(width: 460, child: MatchOutcomeMatrixInfo()),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Schließen'),
          ),
        ],
      ),
    );
  }

  Widget _quickLegButtons(
    TextEditingController controller, {
    required String side,
  }) {
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (var value = 0; value <= _maxLegs; value++)
          SizedBox(
            width: 48,
            height: 48,
            child: OutlinedButton(
              key: ValueKey('leg-quick-$side-$value'),
              onPressed: () {
                _recordNonRegularScoreAttempt();
                controller.text = '$value';
                controller.selection = TextSelection.collapsed(
                  offset: controller.text.length,
                );
              },
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(48, 48),
                padding: EdgeInsets.zero,
              ),
              child: Text('$value'),
            ),
          ),
      ],
    );
  }

  void _annul() {
    Navigator.of(context).pop(
      MatchResult.annulled(bestPerformances: widget.match.bestPerformances),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.format.bestOfSets > 1) {
      return SetResultDialog(
        match: widget.match,
        format: widget.format,
        allowAdministration: widget.allowAdministration,
        requiresWinner: widget.requiresWinner,
      );
    }
    final provisionalWinner = _provisionalWinnerName();
    return AlertDialog(
      title: const Text('Ergebnis eingeben'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (widget.allowAdministration && !_isSharedDecider)
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: DropdownButtonFormField<MatchOutcome>(
                      key: const ValueKey('match-outcome-selector'),
                      initialValue: _selectedOutcome,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Abschlussart',
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: MatchOutcome.regular,
                          child: MatchOutcomeTooltipItem(
                            outcome: MatchOutcome.regular,
                            label: 'Reguläres Ergebnis',
                          ),
                        ),
                        if (widget.match.homePlayer != null ||
                            widget.match.awayPlayer != null) ...[
                          const DropdownMenuItem(
                            value: MatchOutcome.walkover,
                            child: MatchOutcomeTooltipItem(
                              outcome: MatchOutcome.walkover,
                              label: 'Nichtantritt',
                            ),
                          ),
                          const DropdownMenuItem(
                            value: MatchOutcome.forfeit,
                            child: MatchOutcomeTooltipItem(
                              outcome: MatchOutcome.forfeit,
                              label: 'Aufgabe während des Matches',
                            ),
                          ),
                          const DropdownMenuItem(
                            value: MatchOutcome.disqualified,
                            child: MatchOutcomeTooltipItem(
                              outcome: MatchOutcome.disqualified,
                              label: 'Disqualifikation · kein regulärer Sieg',
                            ),
                          ),
                        ],
                        if (widget.match.isDecider &&
                            widget.match.players.isNotEmpty &&
                            widget.match.players.length >= 2 &&
                            widget.match.players.length <= 4)
                          const DropdownMenuItem(
                            value: MatchOutcome.sharedDecider,
                            child: MatchOutcomeTooltipItem(
                              outcome: MatchOutcome.sharedDecider,
                              label: 'Gemeinsames Stechen · Sieger auswählen',
                            ),
                          ),
                        const DropdownMenuItem(
                          value: MatchOutcome.abandoned,
                          child: MatchOutcomeTooltipItem(
                            outcome: MatchOutcome.abandoned,
                            label: 'Abgebrochen · Wiederholung offen',
                          ),
                        ),
                        const DropdownMenuItem(
                          value: MatchOutcome.voided,
                          child: MatchOutcomeTooltipItem(
                            outcome: MatchOutcome.voided,
                            label: 'Annulliert · ohne Wertung',
                          ),
                        ),
                      ],
                      onChanged: (outcome) => setState(() {
                        _selectedOutcome = outcome ?? MatchOutcome.regular;
                        _nonRegularScoreTapCount = 0;
                        _error = null;
                      }),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    key: const ValueKey('match-outcome-help-button'),
                    tooltip: 'Ergebnisarten und ihre Folgen',
                    onPressed: _showOutcomeInfoDialog,
                    icon: const Icon(Icons.help_outline),
                  ),
                ],
              ),
            if (_nonRegularScoreTapCount >= 3 &&
                _selectedOutcome != MatchOutcome.regular &&
                _selectedOutcome != MatchOutcome.draw)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Card(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Wollten Sie ein Ergebnis eintragen? Ändern Sie die Abschlussart auf „Reguläres Ergebnis“.',
                          style: TextStyle(
                            color: Theme.of(
                              context,
                            ).colorScheme.onSecondaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextButton(
                          onPressed: () => setState(() {
                            _selectedOutcome = MatchOutcome.regular;
                            _nonRegularScoreTapCount = 0;
                            _error = null;
                          }),
                          child: const Text('Auf Reguläres Ergebnis wechseln'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (_isSharedDecider)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text('Gemeinsames Stechen: einen Sieger auswählen.'),
              ),
            if (_isSharedDecider ||
                widget.allowAdministration &&
                    (_selectedOutcome == MatchOutcome.walkover ||
                        _selectedOutcome == MatchOutcome.forfeit ||
                        _selectedOutcome == MatchOutcome.disqualified ||
                        _selectedOutcome == MatchOutcome.sharedDecider)) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const ValueKey('match-outcome-winner-selector'),
                initialValue: _selectedOutcomeWinner,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Sieger'),
                items: [
                  for (final player in [
                    widget.match.homePlayer,
                    widget.match.awayPlayer,
                    ...widget.match.players,
                  ])
                    if (player != null)
                      DropdownMenuItem(
                        value: player.tournamentIdentity,
                        child: Text(player.name),
                      ),
                ],
                onChanged: (winner) => setState(() {
                  _selectedOutcomeWinner = winner;
                  _error = null;
                }),
              ),
            ],
            if (_selectedOutcome == MatchOutcome.disqualified)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextField(
                  key: const ValueKey('match-outcome-reason'),
                  controller: _outcomeReasonController,
                  decoration: const InputDecoration(
                    labelText: 'Grund der Disqualifikation',
                    hintText: 'Optionaler Hinweis, Pflichtangabe',
                  ),
                  maxLines: 2,
                  onChanged: (_) => setState(() => _error = null),
                ),
              ),
            if (!_isSharedDecider && widget.format.allowsDraws)
              Text(
                widget.match.isDecider
                    ? 'Entscheidungsspiel: bei Gleichstand ein zusätzliches Leg spielen.'
                    : 'Unentschieden: 1 Punkt je Teilnehmer',
              ),
            const SizedBox(height: 12),
            Text(
              widget.match.participantLabel,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            if (!_isSharedDecider && provisionalWinner != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Sieger: $provisionalWinner',
                  key: const ValueKey('provisional-winner'),
                  style: TextStyle(
                    color: appAccentColor(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            if (!_isSharedDecider) ...[
              const SizedBox(height: 16),
              Builder(
                builder: (context) {
                  final maxLegs = _maxLegs;
                  return Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              key: const ValueKey('home-legs-field'),
                              controller: _homeLegsController,
                              focusNode: _homeFocusNode,
                              autofocus: true,
                              onTap: () {
                                _recordNonRegularScoreAttempt();
                                _selectInitialZero(_homeLegsController);
                              },
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.next,
                              inputFormatters: [
                                _ScoreLimitInputFormatter(maxLegs),
                              ],
                              onSubmitted: (_) {
                                _awayFocusNode.requestFocus();
                                _selectInitialZero(_awayLegsController);
                              },
                              decoration: InputDecoration(
                                border: const OutlineInputBorder(),
                                labelText:
                                    widget.match.homePlayer?.name ?? 'offen',
                                suffixIcon: _stepperSuffix(
                                  _homeLegsController,
                                  maxLegs,
                                ),
                              ),
                            ),
                            if (widget.format.bestOfLegs <= 5)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: _quickLegButtons(
                                  _homeLegsController,
                                  side: 'home',
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              key: const ValueKey('away-legs-field'),
                              controller: _awayLegsController,
                              focusNode: _awayFocusNode,
                              onTap: () {
                                _recordNonRegularScoreAttempt();
                                _selectInitialZero(_awayLegsController);
                              },
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.done,
                              inputFormatters: [
                                _ScoreLimitInputFormatter(maxLegs),
                              ],
                              onSubmitted: (_) => _save(),
                              decoration: InputDecoration(
                                border: const OutlineInputBorder(),
                                labelText:
                                    widget.match.awayPlayer?.name ?? 'offen',
                                suffixIcon: _stepperSuffix(
                                  _awayLegsController,
                                  maxLegs,
                                ),
                              ),
                            ),
                            if (widget.format.bestOfLegs <= 5)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: _quickLegButtons(
                                  _awayLegsController,
                                  side: 'away',
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _recordBestPerformances,
                title: const Text('Bestleistung erfassen'),
                onChanged: (value) => setState(() {
                  _recordBestPerformances = value ?? false;
                }),
              ),
              if (_recordBestPerformances)
                BestPerformanceEditor(
                  key: _bestPerformanceKey,
                  match: widget.match,
                  initial: _bestPerformances,
                  onChanged: (items) => _bestPerformances = items,
                ),
            ],
          ],
        ),
      ),
      actions: [
        if (widget.allowAdministration &&
            (widget.match.homeLegs != null ||
                widget.match.awayLegs != null ||
                widget.match.isAnnulled))
          TextButton.icon(
            onPressed: () => Navigator.of(context).pop(
              MatchResult.cleared(
                bestPerformances: widget.match.bestPerformances,
              ),
            ),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Ergebnis entfernen'),
          ),
        if (widget.allowAdministration)
          TextButton.icon(
            onPressed: _annul,
            icon: const Icon(Icons.block_outlined),
            label: const Text('Begegnung annullieren'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(onPressed: _save, child: const Text('Speichern')),
      ],
    );
  }
}

class _ScoreLimitInputFormatter extends TextInputFormatter {
  const _ScoreLimitInputFormatter(this.maximum);

  final int maximum;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) return newValue;
    final value = int.tryParse(newValue.text);
    return value != null && value <= maximum ? newValue : oldValue;
  }
}

class _ScoreBadge extends StatelessWidget {
  const _ScoreBadge({required this.match, required this.compact, this.onTap});

  final GroupMatch match;
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final badge = Container(
      width: match.isAnnulled
          ? 72
          : compact
          ? 40
          : 48,
      height: compact ? 32 : 36,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: match.isAnnulled
            ? colorScheme.errorContainer
            : match.hasResult
            ? colorScheme.primaryContainer
            : colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        match.isAnnulled
            ? 'annulliert'
            : match.hasResult
            ? match.scoreLabel
            : '-:-',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: compact ? 11 : 12,
        ),
      ),
    );

    if (onTap == null) {
      return SizedBox(width: 48, height: 48, child: Center(child: badge));
    }

    return Tooltip(
      message: match.hasResult ? 'Ergebnis bearbeiten' : 'Ergebnis eingeben',
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: SizedBox(width: 48, height: 48, child: Center(child: badge)),
      ),
    );
  }
}
