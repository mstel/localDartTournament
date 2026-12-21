import 'package:dart_tournament_manager/features/tournaments/application/tournament_creation_controller.dart';
import 'package:dart_tournament_manager/features/tournaments/data/tournament_storage.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('final group or Swiss qualifiers require a follow-up stage', () {
    const groupsWithQualifiers = TournamentStage(
      name: 'Gruppenphase',
      type: 'groups',
      qualifiedParticipantCount: 4,
    );
    const swissWithQualifiers = TournamentStage(
      name: 'Schweizer System',
      type: 'swiss',
      qualifiedParticipantCount: 4,
    );
    const knockout = TournamentStage(name: 'KO', type: 'single_knockout');

    expect(
      TournamentCreationController.finalStageAdvancementError([
        groupsWithQualifiers,
      ]),
      contains('4 Weiterkommende'),
    );
    expect(
      TournamentCreationController.finalStageAdvancementError([
        swissWithQualifiers,
      ]),
      contains('4 Weiterkommende'),
    );
    expect(
      TournamentCreationController.finalStageAdvancementError([
        groupsWithQualifiers,
        knockout,
      ]),
      isNull,
    );
    expect(
      TournamentCreationController.finalStageAdvancementError([
        const TournamentStage(name: 'Einzelphase', type: 'groups'),
      ]),
      isNull,
    );
  });

  test('a terminal group stage with zero qualifiers is valid', () {
    const finalGroups = TournamentStage(
      name: 'Finale',
      type: 'groups',
      qualifiedParticipantCount: 0,
    );

    expect(
      TournamentCreationController.finalStageAdvancementError([finalGroups]),
      isNull,
    );
  });

  test(
    'new tournaments default to four boards and persist before returning',
    () async {
      final storage = _RecordingTournamentStorage();
      final tournament = await TournamentCreationController(storage: storage)
          .createTournament(
            name: 'Testturnier',
            players: const [],
            stages: const [],
            runStages: const [],
          );

      expect(tournament.boardCount, 4);
      expect(storage.savedTournament, same(tournament));
    },
  );

  test('new Swiss stages receive a persisted nonzero pairing seed', () {
    final swiss = TournamentStage(
      name: 'Swiss',
      type: 'swiss',
      swissFirstRoundMode: 'random',
    );
    const groups = TournamentStage(name: 'Gruppen', type: 'groups');

    final seeded = TournamentCreationController.assignSwissPairingSeeds([
      swiss,
      groups,
    ], seedGenerator: () => 73421);

    expect(seeded.first.swissFirstRoundSeed, 73421);
    expect(seeded.first.swissFirstRoundAlgorithmVersion, 2);
    expect(seeded.last, same(groups));
    expect(
      TournamentStage.fromJson(seeded.first.toJson()).swissFirstRoundSeed,
      73421,
    );
  });

  test('existing Swiss seeds are preserved when preparing stages', () {
    final existing = TournamentStage(
      name: 'Swiss',
      type: 'swiss',
      swissFirstRoundSeed: 7,
      swissFirstRoundAlgorithmVersion: 1,
    );

    final seeded = TournamentCreationController.assignSwissPairingSeeds([
      existing,
    ], seedGenerator: () => 99);

    expect(seeded.single.swissFirstRoundSeed, 7);
    expect(seeded.single.swissFirstRoundAlgorithmVersion, 1);
  });

  test('new tournament saves its previewed duration and match count', () async {
    final storage = _RecordingTournamentStorage();
    final tournament = await TournamentCreationController(storage: storage)
        .createTournament(
          name: 'Zeitgeplant',
          players: const [],
          stages: const [],
          runStages: const [],
          plannedMinimumMinutes: 90,
          plannedMinutes: 150,
          plannedMatches: 42,
          planningParameterSnapshot: const {
            'minutes501DoubleOut': 4,
            'boardIdleMinutes': 5,
          },
        );

    final restored = CreatedTournament.fromJson(tournament.toJson());
    expect(restored.plannedMinimumMinutes, 90);
    expect(restored.plannedMinutes, 150);
    expect(restored.plannedMatches, 42);
    expect(restored.planningParameterSnapshot, {
      'minutes501DoubleOut': 4,
      'boardIdleMinutes': 5,
    });
  });

  test(
    'automatically assigned multiple groups are queued for the second screen',
    () async {
      final firstPlayer = TournamentPlayer.generated(1);
      final secondPlayer = TournamentPlayer.generated(2);
      final stage = const TournamentStage(
        name: 'Gruppenphase',
        type: 'groups',
        groupAssignmentMode: 'random',
      );
      final runStage = GroupTournamentRunStage(
        name: 'Gruppenphase',
        groupPlayType: 'round_robin',
        groups: [
          TournamentGroup(
            name: 'Gruppe A',
            playType: 'round_robin',
            players: [firstPlayer],
            matches: const [],
          ),
          TournamentGroup(
            name: 'Gruppe B',
            playType: 'round_robin',
            players: [secondPlayer],
            matches: const [],
          ),
        ],
        qualificationPlan: null,
        tieBreakers: const [],
      );
      final tournament =
          await TournamentCreationController(
            storage: _RecordingTournamentStorage(),
          ).createTournament(
            name: 'Testturnier',
            players: [firstPlayer, secondPlayer],
            stages: [stage],
            runStages: [runStage],
          );

      final request = tournament.secondScreenGroupAssignment;
      expect(request, isNotNull);
      expect(request!.modeLabel, 'Zufällig');
      expect(request.consumed, isFalse);
      expect(request.groups.map((group) => group.name).toList(), [
        'Gruppe A',
        'Gruppe B',
      ]);
      expect(request.groups.map((group) => group.members.single).toList(), [
        firstPlayer.name,
        secondPlayer.name,
      ]);
    },
  );

  test(
    'single or manually assigned groups do not create an initial notice',
    () async {
      final player = TournamentPlayer.generated(1);
      final group = TournamentGroup(
        name: 'Gruppe A',
        playType: 'round_robin',
        players: [player],
        matches: const [],
      );
      Future<CreatedTournament> create(
        String mode,
        List<TournamentGroup> groups,
      ) => TournamentCreationController(storage: _RecordingTournamentStorage())
          .createTournament(
            name: 'Testturnier',
            players: [player],
            stages: [
              TournamentStage(
                name: 'Gruppenphase',
                type: 'groups',
                groupAssignmentMode: mode,
              ),
            ],
            runStages: [
              GroupTournamentRunStage(
                name: 'Gruppenphase',
                groupPlayType: 'round_robin',
                groups: groups,
                qualificationPlan: null,
                tieBreakers: const [],
              ),
            ],
          );

      expect(
        (await create('random', [group])).secondScreenGroupAssignment,
        isNull,
      );
      expect(
        (await create('manual', [
          group,
          TournamentGroup(
            name: 'Gruppe B',
            playType: 'round_robin',
            players: const [],
            matches: const [],
          ),
        ])).secondScreenGroupAssignment,
        isNull,
      );
    },
  );

  test(
    'updating configuration keeps the tournament identity and resets run state',
    () async {
      final storage = _RecordingTournamentStorage();
      final existing = CreatedTournament(
        id: 'existing-id',
        name: 'Altes Turnier',
        players: const [],
        stages: const [],
        runStages: const [],
        activeStageIndex: 1,
        boardCount: 2,
        startedAt: DateTime(2026),
        finishedAt: DateTime(2026),
        pausedAt: DateTime(2026),
        completedStageIndexes: {0},
        blockedBoards: {1},
        totalPausedSeconds: 30,
        planningParameterSnapshot: const {
          'minutes501DoubleOut': 4,
          'boardIdleMinutes': 5,
        },
      );

      final updated = await TournamentCreationController(storage: storage)
          .updateTournament(
            existing,
            name: 'Aktualisiertes Turnier',
            players: const [],
            stages: const [],
            runStages: const [],
            boardCount: 3,
            countsForRanking: false,
            rankingIds: const [],
            settingsChanged: true,
          );

      expect(updated.id, existing.id);
      expect(updated.name, 'Aktualisiertes Turnier');
      expect(updated.boardCount, 3);
      expect(updated.activeStageIndex, 0);
      expect(updated.completedStageIndexes, isEmpty);
      expect(updated.startedAt, isNull);
      expect(updated.finishedAt, isNull);
      expect(updated.pausedAt, isNull);
      expect(updated.blockedBoards, isEmpty);
      expect(updated.totalPausedSeconds, 0);
      expect(updated.planningParameterSnapshot, {
        'minutes501DoubleOut': 4,
        'boardIdleMinutes': 5,
      });
      expect(storage.savedTournament, same(updated));
    },
  );

  test(
    'updating a tournament with results is rejected without saving',
    () async {
      final storage = _RecordingTournamentStorage();
      final home = TournamentPlayer.generated(1);
      final away = TournamentPlayer.generated(2);
      final existing = CreatedTournament(
        name: 'Turnier mit Ergebnis',
        players: [home, away],
        stages: const [],
        runStages: [
          KnockoutTournamentRunStage(
            name: 'KO',
            rounds: [
              [
                GroupMatch(
                  homePlayer: home,
                  awayPlayer: away,
                  round: 1,
                  homeLegs: 2,
                  awayLegs: 1,
                ),
              ],
            ],
          ),
        ],
      );

      final controller = TournamentCreationController(storage: storage);
      expect(controller.hasRecordedResults(existing), isTrue);
      await expectLater(
        controller.updateTournament(
          existing,
          name: 'Überschrieben',
          players: existing.players,
          stages: existing.stages,
          runStages: existing.runStages,
          boardCount: existing.boardCount,
          countsForRanking: existing.countsForRanking,
          rankingIds: existing.rankingIds,
          settingsChanged: false,
        ),
        throwsA(isA<StateError>()),
      );
      expect(storage.savedTournament, isNull);
    },
  );

  test(
    'creating a copy keeps the bracket but clears scores and match state',
    () async {
      final storage = _RecordingTournamentStorage();
      final home = TournamentPlayer.generated(1);
      final away = TournamentPlayer.generated(2);
      final runStage = KnockoutTournamentRunStage(
        name: 'KO',
        rounds: [
          [
            GroupMatch(
              homePlayer: home,
              awayPlayer: away,
              round: 1,
              homeLegs: 2,
              awayLegs: 1,
              boardNumber: 1,
              startedAt: DateTime(2026),
              finishedAt: DateTime(2026),
            ),
          ],
        ],
      );

      final copy = await TournamentCreationController(storage: storage)
          .createTournamentCopy(
            name: 'Kopie',
            players: [home, away],
            stages: const [],
            runStages: [runStage],
          );
      final copiedMatch = (copy.runStages.single as KnockoutTournamentRunStage)
          .rounds
          .single
          .single;

      expect(copy.id, isNotEmpty);
      expect(copiedMatch.homePlayer?.name, home.name);
      expect(copiedMatch.awayPlayer?.name, away.name);
      expect(copiedMatch.hasResult, isFalse);
      expect(copiedMatch.boardNumber, isNull);
      expect(copiedMatch.startedAt, isNull);
      expect(copiedMatch.finishedAt, isNull);
      expect(storage.savedTournament, same(copy));
    },
  );
}

class _RecordingTournamentStorage extends TournamentStorage {
  CreatedTournament? savedTournament;

  @override
  Future<void> saveTournament(CreatedTournament tournament) async {
    savedTournament = tournament;
  }
}
