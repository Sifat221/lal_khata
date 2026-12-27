import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'text_share_io.dart'
    if (dart.library.js_interop) 'text_share_web.dart'
    as impl;

enum TextShareResult { shared, copiedToClipboard, cancelled }

/// Shares plain text via Android system share sheet (`ACTION_SEND`) or Web
/// Share API (`navigator.share`) with automatic clipboard fallback.
/// Never stores, persists, or logs the shared text.
abstract interface class TextShareGateway {
  Future<TextShareResult> shareText(String text);
}

final textShareGatewayProvider = Provider<TextShareGateway>(
  (ref) => impl.createPlatformTextShareGateway(),
);
