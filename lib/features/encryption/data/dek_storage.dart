import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/crypto/khata_crypto.dart';

const String _kDekKeyPrefix = 'lal_khata_e2ee_dek_v2_';
const String _kRememberPrefix = 'lal_khata_e2ee_remember_';

/// Per-device secure cache for the unwrapped 256-bit DEK on mobile platforms.
///
/// Decision #2: On Web, DEK caching is strictly disabled — the key lives in
/// Dart RAM per browser session only.
abstract interface class DekStorage {
  Future<KhataDek?> readDek(String uid);
  Future<void> writeDek(String uid, KhataDek dek);
  Future<void> deleteDek(String uid);
  Future<bool> isRememberOnDevice(String uid);
  Future<void> setRememberOnDevice(String uid, bool enabled);
}

class FlutterSecureDekStorage implements DekStorage {
  FlutterSecureDekStorage({FlutterSecureStorage? storage})
    : _injectedStorage = storage;

  final FlutterSecureStorage? _injectedStorage;
  FlutterSecureStorage? _lazyStorage;

  FlutterSecureStorage get _storage =>
      _injectedStorage ??
      (_lazyStorage ??= const FlutterSecureStorage(
        iOptions: IOSOptions(
          accessibility: KeychainAccessibility.first_unlock_this_device,
          synchronizable: false,
        ),
      ));

  @override
  Future<KhataDek?> readDek(String uid) async {
    if (kIsWeb || uid.isEmpty) return null;
    try {
      final raw = await _storage.read(key: '$_kDekKeyPrefix$uid');
      if (raw == null || raw.isEmpty) return null;
      return KhataDek.fromBase64(raw);
    } on PlatformException {
      // Android Keystore key may be invalidated after screen-lock changes;
      // clear the corrupted slot and let the user unlock with their passphrase.
      await deleteDek(uid);
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeDek(String uid, KhataDek dek) async {
    if (kIsWeb || uid.isEmpty) return;
    try {
      await _storage.write(key: '$_kDekKeyPrefix$uid', value: dek.toBase64());
    } catch (_) {
      // Non-fatal: DEK stays active in memory for the current session.
    }
  }

  @override
  Future<void> deleteDek(String uid) async {
    if (kIsWeb || uid.isEmpty) return;
    try {
      await _storage.delete(key: '$_kDekKeyPrefix$uid');
    } catch (_) {
      // Best-effort cleanup.
    }
  }

  @override
  Future<bool> isRememberOnDevice(String uid) async {
    if (kIsWeb || uid.isEmpty) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool('$_kRememberPrefix$uid') ?? true;
    } catch (_) {
      return true;
    }
  }

  @override
  Future<void> setRememberOnDevice(String uid, bool enabled) async {
    if (kIsWeb || uid.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('$_kRememberPrefix$uid', enabled);
    } catch (_) {}
  }
}

/// In-memory [DekStorage] implementation for unit and widget tests.
class InMemoryDekStorage implements DekStorage {
  final Map<String, String> _deks = {};
  final Map<String, bool> _remember = {};

  bool hasStoredDek(String uid) => _deks.containsKey(uid);

  @override
  Future<KhataDek?> readDek(String uid) async {
    final b64 = _deks[uid];
    if (b64 == null) return null;
    return KhataDek.fromBase64(b64);
  }

  @override
  Future<void> writeDek(String uid, KhataDek dek) async {
    _deks[uid] = dek.toBase64();
  }

  @override
  Future<void> deleteDek(String uid) async {
    _deks.remove(uid);
  }

  @override
  Future<bool> isRememberOnDevice(String uid) async => _remember[uid] ?? true;

  @override
  Future<void> setRememberOnDevice(String uid, bool enabled) async {
    _remember[uid] = enabled;
  }
}
