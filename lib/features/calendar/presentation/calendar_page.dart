import 'package:flutter/material.dart';

import '../../../shared/widgets/adaptive_content.dart';
import '../../tournaments/data/app_database.dart';
import '../domain/calendar_event.dart';

class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key, LocalAppDatabase? database})
    : _database = database;

  final LocalAppDatabase? _database;

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  late final LocalAppDatabase _database =
      widget._database ?? LocalAppDatabase();
  late Future<List<CalendarEvent>> _events = _database.loadCalendarEvents();
  bool _saving = false;

  Future<void> _addEvent() async {
    final event = await showDialog<CalendarEvent>(
      context: context,
      builder: (context) => const _CalendarEventDialog(),
    );
    if (event == null || !mounted) return;
    await _save(event);
  }

  Future<void> _editEvent(CalendarEvent event) async {
    final updated = await showDialog<CalendarEvent>(
      context: context,
      builder: (context) => _CalendarEventDialog(event: event),
    );
    if (updated == null || !mounted) return;
    await _save(updated);
  }

  Future<void> _save(CalendarEvent event) async {
    setState(() => _saving = true);
    try {
      await _database.saveCalendarEvent(event);
      if (mounted) setState(() => _events = _database.loadCalendarEvents());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Termin konnte nicht gespeichert werden: $error'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete(CalendarEvent event) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Termin löschen?'),
        content: Text('„${event.title}“ wird dauerhaft gelöscht.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Löschen'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await _database.deleteCalendarEvent(event.id);
      if (mounted) setState(() => _events = _database.loadCalendarEvents());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Termin konnte nicht gelöscht werden: $error'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _dateLabel(DateTime date, CalendarEventRecurrence recurrence) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return recurrence == CalendarEventRecurrence.yearly
        ? '$day.$month. · jedes Jahr'
        : '$day.$month.${date.year}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Kalender')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _saving ? null : _addEvent,
      icon: const Icon(Icons.add),
      label: const Text('Termin hinzufügen'),
    ),
    body: SafeArea(
      child: FutureBuilder<List<CalendarEvent>>(
        future: _events,
        builder: (context, snapshot) => AdaptiveContentList(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
          children: [
            Text(
              'Vereinskalender',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            const Text(
              'Einmalige Termine und jährlich wiederkehrende Veranstaltungen. '
              'Geburtstage aus dem Spielerkatalog und Turniere werden automatisch ergänzt.',
            ),
            if (snapshot.connectionState == ConnectionState.waiting)
              const LinearProgressIndicator(),
            if (snapshot.hasError)
              Text('Kalender konnte nicht geladen werden: ${snapshot.error}'),
            if (snapshot.hasData && snapshot.data!.isEmpty)
              const Card(
                child: ListTile(
                  leading: Icon(Icons.event_note_outlined),
                  title: Text('Noch keine eigenen Termine eingetragen.'),
                ),
              ),
            for (final event in snapshot.data ?? const <CalendarEvent>[])
              Card(
                child: ListTile(
                  leading: const Icon(Icons.event_outlined),
                  title: Text(event.title),
                  subtitle: Text(
                    '${_dateLabel(event.date, event.recurrence)}'
                    '${event.description.isEmpty ? '' : '\n${event.description}'}',
                  ),
                  isThreeLine: event.description.isNotEmpty,
                  onTap: _saving ? null : () => _editEvent(event),
                  trailing: IconButton(
                    tooltip: 'Termin löschen',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    onPressed: _saving ? null : () => _delete(event),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _CalendarEventDialog extends StatefulWidget {
  const _CalendarEventDialog({this.event});

  final CalendarEvent? event;

  @override
  State<_CalendarEventDialog> createState() => _CalendarEventDialogState();
}

class _CalendarEventDialogState extends State<_CalendarEventDialog> {
  late final TextEditingController _title = TextEditingController(
    text: widget.event?.title ?? '',
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.event?.description ?? '',
  );
  late DateTime _date = widget.event?.date ?? DateTime.now();
  late CalendarEventRecurrence _recurrence =
      widget.event?.recurrence ?? CalendarEventRecurrence.none;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  String _dateLabel() {
    final day = _date.day.toString().padLeft(2, '0');
    final month = _date.month.toString().padLeft(2, '0');
    return _recurrence == CalendarEventRecurrence.yearly
        ? '$day.$month. · jährlich'
        : '$day.$month.${_date.year}';
  }

  Future<void> _pickDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (selected != null && mounted) setState(() => _date = selected);
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    Navigator.pop(
      context,
      CalendarEvent(
        id:
            widget.event?.id ??
            'event-${DateTime.now().microsecondsSinceEpoch}',
        title: title,
        date: _date,
        recurrence: _recurrence,
        description: _description.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.event == null ? 'Termin hinzufügen' : 'Termin bearbeiten',
    ),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _title,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Bezeichnung',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _description,
            textCapitalization: TextCapitalization.sentences,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Notiz (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<CalendarEventRecurrence>(
            initialValue: _recurrence,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Wiederholung',
              border: OutlineInputBorder(),
            ),
            items: const [
              DropdownMenuItem(
                value: CalendarEventRecurrence.none,
                child: Text('Einmalig'),
              ),
              DropdownMenuItem(
                value: CalendarEventRecurrence.yearly,
                child: Text('Jedes Jahr am selben Tag'),
              ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _recurrence = value);
            },
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(_dateLabel()),
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Abbrechen'),
      ),
      FilledButton(
        onPressed: _title.text.trim().isEmpty ? null : _save,
        child: const Text('Speichern'),
      ),
    ],
  );
}
