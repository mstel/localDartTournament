import 'package:dart_tournament_manager/features/tournaments/domain/engines/qualification_plan_engine.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/engines/qualification_tie_boundary_engine.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/engines/qualification_playoff_pairing_engine.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:flutter_test/flutter_test.dart';

const _engine = QualificationPlanEngine();

void main() {
  group('QualificationPlanEngine', () {
    test('rejects a qualifier count larger than the field', () {
      final plan = _engine.build(
        groupSizes: const [2, 1],
        totalQualifiers: 4,
        autoAdjust: true,
        advancementPolicy: 'automatic',
      );

      expect(plan.totalQualifiers, 4);
      expect(_engine.validationMessages(plan, groupSizes: const [2, 1]), [
        'Es können höchstens 3 Teilnehmende weiterkommen.',
      ]);
    });

    test('only tied qualification-boundary clusters create deciders', () {
      const engine = QualificationTieBoundaryEngine();
      final statuses = <String, QualificationPlaceStatus>{
        for (var place = 9; place <= 20; place++)
          qualificationPlaceKey(1, place): QualificationPlaceStatus.eliminated,
      };
      final plan = QualificationPlan.immutable(
        totalQualifiers: 8,
        fixedPerGroup: 8,
        extraCount: 0,
        extraRank: 0,
        eligibleGroupSize: 20,
        extraGroups: const [],
        fixedByGroup: const [8],
        placeStatuses: statuses,
      );
      final players = [
        for (var index = 1; index <= 20; index++)
          TournamentPlayer.generated(index),
      ];
      final standings = [
        for (var index = 0; index < players.length; index++)
          PlayerStanding(players[index])
            ..points = index == 7 || index == 8 ? 6 : 20 - index,
      ];

      final clusters = engine.clusters(
        plan: plan,
        groupNumber: 1,
        groupSize: standings.length,
        standings: standings,
        isTie: (a, b) => a.points == b.points,
      );

      expect(clusters, [
        [7, 8],
      ]);
    });
    test(
      'tied players across adjacent qualification boundaries stay together',
      () {
        const engine = QualificationTieBoundaryEngine();
        final plan = QualificationPlan.immutable(
          totalQualifiers: 2,
          fixedPerGroup: 2,
          extraCount: 0,
          extraRank: 0,
          eligibleGroupSize: 5,
          extraGroups: const [],
          fixedByGroup: const [2],
          placeStatuses: {
            qualificationPlaceKey(1, 1): QualificationPlaceStatus.fixed,
            qualificationPlaceKey(1, 2): QualificationPlaceStatus.fixed,
            qualificationPlaceKey(1, 3): QualificationPlaceStatus.playoff,
            qualificationPlaceKey(1, 4): QualificationPlaceStatus.eliminated,
            qualificationPlaceKey(1, 5): QualificationPlaceStatus.eliminated,
          },
        );
        final players = [
          for (var index = 1; index <= 5; index++)
            TournamentPlayer.generated(index),
        ];
        final standings = [
          PlayerStanding(players[0])..points = 10,
          for (var index = 1; index <= 3; index++)
            PlayerStanding(players[index])..points = 6,
          PlayerStanding(players[4])..points = 1,
        ];

        expect(
          engine.clusters(
            plan: plan,
            groupNumber: 1,
            groupSize: standings.length,
            standings: standings,
            isTie: (a, b) => a.points == b.points,
          ),
          [
            [1, 2, 3],
          ],
        );
      },
    );

    test('built qualification plans are immutable snapshots', () {
      final extraGroups = [1];
      final fixedByGroup = [1, 0];
      final statuses = <String, QualificationPlaceStatus>{
        qualificationPlaceKey(1, 2): QualificationPlaceStatus.comparison,
      };
      final plan = QualificationPlan.immutable(
        totalQualifiers: 2,
        fixedPerGroup: 1,
        extraCount: 1,
        extraRank: 2,
        eligibleGroupSize: 4,
        extraGroups: extraGroups,
        fixedByGroup: fixedByGroup,
        placeStatuses: statuses,
      );

      extraGroups.add(2);
      fixedByGroup[0] = 4;
      statuses.clear();

      expect(plan.extraGroups, [1]);
      expect(plan.fixedByGroup, [1, 0]);
      expect(plan.placeStatuses, {'1:2': QualificationPlaceStatus.comparison});
      expect(() => plan.extraGroups.add(2), throwsUnsupportedError);
      expect(() => plan.placeStatuses.clear(), throwsUnsupportedError);

      final restored = QualificationPlan.fromJson(plan.toJson());
      expect(() => restored.fixedByGroup.add(2), throwsUnsupportedError);
      expect(() => restored.placeStatuses.clear(), throwsUnsupportedError);
    });

    test(
      'single group uses automatic distribution for top eight of eleven',
      () {
        expect(
          QualificationPlanEngine.recommendedAutomaticPolicy(
            groupSizes: const [11],
            totalQualifiers: 8,
          ),
          'automatic',
        );
        expect(
          QualificationPlanEngine.canUseBestRankPolicy(
            groupSizes: const [11],
            totalQualifiers: 8,
          ),
          isFalse,
        );
        expect(
          QualificationPlanEngine.canUseLargerGroupPolicy(const [11]),
          isFalse,
        );

        final plan = _engine.build(
          groupSizes: const [11],
          totalQualifiers: 8,
          autoAdjust: true,
          advancementPolicy: 'automatic',
        );
        expect(plan.fixedByGroup, [8]);
        expect(plan.extraCount, 0);
      },
    );

    test('8 groups qualify winners while places 2 and 3 play for 8 places', () {
      final statuses = <String, QualificationPlaceStatus>{
        for (var group = 1; group <= 8; group++) ...{
          qualificationPlaceKey(group, 2): QualificationPlaceStatus.playoff,
          qualificationPlaceKey(group, 3): QualificationPlaceStatus.playoff,
        },
      };
      final plan = _engine.build(
        groupSizes: List<int>.filled(8, 4),
        totalQualifiers: 16,
        autoAdjust: false,
        advancementPolicy: 'best_rank',
        fixedByGroup: List<int>.filled(8, 1),
        placeStatuses: statuses,
      );

      expect(plan.playoffCandidateCount, 16);
      expect(plan.playoffWinnerCount, 8);
      expect(plan.extraCount, 0);
      expect(_engine.validationMessages(plan), isEmpty);

      final candidates = [
        for (var group = 1; group <= 8; group++) ...[
          QualificationPlayoffCandidate(
            groupNumber: group,
            place: 2,
            value: '2:$group',
          ),
          QualificationPlayoffCandidate(
            groupNumber: group,
            place: 3,
            value: '3:$group',
          ),
        ],
      ];
      final paired = const QualificationPlayoffPairingEngine().pairFromExtremes(
        candidates,
      );
      expect(
        [
          for (var index = 0; index < paired.length; index += 2)
            [paired[index].value, paired[index + 1].value],
        ],
        [
          ['2:1', '3:8'],
          ['2:2', '3:7'],
          ['2:3', '3:6'],
          ['2:4', '3:5'],
          ['2:5', '3:4'],
          ['2:6', '3:3'],
          ['2:7', '3:2'],
          ['2:8', '3:1'],
        ],
      );
    });

    test('Swiss playoff pairs highest rank against lowest rank', () {
      final candidates = [
        for (var place = 11; place <= 30; place++)
          QualificationPlayoffCandidate(
            groupNumber: 1,
            place: place,
            value: place,
          ),
      ];
      final paired = const QualificationPlayoffPairingEngine().pairFromExtremes(
        candidates,
      );

      expect(paired.take(4).map((candidate) => candidate.value), [
        11,
        30,
        12,
        29,
      ]);
    });

    test('larger group priority keeps one remaining place as comparison', () {
      final plan = _engine.build(
        groupSizes: const [6, 5, 5],
        totalQualifiers: 8,
        autoAdjust: true,
        advancementPolicy: 'larger_group',
      );

      expect(plan.totalQualifiers, 8);
      expect(plan.fixedByGroup, [3, 2, 2]);
      expect(plan.extraRank, 3);
      expect(plan.extraCount, 1);
      expect(plan.extraGroups, [2, 3]);
      expect(plan.statusFor(1, 3), QualificationPlaceStatus.fixed);
      expect(plan.statusFor(2, 3), QualificationPlaceStatus.comparison);
      expect(plan.statusFor(3, 3), QualificationPlaceStatus.comparison);
    });

    test('cross-group comparison gives no bonus to the larger group', () {
      final plan = _engine.build(
        groupSizes: const [6, 5, 5],
        totalQualifiers: 8,
        autoAdjust: true,
        advancementPolicy: 'best_rank',
      );

      expect(plan.fixedByGroup, [2, 2, 2]);
      expect(plan.extraRank, 3);
      expect(plan.extraCount, 2);
      expect(plan.extraGroups, [1, 2, 3]);
      expect(plan.statusFor(1, 3), QualificationPlaceStatus.comparison);
      expect(plan.statusFor(2, 3), QualificationPlaceStatus.comparison);
      expect(plan.statusFor(3, 3), QualificationPlaceStatus.comparison);
    });

    test(
      'equal groups disable larger-group advantage and auto-adjust cleanly',
      () {
        expect(
          QualificationPlanEngine.canUseLargerGroupPolicy(const [8, 8]),
          isFalse,
        );
        expect(
          QualificationPlanEngine.automaticPolicyFor(
            groupSizes: const [8, 8],
            totalQualifiers: 6,
          ),
          'best_rank',
        );

        final plan = _engine.build(
          groupSizes: const [8, 8],
          totalQualifiers: 6,
          autoAdjust: true,
          advancementPolicy: 'larger_group',
        );

        expect(plan.fixedByGroup, [3, 3]);
        expect(plan.extraCount, 0);
        expect(QualificationPlanEngine.isDistributionClear(plan), isTrue);
      },
    );

    test('7 qualifiers in two equal groups keeps comparison automatic', () {
      final plan = _engine.build(
        groupSizes: const [8, 8],
        totalQualifiers: 7,
        autoAdjust: true,
        advancementPolicy: 'larger_group',
      );

      expect(plan.fixedByGroup, [3, 3]);
      expect(plan.extraRank, 4);
      expect(plan.extraCount, 1);
      expect(plan.extraGroups, [1, 2]);
      expect(QualificationPlanEngine.isDistributionClear(plan), isFalse);
    });

    test('8 qualifiers in two equal groups of 8 need no comparison', () {
      final plan = _engine.build(
        groupSizes: const [8, 8],
        totalQualifiers: 8,
        autoAdjust: true,
        advancementPolicy: 'larger_group',
      );

      expect(plan.fixedByGroup, [4, 4]);
      expect(plan.extraCount, 0);
      expect(QualificationPlanEngine.isDistributionClear(plan), isTrue);
    });

    test('reducing qualifiers from 8 to 6 in two 8er groups yields 3/3', () {
      final plan = _engine.build(
        groupSizes: const [8, 8],
        totalQualifiers: 6,
        autoAdjust: true,
        advancementPolicy: 'larger_group',
      );

      expect(plan.fixedByGroup, [3, 3]);
      expect(plan.extraCount, 0);
      expect(QualificationPlanEngine.isDistributionClear(plan), isTrue);
      expect(
        QualificationPlanEngine.canUseBestRankPolicy(
          groupSizes: const [8, 8],
          totalQualifiers: 6,
        ),
        isFalse,
      );
    });

    test('8 qualifiers in two 8er groups yields 4/4 with no comparison', () {
      final plan = _engine.build(
        groupSizes: const [8, 8],
        totalQualifiers: 8,
        autoAdjust: true,
        advancementPolicy: 'automatic',
      );

      expect(plan.fixedByGroup, [4, 4]);
      expect(plan.extraCount, 0);
      expect(QualificationPlanEngine.isDistributionClear(plan), isTrue);
      expect(
        QualificationPlanEngine.canUseBestRankPolicy(
          groupSizes: const [8, 8],
          totalQualifiers: 8,
        ),
        isFalse,
      );
    });

    test('7 qualifiers in two 8er groups needs comparison (3+3+1)', () {
      final plan = _engine.build(
        groupSizes: const [8, 8],
        totalQualifiers: 7,
        autoAdjust: true,
        advancementPolicy: 'automatic',
      );

      expect(plan.fixedByGroup, [3, 3]);
      expect(plan.extraRank, 4);
      expect(plan.extraCount, 1);
      expect(plan.extraGroups, [1, 2]);
      expect(
        QualificationPlanEngine.canUseBestRankPolicy(
          groupSizes: const [8, 8],
          totalQualifiers: 7,
        ),
        isTrue,
      );
      expect(
        QualificationPlanEngine.recommendedAutomaticPolicy(
          groupSizes: const [8, 8],
          totalQualifiers: 7,
        ),
        'best_rank',
      );
    });

    test('8 qualifiers in three groups uses cross-group comparison', () {
      expect(
        QualificationPlanEngine.canUseBestRankPolicy(
          groupSizes: const [6, 6, 6],
          totalQualifiers: 8,
        ),
        isTrue,
      );
      final plan = _engine.build(
        groupSizes: const [6, 6, 6],
        totalQualifiers: 8,
        autoAdjust: true,
        advancementPolicy: 'automatic',
      );
      expect(plan.totalQualifiers, 8);
      expect(
        plan.fixedByGroup.fold<int>(0, (s, v) => s + v) + plan.extraCount,
        8,
      );
    });

    test(
      'manual fixed third place consumes one comparison slot, not an extra slot',
      () {
        final plan = _engine.build(
          groupSizes: const [6, 5, 5],
          totalQualifiers: 8,
          autoAdjust: false,
          advancementPolicy: 'larger_group',
          fixedByGroup: const [2, 2, 2],
          manualExtraRank: 3,
          manualExtraCount: 2,
          selectedExtraGroups: const [1, 2, 3],
          placeStatuses: const {
            '1:3': QualificationPlaceStatus.fixed,
            '2:3': QualificationPlaceStatus.comparison,
            '3:3': QualificationPlaceStatus.comparison,
          },
        );

        expect(plan.extraGroups, [1, 2, 3]);
        expect(plan.extraCount, 2);
        expect(plan.lockedComparisonSlots, 1);
        expect(plan.statusFor(1, 3), QualificationPlaceStatus.fixed);
        expect(plan.statusFor(2, 3), QualificationPlaceStatus.comparison);
        expect(plan.statusFor(3, 3), QualificationPlaceStatus.comparison);
        expect(_engine.validationMessages(plan), isEmpty);
      },
    );

    test('validation still rejects genuinely too many advancing players', () {
      final plan = _engine.build(
        groupSizes: const [6, 5, 5],
        totalQualifiers: 8,
        autoAdjust: false,
        advancementPolicy: 'larger_group',
        fixedByGroup: const [3, 2, 2],
        manualExtraRank: 3,
        manualExtraCount: 2,
        selectedExtraGroups: const [2, 3],
      );

      expect(
        _engine.validationMessages(plan),
        contains(
          'Es kommen 1 Teilnehmer zu viel weiter. Reduziere feste oder Vergleichs-Plätze.',
        ),
      );
    });

    test('place statuses survive tournament stage JSON round-trip', () {
      final stage = TournamentStage(
        name: 'Gruppenphase',
        type: 'groups',
        groupSizes: const [6, 5, 5],
        qualifiedParticipantCount: 8,
        qualifiersByGroup: const [2, 3],
        fixedQualifiersByGroup: const [3, 2, 2],
        extraQualifierRank: 3,
        extraQualifierCount: 1,
        qualificationPlaceStatuses: const {
          '1:3': 'fixed',
          '2:3': 'comparison',
          '3:3': 'comparison',
        },
      );

      final restored = TournamentStage.fromJson(stage.toJson());
      expect(
        restored.qualificationPlaceStatuses,
        stage.qualificationPlaceStatuses,
      );

      final plan = _engine.build(
        groupSizes: restored.groupSizes,
        totalQualifiers: restored.qualifiedParticipantCount!,
        autoAdjust: restored.qualificationAutoAdjust,
        advancementPolicy: restored.qualificationAdvancementPolicy,
        fixedByGroup: restored.fixedQualifiersByGroup,
        manualExtraRank: restored.extraQualifierRank,
        manualExtraCount: restored.extraQualifierCount,
        selectedExtraGroups: restored.qualifiersByGroup,
        placeStatuses: parseQualificationPlaceStatuses(
          restored.qualificationPlaceStatuses,
        ),
      );
      expect(plan.fixedByGroup, [3, 2, 2]);
      expect(plan.extraGroups, [2, 3]);
      expect(plan.statusFor(2, 3), QualificationPlaceStatus.comparison);
    });

    test('playoff statuses contribute their winners to qualification', () {
      final statuses = <String, String>{
        '1:2': QualificationPlaceStatus.playoff.jsonValue,
        '1:3': QualificationPlaceStatus.playoff.jsonValue,
      };
      final stage = TournamentStage(
        name: 'Gruppenphase',
        type: 'swiss',
        groupSizes: const [8],
        qualifiedParticipantCount: 2,
        qualificationAutoAdjust: false,
        fixedQualifiersByGroup: const [1],
        qualificationPlaceStatuses: statuses,
      );
      final restored = TournamentStage.fromJson(stage.toJson());
      final plan = _engine.build(
        groupSizes: restored.groupSizes,
        totalQualifiers: restored.qualifiedParticipantCount!,
        autoAdjust: restored.qualificationAutoAdjust,
        advancementPolicy: restored.qualificationAdvancementPolicy,
        fixedByGroup: restored.fixedQualifiersByGroup,
        manualExtraRank: restored.extraQualifierRank,
        manualExtraCount: restored.extraQualifierCount,
        selectedExtraGroups: restored.qualifiersByGroup,
        placeStatuses: parseQualificationPlaceStatuses(
          restored.qualificationPlaceStatuses,
        ),
      );

      expect(plan.playoffCandidateCount, 2);
      expect(plan.playoffWinnerCount, 1);
      expect(plan.extraCount, 0);
      expect(_engine.validationMessages(plan), isEmpty);
    });

    test('twelve playoff candidates can qualify exactly four players', () {
      final statuses = <String, QualificationPlaceStatus>{
        for (var group = 1; group <= 2; group++)
          for (var place = 7; place <= 12; place++)
            qualificationPlaceKey(group, place):
                QualificationPlaceStatus.playoff,
      };
      final plan = _engine.build(
        groupSizes: const [20, 20],
        totalQualifiers: 16,
        autoAdjust: false,
        advancementPolicy: 'best_rank',
        fixedByGroup: const [6, 6],
        placeStatuses: statuses,
      );

      expect(plan.playoffCandidateCount, 12);
      expect(plan.playoffWinnerCount, 4);
      expect(plan.extraCount, 0);
      expect(_engine.validationMessages(plan), isEmpty);

      final restored = QualificationPlan.fromJson(plan.toJson());
      expect(restored.playoffWinnerCount, 4);
    });

    test(
      'legacy stages without place statuses are derived from old fields',
      () {
        final json = <String, dynamic>{
          'name': 'Gruppenphase',
          'type': 'groups',
          'groupSizes': [6, 5, 5],
          'qualifiedParticipantCount': 8,
          'qualifiersByGroup': [2, 3],
          'fixedQualifiersByGroup': [3, 2, 2],
          'extraQualifierRank': 3,
          'extraQualifierCount': 1,
        };

        final stage = TournamentStage.fromJson(json);
        expect(stage.qualificationAdvancementPolicy, 'larger_group');
        expect(stage.qualificationPlaceStatuses['1:3'], 'fixed');
        expect(stage.qualificationPlaceStatuses['2:3'], 'comparison');
        expect(stage.qualificationPlaceStatuses['3:3'], 'comparison');
      },
    );
  });
}
