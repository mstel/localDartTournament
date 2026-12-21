import 'board_scheduling_engine.dart';

class BoardScheduleValidationIssue {
  const BoardScheduleValidationIssue(this.message);
  final String message;
}

/// Shared invariants for every board-plan mutation and schedule calculation.
class BoardScheduleValidator {
  const BoardScheduleValidator();

  List<BoardScheduleValidationIssue> validate({
    required List<BoardAssignment> planned,
    required List<PlayEntry> running,
    required int boardCount,
  }) {
    final issues = <BoardScheduleValidationIssue>[];
    final runningBoards = <int>{};
    final runningPlayers = <String>{};
    for (final entry in running) {
      if (entry.match.boardNumber != null) {
        if (entry.match.boardNumber! < 1 ||
            entry.match.boardNumber! > boardCount) {
          issues.add(
            const BoardScheduleValidationIssue(
              'Ein laufendes Match hat eine ungültige Boardnummer.',
            ),
          );
        } else {
          if (!runningBoards.add(entry.match.boardNumber!)) {
            issues.add(
              const BoardScheduleValidationIssue(
                'Mehrere laufende Matches verwenden dasselbe Board.',
              ),
            );
          }
        }
      }
      for (final player in entry.players) {
        if (!runningPlayers.add(player)) {
          issues.add(
            const BoardScheduleValidationIssue(
              'Ein Spieler ist gleichzeitig in mehreren laufenden Matches.',
            ),
          );
        }
      }
    }

    for (var block = 0; ; block++) {
      final inBlock = planned
          .where((assignment) => assignment.block == block)
          .toList();
      if (inBlock.isEmpty) break;
      final boards = <int>{};
      final players = <String>{};
      for (final assignment in inBlock) {
        if (assignment.board < 1 || assignment.board > boardCount) {
          issues.add(
            const BoardScheduleValidationIssue(
              'Ein geplanter Block enthält eine ungültige Boardnummer.',
            ),
          );
          continue;
        }
        if (!boards.add(assignment.board)) {
          issues.add(
            const BoardScheduleValidationIssue(
              'Ein Board ist in einem Planungsblock doppelt belegt.',
            ),
          );
        }
        for (final player in assignment.entry.players) {
          if (runningPlayers.contains(player)) {
            issues.add(
              const BoardScheduleValidationIssue(
                'Ein geplanter Spieler ist bereits in einem laufenden Match.',
              ),
            );
          }
          if (!players.add(player)) {
            issues.add(
              const BoardScheduleValidationIssue(
                'Ein Spieler ist in einem Planungsblock mehrfach eingeplant.',
              ),
            );
          }
        }
      }
    }
    return issues;
  }
}
