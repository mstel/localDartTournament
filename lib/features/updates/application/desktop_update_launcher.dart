import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../../shared/persistence/app_data_directory.dart';

/// Installs beside the original application. Old shortcuts forward only after
/// the new application completed bootstrap and acknowledged the new version.
class DesktopUpdateLauncher {
  static const windowsHelperStartTimeout = Duration(seconds: 120);

  static Future<Directory> root() async => Directory(
    p.join((await getApplicationSupportDirectory()).path, 'desktop_updates'),
  );
  static Future<String?> readFailureDiagnostic({Directory? base}) async {
    final updateRoot = base ?? await root();
    final file = File(p.join(updateRoot.path, 'update-failure.txt'));
    if (!await file.exists()) return null;
    final diagnostic = (await file.readAsString()).trim();
    return diagnostic.isEmpty ? null : diagnostic;
  }

  static String executableName() => Platform.isWindows
      ? 'dart_tournament_manager.exe'
      : 'dart_tournament_manager';
  static bool validId(String id) =>
      RegExp(r'^build-[0-9]+-[0-9]+$').hasMatch(id);

  static String windowsPowerShellExecutable() => p.join(
    Platform.environment['SystemRoot'] ?? r'C:\Windows',
    'System32',
    'WindowsPowerShell',
    'v1.0',
    'powershell.exe',
  );

  static List<String> windowsPowerShellArguments(String scriptPath) => [
    '-NoProfile',
    '-NonInteractive',
    '-WindowStyle',
    'Hidden',
    '-ExecutionPolicy',
    'Bypass',
    '-File',
    scriptPath,
  ];

  static Future<Process> startWindowsHelper(
    String scriptPath, {
    String? workingDirectory,
    ProcessStartMode mode = ProcessStartMode.normal,
  }) => Process.start(
    windowsPowerShellExecutable(),
    windowsPowerShellArguments(scriptPath),
    workingDirectory: workingDirectory,
    mode: mode,
  );

  static Future<String?> target(Directory base, String id) async {
    if (!validId(id)) return null;
    final exe = File(p.join(base.path, id, 'bundle', executableName()));
    if (!await exe.exists()) return null;
    final resolved = await exe.resolveSymbolicLinks();
    if (!p.isWithin(await base.resolveSymbolicLinks(), resolved)) return null;
    return resolved;
  }

  static Future<void> forward(List<String> args) async {
    if (!(Platform.isWindows || Platform.isLinux) ||
        args.contains('--desktop-update-original') ||
        args.any((arg) => arg.startsWith('--desktop-update-activate='))) {
      return;
    }
    try {
      final base = await root();
      final pointer = File(p.join(base.path, 'active.json'));
      if (!await pointer.exists()) return;
      final saved = jsonDecode(await pointer.readAsString()) as Map;
      if (saved['schemaVersion'] != 1 ||
          saved['id'] is! String ||
          saved['build'] is! int) {
        return;
      }
      final installed = int.tryParse(
        (await PackageInfo.fromPlatform()).buildNumber,
      );
      if (installed == null || saved['build'] <= installed) return;
      final exe = await target(base, saved['id'] as String);
      if (exe == null || p.equals(exe, Platform.resolvedExecutable)) return;
      if (Platform.isLinux) {
        await restart(saved['id'] as String, forwardedArgs: args);
        exit(0);
      }
      await Process.start(
        exe,
        args,
        workingDirectory: p.dirname(exe),
        mode: ProcessStartMode.detached,
      );
      exit(0);
    } catch (_) {
      // The original remains usable when an update directory is removed.
    }
  }

  /// Tells the waiting helper that this startup cannot activate the update,
  /// so it can fall back to the original app instead of waiting for its whole
  /// activation timeout.
  static Future<void> reportActivationFailure(
    List<String> args,
    String message, {
    Directory? base,
  }) async {
    final markers = args
        .where((arg) => arg.startsWith('--desktop-update-activate='))
        .toList();
    if (markers.length != 1 || !(Platform.isWindows || Platform.isLinux)) {
      return;
    }
    try {
      final updateRoot = base ?? await root();
      await updateRoot.create(recursive: true);
      await File(
        p.join(updateRoot.path, 'activation-failed.txt'),
      ).writeAsString('$message\n', flush: true);
    } catch (_) {
      // The original startup error stays authoritative.
    }
  }

