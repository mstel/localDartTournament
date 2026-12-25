
# 6.0.6+213

- **Formatfinder:** Finale Qualifikationsfelder werden bereits bei der Kandidatenerzeugung auf Top 4, Top 8, Top 16 und Top 32 priorisiert. Top 2/3/5/7 werden nicht als normale automatische Vorschläge erzeugt.
- **Phasenstruktur:** Neue Option „KO-Phase berücksichtigen“ steuert KO-Finale ausdrücklich. Mehrere Gruppen-/Swiss-Phasen werden bei aktivierter KO-Option nur als Fallback behandelt.
- **Wunschdauer:** Die Vorschlagsreihenfolge verwendet die Wunschdauer als zentralen Zeitwert und respektiert Mindest-/Maximaldauer als harte Grenzen.
- **Qualität:** Große Einzelgruppen, Gegner-Vielfalt, Fairness, saubere Finalfelder und begrenzte Vorschläge werden stärker priorisiert.

# 6.0.5+212

- **Formatfinder:** Vorschläge werden jetzt nach Sportqualität, Formatstruktur, Gegner-Vielfalt, Fairness, Finalgröße und Spieldistanz vor der Zeitnähe sortiert. Mehrfach-Round-Robin wird nachrangig behandelt, Ein-Gruppen-Varianten und Swiss-/Gruppen-KO-Formate werden bevorzugt.
- **Spieldistanzen:** Neue Option „Egal“ bevorzugt Bo3/Bo5, die Einstellung „Spieldistanz verkürzen“ ersetzt die alte Sperre mit korrekter Migration, und aufsteigende Phasendistanzen werden fachlich validiert.
- **Finale:** Platzierungsspiele um Platz 3 werden für neue unterstützte KO-Finalphasen ab vier Teilnehmern standardmäßig aktiviert.

# 6.0.4+211

- **Tabellen & Zwischenstände:** Die Aktionen in *Übersicht* und *Leitung* öffnen jetzt eine fokussierte Tabellenansicht statt der Zweitmonitor-Widgets.
- **Spielplanmodus:** *Übersicht* und *Leitung* zeigen am Spielplan den aktiven Modus an. Die Standardwerte lassen sich getrennt für Gruppen-, Swiss- und KO-Phasen sowie für Einzel- und Mehrgruppenphasen festlegen; bei Phasenwechseln wird die passende Einstellung aktiviert. Unzulässige gruppenbasierte Boardzuweisung wird auf turnierweit optimiert normalisiert.
- **Zweitmonitor:** Das separate Fenster wird beim Schließen kontrolliert beendet. Veraltete Prozess-Exit-Meldungen können einen unmittelbar erneut geöffneten Zweitmonitor nicht mehr zurücksetzen.

# 6.0.3+210

- **Spider-Chart & 10-Spiele-Schwelle:** Im Leistungsprofil wird die Anzahl der gewerteten Spiele angezeigt. Spieler unter 10 gewerteten Partien (`stats.matches` bzw. Monats-Matches) werden strikt auf höchstens `0.5` (50 %-Mittellinie) und nicht über den Vereinsdurchschnitt gedeckelt – auch wenn der Vereinsdurchschnitt durch wenige Vergleichswerte höher liegt.
- **Performance-Graphen & Vereinsstatistiken:** Alle Monats- und Jahresvergleichs-Graphen zeichnen nun zusätzlich eine lineare Trendlinie (`Trend ↗` / `Trend ↘` / `Trend →`). Später beginnende Metriken (z. B. Checkout Quote erst ab Oktober bei bereits ab Januar vorhandenen Daten) werden bis zum ersten vorhandenen Monat vorgezogen. In *Gesamt-Performance pro Jahr* steht die Tabelle nun unter den Jahresvergleichs-Graphen, und die Datenpunkte der Jahresgraphen unterstützen Hover-/Tap-Tooltips.
- **Live-Ticker (Leitung, Übersicht, Ergebnisse & Zweitmonitor):** Alle Live-Ticker zeigen nun zuverlässig auch Nichtantritt, Aufgabe, Disqualifikation, Stechen, Abbruch, Annullierung, Undo (`result_undone`) sowie Rückzug/Wiederaufnahme (`kampflos` / `nicht gewertet`) mit eindeutigen Badges an.

# 6.0.2+209

- **Zweitmonitor & Turnierabschluss:** `TournamentTiming.capture` setzt `finishedAt` bei regulären Turnieren nun erst, wenn auch die letzte Phase explizit über *Turnier abschließen* beendet wurde (`completedStageIndexes`). Damit erscheint der *Turnier abgeschlossen*-Screen auf dem Zweitmonitor (und die Live-Deaktivierung) nicht mehr direkt nach dem Eintragen der letzten Partie.
- **KO-Zwischenstände & Status-Spalte:** `Tabellen & Zwischenstände` zeigt in *Übersicht*, *Leitung* und auf dem Zweitmonitor bei KO-Phasen nun direkt die KO-Zwischenstandstabelle statt eines Platzhalter-Hinweises. Die Status-Spalte weist `Turniersieger`, `Ausgeschieden · X. Platz`, `Ausgeschieden (Runde)` und `Im Turnier (Runde)` explizit aus.
- **Ergebniseingabe-Dialog:** *Ergebnisarten und ihre Folgen* ist als kompakter `?`-Hilfebutton neben der *Abschlussart* untergebracht. Die Abstände zwischen *Abschlussart*, *Sieger* und der größer dargestellten Paarung wurden sauber vergrößert. Bei nicht-regulärer Abschlussart (z. B. *Annulliert*) erscheint nach dreimaligem Antippen der Score-Felder ein direkter Hinweis inkl. Schnellwechsel auf *Reguläres Ergebnis*.
- **Vereinsstatistiken (Gesamter Zeitraum):** Die Jahresvergleichs-Tabelle enthält zusätzlich *Bestes Scoring / Monat*, *Bester Average / Monat* und *Bestes Checkout / Monat*; darunter vergleichen Jahres-Graphen den Monatsbestwert (durchgezogen) und den Jahresdurchschnitt (gestrichelt) über die Jahre.

# 6.0.1+208

- **Spielerprofil Spider-Chart & Verlaufsdiagramm:** Der Vergleichs-Spider nutzt bei gewähltem Jahr nun ausschließlich Durchschnitt und Maximum desselben Jahres (und derselben Rangliste). Fehlende Daten für eine Achse starten auf der 50%-Mittellinie statt bei 0%, leere Kategorie-Graphen (z. B. fehlende Checkout-Daten) werden ausgeblendet und Spieler unter 10 Partien in einem Jahr werden im Spider-Chart auf den Vereinsdurchschnitt gedeckelt (inkl. Hinweis beim Hover) und verzerren nicht mehr das Vereinsmaximum.
- **Vereinsstatistiken & Filter:** *Turniere pro Monat* blendet künftige leere Monate am Jahresende aus. Monats-Performance-Karten zeigen oben rechts Bestwert & gewichteten Jahresdurchschnitt sowie eine gestrichelte Durchschnittslinie im Graphen. Bei *Gesamter Zeitraum* erscheint dauerhaft *Gesamt-Performance pro Jahr* und die Monatsgraphen sind eingeklappt. Bestleistungen werden konsistent in Spielerprofil, Vereinsstatistiken und Website-API nach Rangliste bzw. *Alle Turniere* (inkl. Team-/Doppel-/Ligaspiele) gefiltert.
- **In-App Update-Notizen & „Was ist neu“:** Neuer Button *Was ist neu* in den Update-Einstellungen zeigt die letzten Versionen aus dem mitgelieferten `CHANGELOG.md`; GitHub Releases erhalten ab sofort automatisch die passenden Release-Notes unter `docs/releases/`.

# 6.0.0+207

- **KO-Zwischenstände & Live-Ticker:** In *Partien & Ergebnisse* wird bei KO-Phasen rechts unter *KO Baum öffnen* nun die Tabelle *Tabellen & Zwischenstände* angezeigt (sortiert nach KO-Platzierung, optionalen Platzierungsspielen und bei Gleichstand nach der Bewertung vorangehender Gruppen-/Schweizer-System-Phasen). Im Live-Ticker wird bei KO-Partien die genaue Runden- bzw. Platzierungsbezeichnung (`Achtelfinale`, `Viertelfinale`, `Halbfinale`, `Finale`, `Spiel um Platz 3`, `Platz 5/6` usw.) mit angezeigt.
- **Leitung & Abstände:** Im Reiter *Leitung* stehen die Aktionsbuttons (`Phasenaktionen`, `Bestleistung erfassen`, `Tabellen & Zwischenstände`) nun direkt über den Boards. In *Partien & Ergebnisse* wurde der Abstand zwischen *Phasenaktionen* und der Segment-Leiste vergrößert und einheitlich linksbündig ausgerichtet.
- **Wiederöffnen & KO-Folgekorrekturen:** `reopenedForCorrections` bleibt beim Zwischenphasen-Abschluss während einer Korrektur-Session aktiv, sodass Speichern, Undo, Zurücksetzen und erneutes Live-Veröffentlichen eines wiedergeöffneten Turniers fehlerfrei funktionieren. Bei nachträglicher Siegeränderung in einer KO-Phase fragt die App nun gezielt, ob Folgeergebnisse auf den neuen Teilnehmer übertragen oder der betroffene KO-Strang (mit Papierkorb-Snapshot) zurückgesetzt werden soll.
- **Dokumentation:** `docs/tournament_system_technical_reference.md` auf `TournamentSettings.schemaVersion == 3`, einheitliche Capability-basierte Live-Webansicht (Abschnitt 10), abgenommenen Windows-Updater und elf KI-Hinweise (Abschnitt 14) bereinigt.

# 5.5.6+206

- **Gruppenzuweisung & Zweitmonitor:** Bei der manuellen Board-Zuweisung vor bestätigter Gruppenzuweisung erscheint nun ein Bestätigungsdialog; nach Bestätigung gelten die Gruppen automatisch als zugewiesen und werden im Zweitmonitor statt *Warte auf Gruppenzuweisung* direkt angezeigt.
- **Umfangreiches UI- & Layout-Rework:** Übersicht-Aktionen in primär/sekundär gegliedert, Spielplan-Blöcke klarer beschriftet (`Block 1`/`Block 2`), Phasenaktionen in *Partien & Ergebnisse* linksbündig ausgerichtet, Board-Karten in *Leitung* kompakter gestaltet, Ergebnis-Eingabefelder nach oben gezogen, `(2. Monitor)`-Zusätze verkürzt, Einstellungen einheitlich in Cards und Sektionen (*Diagnose & Zurücksetzen*) sortiert, Turniere-Filter einzeilig ab Desktop-Breite, *Turnier erstellen* & *Turnierform-Finder* aufgeräumt, Spielerprofil-Netzdiagramm & Kachelhöhen korrigiert, `Checkout Quote` Y-Achse bei kleinem Wertebereich feiner skaliert, Monatsbalken auf `Jan`–`Dez` umgestellt und Kalender-Button aus dem überlappenden FAB in die Kopfzeile verlegt.
- **Performance-Optimierungen:** `TournamentStorage.loadTournamentById` für 1s/2s-Zweitmonitor-Polling ohne Laden aller Turniere; `_archivedTournamentById` und `_ensureArchiveLayout` ohne redundantes Parsen/Baumtraversieren; `TournamentTrash` nutzt Background-Isolate (`compute`) für große JSON-Dateien; `uploadIncrementalWorkspace` spart die verworfene Vollbackup-Kompression ein.

# 5.5.5+205

- **Windows-Updater:** `startWindowsHelper` verwendet unter Windows wieder `ProcessStartMode.normal` (statt `ProcessStartMode.detached`), damit `powershell.exe` das Update-Hilfsskript zuverlässig startet und nicht 120 Sekunden auf `restart.started` wartet. `AppBootstrap.releaseLock()` bleibt aktiv.

# 5.5.4+204

- **Gleichstände vor Turnierabschluss:** Offene Gleichstände in der Endplatzierung einer finalen KO-Phase werden nun **vor** dem endgültigen Turnierabschluss über `FinalRankingTieDialog` abgefragt statt erst nachträglich auf der Ergebnisseite. Zur Auswahl stehen neben Zufallsauslosung, manueller Reihenfolge und Stechen auch die Kriterien einer vorherigen Gruppenphase (Matchpunkte, Legdifferenz, gewonnene Legs, direkter Vergleich, Buchholz, Median-Buchholz, Elo).
- **Einstellungen:** Die internen Sortiergewichte *Bewertung (Strafpunkte)* des Turnierformfinders wurden aus der Einstellungs-UI ausgeblendet.
- **Tests & Dokumentation:** `test/app_push_test.dart` auf `mstel Test` bereinigt; `docs/responsive_design.md`, `README.md` und `CHANGELOG.md` auf Stand `5.5.4+204` gebracht.

# 5.5.3+203

- **Turnier-Einstellungen & Live-Daten:** Tie-Breaker-Einstellungen in laufenden Turnieren standardmäßig eingeklappt. Supabase-400/NoSuchKey-Antworten bei fehlenden Live-Objekten werden wie 404 behandelt, sodass das Aktivieren, Deaktivieren und Schließen von Live-Turnieren nicht mehr blockiert.
- **Zweitmonitor KO-Baum:** Aktive Partien erhalten im KO-Baum die grüne Aktiv-Umrandung; der deaktivierte Stift-Button auf nicht editierbaren Ansichten (z. B. Zweitmonitor) wird ausgeblendet.
- **Ergebniseingabe & Simulation:** „Walkover / Nichtantritt“ in „Nichtantritt“ umbenannt und alle Ergebnisarten sowie Ausstiegsmodi mit erklärenden Tooltips (inkl. Turnier-, Statistik- und Elo-Auswirkung) versehen. Unvorhergesehene Simulationsereignisse decken nun auch Nichtantritt, Aufgabe, Disqualifikation, Unterbrechung und Annullierung ab und melden Ereignisse per kurzem Hinweis-Popup.
- **Vereinsstatistiken:** Bullseye Finishes werden in `RankingYearReviewService` nun auch über Teilnehmernamen bzw. Profile aufgelöst, wenn `playerProfileId` an der Bestleistung fehlt oder ein Match-Gegner kein Profil hat.
- **Navigation & Einzelturnier-Import:** „Spielerstatistiken“ entfernt und in „Spielerkatalog & Statistiken“ (inkl. „Spieler vergleichen“) integriert. Einzelne Turniere können nun direkt über JSON- oder HTML-Exportdateien importiert werden (inkl. Duplikat-Abfrage: Überschreiben oder Kopie).
- **Windows-Updater:** `AppBootstrap.releaseLock()` gibt `app.lock` vor dem `exit(0)` explizit frei; der Windows-Update-Helper wird mit `ProcessStartMode.detached` gestartet und protokolliert Sperrdetails im Fehlerfall.
- **Aufräumarbeiten:** Govee-Integration und veraltete Scorer-/Autoscore-/Bot-Dokumentation entfernt.

# 5.5.2+202

- **Öffentliche Live-Daten:** Veröffentlichungen erhalten eindeutige IDs und
  zufällige Widerruf-Capabilities. Betreiberkonto oder Capability können eine
  konkrete Veröffentlichung widerrufen; fehlgeschlagener Widerruf wird nicht
  als Erfolg ausgegeben. Ablauf blendet Daten sofort im Viewer aus, die
  serverseitige Bereinigung erfolgt spätestens durch den Cron-Lauf.
- **Cloud-Synchronisierung:** Das versionierte Workspace-Manifest bindet
  Turnierarchiv, aktive SQLite-Datenbank, Einstellungen und Papierkorb an
  denselben CAS-Commit. Parallele Uploads mit veralteter Revision werden
  abgewiesen.
- **Ressourcenschutz:** Zentrale Grenzen prüfen höchstens 500 Teilnehmer,
  500 eindeutige Matches pro Phase und 5.000 geplante Matches pro Turnier,
  einschließlich reservierter Kapazität für dynamische Matches und noch nicht
  materialisierte Phasen. Backup-Prüfung verwendet dieselbe Regel.
- **Ergebnisintegrität:** Elo-Replays und phasenbezogene Laufzeitberechnungen
  zählen gemeinsam referenzierte Matches nur einmal. Cache-Signaturen erkennen
  Ergebniskorrekturen auch innerhalb derselben Millisekunde. Legacy-IDs,
  abhängige Folgephasen und der Erhalt tatsächlicher Bestleistungen bei Undo
  und Reset sind durch Regressionstests abgedeckt.
- **Abnahmegrenzen:** Eine produktive Mehrgeräteprüfung, die Ausführung der
  erforderlichen Supabase-Migration im Zielprojekt sowie ein echtes
  Windows-In-App-Upgrade mit Nutzerdaten sind separat zu bestätigen.

# 5.5.1+201

- **Ergebnis-/Bestleistungsintegrität:** Administrative Ergebnisse erzeugen
  keine erfundenen Legs. Bestleistungen bleiben bei Ergebnis- und
  Phasen-Resets erhalten; simulierte 180er werden bei Übernahme nicht als
  tatsächliche Leistungen gespeichert.
- **Qualifikation:** Eine Weiterkommenszahl oberhalb des Teilnehmerfelds wird
  nicht mehr still gekürzt. Die laufende Turnieransicht zeigt die konkrete
  Feldgrenze direkt am Eingabefeld und blockiert die ungültige Übernahme.
- **Swiss und Ranglisten:** Neue Swiss-Turniere speichern einen eigenen Seed;
  Zufalls- und Elo-Erstrunden hängen nicht mehr von der Teilnehmerreihenfolge
  ab. Ranglisten-Zuweisungen zeigen nun durchgängig eine Einzelwahl an, auch
  beim Challonge-Import.
- **Updater:** Die Startbestätigung wird erst nach dem ersten erfolgreich
  gerenderten App-Frame gesendet; fehlgeschlagene Aktivierung schlägt den
  Erfolgsmarker des Helfers.
- **Abnahmehinweis:** Der vollständige Windows-Upgrade-Test mit Datenerhalt
  wurde nicht ausgeführt. Die Workspace-Sync-CAS-Migration wurde weder lokal
  gegen PostgreSQL getestet noch auf einem verknüpften Supabase-Projekt
  bestätigt. Release bleibt bis zu diesen Prüfungen gesperrt.

