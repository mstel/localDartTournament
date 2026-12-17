# Release- und Plattformprüfungen

Stand: 2026-12-17. Der CI-Einstieg für App-Releases ist
`.github/workflows/ci.yml`.

## Automatisierte Prüfungen

- CI führt `flutter analyze` ohne tolerierte Lints aus.
- CI führt die Testdateien in Batches aus; nur
  `live_tournament_test.dart` und `tournament_mobile_focus_test.dart` sind
  derzeit ausgenommen.
- Lokal verbindlicher Turnier-Entwicklungstest:
  `flutter analyze` und
  `flutter test test\tournament_simulation_matrix_test.dart`.
- Bei UI-Änderungen zusätzlich:
  `flutter test test\adaptive_layout_test.dart test\responsive_pages_test.dart`
  sowie passende Widget-Tests.
- Turnierseiten zeigen den aktuellen lokalen Synchronisations- oder
  Konfliktstatus an; Konflikthinweise sind als Live-Region ausgezeichnet.
- CI baut Android APK, Windows x64 sowie Linux x64 und ARM64. Linux-Releases
  prüfen zusätzlich die ELF-Architektur der erzeugten Binärdateien.

## Speicherstände

Der Turnier-JSON-Speicher steht auf Schema 60; die Versionschronik und die
Altbestandsbehandlung sind in
[`tournament_storage_schema.md`](tournament_storage_schema.md) dokumentiert.
Die lokale SQLite-Datenbank steht auf Version 5. Backupprüfung validiert
Turnier-JSON, Geräteeinstellungen und SQLite-Konsistenz sowie vorhandene
Migrationen auf isolierten Kopien.
Das versionierte Dateiinventar samt Grenzen steht in
[`backup_manifest.md`](backup_manifest.md).

## Manuelle Abnahme

CI-Builds belegen Kompilierbarkeit, nicht die Installation oder ein Upgrade auf
realen Geräten. Vor einer Veröffentlichung bleiben Geräteinstallation,
Upgrade mit echten Altständen und Wiederherstellung einer konkreten Sicherung
manuell abzunehmen. Hardwareabhängige Prüfungen werden hier nicht als CI-Erfolg
ausgegeben.

## Letzter abgeschlossener Release-Stand: v5.2.0+186

Am 2026-12-17 liefen Flutter 3.44.4 / Dart 3.12.2, `flutter analyze`, die
vollständige Testsuite (1.861 Tests), die Turnier-Simulationsmatrix und die
responsive Tests erfolgreich. Der Windows-x64-Release-Build wurde lokal
erstellt. Für Android ist hier kein Android SDK installiert; Linux-Builds
benötigen einen Linux-Runner. Diese Plattformartefakte sowie die
Installations-/Upgradeprüfung auf realen Geräten bleiben Aufgaben der
Release-Pipeline bzw. manuellen Geräteabnahme.
