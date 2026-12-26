import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:lal_khata/core/crypto/common_passwords.dart';
import 'package:lal_khata/core/crypto/khata_crypto.dart';
import 'package:lal_khata/core/crypto/passphrase_validator.dart';
import 'package:lal_khata/core/crypto/recovery_code.dart';

Uint8List _hexToBytes(String hex) {
  final out = Uint8List(hex.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

String _bytesToHex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

void main() {
  group('1. Known-Answer Test Vectors (NIST SP 800-38D & RFC 7914)', () {
    test('AES-256-GCM with 96-bit IV and AAD matches NIST SP 800-38D TC16', () async {
      final crypto = KhataCryptoService();
      final key = _hexToBytes(
        'feffe9928665731c6d6a8f9467308308feffe9928665731c6d6a8f9467308308',
      );
      final iv = _hexToBytes('cafebabefacedbaddecaf888');
      final plaintext = _hexToBytes(
        'd9313225f88406e5a55909c5aff5269a86a7a9531534f7da2e4c303d8a318a72'
        '1c3c0c95956809532fcf0e2449a6b525b16aedf5aa0de657ba637b39',
      );
      final aad = _hexToBytes('feedfacedeadbeeffeedfacedeadbeefabaddad2');

      final env = await crypto.encryptBytes(
        keyBytes: key,
        plaintext: plaintext,
        aad: aad,
        nonceOverride: iv,
      );
      final packed = base64Decode(env);
      expect(packed[0], kEnvelopeFormatVersion);
      expect(_bytesToHex(packed.sublist(1, 13)), 'cafebabefacedbaddecaf888');
      final ctHex = _bytesToHex(packed.sublist(13, packed.length - 16));
      final tagHex = _bytesToHex(packed.sublist(packed.length - 16));

      expect(
        ctHex,
        '522dc1f099567d07f47f37a32a84427d643a8cdcbfe5c0c97598a2bd2555d1aa'
        '8cb08e48590dbb3da7b08b1056828838c5f61e6393ba7a0abcc9f662',
      );
      expect(tagHex, '76fc6ece0f4e1768cddf8853bb2d551b');

      final roundTrip = await crypto.decryptBytes(
        keyBytes: key,
        envelopeBase64: env,
        aad: aad,
      );
      expect(roundTrip, plaintext);
    });

    test('PBKDF2-HMAC-SHA256 matches RFC 7914 known-answer vectors', () async {
      final crypto = KhataCryptoService();
      final salt = Uint8List.fromList(utf8.encode('salt'));

      final dk1 = await crypto.deriveKek(
        secret: 'password',
        salt: salt,
        iterations: 1,
      );
      expect(
        _bytesToHex(dk1),
        '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b',
      );

      final dk4096 = await crypto.deriveKek(
        secret: 'password',
        salt: salt,
        iterations: 4096,
      );
      expect(
        _bytesToHex(dk4096),
        'c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a',
      );
    });
  });

  group('2. Envelope Tamper, Nonce Freshness & Swapped-Document Rejection', () {
    test('Random 96-bit nonces differ per write and bit-flips fail authentication', () async {
      final crypto = KhataCryptoService();
      final dek = crypto.generateDek();
      final payload = {'amountPaisa': 25050, 'description': 'দুপুরের খাবার'};

      final ct1 = await crypto.encryptJson(
        dek: dek,
        uid: 'u1',
        collectionPath: 'entries',
        docId: 'e1',
        payload: payload,
      );
      final ct2 = await crypto.encryptJson(
        dek: dek,
        uid: 'u1',
        collectionPath: 'entries',
        docId: 'e1',
        payload: payload,
      );
      expect(ct1, isNot(ct2)); // Fresh random nonce every write

      // Decrypt succeeds for valid coordinates
      final dec = await crypto.decryptJson(
        dek: dek,
        uid: 'u1',
        collectionPath: 'entries',
        docId: 'e1',
        envelopeBase64: ct1,
      );
      expect(dec, payload);

      // Flip 1 bit in nonce, ciphertext body, and GCM tag -> all throw CryptoAuthenticationException
      final raw = Uint8List.fromList(base64Decode(ct1));
      for (final index in [2, 15, raw.length - 1]) {
        final mutated = Uint8List.fromList(raw);
        mutated[index] ^= 0x01;
        await expectLater(
          crypto.decryptJson(
            dek: dek,
            uid: 'u1',
            collectionPath: 'entries',
            docId: 'e1',
            envelopeBase64: base64Encode(mutated),
          ),
          throwsA(isA<CryptoAuthenticationException>()),
        );
      }

      // Corrupted format version byte -> MalformedEnvelopeException
      final badVer = Uint8List.fromList(raw)..[0] = 0x99;
      await expectLater(
        crypto.decryptJson(
          dek: dek,
          uid: 'u1',
          collectionPath: 'entries',
          docId: 'e1',
          envelopeBase64: base64Encode(badVer),
        ),
        throwsA(isA<MalformedEnvelopeException>()),
      );
    });

    test('Swapping docId, collectionPath, or uid fails AAD verification', () async {
      final crypto = KhataCryptoService();
      final dek = crypto.generateDek();
      final ct = await crypto.encryptJson(
        dek: dek,
        uid: 'userA',
        collectionPath: 'entries',
        docId: 'entry1',
        payload: {'amountPaisa': 50000},
      );

      // Swapped docId
      await expectLater(
        crypto.decryptJson(
          dek: dek,
          uid: 'userA',
          collectionPath: 'entries',
          docId: 'entry2',
          envelopeBase64: ct,
        ),
        throwsA(isA<CryptoAuthenticationException>()),
      );

      // Swapped collectionPath
      await expectLater(
        crypto.decryptJson(
          dek: dek,
          uid: 'userA',
          collectionPath: 'listItems',
          docId: 'entry1',
          envelopeBase64: ct,
        ),
        throwsA(isA<CryptoAuthenticationException>()),
      );

      // Swapped uid
      await expectLater(
        crypto.decryptJson(
          dek: dek,
          uid: 'userB',
          collectionPath: 'entries',
          docId: 'entry1',
          envelopeBase64: ct,
        ),
        throwsA(isA<CryptoAuthenticationException>()),
      );
    });
  });

  group('3. Key Wrapping, Wrong Passphrase, Recovery Code & KDF Hardening (Change B)', () {
    test('Wrap/unwrap DEK with passphrase & recovery code, rewrap on passphrase change', () async {
      // Fast iteration override solely for multi-case unit assertions; real 600k tested separately below.
      final crypto = KhataCryptoService(
        defaultIterations: 1000,
        minIterations: 1000,
      );
      final dek = crypto.generateDek();
      final recovery = RecoveryCode.generate();
      const pass1 = 'লাল-কলম-সকাল-নদী-২০২৬';
      const pass2 = 'tea-rickshaw-rain-dhaka-sky';

      final envelope = await crypto.createKeyEnvelope(
        uid: 'u-wrap',
        dek: dek,
        passphrase: pass1,
        recoveryCode: recovery,
      );

      // Passphrase unwrap succeeds; wrong passphrase fails
      final unwrapped1 = await crypto.unwrapDekWithPassphrase(
        uid: 'u-wrap',
        envelope: envelope,
        passphrase: pass1,
      );
      expect(unwrapped1.bytes, dek.bytes);

      await expectLater(
        crypto.unwrapDekWithPassphrase(
          uid: 'u-wrap',
          envelope: envelope,
          passphrase: 'wrong-passphrase-1234',
        ),
        throwsA(isA<CryptoAuthenticationException>()),
      );

      // Recovery code unwrap succeeds (even lowercase & typo-tolerant)
      final messyRecovery = recovery
          .toLowerCase()
          .replaceAll('-', ' ')
          .replaceAll('0', 'o')
          .replaceAll('1', 'l');
      final unwrappedRec = await crypto.unwrapDekWithRecoveryCode(
        uid: 'u-wrap',
        envelope: envelope,
        recoveryCode: messyRecovery,
      );
      expect(unwrappedRec.bytes, dek.bytes);

      await expectLater(
        crypto.unwrapDekWithRecoveryCode(
          uid: 'u-wrap',
          envelope: envelope,
          recoveryCode: RecoveryCode.generate(),
        ),
        throwsA(isA<CryptoAuthenticationException>()),
      );

      // Re-wrap passphrase: old pass fails, new pass & existing recovery code work, same DEK
      final rewrapped = await crypto.rewrapPassphrase(
        uid: 'u-wrap',
        existing: envelope,
        dek: dek,
        newPassphrase: pass2,
      );
      expect(rewrapped.keyVersion, 2);
      expect(rewrapped.passSalt, isNot(envelope.passSalt));
      expect(rewrapped.wrappedDekRec, envelope.wrappedDekRec);

      await expectLater(
        crypto.unwrapDekWithPassphrase(
          uid: 'u-wrap',
          envelope: rewrapped,
          passphrase: pass1,
        ),
        throwsA(isA<CryptoAuthenticationException>()),
      );
      final unwrapped2 = await crypto.unwrapDekWithPassphrase(
        uid: 'u-wrap',
        envelope: rewrapped,
        passphrase: pass2,
      );
      expect(unwrapped2.bytes, dek.bytes);
      final unwrappedRecStill = await crypto.unwrapDekWithRecoveryCode(
        uid: 'u-wrap',
        envelope: rewrapped,
        recoveryCode: recovery,
      );
      expect(unwrappedRecStill.bytes, dek.bytes);
    });

    test('Change B: KDF hardening rejects weakened or tampered stored KDF parameters', () async {
      final prodCrypto = KhataCryptoService(); // Enforces real 600,000 minIterations
      expect(prodCrypto.minIterations, 600000);
      expect(prodCrypto.defaultIterations, 600000);

      final fastCrypto = KhataCryptoService(
        defaultIterations: 1000,
        minIterations: 1000,
      );
      final dek = fastCrypto.generateDek();
      final recovery = RecoveryCode.generate();
      const pass = 'mango-river-lantern-cedar-cloud';
      final validFastEnv = await fastCrypto.createKeyEnvelope(
        uid: 'u-kdf',
        dek: dek,
        passphrase: pass,
        recoveryCode: recovery,
      );

      // 1) Production validator rejects iterations < 600,000 BEFORE unwrap
      await expectLater(
        prodCrypto.unwrapDekWithPassphrase(
          uid: 'u-kdf',
          envelope: validFastEnv, // iterations = 1000
          passphrase: pass,
        ),
        throwsA(isA<WeakKdfParametersException>()),
      );
      await expectLater(
        prodCrypto.unwrapDekWithRecoveryCode(
          uid: 'u-kdf',
          envelope: validFastEnv.copyWith(iterations: 599999),
          recoveryCode: recovery,
        ),
        throwsA(isA<WeakKdfParametersException>()),
      );

      // 2) Rejects unsupported / weaker KDF identifier
      await expectLater(
        prodCrypto.unwrapDekWithPassphrase(
          uid: 'u-kdf',
          envelope: validFastEnv.copyWith(kdf: 'pbkdf2-sha1', iterations: 600000),
          passphrase: pass,
        ),
        throwsA(isA<WeakKdfParametersException>()),
      );

      // 3) Rejects short salt (< 16 bytes / 128 bits)
      final shortSalt = base64Encode(Uint8List(8));
      await expectLater(
        prodCrypto.unwrapDekWithPassphrase(
          uid: 'u-kdf',
          envelope: validFastEnv.copyWith(
            iterations: 600000,
            passSalt: shortSalt,
          ),
          passphrase: pass,
        ),
        throwsA(isA<WeakKdfParametersException>()),
      );

      // 4) Tampering iterations upward (without re-wrapping) fails KDF-bound AAD!
      await expectLater(
        fastCrypto.unwrapDekWithPassphrase(
          uid: 'u-kdf',
          envelope: validFastEnv.copyWith(iterations: 1001),
          passphrase: pass,
        ),
        throwsA(isA<CryptoAuthenticationException>()),
      );

      // 5) Swapping wrappedDekPass across users fails AAD!
      await expectLater(
        fastCrypto.unwrapDekWithPassphrase(
          uid: 'other-user',
          envelope: validFastEnv,
          passphrase: pass,
        ),
        throwsA(isA<CryptoAuthenticationException>()),
      );
    });

    test('Production 600,000-iteration PBKDF2-HMAC-SHA256 wrap/unwrap round-trip', () async {
      final prodCrypto = KhataCryptoService();
      final dek = prodCrypto.generateDek();
      final rec = RecoveryCode.generate();
      const pass = 'acorn-breeze-cedar-delta-ember';

      final env = await prodCrypto.createKeyEnvelope(
        uid: 'u-prod-600k',
        dek: dek,
        passphrase: pass,
        recoveryCode: rec,
      );
      expect(env.kdf, kKdfIdPbkdf2Sha256);
      expect(env.iterations, 600000);
      expect(base64Decode(env.passSalt).length, 16);
      expect(base64Decode(env.recSalt).length, 16);

      final unwrapped = await prodCrypto.unwrapDekWithPassphrase(
        uid: 'u-prod-600k',
        envelope: env,
        passphrase: pass,
      );
      expect(unwrapped.bytes, dek.bytes);
    });
  });

  group('4. Recovery Code, Passphrase Policy (>=12 chars, ~1000 blocklist) & Zero Secret Logging', () {
    test('RecoveryCode generates valid 128-bit 6-group Crockford Base32 codes', () {
      final code = RecoveryCode.generate();
      expect(RecoveryCode.isValidFormat(code), isTrue);
      final groups = RecoveryCode.splitGroups(code);
      expect(groups.length, 6);
      expect(groups.map((g) => g.length).toList(), [4, 4, 4, 4, 5, 5]);
      final (i1, i2) = RecoveryCode.pickConfirmationIndices();
      expect(i1, lessThan(i2));
      expect(i2, lessThan(6));
    });

    test('PassphraseValidator enforces >=12 chars, non-digits, ~1000 blocklist & random generator', () {
      expect(kCommonPasswordBlocklist.length, greaterThanOrEqualTo(1000));
      expect(kPassphraseWordList.length, 256);

      // Too short (< 12)
      expect(
        PassphraseValidator.evaluate('short12345').rejection,
        PassphraseRejectionReason.tooShort,
      );
      // All digits (ASCII and Bangla)
      expect(
        PassphraseValidator.evaluate('123456789012').rejection,
        PassphraseRejectionReason.allDigits,
      );
      expect(
        PassphraseValidator.evaluate('১২৩৪৫৬৭৮৯০১২').rejection,
        PassphraseRejectionReason.allDigits,
      );
      // Repetitive
      expect(
        PassphraseValidator.evaluate('aaaaaaaaaaaa').rejection,
        PassphraseRejectionReason.tooRepetitive,
      );
      // Common blocklist
      expect(
        PassphraseValidator.evaluate('password1234').rejection,
        PassphraseRejectionReason.commonPassword,
      );
      expect(
        PassphraseValidator.evaluate('bangladesh123').rejection,
        PassphraseRejectionReason.commonPassword,
      );
      // Personal info
      expect(
        PassphraseValidator.evaluate(
          'rafi@lalkhata.app',
          userEmail: 'rafi@lalkhata.app',
        ).rejection,
        PassphraseRejectionReason.containsPersonalInfo,
      );

      // Valid Bangla & English passphrases
      final bnOk = PassphraseValidator.evaluate('লাল-কলম-সকাল-নদী');
      expect(bnOk.isAcceptable, isTrue);
      expect(bnOk.strength, isNot(PassphraseStrength.weak));

      final randomPass = PassphraseValidator.generateRandomPassphrase();
      final randEval = PassphraseValidator.evaluate(randomPass);
      expect(randEval.isAcceptable, isTrue);
      expect(randEval.strength, PassphraseStrength.strong);
    });

    test('Change D: Crypto operations & toString never log keys, passphrases, or plaintext', () async {
      final logs = <String>[];
      final oldDebugPrint = debugPrint;
      debugPrint = (String? msg, {int? wrapWidth}) {
        if (msg != null) logs.add(msg);
      };
      addTearDown(() => debugPrint = oldDebugPrint);

      const secretPass = 'UNIQUE_SECRET_PASSPHRASE_9911';
      const secretMemo = 'SECRET_LEDGER_MEMO_4455';
      final recovery = RecoveryCode.generate();

      await runZoned(
        () async {
          final crypto = KhataCryptoService(
            defaultIterations: 1000,
            minIterations: 1000,
          );
          final dek = crypto.generateDek();
          final dekB64 = dek.toBase64();
          expect(dek.toString(), isNot(contains(dekB64)));

          final env = await crypto.createKeyEnvelope(
            uid: 'u-log',
            dek: dek,
            passphrase: secretPass,
            recoveryCode: recovery,
          );
          expect(env.toString(), isNot(contains(secretPass)));
          expect(env.toString(), isNot(contains(recovery)));

          final ct = await crypto.encryptJson(
            dek: dek,
            uid: 'u-log',
            collectionPath: 'entries',
            docId: 'e1',
            payload: {'description': secretMemo, 'amountPaisa': 98765},
          );
          expect(ct, isNot(contains(secretMemo)));
          await crypto.decryptJson(
            dek: dek,
            uid: 'u-log',
            collectionPath: 'entries',
            docId: 'e1',
            envelopeBase64: ct,
          );
          dek.zeroize();
        },
        zoneSpecification: ZoneSpecification(
          print: (_, _, _, line) => logs.add(line),
        ),
      );

      final joined = logs.join('\n');
      expect(joined, isNot(contains(secretPass)));
      expect(joined, isNot(contains(secretMemo)));
      expect(joined, isNot(contains(recovery)));
    });
  });
}
