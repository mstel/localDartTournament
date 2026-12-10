import 'package:dart_tournament_manager/features/tournaments/application/group_tie_breaker_preferences.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('loads the default order when no device preference exists', () async {
    expect(await GroupTieBreakerPreferences().load(), defaultGroupTieBreakers);
  });

  test('remembers a reordered list on the device', () async {
    const order = ['legDifference', 'points', 'legsFor', 'headToHead'];
    final preferences = GroupTieBreakerPreferences();

    await preferences.save(order);

    expect(await GroupTieBreakerPreferences().load(), order);
  });

  test('falls back to defaults for an invalid saved order', () async {
    SharedPreferences.setMockInitialValues({
      GroupTieBreakerPreferences.key: ['points', 'unknown'],
    });
    expect(await GroupTieBreakerPreferences().load(), defaultGroupTieBreakers);
  });

  test(
    'migrates the previous default order to the new tournament default',
    () async {
      SharedPreferences.setMockInitialValues({
        GroupTieBreakerPreferences.key:
            GroupTieBreakerPreferences.previousDefault,
      });

      expect(
        await GroupTieBreakerPreferences().load(),
        defaultGroupTieBreakers,
      );
      final preferences = await SharedPreferences.getInstance();
      expect(
        preferences.getStringList(GroupTieBreakerPreferences.key),
        defaultGroupTieBreakers,
      );
    },
  );

  test('preserves an explicitly versioned previous order', () async {
    SharedPreferences.setMockInitialValues({
      GroupTieBreakerPreferences.key:
          GroupTieBreakerPreferences.previousDefault,
      GroupTieBreakerPreferences.groupConfigVersionKey: 2,
    });

    expect(
      await GroupTieBreakerPreferences().load(),
      GroupTieBreakerPreferences.previousDefault,
    );
  });

  test('persists independent, incomplete Swiss and group selections', () async {
    final preferences = GroupTieBreakerPreferences();
    const groups = ['points'];
    const swiss = ['points', 'medianBuchholz'];

    await preferences.save(groups);
    await preferences.save(swiss, swiss: true);

    expect(await preferences.load(), groups);
    expect(await preferences.load(swiss: true), swiss);
  });

  test('allows removing every tie-breaker', () async {
    final preferences = GroupTieBreakerPreferences();

    await preferences.save([]);

    expect(await preferences.load(), isEmpty);
  });
}
