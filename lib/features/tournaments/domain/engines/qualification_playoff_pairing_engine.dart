import '../tournament_models.dart';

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
    required int qualifiedParticipantCount,
    required int playoffParticipantCount,
    int? playoffWinnerCount,
    required TournamentGameFormat gameFormat,
  }) {
    final winnerCount = (playoffWinnerCount ?? playoffParticipantCount ~/ 2)
        .clamp(0, playoffParticipantCount ~/ 2)
        .toInt();
    return TournamentStage(
      name: 'Playoffs',
      type: 'qualification_playoff',
      finalEndsTournament: false,
      knockoutLives: 1,
      knockoutParticipantCount: playoffParticipantCount,
      knockoutAdvancingCount: winnerCount,
      knockoutBracketSize: _nextPowerOfTwo(playoffParticipantCount),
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

    final ordered = List<QualificationPlayoffCandidate<T>>.of(candidates)
      ..sort((a, b) {
        final byPlace = a.place.compareTo(b.place);
        return byPlace != 0 ? byPlace : a.groupNumber.compareTo(b.groupNumber);
      });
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

  int _nextPowerOfTwo(int value) {
    var result = 1;
    while (result < value) {
      result *= 2;
    }
    return result;
  }
}
