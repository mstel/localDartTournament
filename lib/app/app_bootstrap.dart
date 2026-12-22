import 'dart:io';
import 'performance_diagnostics.dart';
import 'application_error_log.dart';
import '../features/notifications/data/linux_notification_service.dart';
import 'package:flutter/widgets.dart';
import '../features/accounts/data/supabase_account_config.dart';
import '../features/backups/data/backup_service.dart';
import '../features/tournaments/data/tournament_storage.dart';
import '../shared/persistence/app_instance_lock.dart';
import '../features/updates/application/desktop_update_launcher.dart';

class AppBootstrap {
  AppBootstrap._();
  static AppInstanceLock? _instance;

  static Future<void> releaseLock() async {
    final instance = _instance;
    _instance = null;
    if (instance != null) {
      await instance.release();
    }
  }

  static Future<String?> initialize({List<String> args = const []}) async {
    WidgetsFlutterBinding.ensureInitialized();
    ApplicationErrorLog.install();
    PerformanceDiagnostics.start();
    if (_instance != null) return null;
    await DesktopUpdateLauncher.forward(args);
    try {
      await SupabaseAccountBootstrap.initialize();
    } catch (error, stack) {
      ApplicationErrorLog.unawaitedWrite(
        'Account bootstrap failed',
        error,
        stack,
      );
      await DesktopUpdateLauncher.reportActivationFailure(
        args,
        'Die Kontokonfiguration konnte nicht initialisiert werden: $error',
      );
      return 'Die Kontokonfiguration konnte nicht initialisiert werden: $error';
    }
    try {
      final store = await TournamentStorage().storageFile();
      _instance = await AppInstanceLock.acquire(
        File('${store.parent.path}/app.lock'),
      );
    } catch (error, stack) {
      ApplicationErrorLog.unawaitedWrite(
        'Application startup failed',
        error,
        stack,
      );
      await DesktopUpdateLauncher.reportActivationFailure(
        args,
        'Die App konnte den Datenordner nicht sperren: $error',
      );
      return 'Die App ist bereits geöffnet oder der Datenordner ist nicht zugänglich. '
          'Schließe weitere Instanzen und starte die App erneut.';
    }
    BackupService? backupService;
    try {
      backupService = await BackupService.create();
      await backupService.recoverInterruptedRestore();
    } catch (error) {
      ApplicationErrorLog.unawaitedWrite(
        'Backup recovery failed',
        error,
        StackTrace.current,
      );
      final transactionPath = backupService?.restoreTransactionDirectory.path;
      await DesktopUpdateLauncher.reportActivationFailure(
        args,
        'Die App konnte die Datensicherung nicht wiederherstellen: $error',
      );
      return formatRestoreRecoveryFailure(
        error,
        transactionPath: transactionPath,
      );
    }
    if (Platform.isLinux) LinuxNotificationService.startAccountGuard();
    return null;
  }

  static String formatRestoreRecoveryFailure(
    Object error, {
    String? transactionPath,
  }) {
    final details = switch (error) {
      FormatException failure => 'FormatException: ${failure.message}',
      FileSystemException failure => 'FileSystemException: ${failure.message}',
      _ => '${error.runtimeType}: $error',
    };
    return 'Eine unterbrochene Wiederherstellung konnte nicht abgeschlossen werden. '
        'Die App wurde zum Schutz der Daten nicht gestartet. '
        'Bitte den Datenordner und die Sicherungen im Unterordner backups prüfen.\n\n'
        'Ursache: $details'
        '${transactionPath == null ? '' : '\nWiederherstellungsordner: $transactionPath'}';
  }

  /// Gemeinsamer Bootstrap für alle zusätzlichen Anzeigeprozesse. Es wird
  /// bewusst keine App-Instanz-Lock erstellt, damit Haupt- und Monitorfenster
  /// parallel laufen können.
  static Future<void> initializeSecondaryDisplay({
    List<String> args = const [],
  }) async {
    WidgetsFlutterBinding.ensureInitialized();
    ApplicationErrorLog.install();
    PerformanceDiagnostics.start();
    await SupabaseAccountBootstrap.initialize();
  }

  static Future<void> initializeSecondScreen({List<String> args = const []}) =>
      initializeSecondaryDisplay(args: args);
}
