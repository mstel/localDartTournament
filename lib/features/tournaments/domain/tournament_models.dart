import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'match_result_policy.dart';

import 'director_schedule_modes.dart';
import 'player_withdrawal.dart';
import 'imported_tournament_archive.dart';
import '../../statistics/domain/best_performance.dart';
import '../../league/domain/league_match.dart';
import 'second_screen_dialog_requests.dart';
import 'second_screen_widget_placement.dart';
import 'tournament_activity_entry.dart';
import 'qualification_decision_record.dart';
import 'global_waitlist_state.dart';
import 'tournament_settings.dart';

const List<String> defaultGroupTieBreakers = [
  'points',
  'legDifference',
  'legsFor',
  'headToHead',
  'medianBuchholz',
  'elo',
];

const List<String> defaultSwissTieBreakers = [
  'points',
  'buchholz',
  'legDifference',
  'legsFor',
  'headToHead',
  'medianBuchholz',
  'elo',
];

const List<String> availableGroupTieBreakers = [
  'points',
  'legDifference',
  'legsFor',
  'headToHead',
  'buchholz',
  'elo',
  'medianBuchholz',
];

enum QualificationPlaceStatus {
  fixed,
  comparison,
  playoff,
  eliminated;

  String get jsonValue => switch (this) {
    QualificationPlaceStatus.fixed => 'fixed',
    QualificationPlaceStatus.comparison => 'comparison',
    QualificationPlaceStatus.playoff => 'playoff',
    QualificationPlaceStatus.eliminated => 'eliminated',
  };
}

QualificationPlaceStatus? parseQualificationPlaceStatus(Object? value) =>
    switch (value) {
      'fixed' => QualificationPlaceStatus.fixed,
      'comparison' => QualificationPlaceStatus.comparison,
      'playoff' => QualificationPlaceStatus.playoff,
      'eliminated' => QualificationPlaceStatus.eliminated,
      _ => null,
    };

String qualificationPlaceKey(int groupNumber, int place) =>
    '$groupNumber:$place';

Map<String, QualificationPlaceStatus> parseQualificationPlaceStatuses(
  Object? value,
) {
  if (value is! Map) return const {};
  final result = <String, QualificationPlaceStatus>{};
  for (final entry in value.entries) {
    final key = entry.key;
    final status = parseQualificationPlaceStatus(entry.value);
    if (key is String && status != null) {
      result[key] = status;
    }
  }
  return Map.unmodifiable(result);
}

String groupLabel(int groupNumber) {
  var number = groupNumber;
  var label = '';
  while (number > 0) {
    number--;
    label = String.fromCharCode(65 + (number % 26)) + label;
    number ~/= 26;
  }

  return 'Gruppe $label';
}

String tieBreakerLabel(String tieBreaker) {
  return switch (tieBreaker) {
    'points' => 'Matchpunkte',
    'buchholz' => 'Buchholz',
    'medianBuchholz' => 'Median-Buchholz',
    'elo' => 'Elo',
    'legDifference' => 'Leg-Differenz',
    'legsFor' => 'Gewonnene Legs',
    'headToHead' => 'Direkter Vergleich',
    _ => tieBreaker,
  };
}

String _newTournamentId() {
  final timestamp = DateTime.now().microsecondsSinceEpoch;
  final randomPart = Random().nextInt(1 << 32);
  return '$timestamp-$randomPart';
}

DateTime? _dateTimeFromJson(Object? value) {
  if (value is! String) {
    return null;
  }
  return DateTime.tryParse(value);
}

List<int> _intListFromJson(Object? value) {
  if (value is! List) {
    return const [];
  }
  return [
    for (final item in value)
      if (item is int) item,
  ];
}

int? _kratzerPlayersPerBoardFromJson(Object? value) {
  if (value is int && value >= 2 && value <= 6) return value;
  return null;
}

enum KratzerLifeDisplayStyle { minimalist, scratches, hearts }

enum KratzerTieBehavior {
  lastPlayerWithHighestScore,
  allPlayersWithHighestScore,
}

KratzerLifeDisplayStyle _kratzerLifeDisplayStyleFromJson(Object? value) =>
    KratzerLifeDisplayStyle.values.firstWhere(
      (style) => style.name == value,
      orElse: () => KratzerLifeDisplayStyle.minimalist,
    );

KratzerTieBehavior _kratzerTieBehaviorFromJson(Object? value) =>
    KratzerTieBehavior.values.firstWhere(
      (behavior) => behavior.name == value,
      orElse: () => KratzerTieBehavior.allPlayersWithHighestScore,
    );

bool _boolFromJson(Object? value) => value is bool && value;

MatchOutcome _matchOutcomeFromJson(Object? value) {
  if (value == null) return MatchOutcome.regular;
  return MatchOutcome.values.firstWhere(
    (outcome) => outcome.name == value,
    orElse: () => throw FormatException('Ungültiger Matchausgang: $value'),
  );
}

String _directorSchedulingStrategyFromJson(Object? value, String mode) =>
    DirectorScheduleModes.schedulingStrategy(value, mode);

String _directorPlayOrderModeFromJson(Object? value) =>
    DirectorScheduleModes.playOrderMode(value);

String _directorMultiBoardAssignmentBehaviorFromJson(Object? value) =>
    value == 'expand'
    ? 'expand'
    : value == 'merge'
    ? 'merge'
    : value == 'assigned'
    ? 'assigned'
    : 'mirror';

List<String> _groupTieBreakersFromJson(
  Object? value, {
  bool swiss = false,
  int? configVersion,
}) {
  final tieBreakers = _stringListFromJson(
    value,
    fallback: swiss ? defaultSwissTieBreakers : defaultGroupTieBreakers,
  );
  const previousDefault = ['points', 'headToHead', 'legDifference', 'legsFor'];
  final isPreviousDefault =
      tieBreakers.length == previousDefault.length &&
      tieBreakers.asMap().entries.every(
        (entry) => entry.value == previousDefault[entry.key],
      );
  if (configVersion == null && isPreviousDefault) {
    return List<String>.from(
      swiss ? defaultSwissTieBreakers : defaultGroupTieBreakers,
    );
  }
  if (swiss &&
      configVersion == null &&
      tieBreakers.isNotEmpty &&
      !tieBreakers.contains('buchholz')) {
    final migrated = List<String>.from(tieBreakers);
    final pointsIndex = migrated.indexOf('points');
    migrated.insert(pointsIndex < 0 ? 0 : pointsIndex + 1, 'buchholz');
    return migrated;
  }
  return tieBreakers;
}

List<int?> _nullableIntListFromJson(Object? value) {
  if (value is! List) {
    return const [];
  }
  return [for (final item in value) item is int ? item : null];
}

List<String> _stringListFromJson(
  Object? value, {
  List<String> fallback = const [],
}) {
  if (value is! List) {
    return List<String>.from(fallback);
  }
  return [
    for (final item in value)
      if (item is String) item,
  ];
}

Map<int, String> _intStringMapFromJson(Object? value) {
  if (value is! Map) return const {};
  final result = <int, String>{};
  for (final entry in value.entries) {
    final index = int.tryParse(entry.key.toString());
    final label = entry.value;
    if (index != null && label is String && label.trim().isNotEmpty) {
      result[index] = label.trim();
    }
  }
  return result;
}

Map<String, int> _stringIntMapFromJson(Object? value) {
  if (value is! Map) return const {};
  return {
    for (final entry in value.entries)
      if (entry.value is int) entry.key.toString(): entry.value as int,
  };
}

Map<String, num> _stringNumMapFromJson(Object? value) {
  if (value is! Map) return const {};
  return {
    for (final entry in value.entries)
      if (entry.value is num) entry.key.toString(): entry.value as num,
  };
}

Map<String, String> _stringStringMapFromJson(Object? value) {
  if (value is! Map) return const {};
  return {
    for (final entry in value.entries)
      if (entry.key is String && entry.value is String)
        entry.key as String: entry.value as String,
  };
}

Map<String, String> _deriveQualificationPlaceStatuses({
  required List<int> groupSizes,
  required List<int> fixedByGroup,
  required int fixedPerGroup,
  required int? extraRank,
  required List<int> extraGroups,
}) {
  if (groupSizes.isEmpty) return const {};
  final comparisonRank = extraRank;
  final result = <String, String>{};
  for (var groupIndex = 0; groupIndex < groupSizes.length; groupIndex++) {
    final groupNumber = groupIndex + 1;
    final fixed = groupIndex < fixedByGroup.length
        ? fixedByGroup[groupIndex]
        : fixedPerGroup;
    for (var place = 1; place <= groupSizes[groupIndex]; place++) {
      final status = place <= fixed
          ? QualificationPlaceStatus.fixed
          : comparisonRank != null &&
                place == comparisonRank &&
                extraGroups.contains(groupNumber)
          ? QualificationPlaceStatus.comparison
          : QualificationPlaceStatus.eliminated;
      result[qualificationPlaceKey(groupNumber, place)] = status.jsonValue;
    }
  }
  return Map.unmodifiable(result);
}

List<T> _mapListFromJson<T>(
  Object? value,
  T Function(Map<String, dynamic> json) fromJson,
) {
  if (value is! List) {
    return [];
  }
  return [
    for (final item in value)
      if (item is Map<String, dynamic>) fromJson(item),
  ];
}

TournamentPlayer? _playerFromJson(Object? value) {
  if (value is! Map<String, dynamic>) {
    return null;
  }
  return TournamentPlayer.fromJson(value);
}

List<List<GroupMatch>> _matchRoundsFromJson(Object? value) {
  if (value is! List) {
    return [];
  }
  return [
    for (final round in value)
      if (round is List)
        [
          for (final match in round)
            if (match is Map<String, dynamic>) GroupMatch.fromJson(match),
        ],
  ];
}

List<TournamentRunStage> _runStageListFromJson(Object? value) {
  if (value is! List) {
    return [];
  }

  return [
    for (final item in value)
      if (item is Map<String, dynamic>) _runStageFromJson(item),
  ];
}

TournamentRunStage _runStageFromJson(Map<String, dynamic> json) {
  final kind = json['kind'] as String?;
  if (kind == 'single_knockout') {
    return KnockoutTournamentRunStage(
      name: json['name'] as String? ?? '',
      rounds: _matchRoundsFromJson(json['rounds']),
      placementMatches: _mapListFromJson(
        json['placementMatches'],
        GroupMatch.fromJson,
      ),
      administrativeMatches: _mapListFromJson(
        json['administrativeMatches'],
        GroupMatch.fromJson,
      ),
      eliminationLossLimit: json['eliminationLossLimit'] as int? ?? 1,
      finalEndsTournament: json['finalEndsTournament'] as bool? ?? false,
      isKratzer: json['isKratzer'] as bool? ?? false,
      isQualificationPlayoff: json['isQualificationPlayoff'] as bool? ?? false,
      qualificationPlayoffQualifiedPlayers: _mapListFromJson(
        json['qualificationPlayoffQualifiedPlayers'],
        TournamentPlayer.fromJson,
      ),
      kratzerPlayersPerBoard: _kratzerPlayersPerBoardFromJson(
        json['kratzerPlayersPerBoard'],
      ),
      kratzerPreferSameScratchCount: _boolFromJson(
        json['kratzerPreferSameScratchCount'],
      ),
      kratzerPlayUntilElimination: _boolFromJson(
        json['kratzerPlayUntilElimination'],
      ),
      kratzerAvoidRepeatedEncounters:
          json['kratzerAvoidRepeatedEncounters'] as bool? ?? true,
      kratzerLifeDisplayStyle: _kratzerLifeDisplayStyleFromJson(
        json['kratzerLifeDisplayStyle'],
      ),
      kratzerTieBehavior: _kratzerTieBehaviorFromJson(
        json['kratzerTieBehavior'],
      ),
      kratzerBonusLifeFor180: _boolFromJson(json['kratzerBonusLifeFor180']),
      kratzerBonusLifeForHighFinish: _boolFromJson(
        json['kratzerBonusLifeForHighFinish'],
      ),
      kratzerHandicapsEnabled: _boolFromJson(json['kratzerHandicapsEnabled']),
      kratzerHandicaps: _stringListFromJson(json['kratzerHandicaps']),
      kratzerHandicapAssignments: _intStringMapFromJson(
        json['kratzerHandicapAssignments'],
      ),
      participants: _mapListFromJson(
        json['participants'],
        TournamentPlayer.fromJson,
      ),
    );
  }

  return GroupTournamentRunStage(
    name: json['name'] as String? ?? '',
    groupPlayType: json['groupPlayType'] as String? ?? 'round_robin',
    groups: _mapListFromJson(json['groups'], TournamentGroup.fromJson),
    qualificationPlan: json['qualificationPlan'] is Map<String, dynamic>
        ? QualificationPlan.fromJson(
            json['qualificationPlan'] as Map<String, dynamic>,
          )
        : null,
    tieBreakers: _groupTieBreakersFromJson(
      json['tieBreakers'],
      swiss: json['groupPlayType'] == 'swiss',
      configVersion: json['tieBreakerConfigVersion'] as int?,
    ),
    allowTieBreakDeciders: json['allowTieBreakDeciders'] as bool? ?? false,
    tieResolutionMode: json['tieResolutionMode'] as String?,
    tieDeciderMode: switch (json['tieDeciderMode']) {
      'shared' => 'shared',
      _ => 'round_robin',
    },
    tieBreakGameFormat: json['tieBreakGameFormat'] is Map<String, dynamic>
        ? TournamentGameFormat.fromJson(
            json['tieBreakGameFormat'] as Map<String, dynamic>,
          )
        : const TournamentGameFormat(bestOfLegs: 1),
  );
}

Map<String, dynamic> _runStageToJson(TournamentRunStage stage) {
  if (stage is GroupTournamentRunStage) {
    return stage.toJson();
  }
  if (stage is KnockoutTournamentRunStage) {
    return stage.toJson();
  }
  return {'kind': 'unknown', 'name': stage.name};
}

