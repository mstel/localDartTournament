import 'package:flutter/material.dart';

import '../../../domain/tournament_models.dart';

class MatchOutcomeTooltipItem extends StatelessWidget {
  const MatchOutcomeTooltipItem({
    super.key,
    required this.outcome,
    required this.label,
  });

  final MatchOutcome outcome;
  final String label;

  static String tooltipFor(MatchOutcome outcome) => switch (outcome) {
    MatchOutcome.regular =>
      'Ergebnis zählt normal für Tabelle, KO-Weiterkommen, Statistik, '
          'Bestleistungen und Elo (falls aktiv).',
    MatchOutcome.draw =>
      'Unentschieden: je 1 Matchpunkt in der Tabelle; Statistik, '
          'Bestleistungen und Elo (falls aktiv) werden normal gewertet.',
    MatchOutcome.walkover =>
      'Nichtantritt: 3:0 Matchpunkte / kampflos für den Sieger; im KO-Baum '
          'rückt der Sieger weiter. Keine neuen Bestleistungen, keine Elo-Änderung.',
    MatchOutcome.forfeit =>
      'Aufgabe während des Matches: 3:0 Matchpunkte / Sieg für den Gegner; '
          'bereits erzielte Bestleistungen bleiben erhalten. Elo wird normal '
          'gewertet, sofern das Match begonnen hat.',
    MatchOutcome.disqualified =>
      'Disqualifikation: 3:0 Matchpunkte / Sieg für den Gegner; '
          'Disqualifikation wird erfasst. Bereits erzielte Bestleistungen '
          'bleiben erhalten (sofern nicht aberkannt), keine Elo-Änderung.',
    MatchOutcome.sharedDecider =>
      'Gemeinsames Stechen: entscheidet nur den Gleichstand für das '
          'Weiterkommen/Endplatz; keine reguläre Match-Statistik und keine '
          'Elo-Änderung (Bestleistungen zählen).',
    MatchOutcome.abandoned =>
      'Abgebrochen: noch keine Wertung für Tabelle, KO-Baum oder Elo; '
          'Partie bleibt zur Wiederholung offen. Bisherige Bestleistungen '
          'bleiben erhalten.',
    MatchOutcome.voided =>
      'Annulliert: keine Wertung für Tabelle, Turnierverlauf oder Elo; '
          'nur tatsächlich gespielte und anerkannte Bestleistungen zählen.',
  };

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltipFor(outcome),
    waitDuration: const Duration(milliseconds: 250),
    child: Text(label),
  );
}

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
      'Nichtantritt',
      '3:0 Matchpunkte',
      'Nichtantritt-Sieg/Niederlage; nicht gespielt',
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
