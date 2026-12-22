import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../domain/tournament_models.dart';
import '../../../domain/set_result_validation.dart';
import '../../../domain/match_result_policy.dart';
import '../../models/match_result.dart';
import 'best_performance_editor.dart';
import '../../../../statistics/domain/best_performance.dart';
import 'match_outcome_matrix_info.dart';

class SetResultDialog extends StatefulWidget {
  const SetResultDialog({
    super.key,
    required this.match,
    required this.format,
    this.allowAdministration = true,
    this.requiresWinner = false,
  });
  final bool allowAdministration;
  final bool requiresWinner;
  final GroupMatch match;
  final TournamentGameFormat format;
  @override
  State<SetResultDialog> createState() => _SetResultDialogState();
}

class _SetResultDialogState extends State<SetResultDialog> {
  late final List<TextEditingController> fields;
  late final List<FocusNode> focusNodes;
  String? error;
  MatchOutcome selectedOutcome = MatchOutcome.regular;
  String? selectedOutcomeWinner;
  bool recordBestPerformances = false;
  List<BestPerformance> bestPerformances = [];
  late final TextEditingController outcomeReasonController;
  final _bestPerformanceKey = GlobalKey<BestPerformanceEditorState>();
  bool get isSharedDecider =>
      widget.match.isDecider && widget.match.players.isNotEmpty;
  @override
  void initState() {
    super.initState();
    bestPerformances = [...widget.match.bestPerformances];
    selectedOutcome = isSharedDecider
        ? MatchOutcome.sharedDecider
        : widget.match.matchOutcome;
    selectedOutcomeWinner = widget.match.outcomeWinnerParticipantId;
    recordBestPerformances = bestPerformances.isNotEmpty;
    outcomeReasonController = TextEditingController(
      text: widget.match.outcomeReason ?? '',
    );
    fields = [
      for (final value in [
        widget.match.homeSets,
        widget.match.awaySets,
        widget.match.homeLegs,
        widget.match.awayLegs,
      ])
        TextEditingController(text: value?.toString() ?? '0'),
    ];
    focusNodes = List.generate(4, (index) {
      final fn = FocusNode();
      fn.addListener(() {
        if (fn.hasFocus) {
          _selectDefaultZero(index);
        }
      });
      return fn;
    });
  }

  @override
  void dispose() {
    for (final fn in focusNodes) {
      fn.dispose();
    }
    for (final field in fields) {
      field.dispose();
    }
    outcomeReasonController.dispose();
    super.dispose();
  }

