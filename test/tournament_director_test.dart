import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dart_tournament_manager/features/tournaments/application/tournament_director_snapshot.dart';
import 'package:dart_tournament_manager/features/tournaments/application/order_of_play/order_of_play_controller.dart';
import 'package:dart_tournament_manager/features/tournaments/application/tournament_timing.dart';
import 'package:dart_tournament_manager/features/tournaments/data/tournament_storage.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/league/domain/league_match.dart';
import 'package:dart_tournament_manager/features/tournaments/presentation/widgets/run/tournament_director_dashboard.dart';
import 'package:dart_tournament_manager/features/tournaments/presentation/widgets/run/stage_controls.dart';
import 'package:dart_tournament_manager/features/tournaments/presentation/widgets/run/recommended_matches_table.dart';
import 'package:dart_tournament_manager/features/statistics/domain/best_performance.dart';
import 'package:dart_tournament_manager/shared/theme/tournament_display_palette.dart';
import 'order_of_play_test.dart' show fixture;

class DirectorPreview extends StatefulWidget {
  const DirectorPreview({super.key});
  @override
  State<DirectorPreview> createState() => _DirectorPreviewState();
}

class _DirectorPreviewState extends State<DirectorPreview> {
  late final t = fixture(boards: 4);
  @override
  void initState() {
    super.initState();
    const c = OrderOfPlayController();
    final completed = c.plan(t, 0).planned.first.entry.match;
    completed.homeLegs = 3;
    completed.awayLegs = 1;
    completed.bestPerformances = [
      BestPerformance(
        type: BestPerformanceType.score180,
        playerName: completed.homePlayer!.name,
        value: 180,
      ),
    ];
    c.resultRecorded(completed);
    final first = c.plan(t, 0).planned.first;
    c.start(t, 0, first.entry.match, 1);
    t.blockedBoards.add(4);
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: TournamentDirectorDashboard(
          tournament: t,
          activeStage: 0,
          onChange: () async => setState(() {}),
          onResult: (match) async {
            setState(() {
              match.homeLegs = 3;
              match.awayLegs = 1;
              const OrderOfPlayController().resultRecorded(match);
            });
          },
          onBlock: (board) async => setState(() {
            if (!t.blockedBoards.remove(board)) t.blockedBoards.add(board);
          }),
        ),
      ),
    ),
  );
}

CreatedTournament kratzerFixture() {
  const players = [
    TournamentPlayer(name: 'Kratzer A', isGenerated: false),
    TournamentPlayer(name: 'Kratzer B', isGenerated: false),
  ];
  final tournament = CreatedTournament(
    name: 'Kratzer Runde',
    players: players,
    stages: const [TournamentStage(name: 'Kratzer', type: 'kratzer')],
    runStages: [
      KnockoutTournamentRunStage(
        name: 'Kratzer',
        rounds: [
          [
            GroupMatch(
              players: players,
              isKratzer: true,
              round: 1,
              boardNumber: 1,
            ),
          ],
        ],
        isKratzer: true,
        eliminationLossLimit: 3,
        participants: players,
      ),
    ],
    boardCount: 2,
    directorModeEnabled: true,
  );
  tournament.addActivity(
    'kratzer_encounters_created',
    'Neue Kratzer-Begegnungen erstellt',
  );
  return tournament;
}

class KratzerDirectorPreview extends StatelessWidget {
  const KratzerDirectorPreview({this.directorModeEnabled = false, super.key});

  final bool directorModeEnabled;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: TournamentDirectorDashboard(
        tournament: kratzerFixture(),
        activeStage: 0,
        directorModeEnabled: directorModeEnabled,
        onChange: () async {},
        onResult: (_) async {},
        onBlock: (_) async {},
        onCreateKratzerEncounters: () async {},
        onAutomaticallyCreateKratzerEncounters: () async {},
      ),
    ),
  );
}

