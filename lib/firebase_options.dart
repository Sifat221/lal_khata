import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

/// Stub Firebase options file.
///
/// Replace this file by running `flutterfire configure` against your own
/// Firebase project. Until then, Lal Khata supports local Firebase Emulators
/// (`--dart-define=USE_EMULATOR=true`) as well as an offline demo preview mode.
class DefaultFirebaseOptions {
  static const String _placeholderKey = 'REPLACE_WITH_FLUTTERFIRE_CONFIGURE';

  /// True once `flutterfire configure` has populated real Firebase credentials.
  static bool get isConfigured {
    try {
      return !currentPlatform.apiKey.startsWith('REPLACE_WITH_');
    } catch (_) {
      return false;
    }
  }

  /// Demo options used when running against the local Firebase Emulator Suite.
  static const FirebaseOptions emulatorOptions = FirebaseOptions(
    apiKey: 'demo-lal-khata-api-key',
    appId: '1:000000000000:android:demolalkhata',
    messagingSenderId: '000000000000',
    projectId: 'demo-lal-khata',
    authDomain: 'demo-lal-khata.firebaseapp.com',
  );

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        return windows;
      case TargetPlatform.fuchsia:
        return android;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyB_FT_bXdATbq0AKkTtpUQUItfYwvW9hDQ',
    appId: '1:586035316896:web:6abb98b26eeb5ffb0a61c5',
    messagingSenderId: '586035316896',
    projectId: 'lal-khata-f8a8a',
    authDomain: 'lal-khata-f8a8a.firebaseapp.com',
    storageBucket: 'lal-khata-f8a8a.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBhT_e204kvdUMdT71BvvG_7PrV2XkoTwQ',
    appId: '1:586035316896:android:0148763524e05b1a0a61c5',
    messagingSenderId: '586035316896',
    projectId: 'lal-khata-f8a8a',
    storageBucket: 'lal-khata-f8a8a.firebasestorage.app',
  );
  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyCbi7afWWQ0ixX9DEXs6DU-qBrSyADeBFI',
    appId: '1:586035316896:ios:fc3e190ee3be958c0a61c5',
    messagingSenderId: '586035316896',
    projectId: 'lal-khata-f8a8a',
    storageBucket: 'lal-khata-f8a8a.firebasestorage.app',
    androidClientId: '586035316896-ktf5iqs3nbb820k6lfj12s8mg3mehb5a.apps.googleusercontent.com',
    iosClientId: '586035316896-ae2h05fvpj6rbnj84b196ainkv0av9c6.apps.googleusercontent.com',
    iosBundleId: 'com.example.lalKhata',
  );
  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: _placeholderKey,
    appId: '1:000000000000:ios:0000000000000000000000',
    messagingSenderId: '000000000000',
    projectId: 'demo-lal-khata',
    iosBundleId: 'com.example.lalKhata',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: _placeholderKey,
    appId: '1:000000000000:web:0000000000000000000000',
    messagingSenderId: '000000000000',
    projectId: 'demo-lal-khata',
  );
}
