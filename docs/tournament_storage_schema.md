# Turnierspeicher: Schema und Migrationen

Stand: 2026-12-17. Die führende Versionskonstante ist
`TournamentStorage.schemaVersion` in
`lib/features/tournaments/data/tournament_storage.dart` (aktuell **60**).
Änderungen an gespeicherten Turnierdaten müssen die Version dort, diese
Chronik und die Migrations-/Backup-Tests gemeinsam aktualisieren. Ältere
Speicherstände werden beim nächsten Schreiben auf die aktuelle Version
gesetzt; vor einem Versionswechsel legt `TournamentStorage` eine
versionsgebundene Sicherung an. Höhere unbekannte Versionen werden abgelehnt.

| Version | Änderung | Verhalten für ältere Daten |
| --- | --- | --- |
| 1 | Ursprüngliches JSON-Turnierdokument | Ausgangsformat |
| 2 | Boardanzahl sowie Matchstart- und Abschlusszeit | Standardwerte: ein Board, keine Zeiten |
| 3 | Sets pro Etappe und optionale Satzergebnisse | Ein Set; Satzergebnisse bleiben leer |
| 4 | Outbox und kontobezogene Lesecaches | Fehlen bei Altständen |
| 5 | Finale Regeln und Leben | Legacy-Finale bleiben erhalten |
| 6 | Platzierungs-Auswahl und Klassifikations-Match-IDs | Felder bleiben optional |
| 7 | Kontobezogene Scorerhistorien | Historischer Bereich; nicht Teil neuer Tournierrunden |
| 8 | Keine Änderung in den verfügbaren Quellkommentaren dokumentiert | Bestehende optionale Felder bleiben erhalten |
| 9 | Optionale RHL-Spielpläne | `leagueMatch` bleibt leer |
| 10 | Mannschaftskader | Alte Teilnehmende bleiben Einzelspieler |
| 11 | Liga-Board- und Scorerfortschritt | Keine Zuordnungen für alte Ligen |
| 12 | Turnierzeiten und ursprüngliche Planungsbasis | Felder bleiben optional |
| 13 | Geplanter Matchabschluss-Zeitverlauf | Keine Historie bei Altständen |
| 14–15 | In den verfügbaren Quellkommentaren nicht dokumentiert | Bestehende Model-Defaults gelten |
| 16 | Aufgelöste Botprofile | Fehlende Profile bedeuten menschliche Teilnehmende |
| 17 | Versionierte Challonge-Archive | `null` bei Altständen |
| 18 | Gespeicherte Boardausschlüsse | Keine gesperrten Boards |
| 19 | Turnierbezogene Leitung und Ergebniseingaberechte | Rechte werden über Model-Defaults ergänzt |
| 20 | Optionale Matchstarts von zugeordneten Boardgeräten | Funktion bleibt standardmäßig aus |
| 21 | Spielerausstieg und Folgezustand | Kein Ausstieg für ältere Turniere |
| 22 | Begrenzte Round-Robin-Konfiguration | Bestehende Etappen behalten ihre bisherige Konfiguration |
| 23 | Kein eigenständiger JSON-Schemawechsel in der Release-Historie belegt | Bekannte Felder bleiben erhalten |
| 24 | In `v1.0.3+3` als Versionsstand verwendet; die Serialisierung enthält zusätzlich explizit `countsForRanking` | Nur mit exakt übereinstimmender v22-Sicherung als belegter Recovery-Fall lesbar |
| 25 | Strukturell unveränderte Serialisierung; neue Leser-Grenze verhindert ungeprüftes Schreiben in v24-Dateien | Normales Lesen und Schreiben |
| 26–44 | Weitere featurebezogene Feld- und Migrationsschritte; im Quelltext nicht einzeln dokumentiert | Bestehende Felder bleiben über Model-Defaults lesbar |
| 45 | Strategie und Einschätzungen für begrenztes Round-Robin je Gruppe | Alte Turniere nutzen `elo` und leere Bewertungen |
| 46–52 | Weitere featurebezogene Feld- und Migrationsschritte; im Quelltext nicht einzeln dokumentiert | Bestehende Felder bleiben über Model-Defaults lesbar |
| 53 | Konfigurierbare Tie-Breaker sowie Swiss-Median-Buchholz | Alte Swiss-Tie-Breaker erhalten die bestehende Buchholz-Regel; explizite neue Auswahlen bleiben erhalten |
| 54 | Persistiertes Protokoll knapper Qualifikationsentscheidungen | Ältere Turniere starten mit leerem Entscheidungsprotokoll; bestehende Phasen und Ergebnisse bleiben unverändert |
| 55 | Stabile IDs für Turnierteilnehmer | Fehlende IDs werden beim Lesen deterministisch aus Profil-ID oder lokalem Namen ergänzt; die Originaldatei wird wie üblich erst beim Speichern migriert |
| 56 | Reproduzierbare Swiss-Erstrundenpaarung mit gespeicherter Methode, Seed und Algorithmusversion | Bestehende Swiss-Phasen ohne diese Felder behalten Algorithmusversion 1; neue Phasen verwenden Algorithmusversion 2 und einen bei der Turniererstellung gespeicherten Seed |
| 57 | Qualifikationsentscheidungen mit Fingerprint ihrer Eingaben | Ältere manuelle und zufällige Grenzentscheidungen ohne Fingerprint gelten als nicht mehr verifizierbar und werden bei der nächsten Korrektur neu entschieden |
| 58 | Ergebniszustand für regulär, Remis, Walkover, Aufgabe, Abbruch und Annullierung | Alte Scores bleiben regulär; unentschiedene KO-Altresultate werden als offen/wiederholungsbedürftig behandelt; legacy Annulierungen bleiben ohne Wertung |
| 59 | Teilnahme-ID bei Bestleistungen | Ältere Bestleistungen ohne Teilnahme-ID bleiben lesbar und können weiterhin über Profil-ID/Name angezeigt werden; neue lokale Teilnehmer gleicher Namen werden getrennt gespeichert. |
| 60 | Kollisionsfreie Migration alter gleichnamiger Turnierteilnahmen | Fehlende IDs werden turnierbezogen und pro Eintrag aus der ursprünglichen Teilnehmerposition abgeleitet. Listen in Laufzeitgruppen und Matchverweise erhalten dazu passende getrennte IDs. Bereits gespeicherte IDs bleiben unverändert. |

