import 'package:flutter_test/flutter_test.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/engines/qualification_certainty.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';

void main() {
  test('two opponents able to reach 12 prevent a top-two certainty claim', () {
    final players = [
      for (final i in [8, 9, 13, 10, 11]) TournamentPlayer.generated(i),
    ];
    final leader = PlayerStanding(players[0])
      ..points = 12
      ..legsFor = 8
      ..legsAgainst = 4;
    final opponents = [
      PlayerStanding(players[1])..points = 6,
      PlayerStanding(players[2])..points = 6,
    ];
    final matches = [
      for (final opponent in players.skip(1).take(2))
        for (final other in players.skip(3))
          GroupMatch(homePlayer: opponent, awayPlayer: other, round: 5),
    ];
    bool certain({
      int points = 12,
      List<String> rules = const ['points', 'legDifference'],
    }) {
      leader.points = points;
      return const QualificationCertainty().isCertain(
        standing: leader,
        place: 1,
        fixedPlaces: 2,
        standings: [leader, ...opponents],
        matches: matches,
        tieBreakers: rules,
      );
    }

    expect(certain(), isFalse);
    expect(certain(points: 13), isTrue);
    expect(certain(points: 13, rules: ['legDifference', 'points']), isFalse);
    matches.first.isAnnulled = true;
    expect(certain(), isTrue);
    matches.first.isAnnulled = false;
    expect(certain(), isFalse);
  });

  test(
    'elimination is certain only when enough opponents exceed the ceiling',
    () {
      final players = [
        for (final index in [1, 2, 3]) TournamentPlayer.generated(index),
      ];
      final eliminated = PlayerStanding(players[0])..points = 0;
      final higherStandings = [
        PlayerStanding(players[1])..points = 4,
        PlayerStanding(players[2])..points = 5,
      ];
      final matches = [
        GroupMatch(homePlayer: players[0], awayPlayer: players[1], round: 1),
      ];
      final certainty = const QualificationCertainty();

      expect(
        certainty.isEliminatedCertain(
          standing: eliminated,
          place: 3,
          fixedPlaces: 1,
          standings: [eliminated, ...higherStandings],
          matches: matches,
          tieBreakers: const ['points', 'legDifference'],
        ),
        isTrue,
      );
      expect(
        certainty.isEliminatedCertain(
          standing: eliminated,
          place: 3,
          fixedPlaces: 2,
          standings: [
            eliminated,
            PlayerStanding(players[1])..points = 4,
            PlayerStanding(players[2])..points = 2,
          ],
          matches: matches,
          tieBreakers: const ['points', 'legDifference'],
        ),
        isFalse,
      );
      expect(
        certainty.isEliminatedCertain(
          standing: eliminated,
          place: 3,
          fixedPlaces: 1,
          standings: [eliminated, ...higherStandings],
          matches: matches,
          tieBreakers: const ['legDifference', 'points'],
        ),
        isFalse,
      );
    },
  );

  test('uses the leg-difference tie-breaker when points can tie', () {
    final players = [
      for (final index in [4, 5, 6]) TournamentPlayer.generated(index),
    ];
    final eliminated = PlayerStanding(players[0])
      ..points = 0
      ..legsFor = 2
      ..legsAgainst = 12;
    final opponent = PlayerStanding(players[1])
      ..points = 3
      ..legsFor = 12
      ..legsAgainst = 2;
    final thirdPlayer = PlayerStanding(players[2]);
    final matches = [
      GroupMatch(homePlayer: players[0], awayPlayer: players[2], round: 1),
    ];
    const certainty = QualificationCertainty();

    expect(
      certainty.isEliminatedCertain(
        standing: eliminated,
        place: 3,
        fixedPlaces: 1,
        standings: [eliminated, opponent, thirdPlayer],
        matches: matches,
        tieBreakers: const ['points', 'legDifference', 'legsFor'],
        maxLegsPerMatch: 3,
      ),
      isTrue,
    );
    expect(
      certainty.isEliminatedCertain(
        standing: eliminated,
        place: 3,
        fixedPlaces: 1,
        standings: [eliminated, opponent, thirdPlayer],
        matches: matches,
        tieBreakers: const ['points', 'legDifference', 'legsFor'],
      ),
      isFalse,
    );
  });

  test('unresolved decider prevents definite advancement and elimination', () {
    final players = [
      for (final index in [20, 21, 22]) TournamentPlayer.generated(index),
    ];
    final tied = PlayerStanding(players[0])..points = 12;
    final rival = PlayerStanding(players[1])..points = 12;
    final other = PlayerStanding(players[2])..points = 3;
    final decider = GroupMatch(
      homePlayer: players[0],
      awayPlayer: players[1],
      round: 7,
      isDecider: true,
    );
    const certainty = QualificationCertainty();

    expect(
      certainty.isCertain(
        standing: tied,
        place: 1,
        fixedPlaces: 1,
        standings: [tied, rival, other],
        matches: [decider],
        tieBreakers: const ['points', 'legDifference'],
      ),
      isFalse,
    );
    expect(
      certainty.isEliminatedCertain(
        standing: other,
        place: 3,
        fixedPlaces: 2,
        standings: [tied, rival, other],
        matches: [decider],
        tieBreakers: const ['points', 'legDifference'],
      ),
      isFalse,
    );
  });

  test(
    'continues through legs-for and completed head-to-head tie-breakers',
    () {
      final players = [
        for (final index in [7, 8, 9, 10]) TournamentPlayer.generated(index),
      ];
      const certainty = QualificationCertainty();
      final eliminated = PlayerStanding(players[0])
        ..points = 0
        ..legsFor = 1
        ..legsAgainst = 3;
      final opponent = PlayerStanding(players[1])
        ..points = 3
        ..legsFor = 8;
      final pendingMatch = GroupMatch(
        homePlayer: players[0],
        awayPlayer: players[2],
        round: 2,
      );

      expect(
        certainty.isEliminatedCertain(
          standing: eliminated,
          place: 3,
          fixedPlaces: 1,
          standings: [eliminated, opponent, PlayerStanding(players[2])],
          matches: [pendingMatch],
          tieBreakers: const ['points', 'legDifference', 'legsFor'],
          maxLegsPerMatch: 3,
        ),
        isTrue,
      );

      final tiedPlayer = PlayerStanding(players[0])..points = 3;
      final headToHeadWinner = PlayerStanding(players[1])..points = 3;
      final directMatch = GroupMatch(
        homePlayer: players[1],
        awayPlayer: players[0],
        round: 1,
        homeLegs: 2,
        awayLegs: 1,
      );
      expect(
        certainty.isEliminatedCertain(
          standing: tiedPlayer,
          place: 2,
          fixedPlaces: 1,
          standings: [tiedPlayer, headToHeadWinner, PlayerStanding(players[2])],
          matches: [
            directMatch,
            GroupMatch(
              homePlayer: players[2],
              awayPlayer: players[3],
              round: 2,
            ),
          ],
          tieBreakers: const ['points', 'headToHead'],
        ),
        isTrue,
      );
    },
  );
}
