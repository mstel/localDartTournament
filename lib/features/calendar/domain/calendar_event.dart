import 'dart:convert';

enum CalendarEventRecurrence { none, weekly, monthly, yearly }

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
    this.isReadOnly = false,
    this.excludedDates = const [],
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
  final bool isReadOnly;
  final List<DateTime> excludedDates;

  DateTime? nextOccurrence(DateTime from) {
    final day = DateTime(from.year, from.month, from.day);
    if (recurrence == CalendarEventRecurrence.none) {
      final occurrence = DateTime(date.year, date.month, date.day);
      return occurrence.isBefore(day) || _isExcluded(occurrence)
          ? null
          : occurrence;
    }
    if (recurrence == CalendarEventRecurrence.weekly) {
      final daysUntil = (date.weekday - day.weekday) % DateTime.daysPerWeek;
      var occurrence = day.add(Duration(days: daysUntil));
      while (_isExcluded(occurrence)) {
        occurrence = occurrence.add(const Duration(days: 7));
      }
      return occurrence;
    }
    if (recurrence == CalendarEventRecurrence.monthly) {
      for (var monthOffset = 0; monthOffset <= 120; monthOffset++) {
        final month = DateTime(day.year, day.month + monthOffset);
        final occurrence = _dateInMonth(month.year, month.month, date.day);
        if (occurrence != null &&
            !occurrence.isBefore(day) &&
            !_isExcluded(occurrence)) {
          return occurrence;
        }
      }
      return null;
    }
    for (var year = day.year; year <= day.year + 4; year++) {
      final occurrence = _dateInMonth(year, date.month, date.day);
      if (occurrence != null &&
          !occurrence.isBefore(day) &&
          !_isExcluded(occurrence)) {
        return occurrence;
      }
    }
    return null;
  }

  DateTime? occurrenceIn(int year) {
    if (recurrence == CalendarEventRecurrence.none) {
      return date.year == year ? DateTime(year, date.month, date.day) : null;
    }
    if (recurrence == CalendarEventRecurrence.weekly) {
      final firstDay = DateTime(year, 1, 1);
      var occurrence = firstDay.add(
        Duration(
          days: (date.weekday - firstDay.weekday) % DateTime.daysPerWeek,
        ),
      );
      while (occurrence.year == year && _isExcluded(occurrence)) {
        occurrence = occurrence.add(const Duration(days: 7));
      }
      return occurrence.year == year ? occurrence : null;
    }
    if (recurrence == CalendarEventRecurrence.monthly) {
      return _dateInMonth(year, 1, date.day);
    }
    final occurrence = _dateInMonth(year, date.month, date.day);
    return occurrence != null && _isExcluded(occurrence) ? null : occurrence;
  }

  List<DateTime> occurrencesInYear(int year) {
    if (recurrence != CalendarEventRecurrence.weekly &&
        recurrence != CalendarEventRecurrence.monthly) {
      final occurrence = occurrenceIn(year);
      return occurrence == null ? const [] : [occurrence];
    }
    final occurrences = <DateTime>[];
    if (recurrence == CalendarEventRecurrence.weekly) {
      final firstDay = DateTime(year, 1, 1);
      var occurrence = firstDay.add(
        Duration(
          days: (date.weekday - firstDay.weekday) % DateTime.daysPerWeek,
        ),
      );
      while (occurrence.year == year) {
        if (!_isExcluded(occurrence)) occurrences.add(occurrence);
        occurrence = occurrence.add(const Duration(days: 7));
      }
    } else {
      for (var month = 1; month <= 12; month++) {
        final occurrence = _dateInMonth(year, month, date.day);
        if (occurrence != null && !_isExcluded(occurrence)) {
          occurrences.add(occurrence);
        }
      }
    }
    return occurrences;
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
    final start = recurrence == CalendarEventRecurrence.none
        ? _dateOnlyValue(reminderStart) ?? occurrence
        : occurrence;
    final end = recurrence == CalendarEventRecurrence.none
        ? _dateOnlyValue(reminderEnd) ?? occurrence
        : occurrence;
    return !day.isBefore(start) && !day.isAfter(end);
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'date':
        recurrence == CalendarEventRecurrence.none ||
            recurrence == CalendarEventRecurrence.weekly ||
            recurrence == CalendarEventRecurrence.monthly
        ? _dateOnly(date)
        : null,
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
      recurrence: CalendarEventRecurrence.values.firstWhere(
        (recurrence) => recurrence.name == row['recurrence'],
        orElse: () => CalendarEventRecurrence.none,
      ),
      description: row['description'] as String? ?? '',
      type: CalendarEventType.values.firstWhere(
        (type) => type.name == row['kind'],
        orElse: () => CalendarEventType.event,
      ),
      showHomeReminder: (row['show_home_reminder'] as int? ?? 1) == 1,
      reminderStart: _parseDate(row['reminder_start'] as String?),
      reminderEnd: _parseDate(row['reminder_end'] as String?),
      excludedDates:
          (jsonDecode(row['excluded_dates'] as String? ?? '[]') as List)
              .whereType<String>()
              .map(DateTime.parse)
              .toList(),
    );
  }

  bool _isExcluded(DateTime value) => excludedDates.any(
    (excluded) =>
        excluded.year == value.year &&
        excluded.month == value.month &&
        excluded.day == value.day,
  );

  static DateTime? _parseDate(String? value) =>
      value == null ? null : DateTime.tryParse(value);

  static DateTime? _dateOnlyValue(DateTime? value) =>
      value == null ? null : DateTime(value.year, value.month, value.day);

  static DateTime? _dateInMonth(int year, int month, int day) {
    final occurrence = DateTime(year, month, day);
    return occurrence.year == year &&
            occurrence.month == month &&
            occurrence.day == day
        ? occurrence
        : null;
  }

  static String _dateOnly(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}
