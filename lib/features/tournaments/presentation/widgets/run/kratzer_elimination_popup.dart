import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../domain/tournament_models.dart';

class KratzerEliminationPopup extends StatefulWidget {
  const KratzerEliminationPopup({
    super.key,
    required this.displayStyle,
    required this.playerNames,
    required this.onDismiss,
  });

  final KratzerLifeDisplayStyle displayStyle;
  final List<String> playerNames;
  final VoidCallback onDismiss;

  @override
  State<KratzerEliminationPopup> createState() =>
      _KratzerEliminationPopupState();
}

class _KratzerEliminationPopupState extends State<KratzerEliminationPopup>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) {
      final progress = _controller.value;
      final opacity = progress < 0.1
          ? progress * 10
          : progress > 0.85
          ? (1 - progress) / 0.15
          : 1.0;
      return Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onDismiss,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 600;
              return Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(child: _buildBackdrop(progress)),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 900),
                    child: Padding(
                      padding: EdgeInsets.all(compact ? 20 : 40),
                      child: Transform.scale(
                        scale: 0.86 + 0.14 * math.sin(progress * math.pi),
                        child: _buildMessage(context, compact),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      );
    },
  );

  Widget _buildBackdrop(double progress) {
    switch (widget.displayStyle) {
      case KratzerLifeDisplayStyle.hearts:
        return const ColoredBox(color: Color(0xB8000000));
      case KratzerLifeDisplayStyle.scratches:
        return CustomPaint(
          foregroundPainter: _MirrorCrackPainter(progress: progress),
          child: const ColoredBox(color: Color(0x884A5158)),
        );
      case KratzerLifeDisplayStyle.minimalist:
        return const ColoredBox(color: Color(0x99000000));
    }
  }

  Widget _buildMessage(BuildContext context, bool compact) {
    final title = widget.displayStyle == KratzerLifeDisplayStyle.hearts
        ? 'GAME OVER'
        : 'Ausgeschieden';
    final color = widget.displayStyle == KratzerLifeDisplayStyle.hearts
        ? const Color(0xFFFF4B5C)
        : widget.displayStyle == KratzerLifeDisplayStyle.scratches
        ? const Color(0xFFF2F2F2)
        : const Color(0xFFFFD166);
    final names = widget.playerNames.join(' · ');

    return Semantics(
      liveRegion: true,
      label: '$title: $names',
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 22 : 40,
          vertical: compact ? 22 : 32,
        ),
        decoration: BoxDecoration(
          color: widget.displayStyle == KratzerLifeDisplayStyle.hearts
              ? const Color(0xFF15131B)
              : const Color(0xEE20252A),
          border: Border.all(color: color, width: compact ? 3 : 4),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.45),
              blurRadius: compact ? 20 : 36,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.displayStyle == KratzerLifeDisplayStyle.hearts)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Wrap(
                  spacing: 10,
                  children: [
                    for (var index = 0; index < 3; index++)
                      Icon(
                        Icons.favorite,
                        color: index == 1
                            ? const Color(0xFFFF4B5C)
                            : const Color(0xFF8C2635),
                        size: compact ? 26 : 38,
                      ),
                  ],
                ),
              ),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: color,
                fontFamily: 'monospace',
                fontSize: compact ? 32 : 56,
                fontWeight: FontWeight.w900,
                letterSpacing:
                    widget.displayStyle == KratzerLifeDisplayStyle.hearts
                    ? 5
                    : 1,
              ),
            ),
            if (names.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                names,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: compact ? 20 : 30,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MirrorCrackPainter extends CustomPainter {
  const _MirrorCrackPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: (0.25 + progress * 0.55))
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final centers = [
      Offset(size.width * 0.5, size.height * 0.48),
      Offset(size.width * 0.22, size.height * 0.25),
      Offset(size.width * 0.78, size.height * 0.72),
    ];
    for (final center in centers) {
      for (var ray = 0; ray < 8; ray++) {
        final angle = ray * math.pi / 4;
        final length = (size.longestSide * 0.62) * progress;
        final end = Offset(
          center.dx + length * math.cos(angle),
          center.dy + length * math.sin(angle),
        );
        final bend = Offset(
          center.dx + (end.dx - center.dx) * 0.55 + (ray.isEven ? 18 : -18),
          center.dy + (end.dy - center.dy) * 0.55,
        );
        canvas.drawPath(
          Path()
            ..moveTo(center.dx, center.dy)
            ..lineTo(bend.dx, bend.dy)
            ..lineTo(end.dx, end.dy),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_MirrorCrackPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
