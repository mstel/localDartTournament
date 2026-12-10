import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../domain/tournament_models.dart';
import '../../../domain/engines/group_tie_breaker_engine.dart';
import '../../../domain/engines/qualification_certainty.dart';

class StandingsTable extends StatefulWidget {
  const StandingsTable({
    super.key,
    required this.standings,
    required this.group,
    required this.groupNumber,
    required this.qualificationPlan,
    required this.tieBreakers,
    this.onPlayerTap,
    this.compact = false,
    this.showDraws = true,
    this.maxLegsPerMatch,
  });

  final List<PlayerStanding> standings;
  final TournamentGroup group;
  final int groupNumber;
  final QualificationPlan? qualificationPlan;
  final List<String> tieBreakers;
  final ValueChanged<TournamentPlayer>? onPlayerTap;
  final bool compact;
  final bool showDraws;
  final int? maxLegsPerMatch;

  @override
  State<StandingsTable> createState() => _StandingsTableState();
}

class _StandingsTableState extends State<StandingsTable> {
  final _horizontalController = ScrollController();
  int? _sortColumnIndex;
  bool _sortAscending = true;

  @override
  void dispose() {
    _horizontalController.dispose();
    super.dispose();
  }

  QualificationPlaceStatus? _qualificationStatus(int place) =>
      widget.qualificationPlan?.statusFor(widget.groupNumber, place);

  bool _isFixedQualificationPlace(int place) =>
      _qualificationStatus(place) == QualificationPlaceStatus.fixed;

  bool _isBestOfCandidatePlace(int place) =>
      _qualificationStatus(place) == QualificationPlaceStatus.comparison;
  bool get _showBuchholz =>
      widget.group.playType == 'swiss' &&
      widget.tieBreakers.contains('buchholz');
  bool get _showMedianBuchholz =>
      widget.group.playType == 'swiss' &&
      widget.tieBreakers.contains('medianBuchholz');
  bool get _showElo =>
      widget.tieBreakers.contains('elo') &&
      widget.standings.any((standing) => standing.eloRating != null);

  void _sortBy(int columnIndex) {
    setState(() {
      if (_sortColumnIndex != columnIndex) {
        _sortColumnIndex = columnIndex;
        _sortAscending = columnIndex == 1;
      } else if (_sortAscending == (columnIndex == 1)) {
        _sortAscending = !_sortAscending;
      } else {
        _sortColumnIndex = null;
        _sortAscending = true;
      }
    });
  }

  List<PlayerStanding> _sortedStandings() {
    final standings = [...widget.standings];
    final column = _sortColumnIndex;
    if (column == null) return standings;
    int compare(PlayerStanding a, PlayerStanding b) => switch (column) {
      1 => a.player.name.toLowerCase().compareTo(b.player.name.toLowerCase()),
      2 => a.played.compareTo(b.played),
      3 => a.wins.compareTo(b.wins),
      4 when widget.showDraws => a.draws.compareTo(b.draws),
      _ => 0,
    };
    standings.sort((a, b) {
      final result = compare(a, b);
      return result == 0 || _sortAscending ? result : -result;
    });
    return standings;
  }

  List<int> _sportingPlaces(List<PlayerStanding> standings) {
    final places = <int>[];
    for (var index = 0; index < standings.length; index++) {
      final tiedWithPrevious =
          index > 0 &&
          const GroupTieBreakerEngine().compare(
                standings[index - 1],
                standings[index],
                widget.tieBreakers,
                matches: widget.group.matches,
                group: widget.group,
                standings: widget.standings,
              ) ==
              0;
      places.add(tiedWithPrevious ? places[index - 1] : index + 1);
    }
    return places;
  }

