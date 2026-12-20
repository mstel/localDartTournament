import '../tournament_models.dart';

/// Finds tied cohorts that straddle a qualification-status boundary.
class QualificationTieBoundaryEngine {
  const QualificationTieBoundaryEngine();

  List<List<int>> clusters({
    required QualificationPlan plan,
    required int groupNumber,
    required int groupSize,
    required List<PlayerStanding> standings,
    required bool Function(PlayerStanding, PlayerStanding) isTie,
  }) {
    if (standings.length != groupSize) {
      return const [];
    }

    int statusValue(QualificationPlaceStatus status) => switch (status) {
      QualificationPlaceStatus.fixed ||
      QualificationPlaceStatus.comparison => 0,
      QualificationPlaceStatus.playoff => 1,
      QualificationPlaceStatus.eliminated => 2,
    };
    final clusters = <List<int>>[];
    final included = <int>{};
    for (
      var place = 1;
      place < groupSize && place < standings.length;
      place++
    ) {
      final leftStatus = plan.statusFor(groupNumber, place);
      final rightStatus = plan.statusFor(groupNumber, place + 1);
      if (statusValue(leftStatus) == statusValue(rightStatus)) continue;

      final boundaryIndex = place - 1;
      if (!isTie(standings[boundaryIndex], standings[boundaryIndex + 1])) {
        continue;
      }
      var first = boundaryIndex;
      while (first > 0 && isTie(standings[first - 1], standings[first])) {
        first--;
      }
      var last = boundaryIndex + 1;
      while (last + 1 < standings.length &&
          isTie(standings[last], standings[last + 1])) {
        last++;
      }
      final cluster = [for (var index = first; index <= last; index++) index];
      if (cluster.any(included.contains)) continue;
      included.addAll(cluster);
      clusters.add(cluster);
    }
    return clusters;
  }
}