- **Windows-Updater:** Der Neustart beendet jetzt auch gleichnamige
  App-Prozesse aus weiteren Installationspfaden, die denselben Datenordner
  sperren. Die Aktivierung prüft weiterhin explizit den gemeinsamen
  Betriebssystem-Dateibereichs-Lock.
- **Simulation:** Eine einstellbare Wahrscheinlichkeit für unerwartete
  Ereignisse (Standard 1 %) simuliert Ergebniskorrekturen, Ergebnis-Reset,
  vorgezogene Partien und nachgetragene 180er reproduzierbar und undo-fähig.
- **Live-Heartbeat:** Die Zwei-Stunden-Gültigkeit hängt an der letzten
  erfolgreichen Aktualisierung statt an der letzten Ergebniseingabe.
- **Ergebnisregeln:** Gemeinsames Stechen ist als Matchkennzeichnung
  dokumentiert, getrennt vom Ergebnis. Elo bei Aufgabe setzt einen offiziellen
  Matchstart und einen gültigen Sieger voraus; Bestleistungen bleiben nur bei
  nachvollziehbarer Zuordnung erhalten.
- **Ressourcenschutz:** Challonge-Importe und Backup-Wiederherstellungen
  prüfen kontrollierte Match-/Teilnehmergrenzen; Kratzer-Partien werden auf
  maximal 500 Matches pro Phase begrenzt.

# 5.4.1+198

- **Updater:** Windows aktualisiert die Prozessinformationen unmittelbar vor
  der Prüfung verbliebener App-Instanzen. Dadurch werden bereits beendete,
  aber im Prozess-Snapshot veraltete Einträge nicht mehr als Neustartblocker
  behandelt.
- **Kratzer-Zweitmonitor:** Tabellen sortieren aktive Spieler nach Leben und
  blenden Ausgeschiedene aus. Die Leben-Übersicht zeigt Ausgeschiedene zuletzt
  und nutzt ein kompaktes Raster für bis zu 16 Teilnehmende.
- **Jahresstatistiken:** Spieler- und Vereinsstatistiken sind getrennt.
  Jahreswerte ohne Ranglistenfilter enthalten auch Freundschafts- und andere
  nicht zugewiesene Turniere; ein Ranglistenfilter beschränkt Turnierwerte auf
  zugewiesene Turniere. Monats-Performance und Spider-Charts bleiben
  ranglistenunabhängig; Errungenschaften erscheinen nur bei gewählter
  Rangliste.
- **Website-API:** Statistikressourcen liefern Jahreswerte je Spieler und je
  Vereins-/Ranglistenfilter. Die bisherigen Monats-Performance-Felder bleiben
  unverändert und unabhängig von der Ranglistenauswahl.
- **Cloud-Synchronisierung:** Ein serverseitiger, monotoner Revisionszeiger
  verknüpft unveränderliche Workspace-Manifeste per Compare-and-Swap. Bei
  parallelen Änderungen wird ein Konflikt gemeldet statt ein Stand still
  überschrieben. Vor dem ersten Abgleich muss die Migration
  `202611240001_workspace_sync_head_cas.sql` ausgeführt werden; vorab alle
  Geräte aktualisieren.
- **Architektur:** Gemeinsame KO-Modus-Hilfsfunktionen sind nun eine
  eigenständige Dart-Library. Weitere `part`-Dateien bleiben als laufender
  Refactor offen.

# 5.4.0+197

- **Gleichstandsauflösung:** Gleichstände lassen sich auch außerhalb der
  Qualifikationsgrenzen für Gruppenvergleiche, Setzung, Freilose, Platzierungen
  und Endränge manuell, reproduzierbar per Zufall oder per Entscheidungsspiel
  lösen. Mehrpersonengleichstände unterstützen Mini-Round-Robin oder – bei bis
  zu vier Spielern – ein gemeinsames Stechen. Entscheidungen werden mit
  Teilnehmer-IDs protokolliert und bei geänderten Eingaben invalidiert.
- **Laufende Turniere:** Weiterkommenszahlen und optionale Platzierungsspiele
  lassen sich zu den unterstützten Zeitpunkten anpassen. Neue Platzierungs-
  und Entscheidungs-Matches werden in die laufende Phase übernommen.
- **Zweitmonitor:** Phasenbezogene Standardlayouts zeigen für KO-Bäume eine
  fokussierte Bracket-Ansicht und für Kratzer eine passende Übersicht aus
  Boards, zuletzt beendeten Matches, Prognosen, Leben, Phasenfortschritt und
  Highlights. Vorschauen passen ihre Höhe an den Inhalt an.
- **Turnierereignisse:** Gruppenzuweisung, Turnierstart, Phasenabschluss,
  Turnierende und Bestleistungen erhalten eigene zeitweilige Hinweise und
  Animationen. Bestleistungsnamen werden ausgeschrieben.
- **Kratzer-Handicaps und Fortschritt:** Handicap-Steuerung und
  Bonusleben-Einstellungen bleiben im laufenden Turnier bedienbar.
  Fortschrittsanzeigen nennen bei variabler Matchzahl die Spanne und zeigen
  zusätzlich einen Prozentbereich.
- **Swiss und Kapazität:** Höhere Rundenzahlen bis zu allen möglichen Gegnern
  sind möglich; Wiederholungen werden nur verwendet, wenn eine vollständige
  Paarung ohne Wiederholung nachweislich nicht möglich ist. Höchstens 500
  vorab angelegte Match-Slots pro Phase werden vor dem Aufbau geprüft und
  konsistent in Creation sowie Zeitschätzung berücksichtigt.
- **Ergebnisse und Integrität:** Disqualifikation ist ein eigenständiges
  Match-Outcome. Boardplanung und Ergebnisregeln werden zentral validiert;
  Speicherrevisionen und Konflikterkennung machen parallele Änderungen
  sichtbar. Ein Live-Widerruf ohne Betreiber-Login wird nicht als erfolgreich
  ausgegeben.
- **Regressionstests:** Ergänzt wurden Szenarien für Gleichstandsauflösung,
  Entscheidungsspiele, laufende Platzierungsregeln, Swiss-Runden und
  Kapazitätsgrenzen, Teamüberschneidungen, KO-Finalregeln, Ergebnisarten sowie
  responsive Ansichten.

# 5.3.0+195

- **Kratzer-Boards:** Die Board-Belegung im Zweitmonitor zeigt bei Kratzer-
  Partien die Namen aller Teilnehmenden statt „Offen – Offen“.
- **Doppel-KO:** Folgerunden werden erst besetzt, wenn die Quellpartie
  feststeht. Ein teilweise besetztes Spiel wird nicht mehr als Freilos
  behandelt; der KO-Baum und die Zweitmonitor-Ansicht zeigen bis dahin die
  Quellen-Platzhalter. Dasselbe gilt für Triple-KO und Platzierungsspiele.
- **Hinweise:** „Wenigste Spiele“ und Prioritätshinweise nennen die
  Teilnehmernamen statt interner IDs, auch bei Kratzer-Partien.
- **Windows-Updater:** Prozessprüfung toleriert Instanzen, die während der
  Abfrage beendet wurden. Die Update-Aktivierung wird direkt nach der
  Datensperre bestätigt, damit langsame Startvorgänge nicht in die
  Aktivierungsfrist laufen. Meldet die neue App einen Startfehler, wartet der
  Helfer nicht mehr die volle Frist ab, sondern startet die ursprüngliche App
  sofort wieder.
- **Tests:** Neue Regressionstests für Kratzer-Boardbelegung, Doppel-KO-
  Fortschreibung, KO-Baum-Vorschau und Namensanzeige.

# 5.2.8+194

- **Windows-Updater:** verbleibende App-Instanzen werden einzeln beendet und
  das tatsächliche Prozessende wird abgewartet. Andere Instanzen werden vor
  dem Update-Auslöser beendet, damit der Helfer seinen Übergabevorgang
  abschließen kann. Fehlerdetails einschließlich HRESULT landen im Restart-Log.

# 5.2.7+193

- Der manuelle Cloud-Abgleich zeigt jetzt ausdrücklich, ob Standardwerte,
  Darstellung und Design samt Vereinslogo, Ranglisten-Sortierung,
  Prioritätshinweise und Zweitmonitor-Layouts fehlen, unverändert sind oder
  abweichen.
- Diese lokalen Einstellungen werden als eigener inkrementeller Cloud-Bestand
  synchronisiert. Geänderte Einstellungen werden vor einem Überschreiben
  geschützt; Änderungen während der Vorschau oder des Abgleichs brechen den
  Vorgang mit einem klaren Hinweis ab.
- Cloud-Einstellungsdaten erhalten einen stabilen Hash ohne Exportzeitstempel.

# 5.2.6+192

- Der Live-Viewer wird als statische HTML-Seite auf GitHub Pages gehostet und
  lädt die Turnierdaten direkt aus dem öffentlichen Supabase-Bucket. Die
  Supabase-Standarddomains schreiben HTML-Antworten zu `text/plain` um und
  verhindern damit die Ausführung der Viewer-Seite.
- Eine Anleitung zur einmaligen Aktivierung und Veröffentlichung über GitHub
  Pages sowie zur Einbettung in die Vereins-Homepage ist ergänzt.

# 5.2.5+191

- Spielstärke-Gruppierung ist nur mit verfügbaren Elo-Wertungen auswählbar;
  alphabetische Sortierung ist eine eigene Option. Nicht bewertete Teilnehmer
  werden bei teilweise vorhandenen Wertungen mit 1000 Elo berücksichtigt.
- Phasenaktionen verwenden jetzt die gemeinsame gefüllte Aktionsgestaltung.
- Der Windows-Updatehelfer beendet nur die alte App-PID. Er beendet nicht mehr
  den gesamten Prozessbaum, zu dem auch der Helfer selbst gehört.
- Der Live-Viewer-Upload wird als roher HTML-Body gespeichert. Der Versuch,
  HTML über Supabase Edge Functions bereitzustellen, wurde von Supabase auf
  `text/plain` umgeschrieben; v5.2.6 stellt deshalb auf GitHub Pages um.

# 5.2.4+190

- Swiss-Phasen mit mehreren Gruppen unterstützen Gruppenzuweisung und denselben
  Hinweis-/Zweitmonitor-Ablauf wie andere Gruppenphasen.
- Tie-Breaker lassen sich je Kriterium als standardmäßig aktiv festlegen.
- Kratzer-Handicaps können einzelnen Teilnehmenden neu zugelost werden.
- Teilnehmende lassen sich vor dem ersten Spiel entfernen und nach Spielstart
  mit Erhalt bereits erfasster Ergebnisse zurückziehen.
- Zeitplanung zeigt die Genauigkeit anhand tatsächlich gespielter Legs und
  misst Board-Intervalle nur diagnostisch; Empfehlungen betreffen die Leg-Dauer.
- Leitungskacheln, Vorschlagsliste, auswählbare Fehlermeldungen und datierte
  Fehlerprotokolle wurden verbessert.
- Nutzereinstellungen werden inkrementell als eigener Cloud-Backup-Bestand
  synchronisiert; Papierkorb und Fehlerlogs bleiben ausgeschlossen.

# 5.2.3+189

- **Windows-Updater**: Der Update-Helfer beendet verbliebene Prozesse des alten
  App-Bundles zusätzlich mit `taskkill /T /F`, prüft danach erneut und
  protokolliert PIDs sowie konkrete Fehler, statt den fehlgeschlagenen
  Prozess-Abbruch zu verschlucken.

# 5.2.2+188

- **Match-Grenze**: Der produktive Builder weist Gruppenphasen über 500 Matches
  vor der Match-Erzeugung ab; technische Referenz und Regressionstest sind
  angeglichen.
- **Kratzer-Handicaps**: Einzelne Teilnehmende können ihr Handicap gezielt neu
  auslosen, ohne die Zuordnungen anderer zu verändern.
- **Mehrphasen-Korrektur**: Persistierte Gruppen-, Stechen- und KO-Folgezustände
  werden nach einer Quellphasen-Korrektur zurückgesetzt.
- **Cloud-Backup**: Geänderte Objekte werden mit höchstens vier parallelen
  Uploads übertragen; das Manifest wird nach erfolgreichem Upload aktualisiert.
- **Laufzeit**: Die Matchliste eines Speichervorgangs wird bei der
  Zeitberechnung wiederverwendet. Profil-Builds erfassen zusätzliche
  Performance-Spans für Ergebnis-Checkpoints und Abschlussgrafiken.

# 5.2.1+187

- **Legacy-Teilnehmer**: Fehlende IDs werden je Turnier-Rostereintrag stabil
  vergeben; gleichnamige lokale Spieler bleiben bei Migration und Speicherung
  getrennt.
- **Ergebnisregeln**: Simulierte Ergebnisse durchlaufen dieselbe Match- und
  Siegerprüfung wie manuell eingegebene Resultate.
- **Swiss**: Unbekannte Erstrundenmodi werden mit einer klaren Diagnose
  abgewiesen. Die Rundengrenze ist als Produktgrenze dokumentiert.
- **Windows-Updater**: Vor dem Start der neuen Version wartet der Helfer auf
  das Ende aller alten App-Prozesse und die Freigabe des gemeinsamen
  Datenordner-Locks. Ein Fallback wird nur bei freiem Speicher gestartet.
- **Dokumentation**: Storage-Schema 60 und die getrennten Aussagen zu
  fachlicher Zulässigkeit, technischer Umsetzung und Integrationstests sind
  nachgeführt.

# 5.2.0+186

- **Ergebnisregeln**: KO- und Entscheidungsspiele verlangen einen Sieger;
  Ergebnisse werden vor dem Speichern zentral gegen das Spielformat geprüft.
- **Teilnehmeridentität**: Neue Turnierteilnehmer erhalten stabile IDs, sodass
  auch lokale Teilnehmer mit gleichem Namen unterscheidbar sind. Für
  Bestandsdaten werden fehlende IDs deterministisch ergänzt.
- **Turnierleitung**: Laufende Partien können Boards wechseln oder mit einer
  anderen laufenden Partie tauschen. Gruppenboards werden nur angeboten, wenn
  die aktive Phase mehrere Gruppen hat.
- **Tie-Breaker**: Die Erstellung wartet auf das Laden gespeicherter
  Einstellungen; Buchholz-Kriterien sind auch für normale Gruppen verfügbar.
- **Double-KO-Finale**: Neue Double-KO-Phasen verwenden standardmäßig das
  klassische Reset-Final, falls der Losers-Bracket-Sieger das erste Finale
  gewinnt. Fehlende Werte in alten JSON-Daten behalten aus Kompatibilitäts-
  gründen die bisherige Regel. Neue Phasen behalten im Erstellungsformular
  ihre explizite automatische Qualifikationsverteilung.
- **Swiss**: Die Erstrunde bietet Teilnehmerreihenfolge, Elo-Setzliste oder
  eine Zufallsreihenfolge mit gespeichertem Seed. Das Suchlimit wird getrennt
  von einer nachweislich unmöglichen Paarung gemeldet.
- **Phasenkapazität**: Round-Robin-Erzeugung und Gruppenphasen werden vor dem
  Erzeugen auf höchstens 500 Begegnungen begrenzt.
- **Qualifikationsentscheidungen**: Manuelle und zufällige Grenzentscheidungen
  bleiben nur erhalten, solange betroffene Teilnehmer, Plätze und Werte gleich
  bleiben. Ungültige Entscheidungen werden bei Korrektur oder Reset verworfen.
- **Stabilität**: Speicherfehler in der Live-Durchführung zeigen die konkrete
  Ursache an. Bei fehlgeschlagenem Boardwechsel werden Zuordnungen restauriert.
- **Kratzer-Handicaps**: Zuordnungen sind ausdrücklich reine Hinweise ohne
  Spieleffekt; neue Zufallszuordnungen starten nur auf Knopfdruck.
- **Ergebniszustände**: Reguläres Ergebnis, Remis, Walkover, Aufgabe, Abbruch
  und Annullierung sind getrennt. KO-Annullierungen bleiben offen, bis eine
  Wiederholung oder ein eindeutiger Sieger erfasst ist. Im Challonge-Import
  werden Walkover-Sieger übernommen; KO-Remis ohne Sieger werden abgewiesen.
- **Turnierspeicher**: Schema 59 ergänzt stabile Teilnehmer-IDs für Teilnehmer
  und Bestleistungen. Swiss-Erstrundenmethode, Seed und Algorithmusversion
  sowie Fingerprints für Qualifikationsentscheidungen werden ebenfalls
  gespeichert.
  Swiss-Erstrundenmethode, Seed und Algorithmusversion sowie Fingerprints für
  Qualifikationsentscheidungen. Ältere
  Turniere erhalten deterministische IDs beim Lesen und werden beim regulären
  Speichern versioniert angehoben.

# 5.1.8+185

- **Stechen an Qualifikationsgrenzen**: Entscheidungsspiele werden nur noch
  angesetzt, wenn ein Gleichstand darüber entscheidet, wer weiterkommt.
  Entscheidungsdialoge zeigen die betroffenen Spieler, Tabellenwerte und
  bisherigen Ergebnisse.
- **Simulationsvorschau**: Tabellen und Zwischenstände verwenden die
  simulierten Ergebnisse und werden bei Schritten, Zurücksetzen und Undo
  aktualisiert.
- **Seed-Varianten**: Jede Simulation startet mit einem neuen Seed. Nach einer
  durchgespielten Phase kann mit „Mit anderem Seed simulieren“ eine weitere
  Vorschau gestartet werden, ohne Ergebnisse zu übernehmen.

# 5.1.7+184

- **Windows-Updater**: Vor dem Start der aktualisierten App werden alle
  laufenden Instanzen der bisherigen Programmdatei beendet. So wird verhindert,
  dass eine zweite Instanz am App-Daten-Lock scheitert und das Update nicht
  aktiviert wird.

# 5.1.6+183

- **Gleichstandsentscheidungen**: Zufallsergebnisse werden vor dem Fortfahren
  bestätigt; die Turnierleitung kann betroffene Spieler manuell sortieren.
  Entscheidungen werden protokolliert und nach Reset oder Wiedereröffnung
  erneut abgefragt.
- **Turnierkonfiguration**: Vor dem ersten Ergebnis lassen sich Phasenregeln
  aktualisieren, ohne veraltete Swiss-Gruppen weiterzuverwenden. Nach einer
  Swiss-Phase ist KO als nächste Phase vorausgewählt.
