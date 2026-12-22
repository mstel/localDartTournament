import 'dart:math' as math;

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
        _YearlyComparisonCharts(rows: yearlyRows.reversed.toList()),
        const SizedBox(height: 12),
        Card(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text('Jahr')),
                DataColumn(label: Text('Scoring Ø'), numeric: true),
                DataColumn(label: Text('Bestes Scoring / M.'), numeric: true),
                DataColumn(label: Text('Average Ø'), numeric: true),
                DataColumn(label: Text('Bester Average / M.'), numeric: true),
                DataColumn(label: Text('Checkout Ø'), numeric: true),
                DataColumn(label: Text('Bestes Checkout / M.'), numeric: true),
                DataColumn(label: Text('Gewertete Legs'), numeric: true),
              ],
              rows: [
                for (final row in yearlyRows)
                  DataRow(
                    cells: [
                      DataCell(Text('${row.year}')),
                      DataCell(Text(_fmt(row.scoring))),
                      DataCell(Text(_fmt(row.bestScoring))),
                      DataCell(Text(_fmt(row.average))),
                      DataCell(Text(_fmt(row.bestAverage))),
                      DataCell(
                        Text(
                          row.checkoutRate == null
                              ? '–'
                              : '${_fmt(row.checkoutRate)} %',
                        ),
                      ),
                      DataCell(
                        Text(
                          row.bestCheckoutRate == null
                              ? '–'
                              : '${_fmt(row.bestCheckoutRate)} %',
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
      double? bestScoring,
      double? average,
      double? bestAverage,
      double? checkoutRate,
      double? bestCheckoutRate,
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

    double? bestOf(
      List<RankingMonthlyClubPerformance> entries,
      double? Function(RankingMonthlyClubPerformance) valueOf,
    ) {
      double? best;
      for (final entry in entries) {
        final v = valueOf(entry);
        if (v == null) continue;
        if (best == null || v > best) best = v;
      }
      return best;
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
            bestScoring: bestOf(entries, (e) => e.scoring),
            average: weightedMean(entries, (e) => e.average),
            bestAverage: bestOf(entries, (e) => e.average),
            checkoutRate: weightedMean(entries, (e) => e.checkoutRate),
            bestCheckoutRate: bestOf(entries, (e) => e.checkoutRate),
          );
        }(),
    ];
  }
}

typedef _YearlyClubSummaryRow = ({
  int year,
  int weightedLegs,
  double? scoring,
  double? bestScoring,
  double? average,
  double? bestAverage,
  double? checkoutRate,
  double? bestCheckoutRate,
});

class _YearlyComparisonCharts extends StatelessWidget {
  const _YearlyComparisonCharts({required this.rows});

  final List<_YearlyClubSummaryRow> rows;

  @override
  Widget build(BuildContext context) {
    final configs = [
      (
        label: 'Scoring',
        color: const Color(0xFF4FC3F7),
        isPercent: false,
        avgOf: (_YearlyClubSummaryRow r) => r.scoring,
        bestOf: (_YearlyClubSummaryRow r) => r.bestScoring,
      ),
      (
        label: 'Average',
        color: const Color(0xFFFFB74D),
        isPercent: false,
        avgOf: (_YearlyClubSummaryRow r) => r.average,
        bestOf: (_YearlyClubSummaryRow r) => r.bestAverage,
      ),
      (
        label: 'Checkout Quote',
        color: const Color(0xFF81C784),
        isPercent: true,
        avgOf: (_YearlyClubSummaryRow r) => r.checkoutRate,
        bestOf: (_YearlyClubSummaryRow r) => r.bestCheckoutRate,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final cfg in configs)
          if (rows.any((r) => cfg.avgOf(r) != null || cfg.bestOf(r) != null))
            _YearlyComparisonChartCard(
              label: cfg.label,
              color: cfg.color,
              isPercent: cfg.isPercent,
              rows: rows,
              avgOf: cfg.avgOf,
              bestOf: cfg.bestOf,
            ),
      ],
    );
  }
}

class _YearlyComparisonChartCard extends StatefulWidget {
  const _YearlyComparisonChartCard({
    required this.label,
    required this.color,
    required this.isPercent,
    required this.rows,
    required this.avgOf,
    required this.bestOf,
  });

  final String label;
  final Color color;
  final bool isPercent;
  final List<_YearlyClubSummaryRow> rows;
  final double? Function(_YearlyClubSummaryRow) avgOf;
  final double? Function(_YearlyClubSummaryRow) bestOf;

  @override
  State<_YearlyComparisonChartCard> createState() =>
      _YearlyComparisonChartCardState();
}

