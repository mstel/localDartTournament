import 'package:dart_tournament_manager/features/league/domain/league_match.dart';
import 'package:dart_tournament_manager/features/tournaments/application/tournament_run_controller.dart';
import 'package:dart_tournament_manager/features/tournaments/data/tournament_storage.dart';
import 'package:dart_tournament_manager/features/tournaments/data/tournament_trash.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/engines/qualification_plan_engine.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/qualification_decision_record.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/tournaments/presentation/widgets/run/running_tournament_rules_panel.dart';
import 'package:dart_tournament_manager/tournament_workspace.dart'
    show ProductionTournamentRuntime, TournamentRunPage;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _rulesTitle = 'Phasenregeln anpassen';
const _panelKey = ValueKey('running-tournament-rules-panel');
const _saveKey = ValueKey('running-rules-save');

class _MemoryTournamentStorage extends TournamentStorage {
  CreatedTournament? _saved;
  int snapshotCount = 0;

  @override
  Future<void> snapshotTournament(
    CreatedTournament tournament, {
    required TournamentTrashReason reason,
    String? note,
  }) async {
    snapshotCount++;
  }

  @override
  Future<void> saveTournament(CreatedTournament tournament) async {
    _saved = CreatedTournament.fromJson(tournament.toJson());
  }

  @override
  Future<List<CreatedTournament>> loadTournaments() async =>
      _saved == null ? const [] : [_saved!];
}

List<GroupMatch> _roundRobin(List<TournamentPlayer> players) => [
  for (var home = 0; home < players.length; home++)
    for (var away = home + 1; away < players.length; away++)
      GroupMatch(
        homePlayer: players[home],
        awayPlayer: players[away],
        round: 1,
      ),
];

CreatedTournament _groupThenKnockoutTournament({
  int qualifiedCount = 4,
  int participantCount = 8,
  List<int> groupSizes = const [4, 4],
  int? knockoutAdvancingCount = 4,
  String knockoutSeedingMode = 'cross',
  List<int> placementPlaces = const [],
}) {
  final players = [
    for (var index = 1; index <= participantCount; index++)
      TournamentPlayer.generated(index),
  ];
  var cursor = 0;
  final groups = <TournamentGroup>[];
  for (var index = 0; index < groupSizes.length; index++) {
    final groupPlayers = players.skip(cursor).take(groupSizes[index]).toList();
    cursor += groupSizes[index];
    groups.add(
      TournamentGroup(
        name: groupLabel(index + 1),
        playType: 'round_robin',
        players: groupPlayers,
        matches: _roundRobin(groupPlayers),
      ),
    );
  }
  final groupStage = TournamentStage(
    name: 'Gruppen',
    type: 'groups',
    groupCount: groupSizes.length,
    groupSizes: groupSizes,
    qualifiedParticipantCount: qualifiedCount,
    qualificationAutoAdjust: true,
    qualificationAdvancementPolicy: 'larger_group',
    groupTieBreakers: defaultGroupTieBreakers,
  );
  final plan = const QualificationPlanEngine().build(
    groupSizes: groupSizes,
    totalQualifiers: qualifiedCount,
    autoAdjust: true,
    advancementPolicy: 'larger_group',
  );
  final knockoutStage = TournamentStage(
    name: 'KO',
    type: 'single_knockout',
    knockoutParticipantCount: qualifiedCount,
    knockoutAdvancingCount: knockoutAdvancingCount,
    knockoutSeedingMode: knockoutSeedingMode,
    placementPlaces: placementPlaces,
  );
  final koPlayers = players.take(qualifiedCount).toList();
  final firstRound = <GroupMatch>[
    for (var i = 0; i < koPlayers.length ~/ 2; i++)
      GroupMatch(
        homePlayer: koPlayers[i],
        awayPlayer: koPlayers[koPlayers.length - 1 - i],
        round: 1,
      ),
  ];
  final knockoutRounds = <List<GroupMatch>>[firstRound];
  var remainingMatches = firstRound.length;
  var knockoutRound = 2;
  while (remainingMatches > 1) {
    remainingMatches = (remainingMatches + 1) ~/ 2;
    knockoutRounds.add(
      List.generate(
        remainingMatches,
        (_) => GroupMatch(round: knockoutRound, label: 'Runde $knockoutRound'),
      ),
    );
    knockoutRound++;
  }
  return CreatedTournament(
    name: 'Gruppen+KO Regeln',
    players: players,
    stages: [groupStage, knockoutStage],
    runStages: [
      GroupTournamentRunStage(
        name: groupStage.name,
        groupPlayType: 'round_robin',
        groups: groups,
        qualificationPlan: plan,
        tieBreakers: defaultGroupTieBreakers,
      ),
      KnockoutTournamentRunStage(
        name: knockoutStage.name,
        participants: koPlayers,
        eliminationLossLimit: 1,
        rounds: knockoutRounds,
      ),
    ],
  );
}

