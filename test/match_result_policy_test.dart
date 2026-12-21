import 'package:flutter_test/flutter_test.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/match_result_policy.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/engines/group_standings_engine.dart';

void main() {
  test('a draw is rejected when a knockout match needs a winner', () {
    expect(
      MatchResultPolicy.validateLegResult(
        format: const TournamentGameFormat(bestOfLegs: 4),
        homeLegs: 2,
        awayLegs: 2,
        winnerRequired: true,
      ),
      'Dieses Spiel benötigt einen Sieger.',
    );
  });

  test('an allowed group draw remains valid', () {
    expect(
      MatchResultPolicy.validateLegResult(
        format: const TournamentGameFormat(bestOfLegs: 4),
        homeLegs: 2,
        awayLegs: 2,
        winnerRequired: false,
      ),
      isNull,
    );
  });

  test('set results use the same winner policy and aggregate validation', () {
    const format = TournamentGameFormat(bestOfSets: 3, bestOfLegs: 3);
    expect(
      MatchResultPolicy.validateResult(
        format: format,
        homeLegs: 4,
        awayLegs: 0,
        homeSets: 2,
        awaySets: 0,
        winnerRequired: true,
      ),
      isNull,
    );
    expect(
      MatchResultPolicy.validateResult(
        format: format,
        homeLegs: 2,
        awayLegs: 2,
        homeSets: 1,
        awaySets: 1,
        winnerRequired: true,
      ),
      isNotNull,
    );
    expect(
      MatchResultPolicy.validateResult(
        format: format,
        homeLegs: 4,
        awayLegs: 0,
        homeSets: null,
        awaySets: null,
        winnerRequired: true,
      ),
      contains('Set-Ergebnis fehlt'),
    );
  });

  test('group knockout matches require a winner', () {
    final match = GroupMatch(
      round: 1,
      homePlayer: TournamentPlayer.generated(1),
      awayPlayer: TournamentPlayer.generated(2),
    );
    final stage = GroupTournamentRunStage(
      name: 'Gruppen',
      groupPlayType: 'mixed',
      groups: [
        TournamentGroup(
          name: 'A',
          playType: 'mini_knockout',
          players: [match.homePlayer!, match.awayPlayer!],
          matches: [match],
        ),
      ],
      qualificationPlan: null,
      tieBreakers: const [],
    );

    expect(
      MatchResultPolicy.requiresWinner(match: match, stage: stage),
      isTrue,
    );
  });

  test(
    'all elimination run types including placement paths require winners',
    () {
      for (final lossLimit in [1, 2, 3]) {
        final match = GroupMatch(round: 1);
        final stage = KnockoutTournamentRunStage(
          name: 'Elimination $lossLimit',
          rounds: [
            [match],
          ],
          placementMatches: [GroupMatch(round: 1, placementRank: 3)],
          eliminationLossLimit: lossLimit,
          isQualificationPlayoff: lossLimit == 1,
        );
        expect(
          MatchResultPolicy.requiresWinner(match: match, stage: stage),
          isTrue,
        );
        expect(
          MatchResultPolicy.requiresWinner(
            match: stage.placementMatches.single,
            stage: stage,
          ),
          isTrue,
        );
      }
    },
  );

  test('participant IDs survive JSON and copies', () {
    final player = TournamentPlayer.create(name: 'Alex', isGenerated: false);
    final restored = TournamentPlayer.fromJson(player.toJson());

    expect(restored.participantId, player.participantId);
    expect(player.copyWith(name: 'Alex B').participantId, player.participantId);
    expect(
      TournamentPlayer.create(name: 'Alex', isGenerated: false).participantId,
      isNot(player.participantId),
    );
  });

  test('shared deciders require a listed winner and restore that winner', () {
    final first = TournamentPlayer.generated(1);
    final second = TournamentPlayer.generated(2);
    final third = TournamentPlayer.generated(3);
    final match = GroupMatch(
      players: [first, second, third],
      round: 1,
      isDecider: true,
    );

    expect(
      MatchResultPolicy.validateOutcome(
        outcome: MatchOutcome.sharedDecider,
        winnerParticipantId: first.tournamentIdentity,
        match: match,
        winnerRequired: true,
      ),
      isNull,
    );
    expect(
      MatchResultPolicy.validateOutcome(
        outcome: MatchOutcome.sharedDecider,
        winnerParticipantId: 'not-a-participant',
        match: match,
        winnerRequired: true,
      ),
      isNotNull,
    );

    match.markSharedDecider(second);
    final restored = GroupMatch.fromJson(match.toJson());
    expect(restored.hasResult, isTrue);
    expect(restored.winner?.tournamentIdentity, second.tournamentIdentity);
    expect(restored.countsForStatistics, isFalse);
    expect(
      restored.participantLabel,
      [first.name, second.name, third.name].join(' · '),
    );
  });

  test('same-name local entries remain separate tournament participants', () {
    final first = TournamentPlayer.create(
      name: 'Michael Müller',
      isGenerated: false,
    );
    final second = TournamentPlayer.create(
      name: 'Michael Müller',
      isGenerated: false,
    );
    final standings = {first: 7, second: 3};

    expect(first, isNot(second));
    expect(first.participantId, isNot(second.participantId));
    expect(standings, hasLength(2));
    expect(TournamentPlayer.fromJson(first.toJson()), first);
    expect(TournamentPlayer.fromJson(second.toJson()), second);
  });

  test('group standings keep same-name local participants independent', () {
    final first = TournamentPlayer.create(name: 'Alex', isGenerated: false);
    final second = TournamentPlayer.create(name: 'Alex', isGenerated: false);
    final match = GroupMatch(
      round: 1,
      homePlayer: first,
      awayPlayer: second,
      homeLegs: 3,
      awayLegs: 1,
    );
    final group = TournamentGroup(
      name: 'A',
      playType: 'round_robin',
      players: [first, second],
      matches: [match],
    );

    final standings = const GroupStandingsEngine().calculate(group, const []);

    expect(standings, hasLength(2));
    expect(standings.map((standing) => standing.played), [1, 1]);
    expect(standings.map((standing) => standing.points).toSet(), {0, 3});
  });

  test('teams use stable IDs when validating local member uniqueness', () {
    final first = TournamentPlayer.create(
      name: 'Michael Müller',
      isGenerated: false,
    );
    final second = TournamentPlayer.create(
      name: 'Michael Müller',
      isGenerated: false,
    );

    final team = TournamentPlayer.team([first, second]);
    expect(team.members, [first, second]);
    expect(team.isTeam, isTrue);
    expect(
      () => TournamentPlayer.team([
        first.copyWith(profileId: 'player-profile'),
        second.copyWith(profileId: 'player-profile'),
      ]),
      throwsArgumentError,
    );
  });

  test('missing legacy participant IDs are deterministic', () {
    final legacy = <String, dynamic>{'name': 'Alex', 'isGenerated': false};

    expect(
      TournamentPlayer.fromJson(legacy).participantId,
      TournamentPlayer.fromJson(legacy).participantId,
    );
  });

  test(
    'walkover, forfeit, disqualification, abandonment and void remain distinct',
    () {
      final home = TournamentPlayer.create(name: 'A', isGenerated: false);
      final away = TournamentPlayer.create(name: 'B', isGenerated: false);
      GroupMatch openMatch() =>
          GroupMatch(homePlayer: home, awayPlayer: away, round: 1);

      final walkover = openMatch()..markWalkover(home);
      expect(walkover.matchOutcome, MatchOutcome.walkover);
      expect(walkover.hasResult, isTrue);
      expect(walkover.isResolved, isTrue);
      expect(walkover.winner, home);
      expect(walkover.countsForStatistics, isTrue);

      final forfeit = GroupMatch.fromJson(
        (openMatch()..markForfeit(away)).toJson(),
      );
      expect(forfeit.matchOutcome, MatchOutcome.forfeit);
      expect(forfeit.winner, away);
      expect(forfeit.homeLegs, isNull);

      final disqualified = openMatch()..markDisqualified(away);
      expect(disqualified.matchOutcome, MatchOutcome.disqualified);
      expect(disqualified.winner, away);
      expect(disqualified.hasResult, isTrue);

      final reasoned = openMatch()
        ..markDisqualified(away, reason: 'Verstoß gegen die Turnierordnung');
      final restoredReasoned = GroupMatch.fromJson(reasoned.toJson());
      expect(
        restoredReasoned.outcomeReason,
        'Verstoß gegen die Turnierordnung',
      );

      final abandoned = openMatch()..markAbandoned();
      expect(abandoned.hasResult, isFalse);
      expect(abandoned.isResolved, isFalse);
      expect(abandoned.winner, isNull);

      final voided = openMatch()..markVoided();
      expect(voided.hasResult, isFalse);
      expect(voided.isResolved, isTrue);
      expect(voided.winner, isNull);
    },
  );

  test('loading retires malformed legacy knockout scores as unplayed', () {
    final home = TournamentPlayer.create(name: 'A', isGenerated: false);
    final away = TournamentPlayer.create(name: 'B', isGenerated: false);
    final match = GroupMatch(
      homePlayer: home,
      awayPlayer: away,
      round: 1,
      homeLegs: 2,
      awayLegs: 2,
    );
    final tournament = CreatedTournament(
      name: 'Legacy KO draw',
      players: [home, away],
      stages: const [
        TournamentStage(
          name: 'KO',
          type: 'single_knockout',
          gameFormat: TournamentGameFormat(bestOfLegs: 4),
        ),
      ],
      runStages: [
        KnockoutTournamentRunStage(
          name: 'KO',
          rounds: [
            [match],
          ],
        ),
      ],
    );

    final restored = CreatedTournament.fromJson(tournament.toJson());
    final restoredMatch =
        (restored.runStages.single as KnockoutTournamentRunStage)
            .matches
            .single;
    expect(restoredMatch.matchOutcome, MatchOutcome.abandoned);
    expect(restoredMatch.hasResult, isFalse);
    expect(restoredMatch.isResolved, isFalse);
  });
}
