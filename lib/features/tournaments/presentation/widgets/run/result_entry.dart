import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../shared/theme/tournament_display_palette.dart';
import '../../../../../app/app_theme.dart';
import '../../../domain/tournament_models.dart';
import '../../utils/match_display_label.dart';
import '../../../domain/set_result_validation.dart';
import '../../models/match_result.dart';
import 'set_result_dialog.dart';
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
    this.enabledBonusTypes = const [],
  });

  final GroupMatch match;
  final List<KratzerBonusLifeType> enabledBonusTypes;

  @override
  State<KratzerResultDialog> createState() => _KratzerResultDialogState();
}

class _KratzerResultDialogState extends State<KratzerResultDialog> {
  late final Map<TournamentPlayer, TextEditingController> _lifeChanges;
  late final List<KratzerBonusLife> _bonuses = [
    ...widget.match.kratzerBonusLives,
  ];

  List<TournamentPlayer> get _eligible =>
      widget.match.scratchEligiblePlayers.isEmpty
      ? widget.match.players
      : widget.match.scratchEligiblePlayers;

  @override
  void initState() {
    super.initState();
    final previous = {
      for (final change in widget.match.kratzerLifeChanges)
        change.player: change.amount,
    };
    if (previous.isEmpty && widget.match.scratchedPlayer != null) {
      previous[widget.match.scratchedPlayer!] = 1;
    }
    _lifeChanges = {
      for (final player in _eligible)
        player: TextEditingController(text: previous[player]?.toString() ?? ''),
    };
  }

  @override
  void dispose() {
    for (final controller in _lifeChanges.values) {
      controller.dispose();
    }
    super.dispose();
  }

  List<KratzerLifeChange> get _parsedLifeChanges => [
    for (final entry in _lifeChanges.entries)
      if (int.tryParse(entry.value.text.trim()) case final amount?
          when amount != 0)
        KratzerLifeChange(player: entry.key, amount: amount),
  ];

  @override
  Widget build(BuildContext context) {
    final eligible = _eligible;
    final bonusTypes = {
      ...widget.enabledBonusTypes,
      for (final bonus in _bonuses) bonus.type,
    }.toList();
    return AlertDialog(
      title: const Text('Kratzer eintragen'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Trage für jeden Teilnehmer die Änderung ein: positive Werte kosten Leben, negative Werte geben Leben zurück (z. B. -1 bei einem 180er-Check).',
            ),
            const SizedBox(height: 8),
            for (final player in eligible)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  key: ValueKey(
                    'kratzer-result-change-${player.profileId ?? player.name}',
                  ),
                  controller: _lifeChanges[player],
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: true,
                  ),
                  decoration: InputDecoration(
                    labelText: player.name,
                    helperText: 'Kratzer / Leben (+/-)',
                    border: const OutlineInputBorder(),
                    errorText:
                        _lifeChanges[player]!.text.trim().isEmpty ||
                            int.tryParse(_lifeChanges[player]!.text.trim()) !=
                                null
                        ? null
                        : 'Ganze Zahl eingeben',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            if (bonusTypes.isNotEmpty) ...[
              const Divider(height: 24),
              Text('Bonusleben', style: Theme.of(context).textTheme.titleSmall),
              for (var index = 0; index < _bonuses.length; index++)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<KratzerBonusLifeType>(
                        key: ValueKey(
                          'kratzer-bonus-type-$index-${_bonuses[index].type.name}',
                        ),
                        initialValue: _bonuses[index].type,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Auslöser',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          for (final type in bonusTypes)
                            DropdownMenuItem(
                              value: type,
                              child: Text(_bonusTypeLabel(type)),
                            ),
                        ],
                        onChanged: (type) {
                          if (type == null) return;
                          setState(() {
                            _bonuses[index] = KratzerBonusLife(
                              player: _bonuses[index].player,
                              type: type,
                            );
                          });
                        },
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<TournamentPlayer>(
                              key: ValueKey(
                                'kratzer-bonus-player-$index-${_bonuses[index].player.profileId ?? _bonuses[index].player.name}',
                              ),
                              initialValue: _bonuses[index].player,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Teilnehmer',
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (final player in eligible)
                                  DropdownMenuItem(
                                    value: player,
                                    child: Text(
                                      player.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (player) {
                                if (player == null) return;
                                setState(() {
                                  _bonuses[index] = KratzerBonusLife(
                                    player: player,
                                    type: _bonuses[index].type,
                                  );
                                });
                              },
                            ),
                          ),
                          IconButton(
                            tooltip: 'Bonusleben entfernen',
                            onPressed: () =>
                                setState(() => _bonuses.removeAt(index)),
                            icon: const Icon(Icons.delete_outline),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed:
                      eligible.isEmpty || widget.enabledBonusTypes.isEmpty
                      ? null
                      : () => setState(() {
                          _bonuses.add(
                            KratzerBonusLife(
                              player: eligible.first,
                              type: widget.enabledBonusTypes.first,
                            ),
                          );
                        }),
                  icon: const Icon(Icons.add),
                  label: const Text('Bonusleben hinzufügen'),
                ),
              ),
              const Text(
                'Jeder Eintrag vergibt ein zusätzliches Leben. Mehrere Bonusleben pro Partie sind möglich.',
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Abbrechen'),
        ),
        if (widget.match.hasResult)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, const MatchResult.cleared()),
            child: const Text('Eintrag entfernen'),
          ),
        FilledButton(
          onPressed:
              _lifeChanges.values.every(
                    (controller) =>
                        controller.text.trim().isEmpty ||
                        int.tryParse(controller.text.trim()) != null,
                  ) &&
                  _parsedLifeChanges.isNotEmpty
              ? () {
                  final changes = _parsedLifeChanges;
                  Navigator.pop(
                    context,
                    MatchResult.kratzer(
                      changes
                          .where((change) => change.amount > 0)
                          .firstOrNull
                          ?.player,
                      kratzerBonusLives: List.unmodifiable(_bonuses),
                      kratzerLifeChanges: List.unmodifiable(changes),
                    ),
                  );
                }
              : null,
          child: const Text('Kratzer speichern'),
        ),
      ],
    );
  }

  String _bonusTypeLabel(KratzerBonusLifeType type) => switch (type) {
    KratzerBonusLifeType.score180 => '180',
    KratzerBonusLifeType.highFinish => 'High Finish',
  };
}