CreatedTournament _groupTournament({
  bool ranking = false,
  Set<int> completedStageIndexes = const {},
  List<TournamentPlayer>? players,
  List<int> groupSizes = const [4, 4],
  int qualifiedCount = 4,
  bool withResult = false,
  LeagueMatch? leagueMatch,
}) {
  final roster =
      players ??
      [
        for (var index = 1; index <= 8; index++)
          TournamentPlayer.generated(index),
      ];
  var cursor = 0;
  final groups = <TournamentGroup>[];
  for (var index = 0; index < groupSizes.length; index++) {
    final groupPlayers = roster.skip(cursor).take(groupSizes[index]).toList();
    cursor += groupSizes[index];
    groups.add(
      TournamentGroup(
        name: groupLabel(index + 1),
        playType: 'round_robin',
        players: groupPlayers,
        matches: _roundRobin(groupPlayers),
      ),
    );
  }
  if (withResult) {
    groups.first.matches.first
      ..homeLegs = 2
      ..awayLegs = 1;
  }
  final config = TournamentStage(
    name: 'Gruppen',
    type: 'groups',
    groupCount: groupSizes.length,
    groupSizes: groupSizes,
    qualifiedParticipantCount: qualifiedCount,
    qualificationAutoAdjust: true,
    qualificationAdvancementPolicy: 'larger_group',
    groupTieBreakers: defaultGroupTieBreakers,
  );
  final plan = const QualificationPlanEngine().build(
    groupSizes: groupSizes,
    totalQualifiers: qualifiedCount,
    autoAdjust: true,
    advancementPolicy: 'larger_group',
  );
  return CreatedTournament(
    name: 'Regeln im Lauf',
    players: roster,
    leagueMatch: leagueMatch,
    countsForRanking: ranking,
    rankingIds: ranking ? const ['club-ranking'] : const [],
    stages: [config],
    runStages: [
      GroupTournamentRunStage(
        name: config.name,
        groupPlayType: 'round_robin',
        groups: groups,
        qualificationPlan: plan,
        tieBreakers: defaultGroupTieBreakers,
      ),
    ],
    completedStageIndexes: Set<int>.from(completedStageIndexes),
  );
}

CreatedTournament _knockoutTournament({
  bool withResult = false,
  int? knockoutAdvancingCount = 4,
  String knockoutSeedingMode = 'cross',
  List<int> placementPlaces = const [],
}) {
  final players = [
    for (var index = 1; index <= 8; index++) TournamentPlayer.generated(index),
  ];
  final firstRound = [
    GroupMatch(homePlayer: players[0], awayPlayer: players[7], round: 1),
    GroupMatch(homePlayer: players[1], awayPlayer: players[6], round: 1),
    GroupMatch(homePlayer: players[2], awayPlayer: players[5], round: 1),
    GroupMatch(homePlayer: players[3], awayPlayer: players[4], round: 1),
  ];
  if (withResult) {
    firstRound.first
      ..homeLegs = 2
      ..awayLegs = 1;
  }
  return CreatedTournament(
    name: 'KO-Regeln im Lauf',
    players: players,
    stages: [
      TournamentStage(
        name: 'KO',
        type: 'single_knockout',
        knockoutParticipantCount: 8,
        knockoutAdvancingCount: knockoutAdvancingCount,
        knockoutSeedingMode: knockoutSeedingMode,
        placementPlaces: placementPlaces,
      ),
    ],
    runStages: [
      KnockoutTournamentRunStage(
        name: 'KO',
        participants: players,
        eliminationLossLimit: 1,
        rounds: [
          firstRound,
          [
            GroupMatch(round: 2, label: 'Halbfinale'),
            GroupMatch(round: 2, label: 'Halbfinale'),
          ],
          [GroupMatch(round: 3, label: 'Finale')],
        ],
      ),
    ],
  );
}

