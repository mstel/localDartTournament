enum CalendarEventRecurrence { none, yearly }

enum CalendarEventType { event, birthday, other }

class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.title,
    required this.date,
    this.recurrence = CalendarEventRecurrence.none,
    this.description = '',
    this.type = CalendarEventType.event,
    this.showHomeReminder = true,
    this.reminderStart,
    this.reminderEnd,
    this.playerId,
  });

  final String id;
  final String title;
  final DateTime date;
  final CalendarEventRecurrence recurrence;
  final String description;
  final CalendarEventType type;
  final bool showHomeReminder;
  final DateTime? reminderStart;
  final DateTime? reminderEnd;

  /// Non-null for catalog birthdays generated from player profiles.
  final String? playerId;

  DateTime? nextOccurrence(DateTime from) {
    final day = DateTime(from.year, from.month, from.day);
    if (recurrence == CalendarEventRecurrence.none) {
      final occurrence = DateTime(date.year, date.month, date.day);
      return occurrence.isBefore(day) ? null : occurrence;
    }
    for (var year = day.year; year <= day.year + 4; year++) {
      final occurrence = DateTime(year, date.month, date.day);
      if (occurrence.month == date.month &&
          occurrence.day == date.day &&
          !occurrence.isBefore(day)) {
        return occurrence;
      }
    }
    return null;
  }

  DateTime? occurrenceIn(int year) {
    if (recurrence == CalendarEventRecurrence.none) {
      return date.year == year ? DateTime(year, date.month, date.day) : null;
    }
    final occurrence = DateTime(year, date.month, date.day);
    return occurrence.month == date.month && occurrence.day == date.day
        ? occurrence
        : null;
  }

  bool shouldShowReminder(DateTime today) {
    if (!showHomeReminder) return false;
    final day = DateTime(today.year, today.month, today.day);
    if (recurrence == CalendarEventRecurrence.yearly) {
      final startOffset = reminderStart == null
          ? (type == CalendarEventType.birthday ? -7 : 0)
          : DateTime(
              reminderStart!.year,
              reminderStart!.month,
              reminderStart!.day,
            ).difference(DateTime(date.year, date.month, date.day)).inDays;
      final endOffset = reminderEnd == null
          ? (type == CalendarEventType.birthday ? 7 : 0)
          : DateTime(
              reminderEnd!.year,
              reminderEnd!.month,
              reminderEnd!.day,
            ).difference(DateTime(date.year, date.month, date.day)).inDays;
      for (final year in [day.year - 1, day.year, day.year + 1]) {
        final occurrence = occurrenceIn(year);
        if (occurrence == null) continue;
        final start = DateTime(
          occurrence.year,
          occurrence.month,
          occurrence.day + startOffset,
        );
        final end = DateTime(
          occurrence.year,
          occurrence.month,
          occurrence.day + endOffset,
        );
        if (!day.isBefore(start) && !day.isAfter(end)) return true;
      }
      return false;
    }
    final occurrence = nextOccurrence(day);
    if (occurrence == null) return false;
    if (recurrence == CalendarEventRecurrence.none) {
      final start = reminderStart == null
          ? occurrence
          : DateTime(
              reminderStart!.year,
              reminderStart!.month,
              reminderStart!.day,
            );
      final end = reminderEnd == null
          ? occurrence
          : DateTime(reminderEnd!.year, reminderEnd!.month, reminderEnd!.day);
      return !day.isBefore(start) && !day.isAfter(end);
    }
    return false;
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'date': recurrence == CalendarEventRecurrence.none ? _dateOnly(date) : null,
    'monthDay': recurrence == CalendarEventRecurrence.yearly
        ? '${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}'
        : null,
    'recurrence': recurrence.name,
    'description': description,
    'kind': type.name,
    'showHomeReminder': showHomeReminder,
    'reminderStart': reminderStart == null ? null : _dateOnly(reminderStart!),
    'reminderEnd': reminderEnd == null ? null : _dateOnly(reminderEnd!),
    'playerId': playerId,
  };

  factory CalendarEvent.fromRow(Map<String, Object?> row) {
    final date = DateTime.parse(row['event_date']! as String);
    return CalendarEvent(
      id: row['id']! as String,
      title: row['title']! as String,
      date: date,
      recurrence: row['recurrence'] == 'yearly'
          ? CalendarEventRecurrence.yearly
          : CalendarEventRecurrence.none,
      description: row['description'] as String? ?? '',
      type: CalendarEventType.values.firstWhere(
        (type) => type.name == row['kind'],
        orElse: () => CalendarEventType.event,
      ),
      showHomeReminder: (row['show_home_reminder'] as int? ?? 1) == 1,
      reminderStart: _parseDate(row['reminder_start'] as String?),
      reminderEnd: _parseDate(row['reminder_end'] as String?),
    );
  }

  static DateTime? _parseDate(String? value) =>
      value == null ? null : DateTime.tryParse(value);

  static String _dateOnly(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}
