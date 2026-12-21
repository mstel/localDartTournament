import 'package:flutter_test/flutter_test.dart';
import 'package:dart_tournament_manager/features/rankings/domain/local_elo_calculator.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';

CreatedTournament tournament(
  String id,
  DateTime date,
  String home,
  String away, {
  bool assigned = true,
}) {
  final match = GroupMatch(
    round: 1,
    homePlayer: TournamentPlayer(
      profileId: home,
      name: home,
      isGenerated: false,
    ),
    awayPlayer: TournamentPlayer(
      profileId: away,
      name: away,
      isGenerated: false,
    ),
    homeLegs: 2,
    awayLegs: 0,
  );
  return CreatedTournament(
    id: id,
    name: id,
    createdAt: date,
    startedAt: date,
    players: [match.homePlayer!, match.awayPlayer!],
    stages: [],
    runStages: [
      KnockoutTournamentRunStage(
        name: 'Finale',
        rounds: [
          [match],
        ],
      ),
    ],
    rankingIds: assigned ? const ['season'] : const [],
  );
}

CreatedTournament tournamentWithMatches(
  String id,
  DateTime date,
  List<GroupMatch> matches,
) => CreatedTournament(
  id: id,
  name: id,
  createdAt: date,
  startedAt: date,
  players: const [],
  stages: const [],
  runStages: [
    KnockoutTournamentRunStage(name: 'Turnier', rounds: [matches]),
  ],
  rankingIds: const ['season'],
);

TournamentPlayer localPlayer(String name) =>
    TournamentPlayer(name: name, isGenerated: false);

