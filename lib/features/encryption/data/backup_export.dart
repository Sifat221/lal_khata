import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'backup_export_io.dart'
    if (dart.library.js_interop) 'backup_export_web.dart'
    as impl;

/// Exports an optional plaintext JSON backup of a user's ledger before v1->v2
/// encryption migration (Android share sheet; Web downloaded `.json` file).
abstract interface class BackupExporter {
  Future<void> exportJson({
    required String fileName,
    required String jsonContent,
  });
}

final backupExporterProvider = Provider<BackupExporter>(
  (ref) => impl.createPlatformBackupExporter(),
);
