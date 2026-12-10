import '../tournament_models.dart';
import 'qualification_playoff_bracket_engine.dart';

class QualificationPlayoffCandidate<T> {
  const QualificationPlayoffCandidate({
    required this.groupNumber,
    required this.place,
    required this.value,
  });

  final int groupNumber;
  final int place;
  final T value;
}

class QualificationPlayoffPairingEngine {
  const QualificationPlayoffPairingEngine();

  TournamentStage buildStageConfig({
    String name = 'Playoffs',
    required int qualifiedParticipantCount,
    required int playoffParticipantCount,
    int? playoffWinnerCount,
    required TournamentGameFormat gameFormat,
  }) {
    final winnerCount = (playoffWinnerCount ?? playoffParticipantCount ~/ 2)
        .clamp(0, playoffParticipantCount ~/ 2)
        .toInt();
    final byeCount = const QualificationPlayoffBracketEngine().totalByeSlots(
      participantCount: playoffParticipantCount,
      advancingCount: winnerCount,
    );
    return TournamentStage(
      name: name,
      type: 'qualification_playoff',
      finalEndsTournament: false,
      knockoutLives: 1,
      knockoutParticipantCount: playoffParticipantCount,
      knockoutAdvancingCount: winnerCount,
      knockoutBracketSize: playoffParticipantCount,
      knockoutByeCount: byeCount,
      knockoutSlotOrder: List<int?>.generate(
        playoffParticipantCount,
        (index) => index + 1,
      ),
      knockoutSeedingMode: 'cross',
      qualifiedParticipantCount: qualifiedParticipantCount,
      qualificationSummary:
          '$qualifiedParticipantCount sicher weiter, '
          '$winnerCount Sieger aus '
          '$playoffParticipantCount Playoff-Plätzen',
      gameFormat: gameFormat,
    );
  }

  List<QualificationPlayoffCandidate<T>> pairFromExtremes<T>(
    List<QualificationPlayoffCandidate<T>> candidates,
  ) {
    if (candidates.length.isOdd) {
      throw ArgumentError.value(
        candidates.length,
        'candidates.length',
        'Playoff-Plätze müssen paarweise besetzt sein.',
      );
    }

    final ordered = orderCandidates(candidates);
    final paired = <QualificationPlayoffCandidate<T>>[];
    var low = 0;
    var high = ordered.length - 1;
    while (low < high) {
      paired
        ..add(ordered[low])
        ..add(ordered[high]);
      low++;
      high--;
    }
    return paired;
  }

  List<QualificationPlayoffCandidate<T>> orderCandidates<T>(
    List<QualificationPlayoffCandidate<T>> candidates,
  ) => List<QualificationPlayoffCandidate<T>>.of(candidates)
    ..sort((a, b) {
      final byPlace = a.place.compareTo(b.place);
      return byPlace != 0 ? byPlace : a.groupNumber.compareTo(b.groupNumber);
    });
}
