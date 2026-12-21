import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../../domain/tournament_models.dart';
import '../../domain/engines/group_tie_breaker_engine.dart';
import '../../domain/engines/tournament_engine.dart';

/// Swiss scoring and pairing. Tie-break order is supplied by the tournament;
/// future rounds cannot be scheduled before the previous-round barrier.
class SwissEngine {
  static const supportedFirstRoundModes = {
    'participant_order',
    'random',
    'ratings',
  };

  // One round per unique opponent (plus one bye round for odd fields), capped
  // by the phase slot limit.
  static int maximumRounds(int players) {
    if (players < 2) return 0;
    final roundsWithoutRematches = players.isOdd ? players : players - 1;
    final slotsPerRound = (players + 1) ~/ 2;
    final capacityRounds =
        TournamentEngine.maximumMatchesPerPhase ~/ slotsPerRound;
    return min(roundsWithoutRematches, capacityRounds);
  }

  static int buchholz(
    TournamentGroup group,
    TournamentPlayer player,
    List<PlayerStanding> table,
  ) => const GroupTieBreakerEngine().buchholz(group, player, table);

  static int medianBuchholz(
    TournamentGroup group,
    TournamentPlayer player,
    List<PlayerStanding> table,
  ) => const GroupTieBreakerEngine().medianBuchholz(group, player, table);

  static List<GroupMatch> build(
    List<TournamentPlayer> players,
    int rounds, {
    String firstRoundMode = 'participant_order',
    int pairingSeed = 0,
    int pairingAlgorithmVersion = 2,
    Map<String, int> ratings = const {},
  }) {
    if (!supportedFirstRoundModes.contains(firstRoundMode)) {
      throw ArgumentError.value(
        firstRoundMode,
        'firstRoundMode',
        'Nicht unterstützte Swiss-Erstrundenmethode. Erlaubt sind: '
            '${supportedFirstRoundModes.join(', ')}.',
      );
    }
    if (pairingAlgorithmVersion != 1 && pairingAlgorithmVersion != 2) {
      throw ArgumentError.value(
        pairingAlgorithmVersion,
        'pairingAlgorithmVersion',
        'Nicht unterstützte Swiss-Erstrunden-Algorithmusversion.',
      );
    }
    final identities = players
        .map((player) => player.tournamentIdentity)
        .toSet();
    if (identities.length != players.length ||
        identities.any((identity) => identity.isEmpty)) {
      throw ArgumentError(
        'Swiss benötigt eindeutige, nicht leere Teilnehmer-IDs.',
      );
    }
    if (players.length < 3 || rounds < 1) {
      throw ArgumentError(
        'Swiss benötigt mindestens 3 Teilnehmer und höchstens ${maximumRounds(players.length)} Runden.',
      );
    }
    TournamentEngine.ensurePhaseCapacity(((players.length + 1) ~/ 2) * rounds);
    if (rounds > maximumRounds(players.length)) {
      throw ArgumentError(
        'Swiss benötigt mindestens 3 Teilnehmer und höchstens ${maximumRounds(players.length)} Runden.',
      );
    }
    final firstRoundPlayers = List<TournamentPlayer>.of(players);
    switch (firstRoundMode) {
      case 'random':
        if (pairingAlgorithmVersion >= 2) {
          firstRoundPlayers.sort(
            (a, b) => a.tournamentIdentity.compareTo(b.tournamentIdentity),
          );
        }
        firstRoundPlayers.shuffle(Random(pairingSeed));
      case 'ratings':
        int rating(TournamentPlayer player) =>
            ratings[player.profileId] ??
            ratings[player.participantId] ??
            ratings[player.name] ??
            ratings[player.name.trim().toLowerCase()] ??
            0;
        firstRoundPlayers.sort((a, b) {
          final byRating = rating(b).compareTo(rating(a));
          if (byRating != 0) return byRating;
          if (pairingAlgorithmVersion == 1) {
            return players.indexOf(a).compareTo(players.indexOf(b));
          }
          return _seededIdentityKey(
            a,
            pairingSeed,
          ).compareTo(_seededIdentityKey(b, pairingSeed));
        });
    }
    final group = TournamentGroup(
      name: 'Swiss',
      playType: 'swiss',
      players: firstRoundPlayers,
      matches: [
        for (var r = 1; r <= rounds; r++)
          for (var i = 0; i < (players.length + 1) ~/ 2; i++)
            GroupMatch(round: r, label: 'Swiss · Runde $r'),
      ],
    );
    advance(group);
    return group.matches;
  }

