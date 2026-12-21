# Qualifikation, Tie-Breaker und Playoffs

## Tie-Breaker-Standards

Neue Gruppenphasen verwenden Matchpunkte, Leg-Differenz, gewonnene Legs,
direkten Vergleich, Median-Buchholz und Elo. Buchholz bleibt für Swiss
verfügbar, ist dort standardmäßig aktiv und steht vor der Leg-Wertung.
Elo ist immer der vor Turnierbeginn gespeicherte Ranglisten-Snapshot und steht
hinter den Turnierleistungs-Kriterien. Gespeicherte Turniere behalten ihre
explizit gespeicherte Reihenfolge; die geänderten Standards gelten für neue
Phasen.

## Verteilung von Weiterkommensplätzen

- Die angeforderte Zahl muss zwischen 1 und der Zahl der tatsächlich
  teilnehmenden Personen liegen. Eine zu hohe Zahl wird nicht stillschweigend
  gekürzt, sondern mit der maximal möglichen Zahl zurückgewiesen.
- **Automatisch** verteilt zunächst möglichst gleich viele feste Plätze je
  Gruppe. Verbleibende Plätze werden als Vergleichsplätze behandelt. Wenn die
  Gruppen unterschiedlich groß sind und der Größenbonus alle Restplätze
  eindeutig verteilt, erhalten größere Gruppen zusätzliche feste Plätze;
  andernfalls werden Vergleichsplätze verwendet.
- **Bester Rang** vergleicht die Spieler auf derselben Tabellenposition über
  Gruppen hinweg. Matchpunkte, Leg-Differenz und gewonnene Legs werden pro
  gewerteter Partie verglichen; Buchholz pro Gegner, Median-Buchholz pro nach
  dem Median gezähltem Gegner. Elo bleibt ein absoluter Snapshot. Kriterien,
  für die auf einer Seite kein gültiger Nenner beziehungsweise Wert existiert,
  werden übersprungen.
- **Größere Gruppe** gibt zusätzliche feste Plätze vollständigen Gruppen-
  Größenstufen, solange alle Gruppen dieser Stufe bedient werden können.
  Reicht die Anzahl Restplätze nicht für die ganze Stufe, bleibt der Rest als
  Vergleich über die nächstpassende Tabellenposition bestehen.
- Bei gleich großen Gruppen ist „Größere Gruppe“ nicht anwendbar. Bei einem
  Gleichstand auf der Vergleichsgrenze entscheidet die aktive Tie-Breaker-
  Reihenfolge; ist sie nicht eindeutig, kann die Turnierleitung ein Stechen
  oder eine protokollierte Zufallsentscheidung wählen.

## Playoff-Qualifikation

Playoff-Kandidaten und gewünschte Playoff-Siegerzahl werden unabhängig von
festen und gruppenübergreifend verglichenen Plätzen konfiguriert. Das
Playoff-Bracket reduziert Kandidaten in jeder Runde gezielt auf die benötigte
Siegerzahl, statt einen gewöhnlichen vollständigen KO-Baum vorauszusetzen.
Freilose sind leere Plätze in einer Runde; die gesetzte Reihenfolge bestimmt,
welche Kandidaten Freilose erhalten. Beispielsweise werden bei 12 Kandidaten
für 4 Plätze zunächst 6 Partien gespielt; anschließend erhalten zwei der sechs
Sieger ein Freilos und die verbleibenden vier spielen um zwei Plätze. Am Ende
kommen exakt vier weiter.

## Gleichstandsentscheidungen und Nachvollziehbarkeit

Wenn alle aktiven Kriterien eine Qualifikationsgrenze nicht auflösen, bleibt
der Phasenabschluss offen. Die Turnierleitung kann Entscheidungsspiele
ansetzen oder eine Zufallsentscheidung mit dauerhaft gespeichertem Seed
verwenden. Swiss-Stechen werden als `isDecider`-Spiele in der Gruppe geführt,
aber aus Swiss-Paarungsrunden, Paarungshistorie, regulärer Wertung und
Statistiken ausgeschlossen. Ihre Ergebnisse werden nur zur Rangfolge der
betroffenen Entscheidung herangezogen.

Das gespeicherte Entscheidungsprotokoll enthält Phase, Aktion, aktive
Tie-Breaker, Teilnehmer-Snapshot mit Werten und Rang, den Zufalls-Seed sowie
die später gespielten Stechen und aufgelöste Reihenfolge. Ältere Turniere
haben zunächst ein leeres Protokoll; die JSON-Erweiterung ist optional und
abwärtskompatibel.

## Änderungen laufender Regeln

Wenn eine Regeländerung die bereits begonnenen Folgephasen beeinflusst, zeigt
die App die betroffenen Phasen, die Anzahl verlorener Ergebnisse und die neu
geplanten Paarungen. Erst nach Bestätigung wird eine wiederherstellbare
Sicherung erstellt und die Kaskade zurückgesetzt. Wird die Sicherung nicht
angelegt oder die Vorschau abgebrochen, bleiben laufende Daten unverändert.