void main() {
  testWidgets(
    'Kratzer rounds expose only current pairings and pairing actions',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: KratzerDirectorPreview()),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Spielplan ·'), findsOneWidget);
      expect(
        find.text('Noch keine Begegnungen für die aktuelle Runde erstellt.'),
        findsNothing,
      );
      expect(find.text('Neue Begegnungen erstellen'), findsOneWidget);
      expect(find.text('Automatisch neu paaren'), findsOneWidget);
      expect(
        find.text('Live Ticker - Zuletzt beendete Matches & Neuigkeiten'),
        findsOneWidget,
      );
      expect(find.text('Neuigkeiten'), findsOneWidget);
      expect(find.text('Änderungen & Neuigkeiten'), findsNothing);
      expect(find.text('Spielplan neu berechnen'), findsNothing);
      expect(find.text('Spielplan je Board bearbeiten'), findsNothing);
      expect(find.text('Gesamten Spielplan bearbeiten'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Kratzer Leitung omits the Spielplan panel but keeps pairing actions',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: KratzerDirectorPreview(directorModeEnabled: true),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Spielplan ·'), findsNothing);
      expect(find.text('Neue Begegnungen erstellen'), findsOneWidget);
      expect(find.text('Automatisch neu paaren'), findsOneWidget);
      expect(find.text('Spielplan neu berechnen'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('dashboard shows the reduced open-match table', (tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(home: const DirectorPreview()));
    await tester.pumpAndSettle();
    expect(find.byType(RecommendedMatchesTable), findsOneWidget);
    expect(find.text('Vollständigen Spielplan öffnen'), findsNothing);
    expect(find.textContaining('Spielplan ·'), findsOneWidget);
    expect(find.byTooltip('Ergebnis eintragen'), findsNothing);
    expect(find.textContaining('Begegnungen in dieser Phase'), findsOneWidget);
    expect(find.textContaining(' gesamt'), findsOneWidget);
    expect(find.textContaining('offen'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fixed schedules expose all actions in the Spielplan section', (
    tester,
  ) async {
    final tournament = fixture()..directorPlayOrderMode = 'fixed_schedule';
    var recomputeCount = 0;
    var perBoardCount = 0;
    var overallCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentDirectorDashboard(
              tournament: tournament,
              activeStage: 0,
              directorModeEnabled: true,
              onChange: () async {},
              onResult: (_) async {},
              onBlock: (_) async {},
              onRecomputeSchedule: () => recomputeCount++,
              onEditFixedSchedulePerBoard: () => perBoardCount++,
              onEditFixedScheduleOverall: () => overallCount++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('recompute-fixed-schedule-director')),
      findsNothing,
    );
    final queueButton = find.byKey(
      const ValueKey('recompute-fixed-schedule-queue'),
    );
    final perBoardButton = find.byKey(
      const ValueKey('edit-fixed-schedule-per-board-queue'),
    );
    final overallButton = find.byKey(
      const ValueKey('edit-fixed-schedule-overall-queue'),
    );
    expect(queueButton, findsOneWidget);
    expect(perBoardButton, findsOneWidget);
    expect(overallButton, findsOneWidget);
    await tester.ensureVisible(queueButton);
    await tester.tap(queueButton);
    await tester.ensureVisible(perBoardButton);
    await tester.tap(perBoardButton);
    await tester.ensureVisible(overallButton);
    await tester.tap(overallButton);
    expect(recomputeCount, 1);
    expect(perBoardCount, 1);
    expect(overallCount, 1);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentDirectorDashboard(
              tournament: tournament,
              activeStage: 0,
              onChange: () async {},
              onResult: (_) async {},
              onBlock: (_) async {},
              onRecomputeSchedule: () => recomputeCount++,
              onEditFixedSchedulePerBoard: () => perBoardCount++,
              onEditFixedScheduleOverall: () => overallCount++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('recompute-fixed-schedule-overview')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('edit-fixed-schedule-per-board-overview')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('edit-fixed-schedule-overall-overview')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('dynamic director applies an odd fixed waitlist count', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tournament = fixture(boards: 3)
      ..directorModeEnabled = true
      ..directorSchedulingStrategy = 'global'
      ..directorPlayOrderMode = 'dynamic';
    final players = [
      for (var index = 1; index <= 18; index++)
        TournamentPlayer.generated(index),
    ];
    tournament.players
      ..clear()
      ..addAll(players);
    final stage = tournament.runStages.single as GroupTournamentRunStage;
    stage.groups
      ..clear()
      ..addAll([
        for (var groupIndex = 0; groupIndex < 3; groupIndex++)
          () {
            final members = players.skip(groupIndex * 6).take(6).toList();
            return TournamentGroup(
              name: 'Gruppe ${String.fromCharCode(65 + groupIndex)}',
              playType: 'round_robin',
              players: members,
              matches: [
                for (var home = 0; home < members.length; home++)
                  for (var away = home + 1; away < members.length; away++)
                    GroupMatch(
                      homePlayer: members[home],
                      awayPlayer: members[away],
                      round: 1,
                    ),
              ],
            );
          }(),
      ]);
    final initial = TournamentDirectorSnapshot(tournament, 0);
    const OrderOfPlayController().initializeGlobalWaitlist(
      tournament,
      0,
      allEntries: initial.entries,
      schedule: initial.schedule,
      isPreviewable: initial.isPreviewableMatch,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentDirectorDashboard(
              tournament: tournament,
              activeStage: 0,
              directorModeEnabled: true,
              onChange: () async {},
              onResult: (_) async {},
              onBlock: (_) async {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nächste Partie'), findsNWidgets(3));
    expect(find.text('Alternative'), findsNWidgets(3));
    expect(find.textContaining('Wenigste Spiele:'), findsNWidgets(3));
    expect(
      find.byKey(const ValueKey('global-waitlist-entry-3')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('global-waitlist-entry-4')), findsNothing);
    await tester.tap(
      find.byKey(const ValueKey('global-waitlist-panel-fixed-count-4')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('7 Begegnungen').last);
    await tester.pumpAndSettle();

    expect(tournament.directorGlobalWaitlist.fixedCount, 7);
    expect(tournament.directorGlobalWaitlist.fixedKeys(0), hasLength(7));
    expect(
      find.byKey(const ValueKey('global-waitlist-entry-6')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('global-waitlist-entry-7')), findsNothing);
    expect(find.byKey(const ValueKey('global-waitlist-entry-8')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fixed schedule actions open from the drag handle context menu', (
    tester,
  ) async {
    final tournament = fixture()..directorPlayOrderMode = 'fixed_schedule';
    var promoted = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentDirectorDashboard(
              tournament: tournament,
              activeStage: 0,
              directorModeEnabled: true,
              onChange: () async {},
              onResult: (_) async {},
              onBlock: (_) async {},
              onDeferScheduleMatch: (_) async {},
              onPromoteScheduleMatch: (_) async {
                promoted++;
              },
              onChooseSchedulePosition: (_) async {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Spielplan anpassen'), findsNothing);
    final dragHandle = find.byTooltip(
      'Ziehen, um die Reihenfolge zu ändern; anklicken für weitere Aktionen',
    );
    expect(dragHandle, findsWidgets);
    await tester.ensureVisible(dragHandle.first);
    await tester.tap(dragHandle.first, buttons: kSecondaryButton);
    await tester.pumpAndSettle();

    expect(find.text('Partie vorziehen'), findsOneWidget);
    await tester.tap(find.text('Partie vorziehen'));
    await tester.pumpAndSettle();
    expect(promoted, 1);
    expect(tester.takeException(), isNull);
  });

  test(
    'merged assignment releases a board when that group has no match for it',
    () {
      final tournament = fixture(boards: 2)
        ..directorModeEnabled = true
        ..directorSchedulingStrategy = 'group'
        ..directorPlayOrderMode = 'fixed_schedule'
        ..directorMultiBoardAssignmentBehavior = 'merge';
      final stage = tournament.runStages.single as GroupTournamentRunStage;
      final groupA = stage.groups.single;
      final groupBPlayers = [
        TournamentPlayer.generated(7),
        TournamentPlayer.generated(8),
      ];
      tournament.players.addAll(groupBPlayers);
      stage.groups.add(
        TournamentGroup(
          name: 'B',
          playType: 'round_robin',
          players: groupBPlayers,
          matches: [
            GroupMatch(
              homePlayer: groupBPlayers[0],
              awayPlayer: groupBPlayers[1],
              round: 1,
            ),
          ],
        ),
      );
      tournament.directorGroupBoardAssignments.addAll({
        '0:A': [1, 2],
        '0:B': [2],
      });
      const OrderOfPlayController().initializeFixedSchedule(tournament);
      for (final match in groupA.matches.take(groupA.matches.length - 1)) {
        match
          ..homeLegs = 3
          ..awayLegs = 0;
        const OrderOfPlayController().resultRecorded(match);
      }

      final snapshot = TournamentDirectorSnapshot(tournament, 0);

      expect(snapshot.mergedGroupBoards(), isEmpty);
      expect(
        snapshot.schedule.planned.any(
          (assignment) =>
              assignment.board == 2 && assignment.entry.groupKey == '0:B',
        ),
        isTrue,
      );
    },
  );

  testWidgets('merged board cards cannot be manually blocked', (tester) async {
    final tournament = fixture(boards: 2)
      ..directorModeEnabled = true
      ..directorSchedulingStrategy = 'group'
      ..directorPlayOrderMode = 'fixed_schedule'
      ..directorMultiBoardAssignmentBehavior = 'merge'
      ..directorGroupBoardAssignments['0:A'] = [1, 2];
    const OrderOfPlayController().initializeFixedSchedule(tournament);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentDirectorDashboard(
              tournament: tournament,
              activeStage: 0,
              directorModeEnabled: true,
              onChange: () async {},
              onResult: (_) async {},
              onBlock: (_) async {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final board in [1, 2]) {
      expect(
        find.descendant(
          of: find.byKey(ValueKey('director-board-$board')),
          matching: find.text('Sperren'),
        ),
        findsNothing,
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('simulation keeps manual match starts available', (tester) async {
    final tournament = fixture()
      ..directorModeEnabled = true
      ..directorPlayOrderMode = 'fixed_schedule';
    GroupMatch? startedMatch;
    int? startedBoard;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentDirectorDashboard(
              tournament: tournament,
              activeStage: 0,
              directorModeEnabled: true,
              canOperate: false,
              isSimulationMode: true,
              canStartSimulationMatch: (_, board) => board == 1,
              onChange: () async {},
              onResult: (_) async {},
              onBlock: (_) async {},
              onStartOnBoard: (board, {match}) async {
                startedBoard = board;
                startedMatch = match;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final startButton = find.byTooltip('Partie auf Board 1 starten').first;
    await tester.ensureVisible(startButton);
    await tester.tap(startButton);
    await tester.pumpAndSettle();

    expect(startedBoard, 1);
    expect(startedMatch, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('director-only controls stay hidden when the mode is disabled', (
    tester,
  ) async {
    final tournament = fixture();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentDirectorDashboard(
              tournament: tournament,
              activeStage: 0,
              onChange: () async {},
              onResult: (_) async {},
              onBlock: (_) async {},
              onStartOnBoard: (_, {match}) async {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('director-board-1')), findsNothing);
    expect(find.byKey(const ValueKey('director-player-search')), findsNothing);
    expect(find.textContaining('Schnellstart · Board'), findsNothing);
    expect(find.text('Uhr & Zeiteinstellungen'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  const font = String.fromEnvironment('LAYOUT_PREVIEW_FONT');
  setUpAll(() async {
    if (font.isNotEmpty) {
      await (FontLoader(
        'Roboto',
      )..addFont(File(font).readAsBytes().then(ByteData.sublistView))).load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    }
  });
  for (final size in [
    const Size(320, 568),
    const Size(360, 800),
    const Size(800, 600),
    const Size(800, 360),
    const Size(1440, 900),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('all director sections at $size text $scale', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final boundary = GlobalKey();
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: RepaintBoundary(
              key: boundary,
              child: const DirectorPreview(),
            ),
          ),
        );
        expect(find.text('Übersicht'), findsOneWidget);
        expect(find.textContaining('Aktive Phase:'), findsNothing);
        expect(
          find.textContaining('1/15 Begegnungen in dieser Phase'),
          findsOneWidget,
        );
        expect(find.textContaining('1/15 gesamt'), findsOneWidget);
        expect(find.textContaining('Uhrzeit:'), findsNothing);
        expect(find.textContaining('Spielplan ·'), findsOneWidget);
        expect(
          find.text('Live Ticker - Zuletzt beendete Matches & Neuigkeiten'),
          findsOneWidget,
        );
        expect(find.text('Fortschritt nach Phasen'), findsNothing);
        expect(find.text('180er'), findsOneWidget);
        expect(find.text('3:1'), findsOneWidget);
        expect(tester.takeException(), isNull);
        for (final section in ['Übersicht', 'Boards', 'Begegnungen']) {
          final tab = find.widgetWithText(ChoiceChip, section);
          if (tab.evaluate().isNotEmpty) {
            await tester.ensureVisible(tab);
            await tester.tap(tab);
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull);
          if (font.isNotEmpty) {
            await tester.runAsync(() async {
              final image =
                  await (boundary.currentContext!.findRenderObject()
                          as RenderRepaintBoundary)
                      .toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final file = File(
                'build/layout_previews/Director_${size.width}_${scale}_$section.png',
              );
              await file.parent.create(recursive: true);
              await file.writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          await tester.drag(
            find.byType(SingleChildScrollView).first,
            const Offset(0, -550),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
  const c = OrderOfPlayController();
  test(
    'board recommendations show the best playable group match on each board',
    () {
      final t = fixture(boards: 3);
      final snapshot = TournamentDirectorSnapshot(t, 0);

      final boardOne = snapshot.recommendationForBoard(1);
      final boardTwo = snapshot.recommendationForBoard(2);

      expect(boardOne, isNotNull);
      expect(boardTwo, isNotNull);
      expect(boardOne!.next.entry.match, same(boardTwo!.next.entry.match));
      expect(boardOne.next.board, 1);
      expect(boardTwo.next.board, 2);
      expect(boardOne.alternative, isNotNull);
      expect(boardOne.alternative!.board, 1);
      expect(
        snapshot
            .selectableForBoard(1)
            .any(
              (assignment) => identical(
                assignment.entry.match,
                boardOne.alternative!.entry.match,
              ),
            ),
        isTrue,
      );

      t.blockedBoards.add(1);
      expect(
        TournamentDirectorSnapshot(t, 0).recommendationForBoard(1),
        isNull,
      );
    },
  );
  test('blocked boards excluded in plan, starts and player suggestions', () {
    final t = fixture();
    t.directorModeEnabled = true;
    t.blockedBoards.add(1);
    final schedule = c.plan(t, 0);
    expect(schedule.planned.every((a) => a.board == 2), isTrue);
    expect(c.start(t, 0, schedule.planned.first.entry.match, 1), isFalse);
    expect(c.suggestForPlayer(t, 0, t.players.first)!.board, 2);
    t.blockedBoards.add(2);
    expect(c.plan(t, 0).planned, isEmpty);
    expect(TournamentDirectorSnapshot(t, 0).ready.length, 15);
    expect(c.suggestForPlayer(t, 0, t.players.first), isNull);
    t.blockedBoards.remove(1);
    expect(c.plan(t, 0).planned.length, 15);
  });
  test(
    'disabled director mode ignores director strategy and blocked boards',
    () {
      final t = fixture(boards: 2);
      t.directorSchedulingStrategy = 'group';
      t.blockedBoards.addAll([1, 2]);

      final schedule = c.plan(t, 0);

      expect(schedule.planned, isNotEmpty);
      expect(
        schedule.planned.take(2).map((assignment) => assignment.board).toSet(),
        {1, 2},
      );
    },
  );
  test('board suggestion starts a ready match on a free board', () {
    final t = fixture();
    final suggestion = c.suggestForBoard(t, 0, 2);
    expect(suggestion, isNotNull);
    expect(c.start(t, 0, suggestion!.entry.match, 2), isTrue);
    expect(suggestion.entry.match.boardNumber, 2);
    expect(c.suggestForBoard(t, 0, 2), isNull);
  });
  test(
    'running match can move to a free board without losing its start state',
    () {
      final t = fixture(boards: 3);
      final schedule = c.plan(t, 0);
      final match = schedule.planned.first.entry.match;
      expect(c.start(t, 0, match, 1), isTrue);
      final startedAt = match.startedAt;
      final startedPlayers = match.startedPlayers;

      expect(c.moveRunningMatch(t, 0, match, 3), isTrue);
      expect(match.boardNumber, 3);
      expect(match.startedAt, startedAt);
      expect(match.startedPlayers, startedPlayers);
      expect(c.plan(t, 0).running.single.match, same(match));
    },
  );
  test('running match cannot move to occupied, blocked, or invalid board', () {
    final t = fixture(boards: 3);
    final schedule = c.plan(t, 0);
    final first = schedule.planned[0];
    final second = schedule.planned[1];
    expect(c.start(t, 0, first.entry.match, 1), isTrue);
    expect(c.start(t, 0, second.entry.match, 2), isTrue);
    t.blockedBoards.add(3);

    expect(c.moveRunningMatch(t, 0, first.entry.match, 2), isFalse);
    expect(c.moveRunningMatch(t, 0, first.entry.match, 3), isFalse);
    expect(c.moveRunningMatch(t, 0, first.entry.match, 4), isFalse);
    expect(c.moveRunningMatch(t, 0, second.entry.match, 1), isFalse);
    expect(first.entry.match.boardNumber, 1);
    expect(second.entry.match.boardNumber, 2);
  });
  test('swap keeps both running matches and their start state', () {
    final t = fixture(boards: 3);
    final schedule = c.plan(t, 0);
    final first = schedule.planned[0].entry.match;
    final second = schedule.planned[1].entry.match;
    expect(c.start(t, 0, first, 1), isTrue);
    expect(c.start(t, 0, second, 2), isTrue);
    final firstStartedAt = first.startedAt;
    final secondStartedAt = second.startedAt;
    final firstPlayers = first.startedPlayers;
    final secondPlayers = second.startedPlayers;

    expect(c.swapRunningMatches(t, 0, first, second), isTrue);
    expect(first.boardNumber, 2);
    expect(second.boardNumber, 1);
    expect(first.startedAt, firstStartedAt);
    expect(second.startedAt, secondStartedAt);
    expect(first.startedPlayers, firstPlayers);
    expect(second.startedPlayers, secondPlayers);
    final running = c.plan(t, 0).running;
    expect(
      running.singleWhere((e) => identical(e.match, first)).match.boardNumber,
      2,
    );
    expect(
      running.singleWhere((e) => identical(e.match, second)).match.boardNumber,
      1,
    );

    final restored = CreatedTournament.fromJson(t.toJson());
    final restoredMatches =
        (restored.runStages.first as GroupTournamentRunStage)
            .groups
            .first
            .matches;
    GroupMatch restoredFor(GroupMatch source) => restoredMatches.singleWhere(
      (candidate) =>
          candidate.homePlayer?.name == source.homePlayer?.name &&
          candidate.awayPlayer?.name == source.awayPlayer?.name &&
          candidate.round == source.round,
    );
    expect(restoredFor(first).boardNumber, 2);
    expect(restoredFor(second).boardNumber, 1);
    expect(c.plan(restored, 0).running.length, 2);
  });
  test(
    'moveOrSwapRunningMatch chooses move or swap and reports old boards',
    () {
      final t = fixture(boards: 3);
      final schedule = c.plan(t, 0);
      final first = schedule.planned[0].entry.match;
      final second = schedule.planned[1].entry.match;
      expect(c.start(t, 0, first, 1), isTrue);
      expect(c.start(t, 0, second, 2), isTrue);

      final moved = c.moveOrSwapRunningMatch(t, 0, first, 3);
      expect(moved.moved, isTrue);
      expect(moved.swappedWith, isNull);
      expect(moved.previousBoard, 1);
      expect(first.boardNumber, 3);

      final swapped = c.moveOrSwapRunningMatch(t, 0, first, 2);
      expect(swapped.moved, isTrue);
      expect(swapped.swappedWith, same(second));
      expect(swapped.previousBoard, 3);
      expect(swapped.previousOtherBoard, 2);
      expect(first.boardNumber, 2);
      expect(second.boardNumber, 3);
    },
  );
  test('running match cannot move onto a board occupied in another stage', () {
    final t = fixture(boards: 3);
    final first = c.plan(t, 0).planned.first.entry.match;
    expect(c.start(t, 0, first, 1), isTrue);
    final otherStage = GroupTournamentRunStage(
      name: 'Zweite Phase',
      groupPlayType: 'round_robin',
      qualificationPlan: null,
      tieBreakers: defaultGroupTieBreakers,
      groups: [
        TournamentGroup(
          name: 'B',
          playType: 'round_robin',
          players: t.players,
          matches: [
            GroupMatch(
              homePlayer: t.players[4],
              awayPlayer: t.players[5],
              round: 1,
            ),
          ],
        ),
      ],
    );
    t.runStages.add(otherStage);
    expect(c.start(t, 1, otherStage.groups.first.matches.first, 3), isTrue);
    expect(c.moveRunningMatch(t, 0, first, 3), isFalse);
    expect(first.boardNumber, 1);
  });
  test('search prioritizes running match, excludes completed pairings', () {
    final t = fixture();
    final first = c.plan(t, 0).planned.first;
    c.start(t, 0, first.entry.match, 1);
    var view = TournamentDirectorSnapshot(t, 0);
    expect(
      view.search(t.players.first.name).first.match,
      same(first.entry.match),
    );
    expect(
      view.canStart(
        view.ready.firstWhere(
          (e) => e.players.contains(t.players.first.tournamentIdentity),
        ),
      ),
      isFalse,
    );
    first.entry.match.homeLegs = 3;
    first.entry.match.awayLegs = 1;
    c.resultRecorded(first.entry.match);
    view = TournamentDirectorSnapshot(t, 0);
    expect(
      view
          .search(t.players.first.name)
          .any((e) => identical(e.match, first.entry.match)),
      isFalse,
    );
    t.completedStageIndexes.add(0);
    expect(c.start(t, 0, view.ready.first.match, 2), isFalse);
  });
  test(
    'legacy migration keeps backup and board locks survive reload',
    () async {
      final dir = await Directory.systemTemp.createTemp('director_test');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/tournaments.json');
      final t = fixture();
      await file.writeAsString(
        jsonEncode({
          'schemaVersion': 17,
          'tournaments': [t.toJson()],
        }),
      );
      final storage = TournamentStorage(file: file);
      final loaded = (await storage.loadTournaments()).single;
      expect(loaded.blockedBoards, isEmpty);
      loaded.blockedBoards.add(2);
      await storage.saveTournament(loaded);
      expect((await storage.loadTournaments()).single.blockedBoards, {2});
      expect(await File('${file.path}.v17.bak').exists(), isTrue);
      expect(
        jsonDecode(await file.readAsString())['schemaVersion'],
        TournamentStorage.schemaVersion,
      );
    },
  );
  test('director mode and strategy persist in tournament JSON', () {
    final t = fixture();
    t.directorModeEnabled = true;
    t.directorSchedulingStrategy = 'global';
    final json = t.toJson();
    final restored = CreatedTournament.fromJson(json);
    expect(restored.directorModeEnabled, isTrue);
    expect(restored.directorSchedulingStrategy, 'global');
  });
  test(
    'group strategy clusters matches by group while global strategy keeps urgency-first ordering',
    () {
      final players = [
        for (var i = 1; i <= 8; i++) TournamentPlayer.generated(i),
      ];
      final a1 = PlayEntry(
        GroupMatch(homePlayer: players[0], awayPlayer: players[1], round: 1),
        0,
        'A · Spiel 1',
        'A',
      );
      final a2 = PlayEntry(
        GroupMatch(homePlayer: players[2], awayPlayer: players[3], round: 1),
        0,
        'A · Spiel 2',
        'A',
      );
      final b1 = PlayEntry(
        GroupMatch(homePlayer: players[4], awayPlayer: players[5], round: 1),
        0,
        'B · Spiel 1',
        'B',
      );
      final b2 = PlayEntry(
        GroupMatch(homePlayer: players[6], awayPlayer: players[7], round: 1),
        0,
        'B · Spiel 2',
        'B',
      );

      final ready = [b1, a1, b2, a2];
      final groupSchedule = const BoardSchedulingEngine().schedule(
        all: [a1, a2, b1, b2],
        ready: ready,
        boardCount: 2,
        strategy: 'group',
      );
      final globalSchedule = const BoardSchedulingEngine().schedule(
        all: ready,
        ready: ready,
        boardCount: 2,
        strategy: 'global',
      );

      expect(groupSchedule.first.entry.groupKey, 'A');
      expect(globalSchedule.first.entry.groupKey, 'B');
    },
  );
  test('group strategy keeps each group assigned to its board', () {
    final entries = [
      for (var group = 0; group < 8; group++)
        PlayEntry(
          GroupMatch(
            homePlayer: TournamentPlayer.generated(group * 4 + 1),
            awayPlayer: TournamentPlayer.generated(group * 4 + 2),
            round: 1,
          ),
          0,
          'Gruppe $group',
          'Gruppe $group',
        ),
    ];

    final schedule = const BoardSchedulingEngine().schedule(
      all: entries,
      ready: entries.skip(1).toList(),
      boardCount: 4,
      strategy: 'group',
      assignGroupsToBoards: true,
    );

    for (final assignment in schedule) {
      final group = int.parse(assignment.entry.groupKey!.split(' ').last);
      expect(assignment.board, group % 4 + 1);
    }
    expect(schedule.map((assignment) => assignment.block).toSet().length, 2);
  });
  test('group board assignments survive tournament JSON round trips', () {
    final tournament = fixture(boards: 4)
      ..directorGroupBoardAssignments['0:A'] = [1, 2];

    final restored = CreatedTournament.fromJson(
      jsonDecode(jsonEncode(tournament.toJson())) as Map<String, dynamic>,
    );

    expect(restored.directorGroupBoardAssignments['0:A'], [1, 2]);
  });
  test('explicit group board assignments allow multiple boards per group', () {
    final entries = [
      for (var index = 0; index < 4; index++)
        PlayEntry(
          GroupMatch(
            homePlayer: TournamentPlayer.generated(index * 2 + 1),
            awayPlayer: TournamentPlayer.generated(index * 2 + 2),
            round: 1,
          ),
          0,
          'Gruppe A',
          'A',
        ),
      for (var index = 0; index < 4; index++)
        PlayEntry(
          GroupMatch(
            homePlayer: TournamentPlayer.generated(index * 2 + 11),
            awayPlayer: TournamentPlayer.generated(index * 2 + 12),
            round: 1,
          ),
          0,
          'Gruppe B',
          'B',
        ),
    ];

    final schedule = const BoardSchedulingEngine().schedule(
      all: entries,
      ready: entries,
      boardCount: 4,
      strategy: 'group',
      assignGroupsToBoards: true,
      groupBoardAssignments: const {
        '0:A': {1, 2},
        '0:B': {3, 4},
      },
    );

    expect(schedule, hasLength(entries.length));
    expect(
      schedule
          .where((assignment) => assignment.entry.groupKey == 'A')
          .map((assignment) => assignment.board)
          .toSet(),
      {1, 2},
    );
    expect(
      schedule
          .where((assignment) => assignment.entry.groupKey == 'B')
          .map((assignment) => assignment.board)
          .toSet(),
      {3, 4},
    );
  });
  test(
    'group strategy schedules knockout entries without group assignment',
    () {
      final previousGroupMatch = PlayEntry(
        GroupMatch(
          homePlayer: TournamentPlayer.generated(1),
          awayPlayer: TournamentPlayer.generated(2),
          round: 1,
        ),
        0,
        'Gruppe A',
        'Gruppe A',
      );
      final knockoutMatch = PlayEntry(
        GroupMatch(
          homePlayer: TournamentPlayer.generated(3),
          awayPlayer: TournamentPlayer.generated(4),
          round: 1,
        ),
        1,
        'KO · Runde 1',
      );

      final schedule = const BoardSchedulingEngine().schedule(
        all: [previousGroupMatch, knockoutMatch],
        ready: [knockoutMatch],
        boardCount: 1,
        strategy: 'group',
      );

      expect(schedule.single.entry, same(knockoutMatch));
    },
  );
  testWidgets('director dashboard survives width changes', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: DirectorPreview()));
    expect(find.byType(TournamentDirectorDashboard), findsOneWidget);
    expect(
      find.text('Zweitbildschirm-Modus (TV-Vollbild) öffnen'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
    expect(find.byType(TournamentDirectorDashboard), findsOneWidget);
    expect(
      find.text('Zweitbildschirm-Modus (TV-Vollbild) öffnen'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('recommended match table uses theme-adaptive display palette', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: DirectorPreview()));

    final tiles = find.byWidgetPredicate(
      (widget) =>
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith(
            'recommended-group-',
          ),
    );
    expect(tiles, findsWidgets);
    final decoration =
        tester.widget<Container>(tiles.first).decoration! as BoxDecoration;
    final expectedPalette = TournamentDisplayPalette.forColorScheme(
      ThemeData.light().colorScheme,
    );
    expect(decoration.color, expectedPalette.card);
    expect((decoration.border! as Border).top.color, expectedPalette.border);
    expect(tester.takeException(), isNull);
  });
  testWidgets('dashboard renders the shared next-stage action menu', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    final first = TournamentPlayer.generated(1).copyWith(name: 'Teilnehmer A');
    final second = TournamentPlayer.generated(2).copyWith(name: 'Teilnehmer B');
    final tournament = CreatedTournament(
      name: 'Testturnier',
      players: [first, second],
      stages: const [
        TournamentStage(name: 'Gruppenphase', type: 'groups', groupSizes: [2]),
        TournamentStage(
          name: 'KO',
          type: 'single_knockout',
          knockoutParticipantCount: 2,
        ),
      ],
      runStages: [
        GroupTournamentRunStage(
          name: 'Gruppenphase',
          groupPlayType: 'round_robin',
          groups: [
            TournamentGroup(
              name: 'Gruppe A',
              playType: 'round_robin',
              players: [first, second],
              matches: [
                GroupMatch(homePlayer: first, awayPlayer: second, round: 1),
              ],
            ),
          ],
          qualificationPlan: null,
          tieBreakers: defaultGroupTieBreakers,
        ),
        KnockoutTournamentRunStage(
          name: 'KO',
          rounds: [
            [GroupMatch(round: 1)],
          ],
        ),
      ],
    );
    var previewRequested = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentDirectorDashboard(
              tournament: tournament,
              activeStage: 0,
              onChange: () async {},
              onResult: (_) async {},
              onBlock: (_) async {},
              onCompleteStage: () {},
              onFinishEarly: () {},
              phaseActions: TournamentStageActionsMenu(
                onPreviewNextStage: () => previewRequested = true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('tournament-stage-actions-menu')),
    );
    await tester.pumpAndSettle();

    final previewAction = find.text('Vorschau nächste Phase');
    expect(previewAction, findsOneWidget);
    await tester.tap(previewAction);
    await tester.pumpAndSettle();

    expect(previewRequested, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('dashboard lists open matches and scrollable recent results', (
    tester,
  ) async {
    final tournament = fixture();
    final matches = (tournament.runStages.single as GroupTournamentRunStage)
        .groups
        .single
        .matches;
    for (var index = 0; index < 4; index++) {
      matches[index]
        ..homeLegs = 3
        ..awayLegs = 1
        ..finishedAt = DateTime.utc(2026, 1, index + 1);
    }
    matches[3].boardNumber = 4;
    matches[2].bestPerformances = const [
      BestPerformance(
        type: BestPerformanceType.score180,
        playerName: 'Teilnehmer 3',
        value: 180,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentDirectorDashboard(
              tournament: tournament,
              activeStage: 0,
              onChange: () async {},
              onResult: (_) async {},
              onBlock: (_) async {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final upcoming = find
        .ancestor(
          of: find.textContaining('Spielplan ·'),
          matching: find.byType(Card),
        )
        .first;
    expect(
      find.descendant(
        of: upcoming,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget.key is ValueKey<String> &&
              (widget.key! as ValueKey<String>).value.startsWith(
                'recommended-match-',
              ),
        ),
      ),
      findsNWidgets(11),
    );
    expect(
      find.byKey(const ValueKey('director-recent-results-scroll')),
      findsOneWidget,
    );
    expect(find.byType(ListView), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is RichText &&
            widget.text.toPlainText().contains('besiegte') &&
            widget.text.toPlainText().contains('an Board 4'),
      ),
      findsNothing,
    );
    expect(find.text('Bestleistungen'), findsNothing);
    expect(find.text('Teilnehmer 3 · 180 · 180'), findsNothing);
    expect(find.byTooltip('Ergebnis eintragen'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('director queue marks priority matches with a tooltip', (
    tester,
  ) async {
    final tournament = fixture();
    final matches = (tournament.runStages.single as GroupTournamentRunStage)
        .groups
        .single
        .matches;
    for (final match in matches.take(2)) {
      match
        ..homeLegs = 3
        ..awayLegs = 1;
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentDirectorDashboard(
              tournament: tournament,
              activeStage: 0,
              onChange: () async {},
              onResult: (_) async {},
              onBlock: (_) async {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Priorisierte Partie'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('director can lock and reopen boards directly', (tester) async {
    final tournament = fixture(boards: 2);
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: SingleChildScrollView(
              child: TournamentDirectorDashboard(
                tournament: tournament,
                activeStage: 0,
                directorModeEnabled: true,
                onChange: () async {},
                onResult: (_) async {},
                onBlock: (board) async {
                  setState(() {
                    if (!tournament.blockedBoards.remove(board)) {
                      tournament.blockedBoards.add(board);
                    }
                  });
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final board = find.byKey(const ValueKey('director-board-1'));
    final lock = find.descendant(of: board, matching: find.text('Sperren'));
    await tester.ensureVisible(lock);
    await tester.tap(lock);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: board, matching: find.text('Freigeben')),
      findsOneWidget,
    );
    expect(tournament.blockedBoards, contains(1));

    final unlock = find.descendant(of: board, matching: find.text('Freigeben'));
    await tester.ensureVisible(unlock);
    await tester.tap(unlock);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: board, matching: find.text('Sperren')),
      findsOneWidget,
    );
    expect(tournament.blockedBoards, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('board override starts the selected ready match on that board', (
    tester,
  ) async {
    final tournament = fixture();
    final expectedMatch = const OrderOfPlayController()
        .plan(tournament, 0)
        .planned[1]
        .entry
        .match;
    GroupMatch? startedMatch;
    var startedBoard = -1;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentDirectorDashboard(
              tournament: tournament,
              activeStage: 0,
              directorModeEnabled: true,
              onChange: () async {},
              onResult: (_) async {},
              onBlock: (_) async {},
              onStartOnBoard: (board, {match}) async {
                startedBoard = board;
                startedMatch = match;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final chooseMatch = find.text('Partie wählen').first;
    await tester.ensureVisible(chooseMatch);
    await tester.tap(chooseMatch);
    await tester.pumpAndSettle();
    expect(find.text('Partie für Board 1 auswählen'), findsOneWidget);
    await tester.tap(find.byType(ListTile).at(1));
    await tester.pumpAndSettle();

    expect(startedBoard, 1);
    expect(startedMatch, same(expectedMatch));
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('running board card offers result and reset but not move', (
    tester,
  ) async {
    final tournament = fixture(boards: 3);
    final match = const OrderOfPlayController()
        .plan(tournament, 0)
        .planned
        .first
        .entry
        .match;
    const OrderOfPlayController().start(tournament, 0, match, 1);
    GroupMatch? resetMatch;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentDirectorDashboard(
              tournament: tournament,
              activeStage: 0,
              directorModeEnabled: true,
              onChange: () async {},
              onResult: (_) async {},
              onBlock: (_) async {},
              onResetMatch: (selectedMatch) async {
                resetMatch = selectedMatch;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Board wechseln'), findsNothing);
    final resultButton = find.text('Ergebnis erfassen');
    final resetButton = find.text('Partie zurücksetzen');
    expect(resultButton, findsOneWidget);
    expect(resetButton, findsOneWidget);
    expect(
      tester.getTopLeft(resultButton).dy,
      lessThan(tester.getTopLeft(resetButton).dy),
    );
    await tester.ensureVisible(resetButton);
    await tester.tap(resetButton);
    await tester.pumpAndSettle();

    expect(resetMatch, same(match));
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('running board card offers move and swap', (tester) async {
    final tournament = fixture(boards: 3);
    final controller = const OrderOfPlayController();
    final schedule = controller.plan(tournament, 0);
    final first = schedule.planned[0].entry.match;
    final second = schedule.planned[1].entry.match;
    expect(controller.start(tournament, 0, first, 1), isTrue);
    expect(controller.start(tournament, 0, second, 2), isTrue);
    GroupMatch? movedMatch;
    int? targetBoard;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentDirectorDashboard(
              tournament: tournament,
              activeStage: 0,
              directorModeEnabled: true,
              onChange: () async {},
              onResult: (_) async {},
              onBlock: (_) async {},
              onMoveRunningMatch: (match, board) async {
                movedMatch = match;
                targetBoard = board;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final moveButtons = find.text('Board wechseln');
    expect(moveButtons, findsNWidgets(2));
    await tester.ensureVisible(moveButtons.first);
    await tester.tap(moveButtons.first);
    await tester.pumpAndSettle();

    expect(find.textContaining('Auf Board 3 verschieben'), findsOneWidget);
    expect(find.textContaining('tauschen'), findsWidgets);
    final swapTile = find
        .ancestor(
          of: find.textContaining('tauschen'),
          matching: find.byType(ListTile),
        )
        .first;
    await tester.ensureVisible(swapTile);
    await tester.tap(swapTile);
    await tester.pumpAndSettle();

    expect(movedMatch, isNotNull);
    expect(targetBoard, 2);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'director mode leaves clock and stage controls in the dashboard',
    (tester) async {
      final tournament = fixture();
      final match = const OrderOfPlayController()
          .plan(tournament, 0)
          .planned
          .first
          .entry
          .match;
      const OrderOfPlayController().start(tournament, 0, match, 1);
      var resultRequested = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: TournamentDirectorDashboard(
                tournament: tournament,
                activeStage: 0,
                directorModeEnabled: true,
                onChange: () async {},
                onResult: (_) async {
                  resultRequested = true;
                },
                onBlock: (_) async {},
                onStartClock: () async {
                  tournament.startedAt = DateTime.now();
                },
                onPauseClock: () async {
                  TournamentTiming.togglePause(tournament);
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Turnieruhr starten'), findsNothing);
      expect(find.text('Phase vorzeitig beenden'), findsNothing);

      final recordResult = find.text('Ergebnis erfassen');
      await tester.ensureVisible(recordResult);
      await tester.tap(recordResult);
      await tester.pumpAndSettle();
      expect(resultRequested, isTrue);

      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('director board shows at most three useful recommendations', (
    tester,
  ) async {
    final tournament = fixture(boards: 3);
    final snapshot = TournamentDirectorSnapshot(tournament, 0);
    final recommendation = snapshot.recommendationForBoard(1)!;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentDirectorDashboard(
              tournament: tournament,
              activeStage: 0,
              directorModeEnabled: true,
              onChange: () async {},
              onResult: (_) async {},
              onBlock: (_) async {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final board = find.byKey(const ValueKey('director-board-1'));
    expect(
      find.descendant(of: board, matching: find.text('Nächste Partie')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: board,
        matching: find.text(
          recommendation.next.entry.match.participantShortLabel,
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: board, matching: find.text('Alternative')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: board,
        matching: find.text(
          recommendation.alternative!.entry.match.participantShortLabel,
        ),
      ),
      findsOneWidget,
    );
    final suggestionLabels = tester
        .widgetList<Text>(
          find.descendant(of: board, matching: find.byType(Text)),
        )
        .map((text) => text.data ?? '')
        .where(
          (text) =>
              text == 'Nächste Partie' ||
              text == 'Alternative' ||
              text == 'Weitere',
        );
    expect(suggestionLabels.length, lessThanOrEqualTo(3));

    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('director disables match operations when the stage is locked', (
    tester,
  ) async {
    final tournament = fixture();
    final match = const OrderOfPlayController()
        .plan(tournament, 0)
        .planned
        .first
        .entry
        .match;
    const OrderOfPlayController().start(tournament, 0, match, 1);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentDirectorDashboard(
              tournament: tournament,
              activeStage: 0,
              directorModeEnabled: true,
              canOperate: false,
              onChange: () async {},
              onResult: (_) async {},
              onBlock: (_) async {},
              onStartOnBoard: (_, {match}) async {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Starten'), findsNothing);
    expect(find.text('Schnellstart'), findsNothing);
    expect(find.text('Partie wählen'), findsNothing);
    expect(find.text('Board wechseln'), findsNothing);
    expect(find.text('Ergebnis erfassen'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('director mode no longer shows participant match search', (
    tester,
  ) async {
    final tournament = fixture();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentDirectorDashboard(
              tournament: tournament,
              activeStage: 0,
              directorModeEnabled: true,
              onChange: () async {},
              onResult: (_) async {},
              onBlock: (_) async {},
              onStartOnBoard: (board, {match}) async {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('director-player-search')), findsNothing);
    expect(find.text('Partien eines Teilnehmers finden'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('director board queue starts a match on its assigned board', (
    tester,
  ) async {
    GroupMatch? startedMatch;
    var startedBoard = -1;
    final tournament = fixture();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentDirectorDashboard(
              tournament: tournament,
              activeStage: 0,
              directorModeEnabled: true,
              onChange: () async {},
              onResult: (_) async {},
              onBlock: (_) async {},
              onStartOnBoard: (board, {match}) async {
                startedBoard = board;
                startedMatch = match;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final quickStart = find.byTooltip(RegExp('Partie auf .* starten')).first;
    expect(quickStart, findsOneWidget);
    await tester.ensureVisible(quickStart);
    await tester.tap(quickStart);
    await tester.pumpAndSettle();

    expect(startedBoard, isNot(-1));
    expect(startedMatch, isNotNull);
    final allMatches = (tournament.runStages.single as GroupTournamentRunStage)
        .groups
        .expand((group) => group.matches)
        .toList();
    expect(allMatches.any((match) => identical(match, startedMatch)), isTrue);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('save and synchronization errors stay visible and offer retry', (
    tester,
  ) async {
    var retried = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentDirectorDashboard(
              tournament: fixture(),
              activeStage: 0,
              saveError: 'Nicht gespeichert',
              onChange: () async {
                retried = true;
              },
              onResult: (_) async {},
              onBlock: (_) async {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('Nicht gespeichert').first, findsOneWidget);
    final retryBtn = find.text('Speichern erneut versuchen').first;
    await tester.ensureVisible(retryBtn);
    await tester.tap(retryBtn);
    await tester.pumpAndSettle();
    expect(retried, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('custom league Leitung hides comparison, timing and results', (
    tester,
  ) async {
    final league = LeagueMatch.adjusted(
      homeTeam: 'Heim',
      awayTeam: 'Gast',
      homePlayers: const ['H1'],
      awayPlayers: const ['G1'],
      singlesPerPlayer: 1,
      doublesCount: 0,
    );
    final tournament = CreatedTournament.fromJson({
      ...fixture(boards: 2).toJson(),
      'leagueMatch': league.toJson(),
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentDirectorDashboard(
              tournament: tournament,
              activeStage: 0,
              directorModeEnabled: true,
              onChange: () async {},
              onResult: (_) async {},
              onBlock: (_) async {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Mannschaftsvergleich'), findsNothing);
    expect(find.text('Uhr & Zeiteinstellungen'), findsNothing);
    expect(
      find.text('Live Ticker - Zuletzt beendete Matches & Neuigkeiten'),
      findsNothing,
    );
  });
}
