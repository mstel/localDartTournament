import 'package:flutter_test/flutter_test.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/qualification_decision_record.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/qualification_decision_validity.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';

QualificationDecisionParticipant participant({
  String id = 'player-a',
  int place = 2,
  String points = '6',
}) => QualificationDecisionParticipant(
  playerId: id,
  playerName: id,
  groupName: 'Gruppe A',
  place: place,
  activeValues: {'points': points, 'legsFor': '8'},
);

void main() {
  test('keeps a decision when the same boundary snapshot remains', () {
    expect(
      QualificationDecisionValidity.matchesCurrentParticipants(
        [participant(), participant(id: 'player-b', place: 3)],
        [participant(id: 'player-b', place: 3), participant()],
      ),
      isTrue,
    );
  });

  test('invalidates a decision when the tie snapshot changes', () {
    expect(
      QualificationDecisionValidity.matchesCurrentParticipants(
        [participant(), participant(id: 'player-b', place: 3)],
        [participant(points: '9'), participant(id: 'player-b', place: 3)],
      ),
      isFalse,
    );
  });

  test('invalidates when the set of tied participants changes', () {
    expect(
      QualificationDecisionValidity.matchesCurrentParticipants(
        [participant(), participant(id: 'player-b', place: 3)],
        [participant(), participant(id: 'player-c', place: 3)],
      ),
      isFalse,
    );
  });

  test('fingerprint changes when rules or source match results change', () {
    final first = TournamentPlayer.create(name: 'A', isGenerated: false);
    final second = TournamentPlayer.create(name: 'B', isGenerated: false);
    final match = GroupMatch(
      homePlayer: first,
      awayPlayer: second,
      round: 1,
      homeLegs: 2,
      awayLegs: 1,
    );
    final group = TournamentGroup(
      name: 'Gruppe A',
      playType: 'round_robin',
      players: [first, second],
      matches: [match],
    );
    const plan = QualificationPlan(
      totalQualifiers: 1,
      fixedPerGroup: 1,
      extraCount: 0,
      extraRank: 2,
      eligibleGroupSize: null,
      extraGroups: [],
    );
    String fingerprint({
      QualificationPlan? selectedPlan,
      List<String> tieBreakers = const ['points'],
    }) => QualificationDecisionValidity.fingerprint(
      plan: selectedPlan ?? plan,
      tieBreakers: tieBreakers,
      groups: [group],
    );

    final original = fingerprint();
    expect(fingerprint(), original);
    expect(
      fingerprint(tieBreakers: const ['points', 'headToHead']),
      isNot(original),
    );
    expect(
      fingerprint(
        selectedPlan: const QualificationPlan(
          totalQualifiers: 2,
          fixedPerGroup: 2,
          extraCount: 0,
          extraRank: 3,
          eligibleGroupSize: null,
          extraGroups: [],
        ),
      ),
      isNot(original),
    );
    match.homeLegs = 1;
    expect(fingerprint(), isNot(original));
  });
}
