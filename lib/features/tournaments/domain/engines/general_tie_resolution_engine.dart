import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../qualification_decision_record.dart';
import '../tournament_models.dart';

class GeneralTieResolutionEngine {
  const GeneralTieResolutionEngine();

  String crossGroupFingerprint(GroupTournamentRunStage stage) =>
      sha256.convert(utf8.encode(jsonEncode(stage.toJson()))).toString();

  List<String> crossGroupOrder({
    required List<QualificationDecisionRecord> decisionLog,
    required int stageIndex,
    required GroupTournamentRunStage stage,
  }) {
    final fingerprint = crossGroupFingerprint(stage);
    for (var index = decisionLog.length - 1; index >= 0; index--) {
      final record = decisionLog[index];
      if (record.stageIndex == stageIndex &&
          record.action == 'general_cross_group_tie' &&
          record.sourceFingerprint == fingerprint) {
        return record.resolvedOrder;
      }
    }
    return const [];
  }

  void storeCrossGroupOrder({
    required List<QualificationDecisionRecord> decisionLog,
    required int stageIndex,
    required GroupTournamentRunStage stage,
    required List<TournamentPlayer> participants,
    required List<String> orderedIds,
    required String mode,
    int? seed,
  }) {
    final participantIds = participants
        .map((player) => player.tournamentIdentity)
        .toSet();
    final existingOrder = crossGroupOrder(
      decisionLog: decisionLog,
      stageIndex: stageIndex,
      stage: stage,
    );
    final resolvedOrder = [
      ...existingOrder.where((id) => !participantIds.contains(id)),
      ...orderedIds,
    ];
    final createdAt = DateTime.now().toUtc();
    decisionLog.removeWhere(
      (record) =>
          record.stageIndex == stageIndex &&
          record.action == 'general_cross_group_tie',
    );
    decisionLog.add(
      QualificationDecisionRecord(
        id: 'cross-group-tie-${createdAt.microsecondsSinceEpoch}',
        createdAt: createdAt,
        stageIndex: stageIndex,
        stageName: stage.name,
        action: 'general_cross_group_tie',
        reason: mode == 'random'
            ? 'Gespeicherte Auslosung eines gruppenübergreifenden Gleichstands'
            : 'Manuelle Reihenfolge eines gruppenübergreifenden Gleichstands',
        tieBreakers: stage.tieBreakers,
        participants: [
          for (final player in participants)
            QualificationDecisionParticipant(
              playerId: player.tournamentIdentity,
              playerName: player.name,
              groupName: '',
              place: 0,
              activeValues: const {},
            ),
        ],
        sourceFingerprint: crossGroupFingerprint(stage),
        seed: seed,
        resolvedOrder: resolvedOrder,
      ),
    );
  }

  List<T> randomOrder<T>({
    required List<T> candidates,
    required int seed,
    required String Function(T item) identity,
  }) {
    final ordered = List<T>.of(candidates)
      ..sort((a, b) => identity(a).compareTo(identity(b)));
    var state = seed & 0xffffffff;
    for (var index = ordered.length - 1; index > 0; index--) {
      state = (state * 1664525 + 1013904223) & 0xffffffff;
      final swapIndex = state % (index + 1);
      final item = ordered[index];
      ordered[index] = ordered[swapIndex];
      ordered[swapIndex] = item;
    }
    return ordered;
  }

  List<T> manualOrder<T>({
    required List<T> candidates,
    required List<String> participantIds,
    required String Function(T item) identity,
  }) {
    final candidateIds = <String, T>{
      for (final candidate in candidates) identity(candidate): candidate,
    };
    final result = <T>[
      for (final id in participantIds)
        if (candidateIds.containsKey(id)) candidateIds.remove(id)!,
      ...candidateIds.values,
    ];
    return result;
  }

  T? directDeciderWinner<T>({required T? winner}) => winner;

  int stableTieKey(String value) => _stableHash(value);

  int _stableHash(String value) {
    var hash = 0x811c9dc5;
    for (final codeUnit in value.codeUnits) {
      hash = ((hash ^ codeUnit) * 0x01000193) & 0xffffffff;
    }
    return hash;
  }
}
