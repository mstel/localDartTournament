import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../../features/random_draw/presentation/random_draw_wheel_painter.dart';
import '../../../domain/second_screen_dialog_requests.dart';

class SecondScreenGroupDrawDialog extends StatefulWidget {
  const SecondScreenGroupDrawDialog({
    super.key,
    required this.initialRequest,
    required this.currentRequest,
  });

  final SecondScreenGroupDrawRequest initialRequest;
  final SecondScreenGroupDrawRequest? Function() currentRequest;

  static Future<void> show({
    required BuildContext context,
    required SecondScreenGroupDrawRequest request,
    required SecondScreenGroupDrawRequest? Function() currentRequest,
  }) => showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => SecondScreenGroupDrawDialog(
      initialRequest: request,
      currentRequest: currentRequest,
    ),
  );

  @override
  State<SecondScreenGroupDrawDialog> createState() =>
      _SecondScreenGroupDrawDialogState();
}

class _SecondScreenGroupDrawDialogState
    extends State<SecondScreenGroupDrawDialog>
    with SingleTickerProviderStateMixin {
  late SecondScreenGroupDrawRequest _request = widget.initialRequest;
  late final AnimationController _rotationController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );
  Animation<double>? _rotationAnimation;
  Timer? _pollTimer;
  double _rotation = 0;

  @override
  void initState() {
    super.initState();
    _rotation = _request.rotation;
    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 300),
      (_) => _refreshRequest(),
    );
  }

  void _refreshRequest() {
    final request = widget.currentRequest();
    if (!mounted || request == null || request.id != _request.id) return;
    if (!request.visible) {
      Navigator.of(context, rootNavigator: true).pop();
      return;
    }
    if (request.updatedAt == _request.updatedAt) return;
    final previousRotation = _rotation;
    final animation =
        Tween<double>(begin: previousRotation, end: request.rotation).animate(
          CurvedAnimation(
            parent: _rotationController,
            curve: Curves.easeOutCubic,
          ),
        );
    setState(() {
      _request = request;
      _rotationAnimation = animation;
      _rotation = request.rotation;
    });
    unawaited(_rotationController.forward(from: 0));
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _rotationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog.fullscreen(
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Text(
                'Gruppenauslosung',
                style: theme.textTheme.headlineMedium,
                textAlign: TextAlign.center,
              ),
              if (_request.selectedPlayer case final selected?) ...[
                const SizedBox(height: 8),
                Text(
                  'Zuletzt gezogen: $selected',
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 20),
              Expanded(
                child: Center(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final size = min(
                        min(constraints.maxWidth, constraints.maxHeight),
                        780.0,
                      );
                      return AnimatedBuilder(
                        animation: _rotationController,
                        builder: (context, _) => SizedBox.square(
                          dimension: size,
                          child: CustomPaint(
                            key: const ValueKey(
                              'second-screen-group-draw-wheel',
                            ),
                            painter: RandomDrawWheelPainter(
                              names: _request.remainingNames,
                              selectedPlayer: null,
                              rotation: _rotationAnimation?.value ?? _rotation,
                              colors: theme.colorScheme,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '${_request.playerNames.length - _request.remainingNames.length} '
                'von ${_request.playerNames.length} gezogen',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Schließen'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
