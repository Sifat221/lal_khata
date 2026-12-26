import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show immutable;

import 'recovery_code.dart';

/// Current encrypted Firestore document schema version.
const int kSchemaVersionV2 = 2;

/// Packed binary envelope header byte (`[0x02 || 12B nonce || ct || 16B tag]`).
const int kEnvelopeFormatVersion = 0x02;

const int kDekLengthBytes = 32;
const int kNonceLengthBytes = 12;
const int kGcmTagLengthBytes = 16;
const int kMinSaltLengthBytes = 16;

const String kKdfIdPbkdf2Sha256 = 'pbkdf2-sha256';
const int kMinPbkdf2Iterations = 600000;
const int kDefaultPbkdf2Iterations = 600000;

const int kMinCiphertextBase64Length = 44;
const int kMaxCiphertextBase64Length = 8192;

sealed class KhataCryptoException implements Exception {
  const KhataCryptoException(this.message);
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// Thrown when GCM authentication fails (wrong passphrase/key, tampered bytes,
/// or AAD mismatch from a swapped document/user/collection).
final class CryptoAuthenticationException extends KhataCryptoException {
  const CryptoAuthenticationException([
    super.message = 'Authentication failed',
  ]);
}

/// Thrown when stored KDF metadata violates built-in minimum security bounds
/// (wrong KDF id, iterations < 600,000, or salt < 128 bits).
final class WeakKdfParametersException extends KhataCryptoException {
  const WeakKdfParametersException(super.message);
}

/// Thrown when an encrypted envelope is not valid base64, too short, or has an
/// unknown format byte.
final class MalformedEnvelopeException extends KhataCryptoException {
  const MalformedEnvelopeException(super.message);
}

/// Non-secret key-wrapping metadata stored at `users/{uid}.e2ee`.
@immutable
class E2eeKeyEnvelope {
  const E2eeKeyEnvelope({
    this.keyVersion = 1,
    required this.kdf,
    required this.iterations,
    required this.passSalt,
    required this.wrappedDekPass,
    required this.recSalt,
    required this.wrappedDekRec,
  });

  final int keyVersion;
  final String kdf;
  final int iterations;
  final String passSalt;
  final String wrappedDekPass;
  final String recSalt;
  final String wrappedDekRec;

  Map<String, dynamic> toMap() => {
    'keyVersion': keyVersion,
    'kdf': kdf,
    'kdfParams': {'iterations': iterations},
    'passSalt': passSalt,
    'wrappedDekPass': wrappedDekPass,
    'recSalt': recSalt,
    'wrappedDekRec': wrappedDekRec,
  };

  factory E2eeKeyEnvelope.fromMap(Map<String, dynamic> map) {
    final kdfParamsRaw = map['kdfParams'];
    final iterations = kdfParamsRaw is Map
        ? (kdfParamsRaw['iterations'] as num?)?.toInt() ?? 0
        : 0;
    return E2eeKeyEnvelope(
      keyVersion: (map['keyVersion'] as num?)?.toInt() ?? 1,
      kdf: (map['kdf'] as String?) ?? '',
      iterations: iterations,
      passSalt: (map['passSalt'] as String?) ?? '',
      wrappedDekPass: (map['wrappedDekPass'] as String?) ?? '',
      recSalt: (map['recSalt'] as String?) ?? '',
      wrappedDekRec: (map['wrappedDekRec'] as String?) ?? '',
    );
  }

  E2eeKeyEnvelope copyWith({
    int? keyVersion,
    String? kdf,
    int? iterations,
    String? passSalt,
    String? wrappedDekPass,
    String? recSalt,
    String? wrappedDekRec,
  }) {
    return E2eeKeyEnvelope(
      keyVersion: keyVersion ?? this.keyVersion,
      kdf: kdf ?? this.kdf,
      iterations: iterations ?? this.iterations,
      passSalt: passSalt ?? this.passSalt,
      wrappedDekPass: wrappedDekPass ?? this.wrappedDekPass,
      recSalt: recSalt ?? this.recSalt,
      wrappedDekRec: wrappedDekRec ?? this.wrappedDekRec,
    );
  }

