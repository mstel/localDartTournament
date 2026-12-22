import 'dart:io';

import 'package:dart_tournament_manager/features/calendar/domain/calendar_event.dart';
import 'package:dart_tournament_manager/features/calendar/presentation/calendar_page.dart';
import 'package:dart_tournament_manager/features/tournaments/data/app_database.dart';
import 'package:dart_tournament_manager/features/tournaments/data/tournament_storage.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

String _calendarMonthName(int month) => const [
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
][month - 1];

Future<void> _pumpDialogTransition(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _pumpUntilVisible(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 30 && finder.evaluate().isEmpty; attempt++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsOneWidget);
}

class _CalendarDatabase extends LocalAppDatabase {
  final List<CalendarEvent> events = [];
  final List<PlayerProfile> profiles = [];

  @override
  Future<List<CalendarEvent>> loadCalendarEvents() async =>
      List<CalendarEvent>.of(events);

  @override
  Future<List<PlayerProfile>> loadPlayerProfiles() async =>
      List<PlayerProfile>.of(profiles);

  @override
  Future<void> saveCalendarEvent(CalendarEvent event) async {
    events.removeWhere((existing) => existing.id == event.id);
    events.add(event);
  }

  @override
  Future<void> deleteCalendarEvent(String id) async {
    events.removeWhere((event) => event.id == id);
  }
}

class _TournamentStorage extends TournamentStorage {
  _TournamentStorage(this.tournaments)
    : super(file: File('${Directory.systemTemp.path}\\calendar_test.json'));

  final List<CreatedTournament> tournaments;

  @override
  Future<List<CreatedTournament>> loadTournaments() async => tournaments;
}

