import '../domain/tournament_models.dart';
import 'group_end_review_service.dart';

/// Invalidates persisted state derived from a corrected phase result.
/// Immutable phase configuration stays available for rebuilding the run tree.
class TournamentDependencyInvalidator {
  const TournamentDependencyInvalidator();

  bool invalidateAfterCorrection(
    CreatedTournament tournament,
    int sourceIndex,
  ) {
    if (sourceIndex < 0 || sourceIndex >= tournament.runStages.length) {
      throw RangeError.index(sourceIndex, tournament.runStages);
    }
    final firstDependent = sourceIndex + 1;
    final hadDependents = firstDependent < tournament.runStages.length;
    if (hadDependents) {
      tournament.runStages.removeRange(
        firstDependent,
        tournament.runStages.length,
      );
    }
    tournament.completedStageIndexes.removeWhere(
      (index) => index >= sourceIndex,
    );
    tournament.qualificationDecisionLog.removeWhere(
      (record) => record.stageIndex >= sourceIndex,
    );
    GroupEndReviewService.clearAcknowledgementsFrom(tournament, sourceIndex);
    tournament.secondScreenGroupEndReview = null;
    tournament.secondScreenGroupAssignment = null;
    tournament.secondScreenGroupDraw = null;
    tournament.directorGlobalWaitlist.clear();
    tournament.directorGroupBoardAssignments.removeWhere((key, _) {
      final separator = key.indexOf(':');
      final stageIndex = int.tryParse(
        separator < 0 ? key : key.substring(0, separator),
      );
      return stageIndex == null || stageIndex >= sourceIndex;
    });
    tournament.finishedAt = null;
    tournament.reopenedForCorrections = true;
    return hadDependents;
  }
}

/// In-memory rollback point for a result transaction that spans a match and
/// derived tournament runtime state.
class TournamentRuntimeCheckpoint {
  TournamentRuntimeCheckpoint.capture(CreatedTournament tournament)
    : _snapshot = CreatedTournament.fromJson(tournament.toJson());

  final CreatedTournament _snapshot;

  void restoreInto(CreatedTournament tournament) {
    tournament.runStages
      ..clear()
      ..addAll(_snapshot.runStages);
    tournament.completedStageIndexes
      ..clear()
      ..addAll(_snapshot.completedStageIndexes);
    tournament.qualificationDecisionLog
      ..clear()
      ..addAll(_snapshot.qualificationDecisionLog);
    tournament.activityLog
      ..clear()
      ..addAll(_snapshot.activityLog);
    tournament.acknowledgedGroupEndReviews
      ..clear()
      ..addAll(_snapshot.acknowledgedGroupEndReviews);
    tournament.directorGroupBoardAssignments
      ..clear()
      ..addAll(_snapshot.directorGroupBoardAssignments);
    tournament
      ..directorGlobalWaitlist = _snapshot.directorGlobalWaitlist.copy()
      ..secondScreenGroupEndReview = _snapshot.secondScreenGroupEndReview
      ..secondScreenGroupAssignment = _snapshot.secondScreenGroupAssignment
      ..secondScreenGroupDraw = _snapshot.secondScreenGroupDraw
      ..finishedAt = _snapshot.finishedAt
      ..updatedAt = _snapshot.updatedAt
      ..fixedScheduleManuallyAdjusted = _snapshot.fixedScheduleManuallyAdjusted
      ..reopenedForCorrections = _snapshot.reopenedForCorrections;
  }
}
