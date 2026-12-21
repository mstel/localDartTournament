# Live-Turnier (URL-Ansicht)

## Ziel

Ein laufendes Turnier kann über eine eigene HTTPS-URL und einen QR-Code für
Zuschauer freigeschaltet werden. Die Ansicht ist bewusst schlank, enthält
ausschließlich Turnierinformationen und verwendet anonymisierte Namen.

## Freigabe

- Schalter in den Turniereinstellungen unter **Zeit und Uhr Einstellungen**:
  **„Turnier Live sichtbar machen?“**
- Ohne aktiven Schalter wird nichts veröffentlicht und keine URL angezeigt.
- Jede Veröffentlichung erhält eine zufällige UUID und einen eigenen Link;
  ein neueres Turnier kann keinen bestehenden Link überschreiben.
- Der Link enthält die UUID und den öffentlichen Supabase-Publishable-Key.
  Dieser Key ist kein Service-Role-Key und gewährt keine Schreibrechte.
- QR-Code und URL werden pro Turnier erzeugt. Der frühere statische QR-Code
  und die feste URL sind Legacy und dürfen für neue Turniere nicht
  weitergegeben werden.

## Namensregel

- Veröffentlicht wird immer **Vorname + Nachnameinitial**, z. B. `Lena M.`.
- Vollständige Nachnamen und Spitznamen erscheinen nie.
- Die Regel gilt für Teilnehmerlisten, Tabellen, Brackets, Bestleistungen und
  alle Ergebnislisten gleichermaßen.

## Erlaubte Inhalte

- Tabellen & Zwischenstände
- KO-Baum
- Spielernamen mit abgekürztem Nachnameninitial
- Standings
- Bestleistungen
- Laufende Partien
- Offene und abgeschlossene Begegnungen
- Kurze Formatbeschreibung, z. B. `501 Double Out Best of 3 Legs`,
  `Gruppen`, `Top 8 weiter`, `Single KO Finale 501 Best of 3 Legs`,
  `Spiel um Platz 3`, Tie-Breaker
- Uhr mit Start und voraussichtlichem Ende
- Statischer End-Screen mit Ergebnisübersicht

## Ausgeschlossene Inhalte

- Insights
- Elo / Rangliste
- Achievements
- Board-Zuweisungen
- Interne Turniereinstellungen
- Hinweise
- Tonausgabe
- Vollständiger Turnierlog
- Spielerstatistiken
- Jahresrückblicke
- Vergangene Turniere

## Technische Randbedingungen

- Die App veröffentlicht anonymisierte JSON-Daten über eine authentifizierte
  RPC in `public.live_publications`. Direkter Tabellenzugriff ist durch RLS
  und fehlende Tabellenrechte gesperrt.
- Leser rufen ausschließlich `read_live_tournament(publication_id)` auf.
  Abgelaufene oder widerrufene Daten werden nicht zurückgegeben.
- Das Betreiberkonto kann eigene Veröffentlichungen von jedem angemeldeten
  Gerät widerrufen. Zusätzlich kann jedes Gerät mit dem zufälligen
  Revocation-Capability-Token die konkrete Veröffentlichung ohne aktuelle
  Anmeldung widerrufen. Server-seitig wird nur dessen SHA-256-Hash gespeichert;
  das Token liegt in den privaten Turniereinstellungen und Backups, nicht im
  öffentlichen Payload.
- Veröffentlichungen laufen zwei Stunden nach dem letzten Heartbeat ab. Die
  Viewer-RPC gibt sie ab diesem Zeitpunkt sofort nicht mehr aus. `pg_cron`
  löscht abgelaufene Zeilen spätestens beim nächsten Fünf-Minuten-Lauf; Ablauf
  ist daher keine sofortige physische Löschung.
- Der bisherige feste Storage-Pfad `verein-live/latest.json` bleibt nur für
  die einmalige Migration alter Veröffentlichungen lesbar. Die neue App
  versucht, eine passende alte Veröffentlichung mit dem angemeldeten
  Betreiberkonto zu löschen. Scheitert das, wird die neue Veröffentlichung
  gestoppt und der verbleibende öffentliche Altstand ausdrücklich gemeldet.
- Die HTML-Ansicht wird über GitHub Pages bereitgestellt. Supabase Edge
  Functions schreiben HTML auf der Standarddomain zu `text/plain` um; Storage
  ergänzt außerdem eine Sandbox-CSP. Deshalb werden HTML und JavaScript auf
  einem regulären statischen Website-Host ausgeliefert.
- Die Ansicht lädt die einzelne Veröffentlichung alle 30 Sekunden neu. Bei
  5–10 Zuschauern ist der Verbrauch vernachlässigbar.
- Es wird keine zweite Turnierlogik eingebaut: Tabellen, Brackets,
  Weiterkommen und Formattexte stammen aus den bestehenden Engines.
- Push-Benachrichtigungen sind ein separater späterer Schritt und nicht Teil
  dieser ersten Umsetzung.

## Einmalige Einrichtung

1. Die Migration
   [`202611230001_live_tournament_bucket.sql`](../supabase/migrations/202611230001_live_tournament_bucket.sql)
   wird nur für die Bereinigung alter Storage-Veröffentlichungen benötigt.
2. Die Migration
   [`202611250001_live_publications.sql`](../supabase/migrations/202611250001_live_publications.sql)
   im Supabase-Projekt ausführen. Sie erstellt die RPCs, aktiviert RLS und
   richtet die zeitgesteuerte Bereinigung ein. Vor der Ausführung ist
   `pg_cron`-Verfügbarkeit sicherzustellen; die Migration aktiviert die
   Supabase-Erweiterung selbst.
3. Repository Settings → Pages → Build and deployment → Source
   **GitHub Actions** auswählen. Danach unter Actions den Workflow
   **Deploy live tournament viewer** einmal über **Run workflow** starten.
   Diese Einstellung ist erforderlich, weil Supabase HTML auf den
   Standarddomains als `text/plain` ausliefert. Die App-Berechtigung erlaubt
   keinen Zugriff auf die Repository-Admin-Einstellung.
4. Alte feste Veröffentlichungen zuerst in der bisherigen App mit dem
   ursprünglichen Betreiberkonto deaktivieren. Sie können ohne dieses Konto
   nicht sicher zugeordnet werden. Neue Versionen erzeugen eindeutige Links;
   beim Deaktivieren löscht die RPC die konkrete Datenbankzeile sofort.

Nach einem Release lässt sich die Seite hier prüfen:

```powershell
curl.exe -I "https://mstel.github.io/localDartTournament/live/"
```

Erwartet wird `Content-Type: text/html`.

### Einbindung in eine Vereins-Homepage

Die Zuschaueransicht lässt sich mit dem individuellen Link eines Turniers
direkt einbetten:

```html
<iframe
  src="https://mstel.github.io/localDartTournament/live/?publication=<ID>&amp;apikey=<PUBLISHABLE_KEY>"
  title="Turnier live"
  loading="lazy"
  style="width:100%; min-height:80vh; border:0"
></iframe>
```

Falls die Homepage eine eigene Content-Security-Policy verwendet, muss sie die
GitHub-Pages-Domain als `frame-src` erlauben.

Ohne den individuellen Veröffentlichungslink zeigt die Seite keine
Turnierdaten. Nach dem Widerruf wird der Payload gelöscht; nach Ablauf wird er
nicht mehr ausgeliefert und durch den Cron-Lauf endgültig entfernt.
