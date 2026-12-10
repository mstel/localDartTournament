import 'package:flutter/material.dart';

import '../../../modes/swiss/swiss_engine.dart';
import '../../../domain/engines/group_tie_breaker_engine.dart';
import '../../../domain/tournament_models.dart';

/// Kurzlabel `gespielte/angesetzte Begegnungen` für einen Gruppenkopf.
String groupMatchProgressLabel(TournamentGroup group) {
  final played = group.matches
      .where((match) => match.hasPlayers && match.hasResult)
      .length;
  final total = group.matches.where((match) => match.hasPlayers).length;
  return '$played/$total';
}

/// Weiterkommensregel einer Gruppe, inklusive Vergleichsplätzen.
String groupAdvancementLabel(QualificationPlan? plan, int groupNumber) {
  final fixedPlaces = plan?.fixedForGroup(groupNumber) ?? 2;
  if (plan == null ||
      plan.extraCount <= 0 ||
      !plan.extraGroups.contains(groupNumber)) {
    return 'Top $fixedPlaces weiter';
  }

  return plan.extraCount == 1
      ? 'Top $fixedPlaces & bester ${plan.extraRank}. Platz'
      : 'Top $fixedPlaces & ${plan.extraCount} beste ${plan.extraRank}. Plätze';
}

class BestOfComparisonTable extends StatefulWidget {
  const BestOfComparisonTable({
    super.key,
    required this.stage,
    required this.standingsByGroup,
  });

  final GroupTournamentRunStage stage;
  final Map<TournamentGroup, List<PlayerStanding>> standingsByGroup;

  @override
  State<BestOfComparisonTable> createState() => _BestOfComparisonTableState();
}

class _BestOfComparisonTableState extends State<BestOfComparisonTable> {
  final _horizontalController = ScrollController();

  @override
  void dispose() {
    _horizontalController.dispose();
    super.dispose();
  }

  int _compareCandidates(BestOfCandidate a, BestOfCandidate b) {
    final comparison = const GroupTieBreakerEngine().compareAcrossGroups(
      a.standing,
      b.standing,
      widget.stage.tieBreakers,
    );
    if (comparison != 0) return comparison;

    final deciderComparison = _compareBestOfDeciders(a, b);
    if (deciderComparison != 0) {
      return deciderComparison;
    }

    final drawComparison =
        _tieDrawKey(
          '${a.tieResolutionSeed}|${a.standing.player.profileId ?? a.standing.player.name}',
        ).compareTo(
          _tieDrawKey(
            '${b.tieResolutionSeed}|${b.standing.player.profileId ?? b.standing.player.name}',
          ),
        );
    if (drawComparison != 0) return drawComparison;
    return a.groupNumber.compareTo(b.groupNumber);
  }

  int _tieDrawKey(String value) {
    var hash = 0x811c9dc5;
    for (final codeUnit in value.codeUnits) {
      hash = ((hash ^ codeUnit) * 0x01000193) & 0xffffffff;
    }
    return hash;
  }

  int _compareBestOfDeciders(BestOfCandidate a, BestOfCandidate b) {
    for (final group in widget.stage.groups) {
      for (final match in group.matches.where(
        (match) =>
            match.isDecider &&
            match.label == 'Beste-N Decider' &&
            match.hasResult,
      )) {
        final home = match.homePlayer;
        final away = match.awayPlayer;
        if (home == null || away == null || match.winner == null) {
          continue;
        }
        final isDirectMatch =
            (home.name == a.standing.player.name &&
                away.name == b.standing.player.name) ||
            (home.name == b.standing.player.name &&
                away.name == a.standing.player.name);
        if (!isDirectMatch) {
          continue;
        }
        return match.winner!.name == a.standing.player.name ? -1 : 1;
      }
    }

    return 0;
  }

  String _candidateTooltip(
    int index,
    List<BestOfCandidate> candidates, {
    required bool advances,
    required bool allComplete,
  }) {
    final status = advances && allComplete
        ? 'Kommt sicher weiter. '
        : 'Vergleich um Zusatzplatz. ';
    if (candidates.length < 2) {
      return '${status}Einzelner Kandidat für den Zusatzplatz.';
    }
    final firstIndex = index == 0 ? 0 : index - 1;
    final first = candidates[firstIndex];
    final second = candidates[firstIndex + 1];
    final engine = const GroupTieBreakerEngine();
    final comparison = engine.compareAcrossGroups(
      first.standing,
      second.standing,
      widget.stage.tieBreakers,
    );
    if (comparison == 0 && _compareBestOfDeciders(first, second) != 0) {
      return '${status}Ein gespieltes Entscheidungsspiel entscheidet zwischen '
          '${first.standing.player.name} und ${second.standing.player.name}.';
    }
    final explanation = engine.explainDetailedAcrossGroups(
      first.standing,
      second.standing,
      widget.stage.tieBreakers,
    );
    if (comparison == 0) return '$status$explanation';
    final leader = comparison < 0
        ? first.standing.player.name
        : second.standing.player.name;
    return '$status$leader liegt im Vergleich vorn. $explanation';
  }

