import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Writes diagnostic errors to one dated file in the application support area.
/// Log contents contain error details and stack traces, never tournament data.
class ApplicationErrorLog {
  ApplicationErrorLog._();

  static Future<Directory>? _directory;

  static void install() {
    final previousFlutterHandler = FlutterError.onError;
    FlutterError.onError = (details) {
      if (previousFlutterHandler != null) {
        previousFlutterHandler(details);
      } else {
        FlutterError.presentError(details);
      }
      unawaitedWrite('Flutter error', details.exception, details.stack);
    };
    final previousPlatformHandler = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      unawaitedWrite('Uncaught platform error', error, stack);
      return previousPlatformHandler?.call(error, stack) ?? false;
    };
  }

  static Future<Directory> get directory async => _directory ??= () async {
    final support = await getApplicationSupportDirectory();
    final logs = Directory('${support.path}${Platform.pathSeparator}logs');
    await logs.create(recursive: true);
    return logs;
  }();

  static void unawaitedWrite(String source, Object error, StackTrace? stack) {
    () async {
      try {
        final now = DateTime.now();
        final date =
            '${now.year.toString().padLeft(4, '0')}-'
            '${now.month.toString().padLeft(2, '0')}-'
            '${now.day.toString().padLeft(2, '0')}';
        final file = File(
          '${(await directory).path}${Platform.pathSeparator}$date.log',
        );
        await file.writeAsString(
          '\n[${now.toIso8601String()}] $source\n$error\n${stack ?? ''}\n',
          mode: FileMode.append,
          flush: true,
        );
      } catch (_) {
        // Logging must never prevent the application from reporting an error.
      }
    }();
  }
}
