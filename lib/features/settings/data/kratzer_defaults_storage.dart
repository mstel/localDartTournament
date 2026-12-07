import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../shared/persistence/storage_access.dart';
import '../../tournaments/domain/tournament_models.dart';

enum KratzerPairingMode { dynamicMix, balanced, groupsUntilElimination }

class KratzerDefaults {
  const KratzerDefaults({
    this.pairingMode = KratzerPairingMode.dynamicMix,
    this.startingLives = 3,
    this.playersPerBoard,
    this.lifeDisplayStyle = KratzerLifeDisplayStyle.hearts,
    this.tieBehavior = KratzerTieBehavior.allPlayersWithHighestScore,
    this.gameFormat = const TournamentGameFormat(bestOfLegs: 1),
  });

  static const schemaVersion = 1;
  final KratzerPairingMode pairingMode;
  final int startingLives;
  final int? playersPerBoard;
  final KratzerLifeDisplayStyle lifeDisplayStyle;
  final KratzerTieBehavior tieBehavior;
  final TournamentGameFormat gameFormat;

  KratzerDefaults copyWith({
    KratzerPairingMode? pairingMode,
    int? startingLives,
    int? playersPerBoard,
    bool resetPlayersPerBoard = false,
    KratzerLifeDisplayStyle? lifeDisplayStyle,
    KratzerTieBehavior? tieBehavior,
    TournamentGameFormat? gameFormat,
  }) => KratzerDefaults(
    pairingMode: pairingMode ?? this.pairingMode,
    startingLives: startingLives ?? this.startingLives,
    playersPerBoard: resetPlayersPerBoard
        ? null
        : playersPerBoard ?? this.playersPerBoard,
    lifeDisplayStyle: lifeDisplayStyle ?? this.lifeDisplayStyle,
    tieBehavior: tieBehavior ?? this.tieBehavior,
    gameFormat: gameFormat ?? this.gameFormat,
  );

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'pairingMode': pairingMode.name,
    'startingLives': startingLives,
    'playersPerBoard': playersPerBoard,
    'lifeDisplayStyle': lifeDisplayStyle.name,
    'tieBehavior': tieBehavior.name,
    'gameFormat': gameFormat.toJson(),
  };

  factory KratzerDefaults.fromJson(Map<String, dynamic> json) {
    if (json['schemaVersion'] != schemaVersion) {
      throw const FormatException('Unbekannte Kratzer-Standardwerte.');
    }
    final mode = KratzerPairingMode.values.where(
      (item) => item.name == json['pairingMode'],
    );
    final lives = json['startingLives'];
    final rawPlayersPerBoard = json['playersPerBoard'];
    final style = KratzerLifeDisplayStyle.values.where(
      (item) => item.name == json['lifeDisplayStyle'],
    );
    final tieBehavior = KratzerTieBehavior.values.where(
      (item) => item.name == json['tieBehavior'],
    );
    final rawFormat = json['gameFormat'];
    if (mode.isEmpty ||
        lives is! int ||
        lives < 2 ||
        lives > 10 ||
        (rawPlayersPerBoard != null &&
            (rawPlayersPerBoard is! int ||
                rawPlayersPerBoard < 2 ||
                rawPlayersPerBoard > 6)) ||
        style.isEmpty ||
        tieBehavior.isEmpty ||
        rawFormat is! Map) {
      throw const FormatException('Ungültige Kratzer-Standardwerte.');
    }
    final format = TournamentGameFormat.fromJson(
      Map<String, dynamic>.from(rawFormat),
    );
    if (format.gameType != 'x01' ||
        ![101, 170, 201, 301, 401, 501, 701, 901].contains(format.x01Score) ||
        ![
          'single_out',
          'double_out',
          'master_out',
        ].contains(format.checkoutType) ||
        rawFormat['doubleIn'] is! bool ||
        ![
          ...TournamentGameFormat.supportedBestOfLegs,
          if (format.bestOfSets == 1) ...TournamentGameFormat.supportedDrawLegs,
        ].contains(format.bestOfLegs) ||
        ![1, 3, 5].contains(format.bestOfSets)) {
      throw const FormatException('Ungültiges Kratzer-Spielformat.');
    }
    return KratzerDefaults(
      pairingMode: mode.first,
      startingLives: lives,
      playersPerBoard: rawPlayersPerBoard as int?,
      lifeDisplayStyle: style.first,
      tieBehavior: tieBehavior.first,
      gameFormat: format,
    );
  }
}

class KratzerDefaultsStorage {
  const KratzerDefaultsStorage();

  static const _key = 'kratzer_defaults';

  Future<KratzerDefaults> load() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_key);
    if (raw == null) return const KratzerDefaults();
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Ungültige Kratzer-Standardwerte.');
    }
    return KratzerDefaults.fromJson(decoded);
  }

  Future<void> save(KratzerDefaults defaults) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_key, jsonEncode(defaults.toJson()));
    StorageAccess.markLocalDataChanged();
  }
}
