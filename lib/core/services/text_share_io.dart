import 'package:flutter/services.dart';

import 'text_share.dart';

class _MobileTextShareGateway implements TextShareGateway {
  static const MethodChannel _channel = MethodChannel(
    'com.lal_khata/text_share',
  );

  @override
  Future<TextShareResult> shareText(String text) async {
    try {
      await _channel.invokeMethod<bool>('shareText', {'text': text});
      return TextShareResult.shared;
    } on MissingPluginException {
      await Clipboard.setData(ClipboardData(text: text));
      return TextShareResult.copiedToClipboard;
    } on PlatformException {
      await Clipboard.setData(ClipboardData(text: text));
      return TextShareResult.copiedToClipboard;
    }
  }
}

TextShareGateway createPlatformTextShareGateway() =>
    _MobileTextShareGateway();
