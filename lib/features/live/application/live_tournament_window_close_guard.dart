import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:window_manager/window_manager.dart';

class LiveTournamentWindowCloseGuard extends WindowListener {
  LiveTournamentWindowCloseGuard._();

  static final instance = LiveTournamentWindowCloseGuard._();

  Future<bool> Function()? _closeAction;
  bool _listenerAdded = false;
  bool _closing = false;

  bool get _isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS);

  Future<void> enable(Future<bool> Function() closeAction) async {
    if (!_isDesktop) return;
    _closeAction = closeAction;
    if (!_listenerAdded) {
      windowManager.addListener(this);
      _listenerAdded = true;
    }
    await windowManager.setPreventClose(true);
  }

  Future<void> disable() async {
    if (!_isDesktop) return;
    _closeAction = null;
    await windowManager.setPreventClose(false);
  }

  @override
  void onWindowClose() {
    unawaited(_closeWindow());
  }

  Future<void> _closeWindow() async {
    if (_closing) return;
    final closeAction = _closeAction;
    if (closeAction == null) return;
    _closing = true;
    try {
      if (!await closeAction()) return;
      _closeAction = null;
      await windowManager.setPreventClose(false);
      await windowManager.close();
    } finally {
      _closing = false;
    }
  }
}
