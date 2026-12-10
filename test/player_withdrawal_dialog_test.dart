import 'package:dart_tournament_manager/features/tournaments/domain/player_withdrawal.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/tournaments/presentation/widgets/run/player_withdrawal_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows downstream result loss before retroactive withdrawal', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final player = TournamentPlayer(name: 'Anna', isGenerated: false);
    final opponent = TournamentPlayer(name: 'Ben', isGenerated: false);
    final groupMatch = GroupMatch(
      homePlayer: player,
      awayPlayer: opponent,
      round: 1,
      homeLegs: 2,
      awayLegs: 0,
    );
    final finalMatch = GroupMatch(
      homePlayer: player,
      awayPlayer: opponent,
      round: 1,
      homeLegs: 2,
      awayLegs: 1,
    );
    final tournament = CreatedTournament(
      name: 'Test',
      players: [player, opponent],
      stages: const [
        TournamentStage(name: 'Gruppen', type: 'groups'),
        TournamentStage(name: 'Finale', type: 'single_knockout'),
      ],
      runStages: [
        GroupTournamentRunStage(
          name: 'Gruppen',
          groupPlayType: 'round_robin',
          groups: [
            TournamentGroup(
              name: 'Gruppe A',
              playType: 'round_robin',
              players: [player, opponent],
              matches: [groupMatch],
            ),
          ],
          qualificationPlan: null,
          tieBreakers: defaultGroupTieBreakers,
        ),
        KnockoutTournamentRunStage(
          name: 'Finale',
          rounds: [
            [finalMatch],
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => PlayerWithdrawalDialog(
                  tournament: tournament,
                  stageIndex: 1,
                  initialPlayer: player,
                ),
              ),
              child: const Text('Ausstieg'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ausstieg'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byType(DropdownButtonFormField<WithdrawalResultMode>).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.text('Alle Begegnungen als Niederlage zu null werten').last,
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        '- Finale: 1 Ergebnis/gestartete Partie geht verloren; '
        '1 Paarung wird neu aufgebaut.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Aktuelle Paarungen: Anna - Ben (2:1)\n'
        'Zurückgesetzte Ergebnisse/Partien: Anna - Ben (2:1)',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