  static Future<void> acknowledge(List<String> args) async {
    final markers = args
        .where((arg) => arg.startsWith('--desktop-update-activate='))
        .toList();
    if (markers.length != 1 || !(Platform.isWindows || Platform.isLinux)) {
      return;
    }
    final id = markers.single.split('=').last;
    final base = await root();
    final exe = await target(base, id);
    if (exe == null ||
        !p.equals(
          exe,
          await File(Platform.resolvedExecutable).resolveSymbolicLinks(),
        )) {
      return;
    }
    final data =
        jsonDecode(
              await File(
                p.join(p.dirname(exe), 'data', 'update-manifest.json'),
              ).readAsString(),
            )
            as Map;
    final package = await PackageInfo.fromPlatform();
    if (data['schemaVersion'] != 1 ||
        data['build'] != int.tryParse(package.buildNumber) ||
        data['version'] != package.version) {
      throw const FormatException(
        'Installierte Update-Version stimmt nicht mit dem Paket überein.',
      );
    }
    final active = File(p.join(base.path, 'active.json'));
    if (await active.exists()) {
      final previous = jsonDecode(await active.readAsString()) as Map;
      if (previous['schemaVersion'] == 1 &&
          previous['build'] is int &&
          previous['build'] > data['build']) {
        return;
      }
    }
    final temporary = File(p.join(base.path, 'active.json.new'));
    await temporary.writeAsString(
      jsonEncode({'schemaVersion': 1, 'id': id, 'build': data['build']}),
      flush: true,
    );
    await temporary.rename(p.join(base.path, 'active.json'));
  }

