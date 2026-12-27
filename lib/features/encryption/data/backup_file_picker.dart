import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'backup_file_picker_io.dart'
    if (dart.library.js_interop) 'backup_file_picker_web.dart'
    as impl;

/// Picks a local UTF-8 `.json` backup file on Android (SAF `ACTION_OPEN_DOCUMENT`)
/// or Web (`<input type="file">`). Returns `null` if the user cancels.
abstract interface class BackupFilePicker {
  Future<String?> pickJsonFile();
}

final backupFilePickerProvider = Provider<BackupFilePicker>(
  (ref) => impl.createPlatformBackupFilePicker(),
);
