import 'package:flutter/material.dart';

import '../../../statistics/domain/player_monthly_performance.dart';
import '../../../statistics/presentation/widgets/player_performance_trend_chart.dart';
import '../../application/ranking_year_review_service.dart';

class RankingMonthlyClubPerformanceSection extends StatelessWidget {
  const RankingMonthlyClubPerformanceSection({
    super.key,
    required this.monthlyPerformance,
    this.collapsible = false,
  });

  final List<RankingMonthlyClubPerformance> monthlyPerformance;
  final bool collapsible;

  @override
  Widget build(BuildContext context) {
    if (monthlyPerformance.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Gesamt-Performance pro Monat',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          const Text('Keine Performance-Daten für diesen Zeitraum vorhanden.'),
        ],
      );
    }
    final chart = PlayerPerformanceTrendChart(
      title: collapsible ? '' : 'Gesamt-Performance pro Monat',
      year: null,
      seriesIndexes: const [0, 1, 2],
      showMatchOutcomeDetails: false,
      entries: [
        for (final item in monthlyPerformance)
          PlayerMonthlyPerformance(
            playerId: 'club',
            year: item.year,
            month: item.month,
            weightedLegs: item.weightedLegs,
            matches: item.matches,
            wins: item.wins,
            losses: item.losses,
            scoring: item.scoring,
            average: item.average,
            checkoutRate: item.checkoutRate,
          ),
      ],
    );
    if (!collapsible) return chart;
    final yearlyRows = _buildYearlySummaries(monthlyPerformance);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Gesamt-Performance pro Jahr',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Card(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text('Jahr')),
                DataColumn(label: Text('Scoring Ø'), numeric: true),
                DataColumn(label: Text('Average Ø'), numeric: true),
                DataColumn(label: Text('Checkout Ø'), numeric: true),
                DataColumn(label: Text('Gewertete Legs'), numeric: true),
              ],
              rows: [
                for (final row in yearlyRows)
                  DataRow(
                    cells: [
                      DataCell(Text('${row.year}')),
                      DataCell(Text(_fmt(row.scoring))),
                      DataCell(Text(_fmt(row.average))),
                      DataCell(
                        Text(
                          row.checkoutRate == null
                              ? '–'
                              : '${_fmt(row.checkoutRate)} %',
                        ),
                      ),
                      DataCell(Text('${row.weightedLegs}')),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ExpansionTile(
            initiallyExpanded: false,
            title: Text(
              'Gesamt-Performance pro Monat',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            children: [chart],
          ),
        ),
      ],
    );
  }

  static String _fmt(double? value) => value?.toStringAsFixed(1) ?? '–';

  static List<
    ({
      int year,
      int weightedLegs,
      double? scoring,
      double? average,
      double? checkoutRate,
    })
  >
  _buildYearlySummaries(List<RankingMonthlyClubPerformance> items) {
    final byYear = <int, List<RankingMonthlyClubPerformance>>{};
    for (final item in items) {
      byYear.putIfAbsent(item.year, () => []).add(item);
    }
    double? weightedMean(
      List<RankingMonthlyClubPerformance> entries,
      double? Function(RankingMonthlyClubPerformance) valueOf,
    ) {
      var sum = 0.0;
      var weight = 0;
      for (final entry in entries) {
        final v = valueOf(entry);
        if (v == null || entry.weightedLegs <= 0) continue;
        sum += v * entry.weightedLegs;
        weight += entry.weightedLegs;
      }
      return weight == 0 ? null : sum / weight;
    }

    final years = byYear.keys.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final year in years)
        () {
          final entries = byYear[year]!;
          return (
            year: year,
            weightedLegs: entries.fold<int>(0, (s, e) => s + e.weightedLegs),
            scoring: weightedMean(entries, (e) => e.scoring),
            average: weightedMean(entries, (e) => e.average),
            checkoutRate: weightedMean(entries, (e) => e.checkoutRate),
          );
        }(),
    ];
  }
}
