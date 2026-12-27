import 'package:flutter/services.dart';

import 'backup_file_picker.dart';
import 'backup_models.dart';

class _MobileBackupFilePicker implements BackupFilePicker {
  static const MethodChannel _channel = MethodChannel(
    'com.lal_khata/backup_export',
  );

  @override
  Future<String?> pickJsonFile() async {
    try {
      return await _channel.invokeMethod<String>('pickBackupJson', {
        'maxBytes': kMaxBackupBytes,
      });
    } on PlatformException catch (e) {
      if (e.code == 'TOO_LARGE') {
        throw const BackupValidationException(
          BackupValidationErrorCode.fileTooLarge,
          'Selected file exceeds 10 MiB limit',
        );
      }
      rethrow;
    } on MissingPluginException {
      return null;
    }
  }
}

BackupFilePicker createPlatformBackupFilePicker() => _MobileBackupFilePicker();
