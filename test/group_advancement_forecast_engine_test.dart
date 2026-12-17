import 'package:dart_tournament_manager/features/tournaments/domain/engines/group_advancement_forecast_engine.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:flutter_test/flutter_test.dart';

GroupTournamentRunStage _stage({
  required List<TournamentPlayer> players,
  required List<GroupMatch> matches,
  int qualifiers = 2,
  List<String> tieBreakers = defaultGroupTieBreakers,
}) => GroupTournamentRunStage(
  name: 'Gruppenphase',
  groupPlayType: 'round_robin',
  groups: [
    TournamentGroup(
      name: 'Gruppe A',
      playType: 'round_robin',
      players: players,
      matches: matches,
    ),
  ],
  qualificationPlan: QualificationPlan(
    totalQualifiers: qualifiers,
    fixedPerGroup: qualifiers,
    extraCount: 0,
    extraRank: 0,
    eligibleGroupSize: players.length,
    extraGroups: const [],
  ),
  tieBreakers: tieBreakers,
);

void main() {
  test('equal six-player group starts with an even group-win forecast', () {
    final players = [
      for (var index = 0; index < 6; index++)
        TournamentPlayer.generated(index + 1),
    ];
    final matches = [
      for (var home = 0; home < players.length; home++)
        for (var away = home + 1; away < players.length; away++)
          GroupMatch(
            homePlayer: players[home],
            awayPlayer: players[away],
            round: 1,
          ),
    ];
    final result = const GroupAdvancementForecastEngine().calculate(
      stage: _stage(players: players, matches: matches),
      simulations: 3000,
      seed: 7,
    );

    expect(result, hasLength(6));
    for (final chance in result.values) {
      expect(chance.groupWinProbability, inInclusiveRange(11, 22));
      expect(chance.advancementProbability, inInclusiveRange(28, 39));
    }
  });

  test('blank tournament gives every player exactly identical chances', () {
    final players = [
      for (var index = 0; index < 8; index++)
        TournamentPlayer.generated(index + 1),
    ];
    final groups = [
      for (var groupIndex = 0; groupIndex < 2; groupIndex++)
        TournamentGroup(
          name: 'Gruppe ${groupIndex + 1}',
          playType: 'round_robin',
          players: players.sublist(groupIndex * 4, groupIndex * 4 + 4),
          matches: [
            for (var home = 0; home < 4; home++)
              for (var away = home + 1; away < 4; away++)
                GroupMatch(
                  homePlayer: players[groupIndex * 4 + home],
                  awayPlayer: players[groupIndex * 4 + away],
                  round: 1,
                ),
          ],
        ),
    ];
    final stage = GroupTournamentRunStage(
      name: 'Gruppenphase',
      groupPlayType: 'round_robin',
      groups: groups,
      qualificationPlan: QualificationPlan(
        totalQualifiers: 4,
        fixedPerGroup: 2,
        extraCount: 0,
        extraRank: 0,
        eligibleGroupSize: 4,
        extraGroups: const [],
        fixedByGroup: const [2, 2],
      ),
      tieBreakers: defaultGroupTieBreakers,
    );
    final knockout = KnockoutTournamentRunStage(
      name: 'K.-o.-Phase',
      rounds: [
        [GroupMatch(round: 1), GroupMatch(round: 1)],
        [GroupMatch(round: 2)],
      ],
      participants: players,
    );
    final result = const GroupAdvancementForecastEngine().calculate(
      stage: stage,
      knockoutStage: knockout,
      simulations: 2000,
      seed: 91,
    );

    expect(result, hasLength(8));
    final reference = result.values.first;
    for (final chance in result.values) {
      expect(chance.groupWinProbability, reference.groupWinProbability);
      expect(chance.advancementProbability, reference.advancementProbability);
      expect(
        chance.tournamentWinProbability,
        reference.tournamentWinProbability,
      );
    }
    expect(reference.groupWinProbability, closeTo(25, 1e-9));
    expect(reference.advancementProbability, closeTo(50, 1e-9));
    expect(reference.tournamentWinProbability, closeTo(12.5, 1e-9));
  });

  test('forecast combines Elo and historical win rate', () {
    final stronger = TournamentPlayer(
      name: 'Stark',
      profileId: 'strong',
      isGenerated: false,
    );
    final weaker = TournamentPlayer(
      name: 'Schwach',
      profileId: 'weak',
      isGenerated: false,
    );
    final result = const GroupAdvancementForecastEngine().calculate(
      stage: _stage(
        players: [stronger, weaker],
        matches: [
          GroupMatch(homePlayer: stronger, awayPlayer: weaker, round: 1),
        ],
        qualifiers: 1,
      ),
      players: const {
        'strong': GroupAdvancementPlayerData(
          rating: 1300,
          historicalWinRate: 0.7,
        ),
        'weak': GroupAdvancementPlayerData(rating: 700, historicalWinRate: 0.3),
      },
      simulations: 2000,
      seed: 11,
    );

    expect(
      result['strong']!.groupWinProbability,
      greaterThan(result['weak']!.groupWinProbability),
    );
    expect(result['strong']!.groupWinProbability, greaterThan(80));
  });

  test('a completed win raises the winner chance over the even baseline', () {
    final players = [
      for (var index = 0; index < 6; index++)
        TournamentPlayer.generated(index + 1),
    ];
    final matches = [
      GroupMatch(
        homePlayer: players[0],
        awayPlayer: players[1],
        round: 1,
        homeLegs: 2,
        awayLegs: 0,
      ),
      for (var home = 0; home < players.length; home++)
        for (var away = home + 1; away < players.length; away++)
          if (home != 0 || away != 1)
            GroupMatch(
              homePlayer: players[home],
              awayPlayer: players[away],
              round: 1,
            ),
    ];
    final result = const GroupAdvancementForecastEngine().calculate(
      stage: _stage(players: players, matches: matches),
      simulations: 3000,
      seed: 23,
    );

    expect(
      result[players[0].tournamentIdentity]!.groupWinProbability,
      greaterThan(16.7),
    );
    expect(
      result[players[1].tournamentIdentity]!.groupWinProbability,
      lessThan(16.7),
    );
  });

  test(
    'forecast applies direct comparison before aggregate leg difference',
    () {
      final first = TournamentPlayer.generated(
        1,
      ).copyWith(name: 'Teilnehmer A');
      final second = TournamentPlayer.generated(
        2,
      ).copyWith(name: 'Teilnehmer B');
      final third = TournamentPlayer.generated(
        3,
      ).copyWith(name: 'Teilnehmer C');
      final matches = [
        GroupMatch(
          homePlayer: second,
          awayPlayer: first,
          round: 1,
          homeLegs: 2,
          awayLegs: 1,
        ),
        GroupMatch(
          homePlayer: first,
          awayPlayer: third,
          round: 1,
          homeLegs: 2,
          awayLegs: 0,
        ),
        GroupMatch(
          homePlayer: first,
          awayPlayer: third,
          round: 2,
          homeLegs: 2,
          awayLegs: 0,
        ),
        GroupMatch(
          homePlayer: second,
          awayPlayer: third,
          round: 1,
          homeLegs: 2,
          awayLegs: 0,
        ),
        GroupMatch(
          homePlayer: third,
          awayPlayer: second,
          round: 2,
          homeLegs: 2,
          awayLegs: 0,
        ),
      ];

      final result = const GroupAdvancementForecastEngine().calculate(
        stage: _stage(
          players: [first, second, third],
          matches: matches,
          qualifiers: 1,
          tieBreakers: const [
            'points',
            'headToHead',
            'legDifference',
            'legsFor',
          ],
        ),
        simulations: 20,
        seed: 41,
      );

      expect(result[second.tournamentIdentity]!.groupWinProbability, 100);
      expect(result[first.tournamentIdentity]!.groupWinProbability, 0);
    },
  );

  test(
    'Swiss forecast skips direct comparison for an incomplete tied cohort',
    () {
      final first = TournamentPlayer.generated(1).copyWith(name: 'A');
      final second = TournamentPlayer.generated(2).copyWith(name: 'B');
      final third = TournamentPlayer.generated(3).copyWith(name: 'C');
      final fourth = TournamentPlayer.generated(4).copyWith(name: 'D');
      final fifth = TournamentPlayer.generated(5).copyWith(name: 'E');
      final stage = GroupTournamentRunStage(
        name: 'Swiss',
        groupPlayType: 'swiss',
        groups: [
          TournamentGroup(
            name: 'Swiss',
            playType: 'swiss',
            players: [first, second, third, fourth, fifth],
            matches: [
              GroupMatch(
                homePlayer: first,
                awayPlayer: second,
                round: 1,
                homeLegs: 2,
                awayLegs: 1,
              ),
              GroupMatch(
                homePlayer: fourth,
                awayPlayer: first,
                round: 1,
                homeLegs: 2,
                awayLegs: 1,
              ),
              GroupMatch(
                homePlayer: second,
                awayPlayer: fifth,
                round: 1,
                homeLegs: 2,
                awayLegs: 0,
              ),
              GroupMatch(homePlayer: third, round: 1, allowsBye: true),
            ],
          ),
        ],
        qualificationPlan: const QualificationPlan(
          totalQualifiers: 1,
          fixedPerGroup: 1,
          extraCount: 0,
          extraRank: 0,
          eligibleGroupSize: 5,
          extraGroups: [],
        ),
        tieBreakers: const ['points', 'headToHead', 'legDifference', 'legsFor'],
      );

      final result = const GroupAdvancementForecastEngine().calculate(
        stage: stage,
        simulations: 1,
        seed: 7,
      );

      expect(result[second.tournamentIdentity]!.groupWinProbability, 100);
      expect(result[first.tournamentIdentity]!.groupWinProbability, 0);
    },
  );

  test(
    'cross-group forecast skips unavailable samples before absolute Elo',
    () {
      final first = TournamentPlayer(
        name: 'Lower Elo',
        isGenerated: false,
        profileId: 'lower',
      );
      final second = TournamentPlayer(
        name: 'Higher Elo',
        isGenerated: false,
        profileId: 'higher',
      );
      final stage = GroupTournamentRunStage(
        name: 'Gruppen',
        groupPlayType: 'swiss',
        groups: [
          TournamentGroup(
            name: 'Swiss A',
            playType: 'swiss',
            players: [first],
            matches: [GroupMatch(homePlayer: first, round: 1, allowsBye: true)],
          ),
          TournamentGroup(
            name: 'Swiss B',
            playType: 'swiss',
            players: [second],
            matches: const [],
          ),
        ],
        qualificationPlan: const QualificationPlan(
          totalQualifiers: 1,
          fixedPerGroup: 0,
          extraCount: 1,
          extraRank: 1,
          eligibleGroupSize: 1,
          extraGroups: [1, 2],
          fixedByGroup: [0, 0],
        ),
        tieBreakers: const ['points', 'elo'],
      );

      final result = const GroupAdvancementForecastEngine().calculate(
        stage: stage,
        players: const {
          'lower': GroupAdvancementPlayerData(rating: 1100),
          'higher': GroupAdvancementPlayerData(rating: 1300),
        },
        simulations: 1,
      );

      expect(result['higher']!.advancementProbability, 100);
      expect(result['lower']!.advancementProbability, 0);
    },
  );

  test('cross-group forecast compares match points per counted match', () {
    final groupAPlayers = [
      for (final name in ['A1', 'A2', 'A3', 'A4', 'A5'])
        TournamentPlayer(name: name, isGenerated: false),
    ];
    final groupBPlayers = [
      for (final name in ['B1', 'B2', 'B3'])
        TournamentPlayer(name: name, isGenerated: false),
    ];
    GroupMatch matchResult(
      TournamentPlayer home,
      TournamentPlayer away, {
      required bool homeWins,
    }) => GroupMatch(
      homePlayer: home,
      awayPlayer: away,
      round: 1,
      homeLegs: homeWins ? 2 : 0,
      awayLegs: homeWins ? 0 : 2,
    );
    final groupA = TournamentGroup(
      name: 'Gruppe A',
      playType: 'round_robin',
      players: groupAPlayers,
      matches: [
        matchResult(groupAPlayers[0], groupAPlayers[1], homeWins: true),
        matchResult(groupAPlayers[0], groupAPlayers[2], homeWins: true),
        matchResult(groupAPlayers[0], groupAPlayers[3], homeWins: true),
        matchResult(groupAPlayers[0], groupAPlayers[4], homeWins: false),
        matchResult(groupAPlayers[1], groupAPlayers[2], homeWins: true),
        matchResult(groupAPlayers[2], groupAPlayers[3], homeWins: true),
        matchResult(groupAPlayers[3], groupAPlayers[1], homeWins: true),
        matchResult(groupAPlayers[1], groupAPlayers[4], homeWins: true),
        matchResult(groupAPlayers[2], groupAPlayers[4], homeWins: true),
        matchResult(groupAPlayers[3], groupAPlayers[4], homeWins: true),
      ],
    );
    final groupB = TournamentGroup(
      name: 'Gruppe B',
      playType: 'round_robin',
      players: groupBPlayers,
      matches: [
        matchResult(groupBPlayers[0], groupBPlayers[1], homeWins: true),
        matchResult(groupBPlayers[0], groupBPlayers[2], homeWins: true),
        matchResult(groupBPlayers[1], groupBPlayers[2], homeWins: true),
      ],
    );
    final stage = GroupTournamentRunStage(
      name: 'Gruppen',
      groupPlayType: 'round_robin',
      groups: [groupA, groupB],
      qualificationPlan: const QualificationPlan(
        totalQualifiers: 1,
        fixedPerGroup: 0,
        extraCount: 1,
        extraRank: 1,
        eligibleGroupSize: 5,
        extraGroups: [1, 2],
      ),
      tieBreakers: const ['points'],
    );

    final result = const GroupAdvancementForecastEngine().calculate(
      stage: stage,
      simulations: 1,
    );

    expect(result['A1']!.advancementProbability, 0);
    expect(result['B1']!.advancementProbability, 100);
  });

  test(
    'eight players with two advancing per group forecast a 12.5% tournament win',
    () {
      final players = [
        for (var index = 0; index < 8; index++)
          TournamentPlayer.generated(index + 1),
      ];
      final groups = [
        for (var groupIndex = 0; groupIndex < 2; groupIndex++)
          TournamentGroup(
            name: 'Gruppe ${groupIndex + 1}',
            playType: 'round_robin',
            players: players.sublist(groupIndex * 4, groupIndex * 4 + 4),
            matches: [
              for (var home = 0; home < 4; home++)
                for (var away = home + 1; away < 4; away++)
                  GroupMatch(
                    homePlayer: players[groupIndex * 4 + home],
                    awayPlayer: players[groupIndex * 4 + away],
                    round: 1,
                  ),
            ],
          ),
      ];
      final stage = GroupTournamentRunStage(
        name: 'Gruppenphase',
        groupPlayType: 'round_robin',
        groups: groups,
        qualificationPlan: QualificationPlan(
          totalQualifiers: 4,
          fixedPerGroup: 2,
          extraCount: 0,
          extraRank: 0,
          eligibleGroupSize: 4,
          extraGroups: const [],
          fixedByGroup: const [2, 2],
        ),
        tieBreakers: defaultGroupTieBreakers,
      );
      final knockout = KnockoutTournamentRunStage(
        name: 'K.-o.-Phase',
        rounds: [
          [GroupMatch(round: 1), GroupMatch(round: 1)],
          [GroupMatch(round: 2)],
        ],
        participants: players,
      );
      final result = const GroupAdvancementForecastEngine().calculate(
        stage: stage,
        knockoutStage: knockout,
        simulations: 4000,
        seed: 31,
      );

      expect(result, hasLength(8));
      for (final chance in result.values) {
        expect(chance.advancementProbability, inInclusiveRange(47, 53));
        expect(chance.tournamentWinProbability, inInclusiveRange(11, 14));
      }
    },
  );
}
