# Supabase-Synchronisierung

Jedes Supabase-Konto erhält einen getrennten privaten Komplett-Datenstand.
Spielerprofile selbst benötigen keine Supabase-Konten. Änderungen werden lokal
gespeichert. Cloud-Downloads und vollständige Uploads laufen nur, wenn du in
**Einstellungen → Daten** auf **Jetzt abgleichen**, **Lokalen Stand hochladen**
oder **Cloud-Datenstand laden** drückst. Beim App-Start, beim Fortsetzen, nach
Anmeldung und nach lokalen Änderungen findet kein Cloud-Abgleich statt. So
bleibt der Supabase-Datenverkehr unter deiner Kontrolle. Laptop und Handy
verwenden denselben Datenstand, wenn du auf beiden Geräten mit demselben
Supabase-Konto angemeldet bist und den Abgleich manuell startest. Andere Konten
erhalten eigene lokale und Cloud-Daten.

Wenn beide Geräte offline oder gleichzeitig Änderungen vorgenommen haben,
ersetzt die App keinen der beiden Stände automatisch. In **Einstellungen →
Daten** kann dann bewusst der lokale Stand hochgeladen oder der Cloud-Stand
geladen werden. **Jetzt abgleichen** prüft auf Konflikte; bei gleichzeitig
geänderten Ständen entscheidest du anschließend, welcher vollständige Snapshot
übernommen werden soll. Das ist keine Zusammenführung einzelner Turniere oder
Spieler. Ein Upload beim Schließen der App wird nicht versucht, da das
Betriebssystem Netzwerkzugriffe beim Beenden nicht zuverlässig abwartet.

## Projekt einrichten

1. Im eigenen Supabase-Projekt unter **SQL Editor** den Inhalt von
   [`fresh_sync_schema.sql`](../supabase/fresh_sync_schema.sql) ausführen.
2. Danach die Migration
   [`202611240001_workspace_sync_head_cas.sql`](../supabase/migrations/202611240001_workspace_sync_head_cas.sql)
   ausführen. Bestehende Installationen führen nur diese Migration aus; sie
   ändert weder lokale Daten noch vorhandene Backup-Objekte.

Dieses Fresh-Setup wird manuell im SQL Editor eingerichtet und nicht über die
gesamte historische `supabase/migrations`-Kette verwaltet. `supabase db push`
kann daher ältere, für das frühere Community-Schema bestimmte Migrationen als
ausstehend anbieten. Diese nicht ungeprüft auf das Fresh-Projekt anwenden.

3. Für öffentliche Live-Turniere außerdem die Migration
   [`202611250001_live_publications.sql`](../supabase/migrations/202611250001_live_publications.sql)
   ausführen. Sie richtet eine RLS-geschützte Veröffentlichungstabelle, eng
   begrenzte Publish-/Read-/Revoke-RPCs und eine fünfminütige Bereinigung
   abgelaufener Veröffentlichungen ein. Neue Live-Daten liegen nicht mehr im
   öffentlichen Storage-Bucket.
4. Unter **Authentication → Users** ein Betreiberkonto anlegen und die
   E-Mail-Adresse bestätigen.
5. Beim Flutter-Start die URL und den Publishable Key des eigenen Projekts
   übergeben. Der Key ist ein öffentlicher Client-Key und darf nicht mit einem
   Secret-/Service-Role-Key verwechselt werden:

```powershell
flutter run `
  --dart-define="SUPABASE_URL=https://<projekt-ref>.supabase.co" `
  --dart-define="SUPABASE_PUBLISHABLE_KEY=<PUBLISHABLE_KEY_DES_PROJEKTS>"
```

Die Zugangsdaten im App-Build müssen zum eigenen Supabase-Projekt gehören.
Der GitHub-Actions-Releaseworkflow baut die App für das konfigurierte
Supabase-Projekt und verwendet dafür die Repository-Variable
`SUPABASE_PUBLISHABLE_KEY`. Eine heruntergeladene EXE lässt sich nicht nachträglich
auf ein anderes Supabase-Projekt umstellen; dafür muss sie mit dessen URL und
Publishable Key neu gebaut werden. Ein Service-Role-Key gehört niemals in einen
App-Build.

Ein weiterer Windows-PC benötigt weder Flutter noch einen eigenen Build: Die
EXE kann sich über das Internet mit genau dem Supabase-Projekt verbinden, für
das sie gebaut wurde. Dafür muss dort ein Betreiberkonto unter
**Authentication → Users** manuell angelegt und bestätigt sein; angemeldet wird
sich mit dessen E-Mail-Adresse und Passwort, nicht mit dem Passwort für das
Supabase-Dashboard oder einem API-Key. Die Synchronisierung funktioniert erst, wenn das Basisschema samt
Storage-Regeln und die CAS-Migration im selben Projekt eingerichtet sind. Vor
dem ersten Abgleich mit dieser Version alle Geräte auf den neuen Stand
aktualisieren. Der Server führt eine monoton steigende Revision und nimmt einen
Manifestwechsel nur an, wenn die erwartete Revision noch aktuell ist. Bei
gleichzeitigen Änderungen gewinnt kein stiller letzter Upload; das zweite
Gerät muss den Konflikt zuerst auflösen. Ohne ein dort angelegtes Benutzerkonto
gibt es keine Selbstregistrierung über die App.

Die Windows-App schreibt bei jedem Anmeldeversuch ein datensparsames
Diagnoseprotokoll nach
`%APPDATA%\DartTournamentManager\diagnostics\supabase-auth.log`. Über
**Einstellungen → Daten → Supabase-Backup & Synchronisierung → Diagnosedatei
exportieren** kann es an einem frei wählbaren Ort gespeichert werden. Es enthält
App-/Windows-Version, Projekt-Host, Fehlerdetails sowie DNS- und HTTPS-Proben,
aber keine E-Mail-Adresse, Passwörter, API-Keys oder Sitzungstoken. Vor dem
Weitergeben trotzdem den Inhalt prüfen.

Die Backup-Richtlinien beschränken Lesen, Erstellen, Ersetzen und Löschen auf
den Ordner des angemeldeten Betreiberkontos. Es werden keine alten
Community-Tabellen oder Testdaten migriert. Der lokale Export und die
Wiederherstellung verwenden weiterhin die vorhandene Prüfsummen- und
Rollback-Logik. Die Cloud-Sicherung enthält Turniere, lokale Spielerkonten samt
Challonge-Verknüpfungen, Ranglisten, Bestleistungen und Planungseinstellungen.
Ein einzelner CAS-Manifestwechsel umfasst auch die aktive SQLite-Datenbank und
den wiederherstellbaren Turnier-Papierkorb. Ältere Manifestversionen bleiben
lesbar; neue Uploads verwenden Version 3 und sichern den Papierkorb gemeinsam
mit JSON- und SQLite-Dateien.
Beim ersten Start mit dem neuen lokalen SQLite-Schema wird eine vorhandene
alte App-Datenbank vorher als `.bak` gesichert und auf Spieler, Ranglisten und
Challonge-Verknüpfungen reduziert.