  String _rankTooltip(
    int index,
    List<PlayerStanding> standings,
    List<int> places,
  ) {
    if (standings.length < 2) {
      return 'Sportlicher Rang: ${places[index]}. Platz';
    }
    final leftIndex = index == 0 ? 0 : index - 1;
    final first = standings[leftIndex];
    final second = standings[leftIndex + 1];
    final engine = const GroupTieBreakerEngine();
    final comparison = engine.compare(
      first,
      second,
      widget.tieBreakers,
      matches: widget.group.matches,
      group: widget.group,
      standings: widget.standings,
    );
    final explanation = engine.explainDetailedComparison(
      first,
      second,
      widget.tieBreakers,
      matches: widget.group.matches,
      group: widget.group,
      standings: widget.standings,
    );
    if (comparison == 0) return explanation;
    final leader = comparison < 0 ? first.player.name : second.player.name;
    return '$leader steht vor dem direkten Tabellen-Nachbarn. $explanation';
  }

  bool _isSureQualification(PlayerStanding standing, int place) {
    final plan = widget.qualificationPlan;
    if (plan == null) return false;
    final groupIndex = widget.groupNumber - 1;
    final fixedPlaces = groupIndex >= 0 && groupIndex < plan.fixedByGroup.length
        ? plan.fixedByGroup[groupIndex]
        : plan.fixedPerGroup;
    return const QualificationCertainty().isCertain(
      standing: standing,
      place: place,
      fixedPlaces: fixedPlaces,
      standings: widget.standings,
      matches: widget.group.matches,
      tieBreakers: widget.tieBreakers,
    );
  }

