import '../tournament_models.dart';

class TournamentMatchTraversal {
  const TournamentMatchTraversal._();

  static List<GroupMatch> forStage(TournamentRunStage stage) {
    final matches = <GroupMatch>[];
    final seen = <GroupMatch>{};
    void add(Iterable<GroupMatch> source) {
      for (final match in source) {
        if (seen.add(match)) matches.add(match);
      }
    }

    if (stage is GroupTournamentRunStage) {
      for (final group in stage.groups) {
        add(group.matches);
        add(group.knockoutRounds.expand((round) => round));
        add(group.placementMatches);
      }
    } else if (stage is KnockoutTournamentRunStage) {
      add(stage.matches);
    }
    return matches;
  }
}