class _YearlyComparisonChartCardState
    extends State<_YearlyComparisonChartCard> {
  int? _selectedIndex;

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    final bestValues = [for (final r in rows) widget.bestOf(r)];
    final avgValues = [for (final r in rows) widget.avgOf(r)];
    final trendPoints = <(double, double)>[
      for (var i = 0; i < avgValues.length; i++)
        if (avgValues[i] != null) (i.toDouble(), avgValues[i]!),
    ];
    final trend = _yearlyTrendLabel(trendPoints);
    final selected =
        _selectedIndex != null &&
            _selectedIndex! >= 0 &&
            _selectedIndex! < rows.length
        ? rows[_selectedIndex!]
        : null;
    final unit = widget.isPercent ? ' %' : '';
    String fmt(double? v) => v == null ? '–' : '${v.toStringAsFixed(1)}$unit';
    final tooltipText = selected == null
        ? ''
        : [
            '${widget.label} · ${selected.year}',
            'Monatsbestwert: ${fmt(widget.bestOf(selected))}',
            'Jahres-Ø: ${fmt(widget.avgOf(selected))}',
            'Gewertete Legs: ${selected.weightedLegs}',
          ].join('\n');

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  '${widget.label} · Jahresvergleich',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  'Durchgezogen: Monatsbestwert · Gestrichelt: Jahres-Ø${trend == null ? '' : ' · $trend'}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 160,
              child: LayoutBuilder(
                builder: (context, constraints) => Tooltip(
                  message: tooltipText,
                  child: MouseRegion(
                    onHover: (event) => _selectAt(
                      event.localPosition.dx,
                      constraints.maxWidth,
                      rows.length,
                    ),
                    onExit: (_) {
                      if (_selectedIndex != null) {
                        setState(() => _selectedIndex = null);
                      }
                    },
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (event) => _selectAt(
                        event.localPosition.dx,
                        constraints.maxWidth,
                        rows.length,
                      ),
                      child: CustomPaint(
                        painter: _YearlyComparisonPainter(
                          years: [for (final r in rows) r.year],
                          bestValues: bestValues,
                          avgValues: avgValues,
                          color: widget.color,
                          isPercent: widget.isPercent,
                          textColor: Theme.of(
                            context,
                          ).colorScheme.onSurfaceVariant,
                          gridColor: Theme.of(
                            context,
                          ).colorScheme.outlineVariant,
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _selectAt(double dx, double width, int count) {
    if (count == 0) return;
    const left = 48.0;
    const right = 14.0;
    final graphWidth = width - left - right;
    if (graphWidth <= 0 || dx < left || dx > width - right) return;
    final index = count == 1
        ? 0
        : (((dx - left) / graphWidth) * (count - 1)).round().clamp(0, count - 1);
    if (_selectedIndex != index) {
      setState(() => _selectedIndex = index);
    }
  }
}

class _YearlyComparisonPainter extends CustomPainter {
  const _YearlyComparisonPainter({
    required this.years,
    required this.bestValues,
    required this.avgValues,
    required this.color,
    required this.isPercent,
    required this.textColor,
    required this.gridColor,
  });

  final List<int> years;
  final List<double?> bestValues;
  final List<double?> avgValues;
  final Color color;
  final bool isPercent;
  final Color textColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 48.0;
    const right = 14.0;
    const top = 12.0;
    const bottom = 24.0;
    final graph = Rect.fromLTRB(
      left,
      top,
      size.width - right,
      size.height - bottom,
    );
    if (graph.width <= 0 || graph.height <= 0 || years.isEmpty) return;

    final allValues = [
      ...bestValues.whereType<double>(),
      ...avgValues.whereType<double>(),
    ];
    if (allValues.isEmpty) return;

    final minV = allValues.reduce(math.min);
    final maxV = allValues.reduce(math.max);
    final range = maxV - minV;
    final pad = range == 0 ? math.max(maxV.abs() * 0.1, 1.0) : range * 0.12;
    final axisMin = math.max(0.0, minV - pad).toDouble();
    final axisMax = maxV + pad;
    final axisRange = axisMax - axisMin;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.7;
    final labelPainter = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.right,
    );
    for (var line = 0; line <= 4; line++) {
      final f = line / 4;
      final y = graph.top + graph.height * f;
      canvas.drawLine(Offset(graph.left, y), Offset(graph.right, y), gridPaint);
      final value = axisMax - axisRange * f;
      labelPainter.text = TextSpan(
        text: value.toStringAsFixed(isPercent && axisRange >= 4 ? 0 : 1),
        style: TextStyle(color: textColor, fontSize: 10),
      );
      labelPainter.layout(maxWidth: left - 6);
      labelPainter.paint(canvas, Offset(0, y - labelPainter.height / 2));
    }

    final yearPainter = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    );
    double xAt(int i) => years.length == 1
        ? graph.center.dx
        : graph.left + graph.width * i / (years.length - 1);
    double yAt(double v) {
      final norm = axisRange == 0
          ? 0.5
          : ((v - axisMin) / axisRange).clamp(0.0, 1.0).toDouble();
      return graph.bottom - norm * graph.height;
    }

    for (var i = 0; i < years.length; i++) {
      yearPainter.text = TextSpan(
        text: '${years[i]}',
        style: TextStyle(color: textColor, fontSize: 10),
      );
      yearPainter.layout();
      yearPainter.paint(
        canvas,
        Offset(xAt(i) - yearPainter.width / 2, graph.bottom + 5),
      );
    }

    void drawSeries(List<double?> values, {required bool dashed}) {
      final points = <(int, double)>[
        for (var i = 0; i < values.length; i++)
          if (values[i] != null) (i, values[i]!),
      ];
      if (points.isEmpty) return;
      final paint = Paint()
        ..color = dashed ? color.withAlpha(190) : color
        ..strokeWidth = dashed ? 2.0 : 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < points.length; i++) {
        final p = Offset(xAt(points[i].$1), yAt(points[i].$2));
        canvas.drawCircle(p, dashed ? 3.0 : 3.8, Paint()..color = paint.color);
        if (i == 0) continue;
        final prev = Offset(xAt(points[i - 1].$1), yAt(points[i - 1].$2));
        if (!dashed) {
          canvas.drawLine(prev, p, paint);
        } else {
          final delta = p - prev;
          final dist = delta.distance;
          if (dist <= 0) continue;
          final dir = delta / dist;
          const dash = 6.0;
          const gap = 4.0;
          for (var d = 0.0; d < dist; d += dash + gap) {
            final start = prev + dir * d;
            final end = prev + dir * math.min(d + dash, dist);
            canvas.drawLine(start, end, paint);
          }
        }
      }
    }

    drawSeries(avgValues, dashed: true);
    drawSeries(bestValues, dashed: false);

    final trendSource = [
      for (var i = 0; i < avgValues.length; i++)
        if (avgValues[i] != null) (i.toDouble(), avgValues[i]!),
    ];
    final reg = _yearlyLinearRegression(trendSource);
    if (reg != null && trendSource.length >= 2) {
      final firstIdx = trendSource.first.$1.toInt();
      final lastIdx = trendSource.last.$1.toInt();
      final y1 = (reg.slope * firstIdx + reg.intercept).clamp(axisMin, axisMax);
      final y2 = (reg.slope * lastIdx + reg.intercept).clamp(axisMin, axisMax);
      final p1 = Offset(xAt(firstIdx), yAt(y1));
      final p2 = Offset(xAt(lastIdx), yAt(y2));
      final delta = p2 - p1;
      final dist = delta.distance;
      if (dist > 0) {
        final dir = delta / dist;
        final trendPaint = Paint()
          ..color = textColor.withAlpha(180)
          ..strokeWidth = 1.5
          ..style = PaintingStyle.stroke;
        const dash = 3.0;
        const gap = 4.0;
        for (var d = 0.0; d < dist; d += dash + gap) {
          canvas.drawLine(
            p1 + dir * d,
            p1 + dir * math.min(d + dash, dist),
            trendPaint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _YearlyComparisonPainter oldDelegate) =>
      years != oldDelegate.years ||
      bestValues != oldDelegate.bestValues ||
      avgValues != oldDelegate.avgValues ||
      color != oldDelegate.color ||
      isPercent != oldDelegate.isPercent ||
      textColor != oldDelegate.textColor ||
      gridColor != oldDelegate.gridColor;
}

({double slope, double intercept})? _yearlyLinearRegression(
  List<(double, double)> points,
) {
  if (points.length < 2) return null;
  final n = points.length;
  var sumX = 0.0;
  var sumY = 0.0;
  var sumXY = 0.0;
  var sumXX = 0.0;
  for (final (x, y) in points) {
    sumX += x;
    sumY += y;
    sumXY += x * y;
    sumXX += x * x;
  }
  final denom = n * sumXX - sumX * sumX;
  if (denom.abs() < 1e-9) return null;
  final slope = (n * sumXY - sumX * sumY) / denom;
  final intercept = (sumY - slope * sumX) / n;
  return (slope: slope, intercept: intercept);
}

String? _yearlyTrendLabel(List<(double, double)> points) {
  final reg = _yearlyLinearRegression(points);
  if (reg == null) return null;
  if (reg.slope > 0.05) return 'Trend ↗';
  if (reg.slope < -0.05) return 'Trend ↘';
  return 'Trend →';
}
