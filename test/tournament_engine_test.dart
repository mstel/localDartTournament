import 'package:dart_tournament_manager/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('round robin engine creates repeated pairings', () {
    final players = List.generate(4, TournamentPlayer.generated);

    final matches = tournamentEngine.buildRoundRobinMatches(
      players,
      repeatCount: 2,
    );

    expect(matches, hasLength(12));
    expect(tournamentEngine.roundRobinMatchCount(4, 2), 12);
    expect(matches.first.homePlayer, players[0]);
    expect(matches.first.awayPlayer, players[3]);
  });

  test('engine estimates knockout and elimination sizes', () {
    expect(tournamentEngine.knockoutPlayableMatchCount(8), 7);
    expect(tournamentEngine.eliminationMatchEstimate(8, 2), 14);
    expect(tournamentEngine.knockoutMatchSlotCount(8), 7);
    expect(tournamentEngine.knockoutMatchSlotCount(8, qualifyingRank: 4), 4);
    expect(tournamentEngine.doubleEliminationMatchSlotCount(4), 7);
    expect(tournamentEngine.nextPowerOfTwo(9), 16);
    expect(tournamentEngine.seedOrderForSize(4), [1, 4, 2, 3]);
  });

  test('elimination slot counts enforce the phase cap before allocation', () {
    expect(tournamentEngine.knockoutMatchSlotCount(256), 255);
    expect(tournamentEngine.doubleEliminationMatchSlotCount(256), 511);
    expect(
      () => TournamentEngine.ensurePhaseCapacity(
        tournamentEngine.doubleEliminationMatchSlotCount(256),
      ),
      throwsArgumentError,
    );
  });

  test('round robin generation stops before exceeding the phase capacity', () {
    final largestAllowed = List.generate(32, TournamentPlayer.generated);
    expect(
      tournamentEngine.buildRoundRobinMatches(largestAllowed),
      hasLength(496),
    );

    final tooLarge = List.generate(33, TournamentPlayer.generated);
    expect(
      () => tournamentEngine.buildRoundRobinMatches(tooLarge),
      throwsArgumentError,
    );
  });

  test(
    'empty and single-player fields and extended group labels are stable',
    () {
      expect(tournamentEngine.buildRoundRobinMatches(const []), isEmpty);
      expect(
        tournamentEngine.buildRoundRobinMatches([
          TournamentPlayer.generated(1),
        ]),
        isEmpty,
      );
      expect(tournamentEngine.roundRobinMatchCount(0, 3), 0);
      expect(tournamentEngine.roundRobinMatchCount(1, 3), 0);
      expect(groupLabel(1), 'Gruppe A');
      expect(groupLabel(26), 'Gruppe Z');
      expect(groupLabel(27), 'Gruppe AA');
      expect(groupLabel(52), 'Gruppe AZ');
      expect(groupLabel(53), 'Gruppe BA');
    },
  );
}