- **Phasensimulation**: Eine gesamte Phase kann zusaetzlich zur schrittweisen
  Simulation durchgespielt und als ein Undo-Schritt zurueckgenommen werden.
- **Begegnungsplanung**: Round-Robin-Phasen mit mehr als 500 Begegnungen
  werden frühzeitig begrenzt; für sehr große Phasen wird keine aufwendige
  automatische Dauerschätzung gestartet.
- **Turnierleitung**: Tabellen und Zwischenstände sind nun auch direkt aus
  der Uebersicht und der Leitungsansicht erreichbar.
- **Windows-Updater**: Der Start des Neustart-Helfers wurde angepasst und
  durch gezielte Regressionstests abgesichert.

# 5.1.5+182

- **Tie-Breaker-Regeln**: Round-Robin-Gruppen aktivieren Buchholz nicht mehr
  standardmäßig; Elo steht in Gruppen und Swiss hinter den
  turnierleistungsbezogenen Kriterien.
- **Swiss-Stechen**: Unaufgelöste Gleichstände können mit Entscheidungsspielen
  gelöst werden. Diese zählen nicht zur Swiss-Wertung oder Paarungshistorie;
  bleibt der Gleichstand bestehen, kann die Turnierleitung Zufall wählen.
- **Entscheidungsprotokoll**: Qualifikationsentscheidungen speichern aktive
  Kriterienwerte, Teilnehmende, Aktion, Zufalls-Seed und später die Resultate
  und Reihenfolge der Stechen.
- **Regeländerungen im Turnier**: Haben Folgephasen bereits Ergebnisse, zeigt
  die App die betroffenen Phasen und neu geplanten Paarungen, legt vor dem
  bestätigten Zurücksetzen eine wiederherstellbare Sicherung an.
- **Playoff-Brackets**: Die Siegerzahl bleibt exakt; Freilose gehen an die
  bestgesetzten Verbliebenen. Erstpaarungen vermeiden nach Möglichkeit
  Wiederholungen aus Gruppenphasen, ohne Setzvorteile aufzugeben.
- **Windows-Updater**: Der Neustart-Helfer wird vom Windows-Explorer minimiert
  und verborgen gestartet, damit die Installation nach dem Schließen der App
  fortgesetzt wird.

# 5.1.2+179

- **Windows-Updater**: Der Neustart wird wieder über den Windows-Explorer und
  ein separates `restart.cmd` gestartet. Die Bestätigung wartet bis zu
  120 Sekunden; bei einem fehlenden Start enthält die Diagnose die verfügbaren
  Start- und Hilfsprogramm-Logs.
- **Tie-Breaker-Standardwerte**: Gruppen- und Swiss-Standardwerte enthalten
  jeweils alle verfügbaren Kriterien und legen nur deren Reihenfolge fest.
  Kriterien lassen sich weiterhin bei Turniererstellung und in laufenden
  Turnieren individuell hinzufügen oder entfernen.
- **Median-Buchholz** ist in der Swiss-Standardreihenfolge enthalten und wird
  standardmäßig nach den übrigen Kriterien angewendet. Gespeicherte ältere
  Standardreihenfolgen werden um noch fehlende Kriterien ergänzt.

# 5.0.6+174

- **Turnierform-Suche**: Eine finale Gruppenphase wird mit 0 Weiterkommenden
  vorgeschlagen. Folge-Gruppenphasen übernehmen nur die tatsächlichen
  Weiterkommenden, verwenden eine gemeinsame Gruppe und lassen keine erneute
  Gruppeneinteilung zu.
- **Gruppenzuweisung**: Solange eine manuelle Gruppenzuweisung offen ist,
  zeigt der Zweitmonitor an den Boards „Warte auf Gruppenzuweisung“ statt
  hypothetischer Begegnungen.
- **Leitungsmodus**: Sind im festen Spielplan alle drei Vorschläge wegen
  belegter Teilnehmer nicht startbar, ersetzt eine startbare Partie den
  dritten Vorschlag und wird als Abweichung von der Reihenfolge markiert.

# 5.0.5+173

- **Windows-Desktop-Update**: Der Updater wartet zuerst auf ein reguläres
  Beenden, fordert danach das Schließen an und beendet einen weiterhin
  laufenden Prozess nur nach Prüfung des ursprünglichen App-Pfads. Die
  Datensicherung wird vor dem Neustart erstellt.
- **Vorherige Änderungen enthalten**: Gruppenauslosungsrad, Team Game bei
  Freundschafts- und Ligaspielen, Entfernung des globalen Tools-Reiters sowie
  Swiss-Vorschläge mit genau einer Gruppe.

# 5.0.4+172

- **Windows-Desktop-Update**: Der Neustart wird über den Windows-Explorer
  gestartet, damit das Update-Hilfsprogramm nicht zusammen mit der alten App
  beendet wird. Der Ablauf protokolliert jetzt die einzelnen Aktivierungsschritte.

# 5.0.3+171

- **Gruppenauslosung**: Das Auslosungsrad ist jetzt nach der Turniererstellung
  in der Gruppenverwaltung bei zufälliger Verteilung verfügbar. Die Gruppenzahl
  und Teilnehmer stehen fest; Ziehungen können manuell oder zeitgesteuert
  erfolgen und werden live auf dem Zweitmonitor angezeigt.
- **Team Game**: Teamspiele lassen sich nun beim Erstellen eines Freundschafts-
  oder Ligaspiels über eine vereinfachte Teamaufstellung starten.
- **Einstellungen**: Der globale Tools-Reiter wurde entfernt.
- **Turnierform-Suche**: Schweizer-System-Vorschläge verwenden ausschließlich
  eine einzelne Gruppe; mehrgruppige Swiss-Phasen werden nicht mehr angeboten.

# 5.0.2+170

- **Suchvorgaben für passende Turnierformen**: Berücksichtigte Turnierformen,
  Mindest-, Höchst- und Wunschdauer, Gruppenphasenpflicht, maximale Phasenzahl
  und gewünschte letzte Phase sind unter Standardwerte konfigurierbar.
- **Voreinstellung der Finalphase**: „Egal – Alle Finalformen zulassen“ ist
  vorausgewählt. KO, Doppel-KO, Triple-KO und Gruppenphase bleiben filterbar;
  Kratzer ist keine mögliche finale Phase.
- **Datenübernahme**: Die Vorgaben werden im Einstellungs-Export gespeichert
  und beim Import wiederhergestellt. Ältere Einstellungsdateien bleiben lesbar.
- **Turniereinstellungen**: Der Bereich Weiterkommensregeln wird bei
  einphasigen Turnieren ohne passende Optionen ausgeblendet.

# 5.0.1+169

- **Zweitmonitor-Layouts**: Kleine Widgets fließen unabhängig neben langen
  Tabellen weiter und belegen den freien Platz direkt unterhalb ihrer Inhalte.
  Gelöschte Layouts verschwinden sofort aus der geöffneten Auswahlliste.
- **Doppel-KO-Bracket**: Winners- und Losers-Bracket teilen einen
  durchgängigen vertikalen Scrollbereich; horizontales Scrollen ist sichtbar
  und funktioniert auch bei breiten Teilnehmerfeldern.
- **Kratzer-Konfiguration**: Nach dem Bearbeiten wird die Kratzer-Phase mit
  der aktuellen Teilnehmerzahl und den aktualisierten Matchmaking-Paarungen
  neu aufgebaut.
- **Lebenstabelle**: Im minimalistischen Anzeige-Modus werden Leben und
  Kratzer nur einmal pro Teilnehmer angezeigt.

# 5.0.0+168

- **Kratzer-Gruppenmodus**: Wenn eine Gruppe einen Spieler verliert, werden
  deren verbleibende aktive Spieler direkt mit anderen freien Teilnehmenden
  neu gepaart. Gruppen, die noch nicht ausgeschieden sind, spielen am
  bisherigen Board weiter. Dadurch bleiben freie Boards nicht ungenutzt,
  solange eine weitere Begegnung möglich ist.

# 4.4.7+167

- **Kratzer-Standardwerte**: Spielplanmodus, Leben, Boardgröße, Lebensanzeige,
  Gleichstandsverhalten und vollständiges Spielformat sind konfigurierbar,
  werden beim Erstellen vorbelegt und im Einstellungs-Export mitgeführt.
- **Kratzer-Spielablauf**: Gruppen spielen nach jedem Leg direkt am selben Board
  weiter. Neue Paarungen entstehen erst, wenn alle aktuellen Gruppen einen
  Spieler verloren haben; ein Phasen-Reset entfernt auch Kratzer,
  Lebensänderungen und Bonusleben.
- **Teilnehmer und Anzeige**: Ausgeschiedene sind auch in der Teilnehmerliste
  markiert, die minimalistische Anzeige benennt den Status und Lebensänderungen
  sind an Start- und Maximalstand begrenzt.
- **Zweitmonitor-Layouts**: Gespeicherte Layouts samt Anordnung, Namen und
  Standardansicht je Phasenform werden mit den Einstellungen exportiert und
  nach dem Import in Turnieren angeboten.

# 4.4.6+166

- **Kratzer-Paarungen**: Der feste Spielplan und seine Bearbeitungsaktionen
  entfallen. In der Übersicht werden nur die Begegnungen der aktuellen Runde
  angezeigt; manuelles Erstellen und automatisches Neu-Paaren sind direkt
  erreichbar. Die Leitungsansicht blendet den separaten Spielplan aus.
- **Live-Ticker**: Kratzer-Neuigkeiten stehen gemeinsam mit den beendeten
  Matches in einem Ticker statt in einem zweiten, separaten Bereich.
- **Turnierliste**: Kratzer-Turniere sind als eigene Turnierart bezeichnet
  und filterbar. Sie zählen nicht zu Ranglisten oder Spielerstatistiken;
  die Veröffentlichung auf der Website bleibt möglich.

# 4.4.5+165

- **Kratzer-Live-Ticker**: Lebensänderungen werden mit „Kratzer“ ausgeschrieben.
- **Kratzer-Spielplan**: Automatische Neuberechnung erstellt dynamische
  Begegnungen; die Board-Bearbeitung öffnet die manuelle Begegnungsauswahl.
  Eine feste Reihenfolge wird beim Öffnen nicht mehr initialisiert.
- **Leitung**: Nicht relevante Spielplan-, Board-Zuweisungs-, Player-Insights-
  und Hinweiskonfigurationen sind im Kratzer-Modus ausgeblendet. Die
  Spielplanoptionen erklären jetzt, wann automatisch neue Begegnungen entstehen.
- **Zweitmonitor**: Neue Ausscheidungen lösen eine Animation passend zur
  Lebensanzeige aus: Game-over-Optik, Spiegelbruch mit Graustufen oder eine
  schlichte „Ausgeschieden“-Meldung.

# 4.4.4+164

- **Kratzer-Siegesübersicht**: Die Prognose heißt jetzt „Sieges-Übersicht“ und
  lässt ungeschlagene, nach exakter Niederlagenzahl gruppierte sowie
  ausgeschiedene Spieler einzeln anzeigen.
- **Kratzer-Verwaltung**: Die Beschriftung „Lebensanzeige“ steht lesbar über
  dem Auswahlfeld.
- **Teilnehmer**: Neue Spieler können auch nach bereits erfassten Kratzer-
  Ergebnissen über die Teilnehmerverwaltung hinzugefügt werden. Ihr
  Startlebensstand ist direkt beim Beitritt frei wählbar.

# 4.4.3+163

- **Kratzer-Verwaltung**: Lebensanzeigen sind besser lesbar; die Strichanzeige
  markiert verlorene Leben korrekt. Gleichstandsverhalten ist einstellbar und
  wird in Ergebniseingabe und Zweitmonitor erklärt.
- **Kratzer-Turniere**: Neue Teilnehmende können mit wählbarem Lebensstand
  während des Turniers einsteigen. Die Verwaltung zeigt den verfügbaren
  Lebenspool und den Durchschnitt pro Spieler.
- **Zweitmonitor**: Kratzer-Turniere zeigen eine Spielertabelle und die
  Ansichten „Ungeschlagen“ sowie „Niederlagen“ statt einer KO-Baumprognose.
- **Ergebnisse**: Die Kratzer-Ergebniseingabe ist breiter; Rückgängigmachen
  stellt den Turnierzustand auch bei fehlgeschlagenem Speichern wieder her.
- **Kalender**: Turniertermine öffnen das zugehörige Turnier. Datumswähler
  verwenden Deutsch und beginnen die Woche am Montag.

# 4.4.2+162

- **Kratzer-Modus**: Neue Begegnungen unterstützen 2–6 Teilnehmende pro Board,
  automatische gleichmäßige Verteilung und optional bevorzugte gleiche
  Lebensstände sowie das Vermeiden wiederholter Begegnungen.
- **Kratzer-Verwaltung**: Lebensstände lassen sich im laufenden Turnier ändern;
  ausgeschiedene Teilnehmende können nicht erneut zugewiesen werden. Handicaps
  können auf Knopfdruck zufällig neu verteilt werden.
- **Leben und Ergebnisse**: Anzeige wahlweise als Kratzer, Herzen oder
  minimalistisch; die Ergebniseingabe zeigt eine Vorschau, erlaubt mehrere
  Lebensänderungen und bestätigt das Zurückgeben von Leben.
- **Leitung und Zweitmonitor**: Lebensstand-Übersicht, erweiterter Live-Ticker
  und konsistente Aktivitätsmeldungen für Kratzer-Verwaltung und Begegnungen.

# 4.4.1+161

- **Kratzer**: Automatische Rundenplanung für 12–16 Teilnehmende,
  manuelle Begegnungen und Kratzerverwaltung sowie Mehrfach-Kratzer und
  Bonusleben bei der Ergebniseingabe.
- **Zweitmonitor**: Die Turnierstart-Meldung dauert länger und erscheint ohne
  Konfetti.
- **Kalender**: Termine starten am ausgewählten Tag; einzelne Wiederholungen
  lassen sich unabhängig von ihrer Terminreihe löschen. Turniere ersetzen am
  selben Tag den Trainingseintrag.
- **Standardwerte**: JSON-Export und -Import unter „Einstellungen → Daten“.
- **Abgeschlossene Turniere**: Zeitannahmen stehen jetzt direkt unter
  Gesamtdauer, Start- und Endzeit im Bereich „Uhr & Zeiteinstellungen“
  und sind unabhängig von der geladenen Phasenliste sichtbar.

# 4.4.0+160

- **Zeitannahmen**: Die gespeicherten Minuten pro Leg und der
  Board-Leerstand werden jetzt unmittelbar innerhalb von
  „Uhr & Zeiteinstellungen“ angezeigt.

# 4.3.6+159

- **Zeitannahmen**: Zeitparameter lassen sich mit einer Nachkommastelle
  einstellen. Dezimale Board-Leerstandszeiten werden sekundengenau berechnet.
- **Abgeschlossene Turniere**: Interne Zeitannahmen stehen nur noch im Bereich
  „Uhr & Zeiteinstellungen“, nicht in der Übersicht oder im Homepage-Datenmodell.

# 4.3.5+158

- **Turniererstellung**: Neu erstellte Turniere können direkt bearbeitet werden.
  Teilnehmer, Phasen und Laufzeitdaten werden beim Erzeugen als veränderliche
  Kopien übernommen; ein erneutes Öffnen ist nicht mehr als Workaround nötig.
- **Kratzer und Gruppeneinstellungen**: Sonderregeln, Tie-Breaker und weitere
  Phaseneinstellungen lassen sich unmittelbar nach der Erstellung speichern.
- **Stechen**: „Stechen erlauben“ erzeugt keine zusätzlichen Partien, solange
  an einer relevanten Qualifikationsgrenze kein tatsächlicher Gleichstand besteht.

# 4.3.3+156

- **Kalender und Startseite**: Kalenderereignisse werden beim Monatswechsel
  sofort aktualisiert, in kompakten Tageskacheln angezeigt und können direkt
  geöffnet werden. Geburtstage aus dem Spielerkatalog erlauben Notizen und
  Startseiten-Erinnerungen; Geburtstagsmeldungen decken 14 Tage davor und
  danach ab.
- **Weiterkommen und Gruppenzuweisung**: Für einzelne Gruppen wird
  „Automatisch“ als passende Weiterkommensregel verwendet. Bestätigte
  manuelle Gruppeneinteilungen schließen die Zuweisung zuverlässig ab.
- **Zweitmonitor und Stechen**: Phasenspezifische Standardlayouts wechseln
  automatisch mit der Phase. Lange Vorschauen bleiben scrollbar; offene
  Entscheidungsspiele werden in der Turnierleitung und auf dem Zweitmonitor
  deutlich hervorgehoben.
- **Kratzer**: Sonderregeln und Handicap-Änderungen werden gegen die aktuelle
  Phase gespeichert. Die Turnierübersicht zeigt gespeicherte Zeitparameter.
- **Cloud-Abgleich**: Vor dem Abgleich zeigt eine Inventarübersicht lokale und
  Cloud-Zahlen für Spieler, Performance-Datensätze, Ranglisten, Kalender und
  abgeschlossene Turniere sowie den jeweiligen Änderungszeitpunkt. Ranglisten
  zeigen zusätzlich ihre individuellen Änderungszeitpunkte; bei bestehenden
  Ranglisten wird die Änderungszeit erst ab der nächsten Änderung erfasst.

# 4.3.2+155

- **Kalender und Gruppenzuweisung**: Monatswechsel aktualisiert Termine und
  Markierungen direkt. Bestaetigte manuelle Gruppenzuweisungen gelten auch
  ohne Aenderungen als abgeschlossen.
- **Laufende Turniere**: Weiterkommensregeln sind in der letzten Phase nicht
  mehr verfuegbar. Stechpartien werden mit betroffenen Spielern und Format
  nachvollziehbar in Leitung und Zweitmonitor angezeigt.
- **Layouts und Spielervergleich**: Aktive Layouts koennen nicht geloescht
  werden; Standardlayouts bleiben geschuetzt. Vergleichsansichten sind
  einklappbar und Spielerwerte klar unterscheidbar.
- **Homepage-Read-Model**: Kalender-/Spielerinformationen sind im
  authentifizierten Read-Model-Vertrag beschrieben.

