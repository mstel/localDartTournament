enum PlanningParameter {
  swissRoundWaitMinutes(
    'Swiss-Zeitplanung',
    'Reserve je Rundenwechsel (Warten / Auslosung)',
    5,
    0,
    120,
  ),
  maximumGroups('Turnieraufbau', 'Maximale Gruppenzahl', 4, 1, 64),
  qualifiersPerGroup('Turnieraufbau', 'Weiterkommen je Gruppe', 2, 1, 64),
  maximumSuggestions('Turnieraufbau', 'Anzahl Vorschläge', 3, 1, 64),
  minutes301DoubleOut(
    'Minuten pro Leg',
    '301 · Double Out',
    3,
    1,
    120,
    allowsFractionalMinutes: true,
  ),
  minutes501DoubleOut(
    'Minuten pro Leg',
    '501 · Double Out',
    5,
    1,
    120,
    allowsFractionalMinutes: true,
  ),
  minutes301SingleOut(
    'Minuten pro Leg',
    '301 · Single Out',
    2,
    1,
    120,
    allowsFractionalMinutes: true,
  ),
  minutes501SingleOut(
    'Minuten pro Leg',
    '501 · Single Out',
    4,
    1,
    120,
    allowsFractionalMinutes: true,
  ),
  boardIdleMinutes(
    'Pausen / Boardwechsel',
    'Leerstand Minuten/Board',
    5,
    0,
    120,
    allowsFractionalMinutes: true,
  ),
  fallbackSingleOutMinutes(
    'Minuten pro Leg',
    'Andere Punktzahlen · Single Out',
    7,
    1,
    120,
    allowsFractionalMinutes: true,
  ),
  fallbackOtherMinutes(
    'Minuten pro Leg',
    'Sonstige Kombinationen (auch Master Out)',
    10,
    1,
    120,
    allowsFractionalMinutes: true,
  ),
  missingMatchPenalty(
    'Bewertung (Strafpunkte)',
    'Je fehlendem Mindestspiel pro Teilnehmer',
    10000,
    0,
    1000000,
  ),
  timeWindowPenalty(
    'Bewertung (Strafpunkte)',
    'Je Minute außerhalb des Zeitfensters',
    10,
    0,
    1000000,
  ),
  targetDurationPenalty(
    'Bewertung (Strafpunkte)',
    'Je Minute Abstand zur maximalen Dauer',
    1,
    0,
    1000000,
  );

  const PlanningParameter(
    this.category,
    this.label,
    this.defaultValue,
    this.minimum,
    this.maximum, {
    this.allowsFractionalMinutes = false,
  });
  final String category;
  final String label;
  final num defaultValue;
  final num minimum;
  final num maximum;
  final bool allowsFractionalMinutes;

  bool accepts(num value) {
    if (!value.isFinite || value < minimum || value > maximum) return false;
    if (!allowsFractionalMinutes) return value == value.roundToDouble();
    return (value * 10 - (value * 10).round()).abs() < 1e-8;
  }
}

class TournamentPlanningSearchDefaults {
  const TournamentPlanningSearchDefaults({
    this.enabledModes = const {
      'groups:round_robin',
      'groups:double_round_robin',
      'groups:swiss',
      'single_knockout',
    },
    this.minimumDurationMinutes = 120,
    this.maximumDurationMinutes = 240,
    this.targetDurationMinutes = 180,
    this.requireGroupPhase = false,
    this.maximumStages = 2,
    this.preferredFinalStage,
    this.shortenLegsFormat = false,
    this.legsSelection = 3,
    this.considerKnockout = true,
  });

  static const modeIds = {
    'single_knockout',
    'double_knockout',
    'triple_knockout',
    'kratzer',
    'groups:round_robin',
    'groups:double_round_robin',
    'groups:limited_round_robin',
    'groups:swiss',
  };
  static const finalStageIds = {
    'single_knockout',
    'double_knockout',
    'triple_knockout',
    'groups',
  };

  final Set<String> enabledModes;
  final int minimumDurationMinutes;
  final int maximumDurationMinutes;
  final int targetDurationMinutes;
  final bool requireGroupPhase;
  final int maximumStages;
  final String? preferredFinalStage;
  final bool shortenLegsFormat;
  final int legsSelection;
  final bool considerKnockout;

  Map<String, dynamic> toJson() => {
    'enabledModes': enabledModes.toList()..sort(),
    'minimumDurationMinutes': minimumDurationMinutes,
    'maximumDurationMinutes': maximumDurationMinutes,
    'targetDurationMinutes': targetDurationMinutes,
    'requireGroupPhase': requireGroupPhase,
    'maximumStages': maximumStages,
    'preferredFinalStage': preferredFinalStage,
    'shortenLegsFormat': shortenLegsFormat,
    'legsSelection': legsSelection,
    'considerKnockout': considerKnockout,
  };