Future<void> _pumpRunPage(
  WidgetTester tester, {
  required CreatedTournament tournament,
  required _MemoryTournamentStorage storage,
  Size size = const Size(1440, 1200),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  Widget home = TournamentRunPage(
    tournament: tournament,
    tournamentStorage: storage,
    runController: TournamentRunController(storage: storage),
  );
  if (textScale != 1) {
    home = MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(textScale),
      ),
      child: home,
    );
  }
  await tester.pumpWidget(MaterialApp(home: home));
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _pumpIsolatedPanel(
  WidgetTester tester, {
  required CreatedTournament tournament,
  required Size size,
  required double textScale,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final draft = RunningRulesDraft.fromStage(tournament.stages.single);
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: RunningTournamentRulesPanel(
                stage: tournament.stages.single,
                draft: draft,
                isLastStage:
                    tournament.stages.length == 1 &&
                    tournament.stages.single.type != 'groups',
                enabled: true,
                saving: false,
                onSave: () {},
                onChanged: () {},
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openSettings(WidgetTester tester) async {
  final settings = find.text('Einstellungen');
  if (settings.evaluate().isNotEmpty) {
    await tester.ensureVisible(settings);
    await tester.tap(settings);
  } else {
    // Bei 200 % Schrift wird die Navigation zum Dropdown; der aktuelle
    // Eintrag ist dann „Übersicht“ und „Einstellungen“ erst im Menü sichtbar.
    final selector = find.byWidgetPredicate(
      (widget) =>
          widget is DropdownButtonFormField &&
          widget.decoration.labelText == 'Turnieransicht',
    );
    await tester.ensureVisible(selector);
    await tester.tap(selector);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Einstellungen').last);
  }
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _expandRulesPanel(WidgetTester tester) async {
  final panel = find.byKey(_panelKey);
  await tester.ensureVisible(panel);
  final outer = find
      .descendant(of: panel, matching: find.byType(ExpansionTile))
      .first;
  await tester.tap(outer);
  await tester.pumpAndSettle();
}

void main() {
  for (final ranking in [false, true]) {
    testWidgets('single group phase hides irrelevant running rules '
        '(ranking=$ranking)', (tester) async {
      final tournament = _groupTournament(ranking: ranking);
      final storage = _MemoryTournamentStorage();
      await _pumpRunPage(tester, tournament: tournament, storage: storage);
      await _openSettings(tester);

      final title = find.text(_rulesTitle);
      final tieBreakers = find.text('Tie Breaker Einstellungen');
      await tester.ensureVisible(tieBreakers);
      await tester.pumpAndSettle();

      expect(title, findsNothing);
      expect(find.byKey(_panelKey), findsNothing);
      expect(tieBreakers, findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('tournament notes are collapsed at the bottom of settings', (
    tester,
  ) async {
    for (final size in [
      const Size(360, 800),
      const Size(800, 600),
      const Size(1440, 900),
    ]) {
      final tournament = _groupTournament();
      final storage = _MemoryTournamentStorage();
      await _pumpRunPage(
        tester,
        tournament: tournament,
        storage: storage,
        size: size,
      );

      expect(
        find.byKey(const ValueKey('tournament-notes-editor')),
        findsNothing,
        reason: 'Viewport $size',
      );
      await _openSettings(tester);

      final notes = find.byKey(const ValueKey('tournament-notes-editor'));
      await tester.ensureVisible(notes);
      await tester.pumpAndSettle();
      expect(notes, findsOneWidget, reason: 'Viewport $size');
      expect(find.text('Notizen speichern'), findsNothing);

      await tester.tap(
        find.descendant(of: notes, matching: find.byType(ExpansionTile)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Notizen speichern'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'Viewport $size');
      await tester.pumpWidget(const SizedBox.shrink());
    }

    await _pumpRunPage(
      tester,
      tournament: _groupTournament(),
      storage: _MemoryTournamentStorage(),
      size: const Size(1440, 900),
      textScale: 2,
    );
    await _openSettings(tester);
    final notes = find.byKey(const ValueKey('tournament-notes-editor'));
    await tester.ensureVisible(notes);
    await tester.pumpAndSettle();
    expect(notes, findsOneWidget);
    await tester.tap(
      find.descendant(of: notes, matching: find.byType(ExpansionTile)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Notizen speichern'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('group management adapts to narrow screens with large text', (
    tester,
  ) async {
    final tournament = _groupTournament();
    await _pumpRunPage(
      tester,
      tournament: tournament,
      storage: _MemoryTournamentStorage(),
      size: const Size(360, 800),
      textScale: 2,
    );
    await _openSettings(tester);

    final groupManagement = find.text('Gruppen verwalten');
    await tester.ensureVisible(groupManagement);
    await tester.pumpAndSettle();
    expect(groupManagement, findsOneWidget);
    expect(find.text('Bearbeiten'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('league and adjusted matches hide the running rules panel', (
    tester,
  ) async {
    final base = _groupTournament();
    final league = CreatedTournament.fromJson({
      ...base.toJson(),
      'leagueMatch': LeagueMatch.adjusted(
        homeTeam: 'Heim',
        awayTeam: 'Gast',
        homePlayers: const ['Teilnehmer 1'],
        awayPlayers: const ['Teilnehmer 2'],
        singlesPerPlayer: 1,
        doublesCount: 0,
      ).toJson(),
    });
    final storage = _MemoryTournamentStorage();
    await _pumpRunPage(tester, tournament: league, storage: storage);
    await _openSettings(tester);

    expect(find.byKey(_panelKey), findsNothing);
    expect(find.text(_rulesTitle), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('team tournaments hide the running rules panel', (tester) async {
    final teams = [
      TournamentPlayer.team([
        TournamentPlayer.generated(1),
        TournamentPlayer.generated(2),
      ]),
      TournamentPlayer.team([
        TournamentPlayer.generated(3),
        TournamentPlayer.generated(4),
      ]),
    ];
    final tournament = _groupTournament(
      players: teams,
      groupSizes: const [2],
      qualifiedCount: 1,
    );
    final storage = _MemoryTournamentStorage();
    await _pumpRunPage(tester, tournament: tournament, storage: storage);
    await _openSettings(tester);

    expect(find.byKey(_panelKey), findsNothing);
    expect(find.text(_rulesTitle), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('last group phase omits the empty rules panel', (tester) async {
    final tournament = _groupTournament();
    await _pumpRunPage(
      tester,
      tournament: tournament,
      storage: _MemoryTournamentStorage(),
      size: const Size(1440, 1400),
    );
    await _openSettings(tester);

    expect(find.byKey(_panelKey), findsNothing);
    expect(find.text(_rulesTitle), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('knockout rules edit draw mode and placement games and persist', (
    tester,
  ) async {
    final tournament = _knockoutTournament();
    final storage = _MemoryTournamentStorage();
    await _pumpRunPage(
      tester,
      tournament: tournament,
      storage: storage,
      size: const Size(1440, 1400),
    );
    await _openSettings(tester);
    await _expandRulesPanel(tester);

    final panel = find.byKey(_panelKey);
    expect(
      find.descendant(of: panel, matching: find.text('Auslosungsmethode')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: panel,
        matching: find.text('Optionale Platzierungsspiele'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('running-knockout-play-fully')),
      findsNothing,
    );
    // The final KO phase does not expose an advancing-count control.
    expect(
      find.byKey(const ValueKey('knockout-advancing-count-field')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('running-placement-place-3')),
      findsOneWidget,
    );

    final seeding = find.byKey(const ValueKey('running-knockout-seeding-mode'));
    await tester.ensureVisible(seeding);
    await tester.tap(seeding);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leistungsbasierte Setzliste (ELO)').last);
    await tester.pumpAndSettle();

    final fifthPlace = find.byKey(const ValueKey('running-placement-place-5'));
    await tester.ensureVisible(fifthPlace);
    await tester.tap(fifthPlace);
    await tester.pumpAndSettle();
    expect(tester.widget<FilterChip>(fifthPlace).selected, isTrue);

    final save = find.byKey(_saveKey);
    await tester.ensureVisible(save);
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(tournament.stages.single.knockoutSeedingMode, 'elo');
    expect(tournament.stages.single.placementPlaces, [5]);
    final runStage = tournament.runStages.single as KnockoutTournamentRunStage;
    expect(
      runStage.placementMatches.map((match) => match.placementRank),
      contains(5),
    );

    final persisted = await storage.loadTournaments();
    expect(persisted, hasLength(1));
    expect(persisted.single.stages.single.knockoutSeedingMode, 'elo');
    expect(persisted.single.stages.single.placementPlaces, [5]);
    final persistedRun =
        persisted.single.runStages.single as KnockoutTournamentRunStage;
    expect(
      persistedRun.placementMatches.map((match) => match.placementRank),
      contains(5),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'running KO settings hide play-fully but keep placement games editable',
    (tester) async {
      final tournament = _knockoutTournament(knockoutAdvancingCount: null);
      final storage = _MemoryTournamentStorage();
      await _pumpRunPage(
        tester,
        tournament: tournament,
        storage: storage,
        size: const Size(1440, 1400),
      );
      await _openSettings(tester);
      await _expandRulesPanel(tester);

      final panel = find.byKey(_panelKey);
      expect(
        find.byKey(const ValueKey('running-knockout-play-fully')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: panel,
          matching: find.text('Turnierform vollständig ausspielen'),
        ),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('running-placement-place-3')),
        findsOneWidget,
      );

      final thirdPlace = find.byKey(
        const ValueKey('running-placement-place-3'),
      );
      await tester.ensureVisible(thirdPlace);
      await tester.tap(thirdPlace);
      await tester.pumpAndSettle();
      expect(tester.widget<FilterChip>(thirdPlace).selected, isTrue);

      final save = find.byKey(_saveKey);
      await tester.ensureVisible(save);
      expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(tournament.stages.single.knockoutAdvancingCount, isNull);
      expect(tournament.stages.single.placementPlaces, contains(3));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('rules panel is disabled after the source phase is completed', (
    tester,
  ) async {
    final tournament = _groupTournament(completedStageIndexes: const {0});
    final storage = _MemoryTournamentStorage();
    await _pumpRunPage(
      tester,
      tournament: tournament,
      storage: storage,
      size: const Size(1440, 1400),
    );
    await _openSettings(tester);

    expect(find.byKey(_panelKey), findsNothing);
    expect(find.text(_rulesTitle), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('group phase rules can add third-place match for 11 players', (
    tester,
  ) async {
    final tournament = _groupThenKnockoutTournament(
      qualifiedCount: 8,
      participantCount: 11,
      groupSizes: const [6, 5],
    );
    final storage = _MemoryTournamentStorage();
    await _pumpRunPage(
      tester,
      tournament: tournament,
      storage: storage,
      size: const Size(1440, 1600),
    );
    await _openSettings(tester);
    await _expandRulesPanel(tester);

    final panel = find.byKey(_panelKey);
    expect(
      find.descendant(of: panel, matching: find.text('Folgephase: KO')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: panel, matching: find.text('Auslosungsmethode')),
      findsOneWidget,
    );

    final qualifierField = find.byKey(
      const ValueKey('group-qualifier-count-field'),
    );
    await tester.ensureVisible(qualifierField);
    await tester.enterText(qualifierField, '8');
    await tester.pumpAndSettle();

    final seeding = find.byKey(const ValueKey('running-knockout-seeding-mode'));
    await tester.ensureVisible(seeding);
    await tester.tap(seeding);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leistungsbasierte Setzliste (ELO)').last);
    await tester.pumpAndSettle();

    final thirdPlace = find.byKey(const ValueKey('running-placement-place-3'));
    await tester.ensureVisible(thirdPlace);
    await tester.tap(thirdPlace);
    await tester.pumpAndSettle();

    final save = find.byKey(_saveKey);
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(tournament.stages[0].qualifiedParticipantCount, 8);
    expect(tournament.stages[1].knockoutParticipantCount, 8);
    expect(tournament.stages[1].knockoutBracketSize, 8);
    expect(tournament.stages[1].knockoutSeedingMode, 'elo');
    expect(tournament.stages[1].placementPlaces, contains(3));
    final koRun = tournament.runStages[1] as KnockoutTournamentRunStage;
    expect(koRun.rounds.first.length, 4);
    expect(
      koRun.placementMatches.map((match) => match.placementRank),
      contains(3),
    );
    final persisted = await storage.loadTournaments();
    expect(persisted.single.stages[1].placementPlaces, contains(3));
    final persistedKo =
        persisted.single.runStages[1] as KnockoutTournamentRunStage;
    expect(
      persistedKo.placementMatches.map((match) => match.placementRank),
      contains(3),
    );
  });

  testWidgets('live rules reject more qualifiers than the group field', (
    tester,
  ) async {
    final tournament = _groupThenKnockoutTournament(
      qualifiedCount: 8,
      participantCount: 11,
      groupSizes: const [6, 5],
    );
    final storage = _MemoryTournamentStorage();
    await _pumpRunPage(
      tester,
      tournament: tournament,
      storage: storage,
      size: const Size(1440, 1600),
    );
    await _openSettings(tester);
    await _expandRulesPanel(tester);

    final qualifierField = find.byKey(
      const ValueKey('group-qualifier-count-field'),
    );
    await tester.ensureVisible(qualifierField);
    await tester.enterText(qualifierField, '12');
    await tester.pumpAndSettle();
    expect(
      find.text('Es können höchstens 11 Teilnehmende weiterkommen.'),
      findsOneWidget,
    );

    final save = find.byKey(_saveKey);
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(tournament.stages.first.qualifiedParticipantCount, 8);
    expect(tournament.stages[1].knockoutParticipantCount, 8);
    expect(storage.snapshotCount, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'running rules can select a top-16 main field for 20 qualifiers',
    (tester) async {
      final tournament = _groupThenKnockoutTournament(
        qualifiedCount: 20,
        participantCount: 40,
        groupSizes: List<int>.filled(10, 4),
        knockoutAdvancingCount: null,
      );
      tournament.runStages[1] = ProductionTournamentRuntime(
        tournament,
      ).build(tournament.stages[1], tournament.players.take(20).toList());
      final storage = _MemoryTournamentStorage();
      await _pumpRunPage(
        tester,
        tournament: tournament,
        storage: storage,
        size: const Size(1440, 1600),
      );
      await _openSettings(tester);
      await _expandRulesPanel(tester);

      final bracketSize = find.byKey(
        const ValueKey('running-knockout-bracket-size-20'),
      );
      await tester.ensureVisible(bracketSize);
      await tester.tap(bracketSize);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Top 16 nach Qualifikationsrunde').last);
      await tester.pumpAndSettle();
      final save = find.byKey(_saveKey);
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(tournament.stages[1].knockoutBracketSize, 16);
      final koRun = tournament.runStages[1] as KnockoutTournamentRunStage;
      expect(koRun.rounds.first, hasLength(16));
      expect(
        koRun.rounds.first.where(
          (match) => match.homePlayer == null || match.awayPlayer == null,
        ),
        hasLength(12),
      );
      expect(
        koRun.rounds.first.where(
          (match) => match.homePlayer != null && match.awayPlayer != null,
        ),
        hasLength(4),
      );
      expect(tester.takeException(), isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'changing qualification rules previews and confirms a downstream reset',
    (tester) async {
      final tournament = _groupThenKnockoutTournament();
      final knockout = tournament.runStages[1] as KnockoutTournamentRunStage;
      knockout.rounds.first.first
        ..homeLegs = 2
        ..awayLegs = 1;
      final storage = _MemoryTournamentStorage();
      await _pumpRunPage(
        tester,
        tournament: tournament,
        storage: storage,
        size: const Size(1440, 1600),
      );
      await _openSettings(tester);
      await _expandRulesPanel(tester);

      final qualifierField = find.byKey(
        const ValueKey('group-qualifier-count-field'),
      );
      await tester.ensureVisible(qualifierField);
      await tester.enterText(qualifierField, '6');
      await tester.pumpAndSettle();
      final save = find.byKey(_saveKey);
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(find.text('Folgephasen neu aufsetzen?'), findsOneWidget);
      expect(find.text('Bisherige Ergebnisse: 1'), findsOneWidget);
      expect(knockout.rounds.first.first.homeLegs, 2);
      expect(storage.snapshotCount, 0);

      await tester.tap(find.text('Folgephasen zurücksetzen'));
      await tester.pumpAndSettle();

      expect(storage.snapshotCount, 1);
      expect(tournament.stages.first.qualifiedParticipantCount, 6);
      final resetKnockout =
          tournament.runStages[1] as KnockoutTournamentRunStage;
      final resetParticipants = resetKnockout.rounds
          .expand((round) => round)
          .expand((match) => [match.homePlayer, match.awayPlayer])
          .whereType<TournamentPlayer>()
          .toSet();
      expect(resetParticipants, hasLength(6));
      expect(resetKnockout.rounds.first.first.hasResult, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'two 4-player groups can add third-place match before and after a result',
    (tester) async {
      for (final recordGroupResult in [false, true]) {
        final tournament = _groupThenKnockoutTournament(
          qualifiedCount: 4,
          participantCount: 8,
          groupSizes: const [4, 4],
          knockoutAdvancingCount: 4,
        );
        if (recordGroupResult) {
          final group = (tournament.runStages.first as GroupTournamentRunStage)
              .groups
              .first;
          group.matches.first
            ..homeLegs = 3
            ..awayLegs = 1
            ..finishedAt = DateTime(2026, 8, 1, 18);
          tournament
            ..startedAt = DateTime(2026, 8, 1, 17)
            ..plannedMinutes = 180;
        }
        final storage = _MemoryTournamentStorage();
        await _pumpRunPage(
          tester,
          tournament: tournament,
          storage: storage,
          size: const Size(1440, 1600),
        );
        await _openSettings(tester);
        await _expandRulesPanel(tester);

        final thirdPlace = find.byKey(
          const ValueKey('running-placement-place-3'),
        );
        await tester.ensureVisible(thirdPlace);
        await tester.tap(thirdPlace);
        await tester.pumpAndSettle();
        final save = find.byKey(_saveKey);
        await tester.ensureVisible(save);
        await tester.tap(save);
        await tester.pumpAndSettle();

        expect(tournament.stages[1].placementPlaces, contains(3));
        expect(
          (tournament.runStages[1] as KnockoutTournamentRunStage)
              .placementMatches
              .map((match) => match.placementRank),
          contains(3),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  testWidgets(
    'qualification playoffs advance their winners into the configured final',
    (tester) async {
      final tournament = _groupThenKnockoutTournament(
        qualifiedCount: 16,
        participantCount: 24,
        groupSizes: const [12, 12],
        knockoutAdvancingCount: 16,
      );
      final statuses = <String, String>{
        for (var group = 1; group <= 2; group++)
          for (var place = 7; place <= 12; place++)
            qualificationPlaceKey(group, place):
                QualificationPlaceStatus.playoff.jsonValue,
      };
      final qualificationPlan = const QualificationPlanEngine().build(
        groupSizes: const [12, 12],
        totalQualifiers: 16,
        autoAdjust: false,
        advancementPolicy: 'automatic',
        fixedByGroup: const [6, 6],
        placeStatuses: parseQualificationPlaceStatuses(statuses),
      );
      final groupStage = tournament.stages.first.withRunningRules(
        qualifiedParticipantCount: 16,
        qualificationAutoAdjust: false,
        qualificationAdvancementPolicy: 'automatic',
        qualifiersByGroup: const [],
        fixedQualifiersByGroup: const [6, 6],
        extraQualifierRank: null,
        extraQualifierCount: null,
        qualificationPlaceStatuses: statuses,
        knockoutAdvancingCount: tournament.stages[1].knockoutAdvancingCount,
        knockoutSeedingMode: tournament.stages[1].knockoutSeedingMode,
        placementPlaces: tournament.stages[1].placementPlaces,
      );
      tournament.stages[0] = groupStage;
      final groupRunStage =
          tournament.runStages.first as GroupTournamentRunStage;
      tournament.runStages[0] = GroupTournamentRunStage(
        name: groupRunStage.name,
        groupPlayType: groupRunStage.groupPlayType,
        groups: groupRunStage.groups,
        qualificationPlan: qualificationPlan,
        tieBreakers: groupRunStage.tieBreakers,
      );
      var finishMinute = 0;
      for (final group in groupRunStage.groups) {
        for (final match in group.matches) {
          match
            ..homeLegs = 3
            ..awayLegs = 0
            ..finishedAt = DateTime(2026, 8, 1, 18, finishMinute++);
        }
      }
      tournament
        ..startedAt = DateTime(2026, 8, 1, 17)
        ..plannedMinutes = 180;

      final storage = _MemoryTournamentStorage();
      await _pumpRunPage(
        tester,
        tournament: tournament,
        storage: storage,
        size: const Size(1440, 1600),
      );
      final finishGroup = find.text('Phase abschließen').last;
      await tester.ensureVisible(finishGroup);
      await tester.tap(finishGroup);
      await tester.pumpAndSettle();

      expect(tournament.stages, hasLength(3));
      expect(tournament.stages[1].type, 'qualification_playoff');
      expect(tournament.stages[1].knockoutAdvancingCount, 4);
      expect(tournament.runStages[1], isA<KnockoutTournamentRunStage>());
      final initialPlayoffRun =
          tournament.runStages[1] as KnockoutTournamentRunStage;
      expect(initialPlayoffRun.isQualificationPlayoff, isTrue);
      expect(
        initialPlayoffRun.qualificationPlayoffQualifiedPlayers,
        hasLength(12),
      );
      expect(initialPlayoffRun.rounds, hasLength(2));
      expect(initialPlayoffRun.rounds.first, hasLength(6));
      expect(
        initialPlayoffRun.rounds.first.where((match) => match.hasPlayers),
        hasLength(6),
      );
      expect(tournament.activeStageIndex, 1);

      await _openSettings(tester);
      await _expandRulesPanel(tester);
      final thirdPlace = find.byKey(
        const ValueKey('running-placement-place-3'),
      );
      await tester.ensureVisible(thirdPlace);
      await tester.tap(thirdPlace);
      await tester.pumpAndSettle();
      final save = find.byKey(_saveKey);
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(tournament.stages[2].placementPlaces, contains(3));
      expect(
        (tournament.runStages[2] as KnockoutTournamentRunStage).placementMatches
            .map((match) => match.placementRank),
        contains(3),
      );

      final playoffRun = tournament.runStages[1] as KnockoutTournamentRunStage;
      expect(tournament.stages[1].knockoutAdvancingCount, 4);
      final playoffRuntime = ProductionTournamentRuntime(tournament);
      playoffRuntime.activate(1);
      var playoffGuard = 0;
      while (playoffRuntime.hasOpen(playoffRun) && playoffGuard++ < 10) {
        for (final match
            in playoffRuntime
                .matches(playoffRun)
                .where((match) => match.hasPlayers && !match.isResolved)) {
          match
            ..homeLegs = 3
            ..awayLegs = 1
            ..finishedAt = DateTime(2026, 8, 1, 20, finishMinute++);
        }
        playoffRuntime.advance();
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await _pumpRunPage(
        tester,
        tournament: tournament,
        storage: storage,
        size: const Size(1440, 1600),
      );
      final finishPlayoffs = find.text('Phase abschließen').last;
      await tester.ensureVisible(finishPlayoffs);
      await tester.tap(finishPlayoffs);
      await tester.pumpAndSettle();

      expect(tournament.activeStageIndex, 2);
      expect(tournament.stages[2].knockoutParticipantCount, 16);
      final finalRun = tournament.runStages[2] as KnockoutTournamentRunStage;
      expect(
        finalRun.rounds.first
            .expand((match) => [match.homePlayer, match.awayPlayer])
            .whereType<TournamentPlayer>()
            .toSet(),
        hasLength(16),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    '4-player final KO phase can add a third-place match before its first result',
    (tester) async {
      final tournament =
          _groupThenKnockoutTournament(
              qualifiedCount: 4,
              participantCount: 8,
              groupSizes: const [4, 4],
              knockoutAdvancingCount: 4,
            )
            ..activeStageIndex = 1
            ..completedStageIndexes.add(0);
      final storage = _MemoryTournamentStorage();
      await _pumpRunPage(
        tester,
        tournament: tournament,
        storage: storage,
        size: const Size(1440, 1600),
      );
      await _openSettings(tester);
      await _expandRulesPanel(tester);

      final thirdPlace = find.byKey(
        const ValueKey('running-placement-place-3'),
      );
      await tester.ensureVisible(thirdPlace);
      await tester.tap(thirdPlace);
      await tester.pumpAndSettle();
      final save = find.byKey(_saveKey);
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(tournament.stages[1].placementPlaces, contains(3));
      expect(
        (tournament.runStages[1] as KnockoutTournamentRunStage).placementMatches
            .map((match) => match.placementRank),
        contains(3),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('settings view hides phase switcher', (tester) async {
    final tournament = _groupThenKnockoutTournament();
    final storage = _MemoryTournamentStorage();
    await _pumpRunPage(tester, tournament: tournament, storage: storage);
    expect(find.byKey(const ValueKey('stage-phase-switcher')), findsOneWidget);
    await _openSettings(tester);
    expect(find.byKey(const ValueKey('stage-phase-switcher')), findsNothing);
    expect(find.byKey(_panelKey), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('settings expose saved qualification decision details', (
    tester,
  ) async {
    final tournament = _groupTournament();
    tournament.qualificationDecisionLog.add(
      QualificationDecisionRecord(
        id: 'decision-1',
        createdAt: DateTime.utc(2026, 1, 1),
        stageIndex: 0,
        stageName: 'Gruppen',
        action: 'random',
        reason: 'Gleichstand auf der Qualifikationsgrenze',
        tieBreakers: const ['points', 'elo'],
        participants: const [
          QualificationDecisionParticipant(
            playerId: 'player-1',
            playerName: 'Spieler 1',
            groupName: 'Gruppe A',
            place: 2,
            activeValues: {'points': '6', 'elo': '1200'},
          ),
        ],
        seed: 945,
        resolvedOrder: const ['player-1'],
      ),
    );
    await _pumpRunPage(
      tester,
      tournament: tournament,
      storage: _MemoryTournamentStorage(),
    );
    await _openSettings(tester);

    expect(find.text('Qualifikationsentscheidungen'), findsOneWidget);
    await tester.ensureVisible(find.text('Qualifikationsentscheidungen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Qualifikationsentscheidungen'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Gleichstand auf der Qualifikationsgrenze'),
      findsOneWidget,
    );
    expect(find.textContaining('Zufalls-Seed: 945'), findsOneWidget);
    expect(find.textContaining('Matchpunkte: 6'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'knockout rules remain editable while phase has results but is not completed',
    (tester) async {
      final tournament = _knockoutTournament(withResult: true);
      final storage = _MemoryTournamentStorage();
      await _pumpRunPage(
        tester,
        tournament: tournament,
        storage: storage,
        size: const Size(1440, 1400),
      );
      await _openSettings(tester);
      await _expandRulesPanel(tester);

      final panel = find.byKey(_panelKey);
      final rulesWidget = find
          .ancestor(
            of: panel,
            matching: find.byType(RunningTournamentRulesPanel),
          )
          .first;
      expect(
        tester.widget<RunningTournamentRulesPanel>(rulesWidget).enabled,
        isTrue,
      );
      final seeding = find.byKey(
        const ValueKey('running-knockout-seeding-mode'),
      );
      await tester.ensureVisible(seeding);
      expect(
        tester.widget<DropdownButtonFormField<String>>(seeding).onChanged,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final size in [
    const Size(360, 800),
    const Size(800, 600),
    const Size(1440, 900),
  ]) {
    testWidgets('rules panel renders at $size with 200% text', (tester) async {
      final tournament = _knockoutTournament();
      await _pumpIsolatedPanel(
        tester,
        tournament: tournament,
        size: size,
        textScale: 2,
      );
      await _expandRulesPanel(tester);

      expect(find.byKey(_panelKey), findsOneWidget);
      expect(find.text(_rulesTitle), findsOneWidget);
      expect(find.text('Auslosungsmethode'), findsOneWidget);
      expect(find.text('Optionale Platzierungsspiele'), findsOneWidget);
      // Play-fully toggle is hidden in running KO settings.
      expect(
        find.byKey(const ValueKey('running-placement-place-3')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final size in [
    const Size(360, 800),
    const Size(800, 600),
    const Size(1440, 900),
  ]) {
    testWidgets('group qualification details render at $size with 200% text', (
      tester,
    ) async {
      final tournament = _groupTournament();
      await _pumpIsolatedPanel(
        tester,
        tournament: tournament,
        size: size,
        textScale: 2,
      );
      await _expandRulesPanel(tester);
      final details = find.byKey(
        const ValueKey('running-rules-qualification-details'),
      );
      await tester.ensureVisible(details);
      await tester.tap(details);
      await tester.pumpAndSettle();

      expect(find.text('Weiterkommensregel'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
