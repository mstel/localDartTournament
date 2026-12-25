# Turniersystem: technische und fachliche Referenz

**Zielstand:** Release `v6.0.6+213`

**Turnierdaten-Schema:** `TournamentStorage.schemaVersion == 60`

**Zweck:** belastbare Arbeitsgrundlage für eine unabhängige Prüfung von Regeln,
Kombinationen und möglichen Fehlerfällen.

> Diese Referenz beschreibt den Prüf-/Zielstand für v6.0.6+213,
> nicht ein normatives Regelwerk und keine Garantie, dass jede Kombination
> bereits durch einen Integrationstest abgedeckt ist. Bei Abweichungen sind
> Engines, Modelle und Tests maßgeblich. Die vorhandene
> [`APP_DOKUMENTATION.md`](APP_DOKUMENTATION.md) trägt einen älteren
> Versionsstand und sollte nicht als aktuelle Quelle für Turnierregeln
> verwendet werden.

## 1. Umfang und Architektur

Das Turniersystem umfasst Turniererstellung, Phasenplanung, Live-Durchführung,
Ergebnis-/Tabellenansichten, Turnierleitung, Zweitmonitor und Abschlusswertung.
Spieler- und Teammodelle, Ranglisten-Elo, Bestleistungen und optionaler
Live-Webzugriff sind angebunden, aber besitzen teilweise eigene Features und
Speicher.

Der Ablauf ist konfigurations- und laufzeitgetrennt:

1. `TournamentStage` beschreibt die geplante Phase: Typ, Gruppen, Format,
   Setzregeln, Qualifikation, Tie-Breaker und weitere Optionen.
2. `TournamentRunStage` enthält den tatsächlichen Laufzeitbaum mit Gruppen,
   Begegnungen, Paarungen, Ergebnissen und Fortschritt.
3. `ProductionTournamentRuntime` und die Turnierlaufzeit bauen und propagieren
   Begegnungen. Die Simulations-/Vorschaupfade verwenden diese Laufzeit, statt
   eine getrennte Turnierlogik zu implementieren.
4. `TournamentStorage` serialisiert das Turnier als versioniertes JSON. Ein
   Phasen- oder Matchwechsel aktualisiert persistierte Laufzeitdaten.

Wichtige Fundstellen:

- [Domain-Modelle](../lib/features/tournaments/domain/tournament_models.dart)
- [Turnier-Engine](../lib/features/tournaments/domain/engines/tournament_engine.dart)
- [Gruppenmodus](../lib/features/tournaments/modes/groups/tournament_mode_groups.dart)
- [Swiss-Engine](../lib/features/tournaments/modes/swiss/swiss_engine.dart)
- [Qualifikationsplan](../lib/features/tournaments/domain/engines/qualification_plan_engine.dart)
- [Gruppenwertung](../lib/features/tournaments/domain/engines/group_standings_engine.dart)
- [Tie-Breaker-Engine](../lib/features/tournaments/domain/engines/group_tie_breaker_engine.dart)
- [Live-Turnierlauf](../lib/features/tournaments/presentation/pages/tournament_run_page.dart)
- [Turnierspeicher](../lib/features/tournaments/data/tournament_storage.dart)

Die Architektur ist noch nicht vollständig in unabhängige Dart-Libraries
aufgeteilt. Ein Teil der Seiten, Mode-Builder und Hilfsfunktionen ist über
`lib/tournament_workspace.dart` als `part` gekoppelt. Die Domain-Modelle,
mehrere Engines und ein Teil der Widgets sind bereits eigenständige Libraries.
Die gemeinsamen KO-Modus-Hilfsfunktionen liegen inzwischen als echte Library
unter `features/tournaments/modes/common/tournament_mode_common.dart` und
werden explizit importiert. Die übrigen `part`-Abhängigkeiten sind nicht
aufgelöst; der Refactor bleibt schrittweise.
Für ein Audit deshalb bei privaten Helfern im Workspace auch die aufrufenden
Pages untersuchen.

## 2. Turnier und Phasenkonfiguration

Ein Turnier enthält Teilnehmer, eine geordnete Liste von Phasenkonfigurationen
(`stages`) sowie die dazugehörigen Laufzeitphasen (`runStages`). Die nächste
Phase erhält Teilnehmer aus dem Ergebnis der vorherigen Phase; eine explizite
Qualifikations-Playoff-Phase ist eine Sonderform, weil sichere Qualifizierte
die Playoff-Partien überspringen.

### Teilnehmer

- Einzelspieler können mit einem Spielerprofil oder als lokal erzeugte
  Turnierteilnehmer aufgenommen werden.
- Ein `TournamentPlayer` kann auch ein Team mit Mitgliedern enthalten.
- Im Kratzer-Modus können zusätzlich einzelne Teilnehmer mit einer von der
  Gruppe abweichenden Startzahl an Leben beitreten.
- Wenn Teilnehmer oder Phase nach Beginn geändert werden, muss die Laufzeit
  berücksichtigen, ob abhängige Paarungen/Ergebnisse ungültig werden. Das ist
  nicht gleichbedeutend mit einem freien Überschreiben des Turniers: Der
  Erstellungs-Controller verweigert ein vollständiges Überschreiben, wenn
  bereits Ergebnisse existieren.

### Turnierweite Einstellungen

| Feld/Einstellung | Auswirkung |
|---|---|
| Name, Notizen, Turnierdatum | Identifikation, Darstellung und zeitliche Zuordnung des Turniers. |
| `boardCount`, Boardnamen, Live-Board-URLs, gesperrte Boards | Zahl/Bezeichnung nutzbarer Boards; gesperrte Boards werden bei Zuweisung und Vorschlägen ausgeschlossen. |
| `countsForRanking`, `rankingIds` | Steuert, ob Ergebnisse in eine lokale Rangliste einfließen. Das Modell persistiert höchstens eine Ranglisten-ID. Wertung ist für Team- und Kratzer-Turniere in der Creation-UI deaktiviert. |
| `tieBreakEloRatings` | Snapshot für Elo-Tie-Breaker; wird nicht mit der aktuellen Elo nach dem Turnier ersetzt. |
| `tournamentSettings` | Rückstandshinweise, Audio/Ansagen, Signalton und optionales Live-Web-Opt-in; diese Werte verändern keine Matchresultate. |
| Director-/Schedule-Einstellungen | Turnierbezogener dynamischer/fester Modus, Boardzuweisung, globale Warteliste und manuelle Spielreihenfolge. App-weite phasenabhängige Standardwerte liegen getrennt in versionierten Benutzereinstellungen (siehe Abschnitt 11). |
| `secondScreenLayouts`, `secondScreenDefaultLayouts` | Benutzerdefinierte und phasenbezogene Zweitmonitor-Layouts. |
| `plannedMinimumMinutes`, `plannedMinutes`, `plannedMatches`, `planningParameterSnapshot` | Gespeicherte Schätzwerte und die Parameterbasis, mit der diese berechnet wurden. Sie sind keine nachträgliche Garantie tatsächlicher Dauer/Partien. |
| Start/Ende/Pause, `activeStageIndex`, abgeschlossene Phasen | Laufstatus und Zeitmessung; getrennt von Phasenkonfiguration und tatsächlichen Matchdaten. |

### Spiel- und Matchformat

`TournamentGameFormat` speichert:

| Einstellung | Wirkung |
|---|---|
| Spieltyp | `x01` oder `cricket` |
| X01-Startwert | z. B. 301 oder 501 |
| Out-Regel | `single_out`, `double_out` oder `master_out` |
| Double-In | verlangt Double-In, sofern für das Spiel ausgewertet |
| Legs | Best-of-Leg-Distanz |
| Sets | Best-of-Set-Distanz; jedes Set hat wiederum die konfigurierte Leg-Distanz |

Die unterstützten Best-of-Leg-Werte im Modell sind ungerade Zahlen von 1 bis
101. Draw-fähige Formate sind auf ein Set mit gerader Leg-Distanz begrenzt;
reguläre Best-of-Leg-Werte sind ungerade Zahlen bis 101. Die zentrale
`MatchResultPolicy` verlangt vor dem Speichern einen Sieger für KO-Matches und
Stechen und validiert sowohl Legs als auch Sets. Ergebnisdialog, persistentes
Ergebnis-Repository, Simulation und native Challonge-Importe verwenden die
zentralen Ergebnis-/Outcome-Regeln. Beim Laden alter Turniere normalisiert
`CreatedTournament.fromJson` ungültige gespeicherte Ergebnisse zu
„nicht gespielt“. Backup-Wiederherstellung schreibt geprüfte Dateien zurück;
Turniere werden anschließend über denselben Storage-/Model-Ladepfad geladen
und normalisiert. Importierte Challonge-Archive besitzen teils kein
zuverlässiges ursprüngliches Matchformat: Dort werden Sieger und Ergebnisart
geprüft, Leg-/Set-Scores aber bewusst nicht gegen ein lokales Standardformat
umgedeutet. Für diese historischen Werte lässt sich die ursprüngliche
Formatvalidierung daher nicht nachträglich garantieren.

Format ist phasenbezogen, nicht global: Gruppen-/Swiss-Phase, KO-Phase und
Tie-Break-Stechen können eigene Formate haben. Ein Playoff, das automatisch
aus einer Gruppenphase entsteht, übernimmt das Format der Quellphase.

### Gruppenverteilung und Setzung

Konfigurierbar bzw. im Modell gespeichert sind Gruppenzahl/-größen,
Gruppen-Slot-Reihenfolge, Zuweisungsmodus und ein optionales Los beim Start.
Der Gruppen-Zuweisungsmodus kennt `manual`, `strengthLevels`, `balanced`,
`alphabetical` und `random`. Eine gespeicherte Spielerliste kann zunächst nur
eine vorläufige alphabetische Gruppenzuordnung darstellen. „Manuell noch nicht
zugewiesen“ ist für die Oberfläche relevant, wenn mehr als eine Gruppe
existiert; das gilt für Round-Robin- und Swiss-Gruppen gleichermaßen. Die
Spielstärke-Optionen sind nur auswählbar, wenn das Turnier eine Elo-Rangliste
nutzt und mindestens ein Teilnehmer eine Wertung hat. Teilnehmer ohne Wertung
in einer teilweise bewerteten Rangliste werden mit 1000 Elo eingeordnet. Ohne
verfügbare Wertungen steht „Alphabetisch sortieren“ als eigenständige
Zuweisungsoption bereit.

