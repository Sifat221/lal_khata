import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'backup_file_picker.dart';
import 'backup_models.dart';

class _WebBackupFilePicker implements BackupFilePicker {
  @override
  Future<String?> pickJsonFile() async {
    final completer = Completer<String?>();
    final document = globalContext.getProperty<JSObject>('document'.toJS);
    final input = document.callMethod<JSObject>(
      'createElement'.toJS,
      'input'.toJS,
    );
    input.setProperty('type'.toJS, 'file'.toJS);
    input.setProperty('accept'.toJS, '.json,application/json'.toJS);

    void finishOk(String? value) {
      if (!completer.isCompleted) completer.complete(value);
    }

    void finishError(Object error) {
      if (!completer.isCompleted) completer.completeError(error);
    }

    final onChange = (JSAny? _) {
      final files = input.getProperty<JSObject?>('files'.toJS);
      final length =
          (files?.getProperty<JSNumber?>('length'.toJS)?.toDartInt) ?? 0;
      if (files == null || length <= 0) {
        finishOk(null);
        return;
      }
      final file = files.callMethod<JSObject?>('item'.toJS, 0.toJS);
      if (file == null) {
        finishOk(null);
        return;
      }
      final size = file.getProperty<JSNumber?>('size'.toJS)?.toDartInt ?? 0;
      if (size > kMaxBackupBytes) {
        finishError(
          const BackupValidationException(
            BackupValidationErrorCode.fileTooLarge,
            'Selected file exceeds 10 MiB limit',
          ),
        );
        return;
      }
      final promise = file.callMethod<JSPromise<JSString>>('text'.toJS);
      promise.toDart.then(
        (jsText) => finishOk(jsText.toDart),
        onError: (Object err) => finishError(err),
      );
    }.toJS;

    final onCancel = (JSAny? _) {
      finishOk(null);
    }.toJS;

    input.callMethod<JSAny?>('addEventListener'.toJS, 'change'.toJS, onChange);
    input.callMethod<JSAny?>('addEventListener'.toJS, 'cancel'.toJS, onCancel);
    input.callMethod<JSAny?>('click'.toJS);

    return completer.future;
  }
}

BackupFilePicker createPlatformBackupFilePicker() => _WebBackupFilePicker();
