import 'package:flutter/material.dart';
import '../../../../../app/app_theme.dart';
import '../../../domain/engines/tournament_engine.dart';
import '../../../modes/swiss/swiss_engine.dart';

import '../../../domain/tournament_models.dart';

class RenamePlayerDialog extends StatefulWidget {
  const RenamePlayerDialog({super.key, required this.player});

  final TournamentPlayer player;

  @override
  State<RenamePlayerDialog> createState() => _RenamePlayerDialogState();
}

class _RenamePlayerDialogState extends State<RenamePlayerDialog> {
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.player.name);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop(_nameController.text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Teilnehmer bearbeiten'),
      content: TextField(
        controller: _nameController,
        autofocus: true,
        decoration: const InputDecoration(
          border: OutlineInputBorder(),
          labelText: 'Teilnehmername',
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Speichern')),
      ],
    );
  }
}

class GroupSizePreview extends StatelessWidget {
  const GroupSizePreview({super.key, required this.groupSizes});

  final List<int> groupSizes;

  @override
  Widget build(BuildContext context) {
    if (groupSizes.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: 14),
        child: Text('Erst Teilnehmer anlegen.'),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var index = 0; index < groupSizes.length; index++)
          Chip(
            avatar: CircleAvatar(child: Text('${index + 1}')),
            label: Text('${groupSizes[index]} Teilnehmer'),
          ),
      ],
    );
  }
}

class RoundRobinRepeatsSetup extends StatelessWidget {
  const RoundRobinRepeatsSetup({
    super.key,
    required this.groupSizes,
    required this.playTypes,
    required this.repeats,
    required this.onChangeRepeats,
  });

  final List<int> groupSizes;
  final List<String> playTypes;
  final List<int> repeats;
  final void Function(int groupIndex, int delta) onChangeRepeats;

  @override
  Widget build(BuildContext context) {
    if (groupSizes.isEmpty ||
        !playTypes.any((t) => t == 'round_robin' || t == 'swiss')) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Anzahl Runden', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var index = 0; index < groupSizes.length; index++)
              if (index < playTypes.length &&
                  (playTypes[index] == 'round_robin' ||
                      playTypes[index] == 'swiss'))
                Container(
                  padding: const EdgeInsets.only(left: 10),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (groupSizes.length > 1) Text(groupLabel(index + 1)),
                      const SizedBox(width: 8),
                      IconButton(
                        key: ValueKey('round-robin-repeat-minus-${index + 1}'),
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                        padding: EdgeInsets.zero,
                        onPressed: repeats[index] <= 1
                            ? null
                            : () => onChangeRepeats(index, -1),
                        icon: const Icon(Icons.remove),
                        tooltip: 'Weniger Begegnungen',
                      ),
                      Text(
                        playTypes[index] == 'swiss'
                            ? '${repeats[index]} Runden'
                            : '${repeats[index]}x',
                      ),
                      IconButton(
                        key: ValueKey('round-robin-repeat-plus-${index + 1}'),
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                        padding: EdgeInsets.zero,
                        onPressed:
                            playTypes[index] == 'swiss' &&
                                repeats[index] >=
                                    SwissEngine.maximumRounds(groupSizes[index])
                            ? null
                            : () => onChangeRepeats(index, 1),
                        icon: const Icon(Icons.add),
                        tooltip: 'Mehr Begegnungen',
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ],
    );
  }
}

class StageMatchCountPreview extends StatelessWidget {
  const StageMatchCountPreview({
    super.key,
    required this.matchCount,
    this.materializedMatchSlotCount,
    required this.details,
  });