void main() {
  const calculator = LocalEloCalculator();

  test('only counts completed matches between assigned ranking players', () {
    final snapshot = calculator.calculate(
      players: const {'a': 'Anna', 'b': 'Ben'},
      tournaments: [
        tournament('ranked-match', DateTime.utc(2026, 2), 'a', 'b'),
        tournament('guest-match', DateTime.utc(2026, 3), 'a', 'guest'),
      ],
      rankingId: 'season',
      now: DateTime.utc(2026, 12),
    );

    expect(snapshot.entries.map((player) => player.id).toSet(), {'a', 'b'});
    expect(snapshot.entries.every((player) => player.matches == 1), isTrue);
    expect(snapshot.history['a'], hasLength(1));
    expect(snapshot.history['a']!.single.opponentName, 'Ben');
  });

  test('counts a restored knockout match only once in a group phase', () {
    final home = TournamentPlayer(
      profileId: 'home',
      name: 'Anna',
      isGenerated: false,
    );
    final away = TournamentPlayer(
      profileId: 'away',
      name: 'Ben',
      isGenerated: false,
    );
    final match = GroupMatch(
      homePlayer: home,
      awayPlayer: away,
      round: 1,
      homeLegs: 2,
      awayLegs: 0,
    );
    final tournament = CreatedTournament(
      id: 'group-knockout',
      name: 'Group and knockout',
      createdAt: DateTime.utc(2026, 2),
      startedAt: DateTime.utc(2026, 2),
      players: [home, away],
      stages: const [],
      runStages: [
        GroupTournamentRunStage(
          name: 'Groups',
          groupPlayType: 'mini_knockout',
          groups: [
            TournamentGroup(
              name: 'A',
              playType: 'mini_knockout',
              players: [home, away],
              matches: [match],
              knockoutRounds: [
                [match],
              ],
            ),
          ],
          qualificationPlan: null,
          tieBreakers: const [],
        ),
      ],
      rankingIds: const ['season'],
    );
    final restored = CreatedTournament.fromJson(tournament.toJson());

    final snapshot = calculator.calculate(
      players: const {'home': 'Anna', 'away': 'Ben'},
      tournaments: [restored],
      rankingId: 'season',
    );

    expect(snapshot.history['home'], hasLength(1));
    expect(
      snapshot.entries.singleWhere((player) => player.id == 'home').matches,
      1,
    );
  });

  test(
    'does not count catalog players outside the ranking as local guests',
    () {
      final snapshot = calculator.calculate(
        players: const {'a': 'Anna', 'b': 'Ben'},
        tournaments: [
          tournament('catalog-outsider', DateTime.utc(2026, 2), 'a', 'guest'),
        ],
        rankingId: 'season',
        countUnassignedPlayers: true,
      );

      expect(snapshot.entries, isEmpty);
      expect(snapshot.history, isEmpty);
    },
  );

  test('local players start at 1000 per tournament but keep Elo within it', () {
    final first = tournamentWithMatches('guest-day-1', DateTime.utc(2026, 1), [
      GroupMatch(
        round: 1,
        homePlayer: localPlayer('Gast'),
        awayPlayer: const TournamentPlayer(
          profileId: 'a',
          name: 'Anna',
          isGenerated: false,
        ),
        homeLegs: 2,
        awayLegs: 0,
      ),
      GroupMatch(
        round: 2,
        homePlayer: localPlayer('Gast'),
        awayPlayer: const TournamentPlayer(
          profileId: 'a',
          name: 'Anna',
          isGenerated: false,
        ),
        homeLegs: 2,
        awayLegs: 0,
      ),
    ]);
    final second = tournamentWithMatches('guest-day-2', DateTime.utc(2026, 2), [
      GroupMatch(
        round: 1,
        homePlayer: localPlayer('Gast'),
        awayPlayer: const TournamentPlayer(
          profileId: 'a',
          name: 'Anna',
          isGenerated: false,
        ),
        homeLegs: 2,
        awayLegs: 0,
      ),
    ]);

    final snapshot = calculator.calculate(
      players: const {'a': 'Anna', 'b': 'Ben'},
      tournaments: [first, second],
      rankingId: 'season',
      countUnassignedPlayers: true,
    );
    final firstGuestKey = calculator.participantKey(
      first,
      localPlayer('Gast'),
      includeUnassignedPlayers: true,
    );
    final secondGuestKey = calculator.participantKey(
      second,
      localPlayer('Gast'),
      includeUnassignedPlayers: true,
    );
    final firstGuestHistory = snapshot.history[firstGuestKey]!;
    final secondGuestHistory = snapshot.history[secondGuestKey]!;

    expect(snapshot.entries.map((player) => player.id), ['a']);
    expect(firstGuestHistory, hasLength(2));
    expect(firstGuestHistory.first.ratingBefore, 1000);
    expect(firstGuestHistory.last.ratingBefore, greaterThan(1000));
    expect(secondGuestHistory.single.ratingBefore, 1000);
    expect(
      snapshot.entries.singleWhere((player) => player.id == 'a').matches,
      3,
    );
  });

  test(
    'manual tournament date controls ranking year and match history date',
    () {
      final datedTournament = tournament(
        'historical-tournament',
        DateTime(2026, 8),
        'a',
        'b',
      )..tournamentDate = DateTime(2019, 6, 12);

      final snapshot = calculator.calculate(
        players: const {'a': 'Anna', 'b': 'Ben'},
        tournaments: [datedTournament],
        rankingId: 'season',
        validFromYear: 2019,
        validToYear: 2019,
      );

      expect(snapshot.entries.every((player) => player.matches == 1), isTrue);
      expect(snapshot.history['a']!.single.playedAt, DateTime(2019, 6, 12));
    },
  );

  test(
    'exposes exact ranked deltas for the corresponding tournament match',
    () {
      final ranked = tournament(
        'ranked-match',
        DateTime.utc(2026, 2),
        'a',
        'b',
      );
      final match = (ranked.runStages.single as KnockoutTournamentRunStage)
          .rounds
          .single
          .single;
      final snapshot = calculator.calculate(
        players: const {'a': 'Anna', 'b': 'Ben'},
        tournaments: [ranked],
        rankingId: 'season',
      );

      final delta = snapshot.matchDeltas[calculator.matchKey(ranked, match)];
      expect(delta?.home, 13);
      expect(delta?.away, -13);
    },
  );

  test(
    'Elo excludes walkovers and disqualifications but rates played forfeits',
    () {
      final home = const TournamentPlayer(
        profileId: 'a',
        name: 'Anna',
        isGenerated: false,
      );
      final away = const TournamentPlayer(
        profileId: 'b',
        name: 'Ben',
        isGenerated: false,
      );
      final regular = GroupMatch(
        round: 1,
        homePlayer: home,
        awayPlayer: away,
        homeLegs: 2,
        awayLegs: 0,
      );
      final walkover = GroupMatch(round: 2, homePlayer: home, awayPlayer: away)
        ..markWalkover(home);
      final forfeit = GroupMatch(
        round: 3,
        homePlayer: home,
        awayPlayer: away,
        startedAt: DateTime.utc(2026, 2, 1, 12),
        startedPlayers: 'a|b',
      )..markForfeit(away);
      final unstartedForfeit = GroupMatch(
        round: 6,
        homePlayer: home,
        awayPlayer: away,
      )..markForfeit(home);
      final disqualified = GroupMatch(
        round: 4,
        homePlayer: home,
        awayPlayer: away,
      )..markDisqualified(away);
      final sharedDecider = GroupMatch(
        round: 5,
        homePlayer: home,
        awayPlayer: away,
        players: [home, away],
        isDecider: true,
      )..markSharedDecider(home);
      final tournament = tournamentWithMatches(
        'outcome-ratings',
        DateTime.utc(2026, 2),
        [
          regular,
          walkover,
          forfeit,
          disqualified,
          sharedDecider,
          unstartedForfeit,
        ],
      );

      final snapshot = calculator.calculate(
        players: const {'a': 'Anna', 'b': 'Ben'},
        tournaments: [tournament],
        rankingId: 'season',
      );

      expect(snapshot.entries.every((player) => player.matches == 2), isTrue);
      expect(
        snapshot.matchDeltas[calculator.matchKey(tournament, regular)],
        isNotNull,
      );
      expect(
        snapshot.matchDeltas[calculator.matchKey(tournament, walkover)],
        isNull,
      );
      expect(
        snapshot.matchDeltas[calculator.matchKey(tournament, forfeit)],
        isNotNull,
      );
      expect(
        snapshot.matchDeltas[calculator.matchKey(tournament, unstartedForfeit)],
        isNull,
      );
      expect(
        snapshot.matchDeltas[calculator.matchKey(tournament, disqualified)],
        isNull,
      );
      expect(
        snapshot.matchDeltas[calculator.matchKey(tournament, sharedDecider)],
        isNull,
      );
    },
  );

  test('redistributes absence decay points and preserves total Elo', () {
    final prior = tournamentWithMatches('prior', DateTime.utc(2026, 1), [
      GroupMatch(
        round: 1,
        homePlayer: const TournamentPlayer(
          profileId: 'a',
          name: 'Anna',
          isGenerated: false,
        ),
        awayPlayer: const TournamentPlayer(
          profileId: 'c',
          name: 'Chris',
          isGenerated: false,
        ),
        homeLegs: 0,
        awayLegs: 2,
      ),
    ]);
    final snapshot = calculator.calculate(
      players: const {'a': 'Anna', 'b': 'Ben', 'c': 'Chris'},
      tournaments: [
        prior,
        tournament('played', DateTime.utc(2026, 2), 'a', 'b'),
      ],
      rankingId: 'season',
      absenceDecayEnabled: true,
      absenceDecayPoints: 10,
    );

    expect(
      snapshot.entries.map((player) => player.rating).reduce((a, b) => a + b),
      3000,
    );
    expect(
      snapshot.entries.singleWhere((player) => player.id == 'c').rating,
      1003,
    );
    expect(
      snapshot.history['c']!.singleWhere((item) => item.matchIndex == -1).delta,
      -10,
    );
    final decayDeltas = snapshot.history.values
        .expand((items) => items)
        .where((item) => item.matchIndex == -1)
        .map((item) => item.delta);
    expect(decayDeltas.reduce((a, b) => a + b), 0);
  });

  test(
    'caps decay at the start rating unless below-start decay is enabled',
    () {
      final first = tournamentWithMatches('first', DateTime.utc(2026, 1), [
        GroupMatch(
          round: 1,
          homePlayer: const TournamentPlayer(
            profileId: 'a',
            name: 'Anna',
            isGenerated: false,
          ),
          awayPlayer: const TournamentPlayer(
            profileId: 'c',
            name: 'Chris',
            isGenerated: false,
          ),
          homeLegs: 0,
          awayLegs: 2,
        ),
        GroupMatch(
          round: 1,
          homePlayer: const TournamentPlayer(
            profileId: 'a',
            name: 'Anna',
            isGenerated: false,
          ),
          awayPlayer: const TournamentPlayer(
            profileId: 'b',
            name: 'Ben',
            isGenerated: false,
          ),
          homeLegs: 2,
          awayLegs: 0,
        ),
      ]);
      final second = tournament('second', DateTime.utc(2026, 2), 'a', 'b');
      LocalEloSnapshot calculate({required bool allowBelowStart}) =>
          calculator.calculate(
            players: const {'a': 'Anna', 'b': 'Ben', 'c': 'Chris'},
            tournaments: [first, second],
            rankingId: 'season',
            absenceDecayEnabled: true,
            absenceDecayPoints: 50,
            allowDecayBelowStartRating: allowBelowStart,
          );
      final capped = calculate(allowBelowStart: false);
      final belowStartAllowed = calculate(allowBelowStart: true);
      final cappedWithBothReasons = calculator.calculate(
        players: const {'a': 'Anna', 'b': 'Ben', 'c': 'Chris'},
        tournaments: [first, second],
        rankingId: 'season',
        absenceDecayEnabled: true,
        absenceDecayPoints: 50,
        inactivityDecayEnabled: true,
        inactivityGraceTournaments: 0,
        inactivityDecayPoints: 20,
      );

      expect(
        capped.entries.singleWhere((player) => player.id == 'c').rating,
        1000,
      );
      expect(
        capped.entries.map((player) => player.rating).reduce((a, b) => a + b),
        3000,
      );
      expect(
        belowStartAllowed.entries
            .singleWhere((player) => player.id == 'c')
            .rating,
        963,
      );
      expect(
        belowStartAllowed.entries
            .map((player) => player.rating)
            .reduce((a, b) => a + b),
        3000,
      );
      final cappedDecay = cappedWithBothReasons.history['c']!
          .where(
            (item) => item.tournamentId == 'second' && item.decayReason != null,
          )
          .toList();
      expect(cappedDecay.map((item) => item.delta), [-9, -4]);
    },
  );

  test(
    'starts inactivity decay only after the configured missed tournaments',
    () {
      final prior = tournamentWithMatches('prior', DateTime.utc(2026, 1), [
        GroupMatch(
          round: 1,
          homePlayer: const TournamentPlayer(
            profileId: 'a',
            name: 'Anna',
            isGenerated: false,
          ),
          awayPlayer: const TournamentPlayer(
            profileId: 'c',
            name: 'Chris',
            isGenerated: false,
          ),
          homeLegs: 0,
          awayLegs: 2,
        ),
      ]);
      final snapshot = calculator.calculate(
        players: const {'a': 'Anna', 'b': 'Ben', 'c': 'Chris'},
        tournaments: [
          prior,
          tournament('first', DateTime.utc(2026, 2), 'a', 'b'),
          tournament('second', DateTime.utc(2026, 3), 'a', 'b'),
        ],
        rankingId: 'season',
        inactivityDecayEnabled: true,
        inactivityGraceTournaments: 1,
        inactivityDecayPoints: 4,
      );

      expect(
        snapshot.entries.singleWhere((player) => player.id == 'c').rating,
        1009,
      );
      expect(
        snapshot.entries.map((player) => player.rating).reduce((a, b) => a + b),
        3000,
      );
    },
  );

  test('records decay reasons and attributes each transferred point', () {
    final prior = tournamentWithMatches('prior', DateTime.utc(2026, 1), [
      GroupMatch(
        round: 1,
        homePlayer: const TournamentPlayer(
          profileId: 'a',
          name: 'Anna',
          isGenerated: false,
        ),
        awayPlayer: const TournamentPlayer(
          profileId: 'c',
          name: 'Chris',
          isGenerated: false,
        ),
        homeLegs: 0,
        awayLegs: 2,
      ),
    ]);
    final absence = tournament('absence', DateTime.utc(2026, 2), 'a', 'b');
    final snapshot = calculator.calculate(
      players: const {'a': 'Anna', 'b': 'Ben', 'c': 'Chris'},
      tournaments: [prior, absence],
      rankingId: 'season',
      absenceDecayEnabled: true,
      absenceDecayPoints: 6,
      inactivityDecayEnabled: true,
      inactivityGraceTournaments: 0,
      inactivityDecayPoints: 4,
    );

    final chrisDecay = snapshot.history['c']!
        .where((item) => item.tournamentId == 'absence')
        .toList();
    expect(chrisDecay.map((item) => item.delta), [-6, -4]);
    expect(chrisDecay.map((item) => item.decayReason), [
      LocalEloDecayReason.missedTournament,
      LocalEloDecayReason.extendedInactivity,
    ]);
    expect(chrisDecay.every((item) => item.missedTournamentCount == 1), isTrue);

    final benDecay = snapshot.history['b']!
        .where(
          (item) => item.tournamentId == 'absence' && item.decayReason != null,
        )
        .toList();
    expect(benDecay.map((item) => item.delta), [1, 4]);
    expect(benDecay.map((item) => item.decayReason), [
      LocalEloDecayReason.missedTournament,
      LocalEloDecayReason.extendedInactivity,
    ]);
    expect(benDecay.every((item) => item.opponentName == 'Chris'), isTrue);
    final allDecay = snapshot.history.values
        .expand((items) => items)
        .where(
          (item) => item.tournamentId == 'absence' && item.decayReason != null,
        )
        .toList();
    expect(allDecay.fold<int>(0, (sum, item) => sum + item.delta), 0);
  });

  test('uses prior ranking history instead of resetting players to 1000', () {
    final prior = tournament('prior', DateTime.utc(2026, 1), 'a', 'b');
    final current = tournament('current', DateTime.utc(2026, 2), 'c', 'a');
    final currentMatch =
        (current.runStages.single as KnockoutTournamentRunStage).matches.single;
    final snapshot = calculator.calculate(
      players: const {'a': 'Anna', 'b': 'Ben', 'c': 'Chris'},
      tournaments: [prior, current],
      rankingId: 'season',
      newPlayerK: 25,
      normalPlayerK: 15,
      matchesBeforeNormal: 1,
    );

    final delta =
        snapshot.matchDeltas[calculator.matchKey(current, currentMatch)];
    expect(delta?.home, 13);
    expect(delta?.away, -8);
  });

  test('does not expose deltas for an unassigned ranking tournament', () {
    final unassigned = tournament(
      'guest-match',
      DateTime.utc(2026, 2),
      'a',
      'b',
      assigned: false,
    );
    final snapshot = calculator.calculate(
      players: const {'a': 'Anna', 'b': 'Ben'},
      tournaments: [unassigned],
      rankingId: 'season',
    );

    expect(snapshot.matchDeltas, isEmpty);
  });

  test(
    'excludes every match involving players below the tournament participation threshold',
    () {
      final first = tournament('first', DateTime.utc(2026, 1), 'a', 'b');
      final second = tournament('second', DateTime.utc(2026, 2), 'a', 'b');
      final third = tournament('third', DateTime.utc(2026, 3), 'a', 'c');
      final firstMatch = (first.runStages.single as KnockoutTournamentRunStage)
          .rounds
          .single
          .single;
      final secondMatch =
          (second.runStages.single as KnockoutTournamentRunStage)
              .rounds
              .single
              .single;
      final thirdMatch = (third.runStages.single as KnockoutTournamentRunStage)
          .rounds
          .single
          .single;

      final snapshot = calculator.calculate(
        players: const {'a': 'Anna', 'b': 'Ben', 'c': 'Chris'},
        tournaments: [first, second, third],
        rankingId: 'season',
        minimumParticipationTournaments: 2,
      );

      expect(snapshot.entries.map((player) => player.id).toSet(), {'a', 'b'});
      expect(snapshot.entries.every((player) => player.matches == 2), isTrue);
      expect(
        snapshot.matchDeltas[calculator.matchKey(first, firstMatch)],
        isNotNull,
      );
      expect(
        snapshot.matchDeltas[calculator.matchKey(second, secondMatch)],
        isNotNull,
      );
      expect(
        snapshot.matchDeltas[calculator.matchKey(third, thirdMatch)],
        isNull,
      );
      expect(snapshot.history.keys, {'a', 'b'});
    },
  );

  test('projects real values for a below-threshold hypothetical member', () {
    final players = {
      for (var index = 1; index <= 16; index++) 'p$index': 'Spieler $index',
    };
    GroupMatch match(String home, String away, int round) => GroupMatch(
      round: round,
      homePlayer: TournamentPlayer(
        profileId: home,
        name: players[home]!,
        isGenerated: false,
      ),
      awayPlayer: TournamentPlayer(
        profileId: away,
        name: players[away]!,
        isGenerated: false,
      ),
      homeLegs: 2,
      awayLegs: 0,
    );

    // Alle 16 spielen im ersten Turnier, 15 im zweiten. p16 bleibt damit
    // unter der Teilnahme-Schwelle von zwei Turnieren.
    final first = tournamentWithMatches('first', DateTime.utc(2026, 1), [
      for (var index = 1; index <= 16; index += 2)
        match('p$index', 'p${index + 1}', index),
    ]);
    final second = tournamentWithMatches('second', DateTime.utc(2026, 2), [
      for (var index = 1; index <= 13; index += 2)
        match('p$index', 'p${index + 1}', index),
      match('p15', 'p1', 16),
    ]);

    final snapshot = calculator.calculate(
      players: players,
      tournaments: [first, second],
      rankingId: 'season',
      minimumParticipationTournaments: 2,
    );

    expect(
      snapshot.entries.map((player) => player.id).toSet(),
      isNot(contains('p16')),
    );
    expect(
      snapshot.allMembers.map((player) => player.id).toSet(),
      players.keys.toSet(),
    );
    expect(snapshot.isHypothetical('p16'), isTrue);
    expect(snapshot.hypotheticalPlayerIds, contains('p16'));
    expect(snapshot.hypotheticalPlayerIds, isNot(contains('p1')));

    final p16Match = (first.runStages.single as KnockoutTournamentRunStage)
        .rounds
        .single
        .last;
    final p16Key = calculator.matchKey(first, p16Match);
    expect(snapshot.matchDeltas[p16Key], isNull);
    expect(snapshot.hypotheticalMatchDeltas[p16Key]?.away, lessThan(0));
    final projectedHistory = snapshot.hypotheticalHistory['p16'];
    expect(projectedHistory, hasLength(1));
    expect(projectedHistory!.single.delta, lessThan(0));
    expect(projectedHistory.single.ratingBefore, 1000);
    expect(
      projectedHistory.single.ratingAfter,
      isNot(projectedHistory.single.ratingBefore),
    );
    expect(snapshot.history['p16'], isNull);

    final hypothetical = snapshot.allMembers.firstWhere(
      (player) => player.id == 'p16',
    );
    expect(hypothetical.matches, 1);
    expect(hypothetical.rating, lessThan(1000));
    expect(hypothetical.rating, projectedHistory.single.ratingAfter);
  });

  test('applies ranking assignment and date range before replay', () {
    final old = tournament('old', DateTime.utc(2025, 12), 'a', 'b');
    final unassigned = tournament(
      'other',
      DateTime.utc(2026, 2),
      'a',
      'b',
      assigned: false,
    );
    final snapshot = calculator.calculate(
      players: const {'a': 'Anna', 'b': 'Ben'},
      tournaments: [old, unassigned],
      rankingId: 'season',
      validFromYear: 2026,
      validToYear: 2026,
    );

    expect(snapshot.entries, isEmpty);
  });
}
