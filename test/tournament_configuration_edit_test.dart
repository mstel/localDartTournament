import 'package:dart_tournament_manager/features/league/domain/league_match.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dart_tournament_manager/features/tournaments/application/tournament_run_controller.dart';
import 'package:dart_tournament_manager/features/tournaments/data/tournament_storage.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/tournament_workspace.dart'
    show TournamentCreationPage, TournamentRunPage;

class _MemoryTournamentStorage extends TournamentStorage {
  CreatedTournament? saved;

  @override
  Future<void> saveTournament(CreatedTournament tournament) async {
    saved = CreatedTournament.fromJson(tournament.toJson());
  }
}

CreatedTournament _tournament({
  required bool hasResult,
  LeagueMatch? leagueMatch,
}) {
  final players = [
    TournamentPlayer.generated(1),
    TournamentPlayer.generated(2),
  ];
  final match = GroupMatch(
    homePlayer: players[0],
    awayPlayer: players[1],
    round: 1,
    homeLegs: hasResult ? 3 : null,
    awayLegs: hasResult ? 1 : null,
  );
  return CreatedTournament(
    name: 'Konfigurationstest',
    players: players,
    leagueMatch: leagueMatch,
    stages: [TournamentStage(name: 'Gruppenphase', type: 'groups')],
    runStages: [
      GroupTournamentRunStage(
        name: 'Gruppenphase',
        groupPlayType: 'round_robin',
        qualificationPlan: null,
        tieBreakers: defaultGroupTieBreakers,
        groups: [
          TournamentGroup(
            name: 'Gruppe A',
            playType: 'round_robin',
            players: players,
            matches: [match],
          ),
        ],
      ),
    ],
  );
}

