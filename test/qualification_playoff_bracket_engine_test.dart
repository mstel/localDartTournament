import 'package:dart_tournament_manager/features/tournaments/domain/engines/qualification_playoff_bracket_engine.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/engines/qualification_playoff_pairing_engine.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const engine = QualificationPlayoffBracketEngine();

  test('20 candidates produce exactly 10 first-round winners', () {
    final rounds = engine.buildRounds(
      seededPlayers: _players(20),
      advancingCount: 10,
    );

    expect(rounds.map((round) => round.length), [10]);
    expect(
      rounds.single.where((match) => match.awayPlayer != null),
      hasLength(10),
    );
    _playAllRounds(engine, rounds);
    expect(
      rounds.last.map((match) => match.winner).whereType<TournamentPlayer>(),
      hasLength(10),
    );
  });

  test('12 candidates produce 4 winners with two seeded second-round byes', () {
    final players = _players(12);
    final rounds = engine.buildRounds(
      seededPlayers: players,
      advancingCount: 4,
    );

    expect(rounds.map((round) => round.length), [6, 4]);
    expect(
      rounds.first.where((match) => match.awayPlayer != null),
      hasLength(6),
    );
    expect(rounds.last.take(2).every((match) => match.allowsBye), isTrue);
    expect(rounds.last.skip(2).every((match) => !match.allowsBye), isTrue);
    expect(engine.totalByeSlots(participantCount: 12, advancingCount: 4), 2);
    _playAllRounds(engine, rounds);
    expect(
      rounds.last.map((match) => match.winner).whereType<TournamentPlayer>(),
      hasLength(4),
    );
  });

  test('40 candidates produce exactly 16 winners', () {
    final rounds = engine.buildRounds(
      seededPlayers: _players(40),
      advancingCount: 16,
    );

    expect(rounds.map((round) => round.length), [20, 16]);
    _playAllRounds(engine, rounds);
    expect(
      rounds.last.map((match) => match.winner).whereType<TournamentPlayer>(),
      hasLength(16),
    );
  });

  test('playoff byes go to the highest-seeded surviving candidates', () {
    final players = _players(40);
    final rounds = engine.buildRounds(
      seededPlayers: players,
      advancingCount: 16,
    );

    for (final match in rounds.first) {
      match
        ..homeLegs = 2
        ..awayLegs = 0;
    }
    engine.advanceWinners(rounds);

    final byeMatches = rounds[1].where((match) => match.allowsBye).toList();
    expect(byeMatches, hasLength(12));
    expect(byeMatches.map((match) => match.homePlayer), players.take(12));
  });

  test(
    'playoff avoids group-stage rematches when an equally seeded swap works',
    () {
      final players = _players(8);
      final previous = {
        QualificationPlayoffBracketEngine.matchupKey(players[0], players[7]),
        QualificationPlayoffBracketEngine.matchupKey(players[1], players[6]),
      };
      final rounds = engine.buildRounds(
        seededPlayers: players,
        advancingCount: 4,
        priorMatchups: previous,
      );

      expect(
        rounds.first.where(
          (match) => previous.contains(
            QualificationPlayoffBracketEngine.matchupKey(
              match.homePlayer!,
              match.awayPlayer!,
            ),
          ),
        ),
        isEmpty,
      );
    },
  );

  test('playoff stage metadata reports actual matches and bye slots', () {
    const pairingEngine = QualificationPlayoffPairingEngine();
    final topTwenty = pairingEngine.buildStageConfig(
      qualifiedParticipantCount: 10,
      playoffParticipantCount: 20,
      playoffWinnerCount: 10,
      gameFormat: const TournamentGameFormat(),
    );
    final topFourFromTwelve = pairingEngine.buildStageConfig(
      qualifiedParticipantCount: 12,
      playoffParticipantCount: 12,
      playoffWinnerCount: 4,
      gameFormat: const TournamentGameFormat(),
    );

    expect(topTwenty.knockoutByeCount, 0);
    expect(topFourFromTwelve.knockoutByeCount, 2);
    expect(
      knockoutBracketFormatDescription(topTwenty),
      'Qualifikations-Playoffs: 10 Spiele um 10 Plätze, 0 Freilose.',
    );
  });

  test(
    'all even candidate and winner counts yield exactly n-k game winners',
    () {
      for (
        var participantCount = 4;
        participantCount <= 40;
        participantCount += 2
      ) {
        for (
          var advancingCount = 1;
          advancingCount <= participantCount ~/ 2;
          advancingCount++
        ) {
          final rounds = engine.buildRounds(
            seededPlayers: _players(participantCount),
            advancingCount: advancingCount,
          );

          _playAllRounds(engine, rounds);

          expect(
            rounds.last
                .map((match) => match.winner)
                .whereType<TournamentPlayer>(),
            hasLength(advancingCount),
            reason: '$participantCount candidates, $advancingCount winners',
          );
          expect(
            rounds
                .expand((round) => round)
                .where(
                  (match) =>
                      match.homePlayer != null && match.awayPlayer != null,
                ),
            hasLength(participantCount - advancingCount),
            reason: '$participantCount candidates, $advancingCount winners',
          );
        }
      }
    },
  );
}

List<TournamentPlayer> _players(int count) => [
  for (var index = 1; index <= count; index++)
    TournamentPlayer.generated(index),
];

void _playAllRounds(
  QualificationPlayoffBracketEngine engine,
  List<List<GroupMatch>> rounds,
) {
  for (final round in rounds) {
    for (final match in round) {
      if (match.homePlayer != null && match.awayPlayer != null) {
        match
          ..homeLegs = 2
          ..awayLegs = 0;
      }
    }
    engine.advanceWinners(rounds);
  }
}