  @override
  String toString() =>
      'E2eeKeyEnvelope(v=$keyVersion, kdf=$kdf, iter=$iterations)';
}

/// Wrapper around raw 256-bit DEK bytes whose `toString()` never leaks key material.
class KhataDek {
  KhataDek(Uint8List bytes) : _bytes = Uint8List.fromList(bytes) {
    if (_bytes.length != kDekLengthBytes) {
      throw ArgumentError.value(
        bytes.length,
        'bytes',
        'DEK must be exactly $kDekLengthBytes bytes',
      );
    }
  }

  final Uint8List _bytes;

  Uint8List get bytes => Uint8List.fromList(_bytes);

  SecretKey toSecretKey() => SecretKey(_bytes);

  String toBase64() => base64Encode(_bytes);

  factory KhataDek.fromBase64(String b64) => KhataDek(base64Decode(b64));

  /// Overwrites the underlying buffer in place on sign-out / lock.
  void zeroize() {
    for (var i = 0; i < _bytes.length; i++) {
      _bytes[i] = 0;
    }
  }

  @override
  String toString() => 'KhataDek(<redacted>)';
}

/// Core Lal Khata v2 cryptography engine:
/// - AES-256-GCM with fresh 96-bit CSPRNG nonces and location-bound AAD.
/// - PBKDF2-HMAC-SHA256 (minimum 600,000 iterations, minimum 128-bit salt).
/// - KDF-hardened key wrapping (KDF id, iterations, and salt included in AAD).
class KhataCryptoService {
  KhataCryptoService({
    AesGcm? aesGcm,
    Random? secureRandom,
    this.defaultIterations = kDefaultPbkdf2Iterations,
    this.minIterations = kMinPbkdf2Iterations,
  }) : _aesGcm = aesGcm ?? AesGcm.with256bits(),
       _random = secureRandom ?? Random.secure();

  final AesGcm _aesGcm;
  final Random _random;
  final int defaultIterations;
  final int minIterations;

  Uint8List randomBytes(int length) {
    final out = Uint8List(length);
    for (var i = 0; i < length; i++) {
      out[i] = _random.nextInt(256);
    }
    return out;
  }

  KhataDek generateDek() => KhataDek(randomBytes(kDekLengthBytes));

  Uint8List generateSalt() => randomBytes(kMinSaltLengthBytes);

  /// Deterministic UTF-8 AAD binding every document ciphertext to its exact
  /// owner, collection path, and document ID.
  static Uint8List buildDocumentAad({
    required String uid,
    required String collectionPath,
    required String docId,
  }) {
    return Uint8List.fromList(
      utf8.encode('lal-khata:v2:$uid:$collectionPath:$docId'),
    );
  }

  /// Change B: KDF-hardened AAD for `wrappedDekPass` and `wrappedDekRec`,
  /// authenticating the KDF identifier, iteration count, and salt so an
  /// attacker cannot tamper with or downgrade stored KDF parameters.
  static Uint8List buildKeyWrapAad({
    required String uid,
    required String purpose,
    required String kdf,
    required int iterations,
    required String saltBase64,
  }) {
    return Uint8List.fromList(
      utf8.encode('lal-khata:v2:$uid:wrap:$purpose:$kdf:$iterations:$saltBase64'),
    );
  }

