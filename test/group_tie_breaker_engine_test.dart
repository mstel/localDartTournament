import 'package:dart_tournament_manager/features/tournaments/domain/engines/group_tie_breaker_engine.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/engines/group_standings_engine.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Elo resolves equal Swiss results from the tournament snapshot', () {
    final lower = TournamentPlayer(
      name: 'Lower Elo',
      isGenerated: false,
      profileId: 'lower',
    );
    final higher = TournamentPlayer(
      name: 'Higher Elo',
      isGenerated: false,
      profileId: 'higher',
    );
    final group = TournamentGroup(
      name: 'Swiss',
      playType: 'swiss',
      players: [lower, higher],
      matches: [
        GroupMatch(
          round: 1,
          homePlayer: lower,
          awayPlayer: higher,
          homeLegs: 2,
          awayLegs: 2,
        ),
      ],
    );
    final tournament = CreatedTournament(
      name: 'Elo test',
      players: [lower, higher],
      stages: const [],
      runStages: const [],
      countsForRanking: true,
      rankingIds: const ['elo-ranking'],
      tieBreakEloRatings: const {'lower': 1100, 'higher': 1400},
    );

    final standings = const GroupStandingsEngine().calculate(group, const [
      'points',
      'elo',
    ], tournament: tournament);

    expect(standings.map((standing) => standing.player.name), [
      'Higher Elo',
      'Lower Elo',
    ]);
    expect(standings.first.eloRating, 1400);
    expect(
      CreatedTournament.fromJson(tournament.toJson()).tieBreakEloRatings,
      tournament.tieBreakEloRatings,
    );
  });

  test('random tie resolution choice and seed survive persistence', () {
    final player = _player('Player');
    final group = TournamentGroup(
      name: 'Group',
      playType: 'round_robin',
      players: [player],
      matches: const [],
      tieResolutionSeed: 12345,
    );
    final tournament = CreatedTournament(
      name: 'Tie resolution',
      players: [player],
      stages: const [],
      runStages: [
        GroupTournamentRunStage(
          name: 'Groups',
          groupPlayType: 'round_robin',
          groups: [group],
          qualificationPlan: null,
          tieBreakers: const ['points'],
          tieResolutionMode: 'random',
        ),
      ],
    );

    final restored = CreatedTournament.fromJson(tournament.toJson());
    final restoredStage = restored.runStages.single as GroupTournamentRunStage;

    expect(restoredStage.tieResolutionMode, 'random');
    expect(restoredStage.groups.single.tieResolutionSeed, 12345);
  });

  test('median Buchholz omits the highest and lowest opponent scores', () {
    final first = _player('First');
    final second = _player('Second');
    final low = _player('Low');
    final middle = _player('Middle');
    final high = _player('High');
    final otherLow = _player('Other low');
    final otherMiddle = _player('Other middle');
    final otherHigh = _player('Other high');
    final group = TournamentGroup(
      name: 'Swiss',
      playType: 'swiss',
      players: [
        first,
        second,
        low,
        middle,
        high,
        otherLow,
        otherMiddle,
        otherHigh,
      ],
      matches: [
        _result(first, low),
        _result(first, middle),
        _result(first, high),
        _result(second, otherLow),
        _result(second, otherMiddle),
        _result(second, otherHigh),
      ],
    );
    final standings = [
      _standing(first, 3),
      _standing(second, 3),
      _standing(low, 0),
      _standing(middle, 3),
      _standing(high, 9),
      _standing(otherLow, 0),
      _standing(otherMiddle, 0),
      _standing(otherHigh, 0),
    ];
    const engine = GroupTieBreakerEngine();

    expect(engine.buchholz(group, first, standings), 12);
    expect(engine.medianBuchholz(group, first, standings), 3);
    expect(engine.medianBuchholz(group, second, standings), 0);
    expect(
      engine.compare(
        standings[0],
        standings[1],
        const ['points', 'medianBuchholz'],
        group: group,
        standings: standings,
      ),
      lessThan(0),
    );
  });

  test('legacy Swiss defaults migrate while explicit empty rules persist', () {
    final legacy = TournamentStage.fromJson({
      'name': 'Swiss',
      'type': 'swiss',
      'groupPlayType': 'swiss',
      'groupTieBreakers': ['points', 'headToHead', 'legDifference', 'legsFor'],
    });
    final deliberatelyEmpty = TournamentStage.fromJson({
      'name': 'Swiss',
      'type': 'swiss',
      'groupPlayType': 'swiss',
      'groupTieBreakers': <String>[],
      'tieBreakerConfigVersion': 2,
    });
    final deliberatelyOrdered = TournamentStage.fromJson({
      'name': 'Swiss',
      'type': 'swiss',
      'groupPlayType': 'swiss',
      'groupTieBreakers': ['points', 'headToHead', 'legDifference', 'legsFor'],
      'tieBreakerConfigVersion': 2,
    });

    expect(legacy.groupTieBreakers, defaultSwissTieBreakers);
    expect(legacy.toJson()['tieBreakerConfigVersion'], 2);
    expect(deliberatelyEmpty.groupTieBreakers, isEmpty);
    expect(deliberatelyOrdered.groupTieBreakers, [
      'points',
      'headToHead',
      'legDifference',
      'legsFor',
    ]);
  });
}

TournamentPlayer _player(String name) =>
    TournamentPlayer(name: name, isGenerated: false);

PlayerStanding _standing(TournamentPlayer player, int points) =>
    PlayerStanding(player)..points = points;

GroupMatch _result(TournamentPlayer home, TournamentPlayer away) => GroupMatch(
  round: 1,
  homePlayer: home,
  awayPlayer: away,
  homeLegs: 3,
  awayLegs: 0,
);