  final int matchCount;
  final int? materializedMatchSlotCount;
  final List<String> details;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.sports_score_outlined, color: appAccentColor(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$matchCount Begegnungen in dieser Phase',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
                if (matchCount > TournamentEngine.maximumMatchesPerPhase ||
                    (materializedMatchSlotCount ?? 0) >
                        TournamentEngine.maximumMatchesPerPhase) ...[
                  const SizedBox(height: 8),
                  Text(
                    materializedMatchSlotCount != null &&
                            materializedMatchSlotCount != matchCount
                        ? 'Maximal ${TournamentEngine.maximumMatchesPerPhase} '
                              'Match-Slots pro Phase; geplant sind '
                              '$materializedMatchSlotCount Slots. Verteile die '
                              'Teilnehmenden auf mehr Gruppen oder reduziere '
                              'Wiederholungen.'
                        : 'Maximal ${TournamentEngine.maximumMatchesPerPhase} '
                              'Begegnungen pro Phase. Verteile die '
                              'Teilnehmenden auf mehr Gruppen, reduziere '
                              'Wiederholungen oder wähle Swiss.',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: colorScheme.error),
                  ),
                ],
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final detail in details)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(detail),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class GroupTieBreakerSetup extends StatelessWidget {
  const GroupTieBreakerSetup({
    super.key,
    required this.tieBreakers,
    required this.onMoveTieBreaker,
    this.onAddTieBreaker,
    this.onRemoveTieBreaker,
    this.swiss = false,
    this.allowSelectionChanges = true,
    this.availableTieBreakers,
    this.defaultActiveTieBreakers,
    this.onDefaultActiveChanged,
  });

  final List<String> tieBreakers;
  final Future<void> Function(int index, int direction) onMoveTieBreaker;
  final Future<void> Function(String tieBreaker)? onAddTieBreaker;
  final Future<void> Function(String tieBreaker)? onRemoveTieBreaker;
  final bool swiss;
  final bool allowSelectionChanges;
  final List<String>? availableTieBreakers;
  final Set<String>? defaultActiveTieBreakers;
  final Future<void> Function(String tieBreaker, bool active)?
  onDefaultActiveChanged;

  @override
  Widget build(BuildContext context) {
    final available =
        availableTieBreakers ??
        (swiss ? availableGroupTieBreakers : defaultGroupTieBreakers);
    final visible = tieBreakers.where(available.contains).toList();
    final addable = allowSelectionChanges && onAddTieBreaker != null
        ? available
              .where((tieBreaker) => !visible.contains(tieBreaker))
              .toList()
        : const <String>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Tie-Breaker', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var index = 0; index < visible.length; index++)
              Container(
                constraints: const BoxConstraints(minWidth: 250),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(radius: 12, child: Text('${index + 1}')),
                        const SizedBox(width: 8),
                        Expanded(child: Text(tieBreakerLabel(visible[index]))),
                        Tooltip(
                          message: tieBreakerExplanation(visible[index]),
                          child: const SizedBox.square(
                            dimension: 48,
                            child: Center(
                              child: Icon(Icons.info_outline, size: 18),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      alignment: WrapAlignment.end,
                      children: [
                        IconButton(
                          constraints: const BoxConstraints.tightFor(
                            width: 48,
                            height: 48,
                          ),
                          padding: EdgeInsets.zero,
                          onPressed: index == 0
                              ? null
                              : () async => onMoveTieBreaker(
                                  tieBreakers.indexOf(visible[index]),
                                  -1,
                                ),
                          icon: const Icon(Icons.keyboard_arrow_up),
                          tooltip: 'Tie-Breaker nach oben',
                        ),
                        IconButton(
                          constraints: const BoxConstraints.tightFor(
                            width: 48,
                            height: 48,
                          ),
                          padding: EdgeInsets.zero,
                          onPressed: index == visible.length - 1
                              ? null
                              : () async => onMoveTieBreaker(
                                  tieBreakers.indexOf(visible[index]),
                                  1,
                                ),
                          icon: const Icon(Icons.keyboard_arrow_down),
                          tooltip: 'Tie-Breaker nach unten',
                        ),
                        if (allowSelectionChanges && onRemoveTieBreaker != null)
                          IconButton(
                            key: ValueKey(
                              'group-tie-breaker-remove-${visible[index]}',
                            ),
                            constraints: const BoxConstraints.tightFor(
                              width: 48,
                              height: 48,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: () async =>
                                onRemoveTieBreaker!(visible[index]),
                            icon: const Icon(Icons.remove_circle_outline),
                            tooltip:
                                '${tieBreakerLabel(visible[index])} entfernen',
                          ),
                      ],
                    ),
                    if (defaultActiveTieBreakers != null &&
                        onDefaultActiveChanged != null)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Standardmäßig aktiv?'),
                        value: defaultActiveTieBreakers!.contains(
                          visible[index],
                        ),
                        onChanged: (value) => onDefaultActiveChanged!(
                          visible[index],
                          value ?? false,
                        ),
                      ),
                  ],
                ),
              ),
            if (addable.isNotEmpty)
              PopupMenuButton<String>(
                tooltip: 'Tie-Breaker hinzufügen',
                onSelected: onAddTieBreaker!,
                itemBuilder: (context) => [
                  for (final tieBreaker in addable)
                    PopupMenuItem(
                      value: tieBreaker,
                      child: Text(tieBreakerLabel(tieBreaker)),
                    ),
                ],
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outline,
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      const Icon(Icons.add),
                      const Text('Tie-Breaker hinzufügen'),
                    ],
                  ),
                ),
              ),
          ],
        ),
        if (visible.length < tieBreakers.length)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Elo ist nur mit verknüpfter Rangliste und verfügbaren Elo-Werten nutzbar.',
            ),
          ),
        if (visible.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Es werden keine Tie-Breaker zur Wertung verwendet.'),
          ),
      ],
    );
  }
}