  static String _seededIdentityKey(TournamentPlayer player, int seed) => sha256
      .convert(
        utf8.encode('swiss-first-round-v2|$seed|${player.tournamentIdentity}'),
      )
      .toString();

  static List<PlayerStanding> standings(
    TournamentGroup group, {
    int? beforeRound,
    List<String> tieBreakers = defaultSwissTieBreakers,
    Map<String, int> eloRatings = const {},
  }) {
    final rows = {for (final p in group.players) p: PlayerStanding(p)};
    for (final row in rows.values) {
      row.eloRating =
          eloRatings[row.player.profileId] ??
          eloRatings[row.player.name] ??
          eloRatings[row.player.name.trim().toLowerCase()];
    }
    final games = group.matches.where(
      (m) => !m.isDecider && (beforeRound == null || m.round < beforeRound),
    );
    for (final m in games) {
      if (m.isAnnulled || m.withdrawalIgnored) continue;
      if (!m.hasPlayers) {
        if (m.allowsBye && m.winner != null) {
          final row = rows[m.winner];
          if (row != null) {
            row.points += 3;
            row.byes++;
          }
        }
        continue;
      }
      if (!m.hasResult) continue;
      for (final home in [true, false]) {
        final p = home ? m.homePlayer! : m.awayPlayer!;
        final row = rows[p]!;
        row.played++;
        row.legsFor += (home ? m.homeLegs : m.awayLegs) ?? 0;
        row.legsAgainst += (home ? m.awayLegs : m.homeLegs) ?? 0;
        if (m.winner == null) {
          row.draws++;
          row.points++;
        } else if (m.winner == p) {
          row.wins++;
          row.points += 3;
        } else {
          row.losses++;
        }
      }
    }
    final rankedRows = rows.values.toList();
    const tieBreakerEngine = GroupTieBreakerEngine();
    final sorted = rows.values.toList()
      ..sort((a, b) {
        final comparison = tieBreakerEngine.compare(
          a,
          b,
          tieBreakers,
          matches: group.matches,
          group: group,
          standings: rankedRows,
          beforeRound: beforeRound,
        );
        if (comparison != 0) return comparison;
        return group.players
            .indexOf(a.player)
            .compareTo(group.players.indexOf(b.player));
      });
    return sorted;
  }