Die Gruppenbezeichnung wird aus der laufenden Gruppennummer als A, B, …, Z,
AA usw. gebildet. Bei manueller Gruppenslot-Reihenfolge müssen Teilnehmer
eindeutig und mit den Gruppengrößen vereinbar zugeordnet sein; eine ungültige
Reihenfolge fällt im Builder auf die automatische Standardbelegung zurück.

## 3. Unterstützte Phasenformen

Die gespeicherte Phasenform und der Spieltyp innerhalb einer Gruppe sind
unterschiedliche Begriffe. `TournamentStage.type` kennt insbesondere
`groups`, `swiss`, `single_knockout`, `double_knockout`,
`triple_knockout`, `kratzer` und `qualification_playoff`. In einer
Gruppenphase kann `groupPlayTypes` je Gruppe auch verschiedene Spielarten
speichern.

### 3.1 Gruppen: Round Robin

Jeder spielt gegen jeden in seiner Gruppe. Mit `n` Teilnehmenden entstehen
ohne Begrenzung `n × (n − 1) / 2` Begegnungen je vollständigem Umlauf.
`groupRoundRobinRepeats` vervielfacht den Umlauf; Werte unter 1 werden beim
Builder auf einen Umlauf angehoben. Die Home-/Away-Reihenfolge wird bei
wiederholten Umläufen getauscht.

Ein optionales positives `groupMaxGamesPerPlayer` begrenzt die Begegnungen pro
Teilnehmer. Dann erzeugt der Zähler höchstens
`floor(n × min(limit, (n − 1) × repeats) / 2)` Begegnungen. Der Builder verwendet
`LimitedRoundRobinEngine`, einschließlich Matchmaking-Strategie und optionaler
Ratings. Das ist weiterhin ein begrenztes Liga-/Round-Robin-Format und kein
Swiss: die festgelegten Gegner werden nicht nach jedem Rundenergebnis neu
gepaart.

Die Matchmaking-Strategie hat im Modell `elo` als Default; die ausgewählten
Ratings werden separat gespeichert. Welche Strategieoptionen die aktuelle
Oberfläche anbietet, ist zusätzlich anhand des Creation-Widgets zu prüfen.

### 3.2 Gruppen: Schweizer System (Swiss)

- Swiss wird als eigene Phasenform dargestellt, verwendet im Lauf aber
  `TournamentGroup`-Gruppen mit `playType == 'swiss'`.
- Eine Swiss-Gruppe benötigt mindestens 3 Teilnehmende. Mehrere unabhängige
  Swiss-Gruppen sind möglich.
- Die Rundenzahl wird vorab durch `groupRoundRobinRepeats` gespeichert und ist
  durch `SwissEngine.maximumRounds` begrenzt. Gerade Teilnehmerzahlen sind auf
  `N - 1`, ungerade auf `N` Runden beschränkt. Dadurch kann jeder mögliche
  Gegner mindestens einmal eingeplant werden; Wiederholungen bleiben möglich,
  wenn keine vollständige wiederholungsfreie Paarung gefunden wird. Zusätzlich
  begrenzen 500 vorab angelegte Match-Slots die tatsächliche Materialisierung
  pro Phase. Für `n` Teilnehmer sind je Runde `floor(n / 2)` reale Partien
  plus ggf. ein Freilos vorgesehen.
- Sieg: 3 Matchpunkte; Unentschieden: je 1 Punkt; Niederlage: 0. Ein Freilos
  vergibt 3 Punkte, erhöht aber weder gespielte Partien noch Legs.
- Die nächste Runde wird erst gepaart, wenn alle Partien der vorigen Runde
  entschieden oder anderweitig aufgelöst sind. Ergebnisse früherer Runden
  beeinflussen spätere Runden; eine Korrektur invalidiert nachfolgende
  Paarungen/Ergebnisse.
- Wiederholungsgegner werden durch rückwärtssuchendes Pairing vermieden.
  Vorrangig werden punktnahe Gegner gepaart; bei ungeradem Feld erhält ein
  möglichst niedrig platzierter Spieler ohne früheres Freilos ein Freilos.
- Die Erstrunde kann Teilnehmerreihenfolge, gespeicherte Zufallsauslosung oder
  Elo-Setzliste verwenden. Zufallsmethode, Seed und Algorithmusversion werden
  gespeichert; unbekannte Methoden und nicht unterstützte Algorithmusversionen
  werden mit einer klaren Diagnose abgewiesen.
- Die Paarungssuche unterscheidet ein ausgeschöpftes Suchbudget von einer
  nachgewiesen unmöglichen wiederholungsfreien Paarung.

Swiss ist eine Darts-Adaption der Grundidee, kein zertifiziertes FIDE-Dutch-
System. Schach-Farbregeln werden nicht abgebildet. Details und bekannte
Sonderregeln stehen in [swiss.md](swiss.md).

### 3.3 Gruppen: Mini-KO, Doppel-KO und Triple-KO

In einer Gruppenphase kann eine Gruppe statt Liga/Swiss ein
Eliminationsformat verwenden:

- `mini_knockout`: einfache Eliminierung innerhalb der Gruppe.
- `double_knockout`: zwei Niederlagen bis zum Ausscheiden.
- `triple_knockout`: standardmäßig drei Niederlagen bis zum Ausscheiden.

Die Qualifikationsplanung bestimmt, bis zu welchem Rang die Gruppe
Teilnehmende liefern muss. Das ist wichtig: Der Gruppenbaum muss nicht immer
einen vollständigen Turniersieger bestimmen, wenn nur mehrere obere Ränge
weitergehen. Optionale Platzierungsspiele werden nur für Single-KO-Gruppen
angelegt; Doppel-/Triple-KO-Gruppen verwenden ihre jeweilige Eliminations-
Ranglogik.

### 3.4 Einfaches KO

Single Elimination: eine Niederlage beendet den Weg im Hauptraster. Der Baum
wird auf eine passende Zweierpotenz erweitert; nicht besetzte Slots sind
Freilose/Auto-Advances. Das Ergebnis des Matches befüllt den nächsten
Rundenslot. Der Standard-Seed-Order versucht hohe Seeds voneinander zu trennen.

`placementPlaces` kann zusätzliche Plätze wie 3, 5 oder 7 ausspielen. Die
`PlacementEngine` baut nur die zu den gewählten Platzierungen nötigen
Verliererpfade. Sie modelliert Eingänge explizit als Gewinner oder Verlierer
vorheriger Matches. Wenn sich ein Quellmatch ändert, werden abhängige
Platzierungsergebnisse zurückgesetzt.

### 3.5 Doppel-KO

Teilnehmer starten im Winners Bracket. Erste Niederlage führt ins Losers
Bracket; die zweite Niederlage scheidet aus. Gewinner werden entlang des
Winners Bracket weitergeleitet, Verlierer fallen in definierte Losers-
Bracket-Runden. Die Finals sind getrennt markiert.

Ein Folgerunden-Slot wird erst besetzt, wenn die Quellpartie feststeht: Sie
muss ein Ergebnis haben oder ein echtes Freilos sein. Ein nur teilweise
besetztes Match gilt ausdrücklich nicht als Freilos, obwohl `allowsBye` im
Doppel-KO an allen Matches gesetzt ist. Bis zur Entscheidung zeigt der Baum die
Quellenbeschriftung („Gewinner Spiel N“); vorläufige Spielernamen werden nicht
in spätere Runden geschrieben.

Das Grand Final tritt Gewinner des Winners Bracket gegen Gewinner des Losers
Bracket. Ist `finalEndsTournament == false` und der Losers-Bracket-Spieler
gewinnt das Grand Final, wird ein Reset Final angesetzt, weil beide dann
entsprechend dem Doppel-KO-Prinzip wieder eine Niederlage haben. Ist
`finalEndsTournament == true`, wird diese Reset-Final-Bedingung übersprungen.
Die Bracket-Ansicht gruppiert Runden anhand dieser Label und Quellbeziehungen.

### 3.6 Triple-KO / Mehrfachelimination

Triple-KO verwendet eine obere Gewinnerlinie und darunter nach Verlustzahl
gestaffelte Brackets. Die Engine kann eine Verlustgrenze von 2 bis 10
verarbeiten; die UI-Phasenform „Triple-KO“ setzt die übliche Grenze 3.
Verlierer werden anhand ihrer Verlustzahl in die nächste Auffanglinie
weitergegeben. Wie im Doppel-KO werden Slots nur aus feststehenden Quellen
besetzt; ein teilweise besetztes Match wird nicht als Freilos gewertet. Der Finalpool wird nach Niederlagen sortiert; ausgeschieden
wird nach Erreichen der Verlustgrenze. `finalEndsTournament` kann die
Turnierbeendigung im Finale vorziehen.

### 3.7 Qualifikations-Playoff

Ein Playoff aus einer Gruppenphase wird nicht zwangsläufig als vollständiger
KO-Baum mit einer einzigen Runde gebaut. Das Schema legt getrennt fest:

- bereits sicher qualifizierte Teilnehmer,
- Playoff-Kandidaten,
- Zahl der Playoff-Sieger, die noch Plätze erhalten.

Die `QualificationPlayoffBracketEngine` verkleinert jede Runde gezielt auf
die gewünschte Siegerzahl. Freilose werden rechnerisch in die Zielgröße
eingebaut. Die Eingangsreihenfolge bestimmt, wer diese Freilose erhält.
Kandidaten werden über Gruppenplatz und Gruppennummer sortiert und von den
Extremen gepaart (z. B. bester Kandidat gegen den Kandidaten mit dem
niedrigsten Rang). Frühere Begegnungen zwischen Kandidaten werden bei der
Erstpaarung berücksichtigt, um Wiederholungen möglichst zu vermeiden.

## 4. Gruppenwertung und Tie-Breaker

Die Reihenfolge der Tie-Breaker ist pro Phase gespeichert; es wird von links
nach rechts das erste unterscheidende Kriterium angewendet. Für neue Gruppen-
und Swiss-Phasen werden Reihenfolge und Standardaktivierung je Kriterium
separat in den Nutzereinstellungen verwaltet. Neue Defaults aus
dem aktuellen Domain-Modell:

