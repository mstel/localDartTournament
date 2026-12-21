import 'package:flutter/material.dart';

class MatchOutcomeMatrixInfo extends StatelessWidget {
  const MatchOutcomeMatrixInfo({super.key});

  static const _rules = [
    (
      'Reguläres Ergebnis',
      'Normaler Sieg/Niederlage',
      'Vollständig berücksichtigen',
      'Tatsächlich erzielte Bestleistungen zählen',
      'Normal',
    ),
    (
      'Unentschieden',
      'Je 1 Matchpunkt',
      'Unentschieden für beide',
      'Tatsächlich erzielte Bestleistungen zählen',
      'Unentschieden',
    ),
    (
      'Walkover',
      '3:0 Matchpunkte',
      'Walkover-Sieg/Niederlage; nicht gespielt',
      'Keine neuen Bestleistungen',
      'Keine Änderung',
    ),
    (
      'Aufgabe',
      '3:0 Matchpunkte',
      'Aufgabe-Sieg/Niederlage',
      'Bereits erzielte Bestleistungen bleiben erhalten',
      'Normal, wenn das Match begonnen hat',
    ),
    (
      'Disqualifikation',
      '3:0 Matchpunkte',
      'Disqualifikation erfassen',
      'Bereits erzielte Bestleistungen bleiben, sofern nicht aberkannt',
      'Keine Änderung',
    ),
    (
      'Gemeinsames Stechen',
      'Nur Entscheidung über Gleichstand',
      'Nicht in reguläre Statistik aufnehmen',
      'Tatsächlich erzielte Bestleistungen zählen',
      'Keine Änderung',
    ),
    (
      'Abgebrochen · Wiederholung erforderlich',
      'Noch keine Wertung',
      'Noch keine Wertung',
      'Tatsächlich erzielte Bestleistungen bleiben erhalten',
      'Keine Änderung',
    ),
    (
      'Annulliert',
      'Keine Wertung',
      'Keine Wertung',
      'Nur tatsächlich gespielte und anerkannte Leistungen',
      'Keine Änderung',
    ),
  ];

  @override
  Widget build(BuildContext context) => ExpansionTile(
    key: const ValueKey('match-outcome-matrix'),
    tilePadding: EdgeInsets.zero,
    title: const Text('Ergebnisarten und ihre Folgen'),
    subtitle: const Text(
      'Gewertete Begegnungen und tatsächlich gespielte Spiele werden getrennt.',
    ),
    children: [
      for (final rule in _rules)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(rule.$1, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 4),
              Text('Wettbewerbswertung: ${rule.$2}'),
              Text('Wettbewerbsstatistik: ${rule.$3}'),
              Text('Bestleistungen: ${rule.$4}'),
              Text('Elo: ${rule.$5}'),
              const Divider(height: 16),
            ],
          ),
        ),
    ],
  );
}
