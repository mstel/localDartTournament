import 'package:dart_tournament_manager/features/backups/data/backup_user_settings_comparison.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reports settings that will be uploaded to a new cloud backup', () {
    final comparison = BackupUserSettingsComparison.compare(
      localHash: 'local',
      cloudHash: null,
      cloudAvailable: false,
    );

    expect(comparison.change, BackupUserSettingsChange.cloudMissing);
    expect(comparison.localDiffersFromCloud, isTrue);
  });

  test('reports unchanged settings without an extra upload', () {
    final comparison = BackupUserSettingsComparison.compare(
      localHash: 'same',
      cloudHash: 'same',
      cloudAvailable: true,
    );

    expect(comparison.change, BackupUserSettingsChange.unchanged);
    expect(comparison.localDiffersFromCloud, isFalse);
  });

  test(
    'reports differing settings and protects a local version from overwrite',
    () {
      final comparison = BackupUserSettingsComparison.compare(
        localHash: 'local',
        cloudHash: 'cloud',
        cloudAvailable: true,
      );

      expect(comparison.change, BackupUserSettingsChange.different);
      expect(comparison.localDiffersFromCloud, isTrue);
    },
  );

  test('reports cloud-only settings for a device without a local copy', () {
    final comparison = BackupUserSettingsComparison.compare(
      localHash: null,
      cloudHash: 'cloud',
      cloudAvailable: true,
    );

    expect(comparison.change, BackupUserSettingsChange.localMissing);
    expect(comparison.localDiffersFromCloud, isFalse);
  });
}