| Spielart | Standardreihenfolge |
|---|---|
| Normale Gruppe | Matchpunkte → Leg-Differenz → gewonnene Legs → direkter Vergleich → Median-Buchholz → Elo |
| Swiss | Matchpunkte → Buchholz → Leg-Differenz → gewonnene Legs → direkter Vergleich → Median-Buchholz → Elo |

Alte explizit gespeicherte Reihenfolgen bleiben bei der Deserialisierung
erhalten; Defaults sind keine rückwirkende Regeländerung für jedes alte
Turnier. Für historische Swiss-Daten existieren Tie-Breaker-Konfigurations-
Migrationen.

Im Phasenformular können Tie-Breaker einzeln hinzugefügt, entfernt und
umgeordnet werden; eine leere Liste bedeutet, dass keine Tie-Breaker in die
Wertung eingehen. Die globalen Einstellungen speichern dagegen eine
vollständige Reihenfolge aller verfügbaren Kriterien und dienen als
Ausgangswert. Die Liste einer bestehenden Phase wird separat im Turnier
gespeichert.

### Metriken im Detail

- **Matchpunkte:** Gruppenwertung zählt Sieg als 3, Niederlage als 0 und ein
  ergebnisloses Unentschieden als je 1. In Swiss kommen 3 Punkte für ein
  Freilos hinzu.
- **Leg-Differenz:** gewonnene minus verlorene Legs.
- **Gewonnene Legs:** kumulierte Legs.
- **Direkter Vergleich:** Zwei Teilnehmer können anhand ihres gewerteten
  Matches verglichen werden. Bei mehreren Gleichplatzierten ist eine
  vollständige Mini-Tabelle erforderlich: jede Teilnehmerpaarung muss ein
  abgeschlossenes, gewertetes Match haben. Die Mini-Tabelle vergleicht
  Matchpunkte, Leg-Differenz und gewonnene Legs. Unvollständige Mini-Tabellen
  werden übersprungen; die nächste aktive Regel greift. Der direkte Vergleich
  ist zwischen getrennten Gruppen nicht anwendbar.
- **Buchholz:** Summe der Matchpunkte gewerteter Gegner. Ein Freilos erzeugt
  einen virtuellen Gegner mit dem Punktestand des Spielers abzüglich der durch
  Freilose gewonnenen 3 Punkte, mindestens 0.
- **Median-Buchholz:** Gegnerpunktesumme, bei mindestens drei berücksichtigten
  Gegnern ohne höchsten und niedrigsten Wert. Bei weniger Gegnern werden alle
  vorhandenen Werte addiert.
- **Elo:** absoluter vor dem Turnier gespeicherter Ranglisten-Snapshot, kein
  während der Gruppenphase fortlaufend berechneter Wert. Nur vergleichbar,
  wenn beide Seiten einen Snapshot-Wert besitzen. Ranglisten-Elo wird nur
  geladen, wenn Ranglistenwertung aktiv ist und die Teilnehmer Einzelspieler
  sind.

Bei gruppenübergreifenden Zusatzplätzen werden Matchpunkte pro gewerteter
Partie (inklusive Freilos), Leg-Differenz und Legs pro gespielter Partie,
Buchholz pro gewertetem Gegner und Median-Buchholz pro nach dem Median
berücksichtigtem Gegner verglichen. Elo bleibt absolut. Ein Kriterium ohne
gültigen Nenner auf einer Seite wird übersprungen. In der Tie-Breaker-Engine
werden Quotienten kreuzmultipliziert verglichen, nicht durch gerundete
Dezimalanzeigen.

Stechen und statistisch gewertete Gruppenpartien sind verschieden: als
`isDecider` markierte Matches beeinflussen weder reguläre Tabelle noch
Swiss-Paarungshistorie oder Matchstatistiken. Decider entscheiden nur den
Qualifikationsvergleich, für den sie erstellt wurden.

## 5. Weiterkommen: Regelmodell und Grenzfälle

Die Planung wird in `QualificationPlanEngine` aus Gruppengrößen,
Gesamtzahl der gewünschten Qualifizierten, automatischer/manueller Verteilung
und den markierten Tabellenplätzen berechnet. Die Gesamtzahl wird auf die
Gesamtteilnehmerzahl begrenzt.

Vier Statuswerte können für Gruppenplatzierungen gespeichert sein:

| Status | Fachliche Bedeutung |
|---|---|
| `fixed` | Der Rangplatz in dieser Gruppe qualifiziert direkt. |
| `comparison` | Der Platz konkurriert gruppenübergreifend mit demselben Rang in anderen berechtigten Gruppen um Zusatzplätze. |
| `playoff` | Dieser Rang wird Kandidat eines Qualifikations-Playoffs. |
| `eliminated` | Dieser Rang ist in der aktuellen Regel nicht qualifiziert. |

### Verteilungsregeln

- **Automatic:** verteilt zunächst möglichst gleich viele feste Plätze pro
  Gruppe. Restplätze werden nach der wirksamen automatischen Regel verteilt.
- **Best rank:** vergleicht den gleichen Tabellenrang über Gruppen hinweg.
  Gruppen unterschiedlicher Größe erhalten dadurch keinen automatischen
  Größenbonus.
- **Larger group:** weist zusätzliche feste Plätze vollständigen
  Gruppengrößenstufen zu, soweit möglich. Reicht die Restzahl nicht für die
  gesamte Stufe, bleibt ein Vergleichsplatz übrig.
- Bei gleich großen Gruppen ist `larger_group` nicht sinnvoll und wird auf
  `best_rank` zurückgeführt. Eine einzelne Gruppe benötigt keinen
  gruppenübergreifenden Vergleich; die UI/Engine kann deshalb stattdessen
  direkte feste Plätze berechnen.
- Die Vorempfehlung hängt von Gruppengrößen und Qualifikationszahl ab:
  klare/teilbare Verteilung kann `automatic` bleiben, Restplätze können `best_rank`
  empfehlen und ungleiche Gruppengrößen können `larger_group` empfehlen.

Im manuellen Modus lassen sich feste Plätze je Gruppe, ein Rang für
Zusatzplätze, die Anzahl Zusatzplätze und Gruppen für den Vergleich einstellen.
Playoff-Kandidaten und Playoff-Siegerzahl werden separat berücksichtigt.
Validierung meldet unter anderem ungerade Playoff-Kandidatanzahl, zu viele
feste Plätze, fehlende Vergleichsgruppen und eine Summe, die nicht exakt der
gewünschten Qualifikationszahl entspricht.

### Wann wird ein Gleichstand abgefragt?

Der Phasenabschluss fragt nicht nach jeder identischen Tabellenposition.
`_groupsWithUnresolvedQualificationTie` prüft erst nach Abschluss aller
gewerteten Gruppenpartien und nur an Grenzen, an denen Statusklassen wechseln:

- innerhalb einer Gruppe zwischen direkt qualifiziert/nicht direkt
  qualifiziert,
- zwischen Vergleichsplatz und nicht vergleichsberechtigtem Platz,
- beim letzten tatsächlich verfügbaren gruppenübergreifenden Vergleichsplatz,
- an einer Playoff-/Ausscheidungsgrenze.

Ein Gleichstand unter Spielern, die alle sicher weiterkommen, erzeugt damit
kein überflüssiges Stechen. Ebenso muss kein exaktes Tabellenranking für alle
Ausgeschiedenen hergestellt werden, wenn diese Reihenfolge keine
Qualifikationsentscheidung beeinflusst.

### Möglichkeiten bei offenem Qualifikationsgleichstand

Wenn alle aktiven Regeln die Grenze nicht eindeutig entscheiden, sind
verfügbar:

1. **Stechen:** Ein Zweiergleichstand erhält ein direktes
   Entscheidungsspiel im konfigurierten Tie-Break-Format. Bei drei oder mehr
   betroffenen Spielern kann die Turnierleitung ein Mini-Round-Robin mit allen
   Paarungen wählen. Für drei oder vier Spieler gibt es zusätzlich ein
   gemeinsames Match mit manuell ausgewähltem Sieger. Beide Spielformen werten
   das Ergebnis nicht in die reguläre Gruppentabelle ein. Löst das Stechen die
   Grenze nicht vollständig auf, bleiben abgeschlossene Decider erhalten und
   die verbliebenen Gleichstehenden können erneut entscheiden.
2. **Zufall:** Es wird ein Zufalls-Seed pro betroffener Gruppe gespeichert;
   aus Turnier-ID, Seed, Gruppe und stabiler Teilnehmerkennung entsteht eine
   reproduzierbare Sortierung. Ein Bestätigungsdialog zeigt das Ergebnis, bevor
   fortgefahren wird.
3. **Manuell:** Die Turnierleitung wählt eine Reihenfolge für die
   Gleichstandsgruppe. Die manuelle Reihenfolge wird gespeichert und nur für
   weiterhin durch die aktiven Regeln gleich bewertete Spieler herangezogen.
4. **Abbrechen/Regeln anpassen:** Es kann zunächst nicht fortgefahren oder die
   Tie-Breaker-Reihenfolge angepasst werden.

Jede finale Entscheidung wird als `QualificationDecisionRecord` mit Aktion,
Grund, Phase, Teilnehmer-Snapshot, Werten, Seed und/oder Resultaten protokolliert.
Zurücksetzen oder Korrigieren einer früheren Phase muss diese Entscheidung und
alle davon abhängigen Folgepaarungen konsistent invalidieren.

### Allgemeine Gleichstände und Endplatzierungen

Gleichstandsauflösung ist nicht auf Weiterkommensgrenzen beschränkt. Für
gruppenübergreifende Vergleiche, spätere Setzung, Freilose, Platzierungsspiele
und Endränge stehen – abhängig vom jeweiligen Entscheidungspunkt – manuelle
Reihenfolge, gespeicherte Zufallsauslosung und direkte Entscheidungsspiele zur
Verfügung. Bei Mehrpersonengleichständen kann die Leitung zwischen einem
Mini-Round-Robin und einem gemeinsamen Spiel mit bis zu vier Teilnehmenden
wählen.

Konfiguration und Ergebnisdaten bleiben getrennt: `TournamentStage` speichert
den gewählten Auflösungsmodus; `qualificationDecisionLog` enthält die
Entscheidung mit stabilen Teilnehmer-IDs, Aktion, Seed beziehungsweise
Matchresultaten und einem Fingerprint der zugrundeliegenden Laufzeitdaten.
Ändern sich Ergebnisse oder Regeln, wird eine nicht mehr passende Entscheidung
nicht für die Rangfolge verwendet. Gruppenübergreifende Reihenfolgen werden
nicht in `TournamentGroup.tieManualOrder` abgelegt.

