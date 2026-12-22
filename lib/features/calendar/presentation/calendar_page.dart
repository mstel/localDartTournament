import 'package:flutter/material.dart';

import '../../../shared/widgets/adaptive_content.dart';
import '../../tournaments/data/app_database.dart';
import '../../tournaments/data/tournament_storage.dart';
import '../domain/calendar_event.dart';

class CalendarPage extends StatefulWidget {
  const CalendarPage({
    super.key,
    LocalAppDatabase? database,
    TournamentStorage? tournamentStorage,
    DateTime? initialSelectedDate,
    this.onOpenTournament,
  }) : _database = database,
       _tournamentStorage = tournamentStorage,
       _initialSelectedDate = initialSelectedDate;

  final LocalAppDatabase? _database;
  final TournamentStorage? _tournamentStorage;
  final DateTime? _initialSelectedDate;
  final Future<void> Function(String tournamentId)? onOpenTournament;

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  late final LocalAppDatabase _database =
      widget._database ?? LocalAppDatabase();
  late final TournamentStorage _tournamentStorage =
      widget._tournamentStorage ?? TournamentStorage();
  late Future<List<CalendarEvent>> _events = _loadEvents();
  late DateTime _selectedDate = DateUtils.dateOnly(
    widget._initialSelectedDate ?? DateTime.now(),
  );
  bool _saving = false;

  Future<List<CalendarEvent>> _loadEvents() async {
    final events = await _database.loadCalendarEvents();
    final tournaments = await _tournamentStorage.loadTournaments();
    final savedBirthdays = {
      for (final event in events)
        if (event.id.startsWith('birthday:')) event.id: event,
    };
    final profiles = await _database.loadPlayerProfiles();
    final birthdays = <CalendarEvent>[];
    for (final profile in profiles) {
      final date = _birthMonthDay(profile.birthdate);
      if (date == null) continue;
      final birthday = DateTime(2000, date.$1, date.$2);
      final saved = savedBirthdays['birthday:${profile.id}'];
      birthdays.add(
        CalendarEvent(
          id: 'birthday:${profile.id}',
          title: 'Geburtstag: ${profile.displayName}',
          date: birthday,
          recurrence: CalendarEventRecurrence.yearly,
          type: CalendarEventType.birthday,
          description: saved?.description ?? '',
          showHomeReminder: saved?.showHomeReminder ?? true,
          reminderStart:
              saved?.reminderStart ?? DateTime(2000, date.$1, date.$2 - 14),
          reminderEnd:
              saved?.reminderEnd ?? DateTime(2000, date.$1, date.$2 + 14),
          playerId: profile.id,
        ),
      );
    }
    return [
      ...events.where((event) => !event.id.startsWith('birthday:')),
      ...birthdays,
      for (final tournament in tournaments)
        if (tournament.startedAt != null || tournament.finishedAt != null)
          CalendarEvent(
            id: 'tournament:${tournament.id}',
            title: tournament.name,
            date: DateUtils.dateOnly(tournament.effectiveDate),
            description: tournament.tournamentNotes,
            isReadOnly: true,
          ),
    ];
  }

  (int, int)? _birthMonthDay(String value) {
    final text = value.trim();
    final dotDate = RegExp(
      r'^(\d{1,2})\.(\d{1,2})(?:\.(\d{4})?)?$',
    ).firstMatch(text);
    final isoDate = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(text);
    final monthDay = RegExp(r'^(\d{1,2})-(\d{1,2})$').firstMatch(text);
    final day = int.tryParse(dotDate?.group(1) ?? isoDate?.group(3) ?? '');
    final month = int.tryParse(dotDate?.group(2) ?? isoDate?.group(2) ?? '');
    final apiMonth = int.tryParse(monthDay?.group(1) ?? '');
    final apiDay = int.tryParse(monthDay?.group(2) ?? '');
    final resolvedMonth = month ?? apiMonth;
    final resolvedDay = day ?? apiDay;
    if (resolvedMonth == null || resolvedDay == null) return null;
    final validated = DateTime(2000, resolvedMonth, resolvedDay);
    if (validated.month != resolvedMonth || validated.day != resolvedDay) {
      return null;
    }
    return (resolvedMonth, resolvedDay);
  }

