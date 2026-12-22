import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/widgets/sport_menu.dart';
import '../../../app/application_error_log.dart';
import '../data/defaults_transfer_service.dart';

class DefaultsTransferPanel extends StatefulWidget {
  const DefaultsTransferPanel({super.key, this.service, this.onResetLocalData});

  final DefaultsTransferService? service;
  final VoidCallback? onResetLocalData;

  @override
  State<DefaultsTransferPanel> createState() => _DefaultsTransferPanelState();
}

class _DefaultsTransferPanelState extends State<DefaultsTransferPanel> {
  static const _fileType = XTypeGroup(
    label: 'Standardwerte',
    extensions: ['json'],
    uniformTypeIdentifiers: ['public.json'],
  );
  late final DefaultsTransferService _service =
      widget.service ?? DefaultsTransferService();
  bool _busy = false;
  String? _message;
  bool _failed = false;

  Future<void> _export() async {
    await _run(() async {
      final bytes = await _service.exportBytes();
      if (Platform.isAndroid) {
        final saved =
            await const MethodChannel(
              'dartturnier/backups',
            ).invokeMethod<bool>('export', {
              'bytes': Uint8List.fromList(bytes),
              'fileName': 'Turnier-Standardwerte.json',
              'mimeType': 'application/json',
            }) ??
            false;
        if (saved && mounted) {
          setState(() => _message = 'Einstellungen wurden exportiert.');
        }
        return;
      }
      final location = await getSaveLocation(
        suggestedName: 'Turnier-Standardwerte.json',
        acceptedTypeGroups: [_fileType],
        confirmButtonText: 'Einstellungen exportieren',
      );
      if (location == null) return;
      await File(location.path).writeAsBytes(bytes, flush: true);
      if (mounted) {
        setState(() => _message = 'Einstellungen wurden exportiert.');
      }
    });
  }

  Future<void> _import() async {
    await _run(() async {
      final selected = await openFile(
        acceptedTypeGroups: [_fileType],
        confirmButtonText: 'Einstellungsdatei auswählen',
      );
      if (selected == null) return;
      if (await selected.length() > DefaultsTransferService.maximumBytes) {
        throw const FormatException('Die Einstellungsdatei ist zu groß.');
      }
      final bytes = await selected.readAsBytes();
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Standardwerte wiederherstellen?'),
          content: const Text(
            'Die Standardwerte aus der Datei ersetzen die entsprechenden '
            'Werte auf diesem Gerät. Gespeicherte Zweitmonitor-Layouts und '
            'deren Phasen-Standardansichten werden ebenfalls übernommen. '
            'Turnierergebnisse werden nicht verändert.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Wiederherstellen'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      await _service.importBytes(bytes);
      if (mounted) {
        setState(() => _message = 'Standardwerte wurden wiederhergestellt.');
      }
    });
  }

  Future<void> _exportLogs() async {
    await _run(() async {
      final directory = await ApplicationErrorLog.directory;
      final files = await directory
          .list()
          .where(
            (entity) =>
                entity is File && entity.path.toLowerCase().endsWith('.log'),
          )
          .cast<File>()
          .toList();
      files.sort((a, b) => a.path.compareTo(b.path));
      if (files.isEmpty) {
        if (mounted) {
          setState(() => _message = 'Es sind noch keine Fehlerlogs vorhanden.');
        }
        return;
      }
      if (!mounted) return;
      final selected = <File>{...files};
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, updateDialog) => AlertDialog(
            title: const Text('Fehlerlogs auswählen'),
            content: SizedBox(
              width: 420,
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final file in files)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: selected.contains(file),
                      title: Text(file.uri.pathSegments.last),
                      onChanged: (value) => updateDialog(() {
                        if (value == true) {
                          selected.add(file);
                        } else {
                          selected.remove(file);
                        }
                      }),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Abbrechen'),
              ),
              FilledButton(
                onPressed: selected.isEmpty
                    ? null
                    : () => Navigator.pop(context, true),
                child: const Text('Exportieren'),
              ),
            ],
          ),
        ),
      );
      if (confirmed != true) return;
      final content = StringBuffer('Dart Turnierverwaltung – Fehlerlogs\n');
      for (final file
          in selected.toList()..sort((a, b) => a.path.compareTo(b.path))) {
        content.writeln('\n===== ${file.uri.pathSegments.last} =====\n');
        content.write(await file.readAsString());
      }
      final location = await getSaveLocation(
        suggestedName: 'Turnier-Fehlerlogs.txt',
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Text', extensions: ['txt']),
        ],
        confirmButtonText: 'Fehlerlogs exportieren',
      );
      if (location == null) return;
      await File(location.path).writeAsString(content.toString(), flush: true);
      if (mounted) {
        setState(() => _message = 'Ausgewählte Fehlerlogs wurden exportiert.');
      }
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _message = null;
      _failed = false;
    });
    try {
      await action();
    } catch (error) {
      ApplicationErrorLog.unawaitedWrite(
        'Settings transfer failed',
        error,
        StackTrace.current,
      );
      if (mounted) {
        setState(() {
          _failed = true;
          _message = error is FormatException
              ? error.message
              : 'Einstellungen konnten nicht verarbeitet werden: $error';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SportMenuGroup(
        title: 'Standardwerte übertragen',
        actions: [
          SportMenuAction(
            label: 'Einstellungen exportieren',
            description:
                'Standardwerte, Design und Logo, Ranglisten-Sortierung, Hinweisregeln, Kratzer-Einstellungen und Zweitmonitor-Layouts als JSON speichern.',
            icon: Icons.download_outlined,
            onTap: _busy ? null : _export,
          ),
          SportMenuAction(
            label: 'Einstellungen wiederherstellen',
            description:
                'Standardwerte, Design, Ranglisten-Sortierung, Hinweisregeln und gespeicherte Zweitmonitor-Layouts aus einer JSON-Datei übernehmen.',
            icon: Icons.upload_file_outlined,
            onTap: _busy ? null : _import,
          ),
        ],
      ),
      const SizedBox(height: 12),
      SportMenuGroup(
        title: 'Diagnose & Zurücksetzen',
        actions: [
          SportMenuAction(
            label: 'Fehlerlogs exportieren',
            description:
                'Ausgewählte, nach Datum abgelegte Fehlerprotokolle als Textdatei speichern.',
            icon: Icons.receipt_long_outlined,
            onTap: _busy ? null : _exportLogs,
          ),
          if (widget.onResetLocalData != null)
            SportMenuAction(
              label: 'Lokale App-Daten zurücksetzen',
              description:
                  'Sichert lokale Dateien bytegetreu; Cloud und andere Geräte bleiben unberührt.',
              icon: Icons.restart_alt,
              onTap: _busy ? null : widget.onResetLocalData,
            ),
        ],
      ),
      if (_busy)
        const Padding(
          padding: EdgeInsets.only(top: 12),
          child: LinearProgressIndicator(),
        ),
      if (_message != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: SelectableText(
            _message!,
            style: TextStyle(
              color: _failed ? Theme.of(context).colorScheme.error : null,
            ),
          ),
        ),
    ],
  );
}
