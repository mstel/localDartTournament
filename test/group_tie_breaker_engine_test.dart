import 'package:dart_tournament_manager/features/tournaments/domain/engines/group_tie_breaker_engine.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/engines/group_standings_engine.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/qualification_decision_record.dart';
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

  test('tournament defaults omit group Buchholz and place Elo last', () {
    expect(defaultGroupTieBreakers, isNot(contains('buchholz')));
    expect(defaultGroupTieBreakers.last, 'elo');
    expect(defaultSwissTieBreakers.last, 'elo');
  });

  test('deciders only compare the two players in that decider', () {
    final first = _player('First');
    final firstOpponent = _player('First opponent');
    final second = _player('Second');
    final secondOpponent = _player('Second opponent');
    final standings = [
      _standing(first, 6),
      _standing(firstOpponent, 6),
      _standing(second, 6),
      _standing(secondOpponent, 6),
    ];
    final firstDecider = GroupMatch(
      round: 1,
      homePlayer: first,
      awayPlayer: firstOpponent,
      homeLegs: 3,
      awayLegs: 0,
      isDecider: true,
    );
    final secondDecider = GroupMatch(
      round: 1,
      homePlayer: second,
      awayPlayer: secondOpponent,
      homeLegs: 0,
      awayLegs: 3,
      isDecider: true,
    );

    expect(
      const GroupTieBreakerEngine().compare(
        standings[0],
        standings[2],
        const [],
        matches: [firstDecider, secondDecider],
        includeDeciders: true,
      ),
      0,
    );
  });

  test('mini round-robin deciders rank the full tied cohort', () {
    final first = _player('First');
    final second = _player('Second');
    final third = _player('Third');
    final outside = _player('Outside the tie');
    final standings = [
      _standing(first, 6),
      _standing(second, 6),
      _standing(third, 6),
      _standing(outside, 2),
    ];
    final deciders = [
      GroupMatch(
        round: 1,
        homePlayer: first,
        awayPlayer: second,
        homeLegs: 3,
        awayLegs: 0,
        isDecider: true,
      ),
      GroupMatch(
        round: 1,
        homePlayer: first,
        awayPlayer: third,
        homeLegs: 3,
        awayLegs: 0,
        isDecider: true,
      ),
      GroupMatch(
        round: 1,
        homePlayer: second,
        awayPlayer: third,
        homeLegs: 3,
        awayLegs: 0,
        isDecider: true,
      ),
    ];

    expect(
      const GroupTieBreakerEngine().compare(
        standings[0],
        standings[1],
        const [],
        matches: deciders,
        includeDeciders: true,
      ),
      lessThan(0),
    );
    expect(
      const GroupTieBreakerEngine().compare(
        standings[1],
        standings[2],
        const [],
        matches: deciders,
        includeDeciders: true,
      ),
      lessThan(0),
    );
  });

  test('shared decider ranks its selected winner above other participants', () {
    final first = _player('First');
    final second = _player('Second');
    final third = _player('Third');
    final outside = _player('Outside the tie');
    final standings = [
      _standing(first, 6),
      _standing(second, 6),
      _standing(third, 6),
      _standing(outside, 2),
    ];
    final match = GroupMatch(
      players: [first, second, third],
      round: 1,
      isDecider: true,
    )..markSharedDecider(second);

    expect(
      const GroupTieBreakerEngine().compare(
        standings[1],
        standings[0],
        const [],
        matches: [match],
        includeDeciders: true,
      ),
      lessThan(0),
    );
    expect(
      const GroupTieBreakerEngine().compare(
        standings[0],
        standings[2],
        const [],
        matches: [match],
        includeDeciders: true,
      ),
      0,
    );
    expect(
      const GroupTieBreakerEngine().compare(
        standings[1],
        standings[3],
        const [],
        matches: [match],
        includeDeciders: true,
      ),
      0,
    );
  });

  test(
    'manual general tie order controls equal standings deterministically',
    () {
      final first = _player('First');
      final second = _player('Second');
      final group = TournamentGroup(
        name: 'A',
        playType: 'round_robin',
        players: [first, second],
        matches: const [],
        tieResolutionMode: 'manual',
        tieManualOrder: [second.tournamentIdentity, first.tournamentIdentity],
      );
      final standings = const GroupStandingsEngine().calculate(group, const [
        'points',
      ]);

      expect(standings.map((standing) => standing.player), [second, first]);
    },
  );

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
          tieDeciderMode: 'shared',
        ),
      ],
    );

    final restored = CreatedTournament.fromJson(tournament.toJson());
    final restoredStage = restored.runStages.single as GroupTournamentRunStage;

    expect(restoredStage.tieResolutionMode, 'random');
    expect(restoredStage.tieDeciderMode, 'shared');
    expect(restoredStage.groups.single.tieResolutionSeed, 12345);
  });

  test('qualification decision record survives tournament persistence', () {
    final player = _player('Player');
    final participant = QualificationDecisionParticipant(
      playerId: 'player-1',
      playerName: player.name,
      groupName: 'Group A',
      place: 2,
      activeValues: const {'points': '6', 'elo': '1200'},
    );
    final tournament = CreatedTournament(
      name: 'Decision log',
      players: [player],
      stages: const [],
      runStages: const [],
      qualificationDecisionLog: [
        QualificationDecisionRecord(
          id: 'decision-1',
          createdAt: DateTime.utc(2026, 1, 1),
          stageIndex: 0,
          stageName: 'Groups',
          action: 'random',
          reason: 'Unresolved tie',
          tieBreakers: const ['points', 'elo'],
          participants: [participant],
          sourceFingerprint: 'sha256-test-fingerprint',
          seed: 1456,
        ),
      ],
    );

    final restored = CreatedTournament.fromJson(tournament.toJson());
    final record = restored.qualificationDecisionLog.single;
    expect(record.action, 'random');
    expect(record.seed, 1456);
    expect(record.sourceFingerprint, 'sha256-test-fingerprint');
    expect(record.participants.single.activeValues, {
      'points': '6',
      'elo': '1200',
    });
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
    final explanation = engine.explainDetailedComparison(
      standings[0],
      standings[1],
      const ['points', 'medianBuchholz'],
      group: group,
      standings: standings,
    );
    expect(explanation, contains('Matchpunkte: 3 : 3'));
    expect(explanation, contains('Median-Buchholz: 3 : 0'));
    expect(explanation, contains('Entscheidung: Median-Buchholz entscheidet'));
  });

  test('three-way head-to-head uses the tied players mini-table', () {
    final first = _player('First');
    final second = _player('Second');
    final third = _player('Third');
    final standings = [
      _standing(first, 6),
      _standing(second, 6),
      _standing(third, 6),
    ];
    final group = TournamentGroup(
      name: 'Group',
      playType: 'round_robin',
      players: [first, second, third],
      matches: [
        _result(first, second),
        _result(second, third),
        _result(third, first),
      ],
    );

    expect(
      const GroupTieBreakerEngine().compare(
        standings[0],
        standings[1],
        const ['points', 'headToHead'],
        matches: group.matches,
        group: group,
        standings: standings,
      ),
      0,
    );
  });

  test(
    'Swiss head-to-head is skipped for an incomplete three-player cohort',
    () {
      final first = _player('A');
      final second = _player('B');
      final third = _player('C');
      final standings = [
        _standing(first, 6)
          ..legsFor = 8
          ..legsAgainst = 4,
        _standing(second, 6)
          ..legsFor = 10
          ..legsAgainst = 4,
        _standing(third, 6)
          ..legsFor = 5
          ..legsAgainst = 5,
      ];
      final matches = [_result(first, second)];
      const engine = GroupTieBreakerEngine();

      expect(
        engine.compare(
          standings[0],
          standings[1],
          const ['points', 'headToHead', 'legDifference'],
          matches: matches,
          standings: standings,
        ),
        greaterThan(0),
      );
      expect(
        engine.explainDetailedComparison(
          standings[0],
          standings[1],
          const ['points', 'headToHead', 'legDifference'],
          matches: matches,
          standings: standings,
        ),
        contains('nicht angewendet: unvollständige Mini-Tabelle'),
      );
    },
  );

  test('two-player Swiss head-to-head uses their completed encounter', () {
    final winner = _player('Winner');
    final loser = _player('Loser');
    final standings = [_standing(winner, 6), _standing(loser, 6)];

    expect(
      const GroupTieBreakerEngine().compare(
        standings[0],
        standings[1],
        const ['points', 'headToHead'],
        matches: [_result(winner, loser)],
        standings: standings,
      ),
      lessThan(0),
    );
  });

  test('Buchholz includes a virtual opponent for a Swiss bye', () {
    final player = _player('Bye recipient');
    final opponent = _player('Played opponent');
    final group = TournamentGroup(
      name: 'Swiss',
      playType: 'swiss',
      players: [player, opponent],
      matches: [
        GroupMatch(round: 1, homePlayer: player, allowsBye: true),
        GroupMatch(
          round: 2,
          homePlayer: player,
          awayPlayer: opponent,
          homeLegs: 1,
          awayLegs: 1,
        ),
      ],
    );
    final standings = [_standing(player, 4), _standing(opponent, 4)];

    expect(const GroupTieBreakerEngine().buchholz(group, player, standings), 5);
    expect(
      const GroupTieBreakerEngine().medianBuchholz(group, player, standings),
      5,
    );
  });

  test('cross-group comparisons normalize metrics by counted games', () {
    final first = _standing(_player('First'), 9)
      ..played = 3
      ..legsFor = 18
      ..legsAgainst = 12
      ..buchholz = 15;
    final second = _standing(_player('Second'), 12)
      ..played = 4
      ..legsFor = 24
      ..legsAgainst = 16
      ..buchholz = 20;
    final engine = const GroupTieBreakerEngine();

    expect(engine.compareAcrossGroups(first, second, const ['points']), 0);
    expect(
      engine.compareAcrossGroups(first, second, const ['legDifference']),
      0,
    );
    expect(engine.compareAcrossGroups(first, second, const ['buchholz']), 0);
    final explanation = engine.explainDetailedAcrossGroups(
      first,
      second,
      const ['points', 'headToHead', 'legDifference', 'buchholz'],
    );
    expect(explanation, contains('Matchpunkte: 9/3 : 12/4'));
    expect(
      explanation,
      contains('Direkter Vergleich: nicht gruppenübergreifend anwendbar'),
    );
    expect(explanation, contains('Buchholz: 15/3 : 20/4'));
  });

  test(
    'cross-group median Buchholz uses retained opponents as denominator',
    () {
      final first = _standing(_player('First'), 9)
        ..played = 3
        ..medianBuchholz = 9;
      final second = _standing(_player('Second'), 15)
        ..played = 5
        ..medianBuchholz = 20;
      const engine = GroupTieBreakerEngine();

      expect(
        engine.compareAcrossGroups(first, second, const ['medianBuchholz']),
        lessThan(0),
      );
      expect(
        engine.explainAcrossGroups(first, second, const ['medianBuchholz']),
        contains('9/1 : 20/3'),
      );
    },
  );

  test('cross-group Elo stays absolute and empty samples are skipped', () {
    final first = _standing(_player('First'), 0)
      ..played = 0
      ..eloRating = 1200;
    final second = _standing(_player('Second'), 3)
      ..played = 1
      ..eloRating = 1100;

    expect(
      const GroupTieBreakerEngine().compareAcrossGroups(first, second, const [
        'points',
        'elo',
      ]),
      lessThan(0),
    );
  });

  test('legacy Swiss defaults migrate while explicit empty rules persist', () {
    expect(defaultGroupTieBreakers, contains('elo'));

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