String _participantUuidV4() {
  final bytes = List<int>.generate(16, (_) => Random.secure().nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

String _legacyParticipantUuid(Map<String, dynamic> json) {
  final profileId = json['profileId'] as String?;
  final identity = profileId == null
      ? 'local:${(json['name'] as String? ?? '').trim().toLowerCase()}'
      : 'profile:$profileId';
  return _stableParticipantUuid(identity);
}

String _stableParticipantUuid(String identity) {
  final bytes = sha256.convert(utf8.encode(identity)).bytes.take(16).toList();
  bytes[6] = (bytes[6] & 0x0f) | 0x50;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

String _legacyRosterKey(Map<String, dynamic> player) {
  final profileId = player['profileId'] as String?;
  if (profileId != null && profileId.isNotEmpty) return 'profile:$profileId';
  return 'local:${(player['name'] as String? ?? '').trim().toLowerCase()}';
}

Map<String, dynamic> _assignLegacyTournamentParticipantIds(
  Map<String, dynamic> source,
) {
  final json = Map<String, dynamic>.from(source);
  final rawPlayers = json['players'];
  if (rawPlayers is! List) return json;
  final tournamentKey =
      json['id'] as String? ??
      '${json['name'] ?? ''}|${json['createdAt'] ?? ''}|${rawPlayers.length}';
  final idsByKey = <String, List<String>>{};
  final roster = <Map<String, dynamic>>[];
  for (var index = 0; index < rawPlayers.length; index++) {
    final value = rawPlayers[index];
    if (value is! Map) continue;
    final player = Map<String, dynamic>.from(value);
    final key = _legacyRosterKey(player);
    var participantId = player['participantId'] as String?;
    if (participantId == null || participantId.isEmpty) {
      participantId = _stableParticipantUuid(
        'legacy-tournament:$tournamentKey|roster:$index|$key',
      );
      player['participantId'] = participantId;
    }
    final bucket = idsByKey.putIfAbsent(key, () => <String>[]);
    if (!bucket.contains(participantId)) bucket.add(participantId);
    roster.add(player);
  }
  json['players'] = roster;

  final occurrenceCursors = <String, int>{};
  void visit(Object? value, {String? collectionKey, bool isRoot = false}) {
    if (value is List) {
      final listCursors = <String, int>{};
      for (var index = 0; index < value.length; index++) {
        final item = value[index];
        if (item is Map &&
            item['name'] is String &&
            item['isGenerated'] is bool) {
          final player = Map<String, dynamic>.from(item);
          final key = _legacyRosterKey(player);
          final candidates = idsByKey[key] ?? const <String>[];
          if ((player['participantId'] as String?)?.isNotEmpty != true &&
              candidates.isNotEmpty) {
            final offset = listCursors[key] ?? 0;
            player['participantId'] = candidates[offset % candidates.length];
            listCursors[key] = offset + 1;
          }
          value[index] = player;
          visit(player);
        } else {
          visit(item);
        }
      }
      return;
    }
    if (value is! Map) return;
    final map = value is Map<String, dynamic>
        ? value
        : Map<String, dynamic>.from(value);
    if (map['name'] is String && map['isGenerated'] is bool) {
      final key = _legacyRosterKey(map);
      final candidates = idsByKey[key] ?? const <String>[];
      if ((map['participantId'] as String?)?.isNotEmpty != true &&
          candidates.isNotEmpty) {
        final offset = occurrenceCursors[key] ?? 0;
        map['participantId'] = candidates[offset % candidates.length];
        occurrenceCursors[key] = offset + 1;
      }
    }
    for (final entry in map.entries) {
      if (isRoot && entry.key == 'players') continue;
      if (entry.value is List || entry.value is Map) {
        visit(entry.value, collectionKey: entry.key);
      }
    }
  }

  visit(json, isRoot: true);
  return json;
}

class TournamentPlayer {
  /// Const constructor retained for static definitions and legacy fixtures.
  /// Use [TournamentPlayer.create] when adding a real participant.
  const TournamentPlayer({
    this.participantId = '',
    this.profileId,
    required this.name,
    required this.isGenerated,
    this.compactName,
    this.members = const [],
    this.kratzerStartingScratches = 0,
  });

  /// Creates a new participant with an identity that remains stable when the
  /// participant is renamed or serialized.
  factory TournamentPlayer.create({
    String? participantId,
    String? profileId,
    required String name,
    required bool isGenerated,
    String? compactName,
    List<TournamentPlayer> members = const [],
    int kratzerStartingScratches = 0,
  }) => TournamentPlayer(
    participantId: participantId ?? _participantUuidV4(),
    profileId: profileId,
    name: name,
    isGenerated: isGenerated,
    compactName: compactName,
    members: members,
    kratzerStartingScratches: kratzerStartingScratches,
  );

  factory TournamentPlayer.fromJson(Map<String, dynamic> json) {
    return TournamentPlayer(
      participantId:
          json['participantId'] as String? ?? _legacyParticipantUuid(json),
      profileId: json['profileId'] as String?,
      name: json['name'] as String? ?? '',
      isGenerated: json['isGenerated'] as bool? ?? false,
      compactName: json['compactName'] as String?,
      kratzerStartingScratches: (json['kratzerStartingScratches'] as int? ?? 0)
          .clamp(0, 10),
      members: (json['members'] as List? ?? const [])
          .map(
            (e) =>
                TournamentPlayer.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList(),
    );
  }

  factory TournamentPlayer.generated(int number) {
    return TournamentPlayer.create(
      name: 'Teilnehmer $number',
      isGenerated: true,
    );
  }

  final String participantId;
  final String? profileId;
  final String name;
  final bool isGenerated;
  final String? compactName;
  final int kratzerStartingScratches;
  String get tournamentIdentity =>
      participantId.isNotEmpty ? participantId : profileId ?? name;
  String get shortDisplayName {
    if (isTeam) {
      return members.map((player) => player.shortDisplayName).join(' / ');
    }
    final compact = compactName?.trim();
    if (compact != null && compact.isNotEmpty) return compact;
    if (isGenerated) return name;
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length < 2) return name;
    return '${parts.first} ${parts.last[0]}.';
  }

  final List<TournamentPlayer> members;
  bool get isTeam => members.isNotEmpty;
  List<TournamentPlayer> get individuals =>
      isTeam ? members.expand((p) => p.individuals).toList() : [this];

  factory TournamentPlayer.team(Iterable<TournamentPlayer> players) {
    final members = players.expand((p) => p.individuals).toList();
    if (members.length < 2 ||
        members
                .map(
                  (player) =>
                      player.profileId ??
                      (player.participantId.isNotEmpty
                          ? player.participantId
                          : player.name),
                )
                .toSet()
                .length !=
            members.length) {
      throw ArgumentError(
        'Ein Team benötigt mindestens zwei unterschiedliche Teilnehmer.',
      );
    }
    return TournamentPlayer.create(
      name: members.map((p) => p.name).join(' / '),
      isGenerated: false,
      members: List.unmodifiable(members),
    );
  }

  TournamentPlayer copyWith({
    String? participantId,
    String? profileId,
    String? name,
    bool? isGenerated,
    String? compactName,
    int? kratzerStartingScratches,
  }) {
    return TournamentPlayer.create(
      participantId: participantId ?? this.participantId,
      profileId: profileId ?? this.profileId,
      name: name ?? this.name,
      isGenerated: isGenerated ?? this.isGenerated,
      compactName: compactName ?? this.compactName,
      members: members,
      kratzerStartingScratches:
          kratzerStartingScratches ?? this.kratzerStartingScratches,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (participantId.isNotEmpty) 'participantId': participantId,
      if (profileId != null) 'profileId': profileId,
      'name': name,
      'isGenerated': isGenerated,
      if (compactName != null) 'compactName': compactName,
      if (kratzerStartingScratches > 0)
        'kratzerStartingScratches': kratzerStartingScratches,
      if (isTeam) 'members': members.map((p) => p.toJson()).toList(),
    };
  }

  @override
  bool operator ==(Object other) {
    if (other is! TournamentPlayer) return false;
    if (participantId.isNotEmpty && other.participantId.isNotEmpty) {
      return other.participantId == participantId;
    }
    return other.profileId == profileId &&
        other.name == name &&
        other.isGenerated == isGenerated &&
        other.compactName == compactName &&
        other.kratzerStartingScratches == kratzerStartingScratches &&
        other.members.length == members.length &&
        Iterable<int>.generate(
          members.length,
        ).every((index) => members[index] == other.members[index]);
  }

  @override
  int get hashCode => participantId.isNotEmpty
      ? participantId.hashCode
      : Object.hash(
          profileId,
          name,
          isGenerated,
          compactName,
          kratzerStartingScratches,
          Object.hashAll(members),
        );
}

class TournamentStage {
  static List<int> knockoutBracketSizeOptions(int participantCount) {
    if (participantCount < 2) return const [];
    var upper = 2;
    while (upper < participantCount) {
      upper *= 2;
    }
    if (upper == participantCount) return [upper];
    return [upper ~/ 2, upper];
  }

  const TournamentStage({
    required this.name,
    required this.type,
    bool? finalEndsTournament,
    this.knockoutLives,
    this.kratzerPlayersPerBoard,
    this.kratzerPreferSameScratchCount = false,
    this.kratzerPlayUntilElimination = false,
    this.kratzerAvoidRepeatedEncounters = true,
    this.kratzerLifeDisplayStyle = KratzerLifeDisplayStyle.minimalist,
    this.kratzerTieBehavior = KratzerTieBehavior.allPlayersWithHighestScore,
    this.kratzerBonusLifeFor180 = false,
    this.kratzerBonusLifeForHighFinish = false,
    this.kratzerHandicapsEnabled = false,
    this.kratzerHandicaps = const [],
    this.kratzerHandicapAssignments = const {},
    this.placementPlaces = const [],
    this.groupCount,
    this.groupSizes = const [],
    String? groupPlayType,
    this.groupPlayTypes = const [],
    this.groupRoundRobinRepeats = const [],
    this.groupMaxGamesPerPlayer = const [],
    this.groupMatchmakingStrategies = const [],
    this.groupMatchmakingRatings = const {},
    String? swissFirstRoundMode,
    this.swissFirstRoundSeed = 0,
    this.swissFirstRoundAlgorithmVersion = 2,
    List<String>? groupTieBreakers,
    this.allowGroupTieBreakDeciders = false,
    this.tieBreakGameFormat = const TournamentGameFormat(bestOfLegs: 1),
    this.groupDrawOnStart = false,
    this.groupSlotOrder = const [],
    this.groupDrawCompleted = false,
    this.groupAssignmentMode = 'strengthLevels',
    this.knockoutParticipantCount,
    this.knockoutAdvancingCount,
    this.knockoutBracketSize,
    this.knockoutByeCount = 0,
    this.knockoutSlotOrder = const [],
    this.knockoutSeedingMode = 'cross',
    this.knockoutDrawOnStart = false,
    this.generalTieResolutionMode = 'random',
    this.qualifiersByGroup = const [],
    this.fixedQualifiersByGroup = const [],
    this.extraQualifierRank,
    this.extraQualifierCount,
    this.qualificationAutoAdjust = true,
    this.qualificationAdvancementPolicy = 'larger_group',
    this.qualifiedParticipantCount,
    this.qualificationSummary,
    this.qualificationPlaceStatuses = const {},
    this.gameFormat = const TournamentGameFormat(),
  }) : swissFirstRoundMode =
           swissFirstRoundMode ??
           (type == 'swiss' ? 'random' : 'participant_order'),
       finalEndsTournament = finalEndsTournament ?? type != 'double_knockout',
       groupPlayType =
           groupPlayType ?? (type == 'swiss' ? 'swiss' : 'round_robin'),
       groupTieBreakers =
           groupTieBreakers ??
           (type == 'swiss'
               ? defaultSwissTieBreakers
               : defaultGroupTieBreakers);

  factory TournamentStage.fromJson(Map<String, dynamic> json) {
    final groupSlotOrder = _nullableIntListFromJson(json['groupSlotOrder']);
    final storedType = json['type'] as String? ?? 'groups';
    final storedGroupPlayType = json['groupPlayType'] as String?;
    final groupPlayType =
        storedGroupPlayType ??
        (storedType == 'swiss' ? 'swiss' : 'round_robin');
    final type = storedType == 'groups' && groupPlayType == 'swiss'
        ? 'swiss'
        : storedType;
    final storedGroupPlayTypes = _stringListFromJson(json['groupPlayTypes']);
    final swiss =
        groupPlayType == 'swiss' ||
        type == 'swiss' ||
        storedGroupPlayTypes.contains('swiss');
    final storedGroupSizes = _intListFromJson(json['groupSizes']);
    final storedExtraGroups = _intListFromJson(json['qualifiersByGroup']);
    final storedFixedByGroup = _intListFromJson(json['fixedQualifiersByGroup']);
    final storedExtraRank = json['extraQualifierRank'] as int?;
    final storedPlaceStatuses = _stringStringMapFromJson(
      json['qualificationPlaceStatuses'],
    );
    final qualificationPlaceStatuses = storedPlaceStatuses.isNotEmpty
        ? storedPlaceStatuses
        : _deriveQualificationPlaceStatuses(
            groupSizes: storedGroupSizes,
            fixedByGroup: storedFixedByGroup,
            fixedPerGroup:
                (json['qualifiedParticipantCount'] as int? ?? 0) ~/
                (storedGroupSizes.isEmpty ? 1 : storedGroupSizes.length),
            extraRank: storedExtraRank,
            extraGroups: storedExtraGroups,
          );
    return TournamentStage(
      name: json['name'] as String? ?? '',
      type: type,
      // Older records without this field were loaded with false. Preserve
      // that historical reset-final behavior; newly configured stages use
      // the type-aware constructor default instead.
      finalEndsTournament: json['finalEndsTournament'] as bool? ?? false,
      knockoutLives: json['knockoutLives'] as int?,
      kratzerPlayersPerBoard: _kratzerPlayersPerBoardFromJson(
        json['kratzerPlayersPerBoard'],
      ),
      kratzerPreferSameScratchCount: _boolFromJson(
        json['kratzerPreferSameScratchCount'],
      ),
      kratzerPlayUntilElimination: _boolFromJson(
        json['kratzerPlayUntilElimination'],
      ),
      kratzerAvoidRepeatedEncounters:
          json['kratzerAvoidRepeatedEncounters'] as bool? ?? true,
      kratzerLifeDisplayStyle: _kratzerLifeDisplayStyleFromJson(
        json['kratzerLifeDisplayStyle'],
      ),
      kratzerTieBehavior: _kratzerTieBehaviorFromJson(
        json['kratzerTieBehavior'],
      ),
      kratzerBonusLifeFor180: _boolFromJson(json['kratzerBonusLifeFor180']),
      kratzerBonusLifeForHighFinish: _boolFromJson(
        json['kratzerBonusLifeForHighFinish'],
      ),
      kratzerHandicapsEnabled: _boolFromJson(json['kratzerHandicapsEnabled']),
      kratzerHandicaps: _stringListFromJson(json['kratzerHandicaps']),
      kratzerHandicapAssignments: _intStringMapFromJson(
        json['kratzerHandicapAssignments'],
      ),
      placementPlaces: _intListFromJson(json['placementPlaces']),
      groupCount: json['groupCount'] as int?,
      groupSizes: _intListFromJson(json['groupSizes']),
      groupPlayType: groupPlayType,
      groupPlayTypes: storedGroupPlayTypes,
      groupRoundRobinRepeats: _intListFromJson(json['groupRoundRobinRepeats']),
      groupMaxGamesPerPlayer: _nullableIntListFromJson(
        json['groupMaxGamesPerPlayer'],
      ),
      groupMatchmakingStrategies: _stringListFromJson(
        json['groupMatchmakingStrategies'],
      ),
      groupMatchmakingRatings: _stringIntMapFromJson(
        json['groupMatchmakingRatings'],
      ),
      swissFirstRoundMode:
          json['swissFirstRoundMode'] as String? ?? 'participant_order',
      swissFirstRoundSeed: json['swissFirstRoundSeed'] as int? ?? 0,
      swissFirstRoundAlgorithmVersion:
          json['swissFirstRoundAlgorithmVersion'] as int? ?? 1,
      groupTieBreakers: _groupTieBreakersFromJson(
        json['groupTieBreakers'],
        swiss: swiss,
        configVersion: json['tieBreakerConfigVersion'] as int?,
      ),
      allowGroupTieBreakDeciders:
          json['allowGroupTieBreakDeciders'] as bool? ?? false,
      tieBreakGameFormat: json['tieBreakGameFormat'] is Map<String, dynamic>
          ? TournamentGameFormat.fromJson(
              json['tieBreakGameFormat'] as Map<String, dynamic>,
            )
          : const TournamentGameFormat(bestOfLegs: 1),
      groupDrawOnStart: json['groupDrawOnStart'] as bool? ?? false,
      groupSlotOrder: groupSlotOrder,
      groupDrawCompleted:
          json['groupDrawCompleted'] as bool? ?? groupSlotOrder.isNotEmpty,
      groupAssignmentMode:
          json['groupAssignmentMode'] as String? ?? 'strengthLevels',
      knockoutParticipantCount: json['knockoutParticipantCount'] as int?,
      knockoutAdvancingCount: json['knockoutAdvancingCount'] as int?,
      knockoutBracketSize: json['knockoutBracketSize'] as int?,
      knockoutByeCount: json['knockoutByeCount'] as int? ?? 0,
      knockoutSlotOrder: _nullableIntListFromJson(json['knockoutSlotOrder']),
      knockoutSeedingMode: json['knockoutSeedingMode'] as String? ?? 'cross',
      knockoutDrawOnStart: json['knockoutDrawOnStart'] as bool? ?? false,
      generalTieResolutionMode:
          json['generalTieResolutionMode'] as String? ?? 'random',
      qualifiersByGroup: storedExtraGroups,
      fixedQualifiersByGroup: storedFixedByGroup,
      extraQualifierRank: storedExtraRank,
      extraQualifierCount: json['extraQualifierCount'] as int?,
      qualificationAutoAdjust: json['qualificationAutoAdjust'] as bool? ?? true,
      qualificationAdvancementPolicy:
          json['qualificationAdvancementPolicy'] as String? ?? 'larger_group',
      qualifiedParticipantCount: json['qualifiedParticipantCount'] as int?,
      qualificationSummary: json['qualificationSummary'] as String?,
      qualificationPlaceStatuses: qualificationPlaceStatuses,
      gameFormat: json['gameFormat'] is Map<String, dynamic>
          ? TournamentGameFormat.fromJson(
              json['gameFormat'] as Map<String, dynamic>,
            )
          : const TournamentGameFormat(),
    );
  }

  final String name;
  final String type;
  bool get isGroupStage => type == 'groups' || type == 'swiss';

  /// Eine manuelle Gruppenzuordnung steht noch aus.
  ///
  /// Die vorläufig alphabetische Sortierung der Laufgruppen zählt bewusst
  /// nicht als Zuweisung, wenn tatsächlich mehrere Gruppen gespielt werden.
  bool get hasPendingManualGroupAssignment =>
      isGroupStage &&
      (groupCount ?? groupSizes.length) > 1 &&
      groupAssignmentMode == 'manual' &&
      groupSlotOrder.isEmpty &&
      !groupDrawCompleted &&
      !groupDrawOnStart;

  final bool finalEndsTournament;
  final int? knockoutLives;
  final int? kratzerPlayersPerBoard;
  final bool kratzerPreferSameScratchCount;
  final bool kratzerPlayUntilElimination;
  final bool kratzerAvoidRepeatedEncounters;
  final KratzerLifeDisplayStyle kratzerLifeDisplayStyle;
  final KratzerTieBehavior kratzerTieBehavior;
  final bool kratzerBonusLifeFor180;
  final bool kratzerBonusLifeForHighFinish;
  final bool kratzerHandicapsEnabled;
  final List<String> kratzerHandicaps;
  final Map<int, String> kratzerHandicapAssignments;
  final List<int> placementPlaces;
  int get lossLimit =>
      knockoutLives ??
      (type == 'double_knockout'
          ? 2
          : type == 'triple_knockout' || type == 'kratzer'
          ? 3
          : 1);
  final int? groupCount;
  final List<int> groupSizes;
  final String groupPlayType;
  final List<String> groupPlayTypes;
  final List<int> groupRoundRobinRepeats;

  /// Null means a full round robin; positive values cap actual games, excluding byes.
  final List<int?> groupMaxGamesPerPlayer;
  int? maxGamesForGroup(int index) =>
      index >= 0 && index < groupMaxGamesPerPlayer.length
      ? groupMaxGamesPerPlayer[index]
      : null;
  final List<String> groupMatchmakingStrategies;
  final Map<String, int> groupMatchmakingRatings;
  final String swissFirstRoundMode;
  final int swissFirstRoundSeed;
  final int swissFirstRoundAlgorithmVersion;
  String matchmakingStrategyForGroup(int index) =>
      index >= 0 && index < groupMatchmakingStrategies.length
      ? groupMatchmakingStrategies[index]
      : 'elo';
  final List<String> groupTieBreakers;
  final bool allowGroupTieBreakDeciders;
  final TournamentGameFormat tieBreakGameFormat;
  final bool groupDrawOnStart;
  final List<int?> groupSlotOrder;
  final bool groupDrawCompleted;

  /// 'manual', 'strengthLevels', 'balanced', 'alphabetical' oder 'random'.
  /// Alte Turniere ohne Feld behalten 'strengthLevels'.
  final String groupAssignmentMode;
  final int? knockoutParticipantCount;
  final int? knockoutAdvancingCount;
  final int? knockoutBracketSize;
  final int knockoutByeCount;
  final List<int?> knockoutSlotOrder;
  final String knockoutSeedingMode;
  final bool knockoutDrawOnStart;
  final String generalTieResolutionMode;
  final List<int> qualifiersByGroup;
  final List<int> fixedQualifiersByGroup;
  final int? extraQualifierRank;
  final int? extraQualifierCount;
  final bool qualificationAutoAdjust;
  final String qualificationAdvancementPolicy;
  final int? qualifiedParticipantCount;
  final String? qualificationSummary;
  final Map<String, String> qualificationPlaceStatuses;
  final TournamentGameFormat gameFormat;

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'type': type,
      'finalEndsTournament': finalEndsTournament,
      'knockoutLives': knockoutLives,
      if (kratzerPlayersPerBoard != null)
        'kratzerPlayersPerBoard': kratzerPlayersPerBoard,
      'kratzerPreferSameScratchCount': kratzerPreferSameScratchCount,
      'kratzerPlayUntilElimination': kratzerPlayUntilElimination,
      'kratzerAvoidRepeatedEncounters': kratzerAvoidRepeatedEncounters,
      'kratzerLifeDisplayStyle': kratzerLifeDisplayStyle.name,
      'kratzerTieBehavior': kratzerTieBehavior.name,
      'kratzerBonusLifeFor180': kratzerBonusLifeFor180,
      'kratzerBonusLifeForHighFinish': kratzerBonusLifeForHighFinish,
      if (kratzerHandicapsEnabled || kratzerHandicaps.isNotEmpty)
        'kratzerHandicapsEnabled': kratzerHandicapsEnabled,
      if (kratzerHandicaps.isNotEmpty) 'kratzerHandicaps': kratzerHandicaps,
      if (kratzerHandicapAssignments.isNotEmpty)
        'kratzerHandicapAssignments': {
          for (final entry in kratzerHandicapAssignments.entries)
            entry.key.toString(): entry.value,
        },
      'placementPlaces': placementPlaces,
      'groupCount': groupCount,
      'groupSizes': groupSizes,
      'groupPlayType': groupPlayType,
      'groupPlayTypes': groupPlayTypes,
      'groupRoundRobinRepeats': groupRoundRobinRepeats,
      'groupMaxGamesPerPlayer': groupMaxGamesPerPlayer,
      'groupMatchmakingStrategies': groupMatchmakingStrategies,
      'groupMatchmakingRatings': groupMatchmakingRatings,
      'swissFirstRoundMode': swissFirstRoundMode,
      'swissFirstRoundSeed': swissFirstRoundSeed,
      'swissFirstRoundAlgorithmVersion': swissFirstRoundAlgorithmVersion,
      'groupTieBreakers': groupTieBreakers,
      'tieBreakerConfigVersion': 2,
      'allowGroupTieBreakDeciders': allowGroupTieBreakDeciders,
      'tieBreakGameFormat': tieBreakGameFormat.toJson(),
      'groupDrawOnStart': groupDrawOnStart,
      'groupSlotOrder': groupSlotOrder,
      'groupDrawCompleted': groupDrawCompleted,
      'groupAssignmentMode': groupAssignmentMode,
      'knockoutParticipantCount': knockoutParticipantCount,
      'knockoutAdvancingCount': knockoutAdvancingCount,
      'knockoutBracketSize': knockoutBracketSize,
      'knockoutByeCount': knockoutByeCount,
      'knockoutSlotOrder': knockoutSlotOrder,
      'knockoutSeedingMode': knockoutSeedingMode,
      'knockoutDrawOnStart': knockoutDrawOnStart,
      'generalTieResolutionMode': generalTieResolutionMode,
      'qualifiersByGroup': qualifiersByGroup,
      'fixedQualifiersByGroup': fixedQualifiersByGroup,
      'extraQualifierRank': extraQualifierRank,
      'extraQualifierCount': extraQualifierCount,
      'qualificationAutoAdjust': qualificationAutoAdjust,
      'qualificationAdvancementPolicy': qualificationAdvancementPolicy,
      'qualifiedParticipantCount': qualifiedParticipantCount,
      'qualificationSummary': qualificationSummary,
      'qualificationPlaceStatuses': qualificationPlaceStatuses,
      'gameFormat': gameFormat.toJson(),
    };
  }

  TournamentStage copyWith({
    List<String>? groupTieBreakers,
    bool? allowGroupTieBreakDeciders,
    TournamentGameFormat? tieBreakGameFormat,
    bool? groupDrawOnStart,
    List<int?>? groupSlotOrder,
    bool? groupDrawCompleted,
    String? groupAssignmentMode,
    List<String>? groupMatchmakingStrategies,
    Map<String, int>? groupMatchmakingRatings,
    String? swissFirstRoundMode,
    int? swissFirstRoundSeed,
    int? swissFirstRoundAlgorithmVersion,
    int? knockoutParticipantCount,
    int? knockoutAdvancingCount,
    int? knockoutBracketSize,
    int? knockoutByeCount,
    List<int?>? knockoutSlotOrder,
    String? knockoutSeedingMode,
    bool? knockoutDrawOnStart,
    String? generalTieResolutionMode,
    String? qualificationAdvancementPolicy,
    int? qualifiedParticipantCount,
    List<int>? qualifiersByGroup,
    List<int>? fixedQualifiersByGroup,
    int? extraQualifierRank,
    int? extraQualifierCount,
    Map<String, String>? qualificationPlaceStatuses,
    List<int>? placementPlaces,
    bool? kratzerBonusLifeFor180,
    bool? kratzerBonusLifeForHighFinish,
    int? kratzerPlayersPerBoard,
    bool? kratzerPreferSameScratchCount,
    bool? kratzerPlayUntilElimination,
    bool? kratzerAvoidRepeatedEncounters,
    KratzerLifeDisplayStyle? kratzerLifeDisplayStyle,
    KratzerTieBehavior? kratzerTieBehavior,
    bool? kratzerHandicapsEnabled,
    List<String>? kratzerHandicaps,
    Map<int, String>? kratzerHandicapAssignments,
    bool resetKratzerPlayersPerBoard = false,
  }) => TournamentStage(
    name: name,
    type: type,
    finalEndsTournament: finalEndsTournament,
    knockoutLives: knockoutLives,
    kratzerPlayersPerBoard: resetKratzerPlayersPerBoard
        ? null
        : kratzerPlayersPerBoard ?? this.kratzerPlayersPerBoard,
    kratzerPreferSameScratchCount:
        kratzerPreferSameScratchCount ?? this.kratzerPreferSameScratchCount,
    kratzerPlayUntilElimination:
        kratzerPlayUntilElimination ?? this.kratzerPlayUntilElimination,
    kratzerAvoidRepeatedEncounters:
        kratzerAvoidRepeatedEncounters ?? this.kratzerAvoidRepeatedEncounters,
    kratzerLifeDisplayStyle:
        kratzerLifeDisplayStyle ?? this.kratzerLifeDisplayStyle,
    kratzerTieBehavior: kratzerTieBehavior ?? this.kratzerTieBehavior,
    kratzerBonusLifeFor180:
        kratzerBonusLifeFor180 ?? this.kratzerBonusLifeFor180,
    kratzerBonusLifeForHighFinish:
        kratzerBonusLifeForHighFinish ?? this.kratzerBonusLifeForHighFinish,
    kratzerHandicapsEnabled:
        kratzerHandicapsEnabled ?? this.kratzerHandicapsEnabled,
    kratzerHandicaps: kratzerHandicaps ?? this.kratzerHandicaps,
    kratzerHandicapAssignments:
        kratzerHandicapAssignments ?? this.kratzerHandicapAssignments,
    placementPlaces: placementPlaces ?? this.placementPlaces,
    groupCount: groupCount,
    groupSizes: groupSizes,
    groupPlayType: groupPlayType,
    groupPlayTypes: groupPlayTypes,
    groupRoundRobinRepeats: groupRoundRobinRepeats,
    groupMaxGamesPerPlayer: groupMaxGamesPerPlayer,
    groupMatchmakingStrategies:
        groupMatchmakingStrategies ?? this.groupMatchmakingStrategies,
    groupMatchmakingRatings:
        groupMatchmakingRatings ?? this.groupMatchmakingRatings,
    swissFirstRoundMode: swissFirstRoundMode ?? this.swissFirstRoundMode,
    swissFirstRoundSeed: swissFirstRoundSeed ?? this.swissFirstRoundSeed,
    swissFirstRoundAlgorithmVersion:
        swissFirstRoundAlgorithmVersion ?? this.swissFirstRoundAlgorithmVersion,
    groupTieBreakers: groupTieBreakers ?? this.groupTieBreakers,
    allowGroupTieBreakDeciders:
        allowGroupTieBreakDeciders ?? this.allowGroupTieBreakDeciders,
    tieBreakGameFormat: tieBreakGameFormat ?? this.tieBreakGameFormat,
    groupDrawOnStart: groupDrawOnStart ?? this.groupDrawOnStart,
    groupSlotOrder: groupSlotOrder ?? this.groupSlotOrder,
    groupDrawCompleted: groupDrawCompleted ?? this.groupDrawCompleted,
    groupAssignmentMode: groupAssignmentMode ?? this.groupAssignmentMode,
    knockoutParticipantCount:
        knockoutParticipantCount ?? this.knockoutParticipantCount,
    knockoutAdvancingCount:
        knockoutAdvancingCount ?? this.knockoutAdvancingCount,
    knockoutBracketSize: knockoutBracketSize ?? this.knockoutBracketSize,
    knockoutByeCount: knockoutByeCount ?? this.knockoutByeCount,
    knockoutSlotOrder: knockoutSlotOrder ?? this.knockoutSlotOrder,
    knockoutSeedingMode: knockoutSeedingMode ?? this.knockoutSeedingMode,
    knockoutDrawOnStart: knockoutDrawOnStart ?? this.knockoutDrawOnStart,
    generalTieResolutionMode:
        generalTieResolutionMode ?? this.generalTieResolutionMode,
    qualifiersByGroup: qualifiersByGroup ?? this.qualifiersByGroup,
    fixedQualifiersByGroup:
        fixedQualifiersByGroup ?? this.fixedQualifiersByGroup,
    extraQualifierRank: extraQualifierRank ?? this.extraQualifierRank,
    extraQualifierCount: extraQualifierCount ?? this.extraQualifierCount,
    qualificationAutoAdjust: qualificationAutoAdjust,
    qualificationAdvancementPolicy:
        qualificationAdvancementPolicy ?? this.qualificationAdvancementPolicy,
    qualifiedParticipantCount:
        qualifiedParticipantCount ?? this.qualifiedParticipantCount,
    qualificationSummary: qualificationSummary,
    qualificationPlaceStatuses:
        qualificationPlaceStatuses ?? this.qualificationPlaceStatuses,
    gameFormat: gameFormat,
  );

  /// Erzeugt eine Kopie mit explizit gesetzten KO-Planungswerten.
  ///
  /// [copyWith] behält nullable Werte bewusst bei. Für Folge-Phasen müssen
  /// diese Werte aber auch auf `null` gesetzt werden können, wenn z. B. eine
  /// KO-Phase vollständig ausgespielt wird.
  TournamentStage withKnockoutPlan({
    required int participantCount,
    required int bracketSize,
    required int byeCount,
    required List<int?> slotOrder,
    required String seedingMode,
    required int? advancingCount,
    required List<int> placementPlaces,
    String? generalTieResolutionMode,
  }) => TournamentStage(
    name: name,
    type: type,
    finalEndsTournament: finalEndsTournament,
    knockoutLives: knockoutLives,
    kratzerPlayersPerBoard: kratzerPlayersPerBoard,
    kratzerPreferSameScratchCount: kratzerPreferSameScratchCount,
    kratzerPlayUntilElimination: kratzerPlayUntilElimination,
    kratzerAvoidRepeatedEncounters: kratzerAvoidRepeatedEncounters,
    kratzerLifeDisplayStyle: kratzerLifeDisplayStyle,
    kratzerBonusLifeFor180: kratzerBonusLifeFor180,
    kratzerBonusLifeForHighFinish: kratzerBonusLifeForHighFinish,
    kratzerHandicapsEnabled: kratzerHandicapsEnabled,
    kratzerHandicaps: kratzerHandicaps,
    kratzerHandicapAssignments: kratzerHandicapAssignments,
    placementPlaces: placementPlaces,
    groupCount: groupCount,
    groupSizes: groupSizes,
    groupPlayType: groupPlayType,
    groupPlayTypes: groupPlayTypes,
    groupRoundRobinRepeats: groupRoundRobinRepeats,
    groupMaxGamesPerPlayer: groupMaxGamesPerPlayer,
    groupMatchmakingStrategies: groupMatchmakingStrategies,
    groupMatchmakingRatings: groupMatchmakingRatings,
    swissFirstRoundMode: swissFirstRoundMode,
    swissFirstRoundSeed: swissFirstRoundSeed,
    swissFirstRoundAlgorithmVersion: swissFirstRoundAlgorithmVersion,
    groupTieBreakers: groupTieBreakers,
    allowGroupTieBreakDeciders: allowGroupTieBreakDeciders,
    tieBreakGameFormat: tieBreakGameFormat,
    groupDrawOnStart: groupDrawOnStart,
    groupSlotOrder: groupSlotOrder,
    groupDrawCompleted: groupDrawCompleted,
    groupAssignmentMode: groupAssignmentMode,
    knockoutParticipantCount: participantCount,
    knockoutAdvancingCount: advancingCount,
    knockoutBracketSize: bracketSize,
    knockoutByeCount: byeCount,
    knockoutSlotOrder: slotOrder,
    knockoutSeedingMode: seedingMode,
    knockoutDrawOnStart: knockoutDrawOnStart,
    generalTieResolutionMode:
        generalTieResolutionMode ?? this.generalTieResolutionMode,
    qualifiersByGroup: qualifiersByGroup,
    fixedQualifiersByGroup: fixedQualifiersByGroup,
    extraQualifierRank: extraQualifierRank,
    extraQualifierCount: extraQualifierCount,
    qualificationAutoAdjust: qualificationAutoAdjust,
    qualificationAdvancementPolicy: qualificationAdvancementPolicy,
    qualifiedParticipantCount: qualifiedParticipantCount,
    qualificationSummary: qualificationSummary,
    qualificationPlaceStatuses: qualificationPlaceStatuses,
    gameFormat: gameFormat,
  );

  /// Wendet nur die KO-spezifischen Laufregeln an und behält die Planungswerte.
  TournamentStage withKnockoutRunningRules({
    required int? advancingCount,
    required String seedingMode,
    required List<int> placementPlaces,
    String? generalTieResolutionMode,
    int? bracketSize,
  }) => withKnockoutPlan(
    participantCount: knockoutParticipantCount ?? 0,
    bracketSize: bracketSize ?? knockoutBracketSize ?? 0,
    byeCount: knockoutByeCount,
    slotOrder: knockoutSlotOrder,
    seedingMode: seedingMode,
    advancingCount: advancingCount,
    placementPlaces: placementPlaces,
    generalTieResolutionMode:
        generalTieResolutionMode ?? this.generalTieResolutionMode,
  );

  /// Wendet die während des Laufs editierbaren Regeloptionen an.
  ///
  /// Anders als [copyWith] erlaubt diese Methode auch das bewusste Setzen
  /// nullable Felder auf `null`, wenn z. B. der automatische Modus aktiviert
  /// wird und damit ein manuell gesetzter Vergleichsrang entfällt.
  TournamentStage withRunningRules({
    required int? qualifiedParticipantCount,
    required bool qualificationAutoAdjust,
    required String qualificationAdvancementPolicy,
    required List<int> qualifiersByGroup,
    required List<int> fixedQualifiersByGroup,
    required int? extraQualifierRank,
    required int? extraQualifierCount,
    required Map<String, String> qualificationPlaceStatuses,
    required int? knockoutAdvancingCount,
    int? knockoutBracketSize,
    required String knockoutSeedingMode,
    String? generalTieResolutionMode,
    required List<int> placementPlaces,
  }) => TournamentStage(
    name: name,
    type: type,
    finalEndsTournament: finalEndsTournament,
    knockoutLives: knockoutLives,
    kratzerPlayersPerBoard: kratzerPlayersPerBoard,
    kratzerPreferSameScratchCount: kratzerPreferSameScratchCount,
    kratzerPlayUntilElimination: kratzerPlayUntilElimination,
    kratzerAvoidRepeatedEncounters: kratzerAvoidRepeatedEncounters,
    kratzerLifeDisplayStyle: kratzerLifeDisplayStyle,
    kratzerBonusLifeFor180: kratzerBonusLifeFor180,
    kratzerBonusLifeForHighFinish: kratzerBonusLifeForHighFinish,
    kratzerHandicapsEnabled: kratzerHandicapsEnabled,
    kratzerHandicaps: kratzerHandicaps,
    kratzerHandicapAssignments: kratzerHandicapAssignments,
    placementPlaces: placementPlaces,
    groupCount: groupCount,
    groupSizes: groupSizes,
    groupPlayType: groupPlayType,
    groupPlayTypes: groupPlayTypes,
    groupRoundRobinRepeats: groupRoundRobinRepeats,
    groupMaxGamesPerPlayer: groupMaxGamesPerPlayer,
    groupMatchmakingStrategies: groupMatchmakingStrategies,
    groupMatchmakingRatings: groupMatchmakingRatings,
    swissFirstRoundMode: swissFirstRoundMode,
    swissFirstRoundSeed: swissFirstRoundSeed,
    swissFirstRoundAlgorithmVersion: swissFirstRoundAlgorithmVersion,
    groupTieBreakers: groupTieBreakers,
    allowGroupTieBreakDeciders: allowGroupTieBreakDeciders,
    tieBreakGameFormat: tieBreakGameFormat,
    groupDrawOnStart: groupDrawOnStart,
    groupSlotOrder: groupSlotOrder,
    groupDrawCompleted: groupDrawCompleted,
    groupAssignmentMode: groupAssignmentMode,
    knockoutParticipantCount: knockoutParticipantCount,
    knockoutAdvancingCount: knockoutAdvancingCount,
    knockoutBracketSize: knockoutBracketSize ?? this.knockoutBracketSize,
    knockoutByeCount: knockoutByeCount,
    knockoutSlotOrder: knockoutSlotOrder,
    knockoutSeedingMode: knockoutSeedingMode,
    knockoutDrawOnStart: knockoutDrawOnStart,
    generalTieResolutionMode:
        generalTieResolutionMode ?? this.generalTieResolutionMode,
    qualifiersByGroup: qualifiersByGroup,
    fixedQualifiersByGroup: fixedQualifiersByGroup,
    extraQualifierRank: extraQualifierRank,
    extraQualifierCount: extraQualifierCount,
    qualificationAutoAdjust: qualificationAutoAdjust,
    qualificationAdvancementPolicy: qualificationAdvancementPolicy,
    qualifiedParticipantCount: qualifiedParticipantCount,
    qualificationSummary: qualificationSummary,
    qualificationPlaceStatuses: qualificationPlaceStatuses,
    gameFormat: gameFormat,
  );
}

String? knockoutBracketFormatDescription(TournamentStage stage) {
  final participants = stage.knockoutParticipantCount;
  final size = stage.knockoutBracketSize;
  if (participants == null || participants < 2 || size == null) return null;
  if (stage.type == 'qualification_playoff') {
    final winners = stage.knockoutAdvancingCount ?? 0;
    return 'Qualifikations-Playoffs: ${participants - winners} Spiele um '
        '$winners Plätze, ${stage.knockoutByeCount} Freilose.';
  }
  final options = TournamentStage.knockoutBracketSizeOptions(participants);
  if (options.length < 2) return null;
  if (size < participants) {
    final qualifyingMatches = participants - size;
    final directEntries = participants - 2 * qualifyingMatches;
    return 'Top $size nach Qualifikationsrunde: $qualifyingMatches Spiele, '
        '$directEntries direkte Einzüge ins Hauptfeld.';
  }
  return 'Top $size mit ${size - participants} Freilosen in der ersten Runde.';
}

/// Das tatsächlich gespielte Format einer Phase. Es ist bewusst unabhängig
/// von der Planungs-Schätzung gespeichert, damit es später in der Übersicht
/// und bei Ergebnissen zuverlässig angezeigt werden kann.
class TournamentGameFormat {
  static final List<int> supportedDrawLegs = List.unmodifiable(
    List.generate(50, (i) => 2 + i * 2),
  );
  bool get allowsDraws => bestOfSets == 1 && bestOfLegs.isEven;
  int get maximumLegsPerMatch => bestOfLegs * bestOfSets;
  static final List<int> supportedBestOfLegs = List.unmodifiable(
    List.generate(51, (index) => 1 + index * 2),
  );
  const TournamentGameFormat({
    this.gameType = 'x01',
    this.x01Score = 501,
    this.checkoutType = 'double_out',
    this.doubleIn = false,
    this.bestOfLegs = 3,
    this.bestOfSets = 1,
  });

  factory TournamentGameFormat.fromJson(Map<String, dynamic> json) {
    return TournamentGameFormat(
      gameType: json['gameType'] as String? ?? 'x01',
      x01Score: json['x01Score'] as int? ?? 501,
      checkoutType: json['checkoutType'] as String? ?? 'double_out',
      doubleIn: json['doubleIn'] as bool? ?? false,
      bestOfLegs: json['bestOfLegs'] as int? ?? 3,
      bestOfSets: json['bestOfSets'] as int? ?? 1,
    );
  }

  final String gameType;
  final int x01Score;
  final String checkoutType;
  final bool doubleIn;
  final int bestOfLegs;

  /// One set is the legacy leg-only format.
  final int bestOfSets;
  String get lengthLabel => bestOfSets == 1
      ? 'Best of $bestOfLegs Legs${allowsDraws ? ' · Unentschieden möglich' : ''}'
      : 'Best of $bestOfSets Sets · Best of $bestOfLegs Legs je Set';

  String get checkoutLabel => switch (checkoutType) {
    'single_out' => 'Single Out',
    'master_out' => 'Master Out',
    _ => 'Double Out',
  };

  String get label => gameType == 'cricket'
      ? 'Cricket · $lengthLabel'
      : '$x01Score ${doubleIn ? 'Double In / ' : ''}$checkoutLabel · $lengthLabel';

  Map<String, dynamic> toJson() => {
    'gameType': gameType,
    'x01Score': x01Score,
    'checkoutType': checkoutType,
    'doubleIn': doubleIn,
    'bestOfLegs': bestOfLegs,
    'bestOfSets': bestOfSets,
  };
}

class CreatedTournament {
  CreatedTournament({
    String? id,
    DateTime? createdAt,
    DateTime? updatedAt,
    required this.name,
    this.tournamentNotes = '',
    required List<TournamentPlayer> players,
    required List<TournamentStage> stages,
    required List<TournamentRunStage> runStages,
    this.leagueMatch,
    this.importedArchive,
    bool countsForRanking = true,
    List<String> rankingIds = const [],
    Map<String, int> tieBreakEloRatings = const {},
    this.activeStageIndex = 0,
    this.boardCount = 1,
    Map<int, String> directorBoardNames = const {},
    Map<int, String> directorBoardLiveUrls = const {},
    this.directorModeEnabled = false,
    this.directorSchedulingStrategy = 'group',
    this.directorPlayOrderMode = 'dynamic',
    this.directorMultiBoardAssignmentBehavior = 'mirror',
    this.fixedScheduleManuallyAdjusted = false,
    GlobalWaitlistState? directorGlobalWaitlist,
    this.showAchievementNotifications = true,
    this.showPlayerInsights = false,
    bool? soundModeEnabled,
    TournamentSettings? tournamentSettings,
    Map<String, List<int>> directorGroupBoardAssignments = const {},
    Map<String, List<SecondScreenWidgetPlacement>> secondScreenLayouts =
        const {},
    Map<String, String> secondScreenDefaultLayouts = const {},
    this.secondScreenActiveLayout,
    this.secondScreenGroupAssignment,
    this.secondScreenGroupDraw,
    this.secondScreenGroupEndReview,
    this.secondScreenTournamentInfo,
    this.syncRevision = 0,
    DateTime? tournamentDate,
    List<TournamentActivityEntry>? activityLog,
    List<QualificationDecisionRecord>? qualificationDecisionLog,
    List<PlayerWithdrawal>? withdrawals,
    Set<int>? blockedBoards,
    Map<String, List<int>>? groupBoardAssignments,
    this.startedAt,
    this.finishedAt,
    this.pausedAt,
    this.reopenedForCorrections = false,
    this.totalPausedSeconds = 0,
    this.plannedMinimumMinutes,
    this.plannedMinutes,
    this.plannedMatches,
    Map<String, num>? planningParameterSnapshot,
    this.plannedMatchEndSeconds = const [],
    Set<int>? completedStageIndexes,
    Set<String>? acknowledgedGroupEndReviews,
  }) : tournamentSettings = tournamentSettings == null
           ? TournamentSettings(
               soundModeEnabled: soundModeEnabled ?? false,
               priorityHintsEnabled: leagueMatch == null,
             )
           : soundModeEnabled == null
           ? tournamentSettings
           : tournamentSettings.copyWith(soundModeEnabled: soundModeEnabled),
       players = List<TournamentPlayer>.of(players),
       stages = List<TournamentStage>.of(stages),
       runStages = List<TournamentRunStage>.of(runStages),
       _countsForRanking = countsForRanking,
       planningParameterSnapshot = planningParameterSnapshot == null
           ? null
           : Map.unmodifiable(planningParameterSnapshot),
       id = id ?? _newTournamentId(),
       createdAt = createdAt ?? DateTime.now(),
       tournamentDate = tournamentDate == null
           ? null
           : DateTime(
               tournamentDate.year,
               tournamentDate.month,
               tournamentDate.day,
             ),
       updatedAt = updatedAt ?? DateTime.now(),
       completedStageIndexes = Set<int>.of(completedStageIndexes ?? const {}),
       acknowledgedGroupEndReviews = Set<String>.of(
         acknowledgedGroupEndReviews ?? const {},
       ),
       blockedBoards = Set<int>.of(blockedBoards ?? const {}),
       groupBoardAssignments = {
         for (final entry in (groupBoardAssignments ?? const {}).entries)
           entry.key: List<int>.unmodifiable(entry.value),
       },
       directorBoardNames = Map<int, String>.from(directorBoardNames),
       directorBoardLiveUrls = Map<int, String>.from(directorBoardLiveUrls),
       secondScreenLayouts = {
         for (final entry in secondScreenLayouts.entries)
           entry.key: List<SecondScreenWidgetPlacement>.from(entry.value),
       },
       secondScreenDefaultLayouts = Map<String, String>.from(
         secondScreenDefaultLayouts,
       ),
       directorGroupBoardAssignments = {
         for (final entry in directorGroupBoardAssignments.entries)
           entry.key: List<int>.from(entry.value),
       },
       directorGlobalWaitlist = directorGlobalWaitlist ?? GlobalWaitlistState(),
       rankingIds = List<String>.from(rankingIds.take(1)),
       tieBreakEloRatings = Map<String, int>.unmodifiable(tieBreakEloRatings),
       withdrawals = List<PlayerWithdrawal>.of(withdrawals ?? const []),
       activityLog = List<TournamentActivityEntry>.of(activityLog ?? const []),
       qualificationDecisionLog = List<QualificationDecisionRecord>.of(
         qualificationDecisionLog ?? const [],
       );

  CreatedTournament copy({String? name}) {
    final data = Map<String, dynamic>.from(toJson());
    data.remove('id');
    data.remove('createdAt');
    data.remove('updatedAt');
    if (name != null) {
      data['name'] = name;
    } else {
      data['name'] = '${this.name} - Kopie';
    }
    return CreatedTournament.fromJson(data);
  }

  factory CreatedTournament.fromJson(Map<String, dynamic> json) {
    json = _assignLegacyTournamentParticipantIds(json);
    final leagueMatch = json['leagueMatch'] == null
        ? null
        : LeagueMatch.fromJson(
            Map<String, dynamic>.from(json['leagueMatch'] as Map),
          );
    final restored = CreatedTournament(
      id: json['id'] as String?,
      createdAt: _dateTimeFromJson(json['createdAt']),
      tournamentDate: _dateTimeFromJson(json['tournamentDate']),
      updatedAt: _dateTimeFromJson(json['updatedAt']),
      name: json['name'] as String? ?? 'Neues Turnier',
      tournamentNotes: json['tournamentNotes'] as String? ?? '',
      players: _mapListFromJson(json['players'], TournamentPlayer.fromJson),
      stages: _mapListFromJson(json['stages'], TournamentStage.fromJson),
      runStages: _runStageListFromJson(json['runStages']),
      leagueMatch: leagueMatch,
      importedArchive: json['importedArchive'] == null
          ? null
          : ImportedTournamentArchive.fromJson(
              Map<String, dynamic>.from(json['importedArchive'] as Map),
            ),
      countsForRanking: json['countsForRanking'] as bool? ?? true,
      rankingIds: List<String>.unmodifiable(
        (json['rankingIds'] as List? ?? const []).cast<String>(),
      ),
      tieBreakEloRatings: {
        for (final entry in (json['tieBreakEloRatings'] as Map? ?? {}).entries)
          if (entry.key is String && entry.value is int)
            entry.key as String: entry.value as int,
      },
      activeStageIndex: json['activeStageIndex'] as int? ?? 0,
      boardCount: (json['boardCount'] as int? ?? 1).clamp(1, 64),
      directorBoardNames: {
        for (final entry in (json['directorBoardNames'] as Map? ?? {}).entries)
          if (int.tryParse(entry.key.toString()) case final board?)
            if (board >= 1 && board <= 64 && entry.value is String)
              board: entry.value as String,
      },
      directorBoardLiveUrls: {
        for (final entry
            in (json['directorBoardLiveUrls'] as Map? ?? {}).entries)
          if (int.tryParse(entry.key.toString()) case final board?)
            if (board >= 1 && board <= 64 && entry.value is String)
              board: entry.value as String,
      },
      directorModeEnabled: json['directorModeEnabled'] as bool? ?? false,
      directorSchedulingStrategy: _directorSchedulingStrategyFromJson(
        json['directorSchedulingStrategy'],
        _directorPlayOrderModeFromJson(json['directorPlayOrderMode']),
      ),
      directorPlayOrderMode: _directorPlayOrderModeFromJson(
        json['directorPlayOrderMode'],
      ),
      directorMultiBoardAssignmentBehavior:
          _directorMultiBoardAssignmentBehaviorFromJson(
            json['directorMultiBoardAssignmentBehavior'],
          ),
      fixedScheduleManuallyAdjusted:
          json['fixedScheduleManuallyAdjusted'] as bool? ?? false,
      directorGlobalWaitlist: GlobalWaitlistState.fromJson(
        json['directorGlobalWaitlist'],
      ),
      showAchievementNotifications:
          json['showAchievementNotifications'] as bool? ?? true,
      showPlayerInsights: json['showPlayerInsights'] as bool? ?? false,
      soundModeEnabled: json['soundModeEnabled'] as bool?,
      tournamentSettings: json['tournamentSettings'] is Map
          ? TournamentSettings.fromJson(
              Map<String, dynamic>.from(json['tournamentSettings'] as Map),
              defaultPriorityHintsEnabled: leagueMatch == null,
              disableLegacyPriorityHints: leagueMatch != null,
            )
          : null,
      directorGroupBoardAssignments: {
        for (final entry
            in (json['directorGroupBoardAssignments'] as Map? ?? {}).entries)
          if (entry.key is String && entry.value is List)
            entry.key as String:
                (entry.value as List)
                    .whereType<int>()
                    .where((board) => board >= 1 && board <= 64)
                    .toSet()
                    .toList()
                  ..sort(),
      },
      secondScreenLayouts: {
        for (final entry in (json['secondScreenLayouts'] as Map? ?? {}).entries)
          if (entry.key is String && entry.value is List)
            entry.key as String: [
              for (final item in entry.value as List)
                if (item is Map<String, dynamic>)
                  SecondScreenWidgetPlacement.fromJson(item),
            ],
      },
      secondScreenDefaultLayouts: {
        for (final entry
            in (json['secondScreenDefaultLayouts'] as Map? ?? {}).entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
      },
      secondScreenActiveLayout: json['secondScreenActiveLayout'] as String?,
      secondScreenGroupAssignment: SecondScreenGroupAssignmentRequest.fromJson(
        json['secondScreenGroupAssignment'],
      ),
      secondScreenGroupDraw: SecondScreenGroupDrawRequest.fromJson(
        json['secondScreenGroupDraw'],
      ),
      secondScreenGroupEndReview: SecondScreenGroupEndReviewRequest.fromJson(
        json['secondScreenGroupEndReview'],
      ),
      secondScreenTournamentInfo: SecondScreenTournamentInfoRequest.fromJson(
        json['secondScreenTournamentInfo'],
      ),
      syncRevision: json['syncRevision'] as int? ?? 0,
      activityLog: [
        for (final item in json['activityLog'] as List? ?? const [])
          if (item is Map<String, dynamic>)
            TournamentActivityEntry.fromJson(item),
      ],
      qualificationDecisionLog: [
        for (final item
            in json['qualificationDecisionLog'] as List? ?? const [])
          if (item is Map<String, dynamic>)
            QualificationDecisionRecord.fromJson(item),
      ],
      withdrawals: _mapListFromJson(
        json['withdrawals'],
        PlayerWithdrawal.fromJson,
      ),
      blockedBoards: _intListFromJson(
        json['blockedBoards'],
      ).where((b) => b >= 1 && b <= 64).toSet(),
      groupBoardAssignments: json['groupBoardAssignments'] is Map
          ? (json['groupBoardAssignments'] as Map).map(
              (key, value) => MapEntry(
                key.toString(),
                _intListFromJson(
                  value,
                ).where((board) => board >= 1 && board <= 64).toList(),
              ),
            )
          : const {},
      startedAt: _dateTimeFromJson(json['startedAt']),
      finishedAt: _dateTimeFromJson(json['finishedAt']),
      pausedAt: _dateTimeFromJson(json['pausedAt']),
      reopenedForCorrections: json['reopenedForCorrections'] as bool? ?? false,
      totalPausedSeconds: json['totalPausedSeconds'] as int? ?? 0,
      plannedMinimumMinutes: json['plannedMinimumMinutes'] as int?,
      plannedMinutes: json['plannedMinutes'] as int?,
      plannedMatches: json['plannedMatches'] as int?,
      planningParameterSnapshot: json['planningParameterSnapshot'] is Map
          ? _stringNumMapFromJson(json['planningParameterSnapshot'])
          : null,
      plannedMatchEndSeconds: _intListFromJson(json['plannedMatchEndSeconds']),
      completedStageIndexes: _intListFromJson(
        json['completedStageIndexes'],
      ).toSet(),
      acknowledgedGroupEndReviews: _stringListFromJson(
        json['acknowledgedGroupEndReviews'],
      ).toSet(),
    );
    restored._normalizePersistedMatchResults();
    return restored;
  }

  void _normalizePersistedMatchResults() {
    for (var stageIndex = 0; stageIndex < runStages.length; stageIndex++) {
      if (stageIndex >= stages.length) break;
      final runStage = runStages[stageIndex];
      final matches = switch (runStage) {
        GroupTournamentRunStage(:final groups) => groups.expand(
          (group) => group.matches,
        ),
        KnockoutTournamentRunStage(:final matches) => matches,
        _ => const <GroupMatch>[],
      };
      for (final match in matches) {
        if (match.isAnnulled) continue;
        final winnerRequired =
            !match.isKratzer &&
            (match.isDecider ||
                runStage is KnockoutTournamentRunStage ||
                runStage is GroupTournamentRunStage &&
                    runStage.groups.any(
                      (group) =>
                          const {
                            'mini_knockout',
                            'double_knockout',
                            'triple_knockout',
                          }.contains(group.playType) &&
                          group.matches.contains(match),
                    ));
        final format = match.isDecider && runStage is GroupTournamentRunStage
            ? runStage.tieBreakGameFormat
            : stages[stageIndex].gameFormat;
        if (match.matchOutcome == MatchOutcome.abandoned) continue;
        if (match.matchOutcome == MatchOutcome.voided) {
          if (MatchResultPolicy.validateCompletedMatch(
                match: match,
                format: format,
                winnerRequired: winnerRequired,
              ) !=
              null) {
            match.matchOutcome = MatchOutcome.abandoned;
          }
          continue;
        }
        if (match.matchOutcome == MatchOutcome.walkover ||
            match.matchOutcome == MatchOutcome.forfeit ||
            match.matchOutcome == MatchOutcome.disqualified) {
          if (MatchResultPolicy.validateCompletedMatch(
                match: match,
                format: format,
                winnerRequired: winnerRequired,
              ) !=
              null) {
            match
              ..matchOutcome = MatchOutcome.abandoned
              ..outcomeWinnerParticipantId = null;
          }
          continue;
        }
        if (!match.hasScore) continue;
        if (winnerRequired && match.winner == null) {
          match.matchOutcome = MatchOutcome.abandoned;
        } else if (match.winner == null) {
          match.matchOutcome = MatchOutcome.draw;
        }
        final policyError = MatchResultPolicy.validateCompletedMatch(
          match: match,
          // Imported historical scores may not carry their original format.
          // The importer validates their winner/outcome; do not reinterpret
          // their leg totals using the current local default.
          format: importedArchive == null ? format : null,
          winnerRequired: winnerRequired,
        );
        if (policyError != null) {
          match
            ..matchOutcome = MatchOutcome.abandoned
            ..outcomeWinnerParticipantId = null;
        }
      }
    }
  }

  final String id;
  String name;
  final DateTime createdAt;
  DateTime? tournamentDate;
  DateTime updatedAt;
  List<TournamentPlayer> players;
  List<TournamentStage> stages;
  List<TournamentRunStage> runStages;
  final LeagueMatch? leagueMatch;
  final ImportedTournamentArchive? importedArchive;
  bool _countsForRanking;
  bool get isKratzerTournament =>
      stages.any((stage) => stage.type == 'kratzer');
  bool get countsForRanking =>
      leagueMatch == null && !isKratzerTournament && _countsForRanking;
  set countsForRanking(bool value) => _countsForRanking = value;
  String tournamentNotes;
  List<String> rankingIds;
  Map<String, int> tieBreakEloRatings;
  int activeStageIndex;
  int boardCount;
  final Map<int, String> directorBoardNames;
  final Map<int, String> directorBoardLiveUrls;
  bool directorModeEnabled;
  String directorSchedulingStrategy;
  String directorPlayOrderMode;
  String directorMultiBoardAssignmentBehavior;
  bool fixedScheduleManuallyAdjusted;
  GlobalWaitlistState directorGlobalWaitlist;
  bool showAchievementNotifications;
  bool showPlayerInsights;
  TournamentSettings tournamentSettings;
  bool get soundModeEnabled => tournamentSettings.soundModeEnabled;
  set soundModeEnabled(bool value) {
    tournamentSettings = tournamentSettings.copyWith(soundModeEnabled: value);
  }

  final Map<String, List<int>> directorGroupBoardAssignments;
  final Map<String, List<SecondScreenWidgetPlacement>> secondScreenLayouts;
  final Map<String, String> secondScreenDefaultLayouts;
  String? secondScreenActiveLayout;
  SecondScreenGroupAssignmentRequest? secondScreenGroupAssignment;
  SecondScreenGroupDrawRequest? secondScreenGroupDraw;
  SecondScreenGroupEndReviewRequest? secondScreenGroupEndReview;
  SecondScreenTournamentInfoRequest? secondScreenTournamentInfo;
  int syncRevision;
  final List<PlayerWithdrawal> withdrawals;
  final List<TournamentActivityEntry> activityLog;
  final List<QualificationDecisionRecord> qualificationDecisionLog;
  final Set<int> blockedBoards;
  final Map<String, List<int>> groupBoardAssignments;
  DateTime? startedAt, finishedAt, pausedAt;
  bool reopenedForCorrections;
  int totalPausedSeconds;
  bool get isClockPaused => pausedAt != null;
  DateTime get effectiveDate => tournamentDate ?? startedAt ?? createdAt;

  void addActivity(String type, String message, {DateTime? timestamp}) {
    activityLog.add(
      TournamentActivityEntry(
        type: type,
        message: message,
        timestamp: timestamp ?? DateTime.now(),
      ),
    );
  }

  int? plannedMinimumMinutes;
  int? plannedMinutes, plannedMatches;
  final Map<String, num>? planningParameterSnapshot;
  List<int> plannedMatchEndSeconds;
  final Set<int> completedStageIndexes;
  final Set<String> acknowledgedGroupEndReviews;

  String boardDisplayName(int board) {
    final name = directorBoardNames[board]?.trim();
    return name == null || name.isEmpty ? 'Board $board' : name;
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      if (withdrawals.isNotEmpty)
        'withdrawals': withdrawals.map((w) => w.toJson()).toList(),
      'name': name,
      if (tournamentNotes.isNotEmpty) 'tournamentNotes': tournamentNotes,
      'createdAt': createdAt.toUtc().toIso8601String(),
      if (tournamentDate != null)
        'tournamentDate': DateTime(
          tournamentDate!.year,
          tournamentDate!.month,
          tournamentDate!.day,
        ).toIso8601String(),
      if (activityLog.isNotEmpty)
        'activityLog': activityLog.map((entry) => entry.toJson()).toList(),
      if (qualificationDecisionLog.isNotEmpty)
        'qualificationDecisionLog': qualificationDecisionLog
            .map((entry) => entry.toJson())
            .toList(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
      'players': players.map((player) => player.toJson()).toList(),
      'stages': stages.map((stage) => stage.toJson()).toList(),
      'runStages': runStages.map(_runStageToJson).toList(),
      if (leagueMatch != null) 'leagueMatch': leagueMatch!.toJson(),
      if (importedArchive != null) 'importedArchive': importedArchive!.toJson(),
      if (!countsForRanking) 'countsForRanking': false,
      if (rankingIds.isNotEmpty) 'rankingIds': rankingIds,
      if (tieBreakEloRatings.isNotEmpty)
        'tieBreakEloRatings': tieBreakEloRatings,
      'activeStageIndex': activeStageIndex,
      'boardCount': boardCount,
      if (directorBoardNames.isNotEmpty)
        'directorBoardNames': {
          for (final entry in directorBoardNames.entries)
            if (entry.value.trim().isNotEmpty)
              entry.key.toString(): entry.value.trim(),
        },
      if (directorBoardLiveUrls.isNotEmpty)
        'directorBoardLiveUrls': {
          for (final entry in directorBoardLiveUrls.entries)
            if (entry.value.trim().isNotEmpty)
              entry.key.toString(): entry.value.trim(),
        },
      if (directorModeEnabled) 'directorModeEnabled': true,
      if (directorSchedulingStrategy != 'group')
        'directorSchedulingStrategy': directorSchedulingStrategy,
      if (directorPlayOrderMode != 'dynamic')
        'directorPlayOrderMode': directorPlayOrderMode,
      'directorMultiBoardAssignmentBehavior':
          directorMultiBoardAssignmentBehavior,
      if (fixedScheduleManuallyAdjusted) 'fixedScheduleManuallyAdjusted': true,
      if (directorGlobalWaitlist.hasPersistedData)
        'directorGlobalWaitlist': directorGlobalWaitlist.toJson(),
      if (!showAchievementNotifications) 'showAchievementNotifications': false,
      if (showPlayerInsights) 'showPlayerInsights': true,
      'soundModeEnabled': soundModeEnabled,
      'tournamentSettings': tournamentSettings.toJson(),
      if (directorGroupBoardAssignments.isNotEmpty)
        'directorGroupBoardAssignments': {
          for (final entry in directorGroupBoardAssignments.entries)
            entry.key: entry.value.toSet().toList()..sort(),
        },
      if (secondScreenLayouts.isNotEmpty)
        'secondScreenLayouts': {
          for (final entry in secondScreenLayouts.entries)
            entry.key: entry.value
                .map((placement) => placement.toJson())
                .toList(),
        },
      if (secondScreenDefaultLayouts.isNotEmpty)
        'secondScreenDefaultLayouts': secondScreenDefaultLayouts,
      if (secondScreenActiveLayout != null)
        'secondScreenActiveLayout': secondScreenActiveLayout,
      if (secondScreenGroupAssignment != null)
        'secondScreenGroupAssignment': secondScreenGroupAssignment!.toJson(),
      if (secondScreenGroupDraw != null)
        'secondScreenGroupDraw': secondScreenGroupDraw!.toJson(),
      if (secondScreenGroupEndReview != null)
        'secondScreenGroupEndReview': secondScreenGroupEndReview!.toJson(),
      if (secondScreenTournamentInfo != null)
        'secondScreenTournamentInfo': secondScreenTournamentInfo!.toJson(),
      if (syncRevision != 0) 'syncRevision': syncRevision,
      if (blockedBoards.isNotEmpty)
        'blockedBoards': blockedBoards.toList()..sort(),
      if (groupBoardAssignments.isNotEmpty)
        'groupBoardAssignments': {
          for (final entry in groupBoardAssignments.entries)
            entry.key: entry.value.toList()..sort(),
        },
      'startedAt': startedAt?.toUtc().toIso8601String(),
      'finishedAt': finishedAt?.toUtc().toIso8601String(),
      if (pausedAt != null) 'pausedAt': pausedAt?.toUtc().toIso8601String(),
      if (reopenedForCorrections) 'reopenedForCorrections': true,
      if (totalPausedSeconds > 0) 'totalPausedSeconds': totalPausedSeconds,
      if (plannedMinimumMinutes != null)
        'plannedMinimumMinutes': plannedMinimumMinutes,
      'plannedMinutes': plannedMinutes,
      'plannedMatches': plannedMatches,
      if (planningParameterSnapshot != null)
        'planningParameterSnapshot': planningParameterSnapshot,
      'plannedMatchEndSeconds': plannedMatchEndSeconds,
      'completedStageIndexes': completedStageIndexes.toList()..sort(),
      'acknowledgedGroupEndReviews': acknowledgedGroupEndReviews.toList()
        ..sort(),
    };
  }
}

abstract class TournamentRunStage {
  const TournamentRunStage({required this.name});

  final String name;
}

class GroupTournamentRunStage extends TournamentRunStage {
  const GroupTournamentRunStage({
    required super.name,
    required this.groupPlayType,
    required this.groups,
    required this.qualificationPlan,
    required this.tieBreakers,
    this.allowTieBreakDeciders = false,
    this.tieResolutionMode,
    this.tieDeciderMode = 'round_robin',
    this.tieBreakGameFormat = const TournamentGameFormat(bestOfLegs: 1),
  });

  final String groupPlayType;
  final List<TournamentGroup> groups;
  final QualificationPlan? qualificationPlan;
  final List<String> tieBreakers;
  final bool allowTieBreakDeciders;
  final String? tieResolutionMode;
  final String tieDeciderMode;
  final TournamentGameFormat tieBreakGameFormat;

  Map<String, dynamic> toJson() {
    return {
      'kind': 'groups',
      'name': name,
      'groupPlayType': groupPlayType,
      'groups': groups.map((group) => group.toJson()).toList(),
      'qualificationPlan': qualificationPlan?.toJson(),
      'tieBreakers': tieBreakers,
      'tieBreakerConfigVersion': 2,
      'allowTieBreakDeciders': allowTieBreakDeciders,
      if (tieResolutionMode != null) 'tieResolutionMode': tieResolutionMode,
      'tieDeciderMode': tieDeciderMode,
      'tieBreakGameFormat': tieBreakGameFormat.toJson(),
    };
  }
}

class KnockoutTournamentRunStage extends TournamentRunStage {
  const KnockoutTournamentRunStage({
    required super.name,
    required this.rounds,
    this.placementMatches = const [],
    this.administrativeMatches = const [],
    this.eliminationLossLimit = 1,
    this.finalEndsTournament = false,
    this.isKratzer = false,
    this.isQualificationPlayoff = false,
    this.qualificationPlayoffQualifiedPlayers = const [],
    this.kratzerPlayersPerBoard,
    this.kratzerPreferSameScratchCount = false,
    this.kratzerPlayUntilElimination = false,
    this.kratzerAvoidRepeatedEncounters = true,
    this.kratzerLifeDisplayStyle = KratzerLifeDisplayStyle.minimalist,
    this.kratzerTieBehavior = KratzerTieBehavior.allPlayersWithHighestScore,
    this.kratzerBonusLifeFor180 = false,
    this.kratzerBonusLifeForHighFinish = false,
    this.kratzerHandicapsEnabled = false,
    this.kratzerHandicaps = const [],
    this.kratzerHandicapAssignments = const {},
    this.participants = const [],
  });

  final List<List<GroupMatch>> rounds;
  final List<GroupMatch> placementMatches;
  final List<GroupMatch> administrativeMatches;
  final int eliminationLossLimit;
  final bool finalEndsTournament;
  final bool isKratzer;
  final bool isQualificationPlayoff;
  final List<TournamentPlayer> qualificationPlayoffQualifiedPlayers;
  final int? kratzerPlayersPerBoard;
  final bool kratzerPreferSameScratchCount;
  final bool kratzerPlayUntilElimination;
  final bool kratzerAvoidRepeatedEncounters;
  final KratzerLifeDisplayStyle kratzerLifeDisplayStyle;
  final KratzerTieBehavior kratzerTieBehavior;
  final bool kratzerBonusLifeFor180;
  final bool kratzerBonusLifeForHighFinish;
  final bool kratzerHandicapsEnabled;
  final List<String> kratzerHandicaps;
  final Map<int, String> kratzerHandicapAssignments;
  final List<TournamentPlayer> participants;

  List<GroupMatch> get matches => [
    for (final round in rounds) ...round,
    ...placementMatches,
    ...administrativeMatches,
  ];

  int scratchesFor(TournamentPlayer player) =>
      player.kratzerStartingScratches +
      matches.fold<int>(
        0,
        (total, match) =>
            total +
            (match.manualScratchAdjustment != 0
                ? match.scratchEligiblePlayers.contains(player)
                      ? match.manualScratchAdjustment
                      : 0
                : match.kratzerLifeChanges.isNotEmpty
                ? match.kratzerLifeChanges
                      .where((change) => change.player == player)
                      .fold<int>(0, (sum, change) => sum + change.amount)
                : match.scratchedPlayer == player
                ? 1
                : 0),
      );

  int bonusLivesFor(TournamentPlayer player) => matches
      .expand((match) => match.kratzerBonusLives)
      .where((bonus) => bonus.player == player)
      .length;

  int livesRemainingFor(TournamentPlayer player) {
    final remaining =
        eliminationLossLimit - scratchesFor(player) + bonusLivesFor(player);
    return remaining < 0 ? 0 : remaining;
  }

  Map<String, dynamic> toJson() {
    return {
      'kind': 'single_knockout',
      'name': name,
      'rounds': rounds
          .map((round) => round.map((match) => match.toJson()).toList())
          .toList(),
      'placementMatches': placementMatches
          .map((match) => match.toJson())
          .toList(),
      if (administrativeMatches.isNotEmpty)
        'administrativeMatches': administrativeMatches
            .map((match) => match.toJson())
            .toList(),
      'eliminationLossLimit': eliminationLossLimit,
      'finalEndsTournament': finalEndsTournament,
      if (isKratzer) 'isKratzer': true,
      if (isQualificationPlayoff) ...{
        'isQualificationPlayoff': true,
        'qualificationPlayoffQualifiedPlayers':
            qualificationPlayoffQualifiedPlayers
                .map((player) => player.toJson())
                .toList(),
      },
      if (kratzerPlayersPerBoard != null)
        'kratzerPlayersPerBoard': kratzerPlayersPerBoard,
      if (isKratzer) ...{
        'kratzerPreferSameScratchCount': kratzerPreferSameScratchCount,
        'kratzerPlayUntilElimination': kratzerPlayUntilElimination,
        'kratzerAvoidRepeatedEncounters': kratzerAvoidRepeatedEncounters,
        'kratzerLifeDisplayStyle': kratzerLifeDisplayStyle.name,
        'kratzerTieBehavior': kratzerTieBehavior.name,
        'kratzerBonusLifeFor180': kratzerBonusLifeFor180,
        'kratzerBonusLifeForHighFinish': kratzerBonusLifeForHighFinish,
        if (kratzerHandicapsEnabled || kratzerHandicaps.isNotEmpty)
          'kratzerHandicapsEnabled': kratzerHandicapsEnabled,
        if (kratzerHandicaps.isNotEmpty) 'kratzerHandicaps': kratzerHandicaps,
        if (kratzerHandicapAssignments.isNotEmpty)
          'kratzerHandicapAssignments': {
            for (final entry in kratzerHandicapAssignments.entries)
              entry.key.toString(): entry.value,
          },
      },
      if (participants.isNotEmpty)
        'participants': participants.map((player) => player.toJson()).toList(),
    };
  }
}

class TournamentGroup {
  TournamentGroup({
    required this.name,
    required this.playType,
    required this.players,
    required this.matches,
    this.knockoutRounds = const [],
    this.placementMatches = const [],
    this.eliminationLossLimit = 1,
    this.finalEndsTournament = false,
    this.tieResolutionSeed = 0,
    this.tieResolutionMode,
    this.tieManualOrder = const [],
  });

  final String name;
  final String playType;
  final List<TournamentPlayer> players;
  final List<GroupMatch> matches;
  final List<List<GroupMatch>> knockoutRounds;
  final List<GroupMatch> placementMatches;
  final int eliminationLossLimit;
  final bool finalEndsTournament;
  int tieResolutionSeed;
  String? tieResolutionMode;
  List<String> tieManualOrder;

  factory TournamentGroup.fromJson(Map<String, dynamic> json) {
    final storedMatches = _mapListFromJson(
      json['matches'],
      GroupMatch.fromJson,
    );
    final storedMatchesByKey = <String, GroupMatch>{};
    for (final match in storedMatches) {
      storedMatchesByKey.putIfAbsent(jsonEncode(match.toJson()), () => match);
    }
    GroupMatch restoreMatchReference(GroupMatch match) =>
        storedMatchesByKey[jsonEncode(match.toJson())] ?? match;
    final rounds = _matchRoundsFromJson(
      json['knockoutRounds'],
    ).map((round) => round.map(restoreMatchReference).toList()).toList();
    final placements = _mapListFromJson(
      json['placementMatches'],
      GroupMatch.fromJson,
    ).map(restoreMatchReference).toList();
    final matches = <GroupMatch>[];
    final seenMatches = <GroupMatch>{};
    void addMatch(GroupMatch match) {
      if (seenMatches.add(match)) matches.add(match);
    }

    for (final match in storedMatches) {
      addMatch(match);
    }
    for (final match in rounds.expand((round) => round)) {
      addMatch(match);
    }
    for (final match in placements) {
      addMatch(match);
    }
    return TournamentGroup(
      name: json['name'] as String? ?? '',
      playType: json['playType'] as String? ?? 'round_robin',
      players: _mapListFromJson(json['players'], TournamentPlayer.fromJson),
      matches: matches,
      knockoutRounds: rounds,
      placementMatches: placements,
      eliminationLossLimit: json['eliminationLossLimit'] as int? ?? 1,
      finalEndsTournament: json['finalEndsTournament'] as bool? ?? false,
      tieResolutionSeed: json['tieResolutionSeed'] as int? ?? 0,
      tieResolutionMode: json['tieResolutionMode'] as String?,
      tieManualOrder: _stringListFromJson(json['tieManualOrder']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'playType': playType,
      'players': players.map((player) => player.toJson()).toList(),
      'matches': matches.map((match) => match.toJson()).toList(),
      'knockoutRounds': knockoutRounds
          .map((round) => round.map((match) => match.toJson()).toList())
          .toList(),
      'placementMatches': placementMatches
          .map((match) => match.toJson())
          .toList(),
      'eliminationLossLimit': eliminationLossLimit,
      'finalEndsTournament': finalEndsTournament,
      if (tieResolutionSeed != 0) 'tieResolutionSeed': tieResolutionSeed,
      if (tieResolutionMode != null) 'tieResolutionMode': tieResolutionMode,
      if (tieManualOrder.isNotEmpty) 'tieManualOrder': tieManualOrder,
    };
  }
}

enum KratzerBonusLifeType { score180, highFinish }

class KratzerBonusLife {
  const KratzerBonusLife({required this.player, required this.type});

  factory KratzerBonusLife.fromJson(Map<String, dynamic> json) {
    final type = switch (json['type']) {
      'score180' => KratzerBonusLifeType.score180,
      'highFinish' => KratzerBonusLifeType.highFinish,
      _ => throw const FormatException('Ungültiger Kratzer-Bonusleben-Typ'),
    };
    final player = _playerFromJson(json['player']);
    if (player == null) {
      throw const FormatException('Teilnehmer für Kratzer-Bonusleben fehlt');
    }
    return KratzerBonusLife(player: player, type: type);
  }

  final TournamentPlayer player;
  final KratzerBonusLifeType type;

  Map<String, dynamic> toJson() => {
    'player': player.toJson(),
    'type': type.name,
  };
}

class KratzerLifeChange {
  const KratzerLifeChange({required this.player, required this.amount});

  factory KratzerLifeChange.fromJson(Map<String, dynamic> json) =>
      KratzerLifeChange(
        player: TournamentPlayer.fromJson(
          Map<String, dynamic>.from(json['player'] as Map),
        ),
        amount: json['amount'] as int? ?? 0,
      );

  final TournamentPlayer player;
  final int amount;

  Map<String, dynamic> toJson() => {
    'player': player.toJson(),
    'amount': amount,
  };
}

/// A result's operational status is distinct from its optional score.
///
/// `regular` covers scored matches (including a score-derived draw). A
/// `walkover` or `forfeit` may carry a winner without a played-leg score.
/// `abandoned` remains unresolved until replayed; `voided` is resolved but
/// contributes no result to standings.
enum MatchOutcome {
  regular,
  draw,
  walkover,
  forfeit,
  disqualified,
  sharedDecider,
  abandoned,
  voided,
}

class GroupMatch {
  GroupMatch({
    this.homePlayer,
    this.awayPlayer,
    this.players = const [],
    this.scratchedPlayer,
    this.scratchEligiblePlayers = const [],
    this.isKratzer = false,
    required this.round,
    this.homeLegs,
    this.awayLegs,
    this.homeSets,
    this.awaySets,
    this.matchOutcome = MatchOutcome.regular,
    this.outcomeWinnerParticipantId,
    this.outcomeReason,
    this.allowsBye = false,
    this.placementKey,
    this.placementRank,
    this.label,
    this.isAnnulled = false,
    this.isDecider = false,
    this.boardNumber,
    this.startedAt,
    this.finishedAt,
    this.startedPlayers,
    this.withdrawalSignature,
    this.withdrawalIgnored = false,
    this.withdrawalHadResult = false,
    this.withdrawalSnapshot,
    this.bestPerformances = const [],
    List<TournamentAchievementNotice>? achievementNotifications,
    this.kratzerBonusLives = const [],
    this.kratzerLifeChanges = const [],
    this.manualScratchAdjustment = 0,
    this.fixedScheduleOrder,
  }) : achievementNotifications = List<TournamentAchievementNotice>.of(
         achievementNotifications ?? const [],
       );

  factory GroupMatch.fromJson(Map<String, dynamic> json) {
    return GroupMatch(
      homePlayer: _playerFromJson(json['homePlayer']),
      awayPlayer: _playerFromJson(json['awayPlayer']),
      players: _mapListFromJson(json['players'], TournamentPlayer.fromJson),
      scratchedPlayer: _playerFromJson(json['scratchedPlayer']),
      scratchEligiblePlayers: _mapListFromJson(
        json['scratchEligiblePlayers'],
        TournamentPlayer.fromJson,
      ),
      isKratzer: json['isKratzer'] == true,
      round: json['round'] as int? ?? 1,
      homeLegs: json['homeLegs'] as int?,
      awayLegs: json['awayLegs'] as int?,
      homeSets: json['homeSets'] as int?,
      awaySets: json['awaySets'] as int?,
      matchOutcome: _matchOutcomeFromJson(json['matchOutcome']),
      outcomeWinnerParticipantId: json['outcomeWinnerParticipantId'] as String?,
      outcomeReason: json['outcomeReason'] as String?,
      allowsBye: json['allowsBye'] as bool? ?? false,
      placementKey: json['placementKey'] as String?,
      placementRank: json['placementRank'] as int?,
      label: json['label'] as String?,
      isAnnulled: json['isAnnulled'] as bool? ?? false,
      isDecider: json['isDecider'] as bool? ?? false,
      boardNumber: json['boardNumber'] as int?,
      startedAt: _dateTimeFromJson(json['startedAt']),
      finishedAt: _dateTimeFromJson(json['finishedAt']),
      startedPlayers: json['startedPlayers'] as String?,
      withdrawalSignature: json['withdrawalSignature'] as String?,
      withdrawalIgnored: json['withdrawalIgnored'] == true,
      withdrawalHadResult: json['withdrawalHadResult'] == true,
      withdrawalSnapshot: json['withdrawalSnapshot'] is Map
          ? Map<String, dynamic>.from(json['withdrawalSnapshot'] as Map)
          : null,
      bestPerformances: (json['bestPerformances'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) => BestPerformance.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(),
      achievementNotifications:
          (json['achievementNotifications'] as List? ?? const [])
              .whereType<Map>()
              .map(
                (item) => TournamentAchievementNotice.fromJson(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList(),
      kratzerBonusLives: _mapListFromJson(
        json['kratzerBonusLives'],
        KratzerBonusLife.fromJson,
      ),
      kratzerLifeChanges: _mapListFromJson(
        json['kratzerLifeChanges'],
        KratzerLifeChange.fromJson,
      ),
      manualScratchAdjustment: json['manualScratchAdjustment'] as int? ?? 0,
      fixedScheduleOrder: json['fixedScheduleOrder'] as int?,
    );
  }

  TournamentPlayer? homePlayer;
  TournamentPlayer? awayPlayer;
  List<TournamentPlayer> players;
  TournamentPlayer? scratchedPlayer;
  List<TournamentPlayer> scratchEligiblePlayers;
  bool isKratzer;
  final int round;
  int? homeLegs;
  int? awayLegs;
  int? homeSets;
  int? awaySets;
  MatchOutcome matchOutcome;
  String? outcomeWinnerParticipantId;
  String? outcomeReason;
  bool get hasSetScore => homeSets != null && awaySets != null;
  int? get homeScore => hasSetScore ? homeSets : homeLegs;
  int? get awayScore => hasSetScore ? awaySets : awayLegs;
  String get scoreLabel => isKratzer
      ? manualScratchAdjustment != 0
            ? 'Manuelle Kratzerkorrektur: '
                  '${manualScratchAdjustment > 0 ? '+' : ''}$manualScratchAdjustment'
            : kratzerLifeChanges.isNotEmpty
            ? kratzerLifeChanges
                  .map(
                    (change) =>
                        '${change.player.name} '
                        '(${change.amount > 0 ? '+' : ''}${change.amount})',
                  )
                  .join(' · ')
            : scratchedPlayer == null
            ? 'Noch offen'
            : 'Kratzer: ${scratchedPlayer!.name}'
      : matchOutcome == MatchOutcome.walkover
      ? 'Walkover · ${winner?.name ?? 'Sieger unbekannt'}'
      : matchOutcome == MatchOutcome.forfeit
      ? 'Aufgabe · ${winner?.name ?? 'Sieger unbekannt'}'
      : matchOutcome == MatchOutcome.disqualified
      ? 'Disqualifiziert · ${winner?.name ?? 'Sieger unbekannt'}${outcomeReason == null || outcomeReason!.trim().isEmpty ? '' : ' · ${outcomeReason!.trim()}'}'
      : matchOutcome == MatchOutcome.sharedDecider
      ? 'Gemeinsames Stechen · ${winner?.name ?? 'Sieger unbekannt'}'
      : matchOutcome == MatchOutcome.abandoned
      ? 'Abgebrochen · Wiederholung erforderlich'
      : matchOutcome == MatchOutcome.voided
      ? 'Annulliert'
      : withdrawalIgnored
      ? 'Nicht gewertet'
      : '$homeScore:$awayScore${hasSetScore ? ' Sets' : ''}${withdrawalSignature != null && !withdrawalHadResult ? ' · kampflos' : ''}';
  bool allowsBye;
  final String? placementKey;
  final int? placementRank;
  final String? label;
  bool isAnnulled;
  final bool isDecider;
  int? boardNumber;
  DateTime? startedAt;
  DateTime? finishedAt;
  String? startedPlayers;
  String? withdrawalSignature;
  bool withdrawalIgnored;
  bool withdrawalHadResult;
  Map<String, dynamic>? withdrawalSnapshot;
  List<BestPerformance> bestPerformances;
  List<TournamentAchievementNotice> achievementNotifications;
  List<KratzerBonusLife> kratzerBonusLives;
  List<KratzerLifeChange> kratzerLifeChanges;
  int manualScratchAdjustment;
  int? fixedScheduleOrder;
  void clearOutcome() {
    matchOutcome = MatchOutcome.regular;
    outcomeWinnerParticipantId = null;
    outcomeReason = null;
  }

  void markWalkover(TournamentPlayer winner) {
    if (!hasPlayers ||
        (winner != homePlayer && winner != awayPlayer) ||
        isResolved) {
      throw StateError(
        'Walkover benötigt ein offenes Match und einen Teilnehmer als Sieger.',
      );
    }
    homeLegs = null;
    awayLegs = null;
    homeSets = null;
    awaySets = null;
    isAnnulled = false;
    matchOutcome = MatchOutcome.walkover;
    outcomeWinnerParticipantId = winner.tournamentIdentity;
  }

  void markForfeit(TournamentPlayer winner) {
    if (!hasPlayers ||
        (winner != homePlayer && winner != awayPlayer) ||
        isResolved) {
      throw StateError(
        'Forfeit benötigt ein offenes Match und einen Teilnehmer als Sieger.',
      );
    }
    homeLegs = null;
    awayLegs = null;
    homeSets = null;
    awaySets = null;
    isAnnulled = false;
    matchOutcome = MatchOutcome.forfeit;
    outcomeWinnerParticipantId = winner.tournamentIdentity;
  }

  void markDisqualified(TournamentPlayer remainingWinner, {String? reason}) {
    if (!hasPlayers ||
        (remainingWinner != homePlayer && remainingWinner != awayPlayer)) {
      throw ArgumentError(
        'Disqualifikation benötigt ein offenes Match und einen Matchsieger.',
      );
    }
    clearOutcome();
    homeLegs = null;
    awayLegs = null;
    homeSets = null;
    awaySets = null;
    finishedAt = finishedAt ?? DateTime.now();
    isAnnulled = false;
    matchOutcome = MatchOutcome.disqualified;
    outcomeWinnerParticipantId = remainingWinner.tournamentIdentity;
    outcomeReason = reason?.trim();
  }

  void markSharedDecider(TournamentPlayer winner) {
    if (!isDecider ||
        players.length < 2 ||
        players.length > 4 ||
        !players.contains(winner)) {
      throw ArgumentError(
        'Ein gemeinsames Stechen benötigt 2–4 Teilnehmende und einen '
        'Teilnehmer aus dem Stechen.',
      );
    }
    homeLegs = null;
    awayLegs = null;
    homeSets = null;
    awaySets = null;
    isAnnulled = false;
    matchOutcome = MatchOutcome.sharedDecider;
    outcomeWinnerParticipantId = winner.tournamentIdentity;
    finishedAt = finishedAt ?? DateTime.now();
  }

  void markAbandoned() {
    if (!hasPlayers || isResolved) {
      throw StateError('Abbruchstatus benötigt ein offenes Match.');
    }
    homeLegs = null;
    awayLegs = null;
    homeSets = null;
    awaySets = null;
    isAnnulled = false;
    matchOutcome = MatchOutcome.abandoned;
    outcomeWinnerParticipantId = null;
  }

  void markVoided() {
    if (!hasPlayers || isResolved) {
      throw StateError('Annullierung benötigt ein offenes Match.');
    }
    homeLegs = null;
    awayLegs = null;
    homeSets = null;
    awaySets = null;
    isAnnulled = false;
    matchOutcome = MatchOutcome.voided;
    outcomeWinnerParticipantId = null;
  }

  bool get countsForStatistics =>
      hasResult &&
      !isDecider &&
      !isKratzer &&
      !withdrawalIgnored &&
      manualScratchAdjustment == 0;

  bool get hasPlayers => isKratzer
      ? players.length >= 2 && players.length <= 6
      : isDecider && players.isNotEmpty
      ? players.length >= 2 && players.length <= 4
      : homePlayer != null && awayPlayer != null;
  String get participantLabel => isKratzer
      ? players.map((player) => player.name).join(' · ')
      : isDecider && players.isNotEmpty
      ? players.map((player) => player.name).join(' · ')
      : '${homePlayer?.name ?? 'Offen'} – ${awayPlayer?.name ?? 'Offen'}';
  String get participantShortLabel => isKratzer
      ? players.map((player) => player.shortDisplayName).join(' · ')
      : isDecider && players.isNotEmpty
      ? players.map((player) => player.shortDisplayName).join(' · ')
      : '${homePlayer?.shortDisplayName ?? 'Offen'} – ${awayPlayer?.shortDisplayName ?? 'Offen'}';
  bool get hasScore => isKratzer
      ? scratchedPlayer != null ||
            kratzerLifeChanges.isNotEmpty ||
            manualScratchAdjustment != 0
      : hasPlayers && homeLegs != null && awayLegs != null;
  bool get hasResult => isKratzer
      ? scratchedPlayer != null ||
            kratzerLifeChanges.isNotEmpty ||
            manualScratchAdjustment != 0
      : !isAnnulled &&
            matchOutcome != MatchOutcome.abandoned &&
            matchOutcome != MatchOutcome.voided &&
            (matchOutcome == MatchOutcome.walkover ||
                    matchOutcome == MatchOutcome.forfeit ||
                    matchOutcome == MatchOutcome.disqualified ||
                    matchOutcome == MatchOutcome.sharedDecider
                ? hasPlayers &&
                      outcomeWinnerParticipantId != null &&
                      outcomeWinnerParticipantId!.isNotEmpty &&
                      (outcomeWinnerParticipantId ==
                              homePlayer?.tournamentIdentity ||
                          outcomeWinnerParticipantId ==
                              awayPlayer?.tournamentIdentity ||
                          (matchOutcome == MatchOutcome.sharedDecider &&
                              players.any(
                                (player) =>
                                    player.tournamentIdentity ==
                                    outcomeWinnerParticipantId,
                              )))
                : matchOutcome == MatchOutcome.draw
                ? hasScore && homeScore == awayScore
                : hasScore);
  bool get hasTeamParticipant =>
      homePlayer?.isTeam == true ||
      awayPlayer?.isTeam == true ||
      players.any((player) => player.isTeam);
  bool get isResolved =>
      isAnnulled ||
      matchOutcome == MatchOutcome.voided ||
      hasResult ||
      winner != null;

  TournamentPlayer? get winner {
    if (isKratzer) return null;
    if (allowsBye && homePlayer != null && awayPlayer == null) {
      return homePlayer;
    }
    if (allowsBye && awayPlayer != null && homePlayer == null) {
      return awayPlayer;
    }
    if (matchOutcome == MatchOutcome.abandoned ||
        matchOutcome == MatchOutcome.voided ||
        isAnnulled) {
      return null;
    }
    if (matchOutcome == MatchOutcome.walkover ||
        matchOutcome == MatchOutcome.forfeit ||
        matchOutcome == MatchOutcome.disqualified ||
        matchOutcome == MatchOutcome.sharedDecider) {
      if (!hasResult) return null;
      if (outcomeWinnerParticipantId == homePlayer?.tournamentIdentity) {
        return homePlayer;
      }
      if (outcomeWinnerParticipantId == awayPlayer?.tournamentIdentity) {
        return awayPlayer;
      }
      if (matchOutcome == MatchOutcome.sharedDecider) {
        for (final player in players) {
          if (player.tournamentIdentity == outcomeWinnerParticipantId) {
            return player;
          }
        }
      }
      return null;
    }
    if (!hasResult) return null;
    if (homeScore! == awayScore!) {
      return null;
    }

    return homeScore! > awayScore! ? homePlayer : awayPlayer;
  }

  TournamentPlayer? get loser {
    if (isKratzer) return scratchedPlayer;
    final winningPlayer = winner;
    if (winningPlayer == null || !hasResult) {
      return null;
    }

    return winningPlayer == homePlayer ? awayPlayer : homePlayer;
  }

  Map<String, dynamic> toJson() {
    return {
      if (players.isNotEmpty)
        'players': players.map((player) => player.toJson()).toList(),
      if (scratchedPlayer != null) 'scratchedPlayer': scratchedPlayer!.toJson(),
      if (scratchEligiblePlayers.isNotEmpty)
        'scratchEligiblePlayers': scratchEligiblePlayers
            .map((player) => player.toJson())
            .toList(),
      if (isKratzer) 'isKratzer': true,
      'homePlayer': homePlayer?.toJson(),
      'awayPlayer': awayPlayer?.toJson(),
      'round': round,
      'homeLegs': homeLegs,
      'awayLegs': awayLegs,
      'homeSets': homeSets,
      'awaySets': awaySets,
      if (matchOutcome != MatchOutcome.regular)
        'matchOutcome': matchOutcome.name,
      if (outcomeWinnerParticipantId != null)
        'outcomeWinnerParticipantId': outcomeWinnerParticipantId,
      if (outcomeReason != null && outcomeReason!.trim().isNotEmpty)
        'outcomeReason': outcomeReason!.trim(),
      'allowsBye': allowsBye,
      'placementKey': placementKey,
      'placementRank': placementRank,
      'label': label,
      'isAnnulled': isAnnulled,
      if (withdrawalSignature != null)
        'withdrawalSignature': withdrawalSignature,
      if (withdrawalIgnored) 'withdrawalIgnored': true,
      if (withdrawalHadResult) 'withdrawalHadResult': true,
      if (withdrawalSnapshot != null) 'withdrawalSnapshot': withdrawalSnapshot,
      'isDecider': isDecider,
      'boardNumber': boardNumber,
      'startedAt': startedAt?.toUtc().toIso8601String(),
      'finishedAt': finishedAt?.toUtc().toIso8601String(),
      'startedPlayers': startedPlayers,
      'bestPerformances': bestPerformances
          .map((item) => item.toJson())
          .toList(),
      if (achievementNotifications.isNotEmpty)
        'achievementNotifications': achievementNotifications
            .map((item) => item.toJson())
            .toList(),
      if (kratzerBonusLives.isNotEmpty)
        'kratzerBonusLives': kratzerBonusLives
            .map((bonus) => bonus.toJson())
            .toList(),
      if (kratzerLifeChanges.isNotEmpty)
        'kratzerLifeChanges': kratzerLifeChanges
            .map((change) => change.toJson())
            .toList(),
      if (manualScratchAdjustment != 0)
        'manualScratchAdjustment': manualScratchAdjustment,
      if (fixedScheduleOrder != null) 'fixedScheduleOrder': fixedScheduleOrder,
    };
  }
}

class TournamentAchievementNotice {
  const TournamentAchievementNotice({
    required this.playerProfileId,
    required this.playerName,
    required this.achievementName,
    required this.explanation,
    required this.rankingName,
  });

  factory TournamentAchievementNotice.fromJson(Map<String, dynamic> json) =>
      TournamentAchievementNotice(
        playerProfileId: json['playerProfileId'] as String? ?? '',
        playerName: json['playerName'] as String? ?? '',
        achievementName: json['achievementName'] as String? ?? '',
        explanation: json['explanation'] as String? ?? '',
        rankingName: json['rankingName'] as String? ?? '',
      );

  final String playerProfileId;
  final String playerName;
  final String achievementName;
  final String explanation;
  final String rankingName;

  Map<String, dynamic> toJson() => {
    'playerProfileId': playerProfileId,
    'playerName': playerName,
    'achievementName': achievementName,
    'explanation': explanation,
    'rankingName': rankingName,
  };
}

class PlayerStanding {
  PlayerStanding(this.player);

  final TournamentPlayer player;
  int played = 0;
  int wins = 0;
  int draws = 0;
  int losses = 0;
  int legsFor = 0;
  int legsAgainst = 0;
  int points = 0;
  int? eloRating;
  int buchholz = 0;
  int medianBuchholz = 0;
  int byes = 0;

  int get legDifference => legsFor - legsAgainst;
}

class BestOfCandidate {
  const BestOfCandidate({
    required this.groupName,
    required this.groupNumber,
    required this.place,
    required this.standing,
    this.buchholz = 0,
    this.medianBuchholz = 0,
    this.tieResolutionSeed = 0,
  });

  final String groupName;
  final int groupNumber;
  final int place;
  final PlayerStanding standing;
  final int buchholz;
  final int medianBuchholz;
  final int tieResolutionSeed;
}

class QualificationPlan {
  const QualificationPlan({
    required this.totalQualifiers,
    required this.fixedPerGroup,
    required this.extraCount,
    required this.extraRank,
    required this.eligibleGroupSize,
    required this.extraGroups,
    this.fixedByGroup = const [],
    this.placeStatuses = const {},
    this.playoffWinnerCountOverride,
  });

  QualificationPlan.immutable({
    required this.totalQualifiers,
    required this.fixedPerGroup,
    required this.extraCount,
    required this.extraRank,
    required this.eligibleGroupSize,
    required List<int> extraGroups,
    List<int> fixedByGroup = const [],
    Map<String, QualificationPlaceStatus> placeStatuses = const {},
    this.playoffWinnerCountOverride,
  }) : extraGroups = List.unmodifiable(extraGroups),
       fixedByGroup = List.unmodifiable(fixedByGroup),
       placeStatuses = Map.unmodifiable(placeStatuses);

  final int totalQualifiers;
  final int fixedPerGroup;
  final int extraCount;
  final int extraRank;
  final int? eligibleGroupSize;
  final List<int> extraGroups;
  final List<int> fixedByGroup;
  final Map<String, QualificationPlaceStatus> placeStatuses;
  final int? playoffWinnerCountOverride;
  int get playoffCandidateCount => placeStatuses.values
      .where((status) => status == QualificationPlaceStatus.playoff)
      .length;
  int get playoffWinnerCount =>
      playoffWinnerCountOverride ?? playoffCandidateCount ~/ 2;

  int fixedForGroup(int groupNumber) {
    if (groupNumber < 1) return 0;
    return groupNumber <= fixedByGroup.length
        ? fixedByGroup[groupNumber - 1]
        : fixedPerGroup;
  }

  QualificationPlaceStatus statusFor(int groupNumber, int place) {
    final explicit = placeStatuses[qualificationPlaceKey(groupNumber, place)];
    if (explicit != null) return explicit;
    if (place <= fixedForGroup(groupNumber)) {
      return QualificationPlaceStatus.fixed;
    }
    if (extraCount > 0 &&
        place == extraRank &&
        extraGroups.contains(groupNumber)) {
      return QualificationPlaceStatus.comparison;
    }
    return QualificationPlaceStatus.eliminated;
  }

  int get lockedComparisonSlots {
    if (extraCount == 0) return 0;
    return extraGroups
        .where(
          (groupNumber) =>
              statusFor(groupNumber, extraRank) ==
              QualificationPlaceStatus.fixed,
        )
        .length;
  }

  factory QualificationPlan.fromJson(Map<String, dynamic> json) {
    return QualificationPlan.immutable(
      totalQualifiers: json['totalQualifiers'] as int? ?? 0,
      fixedPerGroup: json['fixedPerGroup'] as int? ?? 0,
      extraCount: json['extraCount'] as int? ?? 0,
      extraRank: json['extraRank'] as int? ?? 0,
      eligibleGroupSize: json['eligibleGroupSize'] as int?,
      extraGroups: _intListFromJson(json['extraGroups']),
      fixedByGroup: _intListFromJson(json['fixedByGroup']),
      placeStatuses: parseQualificationPlaceStatuses(json['placeStatuses']),
      playoffWinnerCountOverride: json['playoffWinnerCount'] as int?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'totalQualifiers': totalQualifiers,
      'fixedPerGroup': fixedPerGroup,
      'extraCount': extraCount,
      'extraRank': extraRank,
      'eligibleGroupSize': eligibleGroupSize,
      'extraGroups': extraGroups,
      'fixedByGroup': fixedByGroup,
      if (playoffWinnerCountOverride != null)
        'playoffWinnerCount': playoffWinnerCountOverride,
      'placeStatuses': {
        for (final entry in placeStatuses.entries)
          entry.key: entry.value.jsonValue,
      },
    };
  }

  String get summary {
    final fixedText = fixedPerGroup == 0
        ? 'keine sicheren Plätze'
        : 'Top $fixedPerGroup je Gruppe';

    final playoffText = playoffCandidateCount == 0
        ? ''
        : ' + $playoffCandidateCount Playoff-Plätze '
              '(davon $playoffWinnerCount weiter)';
    if (extraCount == 0) {
      return '$totalQualifiers weiter - $fixedText$playoffText';
    }

    final groupText = extraGroups.isEmpty
        ? ''
        : ' aus ${_formatGroupSelection(extraGroups)}';

    return '$totalQualifiers weiter - $fixedText + '
        'beste $extraCount $extraRank. Plätze$groupText$playoffText';
  }

  String _formatGroupSelection(List<int> groups) {
    if (groups.length == 1) {
      return groupLabel(groups.first);
    }

    return groups.map(groupLabel).join(', ');
  }
}