void main() {
  for (final hasResult in [false, true]) {
    testWidgets(
      'configuration editing is ${hasResult ? 'disabled' : 'enabled'} when result=$hasResult',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final storage = _MemoryTournamentStorage();
        await tester.pumpWidget(
          MaterialApp(
            home: TournamentRunPage(
              tournament: _tournament(hasResult: hasResult),
              tournamentStorage: storage,
              runController: TournamentRunController(storage: storage),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Einstellungen'));
        await tester.pumpAndSettle();
        final editButtonFinder = find.byKey(
          const ValueKey('edit-tournament-configuration'),
        );
        if (hasResult) {
          // Nach Ergebniseintrag wird der Button komplett ausgeblendet,
          // statt nur deaktiviert zu bleiben.
          expect(editButtonFinder, findsNothing);
          expect(find.text('Turnierkonfiguration bearbeiten'), findsNothing);
        } else {
          await tester.scrollUntilVisible(
            editButtonFinder,
            300,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(editButtonFinder, findsOneWidget);
          final editButton = tester.widget<OutlinedButton>(editButtonFinder);
          expect(editButton.onPressed, isNotNull);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('fixed schedule edit dialogs open from run settings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final storage = _MemoryTournamentStorage();
    final tournament = _tournament(hasResult: false)
      ..directorModeEnabled = true
      ..directorPlayOrderMode = 'fixed_schedule';

    await tester.pumpWidget(
      MaterialApp(
        home: TournamentRunPage(
          tournament: tournament,
          tournamentStorage: storage,
          runController: TournamentRunController(storage: storage),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Einstellungen'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('director-settings')));
    await tester.pumpAndSettle();

    final perBoardButton = find.byKey(
      const ValueKey('edit-fixed-schedule-per-board'),
    );
    final overallButton = find.byKey(
      const ValueKey('edit-fixed-schedule-overall'),
    );
    await tester.scrollUntilVisible(
      perBoardButton,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(perBoardButton, findsOneWidget);
    expect(overallButton, findsOneWidget);

    await tester.tap(perBoardButton);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Spielplan je Board bearbeiten'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();

    await tester.tap(overallButton);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Gesamten Spielplan bearbeiten'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Kratzer run settings offer only dynamic encounter controls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final storage = _MemoryTournamentStorage();
    final tournament = _tournament(hasResult: false)
      ..directorModeEnabled = true
      ..directorPlayOrderMode = 'fixed_schedule';
    final players = tournament.players;
    tournament
      ..stages = [TournamentStage(name: 'Kratzer', type: 'kratzer')]
      ..runStages = [
        KnockoutTournamentRunStage(
          name: 'Kratzer',
          rounds: [
            [
              GroupMatch(
                players: players,
                scratchEligiblePlayers: players,
                isKratzer: true,
                round: 1,
              ),
            ],
          ],
          isKratzer: true,
          eliminationLossLimit: 2,
          participants: players,
        ),
      ];

    await tester.pumpWidget(
      MaterialApp(
        home: TournamentRunPage(
          tournament: tournament,
          tournamentStorage: storage,
          runController: TournamentRunController(storage: storage),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      (tournament.runStages.single as KnockoutTournamentRunStage).matches.every(
        (match) => match.fixedScheduleOrder == null,
      ),
      isTrue,
      reason:
          'fixed order values: ${(tournament.runStages.single as KnockoutTournamentRunStage).matches.map((match) => match.fixedScheduleOrder).toList()}',
    );

    await tester.tap(find.text('Einstellungen'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('director-settings')));
    await tester.pumpAndSettle();

    expect(tournament.directorPlayOrderMode, 'dynamic');
    expect(find.text('Spielplan neu berechnen'), findsNothing);
    expect(find.text('Spielplan je Board bearbeiten'), findsNothing);
    expect(find.text('Gesamten Spielplan bearbeiten'), findsNothing);
    expect(find.text('Board Zuweisung'), findsNothing);
    expect(find.text('Player Insights anzeigen'), findsNothing);
    expect(
      find.byKey(const ValueKey('tournament-hint-settings')),
      findsNothing,
    );
    final pairingMode = find.byKey(const ValueKey('kratzer-pairing-mode'));
    await tester.ensureVisible(pairingMode);
    await tester.pumpAndSettle();
    await tester.tap(pairingMode);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('wartet auf alle Partien der Runde'),
      findsAtLeastNWidgets(2),
    );
    await tester.tap(find.textContaining('Dynamisch mischen').last);
    await tester.pumpAndSettle();

    expect(find.text('Spielplan neu berechnen'), findsNothing);
    expect(find.text('Spielplan je Board bearbeiten'), findsNothing);
    expect(find.text('Gesamten Spielplan bearbeiten'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('editing Kratzer participants rebuilds run-stage matchmaking', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final storage = _MemoryTournamentStorage();
    final players = [
      for (var index = 1; index <= 8; index++)
        TournamentPlayer.generated(index),
    ];
    final existing = CreatedTournament(
      name: 'Kratzer Teilnehmer bearbeiten',
      players: players,
      boardCount: 4,
      stages: const [
        TournamentStage(
          name: 'Kratzer',
          type: 'kratzer',
          knockoutParticipantCount: 8,
        ),
      ],
      runStages: [
        KnockoutTournamentRunStage(
          name: 'Kratzer',
          rounds: [
            [
              GroupMatch(
                players: players.take(4).toList(),
                scratchEligiblePlayers: players.take(4).toList(),
                isKratzer: true,
                round: 1,
              ),
            ],
          ],
          isKratzer: true,
          eliminationLossLimit: 3,
          participants: players,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TournamentCreationPage(
          existingTournament: existing,
          tournamentStorage: storage,
          skipEntryChoices: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('player-count-field')),
      '16',
    );
    await tester.tap(find.text('Teilnehmer erzeugen'));
    await tester.pumpAndSettle();
    final summarySection = find.text('3 · Zusammenfassung & Start');
    await tester.tap(summarySection);
    await tester.pump(const Duration(milliseconds: 500));
    final saveButton = find.widgetWithText(
      FilledButton,
      'Einstellungen speichern',
    );
    tester.widget<FilledButton>(saveButton).onPressed!.call();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Bestehendes Turnier aktualisieren'));
    await tester.pump(const Duration(milliseconds: 500));

    final saved = storage.saved!;
    final savedStage = saved.runStages.single as KnockoutTournamentRunStage;
    expect(saved.players, hasLength(16));
    expect(saved.stages.single.knockoutParticipantCount, 16);
    expect(savedStage.participants, hasLength(16));
    expect(
      savedStage.matches.expand((match) => match.players).toSet(),
      hasLength(16),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('director settings persist when the page is reopened', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final storage = _MemoryTournamentStorage();
    final controller = TournamentRunController(storage: storage);
    final tournament = _tournament(hasResult: false);

    Finder labeledDropdown(String label) => find.byWidgetPredicate(
      (widget) =>
          widget is DropdownButtonFormField<String> &&
          widget.decoration.labelText == label,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TournamentRunPage(
          tournament: tournament,
          tournamentStorage: storage,
          runController: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Einstellungen'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('director-settings')));
    await tester.pumpAndSettle();
    final directorSwitch = find.widgetWithText(
      SwitchListTile,
      'Spielleiter-Modus aktivieren',
    );
    await tester.ensureVisible(directorSwitch);
    await tester.tap(directorSwitch);
    await tester.pumpAndSettle();

    final playOrderDropdown = labeledDropdown('Reihenfolge der Partien');
    await tester.scrollUntilVisible(
      playOrderDropdown,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(playOrderDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fester Spielplan').last);
    await tester.pumpAndSettle();

    final assignmentDropdown = labeledDropdown('Board Zuweisung');
    await tester.scrollUntilVisible(
      assignmentDropdown,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(assignmentDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Turnierweit optimiert').last);
    await tester.pumpAndSettle();

    expect(storage.saved, isNotNull);
    expect(storage.saved!.directorModeEnabled, isTrue);
    expect(storage.saved!.directorPlayOrderMode, 'fixed_schedule');
    expect(storage.saved!.directorSchedulingStrategy, 'global');

    final reopened = CreatedTournament.fromJson(storage.saved!.toJson());
    await tester.pumpWidget(
      MaterialApp(
        home: TournamentRunPage(
          key: const ValueKey('reopened-run-page'),
          tournament: reopened,
          tournamentStorage: storage,
          runController: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Einstellungen'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('director-settings')));
    await tester.pumpAndSettle();

    final restoredSwitch = find.widgetWithText(
      SwitchListTile,
      'Spielleiter-Modus aktivieren',
    );
    await tester.ensureVisible(restoredSwitch);
    expect(
      tester
          .widget<Switch>(
            find.descendant(of: restoredSwitch, matching: find.byType(Switch)),
          )
          .value,
      isTrue,
    );
    expect(find.text('Fester Spielplan'), findsOneWidget);
    expect(find.text('Turnierweit optimiert'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dynamic mode hides board assignment settings', (tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final storage = _MemoryTournamentStorage();
    final tournament = _tournament(hasResult: false)
      ..directorModeEnabled = true
      ..directorPlayOrderMode = 'dynamic'
      ..directorSchedulingStrategy = 'global';

    Finder labeledDropdown(String label) => find.byWidgetPredicate(
      (widget) =>
          widget is DropdownButtonFormField<String> &&
          widget.decoration.labelText == label,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TournamentRunPage(
          tournament: tournament,
          tournamentStorage: storage,
          runController: TournamentRunController(storage: storage),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Einstellungen'));
    await tester.pumpAndSettle();
    final settings = find.byKey(const ValueKey('director-settings'));
    await tester.scrollUntilVisible(
      settings,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(settings);
    await tester.pumpAndSettle();

    expect(labeledDropdown('Reihenfolge der Partien'), findsOneWidget);
    expect(labeledDropdown('Board Zuweisung'), findsNothing);
    expect(find.text('Fixierte Vorschau'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('league fixed schedule offers both board suggestion modes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final storage = _MemoryTournamentStorage();
    final tournament = _tournament(
      hasResult: false,
      leagueMatch: LeagueMatch.adjusted(
        homeTeam: 'Heim',
        awayTeam: 'Gast',
        homePlayers: const ['Teilnehmer 1'],
        awayPlayers: const ['Teilnehmer 2'],
        singlesPerPlayer: 1,
        doublesCount: 0,
      ),
    )..directorPlayOrderMode = 'fixed_schedule';

    Finder labeledDropdown(String label) => find.byWidgetPredicate(
      (widget) =>
          widget is DropdownButtonFormField<String> &&
          widget.decoration.labelText == label,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TournamentRunPage(
          tournament: tournament,
          tournamentStorage: storage,
          runController: TournamentRunController(storage: storage),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Einstellungen'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('director-settings')));
    await tester.pumpAndSettle();

    final suggestionDropdown = labeledDropdown('Partievorschläge');
    await tester.scrollUntilVisible(
      suggestionDropdown,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(suggestionDropdown);
    await tester.pumpAndSettle();
    expect(
      find.text('Flexible Boardwahl - Gespiegelte Partievorschläge'),
      findsWidgets,
    );
    expect(
      find.text('Fest zugewiesene Partien - Keine Doppelungen'),
      findsWidgets,
    );
    await tester.tap(
      find.text('Fest zugewiesene Partien - Keine Doppelungen').last,
    );
    await tester.pumpAndSettle();

    expect(storage.saved, isNotNull);
    expect(storage.saved!.directorMultiBoardAssignmentBehavior, 'assigned');
    expect(tester.takeException(), isNull);
  });
}
