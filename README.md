# 🎯 DartTournamentPro (Dart Turnierverwaltung)

[![Zielversion](https://img.shields.io/badge/Zielversion-6.0.5%2B212-blue.svg)](CHANGELOG.md)
[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart)](https://dart.dev)
[![Plattformen](https://img.shields.io/badge/Plattformen-Windows%20|%20Android%20|%20Linux%20|%20macOS-success.svg)]()

**Die professionelle Komplettlösung für Dartturniere, Vereinsbetrieb, Spielerstatistiken und Ranglisten.**

DartTournamentPro ist eine moderne, hochflexible Dartturnier- und Vereinsverwaltungsanwendung für den Steeldartsport. Sie vereint die Organisation und Durchführung von Turnieren mit automatischer Board-Zuweisung, Sprachansagen, einer zentralen Spielerverwaltung, detaillierten Statistiken, konfigurierbaren Elo- und Punkteranglisten sowie einem motivierenden Errungenschafts- und Levelsystem.

> **Zielstand: 6.0.5+212** – Intelligente Formatfinder-Rangfolge für sportlich faire Turnierformate, „Egal“-Spieldistanzen mit Bo3/Bo5-Präferenz, harte exakte Gruppenzahlfilter, invertierte Verkürzungs-Einstellung und standardmäßige Platzierungsspiele um Platz 3 bei geeigneten KO-Finalen. Details: [Technische Referenz](docs/tournament_system_technical_reference.md) · [CHANGELOG](CHANGELOG.md)

---

## 📋 Inhaltsverzeichnis

1. [Funktionen im Überblick](#-funktionen-im-überblick)
2. [Menüstruktur & Navigation](#-menüstruktur--navigation)
3. [Turnierverwaltung](#-turnierverwaltung)
   - [Turniererstellung & KI-Formfinder](#turniererstellung--ki-formfinder)
   - [Unterstützte Spielsysteme & Modi](#unterstützte-spielsysteme--modi)
   - [Live-Turnierleitung & Board-Management](#live-turnierleitung--board-management)
   - [Player Insights & Live-Statistiken](#player-insights--live-statistiken)
   - [Sprachausgabe & Audio-Ansagen](#sprachausgabe--audio-ansagen)
   - [Zweitmonitor, TV-Präsentation & Live-Ticker](#zweitmonitor-tv-präsentation--live-ticker)
4. [Spielerverwaltung & Profile](#-spielerverwaltung--profile)
5. [Statistiken & Jahresrückblicke](#-statistiken--jahresrückblicke)
6. [Ranglisten & Wertungssysteme](#-ranglisten--wertungssysteme)
7. [Errungenschaften & Levelsystem (Achievements)](#-errungenschaften--levelsystem-achievements)
8. [Einstellungen & Werkzeuge](#-einstellungen--werkzeuge)
9. [Schnittstellen & Cloud-Synchronisation](#-schnittstellen--cloud-synchronisation)
10. [Entwicklung & Start](#-entwicklung--start)
11. [Dokumentation](#-dokumentation)

---

## ✨ Funktionen im Überblick

- **Vielseitige Spielsysteme:** Kombination von bis zu 4 Etappen (Gruppenphasen, Single KO, Double KO, Triple KO, Kratzer mit Bonusleben, Schweizer System, Ligaspiele und Freundschaftsspiele).
- **KI-gestützter Turnierformfinder:** Bewertet Turnierstrukturen nach Fairness, Gegner-Vielfalt, Gruppengrößen, Finalgröße und Spieldistanz; Zeitnähe wird erst in einem nachvollziehbaren zweiten Schritt berücksichtigt. Bevorzugt werden Gruppen-/Swiss-KO sowie große Einzelgruppen-Rundturniere, nicht mehrfach wiederholte Begegnungen.
- **Turnierleiter-Dashboard:** Intelligente Scheibenzuweisung, automatisches Nachrücken freier Boards, Prioritätssteuerung bei Spielrückständen und Match-Empfehlungen.
- **Einheitlicher Spielplan:** Drei Turnierleiter-Modi – `Dynamisch` mit turnierweiter Neubewertung ohne Board-Zuweisung, `Fest – Gruppenbasiert` mit verbindlichen Gruppen-Boards und `Fest – Turnierweit` als frei kombinierbare Empfehlungsreihenfolge.
- **Turniersimulation:** Reproduzierbare Simulation mit Seed, Einzel- oder Zufallsschritten, manuellen Starts, automatischer Planung, Undo und Ereignislog – ohne Einfluss auf echte Spielerstatistiken.
- **Gleichstandsentscheidungen:** Manuelle, zufällige oder ausgespielte Lösungen für Gleichstände an Qualifikationsgrenzen und bei späterer Setzung, Platzierung und Endrangfolge; Mehrpersonengleichstände können als Mini-Round-Robin oder gemeinsames Stechen entschieden werden.
- **Turniernotizen:** Freitext-Notizen in der Übersicht, die gespeichert bleiben und auch nach Turnierabschluss verfügbar sind.
- **Text-to-Speech & Soundeffekte:** Automatische Audio-Ausrufe für aufgerufene Begegnungen ("Spieler A gegen Spieler B an Board X") und Erinnerungen bei freien Boards.
- **Player Insights:** Live-Statistikbadges an Spielpaarungen (Siegesserien, Angstgegner, Rivalen, Decider-Stärke, Formkurven).
- **Zweitmonitor-Modus & Standalone-App:** Vollbild-Präsentationsmodus mit phasenbezogenen Standardlayouts, KO-Baum- und Kratzer-Übersichten, Ereignishinweisen sowie aktiven Partien, Scheibenbelegung und QR-Code für Zuschauer.
- **Errungenschaften & XP-System:** Über 8 Kategorien an Erfolgen mit Spieler-Levels, XP-Fortschritt und pro Rangliste individuell anpassbaren Zielwerten.
- **Flexible Ranglisten:** ELO-Ranglisten mit Tiersystem (Divisionen) und interaktiven Trajektorien sowie klassische Punkteranglisten (Serienwertungen) mit Hochformat-PNG-Export.
- **Zentrale Spielerverwaltung:** Spielerprofile mit Averages, aufklappbaren Bestleistungen mit Turnierlink, Monatsstatistiken und Performance-Diagrammen.
- **Challonge-Import:** Nahtloser Import von Challonge-Turnieren inklusive Zuordnung zu Spielerkatalogen und rückwirkender Ranglistenberechnung.
- **Supabase Cloud-Sync & Backups:** Kontobasierte Cloud-Sicherung, versionsbezogene SQLite-Sicherungen und lokaler Sicherheits-Reset.
- **Website Read-Only API (v1 & v2):** Schreibgeschütztes Bereitstellen von Ranglisten, Profilen, Turnieren, Siegern, Phasenansichten, Win-Rate-Serien und Achievements für Vereinshomepages via Supabase Edge Function.
- **In-App-Update:** Direkte Update-Installation für Windows und Android.

---

## 🧭 Menüstruktur & Navigation

Die Navigation passt sich automatisch an das Display an (Sidebar auf Desktop-Monitoren, mobiles Dropdown-Menü auf kompakten Bildschirmen):

| Menüpunkt | Beschreibung |
|---|---|
| **Übersicht** | Startseite mit Schnellstart, Schnellzugriffen, Cloud-Status und dynamischen rotierenden Infokarten (Turniere, Ranglisten, Bestleistungen). |
| **Turniere** | Übersicht gespeicherter Turniere, Schnellsuche, Filter, Neuanlage, Schnellbearbeitung, Einzelturnier-Import (JSON/HTML), Challonge-Import und Archivierung. |
| **Spielerkatalog & Statistiken** | Zentraler Spielerkatalog, externe Kennungen (Autodarts, Scolia, 3K), Challonge-Links, Spieler-Vergleich und detaillierte Spielerprofile. |
| **Vereinsstatistiken** | Ranglisten- und Vereins-Jahresrückblicke, Bestleistungen und Leistungsdiagramme. |
| **Ranglisten** | Elo- und Punkteranglisten, Tiersystem, chronologische Match-Historien, monatliche Vereinsperformance und PNG-Export. |
| **Einstellungen** | Erreichbar über das Zahnrad oben rechts; unterteilt in *Daten*, *Updates*, *Darstellung* und *Sonstige Einstellungen*. |

---

## 🏆 Turnierverwaltung

### Turniererstellung & KI-Formfinder

Turniere können flexibel für verschiedene Zwecke erstellt werden:
- **Normales Turnier:** Freies Turnier ohne Ranglistenbezug.
- **Ranglistenturnier:** Wertung für eine oder mehrere ausgewählte Ranglisten.
- **Ligaspiel:** Spielbericht-Modus für Vereins-Ligabegegnungen (Einzel, Doppel, Board-Runtime).
- **Freundschaftsspiel:** Schneller Wettkampf zweier Spieler.
- **Turnierformfinder:** Ermittelt nach Teilnehmerzahl, Boards, Wunschdauer und expliziten Filtern ein sportlich sinnvolles Format. „Egal“ bevorzugt Bo3/Bo5, die Gruppenzahl kann exakt begrenzt werden, und Platz 3 wird in geeigneten KO-Finalen standardmäßig ausgespielt.

### Unterstützte Spielsysteme & Modi

Bis zu **3 Etappen** können kombiniert werden (z. B. Gruppenphase gefolgt von K.-o.-Runde):
- **Gruppenphase:** Round Robin (Einfach-/Mehrfachrunde), Mini-KO, Begrenzung der Spiele pro Spieler, konfigurierbare Tie-Breaker (Matchpunkte, Legdifferenz, gewonnene Legs, direkter Vergleich), Gruppen-Position-Editor.
- **Single Knockout:** Klassischer K.-o.-Baum mit optionalem Spiel um Platz 3.
- **Double Knockout:** Winner- und Loser-Bracket mit Re-Entry-Möglichkeit.
- **Triple Knockout:** Drei Bracket-Ebenen (A-, B- und C-Bracket) für ausgedehnte Turniere.
- **Kratzer-Turnier (Elimination):** Traditionelles Darts-Ausscheidungsverfahren mit Leben ("Kratzern"), Neuauslosung je Runde (3–6 Spieler pro Board), Option "Gleiche Kratzerzahl bevorzugen", Bonusleben bei 180ern und Zeitprognose.
- **Schweizer System (Swiss):** Paarungen nach Zwischenstand mit Buchholz-Feinwertung.

### Live-Turnierleitung & Board-Management

Während des Turniers stehen dem Turnierleiter spezialisierte Ansichten zur Verfügung:
- **Dashboard:** Live-Fortschritt, aktuelle Matches, Podiumsprognose und Gesamtzeitplan.
- **Ergebnisse:** Interaktive Brackets und Tabellen, Bestleistungserfassung (180er, Shortlegs 10–18 Darts, High Finishes bis 170).
- **Turnierleiter-Modus (Director Dashboard):**
  - Schnelle Zuweisung und Überwachung aller Scheiben.
  - Automatisches Nachrücken freier Boards.
  - Prioritätssteuerung: Erkennt Gruppen mit Spielrückständen und empfiehlt Partien zur Vermeidung von Verzögerungen (absolut oder prozentual).
  - **Dynamisch:** Alle offenen Partien werden turnierweit neu bewertet; die Board-Zuweisung entfällt. Kurzzeitig belegte Partien bleiben in der Vorschau sichtbar und werden als übersprungen markiert.
  - **Fest – Gruppenbasiert:** Die Reihenfolge wird gespeichert und ist bearbeitbar. Gruppen spielen verbindlich auf ihren zugewiesenen Boards; ohne spielbare Partie bleibt ein Board frei.
  - **Fest – Turnierweit:** Die Reihenfolge ist eine Empfehlung. Partien dürfen vorgezogen werden, ohne die übrige Reihenfolge zu zerstören; Boards sind frei wählbar.
  - Manuell angepasste feste Reihenfolgen werden gekennzeichnet. Vor einem vollständigen Neuaufbau ist eine Bestätigung erforderlich.
  - **Mehrfach-Boardzuweisung:** Gruppen können ihre Vorschläge auf mehreren Boards spiegeln, aufteilen oder in einer gemeinsamen Zweitmonitor-Kachel mit bis zu sechs Begegnungen zusammenführen.
  - Laufende Partien sind im festen Spielplan grün markiert und gegen Umordnen geschützt.
  - Zeitverschiebung: Bei nachträglichen Datumskorrekturen werden Match-Zeitstempel konsistent verschoben, ohne Uhrzeiten oder Reihenfolge zu beeinträchtigen.
  - Spieler-Rückzug (Player Withdrawal) mit konfigurierbarer Wertung (kampflos oder Streichung).
- **Turniernotizen:** In der Übersicht Freitext festhalten und speichern. Die Notizen bleiben am Turnier gespeichert und auch nach dessen Abschluss lesbar.
- **Isolierte Turniersimulation:**
  - Feste Schrittsimulation mit den Turnierzeiten oder Zufallsschritte mit einstellbarer Dauer (standardmäßig 4 bis 15 Minuten, sekundengenau).
  - Boards laufen unabhängig; automatische Starts lassen sich abschalten, Partien auf freien Boards jederzeit manuell starten.
  - Simulation mit festem Zufalls-Seed wiederholen, Schritte rückgängig machen, Simulation zurücksetzen und Ereignisse im Simulations-Log nachvollziehen.
  - Simulierte Ergebnisse verändern weder echte Turnierergebnisse noch Spielerstatistiken, Ranglisten, Elo oder Errungenschaften.
- **Gruppen- und Ergebnissichten:** Bei drei, sechs, neun oder zwölf Gruppen werden drei Gruppen nebeneinander angeordnet. Tabellen und Zwischenstände können bei breiten Ansichten als eigener Reiter eingeblendet werden; Teilnehmernamen und Kennzahlen sind auf- und absteigend sortierbar, mit Rückkehr zur Standardreihenfolge.

### Player Insights & Live-Statistiken

Direkt an den Spielpaarungen werden situative Badges eingeblendet:
- **Hot Streak / Cold Streak:** Sieg- oder Niederlagenserien.
- **Angstgegner & Rivalen:** Historische Duelle und ausgeglichene Bilanzen.
- **Giant Slayer & Underdog:** Erfolge gegen signifikant höher platzierte Spieler.
- **Decider-Stärke:** Besondere Nervenstärke im letzten Leg.
- **Titelverteidiger & ELO Climber:** Formstarke Spieler im Aufwind.

### Sprachausgabe & Audio-Ansagen

- Automatische Sprachansage (TTS) für aufgerufene Spiele: *„Spieler A gegen Spieler B an Board X“*.
- Anpassbare Namensformate (voller Name oder Vorname + Nachnamenskürzel, Spitznamen bevorzugen).
- Akustische Board-Leerlauf-Erinnerungen bei unbespielten Scheiben (Intervall 1–5 Minuten).
- Ansage organisatorischer Verzögerungshinweise.

### Zweitmonitor, TV-Präsentation & Live-Ticker

- **Zweitmonitor-Modus (`TournamentSecondScreenView`):** Vollbildanzeige für Großbildschirme und Beamer.
- **Standalone-App (`SecondScreenStandaloneApp`):** Kann unabhängig für reine Display-Terminals gestartet werden.
- Zeigt bis zu **4 aktive Partien nebeneinander**, nächste Aufrufe und Brackets.
- Zeigt bei Turnierabschluss dauerhaft die Turnierübersicht mit Platzierungen, Ranglistenänderungen und Bestleistungen; die Standalone-Anzeige schließt nicht automatisch.
- Player Insights erscheinen dezent beim Hover über Spielernamen.
- QR-Code zur Anzeige des mobilen Live-Tickers für Besucher.
- Für öffentliche Live-Turniere erzeugt die App je Turnier einen eindeutigen, widerrufbaren Link und QR-Code.

---

## 👥 Spielerverwaltung & Profile

- **Zentraler Katalog:** Spieler anlegen, suchen, filtern und für alle Turniere wiederverwenden.
- **Externe Verknüpfungen:** Autodarts-Name, Scolia-ID, 3K-Darts-ID und Challonge-Aliases.
- **Detailliertes Spielerprofil:**
  - Gesamtbilanz (Spiele, Legs, Siege, Quoten).
  - Aufklappbare Bestleistungen mit Direktlink zum Turnier.
  - Monatsstatistiken mit Jahresfiltern, Jahressummen und Monatsnamen.
  - Kumulierte Scolia-Messpunkte ab Oktober 2026 mit automatisch abgeleiteten Monatswerten im 100-Leg-Fenster.
  - Performance-Diagramme (Average-Kurven, Win-Rate pro Monat, Bestleistungen, Leistungsentwicklung).
  - Achievement-Status mit Level und XP-Balken.
  - Head-to-Head Spieler-Vergleichsseite.

---

## 📊 Statistiken & Jahresrückblicke

- **Jahresrückblicke:**
  - Analyse nach Rangliste oder individuellem Spieler.
  - Gespielte Legs, Turnierteilnahmen, Monatsaktivität und Bestleistungen-Zusammensetzung.
- **Historischer Statistik-Import:**
  - Import historischer Monatsstatistiken (z. B. aus Excel-Archiven).
  - Saubere Trennung von importierten Monatsaggregaten und tatsächlichen Einzelspielen.
- **Scolia-Messpunkte:** Kumulierte Monatswerte ab Oktober 2026 werden aus den Gesamtsummen abgeleitet; ältere importierte Monate bleiben unberührt.
- **Startseite:** Sieger des letzten Turniers und kompakte Siegesrate pro Monat auf einen Blick.
- **Bestleistungs-Katalog:** Strukturierte Übersicht aller 180er, Shortlegs und High Finishes mit Filter- und Suchfunktionen.

---

## 📈 Ranglisten & Wertungssysteme

### ELO-Ranglisten
- Kontinuierliche Spielstärkeberechnung basierend auf echten Spielergebnissen.
- Konfigurierbarer K-Faktor, Startwert (Standard: 1000) und Rundung.
- **Tiersystem (Divisionen):** Einteilung der Spieler in Ränge (Bronze, Silber, Gold, Platin etc.).
- **Chronologische Korrektheit:** Nachträglich importierte oder eingefügte Turniere berechnen die ELO-Kurve historisch exakt neu.
- Interaktiver Elo-Trajektorien-Chart je Spieler.

### Punkteranglisten (Serienwertungen)
- Punkte für Teilnahmen, gewonnene Sets/Legs und Podestplätze (1., 2., 3. Platz).
- Zusatzpunkte für erfasste Bestleistungen (180er, Shortlegs, High Finishes).
- **Grafik-Export:** Ein-Klick-PNG-Export des Ranglistenstands im optimierten Hochformat zum Teilen auf Social Media oder Vereinsaushängen.

---

## 🎖️ Errungenschaften & Levelsystem (Achievements)

Das integrierte Achievement-System belohnt Aktivität, Spielstärke und Vereinsengagement:
- **8 Kategorien:** *Turniererfolge*, *Spielbetrieb*, *Scoring & Specials*, *Checkout & Präzision*, *Konstanz & Performance*, *Aktivität & Vereinstreue*, *Rivalitäten & Comebacks* sowie *Ranglisten-Awards*.
- **Individuelle Zielwerte:** Jede Rangliste kann eigene Zielvorgaben oder alternative Erfüllungswege definieren (z. B. andere Zielanzahl an 180ern für Hobbyligen).
- **XP & Spieler-Level:** Transparente Erfahrungspunkte mit Levelaufstiegen.
- **Live-Feedback:** Sofortige Freischalt-Benachrichtigungen beim Abschluss der Partie.

---

## ⚙️ Einstellungen & Werkzeuge

Über das Zahnrad-Symbol oben rechts erreichbar:
1. **Daten:** Supabase Cloud-Login, manuelle/automatische Backups, bytegetreue Sicherung und lokaler App-Reset (`ZURÜCKSETZEN`).
2. **Updates:** Integrierter Updater für Windows (mit PowerShell-Prozessüberwachung) und Android.
3. **Darstellung:** Eigenes Vereinslogo hochladen (bis 512 KB), Theme-Auswahl (Vereinsdesign oder Weihnachts-Theme mit Schneefall) und Dark Mode.
4. **Sonstige Einstellungen:**
   - **Player Insight Defaults:** Schwellenwerte für Siegesserien, Angstgegner und Rivalen.
   - **Govee API-Key:** Steuerung vernetzter Vereinsheim-Lichter.
   - **Auslosungsrad (Random Draw Tool):** Eigenständiges Rad für unabhängige Auslosungen.
   - **Turnierformfinder-Parameter:** Anpassung von Leg- und Wurfzeiten für die Zeitkalkulation.
   - **Tie-Breaker-Standardwerte:** Globale Reihenfolge bei Gleichstand.
   - **Dev Tools:** Entwicklerwerkzeuge und Testdaten.

---

## 🔗 Schnittstellen & Cloud-Synchronisation

| Schnittstelle | Funktion |
|---|---|
| **Supabase** | Manuell ausgelöster Cloud-Abgleich mit CAS-Konflikterkennung; ein vollständiger Manifeststand umfasst Turnierarchiv, SQLite-Aktivdatenbank und Papierkorb. Mehrgeräte-Abgleich muss im Zielprojekt praktisch abgenommen werden. |
| **Website Read-Only API (v2)** | Supabase Edge Function zur schreibgeschützten Auslieferung von Ranglisten, Profilen, Turnieren und Achievements für Vereinshomepages. [Details](docs/website_supabase_api.md). |
| **Challonge** | Import von Single KO, Double KO und Round Robin Turnieren inklusive Spieler-Matching. |
| **Govee API** | Lichtsteuerung im Vereinsheim bei Turnierevents. |
| **Autodarts / Scolia / 3K** | Hinterlegung und Verknüpfung externer Spieler-IDs. |

---

## 💻 Entwicklung & Start

### Voraussetzungen
- Flutter SDK (≥ 3.24)
- Dart SDK (≥ 3.5)

### Starten
```powershell
# Abhängigkeiten laden
flutter pub get

# Auf Desktop ausführen
flutter run -d windows
```

### Tests ausführen
```powershell
flutter test
```

---

## 📖 Dokumentation

- Ausführliches Handbuch: [`docs/APP_DOKUMENTATION.md`](docs/APP_DOKUMENTATION.md)
- Technische Turnierreferenz: [`docs/tournament_system_technical_reference.md`](docs/tournament_system_technical_reference.md)
- Architektur-Notiz: [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)
- Speicher- und Update-Sicherheit: [`docs/update-readiness.md`](docs/update-readiness.md)
- Website-API-Spezifikation: [`docs/website_supabase_api.md`](docs/website_supabase_api.md)
- Prioritätshinweise im Turnierbetrieb: [`docs/tournament_priority_hints.md`](docs/tournament_priority_hints.md)
- Release-Notes & Historie: [`docs/releases/`](docs/releases/) und [`CHANGELOG.md`](CHANGELOG.md)

---

**DartTournamentPro – Dein Spiel. Dein Turnier.**
