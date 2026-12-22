# Desktop- und Mobile-Design

Stand: 22.12.2026 (Version 6.0.2+209). Die Vorgaben in `AGENTS.md` gelten für alle weiteren UI-Änderungen.

## Gemeinsame Layouts

`AdaptiveContentList` begrenzt Formular- und Listenansichten auf 1120 logische Pixel, zentriert sie auf Desktop und reduziert seitliche Ränder unter 600 Pixel auf maximal 16 Pixel. SafeArea und Scrollen bei eingeblendeter Tastatur sind berücksichtigt. Brackets und andere räumliche Arbeitsflächen behalten ihre eigene Breitensteuerung.

`AdaptiveTileLayout` verteilt Kacheln auf ein bis drei Spalten. Die Mindestbreite richtet sich auch nach der Schriftgröße. Kacheln haben keine feste Höhe.

`SportAppShell` (`lib/app/navigation/`) stellt die gemeinsame Bereichsnavigation bereit: ab 1100 Pixel und geeigneter Textgröße als Seitenleiste, darunter kompakt oberhalb des Inhalts.

## Geprüfte Kernbereiche

| Bereich | Layout-Verhalten |
| --- | --- |
| Hauptmenü | Mehrspaltige Bereichskacheln auf Desktop; eine Spalte auf Mobile. |
| Turnierliste & Einzelimport | Gemeinsame lesbare Inhaltsbreite, Filter und Aktionen umbrechen sauber. |
| Spielerkatalog & Statistiken | Suchfeld und „Spieler vergleichen“-Button nebeneinander auf Desktop, gestapelt unter 520 px. |
| Einstellungen, Backups, Updates | Seitennavigation ab 840 Pixel; kompakte Bereichsauswahl bei kleinen Fenstern oder großer Schrift. |
| Turniererstellung | Auswahlfelder passen sich der Breite an; lange Texte und Tie-Breaker brechen sauber um. |
| Turnierdurchführung & Zweitmonitor | Kompakte Ansichtsauswahl auf Mobile, beschriftete Segmente auf Desktop; Brackets/Boards nutzen volle Breite. |
| Team Game & Ergebnisse | Responsive Spalten und Podiumskarten ohne feste Texthöhen. |

## Wiederholbare Prüfungen

```powershell
flutter analyze --no-pub lib
flutter test --no-pub test/adaptive_layout_test.dart test/responsive_pages_test.dart
flutter test --no-pub test/tournament_simulation_matrix_test.dart
```

Die Baustein- und Seitentests decken 320x568, 360x800, 800x600 und 1440x900 mit 100 % und 200 % Schriftgröße ab. Optionale PNG-Vorschauen unter `build/layout_previews/` lassen sich über `--dart-define=LAYOUT_PREVIEW_FONT=C:/Windows/Fonts/segoeui.ttf` erzeugen.

## Grenzen der Prüfung

Die Tests prüfen repräsentative Ausgangszustände im Headless-Widget-Test. Sie ersetzen keinen Durchlauf auf einem physischen Smartphone (Touch-Gesten, Bildschirmtastatur, Screenreader) und keine Live-Abnahme mit mehreren physischen Monitoren.
