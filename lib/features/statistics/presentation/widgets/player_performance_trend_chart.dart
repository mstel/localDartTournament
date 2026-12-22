import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/player_monthly_performance.dart';

class PlayerPerformanceTrendChart extends StatefulWidget {
  const PlayerPerformanceTrendChart({
    super.key,
    required this.entries,
    required this.year,
    this.title = 'Performance-Entwicklung',
    this.seriesIndexes,
    this.showMatchOutcomeDetails = true,
  });

  final List<PlayerMonthlyPerformance> entries;
  final int? year;
  final String title;

  /// Optional filter, e.g. `const [3]` for a dedicated win-rate chart.
  final List<int>? seriesIndexes;
  final bool showMatchOutcomeDetails;

  static const series = [
    (label: 'Scoring', color: Color(0xFF4FC3F7)),
    (label: 'Average', color: Color(0xFFFFB74D)),
    (label: 'Checkout Quote', color: Color(0xFF81C784)),
    (label: 'Siegesrate', color: Color(0xFFBA68C8)),
  ];

  @override
  State<PlayerPerformanceTrendChart> createState() =>
      _PlayerPerformanceTrendChartState();
}

class _PlayerPerformanceTrendChartState
    extends State<PlayerPerformanceTrendChart> {
  @override
  Widget build(BuildContext context) {
    if (widget.entries.isEmpty) return const SizedBox.shrink();
    final years = widget.year == null
        ? widget.entries.map((entry) => entry.year).toSet().toList()
        : [widget.year!];
    years.sort((left, right) => right.compareTo(left));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        for (final chartYear in years)
          for (final series
              in widget.seriesIndexes ??
                  List<int>.generate(
                    PlayerPerformanceTrendChart.series.length,
                    (index) => index,
                  ))
            if (widget.entries.any(
              (entry) =>
                  entry.year == chartYear &&
                  _seriesValue(entry, series) != null,
            ))
              _YearPerformanceChart(
                key: ValueKey('performance-chart-$chartYear-$series'),
                year: chartYear,
                series: series,
                showMatchOutcomeDetails: widget.showMatchOutcomeDetails,
                entries: widget.entries
                    .where((entry) => entry.year == chartYear)
                    .toList(),
              ),
      ],
    );
  }
}

class _YearPerformanceChart extends StatefulWidget {
  const _YearPerformanceChart({
    super.key,
    required this.year,
    required this.series,
    required this.showMatchOutcomeDetails,
    required this.entries,
  });

  final int year;
  final int series;
  final bool showMatchOutcomeDetails;
  final List<PlayerMonthlyPerformance> entries;

  @override
  State<_YearPerformanceChart> createState() => _YearPerformanceChartState();
}

class _YearPerformanceChartState extends State<_YearPerformanceChart> {
  int? _selectedMonth;

