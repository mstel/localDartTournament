import 'package:flutter/material.dart';
import '../../../../../app/app_theme.dart';
import '../../../application/order_of_play/order_of_play_controller.dart';
import '../../../domain/player_withdrawal.dart';
import '../../../domain/tournament_models.dart';
import '../../../application/player_withdrawal_service.dart';

class PlayerWithdrawalDialog extends StatefulWidget {
  const PlayerWithdrawalDialog({
    super.key,
    required this.tournament,
    required this.stageIndex,
    this.initialPlayer,
  });
  final CreatedTournament tournament;
  final int stageIndex;
  final TournamentPlayer? initialPlayer;
  @override
  State<PlayerWithdrawalDialog> createState() => _WithdrawalState();
}

class _WithdrawalState extends State<PlayerWithdrawalDialog> {
  TournamentPlayer? player;
  WithdrawalResultMode mode = WithdrawalResultMode.loseOpen;
  bool ranking = false, opponents = true;
  @override
  void initState() {
    super.initState();
    player = widget.initialPlayer;
  }

  String _modeLabel(WithdrawalResultMode value) => switch (value) {
    WithdrawalResultMode.loseOpen =>
      'Offene Begegnungen als Niederlage zu null werten',
    WithdrawalResultMode.loseAll =>
      'Alle Begegnungen als Niederlage zu null werten',
    WithdrawalResultMode.ignoreOpen =>
      'Nur offene Begegnungen von der Ranglistenwertung ausschließen',
    WithdrawalResultMode.ignoreAll =>
      'Alle Begegnungen von der Ranglistenwertung ausschließen',
  };

  String _modeExplanation(WithdrawalResultMode value) => switch (value) {
    WithdrawalResultMode.loseOpen =>
      'Mit Wertung: Bereits gespielte Partien bleiben unverändert (inkl. '
          'Rangliste/Elo). Offene Partien zählen kampflos 0:3 als Niederlage '
          '(ohne Elo-Änderung).',
    WithdrawalResultMode.loseAll =>
      'Mit Wertung für Gegner: Alle Partien zählen 0:3 als Niederlage '
          '(keine Ranglisten-/Elo-Wertung für den Ausgeschiedenen; Gegner '
          'erhalten den kampflosen Sieg).',
    WithdrawalResultMode.ignoreOpen =>
      'Teilweise ohne Wertung: Bereits gespielte Partien bleiben normal '
          'gewertet (inkl. Elo). Offene Partien beeinflussen weder '
          'Rangliste noch Elo.',
    WithdrawalResultMode.ignoreAll =>
      'Komplett ohne Wertung: Keine Partie dieses Turniers fließt für '
          'diesen Teilnehmer in Rangliste, Statistik oder Elo ein.',
  };

  List<
    ({int index, int results, List<String> pairings, List<String> resultsLost})
  >
  _dependentPhases() {
    if (player == null || !modeIsRetroactive) return const [];
    final entries = const OrderOfPlayController().entries(widget.tournament);
    final affectedStageIndexes = entries
        .where(
          (entry) => [entry.match.homePlayer, entry.match.awayPlayer].any(
            (participant) =>
                participant != null &&
                PlayerWithdrawalService.key(participant) ==
                    PlayerWithdrawalService.key(player!),
          ),
        )
        .map((entry) => entry.stageIndex)
        .toList();
    if (affectedStageIndexes.isEmpty) return const [];
    final firstAffected = affectedStageIndexes.reduce(
      (first, next) => first < next ? first : next,
    );
    final phases =
        <
          ({
            int index,
            int results,
            List<String> pairings,
            List<String> resultsLost,
          })
        >[];
    for (
      var index = firstAffected + 1;
      index < widget.tournament.runStages.length;
      index++
    ) {
      final matches = entries
          .where((entry) => entry.stageIndex == index)
          .map((entry) => entry.match)
          .toList();
      String matchLabel(GroupMatch match) {
        final home = match.homePlayer?.name ?? 'Freilos';
        final away = match.awayPlayer?.name ?? 'Freilos';
        final score = match.hasScore
            ? ' (${match.homeLegs ?? 0}:${match.awayLegs ?? 0})'
            : '';
        return '$home - $away$score';
      }

      final resetResults = matches
          .where(
            (match) =>
                match.hasScore || match.isAnnulled || match.startedAt != null,
          )
          .map(matchLabel)
          .toList();
      phases.add((
        index: index,
        results: resetResults.length,
        pairings: matches
            .where((match) => match.hasPlayers)
            .map(matchLabel)
            .toList(),
        resultsLost: resetResults,
      ));
    }
    return phases;
  }