  bool _isSureElimination(PlayerStanding standing, int place) {
    final plan = widget.qualificationPlan;
    if (plan == null ||
        _qualificationStatus(place) != QualificationPlaceStatus.eliminated) {
      return false;
    }
    final groupIndex = widget.groupNumber - 1;
    final fixedPlaces = groupIndex >= 0 && groupIndex < plan.fixedByGroup.length
        ? plan.fixedByGroup[groupIndex]
        : plan.fixedPerGroup;
    return const QualificationCertainty().isEliminatedCertain(
      standing: standing,
      place: place,
      fixedPlaces: fixedPlaces,
      standings: widget.standings,
      matches: widget.group.matches,
      tieBreakers: widget.tieBreakers,
      maxLegsPerMatch: widget.maxLegsPerMatch,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDarkMode = colorScheme.brightness == Brightness.dark;
    final sureColor = isDarkMode
        ? const Color(0xFF144D34)
        : const Color(0xFF0B6B45);
    final possibleColor = isDarkMode
        ? const Color(0xFF163828)
        : const Color(0xFFD6F5E3);
    final bestOfColor = colorScheme.primaryContainer;

    return LayoutBuilder(
      builder: (context, constraints) {
        final columnCount =
            8 +
            (widget.showDraws ? 1 : 0) +
            (_showBuchholz ? 1 : 0) +
            (_showMedianBuchholz ? 1 : 0) +
            (_showElo ? 1 : 0);
        final baseSpacing = widget.compact ? 8.0 : 16.0;
        final widestName = widget.standings.fold<double>(
          72,
          (width, standing) => math.max(
            width,
            (widget.compact
                        ? standing.player.shortDisplayName
                        : standing.player.name)
                    .length *
                (widget.compact ? 7 : 8),
          ),
        );
        final minimumContentWidth =
            (widget.compact ? 12 : 24) +
            widestName +
            (columnCount - 2) * (widget.compact ? 30 : 38);
        final columnSpacing = math.max(
          baseSpacing,
          constraints.hasBoundedWidth
              ? (constraints.maxWidth - minimumContentWidth) / (columnCount - 1)
              : baseSpacing,
        );
        final standings = _sortedStandings();
        final sportingPlaces = _sportingPlaces(standings);
        return Scrollbar(
          controller: _horizontalController,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: _horizontalController,
            scrollDirection: Axis.horizontal,
            child: DataTable(
              sortColumnIndex: _sortColumnIndex,
              sortAscending: _sortAscending,
              columnSpacing: columnSpacing,
              horizontalMargin: widget.compact ? 6 : 12,
              headingRowHeight: widget.compact ? 32 : 36,
              dataRowMinHeight: widget.compact ? 34 : 40,
              dataRowMaxHeight: widget.compact ? 38 : 44,
              headingTextStyle: widget.compact
                  ? Theme.of(context).textTheme.labelSmall
                  : null,
              dataTextStyle: widget.compact
                  ? Theme.of(context).textTheme.bodySmall
                  : null,
              columns: [
                const DataColumn(
                  numeric: true,
                  label: Tooltip(
                    message:
                        'Sportlicher Rang nach den aktiven Tie-Breakern. Gleiche Werte werden mit „=“ angezeigt; die Reihenfolge der Namen ist dann nur eine Anzeigeordnung.',
                    child: Text('#'),
                  ),
                ),
                DataColumn(
                  label: const Text('Teilnehmer'),
                  onSort: (_, _) => _sortBy(1),
                ),
                DataColumn(
                  numeric: true,
                  label: const Text('Sp'),
                  onSort: (_, _) => _sortBy(2),
                ),
                DataColumn(
                  numeric: true,
                  label: const Text('S'),
                  onSort: (_, _) => _sortBy(3),
                ),
                if (widget.showDraws)
                  DataColumn(
                    numeric: true,
                    label: const Text('U'),
                    onSort: (_, _) => _sortBy(4),
                  ),
                const DataColumn(numeric: true, label: Text('N')),
                const DataColumn(numeric: true, label: Text('Legs')),
                const DataColumn(numeric: true, label: Text('Diff')),
                const DataColumn(numeric: true, label: Text('Pkt')),
                if (_showBuchholz)
                  const DataColumn(
                    numeric: true,
                    label: Tooltip(
                      message:
                          'Buchholz (BH): Summe der Matchpunkte gewerteter Gegner. Ein Freilos erhält einen virtuellen Gegner mit den eigenen Matchpunkten abzüglich der Freilospunkte.',
                      child: Text('BH'),
                    ),
                  ),
                if (_showMedianBuchholz)
                  const DataColumn(
                    numeric: true,
                    label: Tooltip(
                      message:
                          'Median-Buchholz (MBH): Bei mindestens drei Gegnern entfallen der höchste und niedrigste Wert; bei weniger Gegnern werden alle Matchpunkte addiert.',
                      child: Text('MBH'),
                    ),
                  ),
                if (_showElo)
                  const DataColumn(
                    numeric: true,
                    label: Tooltip(
                      message:
                          'Elo-Snapshot aus der verknüpften Rangliste zum Turnierbeginn; nur ein zusätzliches Tie-Breaker-Kriterium.',
                      child: Text('Elo'),
                    ),
                  ),
              ],
              rows: [
                for (var index = 0; index < standings.length; index++)
                  _buildRow(
                    context: context,
                    index: index,
                    standings: standings,
                    sportingPlaces: sportingPlaces,
                    isDarkMode: isDarkMode,
                    sureColor: sureColor,
                    possibleColor: possibleColor,
                    bestOfColor: bestOfColor,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  DataRow _buildRow({
    required BuildContext context,
    required int index,
    required List<PlayerStanding> standings,
    required List<int> sportingPlaces,
    required bool isDarkMode,
    required Color sureColor,
    required Color possibleColor,
    required Color bestOfColor,
  }) {
    final place = index + 1;
    final standing = standings[index];
    final tiedWithAdjacent =
        (index > 0 && sportingPlaces[index] == sportingPlaces[index - 1]) ||
        (index + 1 < sportingPlaces.length &&
            sportingPlaces[index] == sportingPlaces[index + 1]);
    final isFixed = _isFixedQualificationPlace(place);
    final isSure = isFixed && _isSureQualification(standing, place);
    final isPossible = isFixed && !isSure;
    final isBestOf = _isBestOfCandidatePlace(place);
    final isPlayoff =
        _qualificationStatus(place) == QualificationPlaceStatus.playoff;

    Color? rowColor;
    Color? cellTextColor;
    FontWeight? fontWeight;

    if (isSure) {
      rowColor = sureColor;
      cellTextColor = isDarkMode ? const Color(0xFF86EFAC) : Colors.white;
      fontWeight = FontWeight.w600;
    } else if (isPossible) {
      rowColor = possibleColor;
      cellTextColor = isDarkMode
          ? const Color(0xFFA7F3D0)
          : const Color(0xFF064E3B);
      fontWeight = FontWeight.w500;
    } else if (isBestOf) {
      rowColor = bestOfColor;
      cellTextColor = Theme.of(context).colorScheme.onPrimaryContainer;
      fontWeight = FontWeight.w500;
    } else if (isPlayoff) {
      rowColor = Theme.of(context).colorScheme.tertiaryContainer;
      cellTextColor = Theme.of(context).colorScheme.onTertiaryContainer;
      fontWeight = FontWeight.w500;
    }

    return DataRow(
      color: WidgetStateProperty.resolveWith((states) => rowColor),
      cells: [
        DataCell(
          Tooltip(
            message: _rankTooltip(index, standings, sportingPlaces),
            child: _StandingText(
              '${sportingPlaces[index]}${tiedWithAdjacent ? '=' : ''}',
              textColor: cellTextColor,
              fontWeight: fontWeight,
            ),
          ),
        ),
        DataCell(
          Tooltip(
            message: switch (_qualificationStatus(place)) {
              QualificationPlaceStatus.fixed => 'Kommt sicher weiter',
              QualificationPlaceStatus.comparison => 'Vergleich um Zusatzplatz',
              QualificationPlaceStatus.playoff =>
                'Spielt Playoffs um den Einzug in die nächste Phase',
              _ when _isSureElimination(standing, place) => 'Ausgeschieden',
              _ => 'Scheidet nach aktuellem Stand aus',
            },
            child: _StandingText(
              widget.compact
                  ? standing.player.shortDisplayName
                  : standing.player.name,
              textColor: cellTextColor,
              fontWeight: fontWeight,
            ),
          ),
          onTap: widget.onPlayerTap == null
              ? null
              : () => widget.onPlayerTap!(standing.player),
        ),
        DataCell(
          _StandingText(
            '${standing.played}',
            textColor: cellTextColor,
            fontWeight: fontWeight,
          ),
        ),
        DataCell(
          _StandingText(
            '${standing.wins}',
            textColor: cellTextColor,
            fontWeight: fontWeight,
          ),
        ),
        if (widget.showDraws)
          DataCell(
            _StandingText(
              '${standing.draws}',
              textColor: cellTextColor,
              fontWeight: fontWeight,
            ),
          ),
        DataCell(
          _StandingText(
            '${standing.losses}',
            textColor: cellTextColor,
            fontWeight: fontWeight,
          ),
        ),
        DataCell(
          _StandingText(
            '${standing.legsFor}:${standing.legsAgainst}',
            textColor: cellTextColor,
            fontWeight: fontWeight,
          ),
        ),
        DataCell(
          _StandingText(
            '${standing.legDifference}',
            textColor: cellTextColor,
            fontWeight: fontWeight,
          ),
        ),
        DataCell(
          _StandingText(
            '${standing.points}',
            textColor: cellTextColor,
            fontWeight: fontWeight,
          ),
        ),
        if (_showBuchholz)
          DataCell(
            _StandingText(
              '${standing.buchholz}',
              textColor: cellTextColor,
              fontWeight: fontWeight,
            ),
          ),
        if (_showMedianBuchholz)
          DataCell(
            _StandingText(
              '${standing.medianBuchholz}',
              textColor: cellTextColor,
              fontWeight: fontWeight,
            ),
          ),
        if (_showElo)
          DataCell(
            _StandingText(
              '${standing.eloRating ?? '—'}',
              textColor: cellTextColor,
              fontWeight: fontWeight,
            ),
          ),
      ],
    );
  }
}

class _StandingText extends StatelessWidget {
  const _StandingText(this.text, {this.textColor, this.fontWeight});

  final String text;
  final Color? textColor;
  final FontWeight? fontWeight;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(color: textColor, fontWeight: fontWeight),
    );
  }
}