  factory TournamentPlanningSearchDefaults.fromJson(Map<String, dynamic> json) {
    final modes = json['enabledModes'];
    final minimum = json['minimumDurationMinutes'];
    final maximum = json['maximumDurationMinutes'];
    final target = json['targetDurationMinutes'];
    final requireGroups = json['requireGroupPhase'];
    final stages = json['maximumStages'];
    final finalStage = json['preferredFinalStage'];
    final shortenRaw = json['shortenLegsFormat'];
    final lockRaw = json['lockLegsFormat'];
    final legsRaw = json['legsSelection'];
    final considerKnockoutRaw = json['considerKnockout'];
    final shorten = shortenRaw is bool
        ? shortenRaw
        : lockRaw is bool
        ? !lockRaw
        : false;
    final legsSelection = legsRaw is int ? legsRaw : 3;
    final considerKnockout = considerKnockoutRaw is bool
        ? considerKnockoutRaw
        : true;
    if (modes is! List ||
        modes.any((mode) => mode is! String || !modeIds.contains(mode)) ||
        modes.toSet().length != modes.length ||
        minimum is! int ||
        minimum < 0 ||
        minimum > 525600 ||
        maximum is! int ||
        maximum < 1 ||
        maximum > 525600 ||
        minimum > maximum ||
        target is! int ||
        target < 1 ||
        target > 525600 ||
        requireGroups is! bool ||
        stages is! int ||
        stages < 1 ||
        stages > 4 ||
        (finalStage != null &&
            (finalStage is! String || !finalStageIds.contains(finalStage))) ||
        ![0, 1, 3, 5, 7, 9, 11].contains(legsSelection)) {
      throw const FormatException(
        'Ungültige Standardwerte für die Turnierformsuche.',
      );
    }
    return TournamentPlanningSearchDefaults(
      enabledModes: Set<String>.from(modes),
      minimumDurationMinutes: minimum,
      maximumDurationMinutes: maximum,
      targetDurationMinutes: target,
      requireGroupPhase: requireGroups,
      maximumStages: stages,
      preferredFinalStage: finalStage as String?,
      shortenLegsFormat: shorten,
      legsSelection: legsSelection,
      considerKnockout: considerKnockout,
    );
  }
}

/// Immutable, validated values shared by settings and the planning engine.
class TournamentPlanningParameters {
  const TournamentPlanningParameters() : _values = const {};

  TournamentPlanningParameters.fromValues(Map<PlanningParameter, num> values)
    : _values = Map.unmodifiable(values) {
    for (final entry in values.entries) {
      if (!entry.key.accepts(entry.value)) {
        throw ArgumentError.value(entry.value, entry.key.name);
      }
    }
  }

  factory TournamentPlanningParameters.fromJson(Map<String, dynamic> json) {
    return TournamentPlanningParameters.fromValues({
      for (final parameter in PlanningParameter.values)
        parameter: switch (json[parameter.name]) {
          final num value when parameter.accepts(value) => value,
          _ => parameter.defaultValue,
        },
    });
  }

  final Map<PlanningParameter, num> _values;
  num value(PlanningParameter parameter) =>
      _values[parameter] ?? parameter.defaultValue;
  Map<String, num> toJson() => {
    for (final parameter in PlanningParameter.values)
      parameter.name: value(parameter),
  };
  int get maximumGroups => value(PlanningParameter.maximumGroups).toInt();
  int get qualifiersPerGroup =>
      value(PlanningParameter.qualifiersPerGroup).toInt();
  int get maximumSuggestions =>
      value(PlanningParameter.maximumSuggestions).toInt();
  double get minutes301DoubleOut =>
      value(PlanningParameter.minutes301DoubleOut).toDouble();
  double get minutes501DoubleOut =>
      value(PlanningParameter.minutes501DoubleOut).toDouble();
  double get minutes301SingleOut =>
      value(PlanningParameter.minutes301SingleOut).toDouble();
  double get minutes501SingleOut =>
      value(PlanningParameter.minutes501SingleOut).toDouble();
  double get boardIdleMinutes =>
      value(PlanningParameter.boardIdleMinutes).toDouble();
  double get fallbackSingleOutMinutes =>
      value(PlanningParameter.fallbackSingleOutMinutes).toDouble();
  double get fallbackOtherMinutes =>
      value(PlanningParameter.fallbackOtherMinutes).toDouble();
  int get missingMatchPenalty =>
      value(PlanningParameter.missingMatchPenalty).toInt();
  int get timeWindowPenalty =>
      value(PlanningParameter.timeWindowPenalty).toInt();
  int get targetDurationPenalty =>
      value(PlanningParameter.targetDurationPenalty).toInt();
}

String formatPlanningMinutes(num value) {
  final formatted = value.toStringAsFixed(1);
  return (formatted.endsWith('.0')
          ? formatted.substring(0, formatted.length - 2)
          : formatted)
      .replaceAll('.', ',');
}