  bool _allCandidateGroupsComplete(List<BestOfCandidate> candidates) {
    return candidates.every((candidate) {
      final group = widget.stage.groups[candidate.groupNumber - 1];
      return group.matches.every((match) => match.hasResult);
    });
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.stage.qualificationPlan;
    if (plan == null || plan.extraCount == 0 || plan.extraGroups.isEmpty) {
      return const SizedBox.shrink();
    }

    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isDark = colorScheme.brightness == Brightness.dark;

    final candidates = <BestOfCandidate>[];
    for (
      var groupIndex = 0;
      groupIndex < widget.stage.groups.length;
      groupIndex++
    ) {
      final groupNumber = groupIndex + 1;
      if (!plan.extraGroups.contains(groupNumber)) {
        continue;
      }

      final standings =
          widget.standingsByGroup[widget.stage.groups[groupIndex]] ?? const [];
      final candidateIndex = plan.extraRank - 1;
      if (candidateIndex >= 0 && candidateIndex < standings.length) {
        final group = widget.stage.groups[groupIndex];
        final standing = standings[candidateIndex];
        candidates.add(
          BestOfCandidate(
            groupName: group.name,
            groupNumber: groupNumber,
            place: plan.extraRank,
            standing: standing,
            buchholz: group.playType == 'swiss'
                ? SwissEngine.buchholz(group, standing.player, standings)
                : standing.buchholz,
            medianBuchholz: group.playType == 'swiss'
                ? SwissEngine.medianBuchholz(group, standing.player, standings)
                : standing.medianBuchholz,
            tieResolutionSeed: group.tieResolutionSeed,
          ),
        );
      }
    }

    candidates.sort(_compareCandidates);
    final allComplete = _allCandidateGroupsComplete(candidates);

    // Dieselben Farben wie in den Abschlusstabellen: dunkles Gruen mit hellem
    // Text fuer sichere Plaetze, ein helleres Gruen bzw. ein dunkles Gruen fuer
    // noch offene Vergleiche. Alle Farben werden mit dem Text kontrastreich
    // kombiniert, damit die Tabelle in Licht- und Dunkelthema lesbar bleibt.
    final sureRowColor = isDark
        ? const Color(0xFF144D34)
        : const Color(0xFF0B6B45);
    final sureTextColor = isDark ? const Color(0xFF86EFAC) : Colors.white;
    final possibleRowColor = isDark
        ? const Color(0xFF163828)
        : const Color(0xFFD6F5E3);
    final possibleTextColor = isDark
        ? const Color(0xFFA7F3D0)
        : const Color(0xFF064E3B);

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        final showElo =
            widget.stage.tieBreakers.contains('elo') &&
            candidates.any((candidate) => candidate.standing.eloRating != null);
        final showBuchholz = widget.stage.tieBreakers.contains('buchholz');
        final showMedianBuchholz = widget.stage.tieBreakers.contains(
          'medianBuchholz',
        );
        final extraColumns =
            (showElo ? 1 : 0) +
            (showBuchholz ? 1 : 0) +
            (showMedianBuchholz ? 1 : 0);
        final columnSpacing = availableWidth.isFinite && availableWidth > 260
            ? ((availableWidth - 260) / (5 + extraColumns))
                  .clamp(12.0, 36.0)
                  .toDouble()
            : 12.0;

        return Container(
          margin: const EdgeInsets.only(top: 4),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerLowest,
            border: Border.all(color: colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Beste ${plan.extraCount} der ${plan.extraRank}. Plätze',
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Vergleich aus ${_formatGroups(plan.extraGroups)}',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Gruppenübergreifende Werte werden pro gezählter Partie '
                'verglichen; direkte Duelle gelten hier nicht als Tie-Breaker.',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Scrollbar(
                controller: _horizontalController,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _horizontalController,
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columnSpacing: columnSpacing,
                    horizontalMargin: 12,
                    headingRowHeight: 44,
                    dataRowMinHeight: 48,
                    dataRowMaxHeight: 72,
                    headingRowColor: WidgetStateProperty.all(
                      colorScheme.surfaceContainerHighest,
                    ),
                    headingTextStyle: textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                    dataTextStyle: textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurface,
                    ),
                    columns: [
                      DataColumn(label: Text('#')),
                      DataColumn(label: Text('Gruppe')),
                      DataColumn(label: Text('Teilnehmer')),
                      DataColumn(label: Text('Pkt')),
                      DataColumn(label: Text('Legs')),
                      DataColumn(label: Text('Diff')),
                      if (showBuchholz)
                        const DataColumn(
                          label: Tooltip(
                            message:
                                'Buchholz (BH): Summe der Matchpunkte gewerteter Gegner. Ein Freilos erhält einen virtuellen Gegner mit den eigenen Matchpunkten abzüglich der Freilospunkte.',
                            child: Text('BH'),
                          ),
                        ),
                      if (showMedianBuchholz)
                        const DataColumn(
                          label: Tooltip(
                            message:
                                'Median-Buchholz (MBH): Bei mindestens drei Gegnern entfallen der höchste und niedrigste Wert; bei weniger Gegnern werden alle Matchpunkte addiert.',
                            child: Text('MBH'),
                          ),
                        ),
                      if (showElo)
                        const DataColumn(
                          label: Tooltip(
                            message:
                                'Elo-Snapshot aus der verknüpften Rangliste zum Turnierbeginn.',
                            child: Text('Elo'),
                          ),
                        ),
                    ],
                    rows: [
                      for (var index = 0; index < candidates.length; index++)
                        _buildRow(
                          context: context,
                          index: index,
                          candidates: candidates,
                          candidate: candidates[index],
                          advances: index < plan.extraCount,
                          allComplete: allComplete,
                          sureRowColor: sureRowColor,
                          sureTextColor: sureTextColor,
                          possibleRowColor: possibleRowColor,
                          possibleTextColor: possibleTextColor,
                          showElo: showElo,
                          showBuchholz: showBuchholz,
                          showMedianBuchholz: showMedianBuchholz,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  DataRow _buildRow({
    required BuildContext context,
    required int index,
    required List<BestOfCandidate> candidates,
    required BestOfCandidate candidate,
    required bool advances,
    required bool allComplete,
    required Color sureRowColor,
    required Color sureTextColor,
    required Color possibleRowColor,
    required Color possibleTextColor,
    required bool showElo,
    required bool showBuchholz,
    required bool showMedianBuchholz,
  }) {
    Color? rowColor;
    Color? textColor;
    FontWeight? fontWeight;
    if (advances) {
      rowColor = allComplete ? sureRowColor : possibleRowColor;
      textColor = allComplete ? sureTextColor : possibleTextColor;
      fontWeight = allComplete ? FontWeight.w600 : FontWeight.w500;
    }

    final cellStyle = textColor == null && fontWeight == null
        ? null
        : Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: textColor,
            fontWeight: fontWeight,
          );

    return DataRow(
      color: WidgetStateProperty.all(rowColor),
      cells: [
        DataCell(Text('${index + 1}', style: cellStyle)),
        DataCell(Text(candidate.groupName, style: cellStyle)),
        DataCell(
          Tooltip(
            message: _candidateTooltip(
              index,
              candidates,
              advances: advances,
              allComplete: allComplete,
            ),
            child: Text(candidate.standing.player.name, style: cellStyle),
          ),
        ),
        DataCell(Text('${candidate.standing.points}', style: cellStyle)),
        DataCell(
          Text(
            '${candidate.standing.legsFor}:'
            '${candidate.standing.legsAgainst}',
            style: cellStyle,
          ),
        ),
        DataCell(Text('${candidate.standing.legDifference}', style: cellStyle)),
        if (showBuchholz)
          DataCell(Text('${candidate.buchholz}', style: cellStyle)),
        if (showMedianBuchholz)
          DataCell(Text('${candidate.medianBuchholz}', style: cellStyle)),
        if (showElo)
          DataCell(
            Text('${candidate.standing.eloRating ?? '—'}', style: cellStyle),
          ),
      ],
    );
  }

  String _formatGroups(List<int> groups) {
    if (groups.length == 1) {
      return groupLabel(groups.first);
    }

    return groups.map(groupLabel).join(', ');
  }
}
