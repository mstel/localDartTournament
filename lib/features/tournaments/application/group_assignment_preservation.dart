import '../domain/tournament_models.dart';

/// Behält eine bereits vorgenommene manuelle Gruppenzuordnung beim Bearbeiten
/// anderer Turniereinstellungen bei.
///
/// Eine noch ausstehende manuelle Zuordnung wird bewusst nicht aus den
/// vorläufig alphabetisch sortierten Laufgruppen nachgezogen: Solange der
/// Modus „manuell zuweisen“ nicht verlassen wird, bleibt der
/// Zweitmonitor-Hinweis bestehen. Wird die Zuweisungsmethode geändert, gilt
/// ebenfalls die neue Einstellung statt der alten Zuordnung.
List<TournamentStage> preserveExistingGroupAssignment({
  required CreatedTournament? existing,
  required List<TournamentStage> stages,
  required List<TournamentPlayer> players,
}) {
  if (existing == null ||
      stages.isEmpty ||
      !stages.first.isGroupStage ||
      existing.stages.isEmpty ||
      !existing.stages.first.isGroupStage ||
      existing.runStages.isEmpty ||
      existing.runStages.first is! GroupTournamentRunStage) {
    return stages;
  }

  final previousStage = existing.stages.first;
  final nextStage = stages.first;
  if (previousStage.groupAssignmentMode != nextStage.groupAssignmentMode ||
      previousStage.hasPendingManualGroupAssignment) {
    return stages;
  }

  final oldStage = existing.runStages.first as GroupTournamentRunStage;
  final ordered = oldStage.groups.expand((group) => group.players).toList();
  final currentByParticipantId = {
    for (final player in players)
      if (player.participantId.isNotEmpty) player.participantId: player,
  };
  final currentByProfileId = {
    for (final player in players)
      if (player.profileId != null) player.profileId!: player,
  };
  final currentByName = <String, List<TournamentPlayer>>{};
  final previousByName = <String, int>{};
  for (final player in players) {
    currentByName.putIfAbsent(player.name, () => []).add(player);
  }
  for (final player in ordered) {
    previousByName.update(player.name, (count) => count + 1, ifAbsent: () => 1);
  }
  final preserved = <TournamentPlayer>[];
  final seen = <String>{};
  for (final player in ordered) {
    final current =
        currentByParticipantId[player.participantId] ??
        (player.profileId == null
            ? null
            : currentByProfileId[player.profileId]);
    final uniqueNameMatches = currentByName[player.name];
    final match =
        current ??
        (previousByName[player.name] == 1 && uniqueNameMatches?.length == 1
            ? uniqueNameMatches!.single
            : null);
    if (match != null && seen.add(match.tournamentIdentity)) {
      preserved.add(match);
    }
  }
  final slotsNeeded = nextStage.groupSizes.fold<int>(
    0,
    (sum, size) => sum + size,
  );
  for (final player in players) {
    if (preserved.length >= slotsNeeded) break;
    if (seen.add(player.tournamentIdentity)) preserved.add(player);
  }
  if (preserved.length != slotsNeeded) return stages;
  final slotOrder = preserved
      .map((player) => players.indexOf(player) + 1)
      .toList();
  if (slotOrder.any((slot) => slot < 1) ||
      slotOrder.toSet().length != slotOrder.length) {
    return stages;
  }
  final firstStage = nextStage.copyWith(
    groupDrawOnStart: false,
    groupSlotOrder: List<int?>.unmodifiable(slotOrder),
  );
  return [firstStage, ...stages.skip(1)];
}
