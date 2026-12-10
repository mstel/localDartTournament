import 'package:dart_tournament_manager/features/tournaments/application/group_tie_breaker_preferences.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('loads the default order when no device preference exists', () async {
    expect(await GroupTieBreakerPreferences().load(), defaultGroupTieBreakers);
    expect(
      await GroupTieBreakerPreferences().load(swiss: true),
      defaultSwissTieBreakers,
    );
    expect(defaultSwissTieBreakers.last, 'medianBuchholz');
  });

  test('remembers a reordered list on the device', () async {
    const order = [
      'legDifference',
      'points',
      'legsFor',
      'headToHead',
      'buchholz',
      'elo',
      'medianBuchholz',
    ];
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

  test('migrates saved Swiss defaults to include median Buchholz', () async {
    SharedPreferences.setMockInitialValues({
      GroupTieBreakerPreferences.swissKey: [
        'points',
        'buchholz',
        'legDifference',
        'legsFor',
        'headToHead',
      ],
      GroupTieBreakerPreferences.swissConfigVersionKey: 2,
    });

    final order = await GroupTieBreakerPreferences().load(swiss: true);
    expect(order, [
      ...defaultSwissTieBreakers.take(5),
      'elo',
      'medianBuchholz',
    ]);
    expect(order.last, 'medianBuchholz');
  });

  test('requires every supported criterion in standard orders', () async {
    final preferences = GroupTieBreakerPreferences();

    await expectLater(preferences.save(['points']), throwsArgumentError);
    await expectLater(
      preferences.save(['points'], swiss: true),
      throwsArgumentError,
    );
  });

  test(
    'persists separately reordered complete group and Swiss defaults',
    () async {
      final preferences = GroupTieBreakerPreferences();
      final groups = List<String>.from(defaultGroupTieBreakers.reversed);
      final swiss = List<String>.from(defaultSwissTieBreakers.reversed);

      await preferences.save(groups);
      await preferences.save(swiss, swiss: true);

      expect(await preferences.load(), groups);
      expect(await preferences.load(swiss: true), swiss);
    },
  );
}
