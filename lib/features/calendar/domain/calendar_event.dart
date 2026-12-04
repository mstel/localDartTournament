enum CalendarEventRecurrence { none, yearly }

class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.title,
    required this.date,
    this.recurrence = CalendarEventRecurrence.none,
    this.description = '',
  });

  final String id;
  final String title;
  final DateTime date;
  final CalendarEventRecurrence recurrence;
  final String description;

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

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'date': recurrence == CalendarEventRecurrence.none ? _dateOnly(date) : null,
    'monthDay': recurrence == CalendarEventRecurrence.yearly
        ? '${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}'
        : null,
    'recurrence': recurrence.name,
    'description': description,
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
    );
  }

  static String _dateOnly(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}