class ResultDialog extends StatefulWidget {
  const ResultDialog({
    super.key,
    required this.match,
    this.format = const TournamentGameFormat(),
    this.allowAdministration = true,
  });

  final TournamentGameFormat format;
  final bool allowAdministration;

  final GroupMatch match;

  @override
  State<ResultDialog> createState() => _ResultDialogState();
}

class _ResultDialogState extends State<ResultDialog> {
  String? _error;
  bool _recordBestPerformances = false;
  List<BestPerformance> _bestPerformances = [];
  final _bestPerformanceKey = GlobalKey<BestPerformanceEditorState>();
  late final TextEditingController _homeLegsController;
  late final TextEditingController _awayLegsController;
  late final FocusNode _homeFocusNode;
  late final FocusNode _awayFocusNode;

  int get _maxLegs => widget.format.bestOfLegs ~/ 2 + 1;

  @override
  void initState() {
    super.initState();
    _bestPerformances = [...widget.match.bestPerformances];
    _recordBestPerformances = _bestPerformances.isNotEmpty;
    _homeLegsController = TextEditingController(
      text: widget.match.homeLegs?.toString() ?? '0',
    );
    _awayLegsController = TextEditingController(
      text: widget.match.awayLegs?.toString() ?? '0',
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
    final homeLegs = int.tryParse(_homeLegsController.text);
    final awayLegs = int.tryParse(_awayLegsController.text);
    if (homeLegs == null ||
        awayLegs == null ||
        !isValidLegResult(
          widget.format,
          homeLegs: homeLegs,
          awayLegs: awayLegs,
        )) {
      setState(
        () => _error =
            'Das Ergebnis muss zum Spielformat passen; pro Seite sind höchstens $_maxLegs Legs möglich.',
      );
      return;
    }
    if (widget.match.isDecider && homeLegs == awayLegs) {
      setState(
        () => _error =
            'Unentschieden nur bei gerader Leg-Zahl und vollständig gespieltem Match. Entscheidungsspiele benötigen einen Sieger.',
      );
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
        bestPerformances: _recordBestPerformances
            ? _bestPerformances
            : const [],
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
    Navigator.of(context).pop(const MatchResult.annulled());
  }

  @override
  Widget build(BuildContext context) {
    if (widget.format.bestOfSets > 1) {
      return SetResultDialog(
        match: widget.match,
        format: widget.format,
        allowAdministration: widget.allowAdministration,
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
            if (widget.format.allowsDraws)
              Text(
                widget.match.isDecider
                    ? 'Entscheidungsspiel: bei Gleichstand ein zusätzliches Leg spielen.'
                    : 'Unentschieden: 1 Punkt je Teilnehmer',
              ),
            Text(
              '${widget.match.homePlayer?.name ?? 'offen'} vs '
              '${widget.match.awayPlayer?.name ?? 'offen'}',
            ),
            if (provisionalWinner != null)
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
                            onTap: () =>
                                _selectInitialZero(_homeLegsController),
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
                            onTap: () =>
                                _selectInitialZero(_awayLegsController),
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
                if (!_recordBestPerformances) _bestPerformances = [];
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
        ),
      ),
      actions: [
        if (widget.allowAdministration &&
            (widget.match.homeLegs != null ||
                widget.match.awayLegs != null ||
                widget.match.isAnnulled))
          TextButton.icon(
            onPressed: () =>
                Navigator.of(context).pop(const MatchResult.cleared()),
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
