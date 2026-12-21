import 'package:dart_tournament_manager/features/tournaments/application/tournament_conflict_service.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('same revision and content has no conflict', () {
    final tournament = CreatedTournament(
      name: 'Test',
      players: const [],
      stages: const [],
      runStages: const [],
      syncRevision: 4,
    );

    expect(
      const TournamentConflictService().detect(
        local: tournament,
        remote: CreatedTournament.fromJson(tournament.toJson()),
      ),
      isNull,
    );
  });

  test('different run stages produce a manual merge conflict', () {
    final local = CreatedTournament(
      name: 'Test',
      players: const [],
      stages: const [],
      runStages: const [],
      syncRevision: 4,
    );
    final remoteJson = local.toJson();
    remoteJson['stages'] = [
      const TournamentStage(name: 'Gruppe', type: 'groups').toJson(),
    ];
    remoteJson['syncRevision'] = 5;
    final remote = CreatedTournament.fromJson(remoteJson);

    final conflict = const TournamentConflictService().detect(
      local: local,
      remote: remote,
    );

    expect(conflict, isNotNull);
    expect(conflict!.requiresManualMerge, isTrue);
    expect(conflict.changedSections, contains('Phasen'));
  });

  test('completed and active revisions are distinct conflict candidates', () {
    final player = TournamentPlayer.generated(1);
    final active = CreatedTournament(
      name: 'Active',
      players: [player],
      stages: const [],
      runStages: const [],
      syncRevision: 8,
    );
    final completedJson = active.toJson();
    completedJson['syncRevision'] = 9;
    completedJson['finishedAt'] = DateTime.utc(2026, 12, 20).toIso8601String();
    final completed = CreatedTournament.fromJson(completedJson);

    final conflict = const TournamentConflictService().detect(
      local: active,
      remote: completed,
    );

    expect(conflict!.changedSections, contains('Turnierabschluss'));
  });
}