  Widget _stepperSuffix(TextEditingController controller, int Function() max) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          canRequestFocus: false,
          onTap: () {
            final current = int.tryParse(controller.text) ?? 0;
            if (current < max()) {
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

  void save() {
    if (selectedOutcome != MatchOutcome.regular &&
        selectedOutcome != MatchOutcome.draw) {
      if (selectedOutcome == MatchOutcome.disqualified &&
          outcomeReasonController.text.trim().isEmpty) {
        setState(
          () => error = 'Bitte bei einer Disqualifikation einen Grund angeben.',
        );
        return;
      }
      final outcomeError = MatchResultPolicy.validateOutcome(
        outcome: selectedOutcome,
        winnerParticipantId: selectedOutcomeWinner,
        outcomeReason: selectedOutcome == MatchOutcome.disqualified
            ? outcomeReasonController.text.trim()
            : null,
        match: widget.match,
        winnerRequired: widget.requiresWinner || widget.match.isDecider,
      );
      if (outcomeError != null) {
        setState(() => error = outcomeError);
        return;
      }
      Navigator.of(context).pop(
        MatchResult.outcomeStatus(
          outcome: selectedOutcome,
          outcomeWinnerParticipantId: selectedOutcomeWinner,
          outcomeReason: selectedOutcome == MatchOutcome.disqualified
              ? outcomeReasonController.text.trim()
              : null,
          bestPerformances: widget.match.bestPerformances,
        ),
      );
      return;
    }
    final values = fields.map((f) => int.tryParse(f.text)).toList();
    if (values.any((v) => v == null) ||
        !isValidSetResult(
          widget.format,
          homeSets: values[0]!,
          awaySets: values[1]!,
          homeLegs: values[2]!,
          awayLegs: values[3]!,
        )) {
      setState(
        () => error =
            'Bitte ein vollständiges Set-Ergebnis mit dazu passenden Leg-Summen eingeben.',
      );
      return;
    }
    if (recordBestPerformances &&
        !(_bestPerformanceKey.currentState?.commitPending() ?? true)) {
      setState(
        () =>
            error = 'Bitte einen gültigen Wert für die Bestleistung eingeben.',
      );
      return;
    }
    Navigator.of(context).pop(
      MatchResult(
        homeSets: values[0],
        awaySets: values[1],
        homeLegs: values[2],
        awayLegs: values[3],
        bestPerformances: bestPerformances,
      ),
    );
  }

  Widget scoreRow(String label, int start) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label),
      const SizedBox(height: 8),
      Row(
        children: [
          for (var i = 0; i < 2; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(
              child: Builder(
                builder: (context) {
                  final index = start + i;
                  return TextField(
                    key: ValueKey('set-result-$index'),
                    controller: fields[index],
                    focusNode: focusNodes[index],
                    autofocus: index == 0,
                    keyboardType: TextInputType.number,
                    textInputAction: index < 3
                        ? TextInputAction.next
                        : TextInputAction.done,
                    inputFormatters: [
                      _ScoreLimitInputFormatter(() => _maximumFor(index)),
                    ],
                    onTap: () => _selectDefaultZero(index),
                    onSubmitted: (_) {
                      if (index < 3) {
                        focusNodes[index + 1].requestFocus();
                        _selectDefaultZero(index + 1);
                      } else {
                        save();
                      }
                    },
                    decoration: InputDecoration(
                      border: const OutlineInputBorder(),
                      labelText: i == 0
                          ? widget.match.homePlayer?.name
                          : widget.match.awayPlayer?.name,
                      suffixIcon: _stepperSuffix(
                        fields[index],
                        () => _maximumFor(index),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    ],
  );

  void _selectDefaultZero(int index) {
    final controller = fields[index];
    if (controller.text == '0') {
      controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: controller.text.length,
      );
    }
  }

  int _maximumFor(int index) {
    final setsToWin = widget.format.bestOfSets ~/ 2 + 1;
    final legsToWin = widget.format.bestOfLegs ~/ 2 + 1;
    if (index < 2) return setsToWin;
    final wonSets = int.tryParse(fields[index - 2].text) ?? 0;
    final lostSets = int.tryParse(fields[index == 2 ? 1 : 0].text) ?? 0;
    return wonSets * legsToWin + lostSets * (legsToWin - 1);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Set-Ergebnis eingeben'),
    content: SizedBox(
      width: 460,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.allowAdministration && !isSharedDecider)
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: DropdownButtonFormField<MatchOutcome>(
                      key: const ValueKey('match-outcome-selector'),
                      initialValue: selectedOutcome,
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
                      onChanged: (value) => setState(() {
                        selectedOutcome = value ?? MatchOutcome.regular;
                        error = null;
                      }),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    key: const ValueKey('match-outcome-help-button'),
                    tooltip: 'Ergebnisarten und ihre Folgen',
                    onPressed: () {
                      showDialog<void>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          title: const Text('Ergebnisarten und ihre Folgen'),
                          content: const SingleChildScrollView(
                            child: SizedBox(
                              width: 460,
                              child: MatchOutcomeMatrixInfo(),
                            ),
                          ),
                          actions: [
                            FilledButton(
                              onPressed: () =>
                                  Navigator.of(dialogContext).pop(),
                              child: const Text('Schließen'),
                            ),
                          ],
                        ),
                      );
                    },
                    icon: const Icon(Icons.help_outline),
                  ),
                ],
              ),
            if (isSharedDecider)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text('Gemeinsames Stechen: einen Sieger auswählen.'),
              ),
            if (isSharedDecider ||
                widget.allowAdministration &&
                    (selectedOutcome == MatchOutcome.walkover ||
                        selectedOutcome == MatchOutcome.forfeit ||
                        selectedOutcome == MatchOutcome.disqualified ||
                        selectedOutcome == MatchOutcome.sharedDecider)) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const ValueKey('match-outcome-winner-selector'),
                initialValue: selectedOutcomeWinner,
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
                onChanged: (value) => setState(() {
                  selectedOutcomeWinner = value;
                  error = null;
                }),
              ),
            ],
            if (selectedOutcome == MatchOutcome.disqualified)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextField(
                  key: const ValueKey('match-outcome-reason'),
                  controller: outcomeReasonController,
                  decoration: const InputDecoration(
                    labelText: 'Grund der Disqualifikation',
                    hintText: 'Optionaler Hinweis, Pflichtangabe',
                  ),
                  maxLines: 2,
                  onChanged: (_) => setState(() => error = null),
                ),
              ),
            if (!isSharedDecider) ...[
              const SizedBox(height: 12),
              Text(
                widget.format.label,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
            if (!isSharedDecider) ...[
              const SizedBox(height: 16),
              scoreRow('Gewonnene Sets', 0),
              const SizedBox(height: 16),
              scoreRow('Gewonnene Legs insgesamt (für die Tabelle)', 2),
            ],
            if (!isSharedDecider)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: recordBestPerformances,
                title: const Text('Bestleistung erfassen'),
                onChanged: (value) => setState(() {
                  recordBestPerformances = value ?? false;
                }),
              ),
            if (!isSharedDecider && recordBestPerformances)
              BestPerformanceEditor(
                key: _bestPerformanceKey,
                match: widget.match,
                initial: bestPerformances,
                onChanged: (items) => bestPerformances = items,
              ),
            if (error != null) ...[
              const SizedBox(height: 12),
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      if (widget.allowAdministration &&
          (widget.match.hasScore || widget.match.isAnnulled))
        TextButton(
          onPressed: () => Navigator.of(context).pop(
            MatchResult.cleared(
              bestPerformances: widget.match.bestPerformances,
            ),
          ),
          child: const Text('Ergebnis entfernen'),
        ),
      if (widget.allowAdministration)
        TextButton(
          onPressed: () => Navigator.of(context).pop(
            MatchResult.annulled(
              bestPerformances: widget.match.bestPerformances,
            ),
          ),
          child: const Text('Begegnung annullieren'),
        ),
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Abbrechen'),
      ),
      FilledButton(onPressed: save, child: const Text('Speichern')),
    ],
  );
}

class _ScoreLimitInputFormatter extends TextInputFormatter {
  const _ScoreLimitInputFormatter(this.maximum);

  final int Function() maximum;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) return newValue;
    final value = int.tryParse(newValue.text);
    return value != null && value <= maximum() ? newValue : oldValue;
  }
}
