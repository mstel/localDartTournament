# Infrastruktur und Update-Sicherheit

Prüfstand: 20.10.2026. Backup/Wiederherstellung und Speichersperren sind implementiert. Der erste signierte Android-Release über GitHub ist veröffentlicht. Backup und Datenerhalt beim APK-Upgrade wurden im Android-Emulator geprüft; ein physischer Gerätetest steht noch aus. Siehe `android-releases.md`.

## Speichervertrag

- Windows: Turniere und SQLite liegen außerhalb des Installationsordners unter `%APPDATA%/DartTournamentManager`. Bei angemeldetem Supabase-Konto nutzt die App darunter `supabase_accounts/<Konto-ID>/`; ohne angemeldetes Konto ist es der Root-Ordner. Schema-Recovery-Sicherungen müssen direkt neben der tatsächlich geöffneten `tournaments.json` liegen.
- Planungseinstellungen und Geräteidentität liegen im bisherigen Application-Support-Verzeichnis von path_provider. Dieses muss bei Updates ebenfalls erhalten bleiben.
- Mobile/macOS: Turniere und Datenbank verwenden Application Support. Fehler bei der Pfadauflösung werden weitergegeben; es wird kein zufälliger temporärer Ersatzspeicher angelegt.
- Ohne APPDATA wird auf Desktop kein Arbeitsverzeichnis als Ersatz verwendet. Für Linux ist vor Auslieferung ein expliziter XDG-Pfad mit Migration vorhandener Daten erforderlich.
- JSON wird über eine temporäre Datei mit flush und anschließendem rename ersetzt. Turniere, Planung, Geräte, SQLite-Zugriffe und Backups nutzen die gemeinsame Warteschlange `StorageAccess`.
- Vor dem Ersetzen wird der bisherige gültige Stand als `.bak` gesichert. Bei einem Turnier-Schemawechsel bleibt zusätzlich `.vN.bak` erhalten. Beschädigte und unbekannte neuere Formate blockieren Schreibzugriffe.
- SQLite-Migrationen laufen in einer Transaktion. Das belegte Upgrade von Schema 9 auf 10 erstellt vorher mit `VACUUM INTO` eine konsistente Sicherung und erhält Profile, Ranglisten und Zuordnungen. Unbekannte ältere Schemas 1–8 sowie neuere Schemas werden ohne Änderung der Originaldatei abgewiesen; für sie gibt es keine belegte verlustfreie Migration.
- Der App-Bootstrap hält vor dem ersten Datenzugriff eine Betriebssystem-Dateisperre auf `app.lock`. Eine zweite Instanz wird blockiert; bei Prozessende wird die Sperre freigegeben. Die Lockdatei darf nicht manuell gelöscht werden.

## Datensicherung in der App

Unter **Einstellungen → Datensicherung** stehen Export und Wiederherstellung bereit. Das versionierte `.dartbackup`-Format enthält die produktiven lokalen Speicher einschließlich Turnier-Papierkorb mit Prüfsummen; SQLite wird beim Export über `VACUUM INTO` konsistent kopiert. Cloud-Anmeldetokens und entfernte Cloud-Daten sind ausdrücklich nicht Bestandteil des Backups. Gerätekopplungen sind enthalten, die Datei ist nicht verschlüsselt.

Vor dem Import werden Prüfsummen, Dateinamen, Versionen und die Lesbarkeit der Inhalte geprüft. SQLite-Migrationen werden dabei nur an einer temporären Kopie getestet. Eine Vorschau und Bestätigung gehen der vollständigen Ersetzung voraus; fehlende Bereiche werden zurückgesetzt. Der aktuelle Stand wird vorher als `backups/before_restore_*.dartbackup` gesichert. Ein Journal sichert das Zurückrollen bei Fehlern und beim nächsten Start nach einem unterbrochenen Import. Erst nach dem Ersetzen aller Dateien wird der Abschluss atomar markiert.

Nach erfolgreicher Wiederherstellung blockiert die App weitere Zugriffe und verlangt einen Neustart. Dadurch können alte Controller den importierten Stand nicht überschreiben. Normale Sicherungen werden nie ohne Nutzerentscheidung zurückgespielt; nur eine unvollständige Importtransaktion wird automatisch zurückgerollt.

Das Dateiauswahl-Modul verwendet native Dialoge. Die Verifikation erfolgte für Windows; vor Releases auf anderen Plattformen sind die Dialogfunktionen und Speicherpfade gesondert zu prüfen. Größenlimit des Archivs: 128 MB. Lokale automatische Sicherungen ersetzen kein Backup auf einem anderen Datenträger.

## Architektur

Bootstrap, Feature-Ordner, Domain-Engines und Persistenz sind getrennt angelegt. Die Übergangs-Library `tournament_workspace.dart` koppelt jedoch weiterhin UI und Laufzeit über Parts. Die produktive Runtime sollte als Application-Service extrahiert werden; der Entwicklungstester muss weiterhin dieselbe Engine verwenden. Dieser Refactor ist keine Voraussetzung für den reinen Austausch der App-Dateien.

