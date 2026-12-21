# Desktop- und iOS-Veröffentlichungen

Der Workflow `.github/workflows/ci.yml` prüft Analyse und vollständige Tests
sowie Desktop-Builds für Windows 2022 x64, Ubuntu 22.04 x64 und Ubuntu
22.04 ARM64. Ein Tag `vX.Y.Z+N`, der exakt zur `version` in `pubspec.yaml`
passt, erzeugt versionsgekennzeichnete Desktop-Pakete samt
`data/update-manifest.json` und ein signiertes Android-APK. Der GitHub-Release
wird erst veröffentlicht, wenn Analyse, Tests und alle Plattform-Builds
erfolgreich waren.

Ein Release enthält die Windows-x64-, Linux-x64- und Linux-ARM64-Pakete, ein
signiertes Android-APK sowie eine `SHA256SUMS`-Datei zur Integritätsprüfung.
Das Windows-Paket ist ein ZIP-Bundle, kein MSI- oder Setup-Installer. Der
integrierte Updater installiert es in einem separaten, versionierten Verzeichnis
und aktiviert es erst nach erfolgreichem App-Start.
Android-Signatur und Neuinstallation sind in
[`android-releases.md`](android-releases.md) beschrieben.
Release-Builds verbinden sich mit dem eigenen Supabase-Projekt und verwenden
die Actions-Variable `SUPABASE_PUBLISHABLE_KEY`.
macOS und iOS benötigen zusätzlich eigene Signierungs- und
Provisionierungskonfiguration. Zertifikate, Profile und Zugangsdaten gehören
ausschließlich in eine geschützte Release-Umgebung und niemals ins Repository.

CI-Builds belegen Kompilierbarkeit und automatisierte Handoff-Tests, nicht die
Installation mit individuellen Bestandsdaten auf realen Geräten. Vor einem
Release ist deshalb zusätzlich das Update in der installierten vorherigen
Stable-Version über **Updates → Nach Updates suchen → Update installieren** zu
prüfen. Ein manuell gestartetes Release-ZIP testet diesen Weg nicht. Version,
Nutzerdaten, vor dem Neustart erstelltes `.dartbackup` und das Verhalten bei
fehlgeschlagener Aktivierung/Fallback sind zu kontrollieren.

Für `v5.5.1+201` wurde dieses Windows-In-App-Upgrade vor der Veröffentlichung
nicht ausgeführt; die Release-Notes dokumentieren diese offene End-to-End-
Prüfung.

macOS und iOS benötigen zusätzlich eigene Signierungs- und
Provisionierungskonfiguration. Zertifikate, Profile und Zugangsdaten gehören
ausschließlich in die geschützte Release-Umgebung und niemals ins Repository.

Technische Plattformreferenzen:
- https://docs.flutter.dev/deployment/ios
- https://docs.flutter.dev/deployment/macos
- https://docs.flutter.dev/platform-integration/linux/setup
