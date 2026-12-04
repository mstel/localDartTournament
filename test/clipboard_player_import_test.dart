import 'package:dart_tournament_manager/tournament_workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('imports comma and semicolon separated names as participants', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') {
        return {'text': 'Ada, Bob;  Charlie,, '};
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(
      const MaterialApp(home: TournamentCreationPage(skipEntryChoices: true)),
    );
    await tester.pumpAndSettle();
    final pasteButton = find.text('Aus Zwischenablage einfügen');
    await tester.ensureVisible(pasteButton);
    await tester.pumpAndSettle();
    await tester.tap(pasteButton);
    await tester.pumpAndSettle();

    for (final name in ['Ada', 'Bob', 'Charlie']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('player-count-field')))
          .controller!
          .text,
      '3',
    );
    expect(tester.takeException(), isNull);
  });
}
