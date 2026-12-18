enum BackupUserSettingsChange {
  cloudMissing,
  localMissing,
  unchanged,
  different,
}

class BackupUserSettingsComparison {
  const BackupUserSettingsComparison({
    required this.change,
    required this.localHash,
    required this.cloudHash,
  });

  final BackupUserSettingsChange change;
  final String? localHash;
  final String? cloudHash;

  bool get localDiffersFromCloud => localHash != null && localHash != cloudHash;

  factory BackupUserSettingsComparison.compare({
    required String? localHash,
    required String? cloudHash,
    required bool cloudAvailable,
  }) {
    final change = !cloudAvailable || cloudHash == null
        ? BackupUserSettingsChange.cloudMissing
        : localHash == null
        ? BackupUserSettingsChange.localMissing
        : localHash == cloudHash
        ? BackupUserSettingsChange.unchanged
        : BackupUserSettingsChange.different;
    return BackupUserSettingsComparison(
      change: change,
      localHash: localHash,
      cloudHash: cloudHash,
    );
  }
}
