import 'dart:convert';

import '../domain/tournament_models.dart';

class TournamentConflict {
  const TournamentConflict({
    required this.tournamentId,
    required this.localRevision,
    required this.remoteRevision,
    required this.localUpdatedAt,
    required this.remoteUpdatedAt,
    required this.changedSections,
  });

  final String tournamentId;
  final int localRevision;
  final int remoteRevision;
  final DateTime localUpdatedAt;
  final DateTime remoteUpdatedAt;
  final List<String> changedSections;

  bool get requiresManualMerge => changedSections.isNotEmpty;
}

class TournamentConflictService {
  const TournamentConflictService();

  static const watchedSections = <String, String>{
    'players': 'Teilnehmer',
    'stages': 'Phasen',
    'runStages': 'Laufzeitstände',
    'finishedAt': 'Turnierabschluss',
    'secondScreenLayouts': 'Zweitmonitor-Layouts',
    'withdrawals': 'Teilnehmerrückzüge',
    'qualificationDecisionLog': 'Gleichstandsentscheidungen',
  };

  TournamentConflict? detect({
    required CreatedTournament local,
    required CreatedTournament remote,
  }) {
    if (local.id != remote.id) return null;
    if (local.syncRevision == remote.syncRevision &&
        local.updatedAt == remote.updatedAt) {
      return null;
    }
    final localJson = local.toJson();
    final remoteJson = remote.toJson();
    final changedSections = <String>[
      for (final entry in watchedSections.entries)
        if (jsonEncode(localJson[entry.key]) !=
            jsonEncode(remoteJson[entry.key]))
          entry.value,
    ];
    if (changedSections.isEmpty && local.syncRevision == remote.syncRevision) {
      return null;
    }
    return TournamentConflict(
      tournamentId: local.id,
      localRevision: local.syncRevision,
      remoteRevision: remote.syncRevision,
      localUpdatedAt: local.updatedAt,
      remoteUpdatedAt: remote.updatedAt,
      changedSections: changedSections.isEmpty
          ? const ['Speicherrevision']
          : changedSections,
    );
  }
}