  static String windowsScript(
    String exe,
    String id,
    int parentPid, {
    required String activeFile,
    required String startedFile,
    required String logFile,
    required String failureFile,
    required String originalExe,
    String? storageLockFile,
    String? activationFailedFile,
    int gracefulExitWaitMilliseconds = 15000,
    int closeRequestWaitMilliseconds = 5000,
  }) {
    String quote(String value) => "'${value.replaceAll("'", "''")}'";
    final activationFailureCheck = activationFailedFile == null
        ? ''
        : '''
    if (Test-Path -LiteralPath ${quote(activationFailedFile)}) {
      Write-UpdateLog 'Die neue App meldete einen Startfehler.'
      break
    }''';
    final clearActivationFailure = activationFailedFile == null
        ? ''
        : '''
          try { Remove-Item -LiteralPath ${quote(activationFailedFile)} -Force -ErrorAction SilentlyContinue } catch {}''';
    final appLockPath = storageLockFile ?? '$originalExe.app.lock';
    return '''\$ErrorActionPreference = 'Stop'
\$logFile = ${quote(logFile)}
\$failureFile = ${quote(failureFile)}
function Write-UpdateLog([string]\$message) {
  try { Add-Content -LiteralPath \$logFile -Value "\$(Get-Date -Format o) \$message" -Encoding UTF8 } catch {}
}
function Write-UpdateFailure([string]\$message) {
  Write-UpdateLog \$message
  try { Add-Content -LiteralPath \$failureFile -Value "\$(Get-Date -Format o) \$message`nLog: \$logFile" -Encoding UTF8 } catch {}
}
function Get-OriginalAppProcesses {
  \$expectedPath = [System.IO.Path]::GetFullPath(${quote(originalExe)})
  \$processName = [System.IO.Path]::GetFileNameWithoutExtension(\$expectedPath)
  @(
    foreach (\$process in Get-Process -Name \$processName -ErrorAction SilentlyContinue) {
      if (\$process.Id -eq \$PID) { continue }
      try {
        \$process.Refresh()
        if (\$process.HasExited) { continue }
      } catch {
        try {
          if (\$process.HasExited) { continue }
        } catch {}
        throw "Der Status einer laufenden App-Instanz konnte nicht geprüft werden (PID: \$(\$process.Id)): \$(\$_.Exception.Message)"
      }
      try {
        \$processPath = [System.IO.Path]::GetFullPath(\$process.Path)
      } catch {
        # A process can exit between Get-Process and reading its path. That is
        # not an update failure; only a still-running instance without a
        # readable path blocks the handoff.
        try {
          if (\$process.HasExited) { continue }
        } catch {}
        throw "Der Pfad einer laufenden App-Instanz konnte nicht geprüft werden (PID: \$(\$process.Id)): \$(\$_.Exception.Message)"
      }
      # All installations share the same application data lock. Any process
      # with this exact executable name can therefore block this handoff.
      \$process
    }
  )
}
function Test-AppStorageAvailable {
  \$handle = \$null
  try {
    \$handle = [System.IO.File]::Open(
      ${quote(appLockPath)},
      [System.IO.FileMode]::OpenOrCreate,
      [System.IO.FileAccess]::ReadWrite,
      [System.IO.FileShare]::ReadWrite
    )
    \$handle.Lock(0, 1)
    \$handle.Unlock(0, 1)
    \$script:lastStorageError = \$null
    return \$true
  } catch [System.IO.IOException] {
    \$script:lastStorageError = "\$(\$_.Exception.GetType().FullName): \$(\$_.Exception.Message) (HRESULT: \$(\$_.Exception.HResult))"
    return \$false
  } finally {
    if (\$null -ne \$handle) { \$handle.Dispose() }
  }
}
try {
  Set-Content -LiteralPath ${quote(startedFile)} -Value ([DateTime]::UtcNow.ToString('o')) -Encoding UTF8
  Write-UpdateLog 'Update-Hilfsprogramm wurde gestartet.'
  \$parentProcess = Get-Process -Id $parentPid -ErrorAction SilentlyContinue
  if (\$null -ne \$parentProcess) {
    \$parentPath = [System.IO.Path]::GetFullPath(\$parentProcess.Path)
    \$expectedPath = [System.IO.Path]::GetFullPath(${quote(originalExe)})
    if (-not [string]::Equals(\$parentPath, \$expectedPath, [StringComparison]::OrdinalIgnoreCase)) {
      throw 'Die ursprüngliche App wurde nicht beendet; die Prozess-ID gehört nicht mehr zur App.'
    }
  }
  \$deadline = [DateTime]::UtcNow.AddMilliseconds($gracefulExitWaitMilliseconds)
  while ([DateTime]::UtcNow -lt \$deadline) {
    if (@(Get-OriginalAppProcesses).Count -eq 0) { break }
    Start-Sleep -Milliseconds 250
  }
  \$remainingProcesses = @(Get-OriginalAppProcesses)
  if (\$remainingProcesses.Count -gt 0) {
    Write-UpdateLog 'Fordere alle noch laufenden Instanzen der ursprünglichen App zum Schließen auf.'
    foreach (\$process in \$remainingProcesses) {
      [void]\$process.CloseMainWindow()
    }
    \$closeDeadline = [DateTime]::UtcNow.AddMilliseconds($closeRequestWaitMilliseconds)
    while ([DateTime]::UtcNow -lt \$closeDeadline) {
      if (@(Get-OriginalAppProcesses).Count -eq 0) { break }
      Start-Sleep -Milliseconds 250
    }
  }
  \$remainingProcesses = @(Get-OriginalAppProcesses)
  if (\$remainingProcesses.Count -gt 0) {
    Write-UpdateLog 'Beende nicht reagierende App-Instanzen nach dem Update-Backup.'
    # Terminate other instances first. The current app is the helper's parent;
    # ending it last keeps the handoff script alive until all older processes
    # and shared-storage locks have been released.
    \$orderedProcesses = @(
      \$remainingProcesses | Sort-Object { if (\$_.Id -eq $parentPid) { 1 } else { 0 } }
    )
    foreach (\$process in \$orderedProcesses) {
      Write-UpdateLog "Beende App-Instanz PID \$(\$process.Id), Pfad: \$(\$process.Path)"
      try {
        \$process.Refresh()
        if (-not \$process.HasExited) {
          Write-UpdateLog "Beende ausschließlich PID \$(\$process.Id) über Process.Kill()."
          \$process.Kill()
          if (-not \$process.WaitForExit(10000)) {
            throw 'Der Prozess ist nach Process.Kill() noch aktiv.'
          }
          Write-UpdateLog "App-Instanz PID \$(\$process.Id) wurde beendet."
        } else {
          Write-UpdateLog "App-Instanz PID \$(\$process.Id) war bereits beendet."
        }
      } catch {
        Write-UpdateLog "Beenden von PID \$(\$process.Id) fehlgeschlagen: \$(\$_.Exception.GetType().FullName): \$(\$_.Exception.Message) (HRESULT: \$(\$_.Exception.HResult))"
      }
    }
    \$exitDeadline = [DateTime]::UtcNow.AddSeconds(10)
    while ([DateTime]::UtcNow -lt \$exitDeadline) {
      if (@(Get-OriginalAppProcesses).Count -eq 0) { break }
      Start-Sleep -Milliseconds 250
    }
    if (@(Get-OriginalAppProcesses).Count -gt 0) {
      \$unclosed = @(Get-OriginalAppProcesses)
      \$details = (\$unclosed | ForEach-Object { "PID \$(\$_.Id): \$(\$_.Path)" }) -join '; '
      throw "Laufende Instanzen der ursprünglichen App konnten nicht beendet werden; Update nicht gestartet. Verbleibend: \$details"
    }
  }
  \$storageDeadline = [DateTime]::UtcNow.AddSeconds(30)
  while ([DateTime]::UtcNow -lt \$storageDeadline) {
    if (@(Get-OriginalAppProcesses).Count -eq 0 -and (Test-AppStorageAvailable)) { break }
    Start-Sleep -Milliseconds 250
  }
  if (@(Get-OriginalAppProcesses).Count -gt 0 -or -not (Test-AppStorageAvailable)) {
    if (\$script:lastStorageError) {
      Write-UpdateLog "Speichersperre weiterhin aktiv: \$(\$script:lastStorageError)"
    }
    throw 'Der gemeinsame Datenordner ist noch durch eine andere App-Instanz gesperrt. Das Update wurde nicht gestartet.'
  }
  Write-UpdateLog 'Ursprüngliche App wurde beendet; starte die neue Version.'
  \$updatedProcess = Start-Process -FilePath ${quote(exe)} -WorkingDirectory ${quote(p.dirname(exe))} -ArgumentList '--desktop-update-activate=$id' -WindowStyle Normal -PassThru
  Write-UpdateLog "Neue App gestartet (PID: \$(\$updatedProcess.Id)); warte auf Aktivierung."
  \$deadline = [DateTime]::UtcNow.AddSeconds(120)
  \$exitDeadline = \$null
  while ([DateTime]::UtcNow -lt \$deadline) {
    $activationFailureCheck
    if (Test-Path -LiteralPath ${quote(activeFile)}) {
      try {
        \$active = Get-Content -LiteralPath ${quote(activeFile)} -Raw | ConvertFrom-Json
        if (\$active.schemaVersion -eq 1 -and \$active.id -eq ${quote(id)}) {
          try { Remove-Item -LiteralPath \$failureFile -Force -ErrorAction SilentlyContinue } catch {}$clearActivationFailure
          Write-UpdateLog 'Update wurde erfolgreich aktiviert.'
          exit 0
        }
      } catch {}
    }
    if (\$updatedProcess.HasExited) {
      if (\$null -eq \$exitDeadline) {
        \$exitDeadline = [DateTime]::UtcNow.AddSeconds(15)
      }
      if ([DateTime]::UtcNow -ge \$exitDeadline) { break }
    }
    Start-Sleep -Milliseconds 250
  }
  if (-not \$updatedProcess.HasExited) {
    Write-UpdateLog 'Aktivierungsfrist abgelaufen; beende die nicht bestätigte neue App.'
    Stop-Process -Id \$updatedProcess.Id -Force
    \$updatedProcess.WaitForExit(10000) | Out-Null
  }
  Write-UpdateFailure 'Update wurde nicht aktiviert; starte die ursprüngliche App.'
} catch {
  Write-UpdateFailure "Update-Aktivierung fehlgeschlagen: \$(\$_.Exception.Message)"
}
try {
  if (Test-AppStorageAvailable) {
    Start-Process -FilePath ${quote(originalExe)} -WorkingDirectory ${quote(p.dirname(originalExe))} -ArgumentList '--desktop-update-original' -WindowStyle Normal | Out-Null
    Write-UpdateLog 'Ursprüngliche App wurde als Fallback gestartet.'
  } else {
    Write-UpdateLog 'Fallback wurde ausgelassen, weil der gemeinsame Datenordner weiter gesperrt ist.'
  }
} catch {
  Write-UpdateFailure "Fallback-Start fehlgeschlagen: \$(\$_.Exception.Message)"
}
''';
  }