# 4.3.1+154

- **Weihnachts-Theme**: Dunkelgrüne Akzente mit geringem Kontrast wurden
  angepasst. Das betrifft Weiterkommensanzeigen, Navigations- und Phasenicons,
  aktive Ergebnisfelder, Siegerhinweise, Eingabefokus und weitere
  Turnieranzeigen.
- **Zweitmonitor und Layouts**: Lange KO-Vorschauen bleiben einschließlich
  optionaler Platzierungsspiele scrollbar. Änderungen am Standardlayout
  bleiben im Bearbeitungsmodus und werden als eigenes Layout gespeichert.
- **Turniererstellung**: Spieler lassen sich komma- oder semikolongetrennt aus
  der Zwischenablage als lokale Teilnehmer hinzufügen. Gruppenphasen,
  Weiterkommensregeln und Handicap-Einstellungen wurden weiter stabilisiert.
- **Kalender**: Der Kalender ist ein eigener Navigationspunkt. Wiederkehrende
  Geburtstage und Veranstaltungen sowie Startseiten-Erinnerungen werden
  unterstützt; Geburtstage aus dem Spielerkatalog erscheinen automatisch.
- **Leistungsprofil**: Bestleistungen werden relativ zu Teilnahmen und zum
  Durchschnitt der ausgewählten Rangliste dargestellt. Spieler können direkt
  miteinander verglichen werden.
- **Homepage-Read-Model**: Kalenderdaten und zusätzliche Spielerkennungen sind
  im authentifizierten API-Vertrag dokumentiert.

# 4.2.2+152

- Spielerprofil/Performance Statistiken im Detail: Reihenfolge im aufgeklappten Bereich ist jetzt Jahr-Auswahl, Leistungsprofil, dann Performance-Entwicklung/Graphen.
- Leistungsprofil Bestleistungen: Vereinsmaximum zeigt weiterhin das echte beobachtete Vereinsmaximum (z. B. 56), während die Skalierung für den vollen Ausschlag separat `ceil(Vereinsdurchschnitt Bestleistungen) * 2` (mindestens 1) nutzt; Werte darüber bleiben am vollen Ausschlag.
- Leistungsprofil Siegesrate: 50% liegt auf der zweiten Wabe/Mitte, 100% am vollen Ausschlag, 0% in der Mitte. Werte unter 50% haben jetzt einen proportionalen Ausschlag statt am Zentrum zu stagnieren.
- Leistungsprofil Interaktion: Vereinsdurchschnitt hat eigene Datenpunkte; Hover/Touch auf Achsen, Punkte oder Labels zeigt konkrete Werte für Spieler, Vereinsdurchschnitt und Vereinsmaximum.
- Teilnehmervergleich/Homepage-API: Dieselbe Spider-Skalierung/Tooltip-Logik; Homepage-Render nutzt `clubMax`/`rankingMax`-kompatibel und zeigt Vereinsmaximum.

# 4.2.1+151

- Netzdiagramm/Leistungsprofil: „Ranglisten-Maximum“ in „Vereinsmaximum“ umbenannt. Hover/Touch auf Datenpunkte zeigt konkrete Spieler-, Vereinsdurchschnitt- und Vereinsmaximum-Werte.
- Netzdiagramm-Skalierung: Siegesrate skaliert jetzt von 50% (Mitte) bis 100% (voller Ausschlag). Bestleistungen nutzen als Vereinsmaximum den aufgerundeten Vereinsdurchschnitt × 2 (mindestens 1); Werte darüber bleiben am vollen Ausschlag.
- Spielerprofil: Performance (gesamt) zeigt keine Siegesrate mehr (steht bereits bei Turniere & Begegnungen). Reihenfolge jetzt Performance (gesamt), Aktuelle Form, Bestleistungen, Errungenschaften, Performance Statistiken im Detail. Das Netzdiagramm liegt in „Performance Statistiken im Detail“ unter „Performance-Entwicklung“ und über dem Scoring-Graph und reagiert auf die Jahresauswahl; ohne Daten im Zeitraum wird nur der Vereinsdurchschnitt angezeigt.
- Teilnehmervergleich: Spiderdiagramme nutzen dieselbe Skalierung/Tooltips/Vereinsmaximum-Logik.
- Website-Read-Model/API: `playerSpider` liefert zusätzlich `clubMax` (abwärtskompatibel weiterhin `rankingMax`) für die Homepage-Darstellung.

# 4.2.0+150

- Spielerprofil/Statistiken: Neues 5-Kategorien-Spiderdiagramm (Scoring, Average, Checkout%, Bestleistungen, Siegesrate). Außenkante = stärkster Wert im Ranking, Mitte = Vereinsdurchschnitt, farbig = Spieler. Im Spielerprofil oberhalb der Performance-Statistiken im Detail und im Teilnehmervergleich links/rechts unter den direkten Begegnungen.
- Website-Read-Model/API: Spieler-Spiderwerte (`playerSpider`) werden im Read Model sowie in den v2-Ressourcen `statistics` und `performance` ausgeliefert, damit die Homepage aktuelle Vergleichsdiagramme anzeigen kann.
- Homepage Intern: Spielerprofil und Vergleich zeigen das Spiderdiagramm mit aktuellen Daten; Resource-Fallbacks/Validierung kennen `playerSpider`.

# 4.1.9+149

- Qualifikation (Erstellung & laufend): Feld "Beste-N Weiter" entfernt. Vergleichs-/Fixplaetze werden ueber Platzstatus/Vergleichsauswahl gesteuert; Automatik/Manuell-Logik bleibt erhalten.
- Laufende Regeln: Bei Turnieren mit 3 oder mehr Phasen werden Qualifikations-/Regelaenderungen ausgeblendet (live zu komplex). Folge-KO blendet "Turnierform vollstaendig ausspielen" und "Weiterkommende" aus; Auslosungsmethode und optionale Platzierungsspiele bleiben editierbar.
- Vorschau naechste Phase: Inhalt ist scrollbar, damit optionale Platzierungsspiele bei kleiner Hoehe erreichbar bleiben.
- Validierung: Qualifikations-Fehlermeldungen nennen feste/Vergleichs-Plaetze statt "Beste-N Weiter".

# 4.1.8+148

- CI-Hotfix: Erfolgszustand beim ?bernehmen von Gruppen-Tie-Breakern korrigiert (richtiger Save-Status/Snackbar, Encoding-Fix), damit Analyze-and-Test wieder gr?n l?uft.

# 4.1.7+147

- CI-Hotfix: Dart-Format f?r laufende Regel?nderungen korrigiert, damit Analyze-and-Test wieder gr?n l?uft.

# 4.1.6+146

- Laufende Regeln: Automatische Freilos-/Bye-Matches sperren die Phasenregeln nicht mehr f?lschlich. Dadurch bleiben Qualifikations- und Regel?nderungen m?glich, solange keine echte Folgephase begonnen hat.
- Laufende Regeln: ?bernehmen meldet Sperrgr?nde direkt, setzt den Draft nach erfolgreichem Speichern sauber neu auf und hat weiterhin Timeout-/Fehlerabsicherung gegen endloses Puffern.

# 4.1.5+145

- Laufende Regeln: Deaktivierte Regelpanels zeigen jetzt den konkreten Grund an (z. B. gestartete Folgephase) statt nur „nicht mehr geändert werden“. Der „Folgephase: … Turnierform vollständig ausspielen“-Schalter wird im laufenden Turnier nicht mehr angezeigt.
- Laufende Regeln: Übernehmen hat jetzt ein 15s-Speicher-Timeout und meldet Fehler per SnackBar, damit der Button nicht endlos puffert.

# 4.1.4+144

- Live-Turnier: Zweiter Hotfix für den Viewer-Upload. Der Viewer wird jetzt per raw `POST` mit `Content-Type: text/html; charset=utf-8` hochgeladen (statt Multipart), damit Supabase-Objektmetadaten nicht wieder als `text/plain` ausgeliefert werden. Nach Installation einmal Live neu veröffentlichen.

# 4.1.3+143

- Live-Turnier: Hotfix für 4.1.2+142 – der neue Multipart-Viewer-Upload ergänzt jetzt fehlende `Authorization`/`apikey`-Header aus der Supabase-Session/Config. Behebt „Live-Veröffentlichung fehlgeschlagen (400): headers must have required property authorization“.

# 4.1.2+142

- Qualifikation: Automatik verteilt klare Fälle korrekt. Bei 2 Gruppen à 8 und 6 Weiterkommenden gibt es 3/3 fest und keinen Vergleich; bei 8 Weiterkommenden 4/4 fest. Nur wenn die Weiterkommenszahl nicht sauber durch die Gruppenzahl teilbar ist (z. B. 7 in 2 Gruppen, 8 in 3 Gruppen), wird gruppenübergreifend verglichen. Die Option „Beste X Plätze gruppenübergreifend vergleichen“ ist bei klar teilbarer Verteilung deaktiviert.
- Laufende Regeln: Der Übernehmen-Button kann nach Fehlern nicht mehr im Endlos-Puffer hängen bleiben; Saving-State wird sicher zurückgesetzt. Qualifikations-, Auslosungs- und Platzierungsspiel-Änderungen sind damit im laufenden Turnier wieder zuverlässig speicherbar.
- Live-Turnier: Der Viewer wird per direktem Multipart-Upload mit `Content-Type: text/html; charset=utf-8` veröffentlicht (inkl. Best-Effort-Remove, `x-upsert`, Cache-Control), um hängende `text/plain`-Metadaten in Supabase Storage zu vermeiden. Nach Installation dieser Version muss Live einmal neu veröffentlicht werden.

# 4.1.1+141

- Qualifikation & laufende Regeln: Nachzug des 4.1.0+140-Redesigns mit gr�nem CI-Testfix (Widget-Test an neue Qualifikationsanzeige angepasst), damit Release-Artefakte gebaut und ver�ffentlicht werden k�nnen.
- Live-Turnier: Viewer wird vor Upload entfernt und mit `Content-Type: text/html` neu hochgeladen. F�r bereits falsch ausgelieferte Viewer muss einmal die Objekt-Metadaten im Bucket korrigiert oder mit dem neuen Build neu ver�ffentlicht werden.

# 4.1.0+140

- Qualifikation: Neue 3-Optionen-Logik in Erstellung und laufenden Regeln. Automatik ist immer auswählbar und setzt die empfohlene Regel: bei gleich großen Gruppen keine größere-Gruppe-Bevorzugung, bei nicht durch Gruppenzahl teilbarer Qualifikantenzahl „Beste X Plätze gruppenübergreifend vergleichen“, bei ungleichen Gruppen „Größere Gruppe hat Vorrang“, bei klar teilbarer Verteilung Automatik. Manuelle Platzänderungen wechseln in den manuellen Modus mit eigenem, nicht änderbarem Dropdown „Manuelle weiterkommensregelung“; zurück zu Automatik ist jederzeit möglich.
- Laufende Turnierregeln: Gruppenphasen-Regeln bleiben auch nach eingetragenen Ergebnissen editierbar, solange die nächste KO/Folgephase noch nicht begonnen hat. Nach Beginn/Abschluss der Folgephase gesperrt; beim Wiederöffnen der vorherigen Phase wieder editierbar, sofern keine Folgephase Fortschritt hat. In laufenden Einstellungen wird „Turnierform vollständig ausspielen“ für Folge-KO ausgeblendet; Auslosungsmethode und optionale Platzierungsspiele bleiben bis KO-Start editierbar.
- Live-Turnier: Viewer wird vor Upload entfernt und mit `Content-Type: text/html` neu hochgeladen, damit Supabase-Metadaten nicht als `text/plain` hängen bleiben. Bestehende falsch ausgelieferte Viewer müssen nach Update einmal neu veröffentlicht werden (oder Metadaten per SQL korrigiert werden).

# 4.0.9+139

- Qualifikation: In Turniererstellung und laufenden Turniereinstellungen passt sich die Weiterkommensverteilung beim Ändern der Weiterkommenszahl automatisch an (z. B. 2×8, 8→6 = 3/3). Bei gleich großen Gruppen wird „größere Gruppe hat Vorrang“ ausgeblendet/deaktiviert; bei vollständig geklärter Verteilung wird kein unnötiger gruppenübergreifender Vergleich angezeigt. Nicht benötigte Optionen werden deaktiviert, „Automatisch“ ist auswählbar, und bei geklärter Verteilung springt die Auswahl sauber auf Automatik zurück. Nach manuellem Eingriff bleiben manuelle Voreinstellungen gesperrt, bis wieder Automatik gewählt wird.
- KO-Vorschau: „Vorschau nächste Phase“ (Zweitmonitor/Leitung) nutzt die KO-Baum-Darstellung mit strikt getrennten Runden (Viertelfinale/Halbfinale/Finale). Optionale Platzierungsspiele werden separat unterhalb des Baums als „Platzierungsspiele“ angezeigt, nicht auf derselben Ebene wie das Finale.
- Aktuelle Form: Bei weniger als 100 gewerteten Legs zeigt der Spielerkatalog die tatsächliche Leg-Anzahl statt fest „100 Legs“ und kennzeichnet den kleineren Zeitraum. Die Berechnung proratiert/ rundet konsistent, damit Siege/Niederlagen und Siegesrate zum angezeigten Zeitraum passen.
- Live-Turnier: Der öffentliche Viewer wird beim Publish immer mit Content-Type `text/html` und kurzem Cache neu hochgeladen, damit QR-Code/URL wieder als HTML gerendert werden (bestehende falsch als `text/plain` abgelegte Viewer müssen einmal neu veröffentlicht oder im Bucket ersetzt werden).
- Website-Read-Model: Abgeschlossene Turniere liefern ein `leagueMatchResult` (Mannschaften, Matchpunkte, Legs, Sieger) für die Homepage; der Turnierindex enthält dieses Feld für die Turnierliste.

# 4.0.8+138

- Scolia: Ein vorhandener Messpunkt zwingt die Eingabemaske nicht mehr in den Scolia-Reiter; der Wechsel zurück zu „Monatswerte“ bleibt möglich. Dort wird manuelle Speicherung so lange gesperrt und erklärt, bis der zugehörige Messpunkt zurückgesetzt wurde. Früher leere Monatsdatensätze mit 0 Legs werden aus den bewerteten Turnierlegs des Monats vorgeschlagen und beim Speichern korrigiert. Pro Monat gibt es außerdem einen zurücksetzen-Button, der den Scolia-Messpunkt löscht und die abhängigen Monatswerte neu berechnet; manuell erfasste Monate bleiben unberührt.
- Laufendes Turnier: Die Einstellungen zeigen Weiterkommensregeln, Auslosungsmethode und optionale Platzierungsspiele der automatisch erkannten Folge-KO-Phase direkt mit an; der Phasen-Umschalter ist in den Einstellungen ausgeblendet. Änderungen an der Weiterkommenszahl ziehen die Verteilung im Detail sowie die Planung der Folgephasen nach, ohne laufende Phase oder bereits erfasste Ergebnisse zurückzusetzen. KO-Baum-/Zweitmonitor-Vorschau und Folgephasen übernehmen die neue Teilnehmerzahl.

# 4.0.7+137

- Website: „Erweiterte Gegnerbilanzen“ steht unter „Achievement-Fortschritt“; der Zusatz „Weitere Gegnerbilanz“ hinter Spielernamen entfällt. „+5“ ergänzt jeweils fünf weitere Zeilen direkt in der bestehenden Gegnerbilanz-Tabelle, auch mehrfach.
- Website: Authentifizierte Storage-Read-Modelle werden vor dem Edge Function-Fallback gelesen.
- Scolia: Nur kumulierte Partien werden manuell erfasst. Legs werden aus bewerteten Turnieren geschätzt, sind im Scolia-Modus schreibgeschützt und bleiben als Override für das gesamte Zeitfenster überschreibbar.
- Turnierfinder: Bei ausreichend Teilnehmern werden genau `Boards × 2` Weiterkommende vorgeschlagen (14 Spieler/4 Boards → Top 8); bei 8 Spielern/4 Boards wird niemals das gesamte Feld weitergeleitet.
- Laufendes Turnier: „Weiterkommensregeln, Auslosungsmethode & Optionale Platzierungsspiele“ ist in den Turniereinstellungen über den Tie-Breaker-Einstellungen editierbar, solange die Ausgangsphase bzw. KO-Phase noch keine Ergebnisse hat. Änderungen aktualisieren Planungs- und Laufphase und werden gespeichert.
- Boardzuweisung: „Fester Spielplan – gruppenbasierte Boardzuweisung“ wechselt beim Einstieg in eine KO-Phase automatisch auf „Turnierweit optimiert“; die gruppenbasierte Option ist in KO-Phasen deaktiviert.
- Zweitmonitor: Nachträgliche Konfigurationsänderungen markieren eine noch ausstehende manuelle Gruppenzuordnung nicht mehr als erledigt. Der Hinweis bleibt bestehen, bis die Zuweisungsmethode geändert oder die Gruppen tatsächlich manuell zugewiesen werden.
- Turnier-JSON-Schema 50 und SQLite-Schema 18 bleiben unverändert.

# 4.0.6+136

- Dynamische Boards zeigen wieder kollisionsfreie Vorschläge und erlauben die manuelle Auswahl offener, spielbarer Begegnungen.
- Rückstandshinweise lassen sich für alle Turnierformen aktivieren oder deaktivieren. Bei deaktivierten Hinweisen wird das Zweitmonitor-Widget entfernt; bei aktivierten Hinweisen erscheinen sie oben in Leitung und Zweitmonitor.
- Freundschafts- und Ligaspiele starten standardmäßig mit deaktivierten Hinweisen. Sind sie aktiviert, zählen alle Kaderpartien als Vergleichswert, auch die von bereits ausgewechselten Stammspielern; Gruppenfortschritt wird nicht verglichen. Genannt werden nur aktuell eingewechselte Spieler mit Rückstand. Bei deaktivierten Hinweisen verschwinden auch die Rückstandstexte in Leitungs- und Zweitmonitor-Kacheln.
- Turnier-JSON-Schema 50 und SQLite-Schema 18 bleiben unverändert; die Version der Turniereinstellungen steigt auf 2.

# 4.0.5+135

