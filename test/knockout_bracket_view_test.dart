import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/tournaments/presentation/widgets/run/brackets/knockout_seeding_mode_label.dart';
import 'package:dart_tournament_manager/tournament_workspace.dart'
    show KnockoutBracketView;

void main() {
  group('knockoutSeedingModeLabel', () {
    test('uses the shared German labels for every seeding mode', () {
      expect(
        knockoutSeedingModeLabel('cross'),
        'Gruppenplatzierung - Feste Kreuzpaarungen',
      );
      expect(
        knockoutSeedingModeLabel('random_cross'),
        'Gruppenplatzierung - Zufällige Kreuzpaarungen',
      );
      expect(
        knockoutSeedingModeLabel('elo'),
        'Leistungsbasierte Setzliste (ELO)',
      );
      expect(knockoutSeedingModeLabel('manual'), 'Manuelle Paarungszuordnung');
      expect(
        knockoutSeedingModeLabel('random'),
        'Zufallsauslosung beim Turnierstart',
      );
      expect(
        knockoutSeedingModeLabel('unknown'),
        'Gruppenplatzierung - Feste Kreuzpaarungen',
      );
    });

    test('reads the mode from the matching planning stage', () {
      const runStage = KnockoutTournamentRunStage(name: 'KO', rounds: []);
      final tournament = CreatedTournament(
        name: 'Turnier',
        players: const [],
        stages: const [
          TournamentStage(
            name: 'KO',
            type: 'knockout',
            knockoutSeedingMode: 'elo',
          ),
        ],
        runStages: const [runStage],
      );

      expect(
        knockoutSeedingModeLabelForStage(tournament, runStage),
        'Leistungsbasierte Setzliste (ELO)',
      );
      expect(knockoutSeedingModeLabelForStage(null, runStage), isNull);
    });
  });

  group('KnockoutBracketView draw-method caption', () {
    const stage = KnockoutTournamentRunStage(name: 'KO', rounds: []);
    Future<void> onEditResult(GroupMatch match) async {}

    Widget buildView({String? drawMethodLabel}) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: KnockoutBracketView(
            stage: stage,
            qualifyingRank: 1,
            onEditResult: onEditResult,
            canEditResults: false,
            drawMethodLabel: drawMethodLabel,
          ),
        ),
      ),
    );

    testWidgets('is hidden when no label is provided', (tester) async {
      await tester.pumpWidget(buildView());

      expect(find.textContaining('Auslosungsmethode:'), findsNothing);
    });

    testWidgets('is shown below the tree when a label is provided', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildView(drawMethodLabel: knockoutSeedingModeLabel('random')),
      );

      expect(
        find.text('Auslosungsmethode: Zufallsauslosung beim Turnierstart'),
        findsOneWidget,
      );
    });

    testWidgets('does not overflow inside bounded bracket areas', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 320,
              child: KnockoutBracketView(
                stage: stage,
                qualifyingRank: 1,
                onEditResult: onEditResult,
                canEditResults: false,
                drawMethodLabel: knockoutSeedingModeLabel('elo'),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(
        find.text('Auslosungsmethode: Leistungsbasierte Setzliste (ELO)'),
        findsOneWidget,
      );
    });

    testWidgets(
      'double knockout has continuous vertical and visible horizontal scrolling',
      (tester) async {
        tester.view.physicalSize = const Size(640, 480);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        addTearDown(tester.view.resetDevicePixelRatio);

        List<GroupMatch> matches(String label, int round, int count) => [
          for (var index = 0; index < count; index++)
            GroupMatch(round: round, label: label),
        ];

        final doubleKo = KnockoutTournamentRunStage(
          name: 'Doppel-KO',
          eliminationLossLimit: 2,
          rounds: [
            matches('Winners Runde 1', 1, 8),
            [
              ...matches('Winners Runde 2', 2, 4),
              ...matches('Losers Runde 1', 2, 4),
            ],
            [
              ...matches('Winners Runde 3', 3, 2),
              ...matches('Losers Runde 2', 3, 2),
            ],
            [
              ...matches('Winners Runde 4', 4, 1),
              ...matches('Losers Runde 3', 4, 2),
            ],
            matches('Losers Runde 4', 5, 1),
            matches('Losers Runde 5', 6, 1),
            matches('Grand Final', 7, 1),
          ],
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: KnockoutBracketView(
                stage: doubleKo,
                qualifyingRank: 1,
                onEditResult: onEditResult,
                canEditResults: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final winnersHorizontal = find.descendant(
          of: find.byKey(
            const PageStorageKey('double-winners-bracket-horizontal'),
          ),
          matching: find.byType(Scrollable),
        );
        final winnersHorizontalState = tester.state<ScrollableState>(
          winnersHorizontal,
        );
        expect(winnersHorizontalState.position.maxScrollExtent, greaterThan(0));

        final verticalScrollable = find.descendant(
          of: find.byKey(
            const PageStorageKey('double-elimination-bracket-vertical'),
          ),
          matching: find.byType(Scrollable),
        );
        final verticalState = tester.state<ScrollableState>(
          verticalScrollable.first,
        );
        expect(verticalState.position.maxScrollExtent, greaterThan(0));
        expect(
          tester
              .widget<Scrollbar>(
                find.byKey(
                  const ValueKey(
                    'double-elimination-bracket-vertical-scrollbar',
                  ),
                ),
              )
              .controller,
          isNotNull,
        );
        expect(
          tester.getTopLeft(find.text('Losers Bracket')).dy,
          greaterThan(
            tester
                .getRect(
                  find.byKey(
                    const PageStorageKey('double-winners-bracket-horizontal'),
                  ),
                )
                .bottom,
          ),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'double knockout does not name a winner before the source match ended',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        addTearDown(tester.view.resetDevicePixelRatio);

        final players = [
          for (var index = 1; index <= 8; index++)
            TournamentPlayer.generated(
              index,
            ).copyWith(name: 'Spieler $index'),
        ];
        final winnersRound1 = [
          for (var index = 0; index < 4; index++)
            GroupMatch(
              homePlayer: players[index * 2],
              awayPlayer: players[index * 2 + 1],
              round: 1,
              label: 'Winners Runde 1',
              allowsBye: true,
            ),
        ];
        final winnersRound2 = [
          GroupMatch(
            homePlayer: players[0],
            round: 2,
            label: 'Winners Runde 2',
            allowsBye: true,
          ),
          GroupMatch(round: 2, label: 'Winners Runde 2', allowsBye: true),
        ];
        final stage = KnockoutTournamentRunStage(
          name: 'Doppel-KO',
          eliminationLossLimit: 2,
          rounds: [
            winnersRound1,
            winnersRound2,
            [GroupMatch(round: 3, label: 'Winners Runde 3', allowsBye: true)],
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: KnockoutBracketView(
                stage: stage,
                qualifyingRank: 1,
                onEditResult: onEditResult,
                canEditResults: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // The name belongs to the open match (cards 1 and 5) only. The next
        // round must keep its source placeholder instead of presenting the
        // player as already advanced.
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('knockout-match-card-5')),
            matching: find.text('Spieler 1'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('knockout-match-card-7')),
            matching: find.text('Spieler 1'),
          ),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
