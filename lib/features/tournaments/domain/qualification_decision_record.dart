class QualificationDecisionParticipant {
  const QualificationDecisionParticipant({
    required this.playerId,
    required this.playerName,
    required this.groupName,
    required this.place,
    required this.activeValues,
  });

  final String playerId;
  final String playerName;
  final String groupName;
  final int place;
  final Map<String, String> activeValues;

  factory QualificationDecisionParticipant.fromJson(
    Map<String, dynamic> json,
  ) => QualificationDecisionParticipant(
    playerId: json['playerId'] as String? ?? '',
    playerName: json['playerName'] as String? ?? '',
    groupName: json['groupName'] as String? ?? '',
    place: json['place'] as int? ?? 0,
    activeValues: {
      for (final entry in (json['activeValues'] as Map? ?? {}).entries)
        if (entry.key is String && entry.value is String)
          entry.key as String: entry.value as String,
    },
  );

  Map<String, dynamic> toJson() => {
    'playerId': playerId,
    'playerName': playerName,
    'groupName': groupName,
    'place': place,
    'activeValues': activeValues,
  };
}

class QualificationDecisionRecord {
  const QualificationDecisionRecord({
    required this.id,
    required this.createdAt,
    required this.stageIndex,
    required this.stageName,
    required this.action,
    required this.reason,
    required this.tieBreakers,
    required this.participants,
    this.sourceFingerprint = '',
    this.seed,
    this.matchResults = const [],
    this.resolvedOrder = const [],
  });

  final String id;
  final DateTime createdAt;
  final int stageIndex;
  final String stageName;
  final String action;
  final String reason;
  final List<String> tieBreakers;
  final List<QualificationDecisionParticipant> participants;
  final String sourceFingerprint;
  final int? seed;
  final List<String> matchResults;
  final List<String> resolvedOrder;

  QualificationDecisionRecord copyWith({
    List<String>? matchResults,
    List<String>? resolvedOrder,
  }) => QualificationDecisionRecord(
    id: id,
    createdAt: createdAt,
    stageIndex: stageIndex,
    stageName: stageName,
    action: action,
    reason: reason,
    tieBreakers: tieBreakers,
    participants: participants,
    sourceFingerprint: sourceFingerprint,
    seed: seed,
    matchResults: matchResults ?? this.matchResults,
    resolvedOrder: resolvedOrder ?? this.resolvedOrder,
  );

  factory QualificationDecisionRecord.fromJson(Map<String, dynamic> json) =>
      QualificationDecisionRecord(
        id: json['id'] as String? ?? '',
        createdAt:
            DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        stageIndex: json['stageIndex'] as int? ?? 0,
        stageName: json['stageName'] as String? ?? '',
        action: json['action'] as String? ?? '',
        reason: json['reason'] as String? ?? '',
        tieBreakers: [
          for (final item in json['tieBreakers'] as List? ?? const [])
            if (item is String) item,
        ],
        participants: [
          for (final item in json['participants'] as List? ?? const [])
            if (item is Map<String, dynamic>)
              QualificationDecisionParticipant.fromJson(item),
        ],
        sourceFingerprint: json['sourceFingerprint'] as String? ?? '',
        seed: json['seed'] as int?,
        matchResults: [
          for (final item in json['matchResults'] as List? ?? const [])
            if (item is String) item,
        ],
        resolvedOrder: [
          for (final item in json['resolvedOrder'] as List? ?? const [])
            if (item is String) item,
        ],
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'stageIndex': stageIndex,
    'stageName': stageName,
    'action': action,
    'reason': reason,
    'tieBreakers': tieBreakers,
    'participants': participants
        .map((participant) => participant.toJson())
        .toList(),
    if (sourceFingerprint.isNotEmpty) 'sourceFingerprint': sourceFingerprint,
    if (seed != null) 'seed': seed,
    if (matchResults.isNotEmpty) 'matchResults': matchResults,
    if (resolvedOrder.isNotEmpty) 'resolvedOrder': resolvedOrder,
  };
}