## 6. KO-Setzung, Bäume und Platzierungen

KO-Phasen können Teilnehmerzahl, Weiterkommen, Bracket-Größe, Freilose,
Slot-Reihenfolge und Seeding-Modus speichern. In der UI bzw. im Modell
vorkommende Modi sind feste Kreuzsetzung (`cross`), Zufall (`random`),
zufällige Gruppenkreuzung (`random_cross`), Elo (`elo`) und manuelle
Slot-Reihenfolge (`manual`). Die verfügbare konkrete Option hängt davon ab, ob
die Phase aus Gruppen kommt und ob die nötigen Elo-Daten vorhanden sind.

Bei Gruppenqualifizierten kann `cross` gruppenübergreifend nach Rang
setzen; die Gruppen-Bye-Seeding-Engine weist außerdem Seeds/Byes unter
Berücksichtigung der vorherigen Tabellen zu. Ein manueller Slot-Order wird
validiert; ungültige Werte werden nicht blind übernommen. Ein Ziehen beim
Start (`knockoutDrawOnStart`) kann die gespeicherte Reihenfolge durch eine
Auslosung ersetzen. Für Single-KO wird der Baum aus Siegern fortgeschrieben;
für Mehrfach-KO sind Verliererpfade genauso relevant.

### Platzierungsspiele

Im KO können optionale Platzierungen konfiguriert werden, insbesondere 3, 5,
7 und weitere explizit gewählte Ränge. Nicht jeder Turnierbaum benötigt
vollständige Trostrunden. `PlacementEngine` verfolgt nur die erforderlichen
Gewinner-/Verliererpfade, um die markierten Plätze zu bestimmen.

### Abschlusskriterien

- Einfaches KO endet regulär, wenn das letzte entscheidende Match einen Sieger
  hat.
- Mehrfachelimination endet bei nur noch einem aktiven Spieler oder wenn die
  konfigurierte Anzahl Weiterkommender erreicht ist.
- Doppel-KO kann ein Reset Final benötigen, sofern das Finale den gesamten
  Lauf nicht ausdrücklich beendet.
- Platzierungsmatches werden zusätzlich gewertet, soweit sie Teilnehmer haben
  und noch offen sind.
- Ein Ergebnis zu korrigieren oder die Zahl der Weiterkommenden bzw.
  Platzierungsspiele nachträglich zu ändern kann Folgepaarungen und Ergebnisse
  ungültig machen. Die Laufzeit muss diese Abhängigkeiten zurücksetzen statt
  veraltete Matchresultate auf neuen Paarungen stehen zu lassen.

## 7. Kratzer-Modus

Kratzer ist ein Ausscheidungsformat mit Leben statt klassischem 1-gegen-1-KO.
Jeder Teilnehmer startet mit konfigurierbaren Leben. Ein Kratzer vermindert
sein Restleben; bei 0 scheidet er aus. Spieler können vorab bereits
Startkratzer haben. Ein Match enthält 2 bis 6 Spieler; eine Person erhält
entsprechend der Ergebnisregel den Kratzer.

Konfiguration in `TournamentStage`/Laufzeit:

- Leben/Eliminationsgrenze (`lossLimit`, UI-Default 3).
- Feste Teilnehmerzahl pro Board (2–6) oder automatische gleichmäßige
  Verteilung über verfügbare Boards.
- Gleichstandverhalten: letzter Spieler mit höchster Punktzahl oder alle
  Spieler mit höchster Punktzahl erhalten den Kratzer.
- Paarung nach ähnlichem Kratzer-/Lebensstand bevorzugen.
- Wiederholte Begegnungen vermeiden.
- „Bis zum Ausscheiden spielen“: eine Gruppe, in der niemand ausgeschieden
  ist, kann auf dem Board fortgesetzt werden; freie Boards/übrige Spieler
  können parallel neu gepaart werden.
- Anzeige der Leben als minimalistisch, Kratzer oder Herzen.
- Bonusleben für 180 oder High Finish.
- Teilnehmerbezogene Handicaps: Liste von Bezeichnungen plus Zuordnung,
  bearbeitbar während des Turniers.

Die Kratzer-Engine berechnet aktive Spieler aus Startkratzern, Kratzern,
manuellen Lebensänderungen und Bonusleben. Pairing versucht bei aktivierten
Präferenzen den Lebensstand auszugleichen und Wiederholungen zu reduzieren.
„Vermeiden“ ist eine Optimierungspriorität; nicht als mathematische Garantie
für beliebig lange Turniere dokumentieren. Eine Zeit-/Fortschrittsvorschau
weist Minimum und Maximum aus, weil die tatsächliche Partieanzahl vom Verlauf
abhängt.

Die Zweitmonitor-Leben-Übersicht sortiert aktive Spieler nach verbleibenden
Leben, zeigt Ausgeschiedene am Ende und begrenzt die Eintragsbreite responsiv.
Die Kratzer-Tabelle sortiert dieselben aktiven Spieler und blendet
Ausgeschiedene dort aus. Handicap-Zuordnungen werden anhand der stabilen
Teilnehmerliste gelesen; fehlt ein passender Index, wird kein Handicap
angezeigt.

### Handicap-Regel (für v5.2.0+186 bestätigt)

Handicap-Bezeichnungen und Teilnehmerzuordnungen sind gespeichert und auf
Leitungs-/Zweitmonitoransichten sichtbar. Eine Aktion verteilt neue zufällige
Handicap-Bezeichnungen unter den Teilnehmern. Diese Zuordnungen sind reine
Hinweise: Sie verändern weder Spielbedingungen noch Leben, Punkte oder
Ergebnisse. Die Zufalls-Neuzuordnung wird ausschließlich über die sichtbare
Schaltfläche ausgelöst und nie nach einem Match automatisch gestartet.

## 8. Laufende Durchführung, Ergebnisse und Regeln ändern

Ein Match speichert Teilnehmer, Leg-/Set-Ergebnis, Rundennummer,
Boardzuweisung, Start-/Endzeit, gegebenenfalls gestartete Spieler,
Bestleistungen, Hinweise/Achievement-Benachrichtigungen, Rückzugsdaten und
Sonderfelder für Stechen/Platzierung/Kratzer. Unentschiedene Gruppenspiele
können als Draw in die Gruppenwertung eingehen. Bei KO muss ein Sieger
existieren, damit die Weitergabe funktioniert.

Im laufenden Turnier können unter anderem Ergebnisse erfasst/korrigiert,
Partien zurückgesetzt, Phasen zurückgesetzt, Spieler zurückgezogen und
bestimmte Regeln bearbeitet werden. Eine Regeländerung kann bereits
qualifizierte oder abgeleitete Phasen betreffen. Die Anwendung besitzt
Vorschau-/Bestätigungsabläufe für Kaskaden mit verlorenen Ergebnissen und
wiederherstellbaren Snapshots; die genaue betroffene Matchmenge hängt davon
ab, welche Änderung gespeichert wird.

### Turnierleitung und Spielreihenfolge

Die gespeicherten Leitungseinstellungen umfassen unter anderem Boards,
Boardnamen, gesperrte Boards und Gruppenzuweisungen. `boardCount` wird beim
Laden auf 1 bis 64 begrenzt; Boardnummern sind ebenfalls auf diesen Bereich
begrenzt.

Der Spielplan unterstützt drei maßgebliche Modi:

- **Dynamisch:** offene Partien werden für freie Boards laufend neu priorisiert;
  es gibt keine unveränderliche Matchzuweisung.
- **Fest – gruppenbasiert:** gespeicherte Reihenfolge und Gruppenzuordnung zu
  Boards; ist auf dem Gruppenset kein Spiel möglich, kann das Board frei
  bleiben.
- **Fest – turnierweit:** gespeicherte Gesamt-Reihenfolge als Empfehlung;
  vorgezogene Partien sind möglich, ohne die restliche Reihenfolge zu löschen.

### Phasenabhängige Spielplan-Standardwerte

`DirectorModeDefaults` speichert app-weite Leitungsvorgaben in den
Benutzereinstellungen. Schema v2 ergänzt `scheduleDefaultsByStage` mit
separaten Profilen für Gruppen- und Swiss-Phasen mit einer bzw. mehreren
Gruppen sowie KO-Phasen. `DirectorScheduleModes.profileForStage` bestimmt das
Profil aus Phasentyp und tatsächlicher Gruppenzahl. Die passende Vorgabe wird
beim Anwenden der Einstellungen auf ein Turnier sowie beim Phasenwechsel und
beim Wiederöffnen einer Phase aktiviert. Kratzer bleibt von diesen Profilen
ausgenommen und behält seine eigene Spielplanlogik.

Gruppenbasierte Boardzuweisung ist nur bei festen Spielplänen mit mehreren
Gruppen verfügbar. Einzelgruppen- und KO-Phasen normalisieren eine ungültige
Gruppenzuweisung zu „turnierweit optimiert“; im dynamischen Modus wird keine
Boardzuweisung verwendet. Übersicht und Leitung zeigen den aktiven
Spielplanmodus am Spielplan an.

Ältere Benutzereinstellungen und Backups mit Schema v1 bleiben importierbar.
Fehlt darin ein phasenspezifisches Profil, dienen die bisherigen globalen
Spielplan- und Boardzuweisungswerte als Fallback. Neue Backups enthalten die
Profile aus `scheduleDefaultsByStage`; der Turnier-JSON-Schemastand wird dadurch
nicht geändert.

Verfügbare Hinweise können Teilnehmer- und Gruppenrückstand, Spielfortschritt,
Wartezeit und verfügbare Matches berücksichtigen. Schwellenwerte,
prozentbasierter Gruppenvergleich, Sprachausgabe, Namensformat, Vorlesen
weiterer Empfehlungen sowie ein Signalton für Hinweise/freie Boards sind
einstellbar. Sie beeinflussen Leitung/Anzeige, nicht die fachliche
Qualifikation oder Matchwertung.

Ein Matchresultat in einer früheren Swiss-Runde kann spätere Runden ändern;
ein KO-Resultat kann alle folgenden Sieger-/Verlierer-Slots ändern. Undo,
Zurücksetzen und Ergebnisänderungen sind daher keine rein kosmetischen
Aktionen.