  @override
  Widget build(BuildContext context) {
    final entries = [...widget.entries]
      ..sort((left, right) => left.month.compareTo(right.month));
    if (entries.isEmpty) return const SizedBox.shrink();
    final firstMonth = entries.first.month;
    final lastMonth = entries.last.month;
    final byMonth = {for (final entry in entries) entry.month: entry};
    final data = [
      for (var month = firstMonth; month <= lastMonth; month++) byMonth[month],
    ];
    final selected = _selectedMonth == null ? null : byMonth[_selectedMonth!];
    final nonNullValues = [
      for (final entry in entries)
        if (_seriesValue(entry, widget.series) case final v?)
          (value: v, weight: entry.weightedLegs),
    ];
    final bestValue = nonNullValues.isEmpty
        ? null
        : nonNullValues.map((e) => e.value).reduce(math.max);
    final avgValue = _weightedAverage(nonNullValues);
    final trend = _linearTrendSymbol([
      for (var i = 0; i < data.length; i++)
        if (_seriesValue(data[i], widget.series) case final v?) (i.toDouble(), v),
    ]);
    final unitSuffix = widget.series == 2 || widget.series == 3 ? ' %' : '';
    return Card(
      margin: const EdgeInsets.only(top: 8),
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
                  '${PlayerPerformanceTrendChart.series[widget.series].label} · ${widget.year}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (bestValue != null && avgValue != null)
                  Text(
                    'Best: ${bestValue.toStringAsFixed(1)}$unitSuffix · Ø ${avgValue.toStringAsFixed(1)}$unitSuffix${trend == null ? '' : ' · $trend'}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 180,
              child: LayoutBuilder(
                builder: (context, constraints) => Tooltip(
                  message: selected == null
                      ? ''
                      : _performanceTooltipText(
                          selected,
                          showMatchOutcomeDetails:
                              widget.showMatchOutcomeDetails,
                        ),
                  child: MouseRegion(
                    onHover: (event) => _selectAt(
                      event.localPosition.dx,
                      constraints.maxWidth,
                      firstMonth,
                      lastMonth,
                    ),
                    onExit: (_) {
                      if (_selectedMonth != null) {
                        setState(() => _selectedMonth = null);
                      }
                    },
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (event) => _selectAt(
                        event.localPosition.dx,
                        constraints.maxWidth,
                        firstMonth,
                        lastMonth,
                      ),
                      child: CustomPaint(
                        painter: _PerformanceChartPainter(
                          entries: data,
                          firstMonth: firstMonth,
                          series: widget.series,
                          averageValue: avgValue,
                          color: PlayerPerformanceTrendChart
                              .series[widget.series]
                              .color,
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

  void _selectAt(double dx, double width, int firstMonth, int lastMonth) {
    const graphLeft = 48.0;
    const graphRight = 8.0;
    final graphWidth = width - graphLeft - graphRight;
    if (graphWidth <= 0 || dx < graphLeft || dx > width - graphRight) return;
    final monthCount = lastMonth - firstMonth + 1;
    final index = monthCount == 1
        ? 0
        : (((dx - graphLeft) / graphWidth) * (monthCount - 1)).round().clamp(
            0,
            monthCount - 1,
          );
    final selectedMonth = firstMonth + index;
    final hasData = widget.entries.any((entry) => entry.month == selectedMonth);
    final nextSelectedMonth = hasData ? selectedMonth : null;
    if (_selectedMonth != nextSelectedMonth) {
      setState(() => _selectedMonth = nextSelectedMonth);
    }
  }
}

String _performanceTooltipText(
  PlayerMonthlyPerformance entry, {
  required bool showMatchOutcomeDetails,
}) {
  final month = const [
    'Januar',
    'Februar',
    'März',
    'April',
    'Mai',
    'Juni',
    'Juli',
    'August',
    'September',
    'Oktober',
    'November',
    'Dezember',
  ][entry.month - 1];
  String format(double? value) => value?.toStringAsFixed(1) ?? '–';
  return [
    '$month ${entry.year}',
    if (showMatchOutcomeDetails) ...[
      'Partien: ${entry.matches}',
      'Gewonnen: ${entry.wins}',
      'Verloren: ${entry.losses}',
      'Siegesrate: ${format(entry.winRate)} %',
    ],
    if (!showMatchOutcomeDetails) 'Gewertete Legs: ${entry.weightedLegs}',
    'Scoring: ${format(entry.scoring)}',
    'Average: ${format(entry.average)}',
    'Checkout Quote: ${entry.checkoutRate == null ? "–" : "${format(entry.checkoutRate)} %"}',
  ].join('\n');
}

class _PerformanceChartPainter extends CustomPainter {
  const _PerformanceChartPainter({
    required this.entries,
    required this.firstMonth,
    required this.series,
    required this.color,
    required this.textColor,
    required this.gridColor,
    this.averageValue,
  });

  final List<PlayerMonthlyPerformance?> entries;
  final int firstMonth;
  final int series;
  final Color color;
  final Color textColor;
  final Color gridColor;
  final double? averageValue;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 48.0;
    const right = 8.0;
    const top = 12.0;
    const bottom = 24.0;
    final graph = Rect.fromLTRB(
      left,
      top,
      size.width - right,
      size.height - bottom,
    );
    if (graph.width <= 0 || graph.height <= 0) return;
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.7;
    final values = [for (final entry in entries) _value(entry)];
    final present = [
      for (var index = 0; index < values.length; index++)
        if (values[index] != null) (index, values[index]!),
    ];
    if (present.isEmpty) return;
    final minimum = present.map((point) => point.$2).reduce(math.min);
    final maximum = present.map((point) => point.$2).reduce(math.max);
    final range = maximum - minimum;
    final padding = range == 0
        ? math.max(maximum.abs() * 0.1, 1.0).toDouble()
        : range * 0.1;
    final axisMinimum = math.max(0.0, minimum - padding).toDouble();
    final axisMaximum = maximum + padding;
    final axisRange = axisMaximum - axisMinimum;
    final axisLabel = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.right,
    );
    for (var line = 0; line <= 4; line++) {
      final fraction = line / 4;
      final y = graph.top + graph.height * fraction;
      canvas.drawLine(Offset(graph.left, y), Offset(graph.right, y), gridPaint);
      final value = axisMaximum - axisRange * fraction;
      axisLabel.text = TextSpan(
        text: value.toStringAsFixed(series == 2 && axisRange >= 4 ? 0 : 1),
        style: TextStyle(color: textColor, fontSize: 10),
      );
      axisLabel.layout(maxWidth: left - 6);
      axisLabel.paint(canvas, Offset(0, y - axisLabel.height / 2));
    }
    final monthPaint = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    );
    final monthCount = entries.length;
    for (var index = 0; index < monthCount; index++) {
      final month = firstMonth + index;
      final x = monthCount == 1
          ? graph.center.dx
          : graph.left + graph.width * index / (monthCount - 1);
      monthPaint.text = TextSpan(
        text: _monthName(month),
        style: TextStyle(color: textColor, fontSize: 10),
      );
      monthPaint.layout();
      monthPaint.paint(
        canvas,
        Offset(x - monthPaint.width / 2, graph.bottom + 5),
      );
    }

    Offset point(int index, double value) {
      final x = monthCount == 1
          ? graph.center.dx
          : graph.left + graph.width * index / (monthCount - 1);
      final normalized = axisRange == 0
          ? 0.5
          : ((value - axisMinimum) / axisRange).clamp(0.0, 1.0).toDouble();
      return Offset(x, graph.bottom - normalized * graph.height);
    }

    final path = Path();
    final firstPresentIndex = present.first.$1;
    if (firstPresentIndex > 0) {
      final backfillStart = point(0, present.first.$2);
      final firstReal = point(firstPresentIndex, present.first.$2);
      path.moveTo(backfillStart.dx, backfillStart.dy);
      path.lineTo(firstReal.dx, firstReal.dy);
    }
    for (final (index, value) in present) {
      final currentPoint = point(index, value);
      if (index == firstPresentIndex && firstPresentIndex == 0) {
        path.moveTo(currentPoint.dx, currentPoint.dy);
      } else {
        path.lineTo(currentPoint.dx, currentPoint.dy);
      }
      canvas.drawCircle(currentPoint, 3.5, Paint()..color = color);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
    if (present.length >= 2) {
      final regression = _linearRegression([
        for (final p in present) (p.$1.toDouble(), p.$2),
      ]);
      if (regression != null) {
        final startX = present.first.$1.toDouble();
        final endX = present.last.$1.toDouble();
        final startY = (regression.slope * startX + regression.intercept).clamp(
          axisMinimum,
          axisMaximum,
        );
        final endY = (regression.slope * endX + regression.intercept).clamp(
          axisMinimum,
          axisMaximum,
        );
        final p1 = point(present.first.$1, startY);
        final p2 = point(present.last.$1, endY);
        final trendPaint = Paint()
          ..color = textColor.withAlpha(180)
          ..strokeWidth = 1.5
          ..style = PaintingStyle.stroke;
        final delta = p2 - p1;
        final dist = delta.distance;
        if (dist > 0) {
          final dir = delta / dist;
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
    if (averageValue != null) {
      final normalizedAvg = axisRange == 0
          ? 0.5
          : ((averageValue! - axisMinimum) / axisRange)
                .clamp(0.0, 1.0)
                .toDouble();
      final avgY = graph.bottom - normalizedAvg * graph.height;
      final dashPaint = Paint()
        ..color = color.withAlpha(180)
        ..strokeWidth = 1.4
        ..style = PaintingStyle.stroke;
      const dashWidth = 6.0;
      const dashGap = 4.0;
      for (var x = graph.left; x < graph.right; x += dashWidth + dashGap) {
        canvas.drawLine(
          Offset(x, avgY),
          Offset(math.min(x + dashWidth, graph.right), avgY),
          dashPaint,
        );
      }
    }
  }

  double? _value(PlayerMonthlyPerformance? entry) =>
      _seriesValue(entry, series);

  static String _monthName(int month) => const [
    'Jan',
    'Feb',
    'Mär',
    'Apr',
    'Mai',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Okt',
    'Nov',
    'Dez',
  ][month - 1];

  @override
  bool shouldRepaint(covariant _PerformanceChartPainter oldDelegate) =>
      entries != oldDelegate.entries ||
      series != oldDelegate.series ||
      color != oldDelegate.color ||
      textColor != oldDelegate.textColor ||
      firstMonth != oldDelegate.firstMonth ||
      gridColor != oldDelegate.gridColor ||
      averageValue != oldDelegate.averageValue;
}

double? _seriesValue(PlayerMonthlyPerformance? entry, int series) =>
    switch (series) {
      0 => entry?.scoring,
      1 => entry?.average,
      2 => entry?.checkoutRate,
      _ => entry?.winRate,
    };

double? _weightedAverage(List<({double value, int weight})> items) {
  if (items.isEmpty) return null;
  var weightedSum = 0.0;
  var totalWeight = 0;
  for (final item in items) {
    if (item.weight > 0) {
      weightedSum += item.value * item.weight;
      totalWeight += item.weight;
    }
  }
  if (totalWeight > 0) return weightedSum / totalWeight;
  return items.fold<double>(0, (sum, item) => sum + item.value) / items.length;
}

({double slope, double intercept})? _linearRegression(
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

String? _linearTrendSymbol(List<(double, double)> points) {
  final reg = _linearRegression(points);
  if (reg == null) return null;
  if (reg.slope > 0.05) return 'Trend ↗';
  if (reg.slope < -0.05) return 'Trend ↘';
  return 'Trend →';
}