  bool get modeIsRetroactive =>
      mode == WithdrawalResultMode.loseAll ||
      mode == WithdrawalResultMode.ignoreAll;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Teilnehmer aus Turnier entfernen'),
    scrollable: true,
    content: SizedBox(
      width: 560,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<TournamentPlayer>(
            itemHeight: null,
            isExpanded: true,
            initialValue: player,
            decoration: const InputDecoration(labelText: 'Teilnehmer / Team'),
            items: [
              for (final p in widget.tournament.players)
                if (PlayerWithdrawalService.policy(widget.tournament, p) ==
                    null)
                  DropdownMenuItem(value: p, child: Text(p.name)),
            ],
            onChanged: (p) => setState(() => player = p),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<WithdrawalResultMode>(
            itemHeight: null,
            initialValue: mode,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Begegnungswertung'),
            items: [
              for (final v in WithdrawalResultMode.values)
                DropdownMenuItem(
                  value: v,
                  child: Row(
                    children: [
                      Expanded(child: Text(_modeLabel(v))),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: _modeExplanation(v),
                        child: Icon(
                          Icons.help_outline,
                          size: 20,
                          color: appAccentColor(context),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            onChanged: (v) => setState(() => mode = v!),
          ),
          const SizedBox(height: 12),
          if (modeIsRetroactive) ...[
            const Text(
              'Diese Wertung betrifft auch bereits gespielte Begegnungen. '
              'Abhängige spätere Phasen werden neu aufgebaut:',
            ),
            const SizedBox(height: 6),
            for (final phase in _dependentPhases())
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '- ${widget.tournament.runStages[phase.index].name}: '
                  '${phase.results} '
                  '${phase.results == 1 ? 'Ergebnis/gestartete Partie geht' : 'Ergebnisse/gestartete Partien gehen'} '
                  'verloren; ${phase.pairings.length} '
                  '${phase.pairings.length == 1 ? 'Paarung wird' : 'Paarungen werden'} '
                  'neu aufgebaut.',
                ),
              ),
            for (final phase in _dependentPhases())
              if (phase.pairings.isNotEmpty || phase.resultsLost.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 12, bottom: 8),
                  child: Text(
                    [
                      if (phase.pairings.isNotEmpty)
                        'Aktuelle Paarungen: ${phase.pairings.join('; ')}',
                      if (phase.resultsLost.isNotEmpty)
                        'Zurückgesetzte Ergebnisse/Partien: '
                            '${phase.resultsLost.join('; ')}',
                    ].join('\n'),
                  ),
                ),
            if (_dependentPhases().isEmpty)
              const Text('Es gibt keine abhängigen Folgephasen.'),
          ],
          const SizedBox(height: 8),
          const Text(
            'Im KO-Baum kommt der Gegner eines offenen Spiels kampflos weiter.',
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Abbrechen'),
      ),
      FilledButton(
        onPressed: player == null
            ? null
            : () => Navigator.pop(
                context,
                PlayerWithdrawal(
                  playerKey: PlayerWithdrawalService.key(player!),
                  mode: mode,
                  createdAt: DateTime.now(),
                  stageIndex: widget.stageIndex,
                  countForRanking: ranking,
                  countOpponentsForRanking: opponents,
                ),
              ),
        child: const Text('Entfernen und Wertung anwenden'),
      ),
    ],
  );
}
