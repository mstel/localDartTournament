import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'qualification_decision_record.dart';
import 'tournament_models.dart';

/// Checks whether the tie snapshot behind a manual or random decision still
/// matches the current participants and their qualification values.
class QualificationDecisionValidity {
  const QualificationDecisionValidity._();

  static bool matchesCurrentParticipants(
    List<QualificationDecisionParticipant> recorded,
    List<QualificationDecisionParticipant> current,
  ) {
    if (recorded.length != current.length) return false;
    final recordedById = {
      for (final participant in recorded) participant.playerId: participant,
    };
    final currentById = {
      for (final participant in current) participant.playerId: participant,
    };
    if (recordedById.length != currentById.length ||
        !recordedById.keys.every(currentById.containsKey)) {
      return false;
    }
    for (final entry in recordedById.entries) {
      final before = entry.value;
      final after = currentById[entry.key]!;
      if (before.playerName != after.playerName ||
          before.groupName != after.groupName ||
          before.place != after.place ||
          before.activeValues.length != after.activeValues.length ||
          before.activeValues.entries.any(
            (value) => after.activeValues[value.key] != value.value,
          )) {
        return false;
      }
    }
    return true;
  }

  static String fingerprint({
    required QualificationPlan plan,
    required List<String> tieBreakers,
    required List<TournamentGroup> groups,
  }) {
    // Encode primitive slices independently. The flat canonical envelope
    // avoids traversing cyclic UI/runtime objects if a legacy match contains
    // unexpected collection implementations.
    final snapshot = <String>[
      'qualification-decision-fingerprint-v2',
      jsonEncode(plan.toJson()),
      jsonEncode(tieBreakers),
      for (final group in groups) ...[
        jsonEncode(group.name),
        jsonEncode(group.playType),
        jsonEncode(group.tieResolutionSeed),
        jsonEncode(
          group.players.map((player) => player.tournamentIdentity).toList(),
        ),
        jsonEncode([
          for (final match in group.matches)
            if (!match.isDecider)
              [
                match.round,
                match.homePlayer?.tournamentIdentity,
                match.awayPlayer?.tournamentIdentity,
                match.homeLegs,
                match.awayLegs,
                match.homeSets,
                match.awaySets,
                match.matchOutcome.name,
                match.outcomeWinnerParticipantId,
                match.isAnnulled,
                match.withdrawalIgnored,
              ],
        ]),
      ],
    ];
    return sha256.convert(utf8.encode(jsonEncode(snapshot))).toString();
  }
}