  /// Validates stored KDF parameters against built-in security minimums BEFORE
  /// deriving a key. Rejects weaker algorithms, fewer iterations, or short salts.
  Uint8List validateAndDecodeSalt({
    required String kdf,
    required int iterations,
    required String saltBase64,
  }) {
    if (kdf != kKdfIdPbkdf2Sha256) {
      throw WeakKdfParametersException('Unsupported or weak KDF: $kdf');
    }
    if (iterations < minIterations) {
      throw WeakKdfParametersException(
        'KDF iterations $iterations below minimum $minIterations',
      );
    }
    final Uint8List saltBytes;
    try {
      saltBytes = Uint8List.fromList(base64Decode(saltBase64));
    } catch (_) {
      throw const WeakKdfParametersException('Invalid base64 salt');
    }
    if (saltBytes.length < kMinSaltLengthBytes) {
      throw WeakKdfParametersException(
        'Salt length ${saltBytes.length} below minimum $kMinSaltLengthBytes bytes',
      );
    }
    return saltBytes;
  }

  /// Derives a 256-bit KEK using PBKDF2-HMAC-SHA256.
  Future<Uint8List> deriveKek({
    required String secret,
    required Uint8List salt,
    required int iterations,
  }) async {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    );
    final derived = await pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(secret)),
      nonce: salt,
    );
    return Uint8List.fromList(await derived.extractBytes());
  }

  /// Encrypts raw [plaintext] with AES-256-GCM and packs
  /// `[0x02 || 12B nonce || ciphertext || 16B GCM tag]` into a base64 string.
  Future<String> encryptBytes({
    required Uint8List keyBytes,
    required List<int> plaintext,
    required List<int> aad,
    Uint8List? nonceOverride,
  }) async {
    final nonce = nonceOverride ?? randomBytes(kNonceLengthBytes);
    if (nonce.length != kNonceLengthBytes) {
      throw ArgumentError.value(
        nonce.length,
        'nonceOverride',
        'Nonce must be $kNonceLengthBytes bytes',
      );
    }
    final box = await _aesGcm.encrypt(
      plaintext,
      secretKey: SecretKey(keyBytes),
      nonce: nonce,
      aad: aad,
    );
    final packed = Uint8List(
      1 + kNonceLengthBytes + box.cipherText.length + kGcmTagLengthBytes,
    );
    packed[0] = kEnvelopeFormatVersion;
    packed.setRange(1, 1 + kNonceLengthBytes, box.nonce);
    final ctStart = 1 + kNonceLengthBytes;
    final ctEnd = ctStart + box.cipherText.length;
    packed.setRange(ctStart, ctEnd, box.cipherText);
    packed.setRange(ctEnd, packed.length, box.mac.bytes);
    return base64Encode(packed);
  }

  /// Decodes a packed v2 base64 envelope and verifies its GCM authentication tag
  /// against [keyBytes] and [aad].
  Future<Uint8List> decryptBytes({
    required Uint8List keyBytes,
    required String envelopeBase64,
    required List<int> aad,
  }) async {
    final Uint8List raw;
    try {
      raw = Uint8List.fromList(base64Decode(envelopeBase64));
    } catch (_) {
      throw const MalformedEnvelopeException('Invalid base64 envelope');
    }
    const minBytes = 1 + kNonceLengthBytes + kGcmTagLengthBytes;
    if (raw.length < minBytes) {
      throw const MalformedEnvelopeException('Envelope truncated');
    }
    if (raw[0] != kEnvelopeFormatVersion) {
      throw MalformedEnvelopeException(
        'Unsupported envelope version: ${raw[0]}',
      );
    }
    final nonce = raw.sublist(1, 1 + kNonceLengthBytes);
    final tagStart = raw.length - kGcmTagLengthBytes;
    final cipherText = raw.sublist(1 + kNonceLengthBytes, tagStart);
    final mac = Mac(raw.sublist(tagStart));

    try {
      final clear = await _aesGcm.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: mac),
        secretKey: SecretKey(keyBytes),
        aad: aad,
      );
      return Uint8List.fromList(clear);
    } on SecretBoxAuthenticationError {
      throw const CryptoAuthenticationException();
    } catch (e) {
      if (e is KhataCryptoException) rethrow;
      throw const CryptoAuthenticationException();
    }
  }

  /// Encrypts a JSON-serializable map for a specific Firestore document path.
  Future<String> encryptJson({
    required KhataDek dek,
    required String uid,
    required String collectionPath,
    required String docId,
    required Map<String, dynamic> payload,
  }) {
    final aad = buildDocumentAad(
      uid: uid,
      collectionPath: collectionPath,
      docId: docId,
    );
    final bytes = utf8.encode(jsonEncode(payload));
    return encryptBytes(keyBytes: dek.bytes, plaintext: bytes, aad: aad);
  }

  /// Decrypts and decodes a JSON map for a specific Firestore document path.
  Future<Map<String, dynamic>> decryptJson({
    required KhataDek dek,
    required String uid,
    required String collectionPath,
    required String docId,
    required String envelopeBase64,
  }) async {
    final aad = buildDocumentAad(
      uid: uid,
      collectionPath: collectionPath,
      docId: docId,
    );
    final clear = await decryptBytes(
      keyBytes: dek.bytes,
      envelopeBase64: envelopeBase64,
      aad: aad,
    );
    try {
      final decoded = jsonDecode(utf8.decode(clear));
      if (decoded is! Map<String, dynamic>) {
        throw const MalformedEnvelopeException('Decrypted JSON is not a map');
      }
      return decoded;
    } catch (e) {
      if (e is KhataCryptoException) rethrow;
      throw const MalformedEnvelopeException('Invalid decrypted UTF-8 JSON');
    }
  }

  /// Creates the initial `users/{uid}.e2ee` envelope wrapping [dek] once with
  /// [passphrase] and once with [recoveryCode].
  Future<E2eeKeyEnvelope> createKeyEnvelope({
    required String uid,
    required KhataDek dek,
    required String passphrase,
    required String recoveryCode,
  }) async {
    final iterations = defaultIterations;
    final passSaltBytes = generateSalt();
    final passSalt = base64Encode(passSaltBytes);
    final recSaltBytes = generateSalt();
    final recSalt = base64Encode(recSaltBytes);

    final normalizedRecovery = RecoveryCode.normalize(recoveryCode);
    final kekPass = await deriveKek(
      secret: passphrase,
      salt: passSaltBytes,
      iterations: iterations,
    );
    final kekRec = await deriveKek(
      secret: normalizedRecovery,
      salt: recSaltBytes,
      iterations: iterations,
    );

    final wrappedPass = await encryptBytes(
      keyBytes: kekPass,
      plaintext: dek.bytes,
      aad: buildKeyWrapAad(
        uid: uid,
        purpose: 'pass',
        kdf: kKdfIdPbkdf2Sha256,
        iterations: iterations,
        saltBase64: passSalt,
      ),
    );
    final wrappedRec = await encryptBytes(
      keyBytes: kekRec,
      plaintext: dek.bytes,
      aad: buildKeyWrapAad(
        uid: uid,
        purpose: 'recovery',
        kdf: kKdfIdPbkdf2Sha256,
        iterations: iterations,
        saltBase64: recSalt,
      ),
    );

    return E2eeKeyEnvelope(
      keyVersion: 1,
      kdf: kKdfIdPbkdf2Sha256,
      iterations: iterations,
      passSalt: passSalt,
      wrappedDekPass: wrappedPass,
      recSalt: recSalt,
      wrappedDekRec: wrappedRec,
    );
  }

  /// Unwraps the DEK using the user's passphrase. Enforces KDF minimums and
  /// KDF-hardened AAD before returning the DEK.
  Future<KhataDek> unwrapDekWithPassphrase({
    required String uid,
    required E2eeKeyEnvelope envelope,
    required String passphrase,
  }) async {
    final saltBytes = validateAndDecodeSalt(
      kdf: envelope.kdf,
      iterations: envelope.iterations,
      saltBase64: envelope.passSalt,
    );
    final kek = await deriveKek(
      secret: passphrase,
      salt: saltBytes,
      iterations: envelope.iterations,
    );
    final dekBytes = await decryptBytes(
      keyBytes: kek,
      envelopeBase64: envelope.wrappedDekPass,
      aad: buildKeyWrapAad(
        uid: uid,
        purpose: 'pass',
        kdf: envelope.kdf,
        iterations: envelope.iterations,
        saltBase64: envelope.passSalt,
      ),
    );
    if (dekBytes.length != kDekLengthBytes) {
      throw const MalformedEnvelopeException('Unwrapped DEK has wrong length');
    }
    return KhataDek(dekBytes);
  }

  /// Unwraps the DEK using the 128-bit recovery code.
  Future<KhataDek> unwrapDekWithRecoveryCode({
    required String uid,
    required E2eeKeyEnvelope envelope,
    required String recoveryCode,
  }) async {
    final saltBytes = validateAndDecodeSalt(
      kdf: envelope.kdf,
      iterations: envelope.iterations,
      saltBase64: envelope.recSalt,
    );
    final normalized = RecoveryCode.normalize(recoveryCode);
    final kek = await deriveKek(
      secret: normalized,
      salt: saltBytes,
      iterations: envelope.iterations,
    );
    final dekBytes = await decryptBytes(
      keyBytes: kek,
      envelopeBase64: envelope.wrappedDekRec,
      aad: buildKeyWrapAad(
        uid: uid,
        purpose: 'recovery',
        kdf: envelope.kdf,
        iterations: envelope.iterations,
        saltBase64: envelope.recSalt,
      ),
    );
    if (dekBytes.length != kDekLengthBytes) {
      throw const MalformedEnvelopeException('Unwrapped DEK has wrong length');
    }
    return KhataDek(dekBytes);
  }

  /// Re-wraps ONLY the DEK with a new passphrase (and optionally a new recovery
  /// code) without re-encrypting any ledger documents.
  Future<E2eeKeyEnvelope> rewrapPassphrase({
    required String uid,
    required E2eeKeyEnvelope existing,
    required KhataDek dek,
    required String newPassphrase,
    String? newRecoveryCode,
  }) async {
    final iterations = defaultIterations;
    final newPassSaltBytes = generateSalt();
    final newPassSalt = base64Encode(newPassSaltBytes);
    final kekPass = await deriveKek(
      secret: newPassphrase,
      salt: newPassSaltBytes,
      iterations: iterations,
    );
    final newWrappedPass = await encryptBytes(
      keyBytes: kekPass,
      plaintext: dek.bytes,
      aad: buildKeyWrapAad(
        uid: uid,
        purpose: 'pass',
        kdf: kKdfIdPbkdf2Sha256,
        iterations: iterations,
        saltBase64: newPassSalt,
      ),
    );

    var nextRecSalt = existing.recSalt;
    var nextWrappedRec = existing.wrappedDekRec;
    if (newRecoveryCode != null) {
      final recSaltBytes = generateSalt();
      nextRecSalt = base64Encode(recSaltBytes);
      final kekRec = await deriveKek(
        secret: RecoveryCode.normalize(newRecoveryCode),
        salt: recSaltBytes,
        iterations: iterations,
      );
      nextWrappedRec = await encryptBytes(
        keyBytes: kekRec,
        plaintext: dek.bytes,
        aad: buildKeyWrapAad(
          uid: uid,
          purpose: 'recovery',
          kdf: kKdfIdPbkdf2Sha256,
          iterations: iterations,
          saltBase64: nextRecSalt,
        ),
      );
    }

    return existing.copyWith(
      keyVersion: existing.keyVersion + 1,
      kdf: kKdfIdPbkdf2Sha256,
      iterations: iterations,
      passSalt: newPassSalt,
      wrappedDekPass: newWrappedPass,
      recSalt: nextRecSalt,
      wrappedDekRec: nextWrappedRec,
    );
  }
}
