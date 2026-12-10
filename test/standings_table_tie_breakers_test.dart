import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/tournaments/presentation/widgets/run/standings_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final player = TournamentPlayer(name: 'Spieler', isGenerated: false);
  final group = TournamentGroup(
    name: 'Swiss',
    playType: 'swiss',
    players: [player],
    matches: const [],
  );
  final standing = PlayerStanding(player)
    ..points = 3
    ..buchholz = 6
    ..medianBuchholz = 4;

  testWidgets(
    'shows selected Buchholz columns with short labels and tooltips',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 900,
              child: StandingsTable(
                standings: [standing],
                group: group,
                groupNumber: 1,
                qualificationPlan: null,
                tieBreakers: const ['points', 'buchholz', 'medianBuchholz'],
                showDraws: false,
              ),
            ),
          ),
        ),
      );

      expect(find.text('BH'), findsOneWidget);
      expect(find.text('MBH'), findsOneWidget);
      expect(find.text('Sp'), findsOneWidget);
      expect(find.text('S'), findsOneWidget);
      expect(find.text('N'), findsOneWidget);
      expect(find.text('Legs'), findsOneWidget);
      expect(find.text('Diff'), findsOneWidget);
      expect(find.text('Pkt'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Tooltip &&
              (widget.message?.startsWith('Buchholz (BH)') ?? false),
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Tooltip &&
              (widget.message?.startsWith('Median-Buchholz (MBH)') ?? false),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('hides optional tie-breaker columns when not configured', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 900,
            child: StandingsTable(
              standings: [standing],
              group: group,
              groupNumber: 1,
              qualificationPlan: null,
              tieBreakers: const ['points'],
              showDraws: false,
            ),
          ),
        ),
      ),
    );

    expect(find.text('BH'), findsNothing);
    expect(find.text('MBH'), findsNothing);
    expect(find.text('Elo'), findsNothing);
    expect(find.text('Sp'), findsOneWidget);
    expect(find.text('Pkt'), findsOneWidget);
  });

  testWidgets('marks unresolved sporting ties instead of implying a rank', (
    tester,
  ) async {
    final otherPlayer = TournamentPlayer(
      name: 'Zweiter Spieler',
      isGenerated: false,
    );
    final tiedGroup = TournamentGroup(
      name: 'Swiss',
      playType: 'swiss',
      players: [player, otherPlayer],
      matches: const [],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 900,
            child: StandingsTable(
              standings: [standing, PlayerStanding(otherPlayer)..points = 3],
              group: tiedGroup,
              groupNumber: 1,
              qualificationPlan: null,
              tieBreakers: const ['points'],
              showDraws: false,
            ),
          ),
        ),
      ),
    );

    expect(find.text('1='), findsNWidgets(2));
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Tooltip &&
            (widget.message?.contains('Gleichstand:') ?? false),
      ),
      findsNWidgets(2),
    );
    expect(tester.takeException(), isNull);
  });
}
