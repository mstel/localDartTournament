import 'package:dart_tournament_manager/main.dart';
import 'package:dart_tournament_manager/features/statistics/domain/best_performance.dart';
import 'package:dart_tournament_manager/features/tournaments/presentation/widgets/run/result_entry.dart';
import 'package:dart_tournament_manager/features/tournaments/presentation/widgets/planning_suggestion_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _expectRandomSeedingOption(WidgetTester tester) async {
  final seedingField = find.byWidgetPredicate(
    (widget) =>
        widget is DropdownButtonFormField<String> &&
        widget.decoration.labelText == 'Auslosungsmethode',
  );
  expect(seedingField, findsOneWidget);
  await tester.scrollUntilVisible(
    seedingField,
    250,
    scrollable: find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
  await tester.tap(seedingField);
  await tester.pumpAndSettle();
  expect(find.text('Zufallsauslosung beim Turnierstart'), findsOneWidget);
  final crossOption = find.text('Gruppenplatzierung · feste Kreuzpaarungen');
  final defaultOption = find.text('Setzliste nach Teilnehmerreihenfolge');
  await tester.tap(
    crossOption.evaluate().isNotEmpty ? crossOption.last : defaultOption.last,
  );
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.byKey(const ValueKey('stage-type-field')),
    -250,
    scrollable: find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> openTournamentCreation(WidgetTester tester) async {
    await tester.tap(find.text('Turnier erstellen'));
    await tester.pumpAndSettle();
    final normal = find.text('Normales- oder Ranglistenturnier erstellen');
    if (normal.evaluate().isNotEmpty) {
      await tester.ensureVisible(normal);
      await tester.tap(normal);
      await tester.pumpAndSettle();
    }
    final workflow = find.text('2 · Turnierstruktur');
    for (
      var attempt = 0;
      attempt < 8 && workflow.hitTestable().evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(ListView).last, const Offset(0, -400));
      await tester.pumpAndSettle();
    }
  }

  Future<void> openTournamentStructure(WidgetTester tester) async {
    final workflow = find.text('2 · Turnierstruktur');
    for (
      var attempt = 0;
      attempt < 8 && workflow.hitTestable().evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(ListView).last, const Offset(0, -400));
      await tester.pumpAndSettle();
    }
    if (find.byKey(const ValueKey('stage-type-field')).evaluate().isEmpty) {
      await tester.tap(workflow);
      await tester.pumpAndSettle();
    }
  }

  Future<void> revealPlayerGenerator(WidgetTester tester) async {
    final target = find.text('Teilnehmer erzeugen');
    for (
      var attempt = 0;
      attempt < 8 && target.hitTestable().evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(ListView).last, const Offset(0, -400));
      await tester.pumpAndSettle();
    }
  }

  Future<void> revealInCurrentForm(WidgetTester tester, Finder target) async {
    for (
      var attempt = 0;
      attempt < 12 && target.hitTestable().evaluate().isEmpty;
      attempt++
    ) {
      final rect = tester.getRect(target.first);
      final viewportHeight =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      final delta = rect.bottom < 0 || rect.top < 0 ? 400.0 : -400.0;
      if (rect.top < viewportHeight && rect.bottom > 0) break;
      await tester.drag(find.byType(ListView).last, Offset(0, delta));
      await tester.pumpAndSettle();
    }
  }

  Future<void> openReviewSection(WidgetTester tester) async {
    final review = find.text('3 · Zusammenfassung & Start');
    for (
      var attempt = 0;
      attempt < 12 && review.hitTestable().evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(ListView).last, const Offset(0, -400));
      await tester.pumpAndSettle();
    }
    if (find.text('Turnier anlegen').evaluate().isEmpty &&
        review.evaluate().isNotEmpty) {
      await tester.tap(review);
      await tester.pumpAndSettle();
    }
  }

  Future<void> pumpUntilRunPage(WidgetTester tester) async {
    final runPage = find.byType(TournamentRunPage);
    for (
      var attempt = 0;
      attempt < 20 && runPage.evaluate().isEmpty;
      attempt++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(milliseconds: 350));
    expect(
      runPage,
      findsOneWidget,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data)
          .whereType<String>()
          .join(' | '),
    );
  }

  Future<void> selectTournamentDashboard(WidgetTester tester) async {
    final selector = find.byWidgetPredicate(
      (widget) =>
          widget is DropdownButtonFormField &&
          widget.decoration.labelText == 'Turnieransicht',
    );
    if (selector.evaluate().isNotEmpty) {
      await tester.tap(selector);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Übersicht').last);
    } else {
      await tester.tap(find.widgetWithText(ChoiceChip, 'Übersicht').first);
    }
    await tester.pumpAndSettle();
  }

  Future<void> selectTournamentResults(WidgetTester tester) async {
    final selector = find.byWidgetPredicate(
      (widget) =>
          widget is DropdownButtonFormField &&
          widget.decoration.labelText == 'Turnieransicht',
    );
    if (selector.evaluate().isNotEmpty) {
      await tester.tap(selector);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Partien & Ergebnisse').last);
    } else {
      await tester.tap(
        find.widgetWithText(ChoiceChip, 'Partien & Ergebnisse').first,
      );
    }
    await tester.pumpAndSettle();
  }

  Future<void> openFullTournamentBracket(WidgetTester tester) async {
    final knockoutButton = find.text('KO Baum öffnen');
    final bracketButton = knockoutButton.evaluate().isNotEmpty
        ? knockoutButton
        : find.text('Vorschau nächste Phase');
    await tester.dragUntilVisible(
      bracketButton,
      find.byType(CustomScrollView).first,
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    await tester.tap(bracketButton);
    await tester.pumpAndSettle();
  }

  Future<void> enterMatchResult(
    WidgetTester tester, {
    required String homePlayer,
    required String awayPlayer,
    required String homeLegs,
    required String awayLegs,
  }) async {
    final matchTile = find.byWidgetPredicate(
      (widget) =>
          widget is MatchResultTile &&
          widget.match.homePlayer?.name == homePlayer &&
          widget.match.awayPlayer?.name == awayPlayer,
    );
    final resultButton = find.descendant(
      of: matchTile,
      matching: find.byTooltip('Ergebnis eingeben'),
    );
    await tester.ensureVisible(resultButton);
    await tester.tap(resultButton);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('home-legs-field')),
      homeLegs,
    );
    await tester.enterText(
      find.byKey(const ValueKey('away-legs-field')),
      awayLegs,
    );
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
  }

  Future<void> selectTournamentStage(
    WidgetTester tester,
    String stageName,
  ) async {
    final selector = find.byWidgetPredicate(
      (widget) =>
          widget is DropdownButtonFormField &&
          widget.decoration.labelText == 'Phase',
    );
    if (selector.evaluate().isNotEmpty) {
      await tester.tap(selector);
      await tester.pumpAndSettle();
      await tester.tap(find.text(stageName).last);
    } else {
      await tester.tap(find.text(stageName).last);
    }
    await tester.pumpAndSettle();
  }

  testWidgets('creates a knockout-only tournament', (tester) async {
    await tester.pumpWidget(const DartTournamentApp());

    await openTournamentCreation(tester);

    await tester.enterText(
      find.widgetWithText(TextField, 'Anzahl Teilnehmende'),
      '4',
    );
    await revealPlayerGenerator(tester);
    await tester.tap(find.text('Teilnehmer erzeugen'));
    await tester.pumpAndSettle();
    await openTournamentStructure(tester);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('stage-type-field')),
      500,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('stage-type-field')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('KO-Phase').last);
    await tester.pumpAndSettle();

    expect(find.text('Start mit allen Teilnehmern'), findsOneWidget);
    expect(find.text('4 Weiter'), findsOneWidget);
    expect(find.text('4er Feld'), findsOneWidget);
    expect(find.text('Turnierbaum-Vorschau'), findsOneWidget);
    await _expectRandomSeedingOption(tester);
    expect(find.text('Cross seeded'), findsNothing);

    await tester.ensureVisible(find.byTooltip('Phase hinzufügen'));
    await tester.pumpAndSettle();
    final saveStageButton = find.byKey(const ValueKey('save-stage-button'));
    await tester.ensureVisible(saveStageButton);
    await tester.tap(saveStageButton);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('1 Phasen im Turnier'),
      500,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    expect(find.text('1 Phasen im Turnier'), findsOneWidget);

    await tester.tap(find.byTooltip('Phase bearbeiten'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('stage-name-field'), skipOffstage: false),
      findsNothing,
    );
    await tester.ensureVisible(
      find.byTooltip('Phase speichern', skipOffstage: false),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Phase speichern'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('KO-Phase 1'),
      500,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    expect(find.text('KO-Phase 1'), findsOneWidget);

    await openReviewSection(tester);
    await revealInCurrentForm(tester, find.text('Turnier anlegen'));
    await tester.tap(find.widgetWithText(FilledButton, 'Turnier anlegen'));
    await pumpUntilRunPage(tester);

    expect(find.byType(TournamentRunPage), findsOneWidget);
    expect(find.text('Neues Turnier (Normales Turnier)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('group stage defaults qualifiers to half of the participants', (
    tester,
  ) async {
    await tester.pumpWidget(const DartTournamentApp());

    await openTournamentCreation(tester);
    await tester.enterText(
      find.widgetWithText(TextField, 'Anzahl Teilnehmende'),
      '10',
    );
    await revealPlayerGenerator(tester);
    await tester.tap(find.text('Teilnehmer erzeugen'));
    await tester.pumpAndSettle();
    await openTournamentStructure(tester);

    final qualifierField = find.byKey(
      const ValueKey('group-qualifier-count-field'),
      skipOffstage: false,
    );
    await tester.scrollUntilVisible(
      qualifierField,
      400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(qualifierField).controller!.text, '5');
    expect(tester.takeException(), isNull);
  });

  testWidgets('offers double and triple knockout formats', (tester) async {
    await tester.pumpWidget(const DartTournamentApp());

    await openTournamentCreation(tester);

    await tester.enterText(
      find.widgetWithText(TextField, 'Anzahl Teilnehmende'),
      '6',
    );
    await revealPlayerGenerator(tester);
    await tester.tap(find.text('Teilnehmer erzeugen'));
    await tester.pumpAndSettle();
    await openTournamentStructure(tester);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('stage-type-field')),
      500,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('stage-type-field')));
    await tester.pumpAndSettle();
    expect(find.text('Doppel-KO-Phase'), findsWidgets);
    expect(find.text('Triple-KO-Phase'), findsWidgets);
    await tester.tap(find.text('Doppel-KO-Phase').last);
    await tester.pumpAndSettle();

    await _expectRandomSeedingOption(tester);
    expect(find.text('Cross seeded'), findsNothing);
    expect(find.text('Halbfinale'), findsWidgets);
    expect(find.text('Losers Bracket'), findsOneWidget);
    expect(find.text('Finale'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('stage-type-field')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Triple-KO-Phase').last);
    await tester.pumpAndSettle();

    await _expectRandomSeedingOption(tester);
    expect(find.text('Cross seeded'), findsNothing);
    expect(find.textContaining('automatisch gesetzt'), findsWidgets);
    expect(find.text('1 Niederlage Bracket'), findsOneWidget);
    expect(find.text('2 Niederlagen Bracket'), findsOneWidget);
    expect(find.text('Finale'), findsWidgets);
    expect(find.text('Halbfinale'), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('triple-preview-loss-level-0')),
      500,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('triple-preview-loss-level-0')));
    await tester.pumpAndSettle();
    expect(find.text('Halbfinale'), findsWidgets);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('triple-preview-loss-level-1')),
      500,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('triple-preview-loss-level-1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Verlierer Spiel'), findsWidgets);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('stage-type-field')),
      500,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stage-type-field')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gruppenphase').last);
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('group-play-type-field'), skipOffstage: false),
      findsNothing,
    );
    expect(find.text('Doppel-KO in der Gruppe'), findsNothing);
    expect(find.text('Triple-KO in der Gruppe'), findsNothing);
  });

  testWidgets('double knockout run starts with round one title', (
    tester,
  ) async {
    final players = List.generate(
      8,
      (index) => TournamentPlayer.generated(index + 1),
    );
    final tournament = CreatedTournament(
      name: 'Doppel-KO Test',
      players: players,
      stages: const [
        TournamentStage(
          name: 'Doppel-K.-o.',
          type: 'double_knockout',
          knockoutParticipantCount: 8,
          knockoutBracketSize: 8,
        ),
      ],
      runStages: [
        KnockoutTournamentRunStage(
          name: 'Doppel-K.-o.',
          eliminationLossLimit: 2,
          rounds: [
            [
              GroupMatch(
                homePlayer: players[0],
                awayPlayer: players[7],
                round: 1,
                label: 'Winners Runde 1',
              ),
              GroupMatch(
                homePlayer: players[1],
                awayPlayer: players[6],
                round: 1,
                label: 'Winners Runde 1',
              ),
            ],
            [
              GroupMatch(round: 2, label: 'Winners Runde 2'),
              GroupMatch(round: 2, label: 'Losers Runde 1'),
            ],
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(home: TournamentRunPage(tournament: tournament)),
    );
    await tester.pumpAndSettle();
    await selectTournamentDashboard(tester);

    expect(find.byType(TournamentRunPage), findsOneWidget);
    expect(find.text('Turnieransicht'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('KO bracket refreshes scores and qualifiers after editing', (
    tester,
  ) async {
    final players = [
      for (var index = 1; index <= 4; index++)
        TournamentPlayer.generated(index),
    ];
    final firstMatch = GroupMatch(
      homePlayer: players[0],
      awayPlayer: players[1],
      round: 1,
    );
    final tournament = CreatedTournament(
      name: 'KO Ergebnis-Aktualisierung',
      players: players,
      stages: const [
        TournamentStage(
          name: 'KO',
          type: 'single_knockout',
          knockoutParticipantCount: 4,
        ),
      ],
      runStages: [
        KnockoutTournamentRunStage(
          name: 'KO',
          rounds: [
            [
              firstMatch,
              GroupMatch(
                homePlayer: players[2],
                awayPlayer: players[3],
                round: 1,
              ),
            ],
            [GroupMatch(round: 2)],
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(home: TournamentRunPage(tournament: tournament)),
    );
    await tester.pumpAndSettle();
    await selectTournamentResults(tester);
    await openFullTournamentBracket(tester);

    final firstBracketMatch = find.byKey(
      const ValueKey('knockout-match-card-1'),
    );
    final editResult = find.descendant(
      of: firstBracketMatch,
      matching: find.byTooltip('Ergebnis'),
    );
    await tester.ensureVisible(editResult);
    await tester.tap(editResult);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('home-legs-field')), '2');
    await tester.enterText(find.byKey(const ValueKey('away-legs-field')), '0');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();

    final stage = tournament.runStages.single as KnockoutTournamentRunStage;
    expect(firstMatch.homeLegs, 2);
    expect(stage.rounds.last.single.homePlayer, players[0]);
    expect(
      find.descendant(of: firstBracketMatch, matching: find.text('2')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('knockout-match-card-3')),
        matching: find.text(players[0].name),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('resetting a group stage removes generated deciders', (
    tester,
  ) async {
    final players = [
      for (var index = 1; index <= 3; index++)
        TournamentPlayer.generated(index),
    ];
    final matches = [
      for (var home = 0; home < players.length; home++)
        for (var away = home + 1; away < players.length; away++)
          GroupMatch(
            homePlayer: players[home],
            awayPlayer: players[away],
            round: 1,
            homeLegs: 1,
            awayLegs: 1,
          ),
    ];
    final group = TournamentGroup(
      name: 'Gruppe A',
      playType: 'round_robin',
      players: players,
      matches: matches,
    );
    final tournament = CreatedTournament(
      name: 'Gruppen-Decider zurücksetzen',
      players: players,
      stages: const [
        TournamentStage(
          name: 'Gruppen',
          type: 'groups',
          groupSizes: [3],
          qualifiedParticipantCount: 2,
        ),
      ],
      runStages: [
        GroupTournamentRunStage(
          name: 'Gruppen',
          groupPlayType: 'round_robin',
          allowTieBreakDeciders: true,
          groups: [group],
          qualificationPlan: const QualificationPlan(
            totalQualifiers: 2,
            fixedPerGroup: 2,
            extraCount: 0,
            extraRank: 0,
            eligibleGroupSize: null,
            extraGroups: [],
            fixedByGroup: [2],
          ),
          tieBreakers: const ['points', 'legDifference', 'legsFor'],
        ),
      ],
    );
    matches.first.bestPerformances = const [
      BestPerformance(
        type: BestPerformanceType.score180,
        playerName: 'Teilnehmer 1',
        participantId: 'generated-1',
        value: 180,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(home: TournamentRunPage(tournament: tournament)),
    );
    await tester.pumpAndSettle();
    expect(group.matches.where((match) => match.isDecider), isEmpty);
    await selectTournamentResults(tester);
    await tester.tap(
      find.byKey(const ValueKey('tournament-stage-actions-menu')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Phase abschließen'));
    await tester.tap(find.text('Phase abschließen'));
    await tester.pumpAndSettle();
    expect(find.text('Gleichstand an der Weiterkommensgrenze'), findsOneWidget);
    expect(find.textContaining('Punkte'), findsWidgets);
    expect(find.textContaining('Ergebnisse:'), findsWidgets);
    await tester.tap(
      find.byKey(const ValueKey('qualification-tie-round-robin')),
    );
    await tester.pumpAndSettle();
    expect(group.matches.where((match) => match.isDecider), isNotEmpty);
    await tester.tap(find.text('Verstanden'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('tournament-stage-actions-menu')),
    );
    await tester.tap(
      find.byKey(const ValueKey('tournament-stage-actions-menu')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Phase zurücksetzen'));
    await tester.tap(find.text('Phase zurücksetzen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zurücksetzen'));
    await tester.pumpAndSettle();

    expect(group.matches.where((match) => match.isDecider), isEmpty);
    expect(matches.every((match) => !match.hasResult), isTrue);
    expect(matches.first.bestPerformances, hasLength(1));
    expect(
      (tournament.runStages.single as GroupTournamentRunStage)
          .tieResolutionMode,
      isNull,
    );
    expect(tournament.qualificationDecisionLog, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reopening a group stage asks for tie resolution again', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final players = [
      for (var index = 1; index <= 3; index++)
        TournamentPlayer.generated(index),
    ];
    final matches = [
      for (var home = 0; home < players.length; home++)
        for (var away = home + 1; away < players.length; away++)
          GroupMatch(
            homePlayer: players[home],
            awayPlayer: players[away],
            round: 1,
            homeLegs: 1,
            awayLegs: 1,
          ),
    ];
    final group = TournamentGroup(
      name: 'Gruppe A',
      playType: 'round_robin',
      players: players,
      matches: matches,
      tieResolutionSeed: 17,
    );
    final tournament = CreatedTournament(
      name: 'Gruppenphase erneut entscheiden',
      players: players,
      stages: const [
        TournamentStage(
          name: 'Gruppen',
          type: 'groups',
          groupSizes: [3],
          qualifiedParticipantCount: 2,
        ),
        TournamentStage(
          name: 'Gruppen 2',
          type: 'groups',
          groupSizes: [3],
          qualifiedParticipantCount: 1,
        ),
      ],
      runStages: [
        GroupTournamentRunStage(
          name: 'Gruppen',
          groupPlayType: 'round_robin',
          groups: [group],
          qualificationPlan: const QualificationPlan(
            totalQualifiers: 2,
            fixedPerGroup: 2,
            extraCount: 0,
            extraRank: 0,
            eligibleGroupSize: null,
            extraGroups: [],
            fixedByGroup: [2],
          ),
          tieBreakers: const ['points', 'legDifference', 'legsFor'],
          tieResolutionMode: 'random',
        ),
        GroupTournamentRunStage(
          name: 'Gruppen 2',
          groupPlayType: 'round_robin',
          groups: [
            TournamentGroup(
              name: 'Gruppe B',
              playType: 'round_robin',
              players: players,
              matches: [
                for (var home = 0; home < players.length; home++)
                  for (var away = home + 1; away < players.length; away++)
                    GroupMatch(
                      homePlayer: players[home],
                      awayPlayer: players[away],
                      round: 1,
                    ),
              ],
            ),
          ],
          qualificationPlan: const QualificationPlan(
            totalQualifiers: 1,
            fixedPerGroup: 1,
            extraCount: 0,
            extraRank: 0,
            eligibleGroupSize: null,
            extraGroups: [],
            fixedByGroup: [1],
          ),
          tieBreakers: const ['points', 'legDifference', 'legsFor'],
        ),
      ],
      activeStageIndex: 1,
      completedStageIndexes: {0},
      directorModeEnabled: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TournamentRunPage(
          tournament: tournament,
          runController: _ImmediateRunController(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('tournament-stage-actions-menu')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vorherige Phase wieder öffnen'));
    await tester.pumpAndSettle();

    expect(group.tieResolutionSeed, 0);
    expect(
      (tournament.runStages.first as GroupTournamentRunStage).tieResolutionMode,
      isNull,
    );
    await tester.tap(
      find.byKey(const ValueKey('tournament-stage-actions-menu')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Phase abschließen'));
    await tester.tap(find.text('Phase abschließen').last);
    await tester.pumpAndSettle();

    expect(find.text('Gleichstand an der Weiterkommensgrenze'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('qualification-tie-manual')));
    await tester.pumpAndSettle();
    expect(find.text('Gleichstand manuell entscheiden'), findsOneWidget);
    await tester.tap(find.byTooltip('Nach unten').first);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('qualification-tie-manual-confirm')),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(
      (tournament.runStages.first as GroupTournamentRunStage).tieResolutionMode,
      'manual',
    );
    expect(find.text('Manuelle Auswahl bestätigt'), findsOneWidget);
    expect(find.textContaining('— qualifiziert'), findsNWidgets(2));
    expect(find.textContaining('— nicht qualifiziert'), findsOneWidget);
    await tester.tap(find.text('Bestätigen und fortfahren'));
    await tester.pumpAndSettle();
    final manualRecord = tournament.qualificationDecisionLog.singleWhere(
      (record) => record.action == 'manual',
    );
    expect(manualRecord.resolvedOrder, hasLength(3));
    expect(
      manualRecord.resolvedOrder,
      isNot([
        for (final participant in manualRecord.participants)
          participant.playerId,
      ]),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('ties entirely inside the qualifying block need no decider', (
    tester,
  ) async {
    final players = [
      for (var index = 1; index <= 4; index++)
        TournamentPlayer.generated(index),
    ];
    final results = <(int, int, int, int)>[
      (0, 1, 2, 2),
      (0, 2, 2, 0),
      (0, 3, 2, 0),
      (1, 2, 2, 0),
      (1, 3, 2, 0),
      (2, 3, 2, 0),
    ];
    final matches = [
      for (final (home, away, homeLegs, awayLegs) in results)
        GroupMatch(
          homePlayer: players[home],
          awayPlayer: players[away],
          round: 1,
          homeLegs: homeLegs,
          awayLegs: awayLegs,
        ),
    ];
    final group = TournamentGroup(
      name: 'Gruppe A',
      playType: 'round_robin',
      players: players,
      matches: matches,
    );
    final tournament = CreatedTournament(
      name: 'Qualifikationsinterne Gleichstände',
      players: players,
      stages: const [
        TournamentStage(
          name: 'Gruppen',
          type: 'groups',
          groupSizes: [4],
          qualifiedParticipantCount: 3,
        ),
      ],
      runStages: [
        GroupTournamentRunStage(
          name: 'Gruppen',
          groupPlayType: 'round_robin',
          allowTieBreakDeciders: true,
          groups: [group],
          qualificationPlan: const QualificationPlan(
            totalQualifiers: 3,
            fixedPerGroup: 3,
            extraCount: 0,
            extraRank: 0,
            eligibleGroupSize: null,
            extraGroups: [],
            fixedByGroup: [3],
          ),
          tieBreakers: const ['points', 'legDifference', 'legsFor'],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(home: TournamentRunPage(tournament: tournament)),
    );
    await tester.pumpAndSettle();
    await selectTournamentResults(tester);
    await tester.tap(
      find.byKey(const ValueKey('tournament-stage-actions-menu')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Phase abschließen'));
    await tester.tap(find.text('Phase abschließen'));
    await tester.pumpAndSettle();

    expect(find.text('Gleichstand an der Weiterkommensgrenze'), findsNothing);
    expect(group.matches.where((match) => match.isDecider), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('random tie choice shows selected players before continuing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final players = [
      for (var index = 1; index <= 3; index++)
        TournamentPlayer.generated(index),
    ];
    final group = TournamentGroup(
      name: 'Gruppe A',
      playType: 'round_robin',
      players: players,
      matches: [
        for (var home = 0; home < players.length; home++)
          for (var away = home + 1; away < players.length; away++)
            GroupMatch(
              homePlayer: players[home],
              awayPlayer: players[away],
              round: 1,
              homeLegs: 1,
              awayLegs: 1,
            ),
      ],
    );
    final tournament = CreatedTournament(
      name: 'Zufallsentscheid bestätigen',
      players: players,
      stages: const [
        TournamentStage(
          name: 'Gruppen',
          type: 'groups',
          groupSizes: [3],
          qualifiedParticipantCount: 2,
        ),
      ],
      runStages: [
        GroupTournamentRunStage(
          name: 'Gruppen',
          groupPlayType: 'round_robin',
          groups: [group],
          qualificationPlan: const QualificationPlan(
            totalQualifiers: 2,
            fixedPerGroup: 2,
            extraCount: 0,
            extraRank: 0,
            eligibleGroupSize: null,
            extraGroups: [],
            fixedByGroup: [2],
          ),
          tieBreakers: const ['points', 'legDifference', 'legsFor'],
        ),
      ],
      directorModeEnabled: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TournamentRunPage(
          tournament: tournament,
          runController: _ImmediateRunController(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('tournament-stage-actions-menu')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Phase abschließen'));
    await tester.tap(find.text('Phase abschließen').last);
    await tester.pumpAndSettle();
    expect(find.text('Gleichstand an der Weiterkommensgrenze'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('qualification-tie-random')));
    await tester.pumpAndSettle();

    expect(find.text('Zufallsentscheid abgeschlossen'), findsOneWidget);
    expect(find.textContaining('qualifiziert'), findsWidgets);
    final record = tournament.qualificationDecisionLog.single;
    expect(record.action, 'random');
    expect(record.resolvedOrder, hasLength(3));
    for (final participant in record.participants) {
      expect(find.textContaining(participant.playerName), findsWidgets);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Swiss tie decider choice schedules matches without completing the phase',
    (tester) async {
      final players = [
        for (var index = 1; index <= 3; index++)
          TournamentPlayer.generated(index),
      ];
      final matches = [
        for (var home = 0; home < players.length; home++)
          for (var away = home + 1; away < players.length; away++)
            GroupMatch(
              homePlayer: players[home],
              awayPlayer: players[away],
              round: 1,
              homeLegs: 1,
              awayLegs: 1,
            ),
      ];
      final group = TournamentGroup(
        name: 'Swiss-Gruppe',
        playType: 'swiss',
        players: players,
        matches: matches,
      );
      final stage = GroupTournamentRunStage(
        name: 'Swiss',
        groupPlayType: 'swiss',
        groups: [group],
        qualificationPlan: const QualificationPlan(
          totalQualifiers: 2,
          fixedPerGroup: 2,
          extraCount: 0,
          extraRank: 0,
          eligibleGroupSize: null,
          extraGroups: [],
          fixedByGroup: [2],
        ),
        tieBreakers: const ['points', 'legDifference', 'legsFor'],
      );
      final tournament = CreatedTournament(
        name: 'Swiss-Stechen',
        players: players,
        stages: const [
          TournamentStage(
            name: 'Swiss',
            type: 'swiss',
            groupSizes: [3],
            qualifiedParticipantCount: 2,
          ),
        ],
        runStages: [stage],
      );

      await tester.pumpWidget(
        MaterialApp(home: TournamentRunPage(tournament: tournament)),
      );
      await tester.pumpAndSettle();
      await selectTournamentResults(tester);
      await tester.tap(
        find.byKey(const ValueKey('tournament-stage-actions-menu')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Phase abschließen'));
      await tester.tap(find.text('Phase abschließen'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('qualification-tie-round-robin')),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(group.matches.where((match) => match.isDecider), hasLength(3));
      expect(
        (tournament.runStages.single as GroupTournamentRunStage)
            .tieResolutionMode,
        'decider',
      );
      expect(tournament.completedStageIndexes, isEmpty);
    },
  );

  testWidgets('terminal qualification playoffs offer a KO final', (
    tester,
  ) async {
    final players = [
      for (var index = 1; index <= 4; index++)
        TournamentPlayer.generated(index),
    ];
    final matches = [
      for (var home = 0; home < players.length; home++)
        for (var away = home + 1; away < players.length; away++)
          GroupMatch(
            homePlayer: players[home],
            awayPlayer: players[away],
            round: 1,
            homeLegs: home < away ? 2 : 0,
            awayLegs: home < away ? 0 : 2,
          ),
    ];
    final group = TournamentGroup(
      name: 'Gruppe A',
      playType: 'round_robin',
      players: players,
      matches: matches,
    );
    final tournament = CreatedTournament(
      name: 'Playoffs ohne Folgephase',
      players: players,
      stages: const [
        TournamentStage(
          name: 'Gruppen',
          type: 'groups',
          groupSizes: [4],
          qualifiedParticipantCount: 2,
        ),
      ],
      runStages: [
        GroupTournamentRunStage(
          name: 'Gruppen',
          groupPlayType: 'round_robin',
          groups: [group],
          qualificationPlan: const QualificationPlan(
            totalQualifiers: 2,
            fixedPerGroup: 1,
            extraCount: 0,
            extraRank: 0,
            eligibleGroupSize: null,
            extraGroups: [],
            fixedByGroup: [1],
            placeStatuses: {
              '1:2': QualificationPlaceStatus.playoff,
              '1:3': QualificationPlaceStatus.playoff,
            },
          ),
          tieBreakers: const ['points'],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(home: TournamentRunPage(tournament: tournament)),
    );
    await tester.pumpAndSettle();
    await selectTournamentResults(tester);
    await tester.tap(
      find.byKey(const ValueKey('tournament-stage-actions-menu')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Phase abschließen'));
    await tester.tap(find.text('Phase abschließen'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('qualification-playoff-missing-final-dialog')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('qualification-playoff-add-final')),
    );
    await tester.pumpAndSettle();

    expect(tournament.stages.map((stage) => stage.type), [
      'groups',
      'qualification_playoff',
      'single_knockout',
    ]);
    expect(tournament.runStages, hasLength(3));
    expect(tournament.finishedAt, isNull);
    expect(tournament.completedStageIndexes, contains(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('double knockout with many byes accepts first results', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final players = List.generate(
      10,
      (index) => TournamentPlayer.generated(index + 1),
    );
    final tournament = CreatedTournament(
      name: 'Doppel-KO Freilose',
      players: players,
      stages: const [
        TournamentStage(
          name: 'Doppel-K.-o.',
          type: 'double_knockout',
          knockoutParticipantCount: 10,
          knockoutBracketSize: 16,
        ),
      ],
      runStages: [
        KnockoutTournamentRunStage(
          name: 'Doppel-K.-o.',
          eliminationLossLimit: 2,
          rounds: [
            [
              for (var index = 0; index < 6; index++)
                GroupMatch(
                  homePlayer: players[index],
                  round: 1,
                  allowsBye: true,
                  label: 'Automatisch gesetzt',
                ),
              GroupMatch(
                homePlayer: players[6],
                awayPlayer: players[9],
                round: 1,
                allowsBye: true,
                label: 'Winners Runde 1',
              ),
              GroupMatch(
                homePlayer: players[7],
                awayPlayer: players[8],
                round: 1,
                allowsBye: true,
                label: 'Winners Runde 1',
              ),
            ],
            [
              for (var index = 0; index < 4; index++)
                GroupMatch(round: 2, label: 'Winners Runde 2'),
              for (var index = 0; index < 4; index++)
                GroupMatch(
                  round: 2,
                  label: 'Losers Runde 1',
                  homePlayer: index == 0 ? players[6] : null,
                  awayPlayer: index == 0 ? players[6] : null,
                  homeLegs: index == 0 ? 2 : null,
                  awayLegs: index == 0 ? 1 : null,
                ),
            ],
            [
              for (var index = 0; index < 4; index++)
                GroupMatch(round: 3, label: 'Losers Runde 2'),
            ],
            [
              for (var index = 0; index < 2; index++)
                GroupMatch(round: 4, label: 'Winners Runde 3'),
            ],
            [
              for (var index = 0; index < 2; index++)
                GroupMatch(round: 5, label: 'Losers Runde 3'),
            ],
            [GroupMatch(round: 6, label: 'Losers Runde 4')],
            [GroupMatch(round: 7, label: 'Winners Runde 4')],
            [GroupMatch(round: 8, label: 'Losers Runde 5')],
            [GroupMatch(round: 9, label: 'Grand Final')],
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(home: TournamentRunPage(tournament: tournament)),
    );
    await tester.pumpAndSettle();
    await selectTournamentResults(tester);

    await enterMatchResult(
      tester,
      homePlayer: 'Teilnehmer 7',
      awayPlayer: 'Teilnehmer 10',
      homeLegs: '2',
      awayLegs: '0',
    );
    await enterMatchResult(
      tester,
      homePlayer: 'Teilnehmer 8',
      awayPlayer: 'Teilnehmer 9',
      homeLegs: '2',
      awayLegs: '0',
    );

    await openFullTournamentBracket(tester);
    expect(find.textContaining('· Turnierbaum'), findsOneWidget);
    expect(find.byTooltip('Zurück zu Partien & Ergebnisse'), findsOneWidget);
    expect(find.text('Teilnehmer 8'), findsWidgets);
    expect(find.text('Teilnehmer 9'), findsWidgets);
    expect(find.text('Teilnehmer 10'), findsWidgets);

    final runStage = tournament.runStages.first as KnockoutTournamentRunStage;
    final firstLosersMatches = runStage.rounds
        .expand((round) => round)
        .where((match) => match.label == 'Losers Runde 1')
        .toList();
    expect(firstLosersMatches, hasLength(4));
    final firstLosersMatch = firstLosersMatches[0];
    expect(firstLosersMatch.homePlayer, players[9]);
    expect(firstLosersMatch.awayPlayer, isNull);
    expect(firstLosersMatch.homeLegs, isNull);
    expect(firstLosersMatch.awayLegs, isNull);
    final secondLosersMatch = firstLosersMatches[1];
    expect(secondLosersMatch.homePlayer, isNull);
    expect(secondLosersMatch.awayPlayer, isNull);
    final thirdLosersMatch = firstLosersMatches[2];
    expect(thirdLosersMatch.homePlayer, players[8]);
    expect(thirdLosersMatch.awayPlayer, isNull);
    final fourthLosersMatch = firstLosersMatches[3];
    expect(fourthLosersMatch.homePlayer, isNull);
    expect(fourthLosersMatch.awayPlayer, isNull);
  });

  testWidgets('repairs old malformed double knockout losers bracket', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final players = List.generate(
      10,
      (index) => TournamentPlayer.generated(index + 1),
    );
    final tournament = CreatedTournament(
      name: 'Altes Doppel-KO',
      players: players,
      stages: const [
        TournamentStage(
          name: 'Doppel-K.-o.',
          type: 'double_knockout',
          knockoutParticipantCount: 10,
          knockoutBracketSize: 16,
        ),
      ],
      runStages: [
        KnockoutTournamentRunStage(
          name: 'Doppel-K.-o.',
          eliminationLossLimit: 2,
          rounds: [
            [
              for (var index = 0; index < 6; index++)
                GroupMatch(
                  homePlayer: players[index],
                  round: 1,
                  allowsBye: true,
                  label: 'Automatisch gesetzt',
                ),
              GroupMatch(
                homePlayer: players[6],
                awayPlayer: players[9],
                round: 1,
                allowsBye: true,
                label: 'Winners Runde 1',
              ),
              GroupMatch(
                homePlayer: players[7],
                awayPlayer: players[8],
                round: 1,
                allowsBye: true,
                label: 'Winners Runde 1',
              ),
            ],
            [
              for (var index = 0; index < 4; index++)
                GroupMatch(round: 2, label: 'Winners Runde 2'),
              GroupMatch(round: 2, label: 'Losers Runde 1'),
              GroupMatch(round: 2, label: 'Losers Runde 2'),
              GroupMatch(round: 2, label: 'Losers Runde 3'),
              GroupMatch(round: 2, label: 'Losers Runde 4'),
            ],
            [GroupMatch(round: 3, label: 'Losers Runde 5')],
            [GroupMatch(round: 4, label: 'Losers Runde 6')],
            [GroupMatch(round: 5, label: 'Losers Runde 7')],
            [GroupMatch(round: 6, label: 'Losers Runde 8')],
            [GroupMatch(round: 7, label: 'Losers Runde 9')],
            [GroupMatch(round: 8, label: 'Grand Final')],
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(home: TournamentRunPage(tournament: tournament)),
    );
    await tester.pumpAndSettle();
    await selectTournamentResults(tester);

    expect(find.text('Losers Runde 9'), findsNothing);
    expect(find.byType(TournamentRunPage), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Ergebnis eingeben').first);
    await tester.tap(find.byTooltip('Ergebnis eingeben').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('home-legs-field')), '2');
    await tester.enterText(find.byKey(const ValueKey('away-legs-field')), '0');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();

    await openFullTournamentBracket(tester);
    expect(find.textContaining('· Turnierbaum'), findsOneWidget);
  });

  testWidgets('triple knockout run shows separate loss brackets', (
    tester,
  ) async {
    final players = List.generate(
      4,
      (index) => TournamentPlayer.generated(index + 1),
    );
    final tournament = CreatedTournament(
      name: 'Triple-KO Test',
      players: players,
      stages: const [
        TournamentStage(
          name: 'Triple-K.-o.',
          type: 'triple_knockout',
          knockoutParticipantCount: 4,
          knockoutBracketSize: 4,
        ),
      ],
      runStages: [
        KnockoutTournamentRunStage(
          name: 'Triple-K.-o.',
          eliminationLossLimit: 3,
          rounds: [
            [
              GroupMatch(
                homePlayer: players[0],
                awayPlayer: players[3],
                round: 1,
                label: '0 Niederlagen Runde 1',
              ),
              GroupMatch(
                homePlayer: players[1],
                awayPlayer: players[2],
                round: 1,
                label: '0 Niederlagen Runde 1',
              ),
            ],
            [GroupMatch(round: 2, label: '1 Niederlage Runde 1')],
            [GroupMatch(round: 3, label: '2 Niederlagen Runde 1')],
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(home: TournamentRunPage(tournament: tournament)),
    );
    await tester.pumpAndSettle();
    await selectTournamentDashboard(tester);

    expect(find.byType(TournamentRunPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('triple knockout with many byes accepts first results', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final players = List.generate(
      10,
      (index) => TournamentPlayer.generated(index + 1),
    );
    final tournament = CreatedTournament(
      name: 'Triple-KO Freilose',
      players: players,
      stages: const [
        TournamentStage(
          name: 'Triple-K.-o.',
          type: 'triple_knockout',
          knockoutParticipantCount: 10,
          knockoutBracketSize: 16,
        ),
      ],
      runStages: [
        KnockoutTournamentRunStage(
          name: 'Triple-K.-o.',
          eliminationLossLimit: 3,
          rounds: [
            [
              for (var index = 0; index < 6; index++)
                GroupMatch(
                  homePlayer: players[index],
                  round: 1,
                  allowsBye: true,
                  label: 'Automatisch gesetzt',
                ),
              GroupMatch(
                homePlayer: players[6],
                awayPlayer: players[9],
                round: 1,
                allowsBye: true,
                label: '0 Niederlagen Runde 1',
              ),
              GroupMatch(
                homePlayer: players[7],
                awayPlayer: players[8],
                round: 1,
                allowsBye: true,
                label: '0 Niederlagen Runde 1',
              ),
            ],
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(home: TournamentRunPage(tournament: tournament)),
    );
    await tester.pumpAndSettle();
    await selectTournamentResults(tester);

    await enterMatchResult(
      tester,
      homePlayer: 'Teilnehmer 7',
      awayPlayer: 'Teilnehmer 10',
      homeLegs: '2',
      awayLegs: '0',
    );
    await enterMatchResult(
      tester,
      homePlayer: 'Teilnehmer 8',
      awayPlayer: 'Teilnehmer 9',
      homeLegs: '2',
      awayLegs: '1',
    );

    await openFullTournamentBracket(tester);
    expect(find.textContaining('· Turnierbaum'), findsOneWidget);
    expect(find.byTooltip('Zurück zu Partien & Ergebnisse'), findsOneWidget);
    expect(find.byType(TournamentRunPage), findsOneWidget);
    expect(find.text('Teilnehmer 8'), findsWidgets);
    expect(find.text('Teilnehmer 7'), findsWidgets);

    final runStage = tournament.runStages.first as KnockoutTournamentRunStage;
    expect(
      runStage.rounds
          .expand((round) => round)
          .where((match) => match.label == '1 Niederlage Runde 1'),
      hasLength(4),
    );
    expect(
      runStage.rounds
          .expand((round) => round)
          .where((match) => match.label == '2 Niederlagen Runde 1'),
      hasLength(2),
    );
    expect(
      runStage.rounds
          .expand((round) => round)
          .where((match) => match.label == 'Triple-KO Finalrunde'),
      hasLength(1),
    );

    final firstLossRound = runStage.rounds
        .expand((round) => round)
        .where((match) => match.label == '1 Niederlage Runde 1')
        .toList();
    final droppedPlayers = firstLossRound
        .expand((match) => [match.homePlayer, match.awayPlayer])
        .whereType<TournamentPlayer>()
        .toSet();
    expect(droppedPlayers, {players[9], players[8]});
    final realMatch = firstLossRound.singleWhere((match) => match.hasPlayers);
    expect(
      {realMatch.homePlayer, realMatch.awayPlayer},
      {players[9], players[8]},
    );
    expect(realMatch.hasResult, isFalse);
  });

  testWidgets('sets round robin repeats per group', (tester) async {
    await tester.pumpWidget(const DartTournamentApp());

    await openTournamentCreation(tester);

    await tester.enterText(
      find.widgetWithText(TextField, 'Anzahl Teilnehmende'),
      '6',
    );
    await revealPlayerGenerator(tester);
    await tester.tap(find.text('Teilnehmer erzeugen'));
    await tester.pumpAndSettle();
    await openTournamentStructure(tester);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('group-count-field')),
      400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('group-count-field')),
      '2',
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(
        const ValueKey('round-robin-repeat-plus-2'),
        skipOffstage: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('round-robin-repeat-plus-2')));
    await tester.pumpAndSettle();

    expect(find.text('Begegnungen pro Paar'), findsNothing);
    expect(find.text('2x'), findsOneWidget);
    expect(find.text('9 Begegnungen in dieser Phase'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byTooltip('Phase hinzufügen'),
      -400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Phase hinzufügen'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('1 Phasen im Turnier'),
      400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    expect(find.text('1 Phasen im Turnier'), findsOneWidget);
    expect(
      find.textContaining('Begegnungen: Gruppe A 1x, Gruppe B 2x'),
      findsOneWidget,
    );
  });

  testWidgets('creates deciders for tied best-of group candidates', (
    tester,
  ) async {
    final players = List.generate(
      10,
      (index) => TournamentPlayer.generated(index + 1),
    );
    final groups = [
      for (var groupIndex = 0; groupIndex < 5; groupIndex++)
        TournamentGroup(
          name: groupLabel(groupIndex + 1),
          playType: 'round_robin',
          players: [players[groupIndex * 2], players[groupIndex * 2 + 1]],
          matches: [
            GroupMatch(
              homePlayer: players[groupIndex * 2],
              awayPlayer: players[groupIndex * 2 + 1],
              homeLegs: 2,
              awayLegs: 1,
              round: 1,
            ),
          ],
        ),
    ];
    final tournament = CreatedTournament(
      name: 'Beste-N Decider Test',
      players: players,
      stages: const [
        TournamentStage(
          name: 'Gruppenphase',
          type: 'groups',
          groupSizes: [2, 2, 2, 2, 2],
          qualifiedParticipantCount: 8,
        ),
      ],
      runStages: [
        GroupTournamentRunStage(
          name: 'Gruppenphase',
          groupPlayType: 'round_robin',
          groups: groups,
          qualificationPlan: const QualificationPlan(
            totalQualifiers: 8,
            fixedPerGroup: 1,
            extraCount: 3,
            extraRank: 2,
            eligibleGroupSize: 2,
            extraGroups: [1, 2, 3, 4, 5],
            fixedByGroup: [1, 1, 1, 1, 1],
          ),
          tieBreakers: defaultGroupTieBreakers,
          allowTieBreakDeciders: true,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(home: TournamentRunPage(tournament: tournament)),
    );
    await tester.pumpAndSettle();

    expect(
      groups
          .expand((group) => group.matches)
          .where((match) => match.label == 'Beste-N Decider'),
      isEmpty,
    );
    await selectTournamentResults(tester);
    await tester.tap(
      find.byKey(const ValueKey('tournament-stage-actions-menu')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Phase abschließen'));
    await tester.tap(find.text('Phase abschließen'));
    await tester.pumpAndSettle();
    expect(find.text('Gleichstand an der Weiterkommensgrenze'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('qualification-tie-decider')));
    await tester.pumpAndSettle();

    final bestOfDeciders = groups
        .expand((group) => group.matches)
        .where((match) => match.label == 'Beste-N Decider')
        .toList();
    expect(bestOfDeciders, hasLength(10));
    expect(
      bestOfDeciders.every((match) => match.isDecider && match.hasPlayers),
      isTrue,
    );
    expect(find.text('Stechen angesetzt'), findsOneWidget);
    expect(find.textContaining('Beste-N-Entscheidungsspiel'), findsWidgets);
    await tester.tap(find.text('Verstanden'));
    await tester.pumpAndSettle();
  });

  testWidgets('group stages always use round robin', (tester) async {
    await tester.pumpWidget(const DartTournamentApp());

    await openTournamentCreation(tester);

    await tester.enterText(
      find.widgetWithText(TextField, 'Anzahl Teilnehmende'),
      '6',
    );
    await revealPlayerGenerator(tester);
    await tester.tap(find.text('Teilnehmer erzeugen'));
    await tester.pumpAndSettle();
    await openTournamentStructure(tester);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('group-count-field')),
      400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('group-count-field')),
      '2',
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('group-play-type-field'), skipOffstage: false),
      findsNothing,
    );
    expect(find.text('Mini-KO in der Gruppe'), findsNothing);
    expect(find.text('Doppel-KO in der Gruppe'), findsNothing);
    expect(find.text('Triple-KO in der Gruppe'), findsNothing);
    expect(find.text('6 Begegnungen in dieser Phase'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byTooltip('Phase hinzufügen'),
      -400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Phase hinzufügen'));
    await tester.pumpAndSettle();
    expect(find.text('Gruppenphase 1'), findsOneWidget);
  });

  testWidgets('Swiss system is selectable as a separate stage type', (
    tester,
  ) async {
    await tester.pumpWidget(const DartTournamentApp());

    await openTournamentCreation(tester);

    await tester.enterText(
      find.widgetWithText(TextField, 'Anzahl Teilnehmende'),
      '6',
    );
    await revealPlayerGenerator(tester);
    await tester.tap(find.text('Teilnehmer erzeugen'));
    await tester.pumpAndSettle();
    await openTournamentStructure(tester);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('stage-type-field')),
      400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('stage-type-field')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Schweizer System').last);
    await tester.pumpAndSettle();

    expect(find.textContaining('Schweizer System 1'), findsOneWidget);
    expect(find.textContaining('Ein Schweizer System'), findsNothing);
    final swissGroupCount = find.byKey(const ValueKey('group-count-field'));
    expect(swissGroupCount, findsOneWidget);
    await tester.enterText(swissGroupCount, '1');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('group-play-type-field')), findsNothing);
    expect(find.text('Anzahl Runden'), findsOneWidget);
    expect(find.text('Gruppe A'), findsNothing);
    expect(find.text('3 Runden · 9 Begegnungen'), findsOneWidget);

    expect(tester.takeException(), isNull);
  });

  testWidgets('group stages are named in sequence automatically', (
    tester,
  ) async {
    await tester.pumpWidget(const DartTournamentApp());

    await openTournamentCreation(tester);

    await tester.enterText(
      find.widgetWithText(TextField, 'Anzahl Teilnehmende'),
      '16',
    );
    await revealPlayerGenerator(tester);
    await tester.tap(find.text('Teilnehmer erzeugen'));
    await tester.pumpAndSettle();
    await openTournamentStructure(tester);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('group-count-field')),
      400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('group-count-field')),
      '4',
    );
    await tester.enterText(
      find.byKey(const ValueKey('group-qualifier-count-field')),
      '8',
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('group-play-type-field'), skipOffstage: false),
      findsNothing,
    );

    await tester.scrollUntilVisible(
      find.byTooltip('Phase hinzufügen'),
      -400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Phase hinzufügen'));
    await tester.pumpAndSettle();
    expect(find.text('Gruppenphase 1'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('1 Phasen im Turnier'),
      400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('stage-type-field')),
      -400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DropdownButtonFormField<String>>(
            find.byKey(const ValueKey('stage-type-field')),
          )
          .initialValue,
      'single_knockout',
    );
    await tester.tap(find.byKey(const ValueKey('stage-type-field')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gruppenphase').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('group-count-field')), findsNothing);
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey('group-qualifier-count-field')),
          )
          .controller!
          .text,
      '0',
    );
    expect(
      find.textContaining('Eine Gruppe mit allen Weiterkommenden aus'),
      findsOneWidget,
    );
    expect(find.text('28 Begegnungen in dieser Phase'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byTooltip('Phase hinzufügen'),
      -400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Phase hinzufügen'));
    await tester.pumpAndSettle();

    expect(find.text('Gruppenphase 2'), findsOneWidget);
  });

  testWidgets('cross seed gives byes to top group winners', (tester) async {
    await tester.pumpWidget(const DartTournamentApp());

    await openTournamentCreation(tester);

    await tester.enterText(
      find.widgetWithText(TextField, 'Anzahl Teilnehmende'),
      '24',
    );
    await revealPlayerGenerator(tester);
    await tester.tap(find.text('Teilnehmer erzeugen'));
    await tester.pumpAndSettle();
    await openTournamentStructure(tester);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('group-count-field')),
      400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('group-count-field')),
      '6',
    );
    await tester.enterText(
      find.byKey(const ValueKey('group-qualifier-count-field')),
      '12',
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byTooltip('Phase hinzufügen'),
      -400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Phase hinzufügen'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('stage-type-field')),
      -400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stage-type-field')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('KO-Phase').last);
    await tester.pumpAndSettle();

    expect(find.text('12 Weiter'), findsOneWidget);
    expect(find.text('16er Feld'), findsOneWidget);
    expect(find.text('4 Freilose'), findsWidgets);
    expect(
      find.text(
        'Cross Seed vergibt Freilose automatisch an die bestplatzierten Teilnehmer.',
      ),
      findsOneWidget,
    );

    for (final label in [
      '1. Gruppe A',
      '1. Gruppe B',
      '1. Gruppe C',
      '1. Gruppe D',
    ]) {
      final labelFinder = find.text(label);
      expect(labelFinder, findsOneWidget);
      final labelTopLeft = tester.getTopLeft(labelFinder);
      final byeFinder = find.text('Freilos').evaluate().where((element) {
        final box = element.renderObject! as RenderBox;
        final topLeft = box.localToGlobal(Offset.zero);
        return (topLeft.dy - labelTopLeft.dy).abs() < 42;
      });
      expect(byeFinder.length, greaterThanOrEqualTo(1));
    }
  });

  testWidgets('cross seed pairs high group places against lower places', (
    tester,
  ) async {
    await tester.pumpWidget(const DartTournamentApp());

    await openTournamentCreation(tester);

    await tester.enterText(
      find.widgetWithText(TextField, 'Anzahl Teilnehmende'),
      '23',
    );
    await revealPlayerGenerator(tester);
    await tester.tap(find.text('Teilnehmer erzeugen'));
    await tester.pumpAndSettle();
    await openTournamentStructure(tester);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('group-count-field')),
      400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('group-count-field')),
      '7',
    );
    await tester.enterText(
      find.byKey(const ValueKey('group-qualifier-count-field')),
      '16',
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byTooltip('Phase hinzufügen'),
      -400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Phase hinzufügen'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('stage-type-field')),
      -400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stage-type-field')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('KO-Phase').last);
    await tester.pumpAndSettle();

    expect(find.text('16 Weiter'), findsOneWidget);
    final previewLabels = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(const ValueKey('knockout-preview')),
            matching: find.byType(Text),
          ),
        )
        .map((text) => text.data)
        .whereType<String>()
        .where((label) => RegExp(r'^[1-3]\. Gruppe [A-G]$').hasMatch(label))
        .toList();
    expect(previewLabels, hasLength(16));
    final firstRoundPairings = [
      for (var index = 0; index < 16; index += 2)
        (previewLabels[index], previewLabels[index + 1]),
    ];
    for (final (first, second) in firstRoundPairings) {
      expect(first.split(' ').last, isNot(second.split(' ').last));
    }
    expect(
      firstRoundPairings.take(7).every((pair) {
        final firstPlace = int.parse(
          pair.$1.split(' ').first.replaceAll('.', ''),
        );
        final secondPlace = int.parse(
          pair.$2.split(' ').first.replaceAll('.', ''),
        );
        return (firstPlace == 1 && secondPlace > 1) ||
            (secondPlace == 1 && firstPlace > 1);
      }),
      isTrue,
    );
  });

  testWidgets('opens tournament creation and manages players', (tester) async {
    await tester.pumpWidget(const DartTournamentApp());

    expect(find.text('Dart Turnierverwaltung'), findsWidgets);
    expect(find.text('BEREIT FÜR DEN NÄCHSTEN WURF?'), findsOneWidget);

    await openTournamentCreation(tester);

    expect(find.text('Turnier erstellen'), findsWidgets);
    expect(find.text('Turniername'), findsOneWidget);
    expect(find.text('Turnierformat'), findsNothing);
    expect(find.byKey(const ValueKey('stage-type-field')), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextField, 'Anzahl Teilnehmende'),
      '9',
    );
    await revealPlayerGenerator(tester);
    await tester.tap(find.text('Teilnehmer erzeugen'));
    await tester.pumpAndSettle();
    await openTournamentStructure(tester);

    final participantHeader = find.text('1 · Name & Teilnehmer');
    for (
      var attempt = 0;
      attempt < 8 && participantHeader.hitTestable().evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(ListView).last, const Offset(0, 400));
      await tester.pumpAndSettle();
    }
    expect(find.text('9 Teilnehmer ausgewählt'), findsOneWidget);
    await tester.tap(participantHeader);
    await tester.pumpAndSettle();
    expect(find.text('9 Teilnehmer im Turnier'), findsOneWidget);
    expect(find.text('Teilnehmer 1'), findsOneWidget);
    expect(find.text('Teilnehmer 4'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Umbenennen').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Umbenennen').first);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(TextField, 'Teilnehmername'),
      ),
      'Anna',
    );
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();

    expect(find.text('Anna'), findsOneWidget);
    expect(find.text('Teilnehmer 1'), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextField, 'Teilnehmername'),
      'Max',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('10 Teilnehmer im Turnier'), findsOneWidget);
    expect(find.text('Max'), findsOneWidget);

    await openTournamentStructure(tester);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('group-count-field')),
      400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('group-count-field')),
      '3',
    );
    await tester.pumpAndSettle();

    expect(find.text('3 Teilnehmer'), findsNWidgets(2));
    expect(find.text('4 Teilnehmer'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('group-play-type-field'), skipOffstage: false),
      findsNothing,
    );
    expect(
      find.text('Mini-KO in der Gruppe', skipOffstage: false),
      findsNothing,
    );

    await tester.scrollUntilVisible(
      find.byKey(
        const ValueKey('group-qualifier-count-field'),
        skipOffstage: false,
      ),
      250,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(
        const ValueKey('group-qualifier-count-field'),
        skipOffstage: false,
      ),
      '4',
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Weiterkommen im Detail'));
    await tester.tap(find.text('Weiterkommen im Detail'));
    await tester.pumpAndSettle();

    expect(find.text('4 Teilnehmer'), findsWidgets);
    expect(find.textContaining('Gruppe A'), findsWidgets);
    expect(find.textContaining('Gruppe B'), findsWidgets);
    expect(find.textContaining('Gruppe C'), findsWidgets);

    expect(
      find.byKey(const ValueKey('stage-name-field'), skipOffstage: false),
      findsNothing,
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('stage-type-field'), skipOffstage: false),
      -400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    final saveStageButton = find.byKey(
      const ValueKey('save-stage-form-button'),
      skipOffstage: false,
    );
    await tester.scrollUntilVisible(
      saveStageButton,
      300,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(saveStageButton);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('1 Phasen im Turnier'),
      400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    expect(find.text('1 Phasen im Turnier'), findsOneWidget);
    expect(find.text('Gruppenphase 1'), findsOneWidget);
    expect(find.textContaining('12 Begegnungen'), findsWidgets);
    expect(
      tester
          .widget<DropdownButtonFormField<String>>(
            find.byKey(const ValueKey('stage-type-field')),
          )
          .initialValue,
      'single_knockout',
    );

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('stage-type-field')),
      -400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stage-type-field')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('KO-Phase').last);
    await tester.pumpAndSettle();

    expect(find.text('Übernahme aus vorheriger Phase'), findsOneWidget);
    expect(find.text('4 Weiter'), findsOneWidget);
    expect(find.text('4er Feld'), findsOneWidget);
    expect(find.text('0 Freilose'), findsWidgets);
    expect(
      find.text('Gruppenplatzierung · feste Kreuzpaarungen'),
      findsOneWidget,
    );
    await _expectRandomSeedingOption(tester);
    expect(find.text('Turnierbaum-Vorschau'), findsOneWidget);
    expect(find.text('Spiel 1'), findsWidgets);
    expect(find.text('Finale'), findsOneWidget);
    expect(find.text('1. Gruppe A'), findsOneWidget);

    final saveStageFormButton = find.byKey(
      const ValueKey('save-stage-form-button'),
      skipOffstage: false,
    );
    await tester.scrollUntilVisible(
      saveStageFormButton,
      300,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(saveStageFormButton);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('2 Phasen im Turnier'),
      500,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    expect(find.text('2 Phasen im Turnier'), findsOneWidget);
    expect(find.text('KO-Phase 1'), findsOneWidget);
    expect(find.textContaining('KO-Phase'), findsWidgets);

    await openReviewSection(tester);
    await revealInCurrentForm(tester, find.text('Turnier anlegen'));
    await tester.tap(find.widgetWithText(FilledButton, 'Turnier anlegen'));
    await pumpUntilRunPage(tester);
    await selectTournamentDashboard(tester);

    expect(find.text('Neues Turnier (Normales Turnier)'), findsOneWidget);
    expect(find.textContaining('Spielplan ·'), findsOneWidget);
    expect(
      find.text('Live Ticker - Zuletzt beendete Matches & Neuigkeiten'),
      findsOneWidget,
    );
    expect(find.text('Runde 1'), findsNothing);

    await selectTournamentStage(tester, '2. KO-Phase 1');

    expect(find.byType(TournamentRunPage), findsOneWidget);
    expect(find.text('Turnieransicht'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await selectTournamentStage(tester, '1. Gruppenphase 1');
    await selectTournamentResults(tester);

    expect(find.textContaining('Offene Begegnungen'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Ergebnis eingeben').first);
    await tester.tap(find.byTooltip('Ergebnis eingeben').first);
    await tester.pumpAndSettle();
    final unassignedGroupsPrompt = find.text(
      'Sind Sie sicher, dass Sie eine Partie zuweisen möchten? '
      'Die Gruppen werden dann automatisch zugewiesen.',
    );
    if (unassignedGroupsPrompt.evaluate().isNotEmpty) {
      expect(unassignedGroupsPrompt, findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Ja'));
      await tester.pumpAndSettle();
    }
    await tester.enterText(find.byKey(const ValueKey('home-legs-field')), '2');
    await tester.enterText(find.byKey(const ValueKey('away-legs-field')), '1');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();

    expect(find.text('2:1'), findsWidgets);

    await Scrollable.ensureVisible(
      tester.element(find.byTooltip('Ergebnis eingeben').at(1)),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ergebnis eingeben').at(1));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('home-legs-field')), '2');
    await tester.enterText(find.byKey(const ValueKey('away-legs-field')), '0');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();

    for (var remaining = 0; remaining < 24; remaining++) {
      final openScore = find.text('-:-');
      if (openScore.evaluate().isEmpty) break;
      await Scrollable.ensureVisible(
        tester.element(openScore.first),
        alignment: 0.5,
      );
      await tester.tap(openScore.first);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('home-legs-field')),
        '2',
      );
      await tester.enterText(
        find.byKey(const ValueKey('away-legs-field')),
        '${remaining % 2}',
      );
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
    }

    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, 1000),
    );
    await tester.pumpAndSettle();
    await selectTournamentDashboard(tester);
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -3000),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Phase abschließen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phase abschließen'));
    await tester.pumpAndSettle();
    final groupEndReview = find.byKey(
      const ValueKey('group-end-review-dialog'),
    );
    if (groupEndReview.evaluate().isNotEmpty) {
      await tester.tap(
        find.byKey(const ValueKey('group-end-review-acknowledge')),
      );
      await tester.pumpAndSettle();
    }
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, 1000),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CustomScrollView), findsWidgets);
  });

  testWidgets('form finder suggestion opens first phase in edit mode', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const DartTournamentApp());
    await openTournamentCreation(tester);
    await tester.enterText(
      find.widgetWithText(TextField, 'Anzahl Teilnehmende'),
      '8',
    );
    await revealPlayerGenerator(tester);
    await tester.tap(find.text('Teilnehmer erzeugen'));
    await tester.pumpAndSettle();
    await openTournamentStructure(tester);

    for (
      var attempt = 0;
      attempt < 8 &&
          find.text('Passende Turnierform finden').evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(ListView).last, const Offset(0, 600));
      await tester.pumpAndSettle();
    }
    final finderButton = find.text('Passende Turnierform finden');
    await tester.ensureVisible(finderButton);
    await tester.pumpAndSettle();
    await tester.tap(finderButton);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 1)),
    );
    await tester.pumpAndSettle();
    for (
      var attempt = 0;
      attempt < 20 && find.text('Vorschläge berechnen').evaluate().isEmpty;
      attempt++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await tester.pump();
    }

    await tester.tap(find.text('Vorschläge berechnen'));
    for (
      var attempt = 0;
      attempt < 20 && find.byType(PlanningSuggestionCard).evaluate().isEmpty;
      attempt++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    final suggestion = find.byType(PlanningSuggestionCard).first;
    await tester.ensureVisible(suggestion);
    await tester.tap(suggestion);
    await tester.pumpAndSettle();

    expect(find.text('Änderungen speichern'), findsOneWidget);
    expect(find.text('Phase hinzufügen'), findsNothing);
  });
}

class _ImmediateRunController extends TournamentRunController {
  @override
  Future<void> saveProgress({
    required CreatedTournament tournament,
    required int activeStageIndex,
    required Set<int> completedStageIndexes,
  }) async {
    tournament.activeStageIndex = activeStageIndex;
    tournament.completedStageIndexes
      ..clear()
      ..addAll(completedStageIndexes);
  }
}
