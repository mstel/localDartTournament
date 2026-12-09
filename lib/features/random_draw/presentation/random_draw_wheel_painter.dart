import 'dart:math';

import 'package:flutter/material.dart';

class RandomDrawWheelPainter extends CustomPainter {
  const RandomDrawWheelPainter({
    required this.names,
    required this.selectedPlayer,
    required this.rotation,
    required this.colors,
  });

  final List<String> names;
  final int? selectedPlayer;
  final double rotation;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 8;
    final rect = Rect.fromCircle(center: center, radius: radius);
    if (names.isEmpty) {
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = colors.surfaceContainerHighest,
      );
      return;
    }
    final segmentAngle = 2 * pi / names.length;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotation);
    canvas.translate(-center.dx, -center.dy);
    for (var index = 0; index < names.length; index++) {
      final selected = selectedPlayer == index;
      final fill = Paint()
        ..color = selected
            ? colors.tertiaryContainer
            : index.isEven
            ? colors.primaryContainer
            : colors.secondaryContainer;
      canvas.drawArc(rect, index * segmentAngle, segmentAngle, true, fill);
      canvas.drawArc(
        rect,
        index * segmentAngle,
        segmentAngle,
        true,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = colors.outlineVariant,
      );
      final angle = (index + 0.5) * segmentAngle;
      final label = TextPainter(
        text: TextSpan(
          text: names[index],
          style: TextStyle(
            color: colors.onSurface,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            fontSize: names.length > 24
                ? 8
                : names.length > 14
                ? 9
                : 11,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: radius * 0.38);
      canvas.save();
      canvas.translate(
        center.dx + cos(angle) * radius * 0.68,
        center.dy + sin(angle) * radius * 0.68,
      );
      canvas.rotate(angle > pi / 2 && angle < 3 * pi / 2 ? angle + pi : angle);
      label.paint(canvas, Offset(-label.width / 2, -label.height / 2));
      canvas.restore();
    }
    canvas.restore();
    canvas.drawCircle(center, radius * 0.2, Paint()..color = colors.surface);
    canvas.drawCircle(
      center,
      radius * 0.2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = colors.primary,
    );
    canvas.drawPath(
      Path()
        ..moveTo(center.dx - 14, 0)
        ..lineTo(center.dx + 14, 0)
        ..lineTo(center.dx, 20)
        ..close(),
      Paint()..color = colors.error,
    );
  }

  @override
  bool shouldRepaint(covariant RandomDrawWheelPainter oldDelegate) =>
      oldDelegate.names != names ||
      oldDelegate.selectedPlayer != selectedPlayer ||
      oldDelegate.rotation != rotation ||
      oldDelegate.colors != colors;
}
