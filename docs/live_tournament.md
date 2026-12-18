# Live-Turnier (URL-Ansicht)

## Ziel

Ein laufendes Turnier kann über eine stabile HTTPS-URL und einen QR-Code für
Zuschauer freigeschaltet werden. Die Ansicht ist bewusst schlank, enthält
ausschließlich Turnierinformationen und verwendet anonymisierte Namen.

## Freigabe

- Schalter in den Turniereinstellungen unter **Zeit und Uhr Einstellungen**:
  **„Turnier Live sichtbar machen?“**
- Ohne aktiven Schalter wird nichts veröffentlicht und keine URL angezeigt.
- Die URL enthält einen festen Kanal, nicht die Turnier-ID. Der QR-Code bleibt
  daher über mehrere Turniere hinweg gültig.
- Stabile Zuschauer-URL:
  `https://rbcsrqisbuutnnxpmcvp.supabase.co/functions/v1/live-tournament-viewer?channel=verein-live`
- Druckbarer QR-Code: `docs/live_tournament_qr.png` (828 × 828 px, hohe
  Fehlerkorrektur). Erzeugbar mit `dart run tool/generate_live_qr.dart`.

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

- Die Daten werden als kleines versioniertes JSON-Dokument in einen
  zweckgebundenen Supabase-Storage-Bucket geschrieben.
- Die App lädt den Viewer als rohes HTTP-Dokument mit
  `Content-Type: text/html; charset=utf-8` hoch. Multipart-Uploads wurden von
  Supabase Storage in diesem Projekt mit veralteten `text/plain`-Metadaten
  ausgeliefert.
- Eine öffentliche Supabase-Edge-Function liefert den Viewer als HTML mit einer
  passenden Content-Security-Policy aus. Supabase Storage selbst ergänzt eine
  Sandbox-Policy und ist deshalb nicht der geeignete Endpunkt für eine Seite,
  deren JavaScript die Live-Daten nachladen muss.
- Die Ansicht lädt das öffentliche JSON-Dokument alle 30 Sekunden neu. Bei
  5–10 Zuschauern ist der Verbrauch vernachlässigbar.
- Es wird keine zweite Turnierlogik eingebaut: Tabellen, Brackets,
  Weiterkommen und Formattexte stammen aus den bestehenden Engines.
- Push-Benachrichtigungen sind ein separater späterer Schritt und nicht Teil
  dieser ersten Umsetzung.

## Einmalige Einrichtung

1. Migration `supabase/migrations/202611230001_live_tournament_bucket.sql` im
   Supabase-Projekt `rbcsrqisbuutnnxpmcvp` ausführen. Sie erzeugt den
   öffentlichen, nur lesbaren Bucket `live-tournament`. Der private Bucket
   `dart-app-backups` bleibt unverändert.
2. Die Edge-Function `supabase/functions/live-tournament-viewer/index.ts` in
   das Projekt deployen. Einmalig mit der Supabase CLI:

   ```powershell
   supabase login
   supabase link --project-ref rbcsrqisbuutnnxpmcvp
   supabase functions deploy live-tournament-viewer
   ```

   `supabase/config.toml` konfiguriert diese öffentliche Lesefunktion ohne
   JWT-Pflicht. Sie darf nur den öffentlichen Viewer aus dem Live-Bucket
   ausliefern; die Turnierdaten bleiben durch die bestehenden Storage-Policies
   beschränkt.
3. Die App lädt `assets/live/live_viewer.html` nach **Jetzt veröffentlichen**
   unter `verein-live/index.html` hoch. Die Edge-Function liefert diese Datei
   unter der stabilen Zuschauer-URL als ausführbares HTML aus.
4. Solange der Schalter aktiv ist, schreibt die App `verein-live/latest.json`
   alle 30 Sekunden neu. Beim Deaktivieren wird das JSON entfernt; die leere
   Viewer-Seite bleibt unter der festen URL erreichbar.

Die bisherige direkte Storage-URL für `index.html` kann im Dashboard weiterhin
den HTML-Quelltext anzeigen: der Storage-Endpunkt antwortet mit
`Content-Type: text/plain` und einer Sandbox-CSP. Das ist der Grund, warum die
Seite nicht ausgeführt wird. Nach dem Function-Deploy muss die App einmal
**Jetzt veröffentlichen** ausführen. Die richtige URL lässt sich so prüfen:

```powershell
curl.exe -I "https://rbcsrqisbuutnnxpmcvp.supabase.co/functions/v1/live-tournament-viewer?channel=verein-live"
```

Erwartet wird `Content-Type: text/html; charset=utf-8`.

### Einbindung in eine Vereins-Homepage

Die Zuschaueransicht lässt sich direkt einbetten:

```html
<iframe
  src="https://rbcsrqisbuutnnxpmcvp.supabase.co/functions/v1/live-tournament-viewer?channel=verein-live"
  title="Turnier live"
  loading="lazy"
  style="width:100%; min-height:80vh; border:0"
></iframe>
```

Falls die Homepage eine eigene Content-Security-Policy verwendet, muss sie die
Supabase-Domain als `frame-src` erlauben.

Die QR-URL ist bereits dauerhaft gültig. Bevor Migration und erster Upload
erfolgt sind, zeigt sie noch keine Turnierdaten an.
