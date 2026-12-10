# Schweizer System

In der Turniererstellung unter Gruppen als Spieltyp **Schweizer System** wählen.
Eine Gruppe umfasst das gesamte Swiss-Feld; mehrere unabhängige Swiss-Gruppen
und anschließende KO-Etappen sind möglich. Der Turnierformfinder berücksichtigt
Swiss über die Modus-Auswahl, der Entwicklungstester nutzt dieselbe Laufzeit.

## Regeln

- Die Rundenzahl wird vor Beginn festgelegt. Alle bleiben bis zum Ende dabei.
- Gegner mit möglichst ähnlicher Punktzahl; keine Wiederholungspaarungen.
- Bei ungerader Teilnehmerzahl erhält ein möglichst niedrig platzierter Spieler
  ohne bisheriges Freilos ein Freilos. Dafür gibt es 3 Punkte, aber kein
  gespieltes Match und keine Legs.
- Sieg: 3 Punkte; Unentschieden bei gerader Leg-Distanz ohne Sets: 1 Punkt.
- Die Tie-Breaker sind je Phase konfigurierbar. Die Standardreihenfolge für
  Swiss beginnt mit Matchpunkten und Buchholz; Leg-Differenz, gewonnene Legs,
  direkter Vergleich und Median-Buchholz folgen. Elo ist optional und wird
  nicht standardmäßig verwendet.
- Buchholz summiert die Matchpunkte der gewerteten Gegner. Für jedes Freilos
  zählt zusätzlich ein virtueller Gegner mit dem Punktestand des Spielers
  abzüglich der für Freilose vergebenen 3 Punkte (mindestens 0). So erhöht das
  Freilos den eigenen Buchholz-Wert nicht selbst. Median-Buchholz lässt bei
  mindestens drei Gegnern den höchsten und niedrigsten Gegnerwert weg; bei
  weniger Gegnern werden alle addiert.
- Bei einem Gleichstand von mindestens drei Spielern bildet der direkte
  Vergleich eine Mini-Tabelle nur aus den aktuell gleich platzierten Spielern;
  Matchpunkte, Leg-Differenz und gewonnene Legs aus diesen direkten Spielen
  entscheiden. Verbleibende Gleichstände laufen durch die nächsten aktiven
  Tie-Breaker.
- Der Rang-Tooltip zeigt die aktuellen Werte aller aktiven Tie-Breaker und
  nennt anschließend das Kriterium, das den Vergleich entscheidet. Bei
  Gruppenvergleichen werden die verwendeten Werte pro gewerteter Partie
  angezeigt; direkter Vergleich ist dort als nicht anwendbar markiert.
- Erst wenn alle Begegnungen einer Runde abgeschlossen sind, werden die
  Paarungen der nächsten Runde festgelegt. Vorziehen innerhalb der laufenden
  Runde ist möglich; zukünftige Runden bleiben gesperrt.
- Eine Ergebnisänderung in einer früheren Runde setzt spätere Paarungen und
  deren Ergebnisse zurück, weil diese von der bisherigen Tabelle abhängen.
- Für Swiss ist ein eigenständiges Stechen noch nicht implementiert. Wird ein
  Stechen bei einem ungeklärten Qualifikationsgleichstand gewählt, bleibt die
  Phase daher offen und die App erklärt die fehlende Unterstützung; sie fährt
  nicht stillschweigend mit einer nicht erzeugten Partie fort.

Dies ist eine Darts-Adaption der
[Swiss-Grundprinzipien der FIDE](https://handbook.fide.com/chapter/C0403202602),
kein vollständiges oder zertifiziertes FIDE-Dutch-System. Schach-Farbregeln
und FIDE-spezifische Regeln für virtuelle Gegner werden nicht abgebildet; die
oben beschriebene Freiloswertung ist die eigene Turnierregel der App.

Die App begrenzt die Rundenzahl auf `ceil(Teilnehmer / 2)`. Diese konservative
Grenze erhält die Möglichkeit wiederholungsfreier vollständiger Paarungen
unabhängig von bisherigen Ergebnissen; bei ungeraden Feldern wird das Freilos
als zusätzlicher virtueller Gegner betrachtet. Gruppenübergreifende Vergleiche
normalisieren die aktiven numerischen Tie-Breaker auf gewertete Partien;
direkter Vergleich ist zwischen getrennten Gruppen nicht anwendbar. Die
Paarungssuche bevorzugt
punktnahe Gegner und nutzt Rückwärtssuche statt einer reinen Greedy-Zuteilung.

## Zeitplanung und Speicherung

Die Vorschau spielt die produktive Laufzeit mit repräsentativen Ergebnissen
durch und belegt die vorhandenen Boards. Pro Runde müssen sämtliche
Board-Blöcke beendet sein, bevor die folgende Runde beginnt. Zusätzlich gelten
standardmäßig **5 Minuten Reserve je Rundenwechsel** für unterschiedlich lange
Matches und die neue Auslosung. Einstellbar unter **Swiss-Zeitplanung**.
Die Reserve verändert sich nicht proportional zur Leg-/Set-Distanz.

Beispiel: 8 Spieler, 3 Runden, 25 Minuten pro Match:
- 3 Boards: 3 × 2 Blöcke × 25 Minuten + 2 × 5 Minuten = 160 Minuten.
- 4 Boards: 3 × 1 Block × 25 Minuten + 2 × 5 Minuten = 85 Minuten.

Es bleibt eine Schätzung; einzelne überlange Matches können sie überschreiten.
Paarungen, Ergebnisse und leere zukünftige Slots werden im bestehenden
versionierten Turnierspeicher gespeichert. `groupRoundRobinRepeats` bedeutet
bei `playType: swiss` die Rundenzahl; ältere Spieltypen behalten ihre Bedeutung.
Es sind keine neuen JSON-Pflichtfelder und keine Migration bestehender Turniere
notwendig.