String tieBreakerExplanation(String tieBreaker) => switch (tieBreaker) {
  'points' =>
    'Matchpunkte: Sieg = 3 Punkte, Unentschieden = 1 Punkt, Niederlage = 0. '
        'Es zählen Match-Ergebnisse, nicht die Anzahl einzelner Legs.',
  'elo' =>
    'Elo der verknüpften Rangliste zum Turnierstart. Nur für Ranglistenturniere mit vorhandenen Elo-Werten verfügbar.',
  'buchholz' =>
    'Buchholz (Swiss): Summe der Matchpunkte aller gewerteten Gegner dieses '
        'Turniers. Freilose zählen nicht mit.',
  'medianBuchholz' =>
    'Median-Buchholz (Swiss): Gegner-Matchpunkte dieses Turniers ohne den '
        'höchsten und niedrigsten Gegnerwert. Bei weniger als drei Gegnern '
        'werden alle Gegnerwerte addiert.',
  'legDifference' =>
    'Leg-Differenz: Summe der gewonnenen Legs minus Summe der verlorenen Legs '
        'aus allen gewerteten Gruppenmatches. Die höhere Differenz gewinnt.',
  'legsFor' =>
    'Gewonnene Legs: Gesamtzahl der in gewerteten Gruppenmatches gewonnenen '
        'Legs. Die höhere Zahl gewinnt.',
  'headToHead' =>
    'Direkter Vergleich: Matchpunkte aus den direkten Duellen; bei Gleichstand '
        'entscheidet dort zuerst die Leg-Differenz und danach die Zahl '
        'gewonnener Legs.',
  _ => tieBreaker,
};

class QualificationRuleSummary extends StatelessWidget {
  const QualificationRuleSummary({super.key, required this.qualificationPlan});

  final QualificationPlan? qualificationPlan;

