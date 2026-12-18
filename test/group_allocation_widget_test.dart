import 'package:dart_tournament_manager/main.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/engines/group_player_allocation_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('group setup offers each supported allocation mode', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Future<void> reveal(Finder target) async {
      for (
        var attempt = 0;
        attempt < 8 && target.hitTestable().evaluate().isEmpty;
        attempt++
      ) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -400));
        await tester.pumpAndSettle();
      }
    }

    await tester.pumpWidget(const DartTournamentApp());
    await tester.tap(find.text('Turnier erstellen'));
    await tester.pumpAndSettle();
    final create = find.text('Normales- oder Ranglistenturnier erstellen');
    if (create.evaluate().isNotEmpty) {
      await reveal(create);
      await tester.tap(create);
      await tester.pumpAndSettle();
    }

    await tester.enterText(
      find.widgetWithText(TextField, 'Anzahl Teilnehmende'),
      '8',
    );
    final generatePlayers = find.text('Teilnehmer erzeugen');
    await reveal(generatePlayers);
    await tester.tap(generatePlayers);
    await tester.pumpAndSettle();

    final workflow = find.text('2 · Turnierstruktur');
    await reveal(workflow);
    await tester.tap(workflow);
    await tester.pumpAndSettle();
    await reveal(find.byKey(const ValueKey('group-count-field')));
    final groupOptions = find.text('Gruppenoptionen');
    await reveal(groupOptions);
    final allocation = find.byKey(const ValueKey('group-player-allocation'));
    await reveal(allocation);
    expect(
      tester
          .widget<DropdownButtonFormField<GroupPlayerAllocationMode>>(
            allocation,
          )
          .initialValue,
      GroupPlayerAllocationMode.manual,
    );
    await tester.tap(allocation);
    await tester.pumpAndSettle();

    expect(find.text('Nach Spielstärke gruppieren'), findsWidgets);
    expect(find.text('Spielstärke gleichmäßig verteilen'), findsWidgets);
    expect(find.text('Alphabetisch sortieren'), findsWidgets);
    expect(find.text('Zufällige Verteilung'), findsWidgets);
    expect(find.text('Gruppen manuell festlegen'), findsWidgets);
    final options = tester.widgetList<DropdownMenuItem>(
      find.byWidgetPredicate((widget) => widget is DropdownMenuItem),
    );
    expect(
      options
          .singleWhere(
            (item) => item.value == GroupPlayerAllocationMode.strengthLevels,
          )
          .enabled,
      isFalse,
    );
    expect(
      options
          .singleWhere(
            (item) => item.value == GroupPlayerAllocationMode.balanced,
          )
          .enabled,
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });
}
