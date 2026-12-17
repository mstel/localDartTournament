# Turnierphasen: Kompatibilitäts- und Prüfmatrix

Diese Matrix trennt die technische Möglichkeit von der nachgewiesenen
fachlichen Unterstützung. „Teilweise geprüft“ bedeutet, dass es passende
Szenarien gibt, aber nicht alle Kombinationen aus Regeln und
Zustandsänderungen abgedeckt sind.

| Phasenfolge / Kombination | Status | Nachweis oder offene Prüfung |
| --- | --- | --- |
| Round Robin → Single-KO | Unterstützt, teilweise geprüft | `tournament_simulation_scenarios.dart`: „Doppel: Gruppen und KO“, „13 Teilnehmer in drei Gruppen mit sechs KO-Teilnehmer“; Ergebnisänderung über mehrere Folgephasen braucht zusätzliche Matrixfälle. |
| Swiss → Single-KO | Unterstützt, teilweise geprüft | Szenario „Swiss mit Freilosen und KO“; Swiss-Korrektur invalidiert Folgepaarungen, einheitliche Seed-Wiederholung ist als Engine-Test abgedeckt. |
| Swiss → Double-KO | Unterstützt, repräsentativ geprüft | Die generierte Produktionslaufzeit-Matrix führt Swiss-Felder ab drei Teilnehmenden in Double-KO fort; `tournament_simulation_matrix_test.dart` prüft abgeschlossene Matches und Qualifizierte. Reset-Final und spezifische Swiss-Korrektur bleiben zusätzlich über Engine-/Invalidierungs-Tests abgedeckt. |
| Gruppen ungleicher Größe → KO | Unterstützt, teilweise geprüft | „Challonge 37: Siebenergruppe und KO mit Platz 3“ sowie „13 Teilnehmer in drei Gruppen mit sechs KO-Teilnehmer“; Gleichstände und Vergleichsplätze nicht in jeder Verteilung kombiniert. |
| Gemischte Gruppen-Spielarten in einer Phase | Im Datenmodell möglich; Creation bietet keine Mischung an | Eine gemeinsame phasenweite Tie-Breaker-Reihenfolge gilt für alle Gruppen. Kriterien ohne gültige Werte werden übersprungen. Es gibt keine implizite Regel pro Gruppe. |
| Gruppen → Qualifikations-Playoff → KO | Unterstützt, teilweise geprüft | `qualification_playoff_bracket_engine_test.dart` prüft Playoff-Rundengrößen und Fortschreibung; Kombination mit Ergebnisänderung und erneutem Laden separat ergänzen. |
| KO → Gruppen | Unterstützt, repräsentativ geprüft | Gewinner werden von der Produktionslaufzeit als Teilnehmende der Folgephase übernommen. Gruppenzuordnung folgt der Folgephasen-Konfiguration; ungleiche Gruppengrößen müssen zur qualifizierten Anzahl passen. |
| Kratzer → Folgephase | Produktgrenze: nicht unterstützt | Kratzer endet im eigenen Ausscheidungs-/Abschlusszustand und liefert keine reguläre Qualifikationsliste. Folgephasen dafür nicht anbieten. |
| Ergebnisänderung in früher Phase | Unterstützt, gezielt geprüft | `TournamentDependencyInvalidator` berechnet betroffene Folgephasen, entfernt abhängige Ergebnisse und temporäre Zweitmonitor-Anfragen, erhält die Korrektur und protokolliert sie. Tests prüfen den JSON-Roundtrip und die erhaltene Historie. |
| Alte Turnierdaten → Schema 59 → erneut speichern | Unterstützt, versionsweise geprüft | `update_storage_safety_test.dart` liest/schreibt alle unterstützten Schema-Versionen 1 bis 59; Schema-24-Recovery verlangt weiterhin den beweisenden v22-Backupstand. |
| Gleiche lokale Namen | Unterstützt | `participantId` wird als Laufzeitidentität verwendet; Namensgleichheit fasst Tabellen-, Gruppen-, Paarungs- oder Bestleistungsdaten nicht zusammen. |

## Quellen im Code

- Ergebnisrichtlinie: `lib/features/tournaments/domain/match_result_policy.dart`,
  `MatchResultPolicy.validate`.
- Gruppen- und Swiss-Aufbau:
  `lib/features/tournaments/modes/groups/tournament_mode_groups.dart`,
  `_buildTournamentGroupsForPlayers`.
- Qualifikationsplan:
  `lib/features/tournaments/domain/engines/qualification_plan_engine.dart`,
  `QualificationPlanEngine.build`.
- Swiss-Paarung:
  `lib/features/tournaments/modes/swiss/swiss_engine.dart`,
  `SwissEngine.build` und `SwissEngine.advance`.
- Speicherung und Migration:
  `lib/features/tournaments/data/tournament_storage.dart`,
  `TournamentStorage.schemaVersion`.

## Gezielte Tests

- `test/tournament_simulation_matrix_test.dart`
- `test/swiss_engine_test.dart`
- `test/qualification_plan_engine_test.dart`
- `test/qualification_playoff_bracket_engine_test.dart`
- `test/match_result_policy_test.dart`
- `test/qualification_decision_validity_test.dart`
- `test/update_storage_safety_test.dart`

Die Matrix wird bei neuen freigegebenen Phasenfolgen erweitert. Eine UI, die
eine Konfiguration technisch erstellen kann, gilt allein dadurch nicht als
fachliche Freigabe.
