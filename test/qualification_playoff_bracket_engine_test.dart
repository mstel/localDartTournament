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

  test(
    '12 candidates produce exactly 4 winners without extra eliminations',
    () {
      final rounds = engine.buildRounds(
        seededPlayers: _players(12),
        advancingCount: 4,
      );

      expect(rounds.map((round) => round.length), [8, 4]);
      expect(
        rounds.first.where((match) => match.awayPlayer != null),
        hasLength(4),
      );
      _playAllRounds(engine, rounds);
      expect(
        rounds.last.map((match) => match.winner).whereType<TournamentPlayer>(),
        hasLength(4),
      );
    },
  );

  test('40 candidates produce exactly 16 winners', () {
    final rounds = engine.buildRounds(
      seededPlayers: _players(40),
      advancingCount: 16,
    );

    expect(rounds.map((round) => round.length), [32, 16]);
    _playAllRounds(engine, rounds);
    expect(
      rounds.last.map((match) => match.winner).whereType<TournamentPlayer>(),
      hasLength(16),
    );
  });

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
    expect(topFourFromTwelve.knockoutByeCount, 4);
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