## Desktop-Updates und Schema-Kompatibilität

- Windows-Releases werden als ZIP-Bundle (`dart-turnier-windows-x64.zip`), nicht als klassischer Installer, veröffentlicht. Der Updater prüft Größe und SHA-256, entpackt in `%APPDATA%` unter `desktop_updates`, validiert Manifest und Programmdateien und erstellt vor dem Neustart ein `.dartbackup`.
- Beim Windows-Neustart wartet ein eigener PowerShell-Prozess auf das Ende der bisherigen App. Verbleibende Instanzen werden PID-genau beendet; der den Update-Helfer startende Prozess wird zuletzt behandelt. Der Helfer wartet auf das bestätigte Prozessende und die Freigabe von `app.lock`, startet dann das neue Bundle mit Aktivierungs-ID und wartet auf dessen `active.json`-Bestätigung. Die neue App bestätigt die Aktivierung direkt nach der Datensperre und vor der Wiederherstellung von Sicherungen, damit langsame Startvorgänge nicht in die Aktivierungsfrist laufen. `restart.log` enthält Beendigungsfehler samt HRESULT; Benutzerdateien werden nicht ersetzt oder gelöscht.
- Ein echter In-App-Upgrade-Test startet in der installierten vorherigen Stable-Version: **Updates → Nach Updates suchen → Update installieren**. Das ZIP manuell herunterzuladen oder zu starten prüft nicht den integrierten Updatepfad. Danach sind neue Version, vorhandene Nutzerdaten und die angelegte Sicherung `before_update_*.dartbackup` zu prüfen; bei einer nicht bestätigten Aktivierung muss die ursprüngliche App verfügbar bleiben.
- Für `v5.5.1+201` wurde dieser In-App-Ablauf von `v5.5.0+200` vor der Veröffentlichung nicht ausgeführt. Die Release-CI und automatisierten Handoff-Tests bestanden; ein realer Übergang mit Bestandsdaten ist damit nicht belegt. Ein Test nach Veröffentlichung ist eine nachträgliche Prüfung, keine Vorabnahme.
- Release `v1.0.4+4` verwendet SQLite-Schema 10 und Turnier-JSON-Schema 23. Das Upgrade von SQLite 9 auf 10 fügt `custom_order` innerhalb einer Transaktion hinzu, behält Profile, Ranglisten und Zuordnungen und legt vorher eine `.v9.*.bak`-Kopie an.
- `v1.0.3+3` schrieb Turnier-JSON-Schema 24; `v1.0.4+4` setzte nur die akzeptierte Versionsgrenze auf 23 zurück, ohne eine Datenmigration. Schema 24 wird im Kandidaten nur als belegte v22-Struktur akzeptiert, wenn `tournaments.json.v22.bak` existiert, selbst Schema 22 ausweist und sich nach Ignorieren ausschließlich von `schemaVersion` semantisch exakt gleicht. Die Prüfung ändert weder Original noch Sicherung; ohne passenden Beleg wird die Originaldatei unverändert abgewiesen.
- `planning_settings.json` ist ein unabhängiger Speicher: Leser und Tests belegen Schema 1 bis 3, geschrieben wird Schema 3. Unbekannte oder fehlerhafte Formate werden mit Versionsdiagnose abgewiesen und nicht überschrieben. Ohne konkrete Beispieldatei ist keine weitergehende Settings-Migration belegt.
- App-Version und SQLite-/JSON-Speicherversion bleiben getrennte Nummern. Ein Build aus `main` darf kein veröffentlichtes neueres Speicherschema abweisen; jede künftige Schemaänderung braucht eine gezielte Migration sowie einen Upgrade-Test mit repräsentativen Bestandsdaten.

## Verifikation

Die automatischen Tests decken die Wiederherstellung der produktiven Speicher einschließlich Matchergebnissen und Papierkorb, Vorschau/Abbruch/Bestätigung, Versions- und Prüfsummenfehler, fehlerhafte Datenbanken, fehlende Bereiche, Fehler nach dem ersten Dateitausch, unterbrochene und abgeschlossene Transaktionen sowie konkurrierende Zugriffe ab. Zusätzlich werden Schema-24-Lesen/Schreiben mit Erhalt von `countsForRanking` nur bei passender v22-Sicherung, die v9→v10-Migration mit erhaltenen Spieler-/Ranglisten-Datensätzen, die unveränderte Ablehnung unbekannter SQLite-Schemas, Settings-Schemas 1–3 und der Windows-PowerShell-Handoff für Aktivierungsbestätigung, gemeldeten Startfehler und Fallback geprüft. Ein echter Installer-/Upgrade-Lauf mit den Nutzerdaten eines Zielgeräts ist weiterhin separat zu prüfen.
