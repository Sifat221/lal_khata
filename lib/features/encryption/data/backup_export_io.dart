import 'package:flutter/services.dart';

import 'backup_export.dart';

class _MobileBackupExporter implements BackupExporter {
  static const MethodChannel _channel = MethodChannel(
    'com.lal_khata/backup_export',
  );

  @override
  Future<void> exportJson({
    required String fileName,
    required String jsonContent,
  }) async {
    try {
      await _channel.invokeMethod<void>('shareBackupJson', {
        'fileName': fileName,
        'jsonContent': jsonContent,
      });
    } on MissingPluginException {
      // Fallback on platforms without native share channel (e.g. desktop tests):
      // copy backup JSON to clipboard so the user never loses export capability.
      await Clipboard.setData(ClipboardData(text: jsonContent));
    }
  }
}

BackupExporter createPlatformBackupExporter() => _MobileBackupExporter();
