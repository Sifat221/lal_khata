import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/services.dart';

import 'text_share.dart';

class _WebTextShareGateway implements TextShareGateway {
  @override
  Future<TextShareResult> shareText(String text) async {
    final navigator = globalContext.getProperty<JSObject?>('navigator'.toJS);
    final hasShare =
        navigator != null &&
        navigator.hasProperty('share'.toJS).toDart &&
        navigator.getProperty<JSAny?>('share'.toJS) != null;

    if (hasShare) {
      try {
        final payload = JSObject()..setProperty('text'.toJS, text.toJS);
        final promise = navigator.callMethod<JSPromise<JSAny?>>(
          'share'.toJS,
          payload,
        );
        await promise.toDart;
        return TextShareResult.shared;
      } catch (err) {
        // User dismissing the Web Share sheet rejects with AbortError.
        if (err.toString().contains('AbortError')) {
          return TextShareResult.cancelled;
        }
        // Any other Web Share restriction falls back cleanly to clipboard copy.
      }
    }

    await Clipboard.setData(ClipboardData(text: text));
    return TextShareResult.copiedToClipboard;
  }
}

TextShareGateway createPlatformTextShareGateway() => _WebTextShareGateway();