- Angepasste Freundschafts- und Ligaspiele berücksichtigen bei Rückstandshinweisen nur Spieler, die tatsächlich im Spielplan vorkommen. Die Hinweise lassen sich in den Turniereinstellungen aktivieren und sind für angepasste Spiele standardmäßig ausgeschaltet.
- Die dynamische gemeinsame Warteliste zeigt genau die eingestellte Anzahl fixierter Begegnungen. Die Fixierungskennzeichnung ist im Zweitmonitor dieselbe wie in der Turnierleitung.
- Regressionserwartungen für die exakte Länge der Warteliste aktualisiert. Turnier-JSON-Schema 50 und SQLite-Schema 18 bleiben unverändert.

# 4.0.4+134

- Dynamische gemeinsame Wartelisten werden auch bei vollständig belegten Teilnehmern aufgefüllt. Vorschläge für laufend gebundene Spieler bleiben sichtbar und als vorläufig übersprungen markiert.
- Erhöhen der Fixvorschau füllt die gewünschte Anzahl sequentieller Begegnungen auch dann, wenn nicht alle Spieler gleichzeitig frei sind. Beim Reduzieren werden überzählige Fixierungen aus dem gespeicherten festen Teil gelöst und neu berechnet.
- Im dynamischen Modus zeigen Leiter- und Zweitmonitor-Boardkacheln keine redundante nächste Begegnung mehr; dafür bleibt die gemeinsame Warteliste die zentrale Vorschau. Hinweise auf die wenigsten Spiele erscheinen nur ab der konfigurierten Rückstandsschwelle.
- Teilnehmer-Performance im Jahresrückblick bezieht Turnierergebnisse wie der Spielerkatalog ein; Siege, Niederlagen und Siegesrate werden in der Performance-Entwicklung aus den tatsächlichen Ergebnissen berechnet.
- Regressionstest für 8 gleichzeitig spielende Teilnehmer auf 4 Boards, Fixvorschau von 8, Freigabe überzähliger Fixierungen sowie passende Chartwerte. Keine Synchronisation und keine Live-Sichtbarkeitsfunktion ausgeführt.

# 4.0.3+133

- Entfernt die Siegesraten-Kachel und deren Statistikabfrage von der Startseite.
- Entfernt Sieg-/Niederlagenwerte und Siegesraten aus der monatlichen Vereins-Performance im Jahresrückblick nach Rangliste.
- Der Jahresrückblick nach Teilnehmer startet im Gesamtzeitraum wie der Spielerkatalog; Jahresfilter bleiben verfügbar. Jahreswechsel laden Ranglistenwerte weiter aus der aktiven Datenquelle.
- Die dynamische gemeinsame Warteliste lässt nun alle Fixvorschauwerte von 1 bis 12 zu. Erhöhte Werte füllen die feste Vorschau und erweitern die angezeigten, kollisionsfreien Begegnungen.
- Ergänzt Funktionstests für 18 Teilnehmer, 45 offene Partien, drei Boards und ungerade Fixzahlen. Es wurden keine Datenbank-Synchronisationen oder Live-Sichtbarkeitsfunktionen ausgeführt.

# 4.0.2+132

- Feste turnierweite Spielpläne behalten ihre Vorschläge in Leitung und Zweitmonitor auch bei belegten Boards sichtbar.
- Im dynamischen Modus stehen die Boards über der gemeinsamen Warteliste. Der Spielplan ist einklappbar, startet geschlossen und zeigt nur die Begegnungen der Warteliste; doppelte Live-Board-Kacheln auf dem Zweitmonitor entfallen.
- Die Gruppenzuweisungswarnung verschwindet nach dem ersten Start oder Ergebnis. Vor der ersten Aktion wird die noch offene manuelle Zuweisung bestätigt; bei Ablehnung wird die Aktion abgebrochen.
- Änderungen der Anzahl fixierter Vorschauen berechnen und speichern die Warteliste erneut.
- Version 4.0.2+132; Turnier-JSON-Schema 50 und SQLite-Schema 18 bleiben unverändert. `dart analyze` ist ohne Befunde.

# 4.0.1+131

- Zweitmonitor und Turnierleitung zeigen in der gemeinsamen Warteliste nur noch die nächsten Begegnungen in einer durchgehenden Liste; „Nächstes freies Board“, boardbezogene Sondermarkierungen, Fortschrittsbalken, „Aufholbedarf“, „Spieler“ und die technischen Kategorien „Fest eingeplant“ / „Dynamisch optimiert“ sind entfernt. Der echte Rückstand erscheint weiterhin im Hinweis-Widget.
- `Fest – Turnierweit` behält Empfehlungen, Start-Buttons und manuelle Partieauswahl auch während laufender Partien: eine gemeinsame Helper-Library liefert Anzeige, Quick-Start und Auswahl aus derselben kollisionsfreien Flatten-Liste.
- `expand` bei `Fest – Gruppenbasiert` nummeriert Vorschläge über die Boards einer Gruppe fortlaufend (`1.–3.`, `4.–6.`) wie `merge`.
- Version 4.0.1+131; Turnier-JSON Schema 50 und SQLite-Schema 18 bleiben unverändert. `flutter analyze`, Simulationsmatrix, adaptive/responsive Tests und vollständige Testsuite sind grün.

# 4.0.0+130

- Turnierleitung auf genau drei Modi umgestellt: `Dynamisch` (turnierweit, ohne Board-Zuweisung), `Fest – Gruppenbasiert` (verbindliche Gruppen-Boards, kein Cross-Group-Fallback) und `Fest – Turnierweit` (Reihenfolge als Empfehlung, freie Boards). Legacy `dynamic + group` und `fixed_order` werden kompatibel normalisiert; Liga/Freundschaft bleibt unverändert.
- Gemeinsame Prioritäts-Engine für feste und dynamische Pläne: Spielerkollisionen hart, danach echte Wartezeit seit dem letzten Spielende, Gruppenfortschritt inklusive laufend/prognostiziert, Restarbeit, Spielbelastung, verbleibende Partien und Ursprungsreihenfolge. Laufende Partien blockieren Spieler und Boards auch über Phasengrenzen hinweg.
- Feste Reihenfolgen sind manuell markierbar und werden vor vollständigem Neuaufbau bestätigt; `fixedScheduleOrder` deckt Swiss, Kratzer und KO-Slots inklusive künftiger Baumpaare ab. Dynamische Warteliste bleibt beim Anzeigen read-only, zeigt vorläufig übersprungene Partien und füllt Lücken aus dem dynamischen Bereich.
- Snapshot, Dashboard, Zweitmonitor, Ergebnis- und Einstellungsansichten nutzen dieselben Vorschläge; gesperrte Boards erhalten keine Empfehlungen. Die Live-Sichtbarkeit wanderte als eigenes Card in die Lauf-Einstellungen.
- Startseite zeigt den Sieger des jüngsten Turniers und eine monatliche Siegesrate; neue Phasenansicht zeigt Tabellen, Begegnungen, KO-Bäume und Kratzer-Leben schreibgeschützt und responsiv. Der Zweitmonitor zeigt nach Abschluss dauerhaft Platzierungen, Ranglistenänderungen und Bestleistungen.
- Kumulierte Scolia-Messpunkte ab Oktober 2026 mit Ableitung aus den Gesamtsummen im 100-Leg-Fenster, Schätzungsmarkierung und explizit bestätigbaren neuen Legs; SQLite-Schema 17 → 18 mit Quellspalte und Snapshot-Tabelle ohne Verlust bestehender Monatswerte.
- Liga-Auswechslungskontingente respektieren ein Maximum von 10, zeigen das echte Restbudget und deaktivieren den Button bei Erreichen der Grenze; Aktivitätslog und Bestätigungsdialog bleiben konsistent.
- Website-API liefert additiv Sieger, `phaseKinds`, `phaseViews`, Siege/Niederlagen, `winRate` sowie `winRateSeries`/`clubWinRateSeries`; Supabase-Validierung und Dokumentation sind angepasst, Schema-Versionen bleiben kompatibel.
- Version 4.0.0+130; Turnier-JSON bleibt bei Schema 50. `flutter analyze`, Simulationsmatrix, adaptive/responsive Tests und die vollständige Testsuite sind grün (360 × 800, 800 × 600, 1440 × 900, 200 % Schrift).

# 3.1.3+105

- Ordnet vier Boards im Zweitmonitor in zwei Reihen an. Zusammengeführte
  Boards 1 und 2 nutzen die volle Breite der ersten Reihe; Boards 3 und 4
  stehen darunter nebeneinander.
- Entfernt den redundanten Besetzt-Text aus aktiven Board-Kacheln und kürzt
  die Laufzeitmeldung. Lange Spielernamen werden bei Bedarf zweizeilig
  dargestellt, ohne die Kachelhöhe zu verändern.
- Zeigt nach Turnierabschluss alle Platzierungen und alle Ranglistenänderungen
  samt Positionswechseln; lange Listen bleiben scrollbar. Der Zweitmonitor
  schließt sich nach Abschluss nicht mehr automatisch.

# 3.1.2+104

- Komprimiert Board-Belegung und aktive Partien auf dem Zweitmonitor; lange
  Spielernamen bleiben einzeilig, und belegte Boards werden einheitlich markiert.
- Zeigt zusammengeführte Boards mit getrennten Statusanzeigen und zwei
  Empfehlungsspalten. Nicht mehr benötigte Boards werden für andere Gruppen
  freigegeben.
- Verlegt Aktionen für feste Spielpläne in das Rechtsklick-Menü am Ziehgriff
  und entfernt die doppelte Aufklapp-Ebene der Uhr-Einstellungen.
- Ergänzt die Turnierabschluss-Übersicht auf dem Zweitmonitor um Dauer,
  Podium, Ranglisten-Änderungen und Bestleistungen.

# 3.1.1+103

- Ergänzt „Zusammenführen“ als Mehrfach-Boardverhalten. Zugewiesene Boards
  erscheinen im Zweitmonitor als gemeinsame Kachel mit bis zu sechs
  gruppenspezifischen Empfehlungen; Statusmeldungen freier Boards bleiben auf
  die Boardbelegung beschränkt.
- Pinnt aktive Partien im festen Spielplan an den Anfang, markiert sie grün und
  verhindert ihr Verschieben.
- Ergänzt auf- und absteigende Sortierung für Teilnehmer, Spiele, Siege und
  Unentschieden mit Rückkehr zur Standardreihenfolge.
- Zeigt nach Turnierabschluss 60 Sekunden lang eine Übersicht auf dem
  Zweitmonitor und schließt ihn danach automatisch.
- Begrenzt die Höhe des Simulations-Logs auf die Steuerungskachel und hält
  eingeklappte Uhr- und Zeiteinstellungen aus dem Weg.

# 3.1.0+102

- Ergänzt dynamische und feste Spielpläne für Liga- und Freundschaftsspiele.
  Feste Pläne bleiben kompakt als sortierbare Kacheln dargestellt.
- Berechnet feste Pläne bei Änderungen von Board-Zuweisungen automatisch neu;
  mehrfach zugewiesene Gruppen-Boards können Begegnungen spiegeln oder erweitern.
- Ergänzt filterbare Gruppentabellen und eine dreispaltige Darstellung für drei,
  sechs, neun oder zwölf Gruppen.
- Verbessert die Leitung und den Zweitmonitor mit Statusanzeigen für belegte,
  freie und gesperrte Boards; Phasen-Resets entfernen auch aktive Matchdaten.
- Klappt Zeiteinstellungen ein, blendet Simulationen nach echten Ergebnissen aus
  und vereinfacht den Exportdialog. Abgeschlossene Ranglisten sind nicht mehr
  auswählbar; pro Turnier bleibt höchstens eine aktive Rangliste zugewiesen.
- Stabilisiert die Simulation: Hinweise bleiben neben den Steuerelementen,
  während das Ereignislog die verfügbare Kachelhöhe nutzt.

# 3.0.1+101

- Vereinheitlicht die Matchreihenfolge nach dem gewählten Spielplan: Dynamische
  Empfehlungen und feste Reihenfolgen werden in Übersicht, Ergebnissen,
  Spielleiteransicht, Zweitmonitor, Sprachausgabe und Spielplanexport konsistent
  dargestellt.
- Berücksichtigt Board-Zuweisung und Prioritätshinweise in derselben stabilen
  Reihenfolge; ein fester Spielplan behält seine gespeicherte Reihenfolge.
- Ermöglicht manuelle Simulationsstarts auf freien Boards auch während der
  simulierten Board-Leerstandszeit; automatische Starts berücksichtigen die
  konfigurierte Leerstandszeit weiterhin.
- Aktualisiert die README auf den Funktionsstand 3.0.1+101.

# 3.0.0+100

- Simuliert zufällige Matchdauern sekundengenau innerhalb der eingestellten
  Minutengrenzen und aktualisiert die Simulationsteuerung sowie das Log.
- Ermöglicht nach jedem Simulationsschritt manuelle Starts auf freien Boards,
  während automatische Starts und Board-Leerstandszeiten weiterhin simuliert
  werden.

# 2.7.9+99

- Ergänzt manuelle Starts, automatische Startsteuerung, Ereignislog,
  Zurücksetzen und Schritt-Undo für die isolierte Turniersimulation.
- Richtet Turniernotizen linksbündig und über die volle Formularbreite aus.

# 2.7.8+98

- Ergänzt dauerhaft gespeicherte Turniernotizen, die auch nach Turnierabschluss
  abrufbar bleiben.
- Ergänzt eine reproduzierbare Turniersimulation mit fixer oder zufälliger
  Spieldauer, unabhängigen Boards, Seed und vollständigem Schritt-Undo. Die
  Simulation nutzt die bestehende Turnierlaufzeit und verändert keine regulären
  Turnierergebnisse oder Spielerstatistiken.
- Vereinheitlicht feste Reihenfolge und festen Spielplan zu einem vollständigen,
  bearbeitbaren Spielplanmodus mit reservierten Plätzen für zukünftige Partien.

# 2.7.7+97

- Ergänzt feste Spielreihenfolge und vollständigen Spielplan mit Neuplanung,
  manueller Sortierung sowie Vorziehen und Zurückstellen von Begegnungen.
- Ergänzt Teamvergleiche für Liga- und Freundschaftsspiele sowie konfigurierbare
  PDF-Spielplanfelder und Ausrichtung.

# 2.7.6+96

- Prüft Teilnahme- und Turnierergebnis-Achievements nur bei den passenden
  Ereignissen. Bestleistungswerte werden nur bei erfassten Bestleistungen neu
  berechnet; Monatswerte werden nicht bei jeder Partie geladen.
- Bewahrt abgeschlossene Achievement-Werte bei normalen Ergebnissen und
  unterdrückt Turnier-News für Monatswerte und Ranglisten-Awards.
- Zwischenspeichert Gruppentabellen bis zur nächsten Turnieränderung und ergänzt
  Profil-Spans für Seitenaufbau, Tabellen, Timing und Archivspeicherung.

# 2.7.5+95

- Reduces repeated achievement work during live result entry by caching
  historical unlock dates and recalculating them when results or ranking inputs
  are corrected.
- Adds profile-mode timeline spans around result saving and achievement refresh
  steps to make future performance traces actionable.

# 2.7.4+94

- Trennt Ranglisten nach Saison und speichert laufende Turniere als lokale
  SQLite-Arbeitskopien. Abgeschlossene Ranglisten bleiben von neuen Turnieren
  und deren Berechnungen unberührt.
- Ergänzt ein inkrementelles, verlustfreies Cloud-Archiv. Nach der einmaligen
  Migration werden nur neue oder geänderte Turnierdaten übertragen; vollständige
  Matchhistorien bleiben für Spielerprofile und Wiederherstellungen erhalten.
- Prüft Cloud-Stände vor Downloads über Servermetadaten und überspringt
  unveränderte Website-Ressourcen.

# 2.7.3+93

- Begrenzen die K.-o.-PDF-Vorschau auf eine kompakte Vektorgrafik, um Abstürze
  bei großen Turnierbäumen zu vermeiden, und übernehmen Turnier- und Phasennamen
  als vorgeschlagenen PDF-Dateinamen.
- Zeigen pro Board höchstens drei Partievorschläge und beschleunigen die
  Verarbeitung von Ergebnissen.
- Entfernen die irreführende Gruppenbezeichnung aus den Schweizer
  Rundenangaben und vereinheitlichen Höhe sowie Beschriftung der
  Turniererstellungs-Steuerelemente.

# 2.7.2+92

- Druckt Spielpläne im Querformat mit Turnier- und Phasennamen als Dateiname;
  K.-o.-Bäume erscheinen als unausgefüllte Baumvorschau statt als Tabelle.
- Ordnet den Turnierleiter-Reiter neu, beschleunigt Ergebnisspeicherungen und
  lost beim Turnierstart ohne animiertes Rad direkt zufällig aus.
- Verbessert KO-Setzung und Formfinder, optionale Platzierungsspiele,
  responsive Aktionsgrößen sowie Set-Statistiken ohne gespielte Sets.

# 2.7.1+91

- Benennt den Teilnehmerbereich in Spielerkatalog um und verbessert den
  Ablauf beim Anlegen und Bearbeiten von Turnierphasen.
- Ergänzt Gruppenplatzierungs-, manuelle und ELO-basierte KO-Setzungen sowie
  eine zufällige Auslosung erst zum Turnierstart. Bei Turnieraktualisierungen
  bleiben bestehende Gruppenzuordnungen erhalten.
- Ergänzt die automatische Weiterkommensregel für unterschiedlich große
  Gruppen, vergleicht ungleich lange Gruppen fair und verbessert die
  Fairness der vorgeschlagenen Board-Partien.
- Ergänzt ein optionales Stechen bei Gleichstand vor dem Weiterkommen mit
  anpassbarer Best-of-Leg-Zahl (Vorschlag: 501 Double Out, Best of 1), ELO als
  gruppenübergreifendem Tie-Breaker sowie reproduzierbarer Zufallsauswahl,
  wenn kein Stechen aktiviert ist.
- Zeigt Begegnungen in Ergebnisübersichten schrittweise an, statt große
  Matchlisten vollständig auf einmal aufzubauen.
- Schließt Teamturniere aus persönlichen Ranglisten, Statistiken,
  Achievements und Bestleistungen aus und reduziert unnötige Arbeit beim
  Starten von Board-Partien.