## 9. Simulation, Formatfinder und Zeitvorschau

### Formatfinder

Der Formatfinder sucht mögliche Phasenfolgen anhand von Spielerzahl,
Boardzahl, Mindestspielen, Zieldauer bzw. Dauerfenster, aktivierten Modi,
maximaler Phasenzahl, Spiel- und Leg-/Set-Distanz sowie optionalen
Setz-/Elo-Präferenzen. Ein Schätzer erstellt die Laufzeitphasen mit der
Produktionslaufzeit, spielt repräsentative Ergebnisse durch und simuliert
Boardblöcke und Swiss-Rundenwechsel. Er speichert oder verändert nicht den
Turnierentwurf.

Die Kandidatenreihenfolge verwendet getrennte Qualitätskomponenten:
`FormatPriority`, Gegner-Vielfalt und Wiederholungsbegegnungen,
Gruppengrößen-/Spielverteilung, sinnvolle Finalphasengröße, Spieldistanz und
abschließend Zeitnähe. Gruppen- beziehungsweise Swiss-Phasen mit einem
vernünftig dimensionierten KO-Finale sowie eine große Einzelgruppen-Rundphase
ohne Finale bilden die bevorzugten Strukturen. Mehrfach-Round-Robin,
Doppel-KO, lange reine KO-Felder und Triple-KO beziehungsweise Kratzer werden
nachrangig behandelt und erscheinen bei letzterem nur bei ausdrücklicher
Aktivierung. Die Sortierung ist deterministisch und dedupliziert praktisch
gleichartige Kandidaten; Einzelbewertungen bleiben in den
`TournamentFormatSuggestion`-Diagnosefeldern verfügbar.

Mit der Spieldistanz „Egal“ werden verschiedene Leg-/Set-Kombinationen
geprüft. Bo3 und Bo5 erhalten die höchste Präferenz, Bo1 sowie Bo7/Bo9/Bo11
sind nachrangige Ausweichoptionen. Die Einstellung „Spieldistanz verkürzen“
steuert eine explizite Erlaubnis für kürzere Phasendistanzen. Die
Migration kehrt die alte „nicht verkürzen“-Bedeutung semantisch um:
`lockLegsFormat=true` entspricht `shortenLegsFormat=false`, `false` entspricht
`true`. Bei mehreren Wettbewerbsphasen darf eine spätere Phase keine geringere
Leg-/Set-Distanz als die vorherige erhalten.

Eine ausdrücklich gesetzte Gruppenzahl wird als harte exakte Vorgabe geprüft;
andernfalls bleibt die Gruppenzahl eine Obergrenze. Unterstützte neue
KO-Finale ab mindestens vier Teilnehmern erhalten Platz 3 standardmäßig als
Platzierungsspiel; bestehende gespeicherte Phasen werden beim Laden nicht
automatisch verändert.

Reguläre automatische Finalfelder werden bei der Kandidatengenerierung auf
Top 4, Top 8, Top 16 und Top 32 priorisiert. Ungerade oder kleine Felder wie
Top 2, Top 3, Top 5 und Top 7 werden nicht als normale automatische Vorschläge
erzeugt, wenn eine passende saubere Alternative existiert. Explizite
manuelle Qualifikationszahlen bleiben gültige Benutzerentscheidungen und
werden als Ausweichkonfiguration gekennzeichnet. Die „KO-Phase
berücksichtigen“-Einstellung filtert KO- und Qualifikationsspielphasen bereits
während der Generierung; Mehrgruppen-/Swiss-Folgen sind bei aktivierter
KO-Suche Fallback-Kandidaten.

Reguläre automatische Finalfelder werden bei der Kandidatengenerierung auf
Top 4, Top 8, Top 16 und Top 32 priorisiert. Ungerade oder kleine Felder wie
Top 2/3/5/7 werden nicht als automatische Standardlösung erzeugt, wenn eine
sinnvolle gerade Alternative möglich ist. Explizite manuelle Qualifikationszahlen
bleiben harte Nutzerentscheidungen und werden in der Vorschlagsauswahl als
Ausweichkonfiguration gekennzeichnet.

Bei KO-/Mehrfachelimination und Kratzer kann eine Partieanzahl variabel sein;
die Vorschau unterscheidet deshalb Minimum und Projektion. Für Swiss werden
Rundenbarrieren und die konfigurierte Wartezeit berücksichtigt. Die
Ergebnisreihenfolge der repräsentativen Simulation ist keine Prognose des
tatsächlichen Siegers.

**Wichtige Leistungsgrenze:** `TournamentEngine.maximumMatchesPerPhase` ist
500. Der produktive Gruppenphasen-Builder zählt die geplanten Matches aller
Gruppen zuerst und ruft `ensurePhaseCapacity` auf, bevor er Gruppen oder
Matches erzeugt. Die Round-Robin-Engine prüft ihre eigene Matchzahl ebenfalls
vor der Erzeugung. Damit wird auch eine unbegrenzte Round-Robin-Gruppe mit mehr
als 500 Begegnungen kontrolliert abgewiesen; der produktive Builder-Test deckt
diesen Überschreitungsfall ab. `ConfigurationDurationEstimator` bricht eine
automatische Schätzung oberhalb der Grenze zusätzlich kontrolliert ab.
Die Grenze gilt für diese regulären Gruppenphasen- und Engine-Einstiegspunkte,
nicht als universelle Schranke für jeden denkbaren Import, historischen Baum
oder zukünftigen benutzerdefinierten Generator. Die Matchzahl eines
Round-Robin-Plans wird weiterhin quadratisch berechnet; die Überschreitung
wird jedoch durch die Zählung vor der Materialisierung abgefangen.

**Gezielte Laufzeitoptimierungen:** Während eines Ergebnis-Speichervorgangs
wird die Matchliste einmal berechnet und für Startzeit-/Abschlussberechnung
wiederverwendet. Der inkrementelle Cloud-Backup-Upload überträgt geänderte
Objekte in begrenzten Batches mit höchstens vier parallelen Requests; das
Manifest wird erst nach allen erfolgreichen Objekt-Uploads aktualisiert.
Profil-Builds stellen in Flutter DevTools zusätzlich Spans für den
Ergebnis-Checkpoint und die Turnierabschlussgrafik bereit. Das reduziert
unnötige Wiederholungsarbeit bzw. serielle Netzwerkwartezeit; eine Messung auf
dem Vereinsrechner ist nötig, um den realen Zeitgewinn für dessen Datenbestand
zu quantifizieren. Der PNG-Export selbst bleibt synchron gezeichnet und sollte
bei auffälligen Spans separat optimiert werden.

Cloud-Abgleiche führen zusätzlich den content-addressierten Store
`user_settings.json` für Standardwerte, Theme-Modus, Design und Vereinslogo,
Ranglisten-Sortierung, Prioritätshinweise, PDF-/Dashboard-Darstellung,
Tie-Breaker-Aktivierungen und Zweitmonitor-Layouts. Der manuelle Abgleich zeigt
vorher sichtbar an, ob lokale Einstellungen in der Cloud fehlen, unverändert
sind oder abweichen. Nur geänderte Inhalte werden hochgeladen; ein
Exportzeitstempel zählt nicht als Änderung. Lokale Einstellungen werden bei
abweichenden Ständen geschützt und müssen bei gleichzeitig veränderten
Datenständen ausdrücklich aufgelöst werden. Änderungen, die nach der Vorschau
oder während des Downloads erfolgen, brechen den Abgleich ab und verlangen
eine neue Vorschau. Papierkorb und Fehlerlogs sind keine Bestandteile des
Benutzereinstellungs-Stores. Der Turnier-Papierkorb ist seit
Manifestversion 3 ein eigener content-addressed Store und wird gemeinsam mit
Turnierarchiv, aktiver SQLite-Datenbank und Planungseinstellungen unter
demselben CAS-Manifestzeiger synchronisiert. Fehlerlogs bleiben ausgeschlossen.

Die Zeitplanung verwendet standardmäßig fünf Minuten Leerstand je
Boardwechsel. Messwerte zwischen der Partieaktivierung und Ergebniseingabe
werden als Diagnose angezeigt, aber nicht mehr als Empfehlung zur Änderung des
Leerstands verwendet. Zeitoptimierungsempfehlungen betreffen ausschließlich
Minuten pro Leg. Die Genauigkeit dieser Leg-Zeitannahmen wird anhand der
gemessenen Partiezeit im Verhältnis zu den tatsächlich gespielten Legs und
den gespeicherten Minuten pro Leg ausgewiesen; dadurch werden kurze Matches
mit weniger Legs nicht fälschlich als Zeitplanfehler bewertet.

### Simulationsmodus im laufenden Turnier

Die laufende Phase kann mit einem Seed simuliert werden; Aktivierung wählt
einen neuen Seed. Die simulierten Ergebnisse sind Vorschau, werden in
Tabellen/Zwischenständen gezeigt und nicht in die echten Ergebnisse
übernommen, bis der Nutzer übernimmt. Nach abgeschlossener Simulation lässt
sich mit „Mit anderem Seed simulieren“ eine weitere Vorschau erzeugen.
Zurücksetzen, Undo, Fortschritt und Übernahme müssen die Vorschau-/Tabellen-
Caches invalidieren.

Die Simulation kann eine Austiegswahrscheinlichkeit je abgeschlossener
Begegnung einstellen. Der Standard beträgt `0,5 %` und entspricht im Mittel
einem Ausstieg je 200 Begegnungen. Auswählbar sind Rückzug mit Wertung/Nicht-
Wertung der offenen oder aller betroffenen Spiele sowie Disqualifikation
offener Spiele. Die simulierten Ausstiege verwenden denselben
`PlayerWithdrawalService` und dieselben Match-Outcome-Pfade wie die
Produktionsleitung. Undo und wiederholtes Anwenden stellen Match-Ergebnisse,
Teilnehmerstatus und bestehende Bestleistungen kontrolliert wieder her.

Unvorhersehbare Ereignisse sind unabhängig davon mit einer Wahrscheinlichkeit
von standardmäßig `1 %` je simuliertem Match konfigurierbar. Die Ereignisse
umfassen Ergebniskorrektur, Ergebniszurücksetzung, Vorziehen einer Partie und
das nachträgliche Erfassen einer 180. Seed, Ereignisauswahl und Undo verwenden
denselben reproduzierbaren Zufallszustand.