  @override
  Widget build(BuildContext context) {
    final plan = qualificationPlan;
    if (plan == null) {
      return const Text('Keine gültige Anzahl Teilnehmer.');
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        Chip(label: Text('${plan.totalQualifiers} Teilnehmer')),
        if (plan.fixedByGroup.isNotEmpty &&
            plan.fixedByGroup.toSet().length > 1)
          Chip(label: Text(_fixedByGroupSummary(plan.fixedByGroup)))
        else if (plan.fixedPerGroup > 0)
          Chip(label: Text('Top ${plan.fixedPerGroup} je Gruppe')),
        if (plan.extraCount > 0)
          Chip(
            label: Text(
              'Beste ${plan.extraCount} der ${plan.extraRank}. Plätze',
            ),
          ),
        if (plan.extraCount > 0 && plan.extraGroups.isNotEmpty)
          Chip(label: Text('Zusatz aus ${_formatGroups(plan.extraGroups)}')),
      ],
    );
  }

  String _formatGroups(List<int> groups) {
    if (groups.length == 1) {
      return groupLabel(groups.first);
    }

    return groups.map(groupLabel).join(', ');
  }

  String _fixedByGroupSummary(List<int> fixedByGroup) {
    return [
      for (var index = 0; index < fixedByGroup.length; index++)
        '${groupLabel(index + 1)} ${fixedByGroup[index]}',
    ].join(', ');
  }
}

class QualificationErrorBanner extends StatelessWidget {
  const QualificationErrorBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: colorScheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: colorScheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}

class QualificationGroupPreview extends StatelessWidget {
  const QualificationGroupPreview({
    super.key,
    required this.groupSizes,
    required this.qualificationPlan,
    required this.onCyclePlace,
  });

  final List<int> groupSizes;
  final QualificationPlan? qualificationPlan;
  final void Function(int groupNumber, int place) onCyclePlace;

  @override
  Widget build(BuildContext context) {
    final plan = qualificationPlan;
    if (plan == null) {
      return const SizedBox.shrink();
    }

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (var groupIndex = 0; groupIndex < groupSizes.length; groupIndex++)
          _QualificationGroupCard(
            groupNumber: groupIndex + 1,
            playerCount: groupSizes[groupIndex],
            qualificationPlan: plan,
            onCyclePlace: onCyclePlace,
          ),
      ],
    );
  }
}

class _QualificationGroupCard extends StatelessWidget {
  const _QualificationGroupCard({
    required this.groupNumber,
    required this.playerCount,
    required this.qualificationPlan,
    required this.onCyclePlace,
  });

  final int groupNumber;
  final int playerCount;
  final QualificationPlan qualificationPlan;
  final void Function(int groupNumber, int place) onCyclePlace;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      width: 178,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            groupLabel(groupNumber),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var place = 1; place <= playerCount; place++)
                _QualificationPlaceBadge(
                  place: place,
                  status: qualificationPlan.statusFor(groupNumber, place),
                  onTap: () => onCyclePlace(groupNumber, place),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QualificationPlaceBadge extends StatelessWidget {
  const _QualificationPlaceBadge({
    required this.place,
    required this.status,
    required this.onTap,
  });

  final int place;
  final QualificationPlaceStatus status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isQualified = status == QualificationPlaceStatus.fixed;
    final isComparison = status == QualificationPlaceStatus.comparison;
    final isPlayoff = status == QualificationPlaceStatus.playoff;
    final backgroundColor = isQualified
        ? colorScheme.primary
        : isComparison
        ? colorScheme.secondaryContainer
        : isPlayoff
        ? colorScheme.tertiaryContainer
        : colorScheme.surfaceContainerHighest;
    final borderColor = isQualified
        ? colorScheme.primary
        : isComparison
        ? colorScheme.secondary
        : isPlayoff
        ? colorScheme.tertiary
        : colorScheme.outlineVariant;

    return Tooltip(
      message: isQualified
          ? 'Kommt sicher weiter'
          : isComparison
          ? 'Vergleich um Zusatzplatz'
          : isPlayoff
          ? 'Spielt Playoffs um den Einzug in die nächste Phase'
          : 'Scheidet nach aktuellem Stand aus',
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Container(
          width: 34,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: backgroundColor,
            border: Border.all(color: borderColor),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            isPlayoff ? 'P$place' : '$place.',
            style: TextStyle(
              color: isQualified
                  ? colorScheme.onPrimary
                  : isComparison
                  ? colorScheme.onSecondaryContainer
                  : isPlayoff
                  ? colorScheme.onTertiaryContainer
                  : colorScheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