Der veröffentlichte Tag `v1.0.3+3` setzte die Versionskonstante auf 24;
`v1.0.4+4` senkte sie ohne eine entsprechende JSON-Migration auf 23 zurück.
Das war eine Lesergrenzen-Regression, nicht ein belegter Schema-Rückschritt:
`CreatedTournament`-Serialisierung blieb strukturell kompatibel; v1.0.3 schrieb
`countsForRanking` explizit und die v1.0.5-Leser erhält dieses Feld. Die
v1.0.7-Lesergrenze wurde auf 24 zurückgesetzt, obwohl eine sichere Recovery für
diesen eng belegten Fall eine passende `.v22.bak` voraussetzt. Schema-24-Dateien
werden daher nur akzeptiert, wenn `tournaments.json.v22.bak` existiert, selbst
Schema 22 ausweist und nach strukturellem JSON-Vergleich (nur
`schemaVersion` ausgenommen) exakt übereinstimmt. Größenlimits gelten für beide
Dateien; Backup-Dateien werden nicht verändert. Ohne passende Sicherung oder
bei jeder Abweichung bleibt die Originaldatei unverändert und wird mit klarer
Diagnose abgelehnt. Der Backup-Export enthält diese Proof-Datei ebenfalls.
Ein belegter v24-Speicher wird beim nächsten Schreibvorgang auf Schema 25
angehoben, nachdem die bisherige Originaldatei zusätzlich als `.bak` gesichert
wurde.

Die markierten historischen Lücken sind absichtlich kenntlich gemacht und
sollten bei einer Änderung dieser alten Formate nur anhand nachprüfbarer
Migrationen und Fixtures ergänzt werden. Diese Chronik behandelt ausschließlich
den Turnierspeicher; andere Feature-Speicher besitzen eigene Versionen.