Ergebnisarten werden getrennt ausgewertet:

| Ergebnisart | Wettbewerbswertung | Wettbewerbsstatistik | Bestleistungen | Elo |
|---|---|---|---|---|
| Regulär | Sieger/Niederlage | Vollständig | Tatsächlich erzielt | Normal |
| Unentschieden | Je 1 Matchpunkt | Unentschieden | Tatsächlich erzielt | Unentschieden |
| Walkover | 3:0 Matchpunkte | Walkover-Sieg/Niederlage | Keine neuen | Keine Änderung |
| Aufgabe | 3:0 Matchpunkte | Aufgabe-Sieg/Niederlage | Bereits erzielt bleiben erhalten | Nur bei offiziell gestartetem Match und gültigem Sieger |
| Disqualifiziert | 3:0 Matchpunkte | DQ-Sieg/Niederlage | Bereits erzielt bleiben erhalten | Keine Änderung |
| Abgebrochen · Wiederholung erforderlich | Noch keine Wertung | Noch keine Wertung | Nur nachweisbar erzielte, korrekt zugeordnete Leistungen bleiben erhalten | Keine Änderung |
| Annulliert | Keine Wertung | Keine Wertung | Nur nachweisbar erzielte, korrekt zugeordnete Leistungen bleiben erhalten | Keine Änderung |

**Gemeinsames Stechen ist eine Matchkennzeichnung, keine Ergebnisart.** Es
beschreibt den Zweck einer Partie; ihr Ausgang kann regulär oder unentschieden
sein. Ein Stechen fließt nicht in die reguläre Wettbewerbsstatistik ein,
tatsächlich erzielte und korrekt zugeordnete Bestleistungen bleiben jedoch
erhalten. Bei abgebrochenen und annullierten Partien werden Bestleistungen nur
übernommen, wenn sie tatsächlich erzielt, dem richtigen Spieler zugeordnet und
nachvollziehbar gespeichert wurden.

Gewertete Begegnungen und tatsächlich gespielte Matches werden getrennt
gezählt. Damit bleiben Walkover, Aufgabe und Disqualifikation als eigene
Siege/Niederlagen auswertbar. Ergebnisänderungen löschen vorhandene manuelle
monatliche Leistungswerte nicht automatisch; Bestleistungen werden aus einem
gesicherten Matchbestand nachvollziehbar ergänzt.

Für den aktuellen Betrieb ist die Anwendung für die zentrale Nutzung an
einem Gerät ausgelegt, nicht für konkurrierende Änderungen von mehreren
Geräten. Lokale Sperren und Revisionen verhindern viele Konflikte, ersetzen
aber kein globales transaktionales Compare-and-Swap über sämtliche
Remote-Speicher.

## 10. Zweitmonitor und Live-Präsentation

Der Zweitmonitor kann ein konfigurierbares Layout aus Widgets anzeigen.
Gespeicherte Einträge enthalten Widget-ID, Breiten-/Höheneinheiten,
Zeilenumbruch und Spaltenposition. Zu den im Code benannten Widgetarten
gehören:

- Tabellen/Siegprognose mit Umschalter,
- KO-Turnierbaum,
- Live-Ticker/zuletzt beendete Matches,
- nächste Begegnungen/Boardbelegung,
- Vorschau nächste Phase,
- Fortschritt nach Phasen,
- Hinweise/Empfehlungen,
- Bestleistungen/Highlights,
- Rangliste,
- Mannschaftsvergleich,
- Kratzer-Leben und Handicap-Zuordnungen.

Die Inhalte werden aus Turnierkonfiguration, Laufzeit und gemeinsamen
Standings-/Preview-Services aufgebaut. Die Layoutauswahl kann phasenbezogen
gespeichert werden; für KO gibt es ein separates Default-Layout, damit der
KO-Baum automatisch dargestellt werden kann. Die konkrete Standardbelegung
ist in `tournament_second_screen_view.dart` sowie den
`SecondScreenLayoutDefaultsStorage`-Defaults festgelegt und kann von
turnierspezifischen Layouts überschrieben werden.

Gruppenzuweisungs-, Auslosungs- und Phasenabschluss-Dialoge sowie
Benachrichtigungen für Turnierstart, Phasenende, Turnierende und Bestleistungen
sind eigene persistierbare Zweitmonitor-Anfragen/Aktivitäten. Sie sind von
den Layout-Widgets zu unterscheiden: ein Layout bestimmt dauerhafte Inhalte,
eine Anfrage/Animation ist ein zeitweiliges Ereignis.

Die Aktion „Tabellen & Zwischenstände“ aus Übersicht oder Leitung öffnet
dieselbe Tabellen-/Zwischenstandslogik in einem fokussierten
`standingsOnly`-Modus. Diese Ansicht rendert nicht die übrigen
Zweitmonitor-Widgets. Das separate Desktopfenster wird mit einer überwachten
Prozessreferenz gestartet; ein Öffnungs-Guard verhindert parallele Starts.
Beim Schließen löscht das Fenster seinen Herzschlag und wird regulär über den
Window-Manager geschlossen. Eine Startgeneration schützt die Hauptansicht
davor, dass ein verspätetes Prozess-Exit-Ereignis eine neu geöffnete Anzeige
als geschlossen markiert.

Zusätzlich existiert eine optionale, schlanke Live-Webansicht. Die HTML-Seite
wird über GitHub Pages ausgeliefert; die Live-Daten liegen als
Capability-geschützter Datensatz in `live_publications` (Supabase-Datenbank +
Edge/RPC-Zugriff). Supabase Storage und Edge Functions liefern auf der
Standarddomain HTML mit `text/plain` und Sandbox-CSP aus und können den
JavaScript-Viewer daher nicht selbst hosten. Die Ansicht ist nicht derselbe
Bildschirm wie der lokale Zweitmonitor. Siehe
[live_tournament.md](live_tournament.md).

Jede Live-Veröffentlichung erzeugt eine zufällige `livePublicationId` und ein
Widerrufstoken (`liveRevocationToken`). Ein Live-Payload ist höchstens zwei
Stunden ohne neues Ergebnis gültig; abgelaufene Payloads werden im Viewer
sofort ausgeblendet und serverseitig bereinigt. Die App deaktiviert das
Live-Kennzeichen beim endgültigen Turnierabschluss (und bei erneut geöffneten
Turnieren nach erneuter Aktivierung wieder aktiv) und blockiert das Schließen
des Fensters, während ein entfernter Widerruf noch aussteht. Der Widerruf
erfolgt gezielt über die `revoke_live_publication`-RPC mittels
Betreiberkonto oder Widerrufstoken (bei älteren Legacy-Bucket-Einträgen über
einen kompatiblen Fallback).

Die Anwendung ist in der aktuellen Verfassung für den zentralen Betrieb an
einem Gerät konzipiert. Lokale Dateien, SQLite-Daten, aktive Workspace-Revision,
Desktopfenster und Live-Steuerung werden nicht als transaktionaler Mehrgeräte-
Kollaborationsdienst angeboten. Mehrere Geräte können denselben Account
verwenden; für Turnierleitung und Datenerfassung ist ein zentraler aktiver
Rechner vorgesehen.

## 11. Speicherung, Migration und Rückverfolgbarkeit

`TournamentStorage` speichert Turniere in einem versionierten JSON-Dokument.
Der aktuelle Schemawert ist 60; nicht unterstützte höhere Versionen werden
abgelehnt statt still überschrieben. Vor Schema-Upgrades werden
versionsgebundene Sicherungen verwendet. Das Turniermodell enthält optional
Aktivitäts- und Qualifikationsentscheidungsprotokolle sowie Laufzeitdaten.

Separate Einstellungen haben eigene Versionsstände; etwa
`TournamentSettings.schemaVersion == 3`. Neue optionale Felder werden beim
Laden mit Defaults ergänzt. Die ausführliche Historie und bekannte
Migrationslücken stehen in [tournament_storage_schema.md](tournament_storage_schema.md).

Der private Supabase-Workspace-Stand verwendet neben content-addressed
Objekten einen serverseitigen aktiven Manifest-Zeiger. Jedes erfolgreiche
Commit erhöht dessen Revision; eine Postgres-Compare-and-Swap-Funktion
veröffentlicht den neuen Zeiger nur bei passender erwarteter Revision.
Objekt-Uploads vor einem fehlgeschlagenen Commit bleiben inaktiv. Das
Version-3-Manifest umfasst Turnierarchiv, aktive SQLite-Datenbank,
Planungseinstellungen, Benutzereinstellungen und Turnier-Papierkorb. Der
Client speichert die letzte bestätigte Revision lokal und prüft beim Download,
dass sie während des Ladens unverändert bleibt. Die Migration
`supabase/migrations/202611240001_workspace_sync_head_cas.sql` ist für den
Cloud-Betrieb erforderlich. Auf dem verknüpften Zielprojekt sind die
CAS-Tabelle und RPCs vorhanden; ein echter Zwei-Geräte-Abgleich wurde nicht
nachgewiesen. Vor dem produktiven Einsatz ist dieser Ablauf mit zwei Geräten
und konkurrierenden Änderungen praktisch abzunehmen. `supabase db push` nicht
blind auf ein Fresh-Schema anwenden: Die historische Migrationsliste enthält
weitere, nicht zum Fresh-Setup gehörende Migrationen.

Wichtige nicht gleichzusetzende Versionsstände:

- `pubspec.yaml` Zielversion: `6.0.6+213`; die Windows-Upgrade-Abnahme
  (`ProcessStartMode.normal` + `AppBootstrap.releaseLock()`) ist erfolgreich
  abgenommen, der Zielstand ist veröffentlichungsfreigegeben.
- Turnier-JSON-Schemaversion: `60`.
- TournamentSettings-Version: `3`.
- `PlanningSettings`-Schema: `5`; ältere Suchstandards werden beim Laden
  migriert, einschließlich der invertierten Spieldistanz-Verkürzung.
- `DirectorModeDefaults`-Schema: `2`; Backups/Transfers akzeptieren weiterhin
  Schema v1 und verwenden für dort fehlende Phasenprofile die globalen Werte.
- Lokale Datenbank-, Backup- und andere Feature-Schemas: separat versioniert.

Eine Änderung an `TournamentStage` allein aktualisiert nicht automatisch alte
explizit gespeicherte Werte. Neue Defaults, JSON-Deserialisierung und
Migrationsverhalten müssen getrennt geprüft werden.

