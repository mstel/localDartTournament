import 'package:shared_preferences/shared_preferences.dart';

import '../domain/tournament_models.dart';

class GroupTieBreakerPreferences {
  static const key = 'tournaments.v1.group_tie_breakers';
  static const swissKey = 'tournaments.v1.swiss_tie_breakers';
  static const groupConfigVersionKey =
      'tournaments.v1.group_tie_breakers.config_version';
  static const swissConfigVersionKey =
      'tournaments.v1.swiss_tie_breakers.config_version';
  static const previousDefault = [
    'points',
    'headToHead',
    'legDifference',
    'legsFor',
  ];

  Future<List<String>> load({bool swiss = false}) async {
    final preferences = await SharedPreferences.getInstance();
    final stored = preferences.getStringList(swiss ? swissKey : key);
    if (stored != null) {
      if (!_isValid(stored, swiss: swiss)) {
        return List<String>.from(
          swiss ? defaultSwissTieBreakers : defaultGroupTieBreakers,
        );
      }
      final configVersion = preferences.getInt(
        swiss ? swissConfigVersionKey : groupConfigVersionKey,
      );
      if (!swiss &&
          configVersion == null &&
          _matches(stored, previousDefault)) {
        final migrated = List<String>.from(defaultGroupTieBreakers);
        await save(migrated);
        return migrated;
      }
      if (configVersion == null) {
        await preferences.setInt(
          swiss ? swissConfigVersionKey : groupConfigVersionKey,
          2,
        );
      }
      return stored;
    }

    if (swiss) {
      final groupStored = preferences.getStringList(key);
      if (groupStored == null || !_isValid(groupStored)) {
        return List<String>.from(defaultSwissTieBreakers);
      }
      final migrated = _withBuchholz(groupStored);
      await save(migrated, swiss: true);
      return migrated;
    }

    return List<String>.from(defaultGroupTieBreakers);
  }

  Future<void> save(List<String> tieBreakers, {bool swiss = false}) async {
    if (!_isValid(tieBreakers, swiss: swiss)) {
      throw ArgumentError.value(
        tieBreakers,
        'tieBreakers',
        'Tie-Breaker müssen eindeutig und für das gewählte Format verfügbar sein.',
      );
    }
    final targetKey = swiss ? swissKey : key;
    if (!await (await SharedPreferences.getInstance()).setStringList(
      targetKey,
      tieBreakers,
    )) {
      throw StateError('Tie-Breaker konnten nicht gespeichert werden.');
    }
    final preferences = await SharedPreferences.getInstance();
    final configVersionKey = swiss
        ? swissConfigVersionKey
        : groupConfigVersionKey;
    if (!await preferences.setInt(configVersionKey, 2)) {
      throw StateError('Tie-Breaker-Version konnte nicht gespeichert werden.');
    }
  }

  bool _isValid(List<String> tieBreakers, {bool swiss = false}) =>
      tieBreakers.toSet().length == tieBreakers.length &&
      tieBreakers.every(
        (tieBreaker) => swiss
            ? availableGroupTieBreakers.contains(tieBreaker)
            : defaultGroupTieBreakers.contains(tieBreaker),
      );

  List<String> _withBuchholz(List<String> tieBreakers) {
    if (tieBreakers.contains('buchholz')) return tieBreakers;
    final migrated = List<String>.from(tieBreakers);
    final pointsIndex = migrated.indexOf('points');
    migrated.insert(pointsIndex < 0 ? 0 : pointsIndex + 1, 'buchholz');
    return migrated;
  }

  bool _matches(List<String> first, List<String> second) =>
      first.length == second.length &&
      first.asMap().entries.every((entry) => entry.value == second[entry.key]);
}
