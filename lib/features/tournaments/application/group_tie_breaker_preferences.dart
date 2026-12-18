import 'package:shared_preferences/shared_preferences.dart';

import '../domain/tournament_models.dart';

class GroupTieBreakerPreferences {
  static const key = 'tournaments.v1.group_tie_breakers';
  static const swissKey = 'tournaments.v1.swiss_tie_breakers';
  static const groupConfigVersionKey =
      'tournaments.v1.group_tie_breakers.config_version';
  static const swissConfigVersionKey =
      'tournaments.v1.swiss_tie_breakers.config_version';
  static const activeKey = 'tournaments.v1.group_tie_breakers.active';
  static const swissActiveKey = 'tournaments.v1.swiss_tie_breakers.active';
  static const previousDefault = [
    'points',
    'headToHead',
    'legDifference',
    'legsFor',
  ];
  static const _currentConfigVersion = 3;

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
      if (configVersion != _currentConfigVersion ||
          !_isComplete(stored, swiss: swiss)) {
        final migrated = _withAvailableRules(stored, swiss: swiss);
        await save(migrated, swiss: swiss);
        return migrated;
      }
      return stored;
    }

    if (swiss) {
      final groupStored = preferences.getStringList(key);
      if (groupStored == null || !_isValid(groupStored)) {
        return List<String>.from(defaultSwissTieBreakers);
      }
      final migrated = _withAvailableRules(groupStored, swiss: true);
      await save(migrated, swiss: true);
      return migrated;
    }

    return List<String>.from(defaultGroupTieBreakers);
  }

  Future<List<String>> loadActive({bool swiss = false}) async {
    final preferences = await SharedPreferences.getInstance();
    final available = await load(swiss: swiss);
    final stored = preferences.getStringList(
      swiss ? swissActiveKey : activeKey,
    );
    if (stored == null) return available;
    return available.where(stored.contains).toList();
  }

  Future<void> saveActive(List<String> active, {bool swiss = false}) async {
    final ordered = await load(swiss: swiss);
    if (active.toSet().length != active.length ||
        active.any((item) => !ordered.contains(item))) {
      throw ArgumentError.value(active, 'active');
    }
    final preferences = await SharedPreferences.getInstance();
    if (!await preferences.setStringList(
      swiss ? swissActiveKey : activeKey,
      active,
    )) {
      throw StateError(
        'Aktive Standard-Tie-Breaker konnten nicht gespeichert werden.',
      );
    }
  }

  Future<void> save(List<String> tieBreakers, {bool swiss = false}) async {
    if (!_isValid(tieBreakers, swiss: swiss) ||
        !_isComplete(tieBreakers, swiss: swiss)) {
      throw ArgumentError.value(
        tieBreakers,
        'tieBreakers',
        'Alle verfügbaren Tie-Breaker müssen eindeutig und für das gewählte Format enthalten sein.',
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
    if (!await preferences.setInt(configVersionKey, _currentConfigVersion)) {
      throw StateError('Tie-Breaker-Version konnte nicht gespeichert werden.');
    }
  }

  bool _isValid(List<String> tieBreakers, {bool swiss = false}) =>
      tieBreakers.toSet().length == tieBreakers.length &&
      tieBreakers.every(
        (tieBreaker) =>
            (swiss ? availableGroupTieBreakers : defaultGroupTieBreakers)
                .contains(tieBreaker),
      );

  bool _isComplete(List<String> tieBreakers, {bool swiss = false}) {
    final available = swiss
        ? availableGroupTieBreakers
        : defaultGroupTieBreakers;
    return tieBreakers.length == available.length &&
        available.every(tieBreakers.contains);
  }

  List<String> _withAvailableRules(
    List<String> tieBreakers, {
    bool swiss = false,
  }) {
    final migrated = List<String>.from(tieBreakers);
    final available = swiss ? defaultSwissTieBreakers : defaultGroupTieBreakers;
    if (swiss && !migrated.contains('buchholz')) {
      final pointsIndex = migrated.indexOf('points');
      migrated.insert(pointsIndex < 0 ? 0 : pointsIndex + 1, 'buchholz');
    }
    for (final tieBreaker in available) {
      if (!migrated.contains(tieBreaker)) migrated.add(tieBreaker);
    }
    return migrated;
  }

  bool _matches(List<String> first, List<String> second) =>
      first.length == second.length &&
      first.asMap().entries.every((entry) => entry.value == second[entry.key]);
}