- Ergänzt Bullseye-Finishes als High Finish ab 101, blendet Unentschieden bei
  Formaten ohne Remis aus und verbessert den PDF-Spielplanexport.

# 2.7.0+90

- Behebt die Begegnungsfilterung für eingewechselte Teilnehmer in Liga- und
  Freundschaftsspielen, auch wenn Kader und Spielplan unterschiedliche
  Profil-IDs verwenden.
- Entfernt Gruppenhinweise aus der Swiss-Konfiguration und vereinheitlicht
  Gruppenverteilung, Weiterkommen und Dauerbezeichnungen.
- Ergänzt den Zweitbildschirm um ein vollbreites K.-o.-Turnierbaum-Widget.

# 2.6.9+89

- Vereinheitlicht die Turnierbegriffe von der Erstellung über den laufenden
  Betrieb bis zu Übersicht, Zweitbildschirm sowie PDF- und Grafikexporten.
- Verbessert die Bedienbarkeit der Turniererstellung mit lesbareren
  Weiterkommen-Auswahlen und einer verbindlichen Reihenfolge: Erst Teilnehmer,
  dann Turnierstruktur, anschließend Zusammenfassung und Start.
- Überarbeitet die Beschriftungen und Reihenfolge der Zweitbildschirm-Layouts,
  Sprachausgabe-, Board-Zuweisungs- und Hinweiseinstellungen.
- Passt responsive Tests und Erstellungsabläufe an die neue Teilnehmer-zuerst-
  Führung an.

# 2.6.7+87

- Behebt fehlgeschlagene Updates, wenn ein gespeichertes Liga- oder
  Freundschaftsspiel eine ungleichmäßige Einzelverteilung enthält. Bestehende
  Spielpläne werden weiterhin strukturell geprüft und bleiben beim Backup
  erhalten; neu erzeugte Pläne müssen weiterhin fair verteilt sein.

# 2.6.6+86

- Behebt das Laden von Liga- und Freundschaftsspielen mit gespeicherten
  Auswechslungen und unterstützt flexible Mannschaftskader mit mehr als sechs
  Stammspielern sowie unterschiedlich großen Ersatzbänken.
- Integriert aktive Mannschaftsspiele in die gemeinsame Laufzeitansicht mit
  Dashboard, Ergebnissen, Einstellungen, Leitung, Zweitmonitor, Auswechslungen
  und manueller Doppelpartner-Zuweisung.
- Ergänzt die globale Navigation und Kategorie-Kurzbeschreibungen sowie
  Anpassungen am Formatplaner und an der Turnierkonfiguration nach
  Ergebniseingabe.

# 2.6.0+80

- Migriert lokale SQLite-Datenbanken von Schema 14 auf 15 und ergänzt fehlende
  alternative Achievement-Fortschrittsspalten, ohne Profile, Ranglisten,
  bestehende Erfolge oder Monatsstatistiken zu löschen. Vor der Migration
  erstellt die App automatisch eine versionsbezogene Datenbanksicherung.
- Behebt dadurch das Laden von Spielerprofil-Statistiken und die
  Achievement-Aktualisierung nach Änderungen an Turnierteilnehmern und
  Etappen.
- Zeigt Insights im Zweitmonitor über der Board-Belegung und benennt den
  Abschnitt in „Board Belegung & aktive Partien“ um.
- Entfernt das irreführende Warnsymbol beim Angstgegner-Insight und verhindert
  den goldenen Theme-Kachel-Hintergrund im exportierten Turnierbild.
- Behält das Website-Read-Model und die V2-Ressourcenverträge unverändert
  kompatibel bei.

# 2.5.9+79

- Behebt die Ermittlung von Spieler-Insights für das laufende Turnier und
  berücksichtigt dessen aktuelle abgeschlossene Partien in der Historie.
- Korrigiert die Verwendung des ausgewählten Farbschemas beim Export der
  Turnierabschlussgrafik und aktualisiert betroffene responsive Tests.
- Ergänzt eine chronologische Elo-Historie je Spieler und Turnier im
  Website-Rankings-Read-Model.

# 2.5.8+78

- Ergänzt alternative Achievement-Erfüllungswege mit ranglistenspezifischen
  Zielwerten und berechnet Freischaltdaten anhand der historischen Turnier-
  und Spielergebnisse.
- Verschiebt beim Ändern des Turnier-Enddatums die Match-Zeitstempel auf den
  gewählten Kalendertag, ohne Uhrzeiten und Reihenfolge zu verändern.
- Zeigt Performance-Kategorien in eigenen Diagrammen und ergänzt eine
  Turnier-Zeitleiste für Elo-Verläufe.
- Ordnet Turnierleiter-, Board-, Tonmodus- und Hinweiseinstellungen neu;
  erweitert freie-Board-Anzeigen und akustische Hinweise.
- Aktualisiert Achievement-Daten und alternative Bedingungen im Website-
  Read-Model der App.

# 2.5.6+76

- Ermöglicht Drag-and-drop-Seeding für Turniere ohne Gruppen und schützt
  Teilnehmeränderungen sowie Standardwert-Resets durch Bestätigungsdialoge.
- Ergänzt konfigurierbare Player Insights und turnierbezogene
  Sprachausgabe-Einstellungen.
- Aktualisiert Performance-Diagramme und Jahresrückblicke und veröffentlicht
  die monatliche Vereinsperformance sowie Achievement-Zielwerte in der
  Website-API.
- Verbessert Aktualisierung und Darstellung auf dem Zweitmonitor und optimiert
  den Turnierabschluss-Export.

# 2.5.5+75

- Entfernt die doppelte Performance-Tabelle im Spielerprofil und zeigt
  Jahressummen oberhalb der Monatswerte.
- Ergänzt `importedMonthlyStatistics` in der Website-API, damit historische
  Monatsaggregate unverändert abrufbar sind. Die Werte bleiben Bestandteil
  des Datenbank-Backups.
- Passt die Turnier-Ergebnisübersicht an das gewählte Farbschema an und
  übernimmt dieses auch beim Bildexport.
- Macht die Schnellbearbeitung noch nicht gestarteter, nicht importierter
  Turniere über das Turniermenü erreichbar.
- Vereinfacht die Zweitbildschirm-Anzeige aktiver Partien und Board-
  Empfehlungen und zeigt bis zu vier aktive Partien nebeneinander.
- Ergänzt einen verständlicheren Hinweis für TLS-Zertifikatsvertrauensfehler;
  die Zertifikatsprüfung bleibt aktiv.

# 2.5.2+74

- Zeigt Bestleistungen im Spielerprofil aufklappbar mit dem zugehörigen
  Turnier als Link.
- Ergänzt historische Monatswerte um Jahresfilter, Monatsnamen und
  Jahressummen; die aktuelle Form vermeidet doppelte Angaben.
- Vereinheitlicht die Performance-Diagramme im Spielerprofil und
  Jahresrückblick. Datenpunkte zeigen Leistungswerte, gewertete Legs und
  Partien; Reihen verbinden Monate ohne Messwerte, Legenden und Trendkurven
  lassen sich steuern.
- Bezieht importierte Monatsaggregate in Performance-Ansichten und
  Website-API ein, ohne daraus Einzelspiele zu erzeugen. Bestleistungs-API-
  Einträge enthalten den Turnierbezug und behalten wiederholte Vorkommen bei.
- Die beiden verbleibenden Challonge-Turniere werden nicht automatisch
  konvertiert und müssen manuell übertragen werden.

# 2.5.1+73

- Bezieht importierte historische Monatsaggregate in Spielerprofile,
  Jahresrückblicke, aktuelle Form und Vereinsentwicklung ein, ohne sie als
  zusätzliche Einzelspiele zu zählen.
- Verhindert, dass bei konvertierten Challonge-Turnieren archivierte
  Bestleistungen zusätzlich zu den nativen Turnierdaten gewertet werden.

# 2.5.0+72

- Basiert auf dem stabilen Datenformat von 2.4.10+70: Turnierschema 38 und
  lokale Datenbankversion 13 bleiben kompatibel; Monatsstatistiken werden als
  Schema 14 ergänzt, ohne vorhandene Monatswerte zu überschreiben.
- Importiert historische Monatsaggregate aus Excel getrennt von tatsächlichen
  Einzelspielen; fehlende Checkout-Werte bleiben leer.
- Verbessert Board-Zuweisung und Spielreihenfolge, Spieler-Seeding,
  Zweitbildschirm-Anzeige und Challonge-Doppel-K.-o.-Konvertierung.

# 2.4.10+70

- Wartet bei Windows-Updates bis zu 120 Sekunden auf den Start des
  Update-Hilfsprogramms statt nach 30 Sekunden abzubrechen.
- Protokolliert Prozess-ID, Exitcode sowie PowerShell-Ausgaben, wenn das
  Hilfsprogramm nicht startet oder vor dem Startmarker beendet wird.

# 2.4.9+69

- Behebt die Konvertierung abgeschlossener Challonge-Doppel-K.-o.-Turniere,
  indem historische Begegnungen anhand ihrer Bracket-Runde und Lane
  wiedergegeben werden, auch wenn die lokale Paarungsreihenfolge abweicht.
- Vereinheitlicht Challonge-Modusangaben wie `round_robin` und `round robin`,
  damit gemischte Schreibweisen keine widerspruechlichen Gruppenmodi ausloesen.

# 2.4.8+68

- Rekonstruiert Challonge-K.-o.-Brackets anhand der gespeicherten Seeds statt
  der Reihenfolge, in der Challonge Spieldatensätze liefert. Dadurch bleiben
  auch bei unsortierten historischen KO-Spielen die Weiterleitungen erhalten.
- Verlängert auf Windows die Wartezeit auf die Startbestätigung des Update-
  Hilfsprogramms von 10 auf 30 Sekunden, damit verzögerter PowerShell-Start
  nicht vorschnell als fehlgeschlagen gilt.

# 2.4.7+67

- Ermöglicht den Austausch von Gruppeneinteilungen zwischen der
  Turnier-Gruppenverwaltung und dem Auslosungsrad über ein gemeinsames
  Textformat. Gruppenzahl, Gruppennamen, Spielernamen und Gruppengrößen bleiben
  beim Import erhalten.
- Validiert die vollständige Spieler- und Gruppenstruktur vor dem Anwenden;
  bei Abweichungen bleibt die bestehende Einteilung unverändert.
- Fragt bei Treffern im Spielerkatalog, ob ein Profil verwendet oder ein
  lokaler Turnierspieler angelegt werden soll. Mehrdeutige Katalognamen können
  gezielt zugeordnet werden.

# 2.4.6+66

- Ergänzt eine optionale Elo-Wertung für nicht zugewiesene lokale Spieler.
  Gäste starten pro Turnier bei 1000 Elo; ihre Wertung bleibt auf das Turnier
  begrenzt, während Ranglistenmitglieder ihren fortgeschriebenen Elo behalten.
- Erlaubt die Konvertierung von Challonge-Turnieren mit nicht zugewiesenen
  Teilnehmern. Diese werden als lokale Spieler übernommen und standardmäßig
  nur bei aktivierter Gastwertung in die Elo-Berechnung einbezogen.

# 2.4.5+65

- Macht den manuellen Cloud-Upload verlässlich: Das Website-Datenmodell wird
  vor dem Backup-Snapshot berechnet und mit demselben lokalen Datenstand
  veröffentlicht. Unveränderte Achievement-Fortschritte lösen keinen
  zusätzlichen lokalen Änderungsstatus mehr aus.
- Markiert den Upload nur dann als ausstehend, wenn sich lokale Daten nach dem
  tatsächlich hochgeladenen Snapshot geändert haben.
- Ermöglicht, importierte Challonge-Turniere als abgeschlossene native
  Turniere zu übernehmen und später erneut zu öffnen. Ergebnisse, Zeitstempel,
  Bestleistungen und eindeutig zugeordnete Spielerprofile bleiben erhalten.
- Macht den Windows-Updater robuster: Die App schließt sich erst nach einer
  bestätigten Übernahme durch das Update-Hilfsprogramm. Start- und
  Aktivierungsfehler werden mit einem auffindbaren Diagnoseprotokoll gemeldet.

# 2.4.4+64

- Stellt die Goldakzente des Standarddesigns wieder her und färbt nur die
  Spieler-Kachel im Elo-Verlauf blau.
- Ergänzt speicherbare und verwaltbare Handicaps für Kratzer-Turniere sowie
  ein optionales Handicaps-Widget für den Zweitmonitor.
- Passt Zweitmonitor und Turnierabschlussgrafik an das ausgewählte Farbschema
  an und erweitert das Weihnachtsthema um kräftiges Tannengrün und Dekoration.
- Macht Cloud-Abgleich und Upload-Status eindeutiger, meldet nicht gestartete
  Vorgänge und erhält einen erfolgreichen Upload-Status, wenn spätere lokale
  Änderungen noch ausstehen.

# 2.4.2+62

- Aktualisiert Achievement-Beschreibungen passend zu angepassten Zielwerten.
- Fasst die vier gegenseitig ausschließenden Ranglisten-Achievements als
  gemeinsamen Fortschritt von 0/1 bzw. 1/1 zusammen.
- Ergänzt globale Tonmodus-Standards für vollständige Namen oder Vorname mit
  Nachnamensinitial sowie eine optionale Spitznamen-Priorität.

# 2.4.1+61

- Führt konfigurierbare globale Insights-Standardwerte ein und fasst gleiche
  Insight-Kategorien pro Partie mit den beteiligten Spielernamen zusammen.
  Unstoppable ersetzt bei längeren Siegesserien Momentum und Hot Streak;
  höchstens drei Kategorien werden als Badges gezeigt.
- Sortiert die Achievement-Abschnitte in Spielerprofilen wie die Ranglisten.
- Berücksichtigt manuell ergänzte Bestleistungen aus Challonge-Archiven
  rückwirkend für Achievement-Fortschritte.
- Ergänzt das Read Model um Achievement-Fortschritte je Rangliste und stellt
  sie als eigenständige API-Ressource `achievements` bereit.

# 2.4.0+60

- Verbessert die Zeitvorschau für KO-Runden mit voller Spieldistanz und
  berücksichtigt Boardwechsel konsistent bei Liga-, Freundschafts- und
  Kratzer-Turnieren.
- Beschränkt Achievements auf aktive Spielerkatalog-Profile, die der
  jeweiligen Rangliste zugewiesen sind, und ranglistenabhängige Player Insights
  auf Mitglieder der dem Turnier zugeordneten Ranglisten.
- Ermöglicht ranglistenspezifische Achievement-Schwellwerte mit Formular zum
  Anpassen und Wiederherstellen der Standardwerte.
- Verbessert die Audioansage im Ton-Modus, inklusive flüssigerer
  Boardnummern-Aussprache und Pause vor Alternativpartien.
- Benennt den Achievement-Dialog für individuelle Zielwerte klarer und ergänzt
  responsive Tests für die Oberfläche.

# 2.3.9+59

- Ergänzt Player Insights mit kompakten Badges, ausführlichen Tooltips und
  optionaler Anzeige im Zweitmonitor.
- Ergänzt den pro Turnier speicherbaren Ton-Modus: Nach erfolgreich erfassten
  Leitungsergebnissen werden die nächste Board-Partie und eine verfügbare
  Alternative lokal akustisch angekündigt.

# 2.3.8+58

- Ergänzt ranglistenspezifische Errungenschaften mit XP, Leveln,
  Fortschrittsanzeige, Profil- und Spielervergleich sowie dauerhaften finalen
  Ranglisten-Auszeichnungen.
- Zeigt bei abgeschlossenen Turniermatches neu freigeschaltete Errungenschaften
  mit dynamischen Erklärungen an; die Anzeige lässt sich je Turnier ausblenden.
- Berücksichtigt Gruppen-KO-Runden und Platzierungsspiele in der Achievement-
  Auswertung und erhält Gruppenspiele beim Wiederherstellen gespeicherter
  Turniere.

# 2.3.7+57

- Korrigiert die Auswahl passender Spielpläne bei der Planung erweiterter
  Turnierformate mit Best-/Worst-Case-Betrachtung.
- Ermittelt Sieger und Platzierungen in Kratzer-Turnieren korrekt und zeigt
  empfohlene Kratzer-Partien sowie die Zweitmonitor-Vorschau passend an.
- Hält Kratzer-Partien aus Einzel- und Leg-Statistiken heraus, zählt sie aber
  weiterhin als Matches.

# 2.3.6+56

- Ergänzt aktuelle Form aus den letzten 100 gewerteten Legs in den
  Spielerstatistiken und im Website-API-Modell.
- Erweitert Bestleistungen um Big Fish (170), 171+ und Bullseye-Finishes;
  vorhandene 170+-Einträge werden als 171 übernommen.
- Ergänzt die monatliche Vereinsentwicklung im Ranglisten-Jahresrückblick.
- Unterstützt Ligaspiele und Freundschaftsspiele mit angepassten Formaten,
  getrennten Mannschafts-Spielern und aktualisierter Dauerschätzung.
- Zeigt Turniertyp und Sieger in der Turnierübersicht und protokolliert
  Turnieraktivitäten mit Zeitstempeln. Das Turnierdatum ist bei Erstellung
  und nachträglich festlegbar.
- Erweitert den Kratzer-Modus um dynamische Mehrpersonen-Partien,
  Spielerverteilung auf Boards, Startkratzer, Bonusleben und die
  Leben-Übersicht im separaten Monitor.
- Verbessert das Zweitmonitor-Layout mit viertelbreiten Widgets und einer
  hinzufügbaren Vorschau der nächsten Etappe.
- Ermöglicht die appweite Bedienung von Dropdownlisten mit den Pfeiltasten.

# 2.3.5+55

- Öffnet Tie-Breaker- und Hinweiseinstellungen zuverlässig als eigene Seiten
  direkt aus „Werkzeuge & Verwaltung“.
- Begrenzt den Spielervergleich bei ausgewähltem Monat auf Turniere aus genau
  diesem Monat.
- Ergänzt im Ranglisten-Widget die ELO-Veränderung und Rangplatzbewegung des
  aktuellen Turniers sowie einen Umschalter für Teilnehmer oder alle Mitglieder.
- Integriert angepasste Liga- und Freundschaftsspiele mit Spielformat,
  Ergebniseingabe, Turnierleitung und Mannschaftsvergleich in die reguläre
  Turnierlaufzeit.