## 12. Vorhandene Tests und was sie aussagen

Es existieren gezielte Tests, unter anderem:

- `test/tournament_simulation_matrix_test.dart`: produktionsnahe
  Szenariomatrix mit Baum-/Matchreport in `build/tournament_simulation/`.
- `test/group_tie_breaker_engine_test.dart`,
  `test/qualification_plan_engine_test.dart`,
  `test/qualification_certainty_test.dart`: Wertung, Grenzfälle und
  Qualifikationsverteilung.
- `test/general_tie_resolution_engine_test.dart`,
  `test/best_of_comparison_table_test.dart`,
  `test/tournament_results_statistics_test.dart`: allgemeine,
  gruppenübergreifende und abschließende Gleichstandsentscheidungen.
- `test/qualification_playoff_bracket_engine_test.dart`: Playoff-
  Rundengrößen, Freilose und Fortschreibung.
- `test/swiss_engine_test.dart`: Swiss-Rundenbarriere, Freilose,
  Wiederholungsfreiheit, Ergebnisinvalidierung und Zeitberechnung.
- `test/placement_engine_test.dart`, `test/double_ko_placement_test.dart`,
  `test/double_ko_advancement_test.dart`, `test/knockout_bracket_view_test.dart`,
  `test/knockout_round_names_test.dart`: Platzierungs-/KO-Strukturen und das
  Besetzen von Folgerunden ausschließlich aus feststehenden Quellpartien.
- `test/kratzer_engine_test.dart`, `test/kratzer_mode_test.dart`,
  `test/kratzer_bonus_life_test.dart`: Leben, Paarung und Bonusleben.
- `test/tournament_run_simulation_test.dart`,
  `test/tournament_simulation_controls_test.dart`: Seed-/Simulationsvorschau.
- `test/tournament_second_screen_test.dart`,
  `test/responsive_pages_test.dart`, `test/adaptive_layout_test.dart`:
  Zweitmonitor und responsive Oberflächen.
- `test/expanded_format_planner_test.dart`,
  `test/planning_settings_test.dart`, `test/planning_stage_formats_test.dart`:
  Formatfinder-Ranking, harte Gruppenvorgaben, Bo3/Bo5-Priorisierung,
  Spieldistanzprogression und Settings-Migration.
- `test/director_schedule_modes_test.dart`,
  `test/defaults_transfer_service_test.dart`: Phasenprofile, unzulässige
  Boardzuweisungen, v1-Kompatibilität und Backup-Rundlauf der neuen Defaults.

Ein Test, der einzelne Beispiele abdeckt, beweist nicht automatisch das
Verhalten jeder Kombination aus Format, Gruppenart, Qualifikationsstatus,
Rückzug, Ergebnisänderung und Layout. Der letzte Release-Workflow führte
Analyse, Tests und Plattform-Builds erfolgreich aus; das ist kein Ersatz für
eine manuelle Vor-Ort-Prüfung aller UI-Abläufe.

## 13. Dezember-Befunde: Umsetzung und Nachweis

Die ursprüngliche Dezemberliste wurde gegen Implementierung und Regressionen
abgeglichen. „Abgedeckt“ bedeutet, dass es einen gezielten Codepfad und
mindestens einen Test gibt; es ist keine Behauptung, dass jede denkbare
Kombination mathematisch erschöpfend geprüft wurde.

| Befund | Umsetzung | Nachweis |
| --- | --- | --- |
| P0: Sieger-/Ergebnisregeln | Zentrale Leg-/Set-Validierung; KO und Stechen erfordern einen Sieger; Ergebnisarten werden getrennt gespeichert. | `MatchResultPolicy`; `test/match_result_policy_test.dart`, `test/draw_formats_test.dart`, `test/challonge_native_import_test.dart` |
| P0: Teilnehmeridentität | Stabile `participantId` über JSON und Kopien; gleiche lokale Namen bleiben in Tabelle, Team, KO, Planung, Vorschau, Rückzug und Bestleistung getrennt. Alte JSON-Turniere ordnen fehlende IDs anhand der ursprünglichen Teilnehmerposition eindeutig zu. | `TournamentPlayer.tournamentIdentity`, `_assignLegacyTournamentParticipantIds`; `test/match_result_policy_test.dart`, `test/update_storage_safety_test.dart` |
| P1: Kapazitätsgrenze | Eine gemeinsame Prüfung begrenzt auf 500 eindeutige Teilnehmer, 500 Matches je Phase und 5.000 geplante Matches im Gesamtturnier. Reserviert werden auch dynamische Kratzer-/Stechen-Partien, Double-KO-Reset-Finale und noch nicht materialisierte konfigurierte Phasen. Turnierspeicherung und Backup-Inspektion wenden dieselbe Prüfung an. | `TournamentResourceLimits`; `test/tournament_resource_limits_test.dart`, `test/backup_service_test.dart`, `test/tournament_simulation_matrix_test.dart` |
| P1: Swiss-Erstrunde/Suchstatus | Reihenfolge, gespeicherter Zufall oder Elo-Setzung; neue Turniere speichern einen eigenen Seed. Algorithmusversion 2 macht Zufall und Elo-Gleichstände eingabereihenfolgeunabhängig; alte Phasen behalten Version 1. Suchlimit und Unmöglichkeit sind unterscheidbar; doppelte Teilnehmer-IDs und 2er Swiss werden abgewiesen. | `SwissEngine`; `test/swiss_engine_test.dart`, `test/tournament_creation_controller_test.dart`, `test/tournament_simulation_matrix_test.dart` |
| Tie-Breaker-Defaults | Modell, Creation-UI und gespeicherte Einstellungen verwenden konsistente Defaults; gemischte Gruppen verwenden eine gemeinsame Phasenregel. | `test/group_tie_breaker_engine_test.dart`, `test/widget_test.dart` |
| Gemischte Gruppen und Qualifikation | Gemeinsame Tie-Break-Reihenfolge wird auf Gruppenwertung und Grenzentscheidungen angewandt; unveränderlicher `QualificationPlan` speichert konkrete Plätze und Vergleichskandidaten. | `QualificationPlanEngine`; `test/qualification_plan_engine_test.dart`, `test/group_tie_breaker_engine_test.dart` |
| Wiederholbare Tie-Entscheidung | Fingerprints verknüpfen die Entscheidung mit Ergebnis- und Konfigurationseingaben. Korrekturen invalidieren veraltete Entscheidungen und abhängige Laufzeitstände; Aktivitäten werden protokolliert. | `QualificationDecisionValidity`, `TournamentDependencyInvalidator`; `test/qualification_decision_validity_test.dart`, `test/tournament_dependency_invalidator_test.dart` |
| Kratzer-Handicap | Persistierte Hinweise beeinflussen weder Regeln noch Ergebnisse; neue Zuordnung nur per Button. Fairnessübersicht zählt Spiele, Pausen, Wiederholungen und Wartezeiten lesend. | `KratzerFairnessAudit`; `test/kratzer_fairness_audit_test.dart`, `test/kratzer_widgets_test.dart` |
| Kleine/leere Felder und Gruppenlabels | Ungültiges 2er Swiss wird abgelehnt; Gruppenlabels gehen über Z hinaus weiter; Gleichnamige lokale Spieler bleiben getrennte Einträge. | `test/swiss_engine_test.dart`, `test/tournament_engine_test.dart`, `test/match_result_policy_test.dart` |
| Mehrphasen-Kapazität/Weitergabe | Produktionslaufzeit-Simulation deckt kleine Felder und häufige Sequenzen ab; ungerade/variable Eliminationsfelder erhalten nur echte Gewinner als Qualifizierte. | `test/tournament_simulation_matrix_test.dart`, `test/tournament_engine_test.dart` |
| Dauer und Fortschritt | Variable Knockout-/Kratzergrößen zeigen Grenzen bzw. Projektion; Fortschrittsanzeige verwendet geplante Slots und erklärt keine Prognose zur exakten Dauer. | `test/tournament_engine_test.dart`, `test/kratzer_engine_test.dart`, `test/tournament_second_screen_test.dart` |
| Zweitmonitor und responsive Ansichten | Layoutwechsel verwenden phasenbezogene Defaults; lange Inhalte sind scrollbar. Responsive Regressionen prüfen mobile, Tablet- und Desktop-Maße sowie 200-%-Text. | `test/tournament_second_screen_test.dart`, `test/adaptive_layout_test.dart`, `test/responsive_pages_test.dart` |
| Defaults und Altstände | Neue Double-KO-Phasen nutzen Reset-Finale; Legacy-JSON erhält fehlende Defaults kompatibel. Jeder unterstützte Storage-Schema-Stand wird im Safety-Test geladen und gespeichert. | `test/tournament_engine_test.dart`, `test/update_storage_safety_test.dart`; Schema 60 |

### Bewusste Produktgrenzen

- Swiss verlangt mindestens drei Teilnehmende. Ein kleineres Feld wird
  verständlich abgewiesen statt durch eine ungültige Paarung simuliert.
- Kratzer ist kein regulärer Qualifikationslieferant für Folgephasen. Der
  Modus endet mit seinem eigenen Ausscheidungs-/Abschlusszustand.
- Externe Live-Webdaten, ein globaler transaktionaler Graph für andere
  Prozesse und Geräteinstallation/Upgrade sind nicht Teil der lokalen
  Turnierlaufzeit; externe Synchronisation muss separat geprüft werden.
- Der Simulationstest deckt repräsentative Felder und Sequenzen ab, keine
  vollständige kartesische Produktmatrix aller Optionen. Neue freigegebene
  Kombinationen müssen dort als Produktionslaufzeit-Szenario ergänzt werden.

## 14. Prüfung der elf KI-Hinweise für v5.4.0

Die Hinweise wurden gegen Implementierung und vorhandene Tests geprüft. Eine
fehlende gemeinsame Regel oder ein nicht getesteter Pfad ist nicht automatisch
ein reproduzierter Laufzeitfehler. Änderungen wurden auf Korrekturen begrenzt,
die ohne neue fachliche Semantik sicher möglich sind.