  static void advance(
    TournamentGroup group, {
    List<String> tieBreakers = defaultSwissTieBreakers,
    Map<String, int> eloRatings = const {},
    int pairingSearchBudget = 100000,
  }) {
    final rounds =
        group.matches
            .where((match) => !match.isDecider)
            .map((m) => m.round)
            .toSet()
            .toList()
          ..sort();
    for (final r in rounds) {
      final slots = group.matches
          .where((m) => !m.isDecider && m.round == r)
          .toList();
      if (slots.every((m) => m.homePlayer != null)) {
        if (slots.any((m) => !m.isResolved)) return;
        continue;
      }
      final previous = group.matches
          .where((m) => !m.isDecider && m.round < r)
          .toList();
      if (previous.any((m) => !m.isResolved)) return;
      final table = standings(
        group,
        beforeRound: r,
        tieBreakers: tieBreakers,
        eloRatings: eloRatings,
      );
      final ranked = table.map((s) => s.player).toList();
      final points = {for (final s in table) s.player: s.points};
      bool met(TournamentPlayer a, TournamentPlayer b) => previous.any(
        (m) =>
            (m.homePlayer == a && m.awayPlayer == b) ||
            (m.homePlayer == b && m.awayPlayer == a),
      );
      final byes = previous
          .where((m) => !m.isDecider && m.allowsBye && !m.hasPlayers)
          .map((m) => m.winner)
          .toSet();
      var attempts = 0;
      var searchBudgetReached = false;
      List<(TournamentPlayer, TournamentPlayer)>? pair(
        List<TournamentPlayer> remaining,
      ) {
        if (remaining.isEmpty) return [];
        if (++attempts > pairingSearchBudget) {
          searchBudgetReached = true;
          return null;
        }
        final a = remaining.first;
        final opponents = remaining.skip(1).where((b) => !met(a, b)).toList()
          ..sort((b, c) {
            final cmp = (points[a]! - points[b]!).abs().compareTo(
              (points[a]! - points[c]!).abs(),
            );
            return cmp != 0
                ? cmp
                : ranked.indexOf(b).compareTo(ranked.indexOf(c));
          });
        for (final b in opponents) {
          final rest = pair(remaining.where((p) => p != a && p != b).toList());
          if (rest != null) return [(a, b), ...rest];
        }
        return null;
      }

      List<(TournamentPlayer, TournamentPlayer)>? pairs;
      TournamentPlayer? bye;
      final byeCandidates = <TournamentPlayer?>[
        if (ranked.length.isEven)
          null
        else
          ...ranked.reversed.where((p) => !byes.contains(p)),
      ];
      for (final candidate in byeCandidates) {
        attempts = 0;
        pairs = pair(ranked.where((p) => p != candidate).toList());
        if (pairs != null) {
          bye = candidate;
          break;
        }
      }
      if (pairs == null) {
        if (searchBudgetReached) {
          throw StateError(
            'Swiss: Suchlimit von $pairingSearchBudget Versuchen erreicht; '
            'es ist nicht geklärt, ob eine wiederholungsfreie Paarung existiert.',
          );
        }
        for (final candidate in byeCandidates) {
          final remaining = ranked.where((p) => p != candidate).toList();
          var visited = 0;
          var bestRematches = 1 << 30;
          List<(TournamentPlayer, TournamentPlayer)>? bestPairs;
          void search(
            List<TournamentPlayer> players,
            List<(TournamentPlayer, TournamentPlayer)> current,
            int rematches,
          ) {
            if (rematches >= bestRematches) return;
            if (players.isEmpty) {
              bestRematches = rematches;
              bestPairs = List.of(current);
              return;
            }
            if (++visited > pairingSearchBudget) return;
            final first = players.first;
            final opponents = players.skip(1).toList()
              ..sort((a, b) {
                final repeatOrder = (met(first, a) ? 1 : 0).compareTo(
                  met(first, b) ? 1 : 0,
                );
                if (repeatOrder != 0) return repeatOrder;
                final scoreDistance = (points[first]! - points[a]!)
                    .abs()
                    .compareTo((points[first]! - points[b]!).abs());
                return scoreDistance != 0
                    ? scoreDistance
                    : ranked.indexOf(a).compareTo(ranked.indexOf(b));
              });
            for (final opponent in opponents) {
              final repeatsPairing = met(first, opponent) ? 1 : 0;
              current.add((first, opponent));
              search(
                players
                    .where((player) => player != first && player != opponent)
                    .toList(),
                current,
                rematches + repeatsPairing,
              );
              current.removeLast();
              if (bestRematches == 1) return;
            }
          }

          search(remaining, [], 0);
          if (bestPairs != null) {
            pairs = bestPairs;
            bye = candidate;
            break;
          }
        }
        if (pairs == null) {
          throw StateError(
            'Swiss: Keine Paarung innerhalb des Suchlimits von '
            '$pairingSearchBudget Versuchen möglich.',
          );
        }
      }
      for (var i = 0; i < pairs.length; i++) {
        slots[i].homePlayer = pairs[i].$1;
        slots[i].awayPlayer = pairs[i].$2;
      }
      if (bye != null) {
        final index = group.matches.indexOf(slots.last);
        group.matches[index] = GroupMatch(
          round: r,
          label: 'Swiss · Runde $r · Freilos',
          homePlayer: bye,
          allowsBye: true,
        );
      }
      return;
    }
  }

  /// An edited earlier result invalidates every dependent later pairing.
  static void invalidateAfter(TournamentGroup group, int round) {
    for (var i = 0; i < group.matches.length; i++) {
      final old = group.matches[i];
      if (old.round > round) {
        group.matches[i] = GroupMatch(
          round: old.round,
          label: 'Swiss · Runde ${old.round}',
        );
      }
    }
  }
}
