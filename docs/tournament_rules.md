# Verbindliche Turnierregeln

Dieses Dokument beschreibt die fachlichen Regeln der Turnierverwaltung. Die
technische Umsetzung steht in
[`tournament_system_technical_reference.md`](tournament_system_technical_reference.md).
Bei einer Abweichung ist dieses Dokument die fachliche Sollvorgabe.

## Begriffe

- **Match / Begegnung / Partie:** ein vollständiges Duell zwischen den im
  Turnierplan zugewiesenen Teilnehmern. Es kann mehrere Sets und Legs
  enthalten.
- **Leg:** ein einzelnes Spiel innerhalb eines Matches.
- **Set:** eine Gruppe von Legs innerhalb eines Matches.
- **Freilos:** automatischer Fortschritt ohne gespieltes Match. Es zählt nicht
  als gespielte Partie.
- **Stechen / Decider:** ein zusätzliches Match, das ausschließlich einen
  konkreten Gleichstand auflöst. Es verändert keine reguläre Gruppentabelle.
- **Teilnehmeridentität:** `participantId` identifiziert die Teilnahme in
  genau diesem Turnier; `profileId` verknüpft sie optional mit einem
  dauerhaft gespeicherten Spielerprofil.

## Ergebnisse und Siegerpflicht

- Ein offenes Match besitzt kein Ergebnis. Ein gültig abgeschlossenes
  Gruppenmatch kann einen Sieger oder bei draw-fähigem Format ein Unentschieden
  besitzen.
- KO-Matches und Stechen, die eine Qualifikationsentscheidung herbeiführen,
  müssen einen Sieger haben. Ein Unentschieden darf dort nicht als endgültiger
  Abschluss gespeichert werden.
- Eine Ergebnisänderung muss alle davon abhängigen Folgepaarungen,
  Qualifikationsentscheidungen und abgeleiteten Ergebnisse invalidieren.
- Walkover und Aufgabe bestimmen einen Sieger, zählen aber keine gespielten
  Legs. Die Siegerseite erhält den Matchsieg; der Gegner verliert. Statistik-
  und Leg-Differenzwerte bleiben unverändert.
- Ein Abbruch hat keinen Sieger und lässt das Match offen, bis es wiederholt
  oder ausdrücklich anders abgeschlossen wird.
- Eine Annullierung ohne Wertung schließt Gruppenbegegnungen ohne Einfluss auf
  die Tabelle. KO-Begegnungen bleiben dagegen offen, weil ein Sieger für den
  Turnierpfad benötigt wird.
- Ergebniszustand und Score sind getrennt gespeichert. Das verhindert, dass
  ein Ergebnis ohne Score mit einem regulär gespielten 0:0 verwechselt wird.

## Identität

Jede Teilnahme hat eine stabile `participantId`. Gleicher Name oder gleiches
Spielerprofil darf keine zwei Teilnahmen zusammenführen. Migrationen erzeugen
fehlende IDs deterministisch und speichern sie bei der nächsten regulären
Speicherung dauerhaft.

## Double-KO-Finale

Neue Double-KO-Phasen verwenden das klassische Reset-Final: Gewinnt der
Losers-Bracket-Sieger das erste Grand Final, wird ein zweites Finale gespielt.
Ein ausdrücklich gespeicherter Wert `finalEndsTournament: true` beendet das
Turnier stattdessen nach dem ersten Finale. JSON-Daten ohne dieses historische
Feld behalten beim Laden die bisherige `false`-Bedeutung.

## KO-Fortschreibung

- Ein Platz in einer Folgerunde wird erst aus einer Quellpartie besetzt, wenn
  deren Ausgang feststeht: durch Ergebnis, Walkover, Aufgabe, Annullierung oder
  ein echtes Freilos.
- Eine nur teilweise besetzte Partie ist kein Freilos, auch wenn das Bracket
  Freilose grundsätzlich zulässt. Bis zur Entscheidung zeigt die Oberfläche die
  Quellbezeichnung statt eines Spielernamens.
- Diese Regel gilt für Einfach-KO, Doppel-KO, Triple-KO und Platzierungsspiele.

## Tie-Breaker und Gleichstand

- Die Tie-Breaker-Reihenfolge ist derzeit phasenbezogen und gilt für alle
  Gruppen dieser Phase, auch wenn gespeicherte Daten unterschiedliche
  Gruppen-Spielarten enthalten. Kriterien ohne gültige Werte für eine Gruppe
  werden übersprungen; die Reihenfolge wird nicht stillschweigend pro Gruppe
  umgedeutet.
- Ein Gleichstand nach allen aktiven Kriterien bleibt fachlich ein Gleichstand.
  Die stabile Teilnehmerreihenfolge darf die Anzeige reproduzierbar sortieren,
  ist aber keine zusätzliche Wertungsregel.
- Eine manuelle oder zufällige Grenzentscheidung gilt nur für den
  Teilnehmer- und Wertungsstand, auf dessen Basis sie getroffen wurde. Ändert
  sich dieser Stand, ist die Entscheidung zu verwerfen und neu zu treffen.

## Swiss-Erstrunde

Neue Swiss-Phasen bieten drei explizite Startarten: zufällige Reihenfolge,
Elo-Setzliste und Teilnehmerreihenfolge als Setzliste. Die zufällige Variante
speichert Seed, Methode und Algorithmusversion, damit ein Neustart dieselbe
Erstrunde erzeugt. Nicht unterstützte Algorithmusversionen werden abgewiesen,
statt unbemerkt mit geänderten Regeln neu zu paaren.
Bestandsphasen ohne diese Felder behalten die bisherige
Teilnehmerreihenfolge. Spätere Swiss-Runden werden anhand des Zwischenstands
gebildet; wiederholte Paarungen werden gesucht, bis die Paarung vollständig
gefunden, nachweislich unmöglich oder das Suchbudget ausgeschöpft ist. Diese
drei Ergebnisse sind unterscheidbar.

## Kapazitätsgrenze

Eine Phase darf höchstens 500 Begegnungen enthalten. Die Grenze wird vor der
Round-Robin-Generierung und beim Aufbau von Gruppenphasen geprüft. Sie ist eine
Produktgrenze der Turnierphase, nicht nur eine Grenze der Zeitschätzung.
