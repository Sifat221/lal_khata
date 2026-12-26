import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'backup_export.dart';

@JS('Blob')
extension type _JsBlob._(JSObject _) implements JSObject {
  external factory _JsBlob(JSArray<JSString> parts, JSObject options);
}

class _WebBackupExporter implements BackupExporter {
  @override
  Future<void> exportJson({
    required String fileName,
    required String jsonContent,
  }) async {
    final options = JSObject()
      ..setProperty('type'.toJS, 'application/json;charset=utf-8'.toJS);
    final blob = _JsBlob([jsonContent.toJS].toJS, options);
    final urlGlobal = globalContext.getProperty<JSObject>('URL'.toJS);
    final objectUrl = urlGlobal.callMethod<JSString>(
      'createObjectURL'.toJS,
      blob,
    );

    final document = globalContext.getProperty<JSObject>('document'.toJS);
    final anchor = document.callMethod<JSObject>('createElement'.toJS, 'a'.toJS);
    anchor.setProperty('href'.toJS, objectUrl);
    anchor.setProperty('download'.toJS, fileName.toJS);
    anchor.callMethod<JSAny?>('click'.toJS);

    urlGlobal.callMethod<JSAny?>('revokeObjectURL'.toJS, objectUrl);
  }
}

BackupExporter createPlatformBackupExporter() => _WebBackupExporter();
