import 'package:flutter/material.dart';

import '../../../domain/tournament_models.dart';

class KratzerLifeIndicator extends StatelessWidget {
  const KratzerLifeIndicator({
    super.key,
    required this.lives,
    required this.maximumLives,
    required this.style,
    this.changed = false,
  });

  final int lives;
  final int maximumLives;
  final KratzerLifeDisplayStyle style;
  final bool changed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final configuredMaximum = maximumLives.clamp(1, 12).toInt();
    final safeLives = lives.clamp(0, 12).toInt();
    final safeMaximum = safeLives > configuredMaximum
        ? safeLives
        : configuredMaximum;
    final activeColor = changed ? Colors.amber : const Color(0xFFE53935);
    final inactiveColor = theme.colorScheme.onSurface.withValues(alpha: 0.28);
    final body = switch (style) {
      KratzerLifeDisplayStyle.minimalist => Text(
        safeLives == 0 ? '0 Leben · Ausgeschieden' : '$safeLives Leben',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: changed ? Colors.amber : null,
          fontWeight: changed ? FontWeight.bold : null,
        ),
      ),
      KratzerLifeDisplayStyle.scratches => _buildScratches(
        safeLives,
        safeMaximum,
        activeColor,
        inactiveColor,
        theme,
      ),
      KratzerLifeDisplayStyle.hearts => _buildHearts(
        safeLives,
        safeMaximum,
        activeColor,
        inactiveColor,
        theme,
      ),
    };
    return Semantics(
      label: safeLives == 0
          ? 'Ausgeschieden, 0 von $safeMaximum Leben'
          : '$safeLives von $safeMaximum Leben',
      child: AnimatedDefaultTextStyle(
        duration: const Duration(milliseconds: 180),
        style: DefaultTextStyle.of(context).style,
        child: body,
      ),
    );
  }

  Widget _buildScratches(
    int lives,
    int maximum,
    Color activeColor,
    Color inactiveColor,
    ThemeData theme,
  ) {
    final marks = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < maximum; index++)
          SizedBox(
            width: 12,
            height: 24,
            child: CustomPaint(
              painter: _ScratchPainter(
                color: index < maximum - lives ? activeColor : inactiveColor,
              ),
            ),
          ),
      ],
    );
    if (lives > 0) return marks;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            marks,
            SizedBox(
              width: maximum * 12.0,
              height: 24,
              child: const CustomPaint(painter: _EliminatedStrikePainter()),
            ),
          ],
        ),
        const SizedBox(width: 6),
        _animatedEliminationLabel('Ausgeschieden', theme),
      ],
    );
  }

  Widget _buildHearts(
    int lives,
    int maximum,
    Color activeColor,
    Color inactiveColor,
    ThemeData theme,
  ) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var index = 0; index < maximum; index++)
        Icon(
          index < lives ? Icons.favorite : Icons.favorite_border,
          size: 20,
          color: index < lives ? activeColor : inactiveColor,
        ),
      if (lives == 0) ...[
        const SizedBox(width: 6),
        _animatedEliminationLabel('Game over', theme),
      ],
    ],
  );

  Widget _animatedEliminationLabel(String label, ThemeData theme) =>
      TweenAnimationBuilder<double>(
        key: ValueKey('${style.name}-$label'),
        tween: Tween(begin: 0.72, end: 1),
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutBack,
        builder: (context, scale, child) => Transform.scale(
          scale: scale,
          alignment: Alignment.centerLeft,
          child: child,
        ),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontFamily: 'monospace',
            fontWeight: FontWeight.w900,
            color: theme.colorScheme.error,
          ),
        ),
      );
}

class _ScratchPainter extends CustomPainter {
  const _ScratchPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      Offset(size.width * 0.72, size.height * 0.08),
      Offset(size.width * 0.26, size.height * 0.92),
      Paint()
        ..color = color
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_ScratchPainter oldDelegate) => oldDelegate.color != color;
}

class _EliminatedStrikePainter extends CustomPainter {
  const _EliminatedStrikePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      Offset(0, size.height * 0.86),
      Offset(size.width, size.height * 0.14),
      Paint()
        ..color = const Color(0xFFE53935)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_EliminatedStrikePainter oldDelegate) => false;
}