void main() {
  test(
    'calendar events persist recurrence and support edits and deletion',
    () async {
      final directory = await Directory.systemTemp.createTemp('calendar_test_');
      addTearDown(() => directory.delete(recursive: true));
      final database = LocalAppDatabase(baseDirectory: directory);
      final event = CalendarEvent(
        id: 'annual-meetup',
        title: 'Vereinsabend',
        date: DateTime(2020, 2, 2),
        recurrence: CalendarEventRecurrence.yearly,
        description: 'Freundschaftsspiel',
      );

      await database.saveCalendarEvent(event);
      var events = await database.loadCalendarEvents();
      expect(events.single.id, event.id);
      expect(events.single.title, event.title);
      expect(events.single.description, event.description);
      expect(
        events.single.nextOccurrence(DateTime(2026, 1, 16)),
        DateTime(2026, 2, 2),
      );
      expect(events.single.toJson(), {
        'id': 'annual-meetup',
        'title': 'Vereinsabend',
        'date': null,
        'monthDay': '02-02',
        'recurrence': 'yearly',
        'description': 'Freundschaftsspiel',
        'kind': 'event',
        'showHomeReminder': true,
        'reminderStart': null,
        'reminderEnd': null,
        'playerId': null,
      });

      await database.saveCalendarEvent(
        CalendarEvent(
          id: event.id,
          title: 'Neuer Vereinsabend',
          date: DateTime(2021, 3, 5),
          recurrence: CalendarEventRecurrence.none,
        ),
      );
      events = await database.loadCalendarEvents();
      expect(events.single.title, 'Neuer Vereinsabend');
      expect(events.single.recurrence, CalendarEventRecurrence.none);

      await database.deleteCalendarEvent(event.id);
      expect(await database.loadCalendarEvents(), isEmpty);
    },
  );

  test('yearly leap-day events skip invalid calendar dates', () {
    final leapDay = CalendarEvent(
      id: 'leap-day',
      title: 'Jahrestag',
      date: DateTime(2024, 2, 29),
      recurrence: CalendarEventRecurrence.yearly,
    );

    expect(leapDay.nextOccurrence(DateTime(2025, 3, 1)), DateTime(2028, 2, 29));
  });

  test('weekly and monthly events return all valid occurrences', () {
    final weekly = CalendarEvent(
      id: 'weekly',
      title: 'Training',
      date: DateTime(2026, 6, 3),
      recurrence: CalendarEventRecurrence.weekly,
    );
    final monthly = CalendarEvent(
      id: 'monthly',
      title: 'Vereinsabend',
      date: DateTime(2026, 1, 31),
      recurrence: CalendarEventRecurrence.monthly,
    );

    final nextWeekly = weekly.nextOccurrence(DateTime(2026, 6, 4));
    expect(nextWeekly?.month, 6);
    expect(nextWeekly?.day, 10);
    expect(
      weekly
          .occurrencesInYear(2026)
          .where((date) => date.month == 6)
          .map((date) => date.day)
          .toList(),
      [3, 10, 17, 24],
    );
    final nextMonthly = monthly.nextOccurrence(DateTime(2026, 2, 1));
    expect(nextMonthly?.month, 3);
    expect(nextMonthly?.day, 31);
    expect(
      monthly
          .occurrencesInYear(2026)
          .map((date) => '${date.month}-${date.day}')
          .toList(),
      ['1-31', '3-31', '5-31', '7-31', '8-31', '10-31', '12-31'],
    );
  });

  test(
    'recurring event exclusions persist and skip the removed date',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'calendar_occurrence_exclusion_test_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final database = LocalAppDatabase(baseDirectory: directory);
      final training = CalendarEvent(
        id: 'training',
        title: 'Dart Training',
        date: DateTime(2026, 12, 2),
        recurrence: CalendarEventRecurrence.weekly,
        excludedDates: [DateTime(2026, 12, 9)],
      );

      await database.saveCalendarEvent(training);
      final saved = (await database.loadCalendarEvents()).single;

      expect(saved.excludedDates, [DateTime(2026, 12, 9)]);
      expect(
        saved
            .occurrencesInYear(2026)
            .where((date) => date.month == 12)
            .map((date) => date.day),
        [2, 16, 23, 30],
      );
    },
  );

  test(
    'schema 21 migration preserves calendar data and adds recurrence kinds',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'calendar_schema_21_migration_test_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final database = LocalAppDatabase(baseDirectory: directory);
      await database.saveCalendarEvent(
        CalendarEvent(
          id: 'preserved',
          title: 'Alte Veranstaltung',
          date: DateTime(2026, 2, 4),
          recurrence: CalendarEventRecurrence.yearly,
        ),
      );
      await database.withDatabase((connection) async {
        connection.execute('PRAGMA user_version = 21');
      });

      final original = (await database.loadCalendarEvents()).single;
      await database.saveCalendarEvent(
        CalendarEvent(
          id: 'weekly',
          title: 'Training',
          date: DateTime(2026, 6, 3),
          recurrence: CalendarEventRecurrence.weekly,
        ),
      );

      expect(original.title, 'Alte Veranstaltung');
      expect(original.recurrence, CalendarEventRecurrence.yearly);
      expect(
        (await database.loadCalendarEvents())
            .singleWhere((event) => event.id == 'weekly')
            .recurrence,
        CalendarEventRecurrence.weekly,
      );
    },
  );

  test(
    'schema 22 migration adds exceptions without dropping stored data',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'calendar_schema_22_migration_test_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final database = LocalAppDatabase(baseDirectory: directory);
      await database.createPlayerProfile(
        id: 'preserved-player',
        firstName: 'Ada',
      );
      await database.saveCalendarEvent(
        CalendarEvent(
          id: 'preserved-event',
          title: 'Training',
          date: DateTime(2026, 12, 2),
          recurrence: CalendarEventRecurrence.weekly,
        ),
      );
      await database.withDatabase((connection) async {
        connection.execute(
          'ALTER TABLE calendar_events DROP COLUMN excluded_dates',
        );
        connection.execute('PRAGMA user_version = 22');
      });

      final events = await database.loadCalendarEvents();

      expect(events.single.title, 'Training');
      expect(events.single.excludedDates, isEmpty);
      expect(
        (await database.loadPlayerProfiles()).map((profile) => profile.id),
        ['preserved-player'],
      );
    },
  );

  test('calendar reminder and type settings round-trip', () async {
    final directory = await Directory.systemTemp.createTemp(
      'calendar_reminder_test_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final database = LocalAppDatabase(baseDirectory: directory);
    final event = CalendarEvent(
      id: 'reminder',
      title: 'Vereinsfest',
      date: DateTime(2026, 8, 15),
      recurrence: CalendarEventRecurrence.yearly,
      type: CalendarEventType.other,
      showHomeReminder: true,
      reminderStart: DateTime(2026, 8, 8),
      reminderEnd: DateTime(2026, 8, 17),
    );

    await database.saveCalendarEvent(event);
    final saved = (await database.loadCalendarEvents()).single;

    expect(saved.type, CalendarEventType.other);
    expect(saved.showHomeReminder, isTrue);
    expect(saved.reminderStart, DateTime(2026, 8, 8));
    expect(saved.reminderEnd, DateTime(2026, 8, 17));
    expect(saved.shouldShowReminder(DateTime(2027, 8, 10)), isTrue);
    expect(saved.shouldShowReminder(DateTime(2027, 8, 20)), isFalse);
    expect(
      CalendarEvent(
        id: 'birthday',
        title: 'Geburtstag',
        date: DateTime(2000, 1, 16),
        recurrence: CalendarEventRecurrence.yearly,
        type: CalendarEventType.birthday,
      ).shouldShowReminder(DateTime(2026, 1, 9)),
      isTrue,
    );
  });

  test('schema 18 migration preserves existing player profiles', () async {
    final directory = await Directory.systemTemp.createTemp(
      'calendar_migration_test_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final database = LocalAppDatabase(baseDirectory: directory);
    await database.createPlayerProfile(
      id: 'preserved-player',
      firstName: 'Ada',
    );
    await database.withDatabase((connection) async {
      connection.execute('PRAGMA user_version = 18');
    });

    await database.loadCalendarEvents();

    final profiles = await database.loadPlayerProfiles();
    expect(profiles.map((profile) => profile.id), ['preserved-player']);
  });

  test('schema 19 migration preserves calendar entries', () async {
    final directory = await Directory.systemTemp.createTemp(
      'calendar_schema_19_migration_test_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final database = LocalAppDatabase(baseDirectory: directory);
    await database.withDatabase((connection) async {
      connection.execute('DROP TABLE calendar_events');
      connection.execute('''
        CREATE TABLE calendar_events (
          id TEXT PRIMARY KEY,
          title TEXT NOT NULL,
          event_date TEXT NOT NULL,
          recurrence TEXT NOT NULL,
          description TEXT NOT NULL DEFAULT ''
        )
      ''');
      connection.execute('''
        INSERT INTO calendar_events(id, title, event_date, recurrence, description)
        VALUES ('legacy', 'Vereinsabend', '2026-04-12', 'yearly', 'Notiz')
      ''');
      connection.execute('PRAGMA user_version = 19');
    });

    final events = await database.loadCalendarEvents();

    expect(events.single.title, 'Vereinsabend');
    expect(events.single.description, 'Notiz');
    expect(events.single.type, CalendarEventType.event);
    expect(events.single.showHomeReminder, isTrue);
    expect(events.single.reminderStart, isNull);
  });

  testWidgets('calendar page creates and edits a recurring event', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final database = _CalendarDatabase();

    await tester.pumpWidget(
      MaterialApp(
        home: CalendarPage(
          database: database,
          tournamentStorage: _TournamentStorage(const []),
        ),
      ),
    );
    await tester.tap(find.text('Termin hinzufügen'));
    await _pumpDialogTransition(tester);
    await tester.enterText(find.byType(TextField).first, 'Vereinsabend');
    await tester.tap(find.text('Speichern'));
    await _pumpDialogTransition(tester);

    await _pumpUntilVisible(tester, find.text('Vereinsabend'));
    await tester.tap(find.text('Vereinsabend'));
    await _pumpDialogTransition(tester);
    await tester.enterText(find.byType(TextField).first, 'Jahresfeier');
    final recurrenceField = find.byType(
      DropdownButtonFormField<CalendarEventRecurrence>,
    );
    await tester.ensureVisible(recurrenceField);
    await tester.tap(recurrenceField);
    await _pumpDialogTransition(tester);
    await tester.tap(find.text('Jedes Jahr am selben Tag').last);
    await _pumpDialogTransition(tester);
    await tester.tap(find.text('Speichern'));
    await _pumpDialogTransition(tester);

    await _pumpUntilVisible(tester, find.text('Jahresfeier'));
    expect(database.events.single.title, 'Jahresfeier');
    expect(database.events.single.recurrence, CalendarEventRecurrence.yearly);
    expect(tester.takeException(), isNull);
  });

  testWidgets('new calendar event defaults to the selected date', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final database = _CalendarDatabase();
    await tester.pumpWidget(
      MaterialApp(
        home: CalendarPage(
          database: database,
          tournamentStorage: _TournamentStorage(const []),
          initialSelectedDate: DateTime(2026, 12, 17),
        ),
      ),
    );
    await tester.tap(find.text('Termin hinzufügen'));
    await _pumpDialogTransition(tester);

    expect(find.text('17.12.2026'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('calendar-event-title')),
      'Sondertermin',
    );
    await tester.pump();
    final saveButton = find.widgetWithText(FilledButton, 'Speichern');
    await tester.ensureVisible(saveButton);
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNotNull);
    await tester.tap(find.text('Speichern'));
    await _pumpDialogTransition(tester);

    expect(database.events.single.date, DateTime(2026, 12, 17));
  });

  testWidgets(
    'monthly list collapses weekly training and replaces a tournament day',
    (tester) async {
      tester.view.physicalSize = const Size(800, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final database = _CalendarDatabase()
        ..events.add(
          CalendarEvent(
            id: 'weekly-training',
            title: 'Dart Training',
            date: DateTime(2026, 12, 2),
            recurrence: CalendarEventRecurrence.weekly,
          ),
        );
      final tournamentDate = DateTime(2026, 12, 9);
      final tournament = CreatedTournament(
        id: 'training-day-tournament',
        name: 'Trainings-Spieltag 26',
        players: const [],
        stages: const [],
        runStages: const [],
        tournamentDate: tournamentDate,
        startedAt: tournamentDate,
        finishedAt: tournamentDate.add(const Duration(hours: 3)),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: CalendarPage(
            database: database,
            tournamentStorage: _TournamentStorage([tournament]),
            initialSelectedDate: DateTime(2026, 12, 2),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('calendar-day-event-weekly-training')),
        findsNWidgets(4),
      );
      expect(
        find.byKey(
          const ValueKey(
            'calendar-list-event-tournament:training-day-tournament',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('calendar-list-event-weekly-training')),
        findsOneWidget,
      );
      expect(find.byTooltip('Termin löschen'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('deleting one recurring occurrence preserves its series', (
    tester,
  ) async {
    final database = _CalendarDatabase()
      ..events.add(
        CalendarEvent(
          id: 'weekly-training',
          title: 'Dart Training',
          date: DateTime(2026, 12, 2),
          recurrence: CalendarEventRecurrence.weekly,
        ),
      );
    await tester.pumpWidget(
      MaterialApp(
        home: CalendarPage(
          database: database,
          tournamentStorage: _TournamentStorage(const []),
          initialSelectedDate: DateTime(2026, 12, 2),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('calendar-day-event-weekly-training')).first,
    );
    await _pumpDialogTransition(tester);
    await tester.tap(find.text('Diesen Termin löschen'));
    await _pumpDialogTransition(tester);

    expect(database.events.single.excludedDates, [DateTime(2026, 12, 2)]);
    expect(
      database.events.single
          .occurrencesInYear(2026)
          .where((date) => date.month == 12)
          .map((date) => date.day),
      [9, 16, 23, 30],
    );
  });

  testWidgets('series delete is confirmed and removes all recurrences', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final database = _CalendarDatabase()
      ..events.add(
        CalendarEvent(
          id: 'weekly-training',
          title: 'Dart Training',
          date: DateTime(2026, 12, 2),
          recurrence: CalendarEventRecurrence.weekly,
        ),
      );
    await tester.pumpWidget(
      MaterialApp(
        home: CalendarPage(
          database: database,
          tournamentStorage: _TournamentStorage(const []),
          initialSelectedDate: DateTime(2026, 12, 2),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('calendar-list-event-weekly-training')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byTooltip('Termin löschen'));
    await tester.tap(find.byTooltip('Termin löschen'));
    await _pumpDialogTransition(tester);

    expect(find.text('Terminreihe löschen?'), findsOneWidget);
    expect(
      find.textContaining('alle zugehörigen Wiederholungstermine'),
      findsOneWidget,
    );
    await tester.tap(find.text('Abbrechen'));
    await _pumpDialogTransition(tester);
    expect(database.events, hasLength(1));

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('calendar-list-event-weekly-training')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byTooltip('Termin löschen'));
    await tester.tap(find.byTooltip('Termin löschen'));
    await _pumpDialogTransition(tester);
    await tester.tap(find.text('Löschen'));
    await _pumpDialogTransition(tester);
    expect(database.events, isEmpty);
  });

  testWidgets(
    'calendar month navigation updates the visible month immediately',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final database = _CalendarDatabase();

      await tester.pumpWidget(
        MaterialApp(
          home: CalendarPage(
            database: database,
            tournamentStorage: _TournamentStorage(const []),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final now = DateTime.now();
      final monthName = _calendarMonthName(now.month);
      expect(find.text('$monthName ${now.year}'), findsOneWidget);

      await tester.tap(find.byTooltip('Nächster Monat'));
      await tester.pumpAndSettle();

      final next = DateTime(now.year, now.month + 1, 1);
      expect(
        find.text('${_calendarMonthName(next.month)} ${next.year}'),
        findsOneWidget,
      );
      final sectionHeading = find.text(
        'Termine im ${next.month.toString().padLeft(2, '0')}.${next.year}',
      );
      await tester.scrollUntilVisible(
        sectionHeading,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(sectionHeading, findsOneWidget);
    },
  );

  testWidgets('calendar month navigation refreshes the event list', (
    tester,
  ) async {
    final now = DateTime.now();
    final currentMonthEvent = CalendarEvent(
      id: 'current-month',
      title: 'Aktueller Monat',
      date: DateTime(now.year, now.month, 10),
      recurrence: CalendarEventRecurrence.none,
    );
    final nextMonth = DateTime(now.year, now.month + 1, 1);
    final nextMonthEvent = CalendarEvent(
      id: 'next-month',
      title: 'Folge-Monat',
      date: DateTime(nextMonth.year, nextMonth.month, 10),
      recurrence: CalendarEventRecurrence.none,
    );
    final database = _CalendarDatabase()
      ..events.addAll([currentMonthEvent, nextMonthEvent]);

    await tester.pumpWidget(
      MaterialApp(
        home: CalendarPage(
          database: database,
          tournamentStorage: _TournamentStorage(const []),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Aktueller Monat'), findsWidgets);
    expect(find.text('Folge-Monat'), findsNothing);

    await tester.tap(find.byTooltip('Nächster Monat'));
    await tester.pumpAndSettle();

    expect(find.text('Aktueller Monat'), findsNothing);
    expect(find.text('Folge-Monat'), findsWidgets);
  });

  testWidgets('catalog birthdays can edit home reminder and notes', (
    tester,
  ) async {
    final now = DateTime.now();
    final database = _CalendarDatabase()
      ..profiles.add(
        PlayerProfile(
          id: 'player-1',
          firstName: 'Ada',
          country: '',
          city: '',
          dartsSetupJson: PlayerProfile.encodeMetadata(
            birthdate: '${now.day}.${now.month}.1990',
          ),
          createdAt: DateTime.utc(2020),
          isActive: true,
        ),
      );

    await tester.pumpWidget(
      MaterialApp(
        home: CalendarPage(
          database: database,
          tournamentStorage: _TournamentStorage(const []),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final birthdayEvent = find.byKey(
      const ValueKey('calendar-day-event-birthday:player-1'),
    );
    await _pumpUntilVisible(tester, birthdayEvent);
    await tester.tap(birthdayEvent);
    await _pumpDialogTransition(tester);

    final textFields = tester.widgetList<TextField>(find.byType(TextField));
    expect(textFields.first.enabled, isFalse);
    expect(textFields.last.enabled ?? true, isTrue);
    await tester.enterText(
      find.byType(TextField).last,
      'Erinnerung für die Feier',
    );
    await tester.tap(find.byType(SwitchListTile));
    await tester.tap(find.text('Speichern'));
    await _pumpDialogTransition(tester);

    final savedBirthday = database.events.single;
    expect(savedBirthday.id, 'birthday:player-1');
    expect(savedBirthday.description, 'Erinnerung für die Feier');
    expect(savedBirthday.showHomeReminder, isFalse);
  });
}