  List<({CalendarEvent event, DateTime date})> _eventsInMonth(
    List<CalendarEvent> events,
  ) {
    final matches = <({CalendarEvent event, DateTime date})>[];
    final tournamentDates = {
      for (final event in events)
        if (event.isReadOnly) DateUtils.dateOnly(event.date),
    };
    for (final event in events) {
      for (final date in event.occurrencesInYear(_selectedDate.year)) {
        if (date.month == _selectedDate.month &&
            !(event.recurrence != CalendarEventRecurrence.none &&
                tournamentDates.contains(DateUtils.dateOnly(date)))) {
          matches.add((event: event, date: date));
        }
      }
    }
    final uniqueRecurring = <String>{};
    final collapsed = matches.where((item) {
      if (item.event.recurrence == CalendarEventRecurrence.none) return true;
      return uniqueRecurring.add(item.event.id);
    }).toList();
    collapsed.sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      return byDate != 0 ? byDate : a.event.title.compareTo(b.event.title);
    });
    return collapsed;
  }

  Future<void> _addEvent() async {
    final result = await showDialog<_CalendarEventDialogResult>(
      context: context,
      builder: (context) => _CalendarEventDialog(initialDate: _selectedDate),
    );
    if (result?.event == null || !mounted) return;
    await _save(result!.event!);
  }

  Future<void> _editEvent(CalendarEvent event, DateTime occurrenceDate) async {
    if (event.isReadOnly) return;
    final result = await showDialog<_CalendarEventDialogResult>(
      context: context,
      builder: (context) =>
          _CalendarEventDialog(event: event, occurrenceDate: occurrenceDate),
    );
    if (result == null || !mounted) return;
    if (result.deleteRequested) {
      if (event.recurrence != CalendarEventRecurrence.none) {
        await _deleteOccurrence(event, occurrenceDate);
      } else {
        await _delete(event);
      }
      return;
    }
    if (result.event != null) await _save(result.event!);
  }

  Future<void> _openCalendarEvent(
    CalendarEvent event,
    DateTime occurrenceDate,
  ) async {
    if (event.id.startsWith('tournament:')) {
      final tournamentId = event.id.substring('tournament:'.length);
      if (tournamentId.isNotEmpty) {
        await widget.onOpenTournament?.call(tournamentId);
      }
      return;
    }
    await _editEvent(event, occurrenceDate);
  }

  Future<void> _save(CalendarEvent event) async {
    setState(() => _saving = true);
    try {
      await _database.saveCalendarEvent(event);
      if (mounted) setState(() => _events = _loadEvents());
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
    if (event.playerId != null || event.isReadOnly) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          event.recurrence == CalendarEventRecurrence.none
              ? 'Termin löschen?'
              : 'Terminreihe löschen?',
        ),
        content: Text(
          event.recurrence == CalendarEventRecurrence.none
              ? '„${event.title}“ wird dauerhaft gelöscht.'
              : '„${event.title}“ und alle zugehörigen Wiederholungstermine werden dauerhaft gelöscht.',
        ),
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
      if (mounted) setState(() => _events = _loadEvents());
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

  Future<void> _deleteOccurrence(
    CalendarEvent event,
    DateTime occurrenceDate,
  ) async {
    final date = DateUtils.dateOnly(occurrenceDate);
    if (event.excludedDates.any(
      (excluded) => DateUtils.isSameDay(excluded, date),
    )) {
      return;
    }
    await _save(
      CalendarEvent(
        id: event.id,
        title: event.title,
        date: event.date,
        recurrence: event.recurrence,
        description: event.description,
        type: event.type,
        showHomeReminder: event.showHomeReminder,
        reminderStart: event.reminderStart,
        reminderEnd: event.reminderEnd,
        excludedDates: [...event.excludedDates, date],
      ),
    );
  }

  String _dateLabel(DateTime date, CalendarEventRecurrence recurrence) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return switch (recurrence) {
      CalendarEventRecurrence.none => '$day.$month.${date.year}',
      CalendarEventRecurrence.weekly => 'Jeden ${_weekdayName(date.weekday)}',
      CalendarEventRecurrence.monthly => 'Jeden Monat am ${date.day}.',
      CalendarEventRecurrence.yearly => '$day.$month. · jedes Jahr',
    };
  }

  String _weekdayName(int weekday) => const [
    'Montag',
    'Dienstag',
    'Mittwoch',
    'Donnerstag',
    'Freitag',
    'Samstag',
    'Sonntag',
  ][weekday - 1];

  String _typeLabel(CalendarEventType type) => switch (type) {
    CalendarEventType.event => 'Veranstaltung',
    CalendarEventType.birthday => 'Geburtstag',
    CalendarEventType.other => 'Sonstige',
  };

  static const _monthNames = <String>[
    'Januar',
    'Februar',
    'März',
    'April',
    'Mai',
    'Juni',
    'Juli',
    'August',
    'September',
    'Oktober',
    'November',
    'Dezember',
  ];

  Widget _buildMonthCalendar(List<CalendarEvent> events) {
    final theme = Theme.of(context);
    final year = _selectedDate.year;
    final month = _selectedDate.month;
    final first = DateTime(year, month, 1);
    final daysInMonth = DateUtils.getDaysInMonth(year, month);
    final mondayFirstOffset = (first.weekday - 1) % 7;
    final marked = <int, List<CalendarEvent>>{};
    for (final event in events) {
      for (final date in event.occurrencesInYear(year)) {
        if (date.month == month &&
            !(event.recurrence != CalendarEventRecurrence.none &&
                events.any(
                  (tournament) =>
                      tournament.isReadOnly &&
                      DateUtils.isSameDay(tournament.date, date),
                ))) {
          marked.putIfAbsent(date.day, () => <CalendarEvent>[]).add(event);
        }
      }
    }
    for (final dayEvents in marked.values) {
      dayEvents.sort((a, b) => a.title.compareTo(b.title));
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Vorheriger Monat',
                onPressed: () {
                  setState(() {
                    _selectedDate = DateTime(
                      month == 1 ? year - 1 : year,
                      month == 1 ? 12 : month - 1,
                      1,
                    );
                  });
                },
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  '${_monthNames[month - 1]} $year',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Nächster Monat',
                onPressed: () {
                  setState(() {
                    _selectedDate = DateTime(
                      month == 12 ? year + 1 : year,
                      month == 12 ? 1 : month + 1,
                      1,
                    );
                  });
                },
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Column(
            children: [
              Row(
                children: [
                  for (final label in [
                    'Mo',
                    'Di',
                    'Mi',
                    'Do',
                    'Fr',
                    'Sa',
                    'So',
                  ])
                    Expanded(child: Text(label, textAlign: TextAlign.center)),
                ],
              ),
              const SizedBox(height: 6),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 3,
                  crossAxisSpacing: 3,
                  mainAxisExtent: 76,
                ),
                itemCount: mondayFirstOffset + daysInMonth,
                itemBuilder: (context, index) {
                  final dayIndex = index - mondayFirstOffset + 1;
                  if (dayIndex < 1) return const SizedBox.shrink();
                  final date = DateTime(year, month, dayIndex);
                  final dayEvents = marked[dayIndex] ?? const <CalendarEvent>[];
                  final selected =
                      DateUtils.dateOnly(date) ==
                      DateUtils.dateOnly(_selectedDate);
                  final today = DateUtils.isSameDay(date, DateTime.now());
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? theme.colorScheme.primaryContainer
                          : null,
                      border: Border.all(
                        color: today
                            ? theme.colorScheme.primary
                            : dayEvents.isNotEmpty
                            ? theme.colorScheme.secondary
                            : theme.colorScheme.outlineVariant,
                        width: today ? 2 : 1,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      children: [
                        InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: () => setState(() => _selectedDate = date),
                          child: SizedBox(
                            width: double.infinity,
                            child: Text(
                              '$dayIndex',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight:
                                    dayEvents.isNotEmpty || selected || today
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                        for (final event in dayEvents.take(2))
                          Expanded(
                            child: Tooltip(
                              message: event.title,
                              child: InkWell(
                                key: ValueKey('calendar-day-event-${event.id}'),
                                borderRadius: BorderRadius.circular(4),
                                onTap: () => _openCalendarEvent(event, date),
                                child: SizedBox(
                                  width: double.infinity,
                                  child: Text(
                                    event.type == CalendarEventType.birthday
                                        ? event.title.replaceFirst(
                                            'Geburtstag: ',
                                            '',
                                          )
                                        : event.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme
                                          .colorScheme
                                          .onSecondaryContainer,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (dayEvents.length > 2)
                          Text(
                            '+${dayEvents.length - 2}',
                            maxLines: 1,
                            style: theme.textTheme.labelSmall,
                          ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Kalender')),
    body: SafeArea(
      child: FutureBuilder<List<CalendarEvent>>(
        future: _events,
        builder: (context, snapshot) {
          final events = snapshot.data ?? const <CalendarEvent>[];
          final monthEvents = _eventsInMonth(events);
          return AdaptiveContentList(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(
                    'Vereinskalender',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  FilledButton.icon(
                    onPressed: _saving ? null : _addEvent,
                    icon: const Icon(Icons.add),
                    label: const Text('Termin hinzufügen'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Veranstaltungen, Geburtstage und sonstige Termine. '
                'Geburtstage aus dem Spielerkatalog werden automatisch ergänzt.',
              ),
              if (snapshot.connectionState == ConnectionState.waiting)
                const LinearProgressIndicator(),
              if (snapshot.hasError)
                Text('Kalender konnte nicht geladen werden: ${snapshot.error}'),
              Card(child: _buildMonthCalendar(events)),
              Text(
                'Termine im ${_selectedDate.month.toString().padLeft(2, '0')}.${_selectedDate.year}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (snapshot.hasData && monthEvents.isEmpty)
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.event_note_outlined),
                    title: Text(
                      'In diesem Monat sind keine Termine eingetragen.',
                    ),
                  ),
                ),
              for (final item in monthEvents)
                Card(
                  key: ValueKey('calendar-list-event-${item.event.id}'),
                  child: ListTile(
                    leading: Icon(
                      item.event.type == CalendarEventType.birthday
                          ? Icons.cake_outlined
                          : Icons.event_outlined,
                    ),
                    title: Text(item.event.title),
                    subtitle: Text(
                      '${_dateLabel(item.date, item.event.recurrence)} · '
                      '${_typeLabel(item.event.type)}'
                      '${item.event.description.isEmpty ? '' : '\n${item.event.description}'}',
                    ),
                    isThreeLine: item.event.description.isNotEmpty,
                    onTap: _saving
                        ? null
                        : () => _openCalendarEvent(item.event, item.date),
                    trailing: item.event.playerId != null
                        ? Tooltip(
                            message: 'Geburtstagseinstellungen bearbeiten',
                            child: IconButton(
                              tooltip: 'Geburtstagseinstellungen bearbeiten',
                              onPressed: _saving
                                  ? null
                                  : () => _editEvent(item.event, item.date),
                              icon: const Icon(Icons.edit_outlined),
                            ),
                          )
                        : item.event.isReadOnly
                        ? const Icon(Icons.lock_outline)
                        : IconButton(
                            tooltip: 'Termin löschen',
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            onPressed: _saving
                                ? null
                                : () => _delete(item.event),
                            icon: const Icon(Icons.delete_outline),
                          ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

class _CalendarEventDialog extends StatefulWidget {
  const _CalendarEventDialog({
    this.event,
    this.initialDate,
    this.occurrenceDate,
  });

  final CalendarEvent? event;
  final DateTime? initialDate;
  final DateTime? occurrenceDate;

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
  late DateTime _date =
      widget.event?.date ??
      widget.initialDate ??
      DateUtils.dateOnly(DateTime.now());
  late CalendarEventRecurrence _recurrence =
      widget.event?.recurrence ?? CalendarEventRecurrence.none;
  late CalendarEventType _type = widget.event?.type ?? CalendarEventType.event;
  late bool _showHomeReminder = widget.event?.showHomeReminder ?? true;
  late DateTime _reminderStart =
      widget.event?.reminderStart ?? DateUtils.dateOnly(DateTime.now());
  late DateTime _reminderEnd =
      widget.event?.reminderEnd ?? DateUtils.dateOnly(DateTime.now());

  bool get _isCatalogBirthday => widget.event?.playerId != null;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  String _dateLabel(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}.'
      '${date.month.toString().padLeft(2, '0')}.${date.year}';

  Future<void> _pickDate({required bool reminder, required bool start}) async {
    final current = reminder
        ? start
              ? _reminderStart
              : _reminderEnd
        : _date;
    final selected = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (!reminder) {
        _date = selected;
      } else if (start) {
        _reminderStart = selected;
      } else {
        _reminderEnd = selected;
      }
    });
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    Navigator.pop(
      context,
      _CalendarEventDialogResult(
        event: CalendarEvent(
          id:
              widget.event?.id ??
              'event-${DateTime.now().microsecondsSinceEpoch}',
          title: title,
          date: DateUtils.dateOnly(_date),
          recurrence: _recurrence,
          description: _description.text.trim(),
          type: _type,
          showHomeReminder: _showHomeReminder,
          reminderStart: _showHomeReminder
              ? DateUtils.dateOnly(_reminderStart)
              : null,
          reminderEnd: _showHomeReminder
              ? DateUtils.dateOnly(_reminderEnd)
              : null,
          excludedDates: widget.event?.excludedDates ?? const [],
          playerId: widget.event?.playerId,
        ),
      ),
    );
  }

  void _delete() => Navigator.pop(
    context,
    const _CalendarEventDialogResult(deleteRequested: true),
  );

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
            key: const ValueKey('calendar-event-title'),
            controller: _title,
            autofocus: true,
            enabled: !_isCatalogBirthday,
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
          DropdownButtonFormField<CalendarEventType>(
            initialValue: _type,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Typ',
              border: OutlineInputBorder(),
            ),
            items: const [
              DropdownMenuItem(
                value: CalendarEventType.event,
                child: Text('Veranstaltung'),
              ),
              DropdownMenuItem(
                value: CalendarEventType.birthday,
                child: Text('Geburtstag'),
              ),
              DropdownMenuItem(
                value: CalendarEventType.other,
                child: Text('Sonstige'),
              ),
            ],
            onChanged: _isCatalogBirthday
                ? null
                : (value) {
                    if (value != null) setState(() => _type = value);
                  },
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
                value: CalendarEventRecurrence.weekly,
                child: Text('Jede Woche am selben Wochentag'),
              ),
              DropdownMenuItem(
                value: CalendarEventRecurrence.monthly,
                child: Text('Jeden Monat am selben Tag'),
              ),
              DropdownMenuItem(
                value: CalendarEventRecurrence.yearly,
                child: Text('Jedes Jahr am selben Tag'),
              ),
            ],
            onChanged: _isCatalogBirthday
                ? null
                : (value) {
                    if (value != null) setState(() => _recurrence = value);
                  },
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isCatalogBirthday
                  ? null
                  : () => _pickDate(reminder: false, start: false),
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(_dateLabel(_date)),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Erinnerung auf Startseite anzeigen?'),
            value: _showHomeReminder,
            onChanged: (value) => setState(() => _showHomeReminder = value),
          ),
          if (_showHomeReminder && _isCatalogBirthday)
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Anzeige auf der Startseite: 14 Tage davor und danach',
              ),
            ),
          if (_showHomeReminder && !_isCatalogBirthday) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Zeitraum der Anzeige',
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _pickDate(reminder: true, start: true),
                  icon: const Icon(Icons.first_page),
                  label: Text('Von ${_dateLabel(_reminderStart)}'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _pickDate(reminder: true, start: false),
                  icon: const Icon(Icons.last_page),
                  label: Text('Bis ${_dateLabel(_reminderEnd)}'),
                ),
              ],
            ),
          ],
        ],
      ),
    ),
    actions: [
      if (widget.event != null && widget.event!.playerId == null)
        TextButton.icon(
          onPressed: _delete,
          icon: const Icon(Icons.delete_outline),
          label: Text(
            widget.event!.recurrence == CalendarEventRecurrence.none
                ? 'Löschen'
                : 'Diesen Termin löschen',
          ),
        ),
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

class _CalendarEventDialogResult {
  const _CalendarEventDialogResult({this.event, this.deleteRequested = false});

  final CalendarEvent? event;
  final bool deleteRequested;
}
