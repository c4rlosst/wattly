import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('wattlyBackupSave')
external JSPromise<JSString> _save(JSString name, JSString text);

@JS('wattlyBackupPick')
external JSPromise<JSString?> _pick();

bool get backupSupported => globalContext.has('wattlyBackupSave');

enum BackupSave { shared, downloaded, cancelled }

/// Hands the backup to the phone: the share sheet (choose Save to Files) or a
/// download. Must be called straight from a tap so the browser allows it.
Future<BackupSave> saveBackupFile(String name, String text) async {
  final result = (await _save(name.toJS, text.toJS).toDart).toDart;
  return switch (result) {
    'shared' => BackupSave.shared,
    'downloaded' => BackupSave.downloaded,
    _ => BackupSave.cancelled,
  };
}

/// Lets the student pick a backup file; returns its text, or null if they
/// backed out.
Future<String?> pickBackupFile() async => (await _pick().toDart)?.toDart;
