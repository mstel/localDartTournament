import 'package:dart_tournament_manager/features/tournaments/application/player_withdrawal_service.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/engines/group_standings_engine.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/player_withdrawal.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/statistics/domain/best_performance.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const anna = TournamentPlayer(
    profileId: 'anna',
    name: 'Anna',
    isGenerated: false,
  );
  const ben = TournamentPlayer(
    profileId: 'ben',
    name: 'Ben',
    isGenerated: false,
  );

  CreatedTournament tournamentWith(GroupMatch match) => CreatedTournament(
    name: 'Testturnier',
    players: const [anna, ben],
    stages: const [TournamentStage(name: 'KO', type: 'single_knockout')],
    runStages: [
      KnockoutTournamentRunStage(
        name: 'KO',
        rounds: [
          [match],
        ],
      ),
    ],
  );

  test('withdrawal phase is versioned and legacy data remains readable', () {
    final withdrawal = PlayerWithdrawal(
      playerKey: 'anna',
      mode: WithdrawalResultMode.loseAll,
      createdAt: DateTime.utc(2025, 1, 1),
      stageIndex: 2,
    );

    expect(withdrawal.toJson()['version'], 3);
    expect(PlayerWithdrawal.fromJson(withdrawal.toJson()).stageIndex, 2);
    expect(
      PlayerWithdrawal.fromJson(
        {...withdrawal.toJson(), 'version': 2}..remove('isDisqualified'),
      ).isDisqualified,
      isFalse,
    );
    expect(
      PlayerWithdrawal.fromJson(
        {...withdrawal.toJson(), 'version': 1}..remove('stageIndex'),
      ).stageIndex,
      isNull,
    );
    expect(const PlayerWithdrawalService().canRestore(withdrawal, 2), isTrue);
    expect(const PlayerWithdrawalService().canRestore(withdrawal, 1), isFalse);
  });

  test(
    'annulling a withdrawal restores the prior match state from storage',
    () {
      final startedAt = DateTime.utc(2025, 2, 1, 18);
      final finishedAt = startedAt.add(const Duration(minutes: 12));
      final match = GroupMatch(
        homePlayer: anna,
        awayPlayer: ben,
        round: 1,
        homeLegs: 2,
        awayLegs: 1,
        boardNumber: 3,
        startedAt: startedAt,
        finishedAt: finishedAt,
        startedPlayers: 'anna|ben',
        achievementNotifications: const [
          TournamentAchievementNotice(
            playerProfileId: 'anna',
            playerName: 'Anna',
            achievementName: 'High Finish',
            explanation: 'Beispiel',
            rankingName: 'Liga',
          ),
        ],
      );
      final tournament = tournamentWith(match);
      final withdrawal = PlayerWithdrawal(
        playerKey: 'anna',
        mode: WithdrawalResultMode.loseAll,
        createdAt: DateTime.utc(2025, 2, 2),
        stageIndex: 0,
      );
      tournament.withdrawals.add(withdrawal);

      const service = PlayerWithdrawalService();
      expect(service.reconcile(tournament), isTrue);
      expect(match.homeLegs, isNull);
      expect(match.awayLegs, isNull);
      expect(match.homeSets, isNull);
      expect(match.awaySets, isNull);

      final persisted = CreatedTournament.fromJson(tournament.toJson());
      final persistedMatch =
          (persisted.runStages.single as KnockoutTournamentRunStage)
              .matches
              .single;
      expect(persistedMatch.withdrawalSnapshot, isNotNull);

      expect(
        service.remove(
          persisted,
          persisted.withdrawals.single,
          annulResults: true,
        ),
        isTrue,
      );
      expect(persistedMatch.homeLegs, 2);
      expect(persistedMatch.awayLegs, 1);
      expect(persistedMatch.startedAt, startedAt);
      expect(persistedMatch.finishedAt, finishedAt);
      expect(persistedMatch.boardNumber, 3);
      expect(persistedMatch.achievementNotifications, hasLength(1));
      expect(persistedMatch.withdrawalSignature, isNull);
      expect(persistedMatch.withdrawalSnapshot, isNull);
    },
  );

  test(
    'keeping withdrawal results removes the policy but preserves the score',
    () {
      final match = GroupMatch(homePlayer: anna, awayPlayer: ben, round: 1);
      final tournament = tournamentWith(match);
      final withdrawal = PlayerWithdrawal(
        playerKey: 'anna',
        mode: WithdrawalResultMode.loseOpen,
        createdAt: DateTime.utc(2025, 3, 1),
        stageIndex: 0,
      );
      tournament.withdrawals.add(withdrawal);

      const service = PlayerWithdrawalService();
      service.reconcile(tournament);
      final dropScore = (match.homeLegs, match.awayLegs);

      expect(
        service.remove(tournament, withdrawal, annulResults: false),
        isTrue,
      );
      expect(tournament.withdrawals, isEmpty);
      expect((match.homeLegs, match.awayLegs), dropScore);
      expect(match.withdrawalSignature, isNull);
      expect(match.withdrawalSnapshot, isNull);
    },
  );

  test('an open match is awarded to the available player', () {
    final match = GroupMatch(homePlayer: anna, awayPlayer: ben, round: 1);
    final tournament = tournamentWith(match)
      ..withdrawals.add(
        PlayerWithdrawal(
          playerKey: 'anna',
          mode: WithdrawalResultMode.loseOpen,
          createdAt: DateTime.utc(2025, 4, 1),
          stageIndex: 0,
        ),
      );

    expect(const PlayerWithdrawalService().reconcile(tournament), isTrue);
    expect(match.homeLegs, isNull);
    expect(match.awayLegs, isNull);
    expect(match.matchOutcome, MatchOutcome.walkover);
    expect(match.winner, ben);
    expect(match.countsForStatistics, isTrue);
  });

  test('withdrawal results award match points but never synthetic legs', () {
    final match = GroupMatch(homePlayer: anna, awayPlayer: ben, round: 1);
    final group = TournamentGroup(
      name: 'A',
      playType: 'round_robin',
      players: const [anna, ben],
      matches: [match],
    );
    final tournament =
        CreatedTournament(
            name: 'Gruppenturnier',
            players: const [anna, ben],
            stages: const [TournamentStage(name: 'Gruppen', type: 'groups')],
            runStages: [
              GroupTournamentRunStage(
                name: 'Gruppen',
                groupPlayType: 'round_robin',
                groups: [group],
                qualificationPlan: null,
                tieBreakers: const [],
              ),
            ],
          )
          ..withdrawals.add(
            PlayerWithdrawal(
              playerKey: 'anna',
              mode: WithdrawalResultMode.loseOpen,
              createdAt: DateTime.utc(2025, 4, 2),
              stageIndex: 0,
            ),
          );

    expect(const PlayerWithdrawalService().reconcile(tournament), isTrue);
    expect(match.homeLegs, isNull);
    expect(match.awayLegs, isNull);
    expect(match.homeSets, isNull);
    expect(match.awaySets, isNull);
    expect(match.outcomeWinnerParticipantId, ben.tournamentIdentity);
    expect(match.winner?.tournamentIdentity, ben.tournamentIdentity);
    final standings = const GroupStandingsEngine().calculate(group, ['points']);

    expect(standings.first.player.tournamentIdentity, ben.tournamentIdentity);
    expect(standings.first.points, 3);
    expect(standings.last.points, 0);
    expect(standings.every((standing) => standing.legsFor == 0), isTrue);
    expect(standings.every((standing) => standing.legsAgainst == 0), isTrue);
  });

  test(
    'a simulated disqualification preserves best performances and restores',
    () {
      final match = GroupMatch(
        homePlayer: anna,
        awayPlayer: ben,
        round: 1,
        bestPerformances: const [
          BestPerformance(
            type: BestPerformanceType.score180,
            playerName: 'Anna',
            playerProfileId: 'anna',
            value: 180,
          ),
        ],
      );
      final tournament = tournamentWith(match);
      final withdrawal = PlayerWithdrawal(
        playerKey: 'anna',
        mode: WithdrawalResultMode.loseOpen,
        createdAt: DateTime.utc(2025, 5, 1),
        stageIndex: 0,
        isDisqualified: true,
      );
      tournament.withdrawals.add(withdrawal);
      const service = PlayerWithdrawalService();

      expect(service.reconcile(tournament), isTrue);
      expect(match.matchOutcome, MatchOutcome.disqualified);
      expect(match.winner, ben);
      expect(match.bestPerformances.single.value, 180);

      expect(
        service.remove(tournament, withdrawal, annulResults: true),
        isTrue,
      );
      expect(match.matchOutcome, MatchOutcome.regular);
      expect(match.bestPerformances.single.value, 180);
    },
  );

  test('an open match between two withdrawn players is annulled', () {
    final match = GroupMatch(homePlayer: anna, awayPlayer: ben, round: 1);
    final tournament = tournamentWith(match)
      ..withdrawals.addAll([
        PlayerWithdrawal(
          playerKey: 'anna',
          mode: WithdrawalResultMode.loseOpen,
          createdAt: DateTime.utc(2025, 4, 1),
          stageIndex: 0,
        ),
        PlayerWithdrawal(
          playerKey: 'ben',
          mode: WithdrawalResultMode.loseOpen,
          createdAt: DateTime.utc(2025, 4, 1, 0, 1),
          stageIndex: 0,
        ),
      ]);

    expect(const PlayerWithdrawalService().reconcile(tournament), isTrue);
    expect(match.isAnnulled, isTrue);
    expect(match.hasResult, isFalse);
    expect(match.countsForStatistics, isFalse);
    expect(match.winner, isNull);
    expect(match.matchOutcome, MatchOutcome.voided);
  });
}