- Verbessert die Kratzer-Spielplanung für 3 bis 6 Personen je Board und
  beschränkt Kratzer-Turniere auf eine Etappe.
- Ergänzt im separaten Monitor ein hinzufügbares Leben-Übersicht-Widget für
  Kratzer-Turniere.
- Ermöglicht das appweite Weiterschalten in Dropdownlisten mit den
  Pfeiltasten.
- Ermöglicht viertelbreite Zweitmonitor-Widgets nebeneinander und entfernt
  Ranglisten-Widgets, wenn keine passende Rangliste mehr ausgewählt ist.

# 2.3.4+54

- Korrigiert die aufsummierten gewerteten Legs im Spielerprofil sowie den
  Gesamtfortschritt über Gruppen- und KO-Etappen.
- Zeigt im Zweitmonitor nur ausgewählte ELO-Ranglisten und deren Spielerwerte;
  verbessert außerdem das Platzieren halbbreiter Widgets per Drag-and-drop.
- Entfernt die automatische Verliererauswahl im Kratzer-Modus und verbessert
  die Verlaufsschätzung bis zum Turnierende.

# 2.3.3+53

- Entfernt im geladenen Zweitmonitor-Layout doppelte Widget-Überschriften und
  zusätzliche Kartenhintergründe außerhalb des Layout-Editors.
- Schützt das Standardlayout vor dem Löschen.

# 2.3.2+52

- Verschiebt gruppenbasierte Board-Zuweisungen in einen eigenen, standardmäßig
  geschlossenen Bereich der erweiterten Board-Einstellungen.
- Stapelt Widgets im Zweitmonitor unabhängig in linker und rechter Spalte und
  übernimmt passende gespeicherte Layouts rückwärtskompatibel.
- Korrigiert den MIME-Type der Website-Daten beim Supabase-Upload passend zur
  privaten Bucket-Konfiguration und zeigt Storage-Fehler konkreter an.

# 2.3.1+51

- Ergänzt im Jahresrückblick nach Rangliste die höchsten Average-, Scoring-
  und Checkout-Quotenwerte inklusive Spieler-Ranglisten und Grafikexport.
- Korrigiert den Zweitmonitor-Umschalter auf genau zwei Ansichten und erhält
  Uhr sowie Standardlayout beim unveränderten Öffnen und Anwenden des Editors.
- Macht Widget-Zeilen im Zweitmonitor-Layout per Drag-and-drop gezielt
  platzierbar und speichert die Zeilenumbrüche rückwärtskompatibel.

# 2.3.0+50

- Ergänzt im Zweitmonitor-Layout einen eigenen Editiermodus mit „Layout
  anwenden“, halben Höhenstufen und scrollbaren Widget-Inhalten.
- Kombiniert Tabellen und Siegprognose als zusätzliche Ansicht und verbessert
  die Platzierung der Widgets im Standardlayout.
- Stabilisiert Drag-and-drop mit stabilen Widget-IDs und sichtbarem
  Einfügeindikator.
- Ermöglicht das bestätigte Löschen gespeicherter Layouts und bewahrt
  Layoutänderungen auch bei parallelen Turnierspeicherungen.

# 2.2.0+44

- Ergänzt den optionalen Turnierleiter-Modus mit Board-Sperren, Vorschlägen,
  manueller Partiezuweisung, Spielersuche und gezieltem Start auf einem Board.
- Ermöglicht den Wechsel eines laufenden Matches auf ein freies Board sowie
  Ergebnisaufnahme und Turnieruhr-Steuerung direkt im Dashboard.
- Verbessert die Spielplanpriorisierung nach Gruppenfortschritt und
  Spielerbelastung; Turnierleiter-Einstellungen bleiben gespeichert.

# 2.1.9+43

- Begrenzt den sichtbaren Bereich der letzten Ergebnisse auf zwei Matches und
  macht den vollständigen chronologischen Verlauf scrollbar.
- Teilt Spielpläne bei wenigen Gruppen auf bis zu vier Spalten auf und
  verteilt offene Begegnungen auf wiederholte Gruppenspalten.
- Zeigt Gruppen-Ergebnisse auf breiten Bildschirmen in bis zu vier Spalten und
  mit kompakteren Match-Zeilen an.

# 2.1.8+42

- Behebt abgeschnittene KO-Baum-Vorschauen und verteilt Gruppen-Spielpläne
  besser über die verfügbare Breite.
- Verdichtet die Ergebniseingabe zu kompakten Spielplanzeilen mit zentralem,
  anklickbarem Ergebnisfeld.
- Ersetzt die letzten Ergebnisse im Dashboard und Zweitmonitor durch ein
  chronologisches Match-Protokoll mit optionalen Elo-Änderungen.
- Sortiert Partien gegen bereits deutlich weitergespielte Teilnehmer innerhalb
  der priorisierten Vorschläge nach hinten.
- Richtet Statistikspalten rechtsbündig aus und nutzt Tabellenbreite besser.

# 2.1.7+41

- Platziert kompakte letzte Ergebnisse im separaten Monitor am unteren Rand
  neben der Etappenvorschau und zeigt dort bis zu vier Partien.
- Vereinheitlicht die letzten Ergebnisse im Dashboard und Monitor mit
  Gewinner-/Verliererfarben, Setzungs- und Ausscheidungshinweisen,
  Elo-Änderungen und Bestleistungs-Badges.
- Aktualisiert den KO-Baum unmittelbar nach der Ergebniseingabe einschließlich
  der weitergegebenen Spieler.
- Entfernt automatisch erzeugte Decider beim Zurücksetzen einer Gruppenetappe,
  damit keine veralteten offenen Entscheidungsspiele stehen bleiben.

# 2.1.6+40

- Verdichtet die Zweitmonitoransicht: Spielplan für bis zu vier Gruppen,
  zwei letzte Ergebnisse mit Elo-Änderungen und Leistungs-Badges sowie
  kompakte Tabellen.
- Zeigt den Gesamtfortschritt neben der Turnieruhr und die Spielzahlen an den
  Gruppen; in aktiven K.-o.-Etappen nutzt der lesbare Turnierbaum die volle
  Monitorbreite.
- Entfernt Ergebniseingaben und Bestleistungs-Badges aus dem Dashboard-
  Spielplan beziehungsweise den Dashboard-Ergebnissen und ergänzt dort
  stattdessen Elo-Änderungen.
- Öffnet den K.-o.-Baum in der Ergebnisse-Ansicht mit direktem Zugriff auf
  die Ergebniseingabe.

# 2.1.3+37

- Ergänzt Hinweise für Setzung, Freilose, Match-Ergebnisse, Bestleistungen und
  Ausscheiden beziehungsweise verbleibende Leben im Spielplan und K.-o.-Baum.
- Ergänzt die Bearbeitung bestehender Turniere mit Aktualisieren- oder
  Kopieren-Option und schützt gespeicherte Ergebnisse vor versehentlichem
  Überschreiben.
- Ergänzt vier Gruppenverteilungen einschließlich manueller Gruppeneinteilung
  sowie Einstellungen für Turnierhinweise und Tie-Breaker.
- Protokolliert Supabase-Anmeldefehler datensparsam mit App-/Windows-Version,
  Projekt-Host sowie DNS- und HTTPS-Tests und bietet den Export der Diagnose
  an. Das Protokoll enthält keine Zugangsdaten oder Sitzungstoken.
- Prüft im Windows-Release-Build, ob der konfigurierte Supabase-Projekt-Key
  akzeptiert wird.
- Reduziert den Datenverkehr der Turnierliste auf der Website durch einen
  kompakten Turnierindex und paginierte Ergebnisse; ältere Konten ohne Index
  bleiben kompatibel.
- Stabilisiert die Warteschlange für lokale Speicherzugriffe, damit weitere
  Speicherungen auch nach abgeschlossenen asynchronen Abläufen fortgesetzt
  werden.

# 2.1.0+34

- Deaktiviert den automatischen Supabase-Workspace-Abgleich. Lokale Änderungen
  bleiben auf dem Gerät, bis der Abgleich oder Upload manuell gestartet wird.
- Verbindet neue Builds mit dem neuen App-Supabase-Projekt und ermöglicht den
  Umzug eines lokalen Backups durch Wiederherstellen und anschließendes
  Hochladen.
- Vermeidet beim Bestätigen einer Cloud-Wiederherstellung einen zweiten
  Download desselben Backups.

# 2.0.8+33

- Ergänzt in den Turniereinstellungen Funktionen zum Zurücksetzen der
  Turnieruhr und zum Neufestlegen der Startzeit. Ein Uhren-Reset startet die
  Laufzeit ab jetzt neu, ohne Spielergebnisse oder Matchzeiten zu verändern.
- Verwendet für die KO-Ergebnisvorschau dieselbe großflächige Vollbildansicht
  wie im Dashboard und zeigt bei einer laufenden KO-Etappe deren aktuellen
  Turnierbaum.

# 2.0.7+32

- Zeigt im separaten Monitor die je Gruppe festgelegte Anzahl an Qualifikanten
  korrekt an.
- Ersetzt den abgeschnittenen KO-Baum in der Ergebnisansicht durch eine
  Vollbildvorschau mit direkter Rückkehr zu den Ergebnissen.
- Erlaubt die Gruppenverwaltung wieder, wenn keine Ergebnisse mehr eingetragen
  sind, auch wenn Partien zuvor annulliert oder gestartet waren.

# 2.0.6+31

- Gibt der Fortschrittsanzeige und den Bestleistungen im zweiten Monitor mehr
  Platz und zeigt Gruppentabellen dort kompakter nebeneinander an.
- Nutzt die Vorschau der nächsten Etappe in der rechten Monitorhälfte und
  stellt alle acht Qualifikanten auch bei drei Gruppen dar.
- Zeigt Status, Startzeit und Laufzeit der Turnieruhr linksbündig an und
  entfernt die aktuelle Uhrzeit aus dem Dashboard.
- Vergrößert das Turniernamenfeld und beschriftet KO-Folgerunden mit den
  jeweiligen Gewinnern der vorherigen Spiele.

# 2.0.5+30

- Stellt die KO-Vorschau auf lesbare Theme-Farben um und kennzeichnet offene
  Qualifikationsplätze als Qualifikanten statt als Freilose.
- Zeigt Erläuterungen zum Entfernen von Spielern direkt an den jeweiligen
  Wertungsoptionen an und ergänzt die Übernahme eines Turniernamens aus einem
  anderen gespeicherten Turnier.
- Fixiert die Endzeitprognose auf geplante Dauer ab Startzeit und zeigt die
  Turnieruhr-Überschrift wieder an.
- Ergänzt im Spielervergleich die gefilterte Direktbilanz und die einzelnen
  Begegnungen.

# 2.0.3+28

- Zeigt in der Spieler-Detailseite unter „Turnier- und Spielverlauf“ die Elo-Wertung vor und nach jedem Turnier sowie bei jedem einzelnen Spiel auf einen Blick an.
- Fügt in der Turnierübersicht direkt neben dem Turniernamen einen Button zum schnellen Öffnen der zugehörigen Rangliste hinzu.
- Korrigiert das Datum des 3. Spieltags (Vereinsheim Unzenberg 2026) auf den 21.01.2026 für eine exakte chronologische Elo-Berechnung.

# 2.0.2+27

- Renames the dashboard and second-screen match queues to "Empfohlene Partien";
  the second screen now shows up to nine matches in a bounded, scrollable area.
- Explains Elo points lost for missed tournaments and extended inactivity, and
  attributes redistributed points to the inactive player in history and graph
  tooltips.

# 2.0.1+26

- Adds a versioned read-only website data snapshot for authenticated access to
  player profiles, ranking standings, statistics, best performances and
  completed tournaments.
- Publishes the website snapshot as part of the existing account-scoped
  Supabase synchronization without changing or replacing the existing backup.
- Adds a JWT-protected GET Edge Function that uses the caller's Storage RLS
  permissions and never exposes write operations or a service-role key.
- Documents deployment and server-side consumption from the separate Astro
  website project.

# 2.0.0+25

- Removes each drawn name from the wheel and locks the draw setup after the
  first spin.
- Shows fixed group slots beside the wheel on wide screens and fills them in
  draw order, completing each group from top to bottom with no manual
  reassignment.

# 1.2.3+24

- Replaces group-creation wheel assignment with random group distribution and
  adds a standalone draw wheel with manual assignment and text/image exports.
- Stores the Govee API key on-device and adds tournament ambience controls for
  supported colors and rainbow scenes.
- Moves second-screen help into a compact help action.
- Starts the Windows updater through its persisted PowerShell restart script
  with explicit script encoding and execution policy.

# 1.2.2+23

- Recovers accepted group draw assignments from the persisted draw order even
  when the completion flag is stale, repairs the flag, and avoids reopening
  the wheel.

# 1.2.1+22

- Uses the final group's configured tie-breaker order for the completed
  tournament results and podium.
- Moves live group tie-breaker editing into its own settings panel with a
  separate apply action and save feedback.
- Restores accepted wheel assignments from their saved slot order when opening
  an untouched group stage, and persists subsequent manual group-position
  changes in that order.

# 1.2.0+21

- Persists accepted group draws as completed, applies their exact slot order to
  runtime groups, and reports stale draw data instead of reverting to default
  group assignments.
- Adds editable group tie-breakers to the running tournament settings and
  applies the selected order to the active standings and forecasts.
- Allows completed tournaments to be reopened with their results and settings
  intact, the clock paused, and the final completion action available again.
- Uses the regular surface color for the stage match-count preview.

# 1.1.8+20

- Shows only drawn players in the group assignment preview; undrawn group
  slots remain placeholders, and accepted assignments follow the wheel order.
- Adds explicit hour and minute units to actual and estimated tournament
  durations in results and the PNG export.

# 1.1.7+19

- Applies the draw-wheel order consistently when building group assignments and
  editing player positions.
- Gives direct head-to-head results priority over aggregate leg difference by
  default, migrates saved default ordering, and applies the same rule in
  advancement forecasts.
- Remembers the configured group tie-breaker order on the device and explains
  each criterion in the tournament setup.
- Labels actual tournament duration and shows the estimated range midpoint with
  its minimum and maximum in the results view and PNG export.

# 1.1.6+18

- Improves second-screen match layouts, stage progress, and recent-result cards.
- Shows ranking changes more compactly in tournament results and the PNG
  export.
- Adds first and last names to player profiles, with compact match-card names.
- Fixes random group assignments when using the draw wheel.
- Restores safe automatic sync resumption and queues sync requests that arrive
  during an active synchronization.
- Migrates player profiles to store last names and updates tournament archive
  schema to support compact player names.

# 1.1.5+17

- Refines player comparison with centered category labels and separators, and
  removes the Elo history chart from that view.
- Aligns tournament dashboard and second-screen colors with the dark blue and
  subtle gold display palette; constrains upcoming match suggestions to two
  lines and shows only as many as fit.
- Shows only actual ranking-place changes in tournament results and exports.
  The tournament PNG uses the dark blue palette, groups point gains and losses,
  and reports the expected duration range.
- Keeps random draw assignments consistent with configured group sizes.
- Improves tournament settings with a compact name/save layout and a visible
  running or paused clock time.
- Reuses and focuses an already-open Windows second-screen window, and closes
  it when the main application exits.
- Makes Elo tier names and rating boundaries configurable per ranking while
  retaining default tiers for existing rankings.
- Hides self-service registration and Google sign-in; operator accounts are
  managed manually in Supabase.
- Preserves existing tournament database schema and backup formats.

# 1.1.4+16

- Replaces the player Elo comparison graph with a side-by-side comparison
  table, and adds named ranking-position changes to tournament results.
- Adds a portrait PNG export for completed tournaments, including podium,
  Elo/ranking changes, league moves, and named highlights.
- Refines dashboard and second-screen match cards, limits the visible latest
  results to two cards with scrolling, and uses configured group sizes for
  random group assignments.
- Improves desktop update diagnostics: failed activation details and the log
  location remain visible in the Updates panel.
- Adds app auth callback redirects for registration, Google sign-in, and
  password reset. Google provider credentials, redirect allowlisting, and
  email delivery still require Supabase project configuration.
- Keeps existing tournament database and backup formats unchanged.

# Dart Tournament Manager 1.1.0+12

## Daten sicher neu aufsetzen und Synchronisierung bewusst aktivieren

- Sichert beim lokalen Zurücksetzen alle aktiven Stores und Sidecars
  bytegetreu und verifiziert die Kopien vor dem Entfernen der aktiven Dateien.
- Pausiert automatische Cloud-Synchronisierung nach einem lokalen Neustart mit
  frischem Datenstand.
- Verlangt eine ausdrückliche Bestätigung, bevor der lokale Stand den Cloud-
  Datenstand des Kontos ersetzt.
- Übernimmt den Schema-24-Kompatibilitätsbeleg nur bei exakter Übereinstimmung
  des Turnierbestands; vorhandene Belege werden nie überschrieben.
- Enthält die wiederhergestellte Feature-Parität sowie Regressionstests für
  Dashboard, Turnierablauf, Ranglisten, Statistiken, Einstellungen und
  responsive Ansichten.

# Dart Tournament Manager 1.0.8+11 preview

## Preserve schema-24 proof during account migration

- Carries a legacy v22 proof file into an account-scoped workspace when copying
  the corresponding tournament file.
- For an already existing account workspace, copies a missing proof only when
  the schema-22 document exactly matches the schema-24 data. Never overwrites
  an existing proof or applies a proof for a different dataset.
- Makes the local reset flow preserve a verified byte-for-byte snapshot and
  pause automatic cloud synchronization; uploading a replacement cloud
  snapshot requires explicit confirmation.

# Dart Tournament Manager 1.0.8+10 preview

## Startup recovery fix

- Fixes the backup-store path mapping that blocked every Windows startup in
  v1.0.8+9. The app now includes the schema-22 proof backup, SQLite database,
  and planning settings at their correct paths.
- Recovery startup errors now show the underlying exception and transaction
  directory instead of presenting every setup failure as a failed restore.

No local data files are deleted or replaced by this fix.

# Dart Tournament Manager 1.0.8+9 preview

## Feature parity and data safety

- Restores the requested dashboard, tournament/TV, statistics, ranking-history,
  tournament-results, and planning behavior with regression tests.
