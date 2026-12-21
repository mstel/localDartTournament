# Turnierphasen: Kompatibilitäts- und Prüfmatrix

Diese Matrix trennt die technische Möglichkeit von der nachgewiesenen
fachlichen Unterstützung. „Teilweise geprüft“ bedeutet, dass es passende
Szenarien gibt, aber nicht alle Kombinationen aus Regeln und
Zustandsänderungen abgedeckt sind.

| Phasenfolge / Kombination | Fachlich erlaubt | Technisch implementiert | Integration getestet | Nachweis oder offene Prüfung |
| --- | --- | --- | --- | --- |
| Round Robin → Single-KO | Ja | Ja | Teilweise | `tournament_simulation_scenarios.dart`: „Doppel: Gruppen und KO“, „13 Teilnehmer in drei Gruppen mit sechs KO-Teilnehmer“; Korrektur über mehrere Folgephasen wird separat geprüft. |
| Swiss → Single-KO | Ja | Ja | Teilweise | Szenario „Swiss mit Freilosen und KO“; Engine und Invalidator haben gezielte Tests. Erstrunden-Algorithmus v2 ist seed-reproduzierbar und unabhängig von Eingangsreihenfolge; ein kompletter Reload-Korrektur-Ablauf bleibt offen. |
| Swiss → Double-KO | Ja | Ja | Repräsentativ | Produktionslaufzeit-Matrix; Reset-Final und Swiss-Korrektur zusätzlich über Engine-/Invalidierungs-Tests. |
| Gruppen ungleicher Größe → KO | Ja, bei passender Qualifikationszahl | Ja | Teilweise | „Challonge 37“ und „13 Teilnehmer in drei Gruppen“; Gleichstände sind nicht mit jeder Verteilung kombiniert. |
| Gemischte Gruppen-Spielarten in einer Phase | Nein, aktuelle Produktregel | Datenmodell kann es abbilden; UI bietet es nicht an | Nicht getestet | Eine gemeinsame phasenweite Tie-Breaker-Reihenfolge gilt für alle Gruppen. |
| Gruppen → Qualifikations-Playoff → KO | Ja | Ja | Teilweise | Playoff-Engine prüft Rundengrößen und Fortschreibung; Ergebnisänderung mit Reload benötigt ergänzende Integrationstests. |
| KO → Gruppen | Ja, wenn die Gruppenkonfiguration zur Qualifikantenzahl passt | Ja | Repräsentativ | Produktionslaufzeit übernimmt Sieger und erstellt die konfigurierte Folgephase. |
| Kratzer → Folgephase | Nein | Nein | Nicht getestet | Kratzer endet im eigenen Ausscheidungs-/Abschlusszustand und liefert keine reguläre Qualifikationsliste. |
| Ergebnisänderung in früher Phase | Ja | Ja | Gezielt getestet | `tournament_dependency_invalidator_test.dart` prüft Korrekturen nach Wiederherstellung für Swiss, KO, Platzierung und Stechen, entfernt abhängige Phasen und prüft einen weiteren JSON-Roundtrip. Gruppenresultat und Regel-Fingerprints sind separat getestet; ein manueller UI-Abnahmelauf bleibt ergänzend. |
| Alte Turnierdaten → Schema 60 → erneut speichern | Ja | Ja | Ja, migrationsweise | `update_storage_safety_test.dart` deckt unterstützte Schema-Versionen 1 bis 60 ab; doppelte lokale Namen sind als Legacy-Fall ergänzt. |
| Gleiche lokale Namen | Ja | Ja | Ja, gezielter Migrationsfall | `participantId` hält Teilnahmen getrennt; derselbe Legacy-Turnierfall prüft Gruppen, Match und Speicherung. |
| Rücktritt / Aufgabe / Walkover | Ja, gemäß Ergebnisregeln | Ja | Teilweise | Walkover und Forfeit führen einen Sieger ohne gespielte Legs; Ende-zu-Ende-Wertung mit Rückzug und späterem Reload separat erweitern. |
| Regeländerung nach Turnierbeginn | Nur nach expliziter Korrektur der abhängigen Phasen | Teilweise | Nicht vollständig getestet | Nach einer Änderung müssen abhängige Paarungen und Entscheidungen verworfen werden. |
| Annullierte Gruppenergebnisse | Ja, ohne Tabellenwertung | Ja | Teilweise | Annullierung wird getrennt von regulär gespieltem 0:0 gespeichert; Ranglistenfolgen sind nicht in jeder Importkombination geprüft. |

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