| Nr. | Befund | Ergebnis und Status |
|---|---|---|
| 1 | Gleichstände vor späterer Setzung/Platzierung | Gruppenwertung erzeugt eine sortierte Reihenfolge; Zufall, manuelle Auswahl und Stechen sind für Weiterkommensgrenzen persistiert und werden nach Ergebniskorrekturen invalidiert. Stechen wird für den gesamten Gleichstandscluster angesetzt, der eine tatsächliche Statusgrenze überspannt. Bei Mehrpersonengleichständen kann ein Mini-Round-Robin oder (für 3–4 Personen) ein gemeinsames Stechen mit Siegerauswahl gespielt werden; Decider beeinflussen die reguläre Tabelle nicht. Bleibt ein Restgleichstand, können abgeschlossene Decider erhalten und die verbliebenen Spieler erneut entscheiden. Nicht-qualifikatorische Setzungs-, Freilos-, Platzierungs- und Endplatzierungs-Ties verwenden den allgemeinen Engine-Pfad; Entscheidungen werden im `qualificationDecisionLog` gespeichert und anhand der Laufzeitdaten validiert. |
| 2 | Rückzug, Nichtantritt, Aufgabe, DQ, Walkover, Verwaltung | `MatchOutcome` kennt `regular`, `draw`, `walkover`, `forfeit`, `disqualified`, `abandoned` und `voided`. Disqualifikation setzt einen eindeutigen verbleibenden Sieger ohne Spiel-Legs und verlangt im Ergebnisdialog einen gespeicherten Begründungstext. Legacy-DQ-Daten ohne Grund bleiben kompatibel ladbar. Rückzug bleibt separat versioniert mit retroaktiven/ignorierenden Modi. |
| 3 | Zentrale Board-/Spielerüberschneidungsprüfung | `BoardSchedulingEngine` wählt pro Block unterschiedliche Boards und Spieler; gesperrte Boards werden herausgefiltert. `BoardScheduleValidator` prüft laufende Spieler, laufende/ungültige Boardnummern und geplante Doppelbelegungen in jedem Berechnungsblock. Bereits laufende Spieler werden vor der Planung aus der Warteliste entfernt. **Zentrale Kollisionsprüfung umgesetzt und in Board-/Direktor-Tests abgesichert.** |
| 4 | Swiss-Rundenzahl und Pairing-Fallback | Rundenzahl reicht bis zu allen möglichen Gegnern (gerade Felder `N-1`, ungerade `N`), zusätzlich begrenzt durch 500 vorab angelegte Slots. Zunächst wird eine vollständige Paarung ohne Wiederholung gesucht; wenn sie nachweislich unmöglich ist, verwendet die Engine die innerhalb des Suchlimits beste gefundene Rematch-Paarung. Bei erschöpfter Suche ohne Lösung wird die Runde nicht angelegt. `SwissEngine.maximumRounds`, `SwissEngine.advance`; `test/swiss_engine_test.dart`, `test/tournament_simulation_matrix_test.dart`. **Umgesetzt; Suchlimit bleibt eine explizite Laufzeitgrenze.** |
| 5 | Kratzer-Handicaps | Die UI bezeichnet sie ausdrücklich als Hinweise ohne Einfluss auf Spiel oder Leben; Zufallszuordnungen sind explizite Benutzeraktionen. Der Code behandelt sie als Labels/Zuordnungen, nicht als Score-Regeln. **Prüfung bestätigt: kein Regeldefekt festgestellt.** |
| 6 | Double-/Triple-KO-Finale | `finalEndsTournament` steuert, ob nach einem Finale ein Reset-Finale erforderlich ist; Double-KO und Triple-KO führen die Flagge bis zur Fortschreibung. Ergänzt wurden ein Produktionslaufzeit-Test für das Double-KO-Reset-Finale und ein direkter Triple-KO-Test für beide Finalregeln. **Die entscheidenden Finalpfade sind regressionstest-abgedeckt; kein falscher Pfad reproduziert.** |
| 7 | Transaktionen und konkurrierende Änderungen | Lokale Speicherzugriffe nutzen Dateisperren und SQLite-Transaktionen. Aktive Zwischenstände und abgeschlossene Archive erhalten eine monotone `syncRevision`; `TournamentConflictService` liefert eine prüfbare Konfliktliste. Der aktuelle v3-Cloud-Sync commitet Turnierarchiv, aktive SQLite-Kopie, Planungseinstellungen, Benutzereinstellungen und Papierkorb unter einem serverseitigen CAS-Manifestzeiger. Veraltete Revisionen werden abgewiesen, nicht zusammengeführt. Die erforderliche CAS-Tabelle/RPCs sind im verknüpften Zielprojekt vorhanden; ein echter Mehrgeräte-Konflikttest steht aus. |
| 8 | Zeitprognose | Matchformat und konfigurierbare Minuten-pro-Leg beeinflussen die Schätzung; Kratzer verwendet eine variable Projektion. Abgeschlossene Turnierstände liefern gemessene Start-/Enddauern je Format. Erst ab fünf Stichproben wird der Median verwendet; weniger Daten behalten die konfigurierten Minuten. Ausreißer werden durch den Median statt arithmetischer Mittelbildung begrenzt. |
| 9 | Turnierweite Ressourcenbegrenzung | Teilnehmer, eindeutige Matches je Phase und das geplante Matchbudget des Gesamtturniers sind zentral begrenzt. Unmaterialisierte Phasen und dynamische Matchtypen erhalten Budget; Speicher- und Backup-Prüfung teilen denselben Pfad. | `TournamentResourceLimits`; `test/tournament_resource_limits_test.dart`, `test/backup_service_test.dart` |
| 10 | Öffentliche Live-Webansicht | Jede Veröffentlichung hat eine zufällige UUID und ein zufälliges Revocation-Capability-Token. Eine veröffentlichende Betreiber-Sitzung oder ein Gerät mit dem Token kann die konkrete Zeile widerrufen; der Server speichert nur den Token-Hash. Der Viewer blendet abgelaufene Daten aus; der Cron-Job löscht die Zeile spätestens beim nächsten Fünf-Minuten-Lauf. Die Migration wurde im Zielprojekt angewendet; read-only bestätigt sind Tabelle, RPCs, RLS, Berechtigungen und Cron-Job. Der Pages-Viewer ist deployed und antwortet mit HTTP 200/`text/html`; ein erfolgreicher Publish-/Widerrufsablauf wurde nicht Ende-zu-Ende ausgeführt. | `LiveTournamentPublisher`; `202611250001_live_publications.sql`; `test/live_tournament_test.dart`, `test/supabase_live_tournament_uploader_test.dart` |
| 11 | Ergebnis-, Elo- und Wiederherstellungsintegrität | Matchdurchläufe deduplizieren dieselbe Matchinstanz in Gruppen-KO-Listen; Elo-Cache-Signaturen erkennen Korrekturen innerhalb derselben Millisekunde. Folgephasen und Tie-Break-Entscheidungen werden bei geänderten Abhängigkeiten invalidiert. Legacy-Teilnehmer-IDs bleiben beim Laden älterer Turniere eindeutig. Tatsächliche Bestleistungen bleiben bei Undo und Reset erhalten. Die Tests decken diese Komponenten ab; eine vollständige Kombination aus realer Backup-Wiederherstellung, abgeschlossenem Turnier und nachfolgender Elo-Auswertung wurde nicht als Ende-zu-Ende-Gerätetest ausgeführt. | `TournamentMatchTraversal`, `TournamentDependencyInvalidator`; `test/tournament_match_elo_service_test.dart`, `test/local_elo_calculator_test.dart`, `test/tournament_dependency_invalidator_test.dart`, `test/update_storage_safety_test.dart`, `test/tournament_group_draw_run_test.dart` |

Die konkreten Codeänderungen dieses Reviews sind in
`test/swiss_engine_test.dart` (500/501 Slots, Rundengrenzen und Rematch),
`test/board_scheduling_engine_test.dart` (Kratzer-Teamüberschneidung) und
`test/live_tournament_test.dart` (Widerruf ohne Login) abgesichert.

## 15. Quellenindex

- [Turniermodelle und JSON-Felder](../lib/features/tournaments/domain/tournament_models.dart)
- [Ergebnisrichtlinie](../lib/features/tournaments/domain/match_result_policy.dart)
- [Abhängigkeitsinvalidierung bei Korrekturen](../lib/features/tournaments/application/tournament_dependency_invalidator.dart)
- [Kratzer-Fairnessbericht (nur lesend)](../lib/features/tournaments/domain/engines/kratzer_fairness_audit.dart)
- [Bestleistung mit Teilnahme-ID](../lib/features/statistics/domain/best_performance.dart)
- [Gültigkeit von Qualifikationsentscheidungen](../lib/features/tournaments/domain/qualification_decision_validity.dart)
- [Qualifikationsverteilungs-Engine](../lib/features/tournaments/domain/engines/qualification_plan_engine.dart)
- [Qualifikationssicherheit während laufender Gruppen](../lib/features/tournaments/domain/engines/qualification_certainty.dart)
- [Qualifikations-Playoff-Paarung](../lib/features/tournaments/domain/engines/qualification_playoff_pairing_engine.dart)
- [Qualifikations-Playoff-Baum](../lib/features/tournaments/domain/engines/qualification_playoff_bracket_engine.dart)
- [Gruppenwertung](../lib/features/tournaments/domain/engines/group_standings_engine.dart)
- [Tie-Breaker-Details](../lib/features/tournaments/domain/engines/group_tie_breaker_engine.dart)
- [KO-Platzierungsbaum](../lib/features/tournaments/domain/engines/placement_engine.dart)
- [Triple-KO-Engine](../lib/features/tournaments/modes/triple_ko/triple_ko_engine.dart)
- [Kratzer-Engine](../lib/features/tournaments/modes/kratzer/kratzer_engine.dart)
- [Swiss-Regeln (Benutzerdokumentation)](swiss.md)
- [Weiterkommen und Playoffs (Benutzerdokumentation)](qualification_rules.md)
- [Storage-Schemachronik](tournament_storage_schema.md)
- [Verbindliche Turnierregeln](tournament_rules.md)
- [Phasen-Kompatibilitätsmatrix](tournament_compatibility_matrix.md)

---

**Hinweis für nachgelagerte Prüfung:** Bitte die gesamte Datei zusammen mit
den verlinkten Engines und Tests lesen. Unterschiede zwischen beabsichtigtem
Regeltext, UI-Beschreibung, Domain-Modell und tatsächlich aufrufendem Code als
separate Befunde ausweisen. Keine Annahme aus dieser Dokumentation als Beweis
für getestetes Verhalten behandeln.
