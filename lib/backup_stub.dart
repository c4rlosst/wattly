/// Saving and loading backup files needs the browser; elsewhere it isn't offered.
bool get backupSupported => false;

enum BackupSave { shared, downloaded, cancelled }

Future<BackupSave> saveBackupFile(String name, String text) async =>
    BackupSave.cancelled;

Future<String?> pickBackupFile() async => null;
