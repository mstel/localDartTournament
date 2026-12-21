import '../../domain/tournament_models.dart';

const String autoAdvanceLabel = 'Automatisch gesetzt';

int log2PowerOfTwo(int value) {
  var size = value;
  var exponent = 0;
  while (size > 1) {
    size ~/= 2;
    exponent++;
  }
  return exponent;
}

List<GroupMatch> matchesWithLabel(
  List<List<GroupMatch>> rounds,
  String label,
) {
  return [
    for (final round in rounds)
      for (final match in round)
        if (match.label == label) match,
  ];
}
