import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dart_tournament_manager/main.dart';
import 'package:dart_tournament_manager/features/tournaments/presentation/models/match_result.dart';
import 'package:dart_tournament_manager/features/tournaments/presentation/widgets/run/result_entry.dart';
import 'package:dart_tournament_manager/features/tournaments/presentation/widgets/run/kratzer_life_indicator.dart';

void main() {
  testWidgets('minimalistische Lebensanzeige kennzeichnet ausgeschiedene', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: KratzerLifeIndicator(
            lives: 0,
            maximumLives: 3,
            style: KratzerLifeDisplayStyle.minimalist,
          ),
        ),
      ),
    );
    expect(find.text('0 Leben · Ausgeschieden'), findsOneWidget);
  });

  testWidgets('Kratzer result entry accepts multiple life changes', (
    tester,
  ) async {
    final players = [
      TournamentPlayer.generated(1),
      TournamentPlayer.generated(2),
      TournamentPlayer.generated(3),
    ];
    final match = GroupMatch(
      players: players,
      scratchEligiblePlayers: players,
      isKratzer: true,
      round: 1,
    );
    MatchResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showDialog<MatchResult>(
                  context: context,
                  builder: (context) => KratzerResultDialog(
                    match: match,
                    currentLives: {players[0]: 3, players[1]: 2, players[2]: 3},
                    maximumLives: 3,
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('kratzer-result-add-Teilnehmer 1')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('kratzer-result-add-Teilnehmer 1')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('kratzer-result-remove-Teilnehmer 2')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kratzer speichern'));
    await tester.pumpAndSettle();

    expect(
      result!.kratzerLifeChanges
          .map((change) => (change.player.name, change.amount))
          .toList(),
      [(players[0].name, 2), (players[1].name, -1)],
    );
  });

  testWidgets(
    'creation configures Kratzer board size without draw or bracket controls',
    (tester) async {
      await tester.pumpWidget(const DartTournamentApp());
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
      await tester.enterText(
        find.widgetWithText(TextField, 'Anzahl Teilnehmende'),
        '4',
      );
      final generatePlayers = find.text('Teilnehmer erzeugen');
      for (
        var attempt = 0;
        attempt < 8 && generatePlayers.hitTestable().evaluate().isEmpty;
        attempt++
      ) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -400));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Teilnehmer erzeugen'));
      await tester.pumpAndSettle();
      for (
        var attempt = 0;
        attempt < 8 && workflow.hitTestable().evaluate().isEmpty;
        attempt++
      ) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -400));
        await tester.pumpAndSettle();
      }
      await tester.tap(workflow);
      await tester.pumpAndSettle();
      final type = find.byKey(const ValueKey('stage-type-field'));
      for (
        var attempt = 0;
        attempt < 12 && type.hitTestable().evaluate().isEmpty;
        attempt++
      ) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -400));
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(type);
      await tester.pumpAndSettle();
      await tester.tap(type.hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Doppel-KO-Phase').last);
      await tester.pumpAndSettle();
      expect(find.text('Auslosungsrad beim Turnierstart'), findsNothing);
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const ValueKey('final-ends-tournament')),
            )
            .value,
        isFalse,
      );
      final finalEndsToggle = find.byKey(
        const ValueKey('final-ends-tournament'),
      );
      for (
        var attempt = 0;
        attempt < 8 && finalEndsToggle.hitTestable().evaluate().isEmpty;
        attempt++
      ) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      await tester.tap(finalEndsToggle.hitTestable());
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('kratzer-lives-3')), findsNothing);
      for (
        var attempt = 0;
        attempt < 8 && type.hitTestable().evaluate().isEmpty;
        attempt++
      ) {
        await tester.drag(find.byType(ListView).last, const Offset(0, 300));
        await tester.pumpAndSettle();
      }
      await tester.tap(type.hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kratzer-Modus').last);
      await tester.pumpAndSettle();
      final lives = find.byKey(const ValueKey('kratzer-lives-3'));
      for (
        var attempt = 0;
        attempt < 8 && lives.hitTestable().evaluate().isEmpty;
        attempt++
      ) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      await tester.tap(lives);
      await tester.pumpAndSettle();
      await tester.tap(find.text('5 Leben').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('kratzer-lives-5')), findsOneWidget);
      final distribution = find.byKey(
        const ValueKey('kratzer-board-distribution-balanced'),
      );
      await tester.ensureVisible(distribution);
      expect(distribution, findsOneWidget);
      await tester.tap(distribution);
      await tester.pumpAndSettle();
      await tester.tap(find.text('4 Teilnehmer').last);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('kratzer-board-distribution-4')),
        findsOneWidget,
      );
      final pairingMode = find.byKey(
        const ValueKey('kratzer-pairing-mode-dynamicMix'),
      );
      await tester.ensureVisible(pairingMode);
      await tester.tap(pairingMode);
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .text(
              'Gruppen bis zum Ausscheiden eines Spielers beibehalten '
              '(weniger Boardwechsel und neue Begegnungen) – wartet nicht '
              'auf andere Partien in der Runde, Gruppen werden beibehalten',
            )
            .last,
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey('kratzer-pairing-mode-groupsUntilElimination'),
        ),
        findsOneWidget,
      );
      final specialRules = find.byKey(const ValueKey('kratzer-special-rules'));
      await tester.ensureVisible(specialRules);
      await tester.tap(specialRules);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('kratzer-bonus-life-180')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('kratzer-bonus-life-high-finish')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('kratzer-handicaps-enabled')),
        findsOneWidget,
      );
      final startScratches = find.byKey(
        const ValueKey('kratzer-starting-scratches'),
      );
      await tester.ensureVisible(startScratches);
      await tester.tap(startScratches);
      await tester.pumpAndSettle();
      final firstPlayerScratches = find.byKey(
        const ValueKey('kratzer-start-scratches-0'),
      );
      await tester.ensureVisible(firstPlayerScratches);
      await tester.tap(firstPlayerScratches);
      await tester.pumpAndSettle();
      await tester.tap(find.text('2 Kratzer').last);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DropdownButtonFormField<int>>(firstPlayerScratches)
            .initialValue,
        2,
      );
      expect(find.text('Auslosungsrad beim Turnierstart'), findsNothing);
      expect(find.text('4 Weiter'), findsNothing);
      expect(find.text('4er Feld'), findsNothing);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final size in [
        const Size(360, 800),
        const Size(800, 600),
        const Size(1440, 900),
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const ValueKey('kratzer-board-distribution-4')),
        );
        expect(
          find.byKey(const ValueKey('kratzer-board-distribution-4')),
          findsOneWidget,
          reason: 'Kratzer-Auswahl bei $size',
        );
        await tester.ensureVisible(startScratches);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
