import 'package:flutter_test/flutter_test.dart';
import 'package:dart_tournament_manager/features/tournaments/application/group_end_review_service.dart';
import 'package:dart_tournament_manager/features/tournaments/application/tournament_dependency_invalidator.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/qualification_decision_record.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_activity_entry.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/second_screen_dialog_requests.dart';

void main() {
  test('correction removes dependent run state and derived decisions', () {
    final player = TournamentPlayer.create(name: 'A', isGenerated: false);
    GroupTournamentRunStage groupStage(String name) => GroupTournamentRunStage(
      name: name,
      groupPlayType: 'round_robin',
      groups: [
        TournamentGroup(
          name: 'Gruppe A',
          playType: 'round_robin',
          players: [player],
          matches: [GroupMatch(homePlayer: player, round: 1)],
        ),
      ],
      qualificationPlan: null,
      tieBreakers: const ['points'],
    );

    final source = groupStage('Quelle');
    final sourceMatch = source.groups.single.matches.single
      ..homeLegs = 3
      ..awayLegs = 1;
    final tournament = CreatedTournament(
      name: 'Abhängigkeiten',
      players: [player],
      stages: const [
        TournamentStage(name: 'Quelle', type: 'groups'),
        TournamentStage(name: 'Folge 1', type: 'groups'),
        TournamentStage(name: 'Folge 2', type: 'groups'),
      ],
      runStages: [source, groupStage('Folge 1'), groupStage('Folge 2')],
      finishedAt: DateTime.utc(2026, 12, 1),
      completedStageIndexes: {0, 1, 2},
      acknowledgedGroupEndReviews: {
        'stage:0|source',
        'stage:1|first',
        'stage:2|second',
      },
      secondScreenGroupAssignment: SecondScreenGroupAssignmentRequest.create(
        modeLabel: 'Auslosung',
        groups: const [],
      ),
      secondScreenGroupDraw: SecondScreenGroupDrawRequest.create(['A', 'B']),
      secondScreenGroupEndReview: SecondScreenGroupEndReviewRequest.create(
        stageIndex: 1,
        reviewKey: 'stage:1|first',
      ),
      activityLog: [
        TournamentActivityEntry(
          type: 'result_entered',
          message: 'Altes Ergebnis',
          timestamp: DateTime.utc(2026, 12, 1),
        ),
      ],
    )..directorGlobalWaitlist.setFixedKeys(2, ['old-match']);
    final decision = QualificationDecisionRecord(
      id: 'later-decision',
      createdAt: DateTime.utc(2026, 12, 1),
      stageIndex: 1,
      stageName: 'Folge 1',
      action: 'random',
      reason: 'Gleichstand',
      tieBreakers: const ['points'],
      participants: const [],
    );
    tournament.qualificationDecisionLog.add(decision);
    tournament.directorGroupBoardAssignments['1:Gruppe A'] = [2];

    sourceMatch
      ..homeLegs = 1
      ..awayLegs = 3;
    tournament.addActivity('result_adjusted', 'Ergebnis korrigiert');
    expect(
      const TournamentDependencyInvalidator().invalidateAfterCorrection(
        tournament,
        0,
      ),
      isTrue,
    );
    expect(tournament.runStages, [same(source)]);
    expect(tournament.stages, hasLength(3));
    expect(tournament.completedStageIndexes, isEmpty);
    expect(tournament.qualificationDecisionLog, isEmpty);
    expect(tournament.acknowledgedGroupEndReviews, isEmpty);
    expect(tournament.directorGlobalWaitlist.hasPersistedData, isFalse);
    expect(tournament.directorGroupBoardAssignments, isEmpty);
    expect(tournament.secondScreenGroupAssignment, isNull);
    expect(tournament.secondScreenGroupDraw, isNull);
    expect(tournament.secondScreenGroupEndReview, isNull);
    expect(tournament.finishedAt, isNull);
    expect(tournament.reopenedForCorrections, isTrue);
    expect(tournament.activityLog.map((entry) => entry.type), [
      'result_entered',
      'result_adjusted',
    ]);

    final restored = CreatedTournament.fromJson(tournament.toJson());
    final restoredSourceMatch =
        (restored.runStages.single as GroupTournamentRunStage)
            .groups
            .single
            .matches
            .single;
    expect(restored.runStages, hasLength(1));
    expect(restoredSourceMatch.homeLegs, 1);
    expect(restoredSourceMatch.awayLegs, 3);
    expect(restored.activityLog.map((entry) => entry.type), [
      'result_entered',
      'result_adjusted',
    ]);
    expect(restored.secondScreenGroupAssignment, isNull);
    expect(restored.secondScreenGroupDraw, isNull);
    expect(restored.secondScreenGroupEndReview, isNull);
  });

  test('source stage corrections clear source acknowledgement too', () {
    final player = TournamentPlayer.create(name: 'A', isGenerated: false);
    final stage = GroupTournamentRunStage(
      name: 'Quelle',
      groupPlayType: 'round_robin',
      groups: [
        TournamentGroup(
          name: 'A',
          playType: 'round_robin',
          players: [player],
          matches: const [],
        ),
      ],
      qualificationPlan: null,
      tieBreakers: const ['points'],
    );
    final tournament = CreatedTournament(
      name: 'Quittung',
      players: [player],
      stages: const [TournamentStage(name: 'Quelle', type: 'groups')],
      runStages: [stage],
      acknowledgedGroupEndReviews: {
        GroupEndReviewService.key(0, stage),
        'legacy-invalid-key',
      },
    );

    const TournamentDependencyInvalidator().invalidateAfterCorrection(
      tournament,
      0,
    );
    expect(tournament.acknowledgedGroupEndReviews, isEmpty);
  });

  test(
    'reload corrections invalidate Swiss, KO, placement and decider paths',
    () {
      final home = TournamentPlayer.create(name: 'Home', isGenerated: false);
      final away = TournamentPlayer.create(name: 'Away', isGenerated: false);
      GroupMatch scored({bool decider = false}) => GroupMatch(
        homePlayer: home,
        awayPlayer: away,
        round: 1,
        homeLegs: 2,
        awayLegs: 0,
        isDecider: decider,
      );
      GroupTournamentRunStage groups(
        GroupMatch match, {
        String playType = 'round_robin',
        bool decider = false,
      }) => GroupTournamentRunStage(
        name: playType == 'swiss' ? 'Swiss' : 'Gruppen',
        groupPlayType: playType,
        groups: [
          TournamentGroup(
            name: 'A',
            playType: playType,
            players: [home, away],
            matches: [match],
          ),
        ],
        qualificationPlan: null,
        tieBreakers: const ['points'],
        allowTieBreakDeciders: decider,
        tieBreakGameFormat: const TournamentGameFormat(bestOfLegs: 3),
      );

      void verifyReloadCorrection(
        String name,
        TournamentRunStage source,
        String sourceType,
      ) {
        final later = GroupTournamentRunStage(
          name: 'Folgephase',
          groupPlayType: 'round_robin',
          groups: const [],
          qualificationPlan: null,
          tieBreakers: const [],
        );
        final tournament = CreatedTournament(
          name: name,
          players: [home, away],
          stages: [
            TournamentStage(name: source.name, type: sourceType),
            const TournamentStage(name: 'Folgephase', type: 'groups'),
          ],
          runStages: [source, later],
          finishedAt: DateTime.utc(2026, 12, 1),
          completedStageIndexes: {0, 1},
        );
        final restored = CreatedTournament.fromJson(tournament.toJson());
        final restoredSource = restored.runStages.first;
        final restoredMatches = switch (restoredSource) {
          GroupTournamentRunStage(:final groups) => [
            for (final group in groups) ...group.matches,
          ],
          KnockoutTournamentRunStage(:final rounds, :final placementMatches) =>
            [...rounds.expand((round) => round), ...placementMatches],
          _ => <GroupMatch>[],
        };
        final restoredMatch = restoredMatches.first;
        restoredMatch
          ..homeLegs = 0
          ..awayLegs = 2;
        expect(
          const TournamentDependencyInvalidator().invalidateAfterCorrection(
            restored,
            0,
          ),
          isTrue,
          reason: name,
        );
        expect(restored.runStages, hasLength(1), reason: name);
        final afterReload = CreatedTournament.fromJson(restored.toJson());
        expect(afterReload.runStages, hasLength(1), reason: name);
        expect(restoredMatch.awayLegs, 2, reason: name);
      }

      final swissMatch = scored();
      verifyReloadCorrection(
        'Swiss-Runde nach Reload korrigiert',
        groups(swissMatch, playType: 'swiss'),
        'groups',
      );

      final knockoutMatch = scored();
      verifyReloadCorrection(
        'KO nach Reload korrigiert',
        KnockoutTournamentRunStage(
          name: 'KO',
          rounds: [
            <GroupMatch>[knockoutMatch],
          ],
        ),
        'knockout',
      );

      final placementMatch = scored();
      verifyReloadCorrection(
        'Platzierungsspiel nach Reload korrigiert',
        KnockoutTournamentRunStage(
          name: 'Platzierung',
          rounds: const [],
          placementMatches: [placementMatch],
        ),
        'knockout',
      );

      final deciderMatch = scored(decider: true);
      verifyReloadCorrection(
        'Stechen nach Reload korrigiert',
        groups(deciderMatch, decider: true),
        'groups',
      );
    },
  );

  test(
    'persisted group tie, decider and KO descendants reset after correction',
    () {
      final home = TournamentPlayer.create(name: 'Home', isGenerated: false);
      final away = TournamentPlayer.create(name: 'Away', isGenerated: false);
      final groupResult = GroupMatch(
        homePlayer: home,
        awayPlayer: away,
        round: 1,
        homeLegs: 2,
        awayLegs: 1,
      );
      final decider = GroupMatch(
        homePlayer: home,
        awayPlayer: away,
        round: 2,
        homeLegs: 2,
        awayLegs: 0,
        isDecider: true,
      );
      final groupStage = GroupTournamentRunStage(
        name: 'Gruppenphase',
        groupPlayType: 'round_robin',
        groups: [
          TournamentGroup(
            name: 'A',
            playType: 'round_robin',
            players: [home, away],
            matches: [groupResult, decider],
          ),
        ],
        qualificationPlan: null,
        tieBreakers: const ['points'],
        allowTieBreakDeciders: true,
      );
      final knockoutResult = GroupMatch(
        homePlayer: home,
        awayPlayer: away,
        round: 1,
        homeLegs: 2,
        awayLegs: 0,
      );
      final tournament = CreatedTournament(
        name: 'Mehrphasen-Korrektur',
        players: [home, away],
        stages: const [
          TournamentStage(name: 'Gruppenphase', type: 'groups'),
          TournamentStage(name: 'KO', type: 'single_knockout'),
        ],
        runStages: [
          groupStage,
          KnockoutTournamentRunStage(
            name: 'KO',
            rounds: [
              <GroupMatch>[knockoutResult],
            ],
          ),
        ],
        completedStageIndexes: {0, 1},
        finishedAt: DateTime.utc(2026, 12, 1),
        qualificationDecisionLog: [
          QualificationDecisionRecord(
            id: 'tie-1',
            createdAt: DateTime.utc(2026, 12, 1),
            stageIndex: 1,
            stageName: 'KO',
            action: 'decider',
            reason: 'Gleichstand nach Gruppenphase',
            tieBreakers: const ['points'],
            participants: const [],
          ),
        ],
      );

      final restored = CreatedTournament.fromJson(tournament.toJson());
      final restoredGroup = restored.runStages.first as GroupTournamentRunStage;
      restoredGroup.groups.single.matches.first
        ..homeLegs = 0
        ..awayLegs = 2;
      expect(
        const TournamentDependencyInvalidator().invalidateAfterCorrection(
          restored,
          0,
        ),
        isTrue,
      );
      final reopened = CreatedTournament.fromJson(restored.toJson());
      expect(reopened.runStages, hasLength(1));
      expect(reopened.qualificationDecisionLog, isEmpty);
      expect(reopened.completedStageIndexes, isEmpty);
      expect(reopened.finishedAt, isNull);
      expect(reopened.reopenedForCorrections, isTrue);
      final keptGroup = reopened.runStages.single as GroupTournamentRunStage;
      expect(keptGroup.groups.single.matches.first.homeLegs, 0);
      expect(keptGroup.groups.single.matches.first.awayLegs, 2);
    },
  );

  test('failed result transaction restores match and derived state', () {
    final home = TournamentPlayer.create(name: 'A', isGenerated: false);
    final away = TournamentPlayer.create(name: 'B', isGenerated: false);
    final match = GroupMatch(
      homePlayer: home,
      awayPlayer: away,
      round: 1,
      homeLegs: 2,
      awayLegs: 1,
    );
    final stage = GroupTournamentRunStage(
      name: 'Quelle',
      groupPlayType: 'round_robin',
      groups: [
        TournamentGroup(
          name: 'A',
          playType: 'round_robin',
          players: [home, away],
          matches: [match],
        ),
      ],
      qualificationPlan: null,
      tieBreakers: const ['points'],
    );
    final tournament = CreatedTournament(
      name: 'Rollback',
      players: [home, away],
      stages: const [TournamentStage(name: 'Quelle', type: 'groups')],
      runStages: [stage],
      finishedAt: DateTime.utc(2026, 12, 1),
      activityLog: [
        TournamentActivityEntry(
          type: 'before',
          message: 'vorher',
          timestamp: DateTime.utc(2026, 12, 1),
        ),
      ],
    );
    final checkpoint = TournamentRuntimeCheckpoint.capture(tournament);

    match
      ..homeLegs = 0
      ..awayLegs = 2;
    tournament.addActivity('after', 'nachher');
    tournament.finishedAt = null;
    tournament.runStages.clear();

    checkpoint.restoreInto(tournament);

    final restoredMatch =
        (tournament.runStages.single as GroupTournamentRunStage)
            .groups
            .single
            .matches
            .single;
    expect(restoredMatch.homeLegs, 2);
    expect(restoredMatch.awayLegs, 1);
    expect(tournament.activityLog.map((entry) => entry.type), ['before']);
    expect(tournament.finishedAt, DateTime.utc(2026, 12, 1));
  });
}
