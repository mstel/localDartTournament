# Schweizer System

In der Turniererstellung unter Gruppen als Spieltyp **Schweizer System** wählen.
Eine Gruppe umfasst das gesamte Swiss-Feld; mehrere unabhängige Swiss-Gruppen
und anschließende KO-Etappen sind möglich. Der Turnierformfinder berücksichtigt
Swiss über die Modus-Auswahl, der Entwicklungstester nutzt dieselbe Laufzeit.

## Regeln

- Die Rundenzahl wird vor Beginn festgelegt. Alle bleiben bis zum Ende dabei.
- Gegner mit möglichst ähnlicher Punktzahl; Wiederholungen werden vermieden,
  solange eine vollständige Paarung ohne Wiederholung möglich ist.
- Bei ungerader Teilnehmerzahl erhält ein möglichst niedrig platzierter Spieler
  ohne bisheriges Freilos ein Freilos. Dafür gibt es 3 Punkte, aber kein
  gespieltes Match und keine Legs.
- Neue Turniere speichern einen eigenen, sicher erzeugten Seed für die
  Erstrunde. Algorithmusversion 2 sortiert vor einer Zufallsauslosung stabil
  nach Teilnehmer-ID und bricht Elo-Gleichstände mit diesem Seed auf; dieselbe
  Konfiguration ergibt damit unabhängig von der Eingangsreihenfolge dieselben
  Paarungen. Alte Phasen ohne Versionsfeld behalten Algorithmusversion 1 und
  ihre gespeicherten Laufzeitpaarungen.
- Sieg: 3 Punkte; Unentschieden bei gerader Leg-Distanz ohne Sets: 1 Punkt.
- Die Tie-Breaker sind je Phase konfigurierbar. Die Standardreihenfolge für
  Swiss lautet Matchpunkte, Buchholz, Leg-Differenz, gewonnene Legs, direkter
  Vergleich, Median-Buchholz und Elo. Die Kriterien können je Turnierphase
  hinzugefügt, entfernt und sortiert werden. Elo vergleicht den gespeicherten
  Ranglistenstand vor Turnierbeginn und wird nur ausgewertet, wenn für beide
  Teilnehmer ein Wert vorliegt.
- Buchholz summiert die Matchpunkte der gewerteten Gegner. Für jedes Freilos
  zählt zusätzlich ein virtueller Gegner mit dem Punktestand des Spielers
  abzüglich der für Freilose vergebenen 3 Punkte (mindestens 0). So erhöht das
  Freilos den eigenen Buchholz-Wert nicht selbst. Median-Buchholz lässt bei
  mindestens drei Gegnern den höchsten und niedrigsten Gegnerwert weg; bei
  weniger Gegnern werden alle addiert.
- Bei genau zwei gleich platzierten Spielern kann der direkte Vergleich ihr
  gewertetes gemeinsames Match heranziehen. Bei drei oder mehr Spielern wird
  er nur angewendet, wenn jede Paarung der Mini-Tabelle mindestens ein
  gewertetes direktes Match hat. Andernfalls wird das Kriterium übersprungen
  und der nächste aktive Tie-Breaker geprüft. Eine vollständige Mini-Tabelle
  vergleicht Matchpunkte, Leg-Differenz und gewonnene Legs; verbleibende
  Gleichstände laufen durch die nächsten Kriterien.
- Der Rang-Tooltip zeigt die aktuellen Werte aller aktiven Tie-Breaker und
  nennt anschließend das Kriterium, das den Vergleich entscheidet. Bei
  gruppenübergreifenden Vergleichen gelten kriterienspezifische Werte:
  Matchpunkte pro gewerteter Partie einschließlich Freilos, Leg-Differenz und
  gewonnene Legs pro gespielter Partie, Buchholz pro gewertetem Gegner und
  Median-Buchholz pro nach dem Median berücksichtigtem Gegner. Elo bleibt ein
  absoluter Wert. Ein Kriterium ohne gültige Vergleichswerte auf beiden Seiten
  wird übersprungen; direkter Vergleich ist gruppenübergreifend nicht
  anwendbar.
- Erst wenn alle Begegnungen einer Runde abgeschlossen sind, werden die
  Paarungen der nächsten Runde festgelegt. Vorziehen innerhalb der laufenden
  Runde ist möglich; zukünftige Runden bleiben gesperrt.
- Eine Ergebnisänderung in einer früheren Runde setzt spätere Paarungen und
  deren Ergebnisse zurück, weil diese von der bisherigen Tabelle abhängen.
- Bei einem ungeklärten Qualifikationsgleichstand kann die Turnierleitung ein
  Stechen ansetzen. Diese Entscheidungsspiele werden als solche markiert und
  weder als Swiss-Runde noch als Gegnerhistorie oder reguläre Wertung gezählt.
  Sie entscheiden nur den betroffenen Vergleich. Löst ein gespieltes Stechen
  den Gleichstand nicht auf, bleibt die Phase offen und die App bietet eine
  Zufallsentscheidung oder eine Anpassung der Tie-Breaker an.

Dies ist eine Darts-Adaption der
[Swiss-Grundprinzipien der FIDE](https://handbook.fide.com/chapter/C0403202602),
kein vollständiges oder zertifiziertes FIDE-Dutch-System. Schach-Farbregeln
und FIDE-spezifische Regeln für virtuelle Gegner werden nicht abgebildet; die
oben beschriebene Freiloswertung ist die eigene Turnierregel der App.

Die Rundenzahl kann bis zu einer Begegnung mit jedem möglichen Gegner reichen:
bei gerader Teilnehmerzahl höchstens `Teilnehmer - 1`, bei ungerader
Teilnehmerzahl höchstens `Teilnehmer` (damit jede Person höchstens ein Freilos
erhält). Zusätzlich gilt die Grenze von 500 vorab angelegten Match-Slots pro
Phase; ein Freilos belegt dabei ebenfalls einen Slot. Für jede Runde sucht die
App zunächst eine vollständige Paarung ohne Wiederholung. Ist nachweislich
keine möglich, sucht sie eine Paarung mit möglichst wenigen Wiederholungen,
bevorzugt dabei punktnahe Gegner und verwendet Rückwärtssuche statt einer
reinen Greedy-Zuteilung. Die Suche ist begrenzt; wird das Suchlimit schon bei
der Prüfung wiederholungsfreier Paarungen erreicht, wird die Runde nicht
angelegt, weil die App nicht sicher feststellen kann, ob eine Wiederholung
wirklich nötig ist. Beim Rematch-Fallback wird innerhalb desselben Limits die
beste bis dahin gefundene Paarung verwendet; ohne gefundene Lösung bleibt die
Runde offen und die Suche meldet einen Fehler.

Gruppenübergreifende Vergleiche verwenden die oben beschriebenen
kriterienspezifischen Nenner; Elo wird nicht normalisiert und direkter Vergleich
ist zwischen getrennten Gruppen nicht anwendbar.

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
