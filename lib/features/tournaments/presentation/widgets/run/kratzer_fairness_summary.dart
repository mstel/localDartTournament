import 'package:flutter/material.dart';

import '../../../domain/engines/kratzer_fairness_audit.dart';

class KratzerFairnessSummary extends StatelessWidget {
  const KratzerFairnessSummary({super.key, required this.report});

  final KratzerFairnessReport report;

  @override
  Widget build(BuildContext context) => Card(
    child: ExpansionTile(
      leading: const Icon(Icons.balance_outlined),
      title: const Text('Fairness-Auswertung'),
      subtitle: Text(
        '${report.completedMatches} abgeschlossene Partien · '
        '${report.repeatedEncounters} wiederholte Begegnungen · '
        'nur Messwerte, kein Einfluss auf den Lauf',
      ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        for (final player in report.players)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(player.player.name),
            subtitle: Text(
              '${player.gamesPlayed} Partien · '
              '${player.roundsSatOut} Runden ausgesetzt · '
              '${player.repeatEncounters} Wiederholungsbegegnungen'
              '${player.averageWait == null ? '' : ' · Ø ${player.averageWait!.inMinutes} Min. Wartezeit'}',
            ),
            trailing: Text(
              '${player.gamesFromAverage > 0 ? '+' : ''}'
              '${player.gamesFromAverage.toStringAsFixed(1)}',
              semanticsLabel:
                  '${player.gamesFromAverage.abs().toStringAsFixed(1)} '
                  'Partien ${player.gamesFromAverage < 0 ? 'unter' : 'über'} '
                  'dem Durchschnitt',
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Ø ${report.averageGamesPerPlayer.toStringAsFixed(1)} '
            'Partien pro Person',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    ),
  );
}