- Rejects unknown SQLite and settings formats without modifying their files;
  documented migrations and schema-24 recovery remain supported.
- Improves the Windows update handoff and verifies the packaged update bundle.

This preview does not merge device data. Back up each device separately before
testing; preserve storage files if an unsupported-format warning appears.

# Dart Tournament Manager 1.0.7+8

## Wiederhergestellte Funktionen und Kompatibilität

- Stellt Ranglisten-Navigation, Spielernamen im TV-Modus, interaktive
  Elo-Turnierpunkte, Turniersiege und Turnierquote im Profil sowie die
  Dashboard-Übersicht wieder her.
- Behebt die Ranglisten-Abwahl in laufenden Turnieren und verhindert
  konkurrierende doppelte Speichervorgänge.
- Unterstützt das historisch belegte Einstellungsformat Schema 3. Unbekannte
  Formate bleiben abgelehnt; Laden allein verändert die Quelldatei nicht.
- Unterstützt Turnierspeicher-Schema 24 und verbessert die
  Aktivierungsbestätigung des Windows-Updaters samt Fallback.
- Ergänzt Regressionstests für UI-Parität, Einstellungen, Gruppen-/Swiss-
  Siegerregeln und den Windows-Update-Handoff.

## Datensicherheit

Vor dem Update die vollständige Sicherung von
`%APPDATA%\DartTournamentManager` aufbewahren. Keine Turnierdatei oder
Sicherung löschen oder durch einen älteren Stand ersetzen.

Lokale Gerätebestände werden nicht automatisch zusammengeführt oder gegenseitig
überschrieben. Bei unterschiedlichen Turnierzahlen jede Gerätesicherung
getrennt behalten und den kanonischen Stand vor einem manuellen Abgleich
bewusst festlegen. Unbekannte höhere Speicherformate bleiben geschützt und
werden abgelehnt.

# Dart Tournament Manager 1.0.6+7

## Fehlerbehebung: Schema-24-Turnierdaten

- Stellt die Unterstützung für Turnierspeicher-Schema 24 wieder her. Version
  24 wurde von `v1.0.3+3` geschrieben; `v1.0.4+4` hatte lediglich die
  akzeptierte Versionsgrenze auf 23 zurückgesetzt.
- Erhält beim Laden und erneuten Speichern den expliziten
  `countsForRanking`-Wert aus Schema-24-Datensätzen.
- Benötigt für Schema 24 keine `.v22.bak` aus einem anderen AppData-Pfad.
  Beim ersten späteren Speichern wird die vorhandene Turnierdatei wie üblich
  als `.bak` gesichert.
- Höhere unbekannte Speicherversionen bleiben geschützt und werden abgelehnt.

Vor dem Update die vollständige Sicherung von
`%APPDATA%\DartTournamentManager` aufbewahren. Keine Turnierdatei oder
Sicherung löschen oder durch einen älteren Stand ersetzen.

# Dart Tournament Manager 1.0.5+6

## Fehlerbehebungen

- Turnierspeicher mit Schema-Version 24 werden nur dann wieder lesbar, wenn
  `tournaments.json.v22.bak` vorhanden ist und bis auf das Wurzelfeld
  `schemaVersion` semantisch exakt übereinstimmt. Unbekannte oder nicht
  belegbare Speicherstände bleiben unverändert gesperrt.
- Die Recovery-Prüfung berücksichtigt auch die passende Sicherung bei
  Backup-Vorschau und Update-Backup-Prüfung.
- Die SQLite-Migration von Schema 9 auf 10 ergänzt `custom_order`
  transaktional und erhält Spieler, Ranglisten und Zuordnungen.
- Der Windows-Updater wartet auf das Ende der bisherigen App, prüft die
  Aktivierung des neuen Bundles und startet bei einem Fehlschlag die bisherige
  App als Fallback.

## Datensicherheit und Installation

- Vor dem Update eine vollständige Sicherung des Ordners
  `%APPDATA%\DartTournamentManager` aufbewahren. Keine App-Daten oder
  Sicherungsdateien löschen und keine ältere Sicherung über aktuelle Dateien
  kopieren.
- Das Windows-Release ist ein ZIP-Bundle und kein klassischer Installer.
  Falls eine Datenversion nicht sicher erkannt wird, bleibt die Quelldatei
  erhalten und die App zeigt eine Diagnose statt sie zurückzusetzen.
# DartTournamentPro 1.0.4

Änderungen seit `v1.0.3+3`; Buildnummer 4. Die Release Notes für GitHub
stehen in [`docs/releases/v1.0.4+4.md`](docs/releases/v1.0.4+4.md).

# Dart Turnier 0.2.3

Änderungen seit Version 0.2.2. Der Build trägt die interne Buildnummer 28
(Release-Tag `v0.2.3+28`).

## Ergebnisse & Turnieransicht

- **Neue 2/3 + 1/3 Spaltenansicht:** Spiele links (2/3) und Tabellen rechts (1/3) dauerhaft nebeneinander sichtbar – ohne horizontales Hin- und Herspringen.
- **Kategorisierte Spiele:** Schneller Wechsel zwischen „Bereits gespielt", „Offene Spiele" und „Alle Spiele". Die offenen Partien sind beim Öffnen standardmäßig aktiv und aufgeklappt.
- **Rundensystem entfernt:** Alle Begegnungen einer Etappe sind direkt auf einen Blick kompakt ersichtlich.
- **Aufgeräumte Arbeitsfläche:** Steuerungsfunktionen wie Turnieruhr pausieren, Etappen vorzeitig beenden oder Turnier abschließen wurden aus den Ergebnissen entfernt (zentral im Dashboard und in den Einstellungen verankert).
- **Dark-Mode Lesbarkeit:** Weiterkommende Plätze in den Tabellen nutzen nun ein kontrastreiches, dezentes Dunkelgrün (`#144D34`) statt greller Überstrahlungen.

## TV-Info-Tafel & 2-Monitor-Modus

- **Eigenständiges Windows-Zweitfenster:** Über „TV-Anzeige in separatem Fenster öffnen" wird ein nativer Zweitbildschirm-Prozess gestartet. Der Hauptbildschirm bleibt für die Turnierleitung frei bedienbar.
- **Hintergrund-Live-Synchronisation:** Das Zweitfenster synchronisiert sich alle 2 Sekunden automatisch mit den Turnierdaten – ganz ohne manuelles Neuladen.
- **Informativere Slides:**
  - **Slide 1 (Tabellen & Zwischenstände):** Integrierte **KO-Prognose** mit automatischer Wahrscheinlichkeitsberechnung basierend auf ELO und Siegesquoten.
  - **Slide 2 (Aktuelle & nächste Begegnungen):** Anzeige von Spielfluss-Hinweisen (priorisierte Partien) und kompakter Tabelle.
  - **Slide 3 (Zuletzt beendete Matches):** Direkte ELO-Veränderungen der Ranglisten-Matches live einsehbar.
  - **Slide 4 (Turnierfortschritt & Bestleistungen):** Prozentuale Fortschrittsbalken getrennt nach Phasen (Gespielt / Offen) sowie aktuelle Bestleistungen.

## Statistik & Spieler

- **Reiner Statistik-Bereich:** Keine störenden Steuerungsknöpfe (Turnierdetails / Etappe beenden) mehr im Statistik-Menü.
- **Einheitliche Farbpalette:** Große Hero-Kacheln in Statistik und Spielerprofilen nutzen dieselbe elegante Farbpalette wie die Spielzentrale auf dem Dashboard.
- **Jahresrückblick:** Die erste Rangliste wird nun automatisch ausgewählt, wenn mindestens eine Rangliste vorhanden ist.
- **Strukturierte Bestleistungen:** 180er, 170er-Finishes, Shortlegs (9–18 Darts) und High Finishes (100–170) werden übersichtlich gruppiert und mit Häufigkeitszählern dargestellt statt als unendliche Einzelliste.
- **Ranglisten-Tiers:** Wenn das Auf-/Abstiegssystem deaktiviert ist, werden Tier-Chips im Spielerprofil konsequent ausgeblendet.
- **Ranglisten-Änderungen am Turnierende:** Animierte Übersicht der Top-3-Gewinner, Bottom-3-Verlierer und aller Tier-Auf- und Abstiege unter dem Podium.

## Turnierformfinder & Werkzeuge

- **Spieldistanz fixieren:** Option zum Fixieren des Satz-/Leg-Formats (z. B. Best of 3 beibehalten) verhindert ungewolltes Downgrade auf Best of 1.
- **Manuelle Anzahl Weiterkommender:** Beliebige Zielgrößen für die KO-Phase (z. B. Top 6 bei 12 Teilnehmern mit Freilosen für Gruppensieger) frei konfigurierbar.
- **Präzise Zeitberechnung:** Korrektur der Runden- und Dauerberechnung bei doppelter Gruppenphase („2× Jeder gegen jeden").
- **Werkzeuge-Bereich:** Kachel „Passende Turnierform" im einheitlichen Kachel-Design (Govee/Dev-Tools) wiederhergestellt mit direkter Navigation in den Planer.

# Dart Turnier 0.2.1

Änderungen seit Version 0.2.0. Der Build trägt die interne Buildnummer 26
(Release-Tag `v0.2.1+26`).

## Turnierbetrieb – Dashboard-Umbau

- **Neue Dashboard-Ansicht:** Boards, Spiele und Statusübersicht sind direkt
  sichtbar – keine separaten Tabs mehr nötig.
- **Spielfluss-Hinweise:** Das Dashboard warnt automatisch, wenn ein Spieler
  deutlich mehr offene Partien hat als andere, damit priorisiert werden kann.
- **Fehler-Banner:** Speicherfehler werden als roter Banner oben angezeigt
  mit einem „Speichern erneut versuchen"-Button.
- **Aufgeräumte Navigation:** Menüpunkte „Boards & Spiele" und die veralteten
  Ansichten `overview`/`playOrder` wurden entfernt.

## 2-Monitor-Modus (TV-Info-Tafel)

- **Neue eigenständige `TournamentSecondScreenView`:** Turnieruhr, Tabellen,
  Gruppen-Spiele und Spielfluss-Hinweise auf einem separaten TV-Bildschirm.
- **Dynamische Slideshow:** Final-Vorschau, Gruppenübersicht und neueste
  Ergebnisse mit ELO-Auswirkung wechseln automatisch durch.
- **Vollständig responsiv:** Kein Overflow bei 200 % Schrift oder kleinen
  Displays – alle Titel und Badges sind Flex-sicher.
- In der mobilen Ansicht deaktivierbar; alle Infos bleiben im Dashboard sichtbar.

## Turnieruhr

- Die Uhr startet automatisch beim Turnierstart.
- **Pause/Resume-Button** im laufenden Betrieb direkt im Timing-Panel.
- Pausiert-Status visuell erkennbar (orange).
- Timer-Aktualisierung jede Sekunde (statt alle 15 Sekunden).
- Turnierdauer in der Turnierübersicht einsehbar für nachträgliche Auswertung
  (Dauer pro Match, Anzahl der Matches).

## Spieler-Umbenennen

- Spieler umbenennen aktualisiert jetzt korrekt alle Etappen, Gruppen und
  Matches (statt zuvor nur das Player-Objekt).

## Tabellen

- Gruppen- und Beste-N-Tabellen zeigen eine sichtbare horizontale Scrollbar.
- Kompaktere Spaltenabstände (`columnSpacing: 16`, `horizontalMargin: 12`)
  für mobile Nutzung.

## Spielreihenfolge

- Aktionsbuttons umbrechen jetzt korrekt auf kleinen Displays (Wrap statt Row).
- Die Ansicht wandert in den Bereich „Ergebnisse" (kein eigener Menüpunkt mehr).

## Betreiberkonto / Cloud-Backup

- **Registrieren-Funktion** im Anmeldedialog ergänzt (Toggle Login ↔ Registrieren).
- **Passwort vergessen:** E-Mail-Feld und Reset-Link-Versand direkt im Dialog.
- Rückmeldungen: „Konto erstellt. Bitte E-Mail-Bestätigung prüfen." /
  „Betreiberkonto verbunden."

## Backup-Export

- Ranglisten, Statistiken, Spieler und Turniere sind jetzt einzeln oder
  gesamt sicherbar und importierbar.

## Ranglisten & Jahresrückblick

- Alle Spieler in den Leaderboard-Karten sind anklickbar und öffnen das Spielerprofil.
- „Profil öffnen"-Button im Jahresrückblick entfernt (war redundant).
- Kategorien im Jahresrückblick sind visuell besser von Spielerlisten abgesetzt.
- Neuer Auswahlpunkt „Gesamter Zeitraum" zeigt Jahre statt Monate.
- Rangliste: Spieler anklickbar mit aufklappbarem Turnierverlauf
  (Turnier → ±Wertung → einzelne Spiele und deren Einfluss).

## Spielerliste

- Suchfeld in der Spielerliste ergänzt.

## Turnierübersicht

- **Sortierung einstellbar:** Turnierdatum (Standard), letzte Änderung, alphabetisch.
- Sortierung bleibt nach Ergebniseintrag erhalten (kein ungewolltes Hochrutschen).

## Turnierform-Planer

- **Neue Turnierform:** „Gruppen: Jeder gegen jeden (zweimal)"
  (`groups:double_round_robin`).
- Standard-aktivierte Modi überarbeitet: Round Robin, Doppel-RR und Limited RR
  sind aktiv; Mini-KO-Varianten wurden aus den Defaults entfernt.
- **Neue Einstellung „Gewünschte letzte Etappe":** Standard ist Einfaches KO,
  wählbar sind: Egal, Einfaches KO, Doppel-KO, Triple-KO, Kratzer, Jeder gegen jeden.
- Der Algorithmus berücksichtigt die gewünschte letzte Etappe.
- Vorschlagstitel zeigen jetzt Gruppengrößen:
  z.B. „2 Gruppen à 4 Spieler (Jeder gegen jeden)" statt „2 × Jeder gegen jeden".

## Text-Korrekturen

- „menue" → „Menü", „hinzugefuegt" → „hinzugefügt".
- „Spielerstatistik" klar von „Ranglisten-Statistik" abgegrenzt.

## Technische Qualität

- Veraltete Enum-Werte (`overview`, `playOrder`, `orderOfPlay`) aus
  `StageViewMode` entfernt.
- `SportSectionNavigation`: sicheres `firstOrNull`-Lookup (kein Bad-state-Crash).
- Unused imports und Felder entfernt.
- `flutter analyze`: 0 Fehler, 0 Warnungen.
- Alle verbindlichen Tests grün: Matrix-Simulation, Adaptive Layout,
  Responsive Pages, Director, Views Overhaul.
# 4.3.4+157

- **Kalender**: Woche und Monat am festgelegten Tag sind als Wiederholung
  verfügbar. Die Homepage-Read-Model-Kalenderobjekte liefern für
  einmalige, wöchentliche, monatliche und jährliche Termine vollständig
  schema-konforme Felder.
- **Weiterkommen und Gruppenzuweisung**: Platzierungsspiele werden in laufenden
  Turnieren verlässlich gespeichert. Die manuelle Zuweisung gilt unmittelbar
  nach bestätigtem Übernehmen als abgeschlossen.
- **Stechen und Kratzer**: Aktive Entscheidungsspiele werden ohne veraltete
  Tätigkeitsmeldungen angezeigt. Kratzer-Sonderregeln können direkt nach der
  Turniererstellung gespeichert werden. Bei neuen Gruppenturnieren ist die
  Stechoption standardmäßig aktiviert.
- **Datenabgleich und Turnierübersicht**: Ranglisten werden kompakt
  gegenübergestellt. Abgeschlossene Turniere zeigen ihre gespeicherten
  Minuten-pro-Leg- und Board-Leerstand-Werte.
# 5.1.4+181

- **Sportliche Wertung**: Mehrpersonen-Gleichstände werden über eine direkte
  Mini-Tabelle aus Matchpunkten, Leg-Differenz und gewonnenen Legs
  aufgeklöst. Gruppenübergreifende Vergleiche normalisieren numerische
  Tie-Breaker pro gewerteter Partie.
- **Elo und Standardwerte**: Elo ist in den verfügbaren Standard-Tie-Breakern
  enthalten und wird nur bei vorhandenem Turnier-Elo-Snapshot verwendet.
- **Swiss-Freilose**: Buchholz und Median-Buchholz behandeln Freilose mit
  einem virtuellen Gegner, dessen Wert die eigenen Turnierpunkte abzüglich
  der Freilospunkte sind.
- **Nachvollziehbare Entscheidungen**: Tabellen und Zweitmonitor zeigen
  aktive Tie-Breaker-Werte und nennen das entscheidende Kriterium. Gleiche
  sportliche Platzierungen bleiben als Gleichstand sichtbar.
- **Teilnehmerrückzüge**: Vor einem rückwirkenden Rückzug werden betroffene
  Folgephasen, bestehende Paarungen und zurückgesetzte Ergebnisse/gestartete
  Partien angezeigt. Die Wiederherstellung bewahrt originalen Matchzustand
  und Annulationsdaten.
# 5.4.2+199

- **Live-Turniere:** Öffentliche Veröffentlichungen laufen nach mehr als zwei
  Stunden ohne Ergebnis ein; ein aktives Turnier wird beim Ende oder beim
  Schließen automatisch widerrufen. Mehrere gleichzeitig veröffentlichte
  Turniere werden verhindert.
- **Phasensimulation:** Austiege sind mit 0,5 % je Begegnung vorbelegt und
  können als Rückzug oder Disqualifikation simuliert werden. Produktions- und
  Simulatorpfad verwenden dieselbe Withdrawal-/Outcome-Logik.
- **Ergebnisarten:** Walkover, Aufgabe, Disqualifikation, gemeinsames Stechen,
  Abbruch und Annullierung sind in Wettbewerbswertung, Statistiken, Elo und
  Bestleistungen nachvollziehbar getrennt.
- **Swiss:** Die Dokumentation stimmt die Rundenzahl mit `SwissEngine.maximumRounds`
  überein. Gerade Felder erlauben N−1, ungerade Felder N Runden.
- **Betrieb:** Die technische Dokumentation beschreibt den zentralen Ein-
  Gerätebetrieb ausdrücklich. Vollständiges serverseitiges Compare-and-Swap
  über JSON- und SQLite-Mehrgeräteänderungen bleibt offen.