  static String linuxScript(
    String exe,
    String id,
    int parentPid, {
    List<String> forwardedArgs = const [],
  }) {
    String quote(String value) => "'${value.replaceAll("'", "'\\''")}'";
    return '''#!/bin/sh
set -eu
attempt=0
while kill -0 $parentPid 2>/dev/null; do
  attempt=\$((attempt + 1))
  [ "\$attempt" -le 120 ] || exit 1
  sleep 1
done
cd ${quote(p.dirname(exe))}
exec ${quote(exe)} ${forwardedArgs.map(quote).join(' ')} '--desktop-update-activate=$id'
''';
  }

  static Future<void> restart(
    String id, {
    List<String> forwardedArgs = const [],
  }) async {
    final base = await root();
    final exe = await target(base, id);
    if (exe == null) throw const FileSystemException('Update-Dateien fehlen.');
    final failureFile = File(p.join(base.path, 'update-failure.txt'));
    final activationFailedFile = File(
      p.join(base.path, 'activation-failed.txt'),
    );
    if (await activationFailedFile.exists()) {
      await activationFailedFile.delete();
    }
    final logFile = File(p.join(base.path, id, 'restart.log'));
    final startedFile = File(p.join(base.path, id, 'restart.started'));
    if (await startedFile.exists()) await startedFile.delete();
    await logFile.writeAsString(
      '${DateTime.now().toUtc().toIso8601String()} Update-Hilfsprogramm wird gestartet.\n',
      mode: FileMode.append,
      flush: true,
    );
    final script = File(
      p.join(base.path, id, Platform.isWindows ? 'restart.ps1' : 'restart.sh'),
    );
    final activeFile = p.join(base.path, 'active.json');
    final originalExe = Platform.resolvedExecutable;
    final storageDirectory = await appDataDirectory();
    final storageLockFile = p.join(storageDirectory.path, 'app.lock');
    final scriptContents = Platform.isWindows
        ? windowsScript(
            exe,
            id,
            pid,
            activeFile: activeFile,
            startedFile: startedFile.path,
            logFile: logFile.path,
            failureFile: failureFile.path,
            originalExe: originalExe,
            storageLockFile: storageLockFile,
            activationFailedFile: activationFailedFile.path,
          )
        : linuxScript(exe, id, pid, forwardedArgs: forwardedArgs);
    final scriptBytes = utf8.encode(scriptContents);
    await script.writeAsBytes(
      Platform.isWindows ? [0xEF, 0xBB, 0xBF, ...scriptBytes] : scriptBytes,
      flush: true,
    );
    if (Platform.isWindows) {
      await failureFile.writeAsString(
        'Desktop-Update gestartet; die Aktivierung ist noch nicht bestätigt.\nLog: ${logFile.path}\n',
        flush: true,
      );
      try {
        await startWindowsHelper(
          script.path,
          workingDirectory: p.dirname(originalExe),
          mode: ProcessStartMode.detached,
        );
      } catch (error) {
        const message = 'Update-Hilfsprogramm konnte nicht gestartet werden.';
        await logFile.writeAsString(
          '${DateTime.now().toUtc().toIso8601String()} $message $error\n',
          mode: FileMode.append,
          flush: true,
        );
        await failureFile.writeAsString(
          '$message\n$error\nLog: ${logFile.path}',
          flush: true,
        );
        throw FileSystemException('$message $error Log: ${logFile.path}');
      }

      final deadline = DateTime.now().add(windowsHelperStartTimeout);
      while (DateTime.now().isBefore(deadline)) {
        if (await startedFile.exists()) return;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      const message =
          'Update-Hilfsprogramm hat den Start innerhalb von 120 Sekunden nicht bestätigt.';
      final diagnostic = [
        message,
        if (await logFile.exists()) (await logFile.readAsString()).trim(),
        'Log: ${logFile.path}',
      ].where((line) => line.isNotEmpty).join('\n');
      await failureFile.writeAsString(diagnostic, flush: true);
      await logFile.writeAsString(
        '${DateTime.now().toUtc().toIso8601String()} $diagnostic\n',
        mode: FileMode.append,
        flush: true,
      );
      throw FileSystemException('$message Log: ${logFile.path}', script.path);
    } else {
      await Process.start('/bin/sh', [
        script.path,
      ], mode: ProcessStartMode.detached);
    }
  }
}
