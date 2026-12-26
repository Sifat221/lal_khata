import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/platform_capabilities.dart';
import '../../../core/crypto/khata_crypto.dart';
import '../../auth/presentation/auth_providers.dart';
import '../data/dek_storage.dart';
import '../data/e2ee_envelope_repository.dart';
import '../data/encrypted_codecs.dart';
import '../data/encrypted_ledger_repository.dart';

/// Deterministic 256-bit test DEK used strictly by the in-memory / demo preview
/// repositories when E2EE is not enforced (e.g., offline debug preview).
final KhataDek kDemoTestDek = KhataDek(
  Uint8List.fromList(List<int>.generate(32, (i) => (i * 7 + 13) & 0xFF)),
);

/// Controls whether the live E2EE vault lifecycle (setup/unlock/encrypted
/// Firestore persistence) is active. Defaults to `firebaseReadyProvider` so real
/// Firebase builds always enforce E2EE while debug demo preview stays instant.
final e2eeEnabledProvider = Provider<bool>(
  (ref) => ref.watch(firebaseReadyProvider),
);

final khataCryptoServiceProvider = Provider<KhataCryptoService>(
  (ref) => KhataCryptoService(),
);

final dekStorageProvider = Provider<DekStorage>(
  (ref) => FlutterSecureDekStorage(),
);

/// Optional injected [FirebaseFirestore] instance (used in tests with
/// `FakeFirebaseFirestore`; defaults to `FirebaseFirestore.instance` when null).
final firestoreInstanceProvider = Provider<FirebaseFirestore?>((ref) => null);

/// Optional read counter callback attached to [EncryptedFirestoreLedgerRepository]
/// for testing document read counts.
final ledgerReadCounterProvider = Provider<FirestoreReadCounter?>((ref) => null);

final e2eeEnvelopeRepositoryProvider = Provider<E2eeEnvelopeRepository>((ref) {
  final injectedFs = ref.watch(firestoreInstanceProvider);
  if (injectedFs != null) {
    return FirestoreE2eeEnvelopeRepository(firestore: injectedFs);
  }
  if (ref.watch(firebaseReadyProvider)) {
    return FirestoreE2eeEnvelopeRepository();
  }
  return InMemoryE2eeEnvelopeRepository();
});

enum EncryptionVaultStatus {
  /// Demo / in-memory mode with automatic test DEK.
  demoBypass,

  /// Waiting for `users/{uid}.e2ee` & local Keystore check.
  loading,

  /// Brand-new or v1 account with no `e2ee` envelope yet.
  needsSetup,

  /// `e2ee` envelope exists on server, but DEK is not unlocked yet.
  locked,

  /// DEK is active in memory and ready for encrypted repository reads/writes.
  unlocked,
}

@immutable
class EncryptionVaultState {
  const EncryptionVaultState({
    this.status = EncryptionVaultStatus.demoBypass,
    this.uid,
    this.dek,
    this.envelope,
    this.rememberOnDevice = true,
    this.hasLegacyV1Data = false,
    this.migrationInProgress = false,
  });

  final EncryptionVaultStatus status;
  final String? uid;
  final KhataDek? dek;
  final E2eeKeyEnvelope? envelope;
  final bool rememberOnDevice;
  final bool hasLegacyV1Data;
  final bool migrationInProgress;

  bool get isUnlocked =>
      status == EncryptionVaultStatus.unlocked ||
      status == EncryptionVaultStatus.demoBypass;

  bool get requiresMigration =>
      isUnlocked && (hasLegacyV1Data || migrationInProgress);

  static const Object _unset = Object();

  EncryptionVaultState copyWith({
    EncryptionVaultStatus? status,
    Object? uid = _unset,
    Object? dek = _unset,
    Object? envelope = _unset,
    bool? rememberOnDevice,
    bool? hasLegacyV1Data,
    bool? migrationInProgress,
  }) {
    return EncryptionVaultState(
      status: status ?? this.status,
      uid: identical(uid, _unset) ? this.uid : uid as String?,
      dek: identical(dek, _unset) ? this.dek : dek as KhataDek?,
      envelope: identical(envelope, _unset)
          ? this.envelope
          : envelope as E2eeKeyEnvelope?,
      rememberOnDevice: rememberOnDevice ?? this.rememberOnDevice,
      hasLegacyV1Data: hasLegacyV1Data ?? this.hasLegacyV1Data,
      migrationInProgress: migrationInProgress ?? this.migrationInProgress,
    );
  }
}

class EncryptionVaultController extends Notifier<EncryptionVaultState> {
  int _loadGeneration = 0;

  @override
  EncryptionVaultState build() {
    ref.watch(sessionEpochProvider);
    final enabled = ref.watch(e2eeEnabledProvider);
    final user = ref.watch(currentUserProvider);

    if (!enabled) {
      return EncryptionVaultState(
        status: EncryptionVaultStatus.demoBypass,
        uid: user?.uid,
        dek: kDemoTestDek,
        rememberOnDevice: false,
      );
    }

    if (user == null) {
      return const EncryptionVaultState(
        status: EncryptionVaultStatus.locked,
        uid: null,
        dek: null,
      );
    }

    final gen = ++_loadGeneration;
    unawaited(_loadForUser(user.uid, gen));
    return EncryptionVaultState(
      status: EncryptionVaultStatus.loading,
      uid: user.uid,
    );
  }

  Future<void> _loadForUser(String uid, int generation) async {
    final caps = ref.read(platformCapabilitiesProvider);
    final storage = ref.read(dekStorageProvider);
    final envRepo = ref.read(e2eeEnvelopeRepositoryProvider);

    final remember = caps.supportsSecureDekCaching
        ? await storage.isRememberOnDevice(uid)
        : false;

    E2eeUserMetadata meta;
    try {
      meta = await envRepo.fetchMetadata(uid);
    } catch (_) {
      // Offline cold start: if a cached DEK exists on mobile, unlock directly!
      if (caps.supportsSecureDekCaching && remember) {
        final cached = await storage.readDek(uid);
        if (generation != _loadGeneration) return;
        if (cached != null) {
          state = EncryptionVaultState(
            status: EncryptionVaultStatus.unlocked,
            uid: uid,
            dek: cached,
            rememberOnDevice: remember,
          );
          return;
        }
      }
      if (generation != _loadGeneration) return;
      state = EncryptionVaultState(
        status: EncryptionVaultStatus.locked,
        uid: uid,
        rememberOnDevice: remember,
      );
      return;
    }

    if (generation != _loadGeneration) return;

    if (!meta.hasEnvelope) {
      state = EncryptionVaultState(
        status: EncryptionVaultStatus.needsSetup,
        uid: uid,
        rememberOnDevice: remember,
        hasLegacyV1Data: meta.hasLegacyV1Data,
        migrationInProgress: meta.migrationInProgress,
      );
      return;
    }

    // Envelope exists: check mobile Keystore cache when "remember on device" is ON.
    if (caps.supportsSecureDekCaching && remember) {
      final cached = await storage.readDek(uid);
      if (generation != _loadGeneration) return;
      if (cached != null) {
        state = EncryptionVaultState(
          status: EncryptionVaultStatus.unlocked,
          uid: uid,
          dek: cached,
          envelope: meta.envelope,
          rememberOnDevice: remember,
          hasLegacyV1Data: meta.hasLegacyV1Data,
          migrationInProgress: meta.migrationInProgress,
        );
        return;
      }
    }

    state = EncryptionVaultState(
      status: EncryptionVaultStatus.locked,
      uid: uid,
      envelope: meta.envelope,
      rememberOnDevice: remember,
      hasLegacyV1Data: meta.hasLegacyV1Data,
      migrationInProgress: meta.migrationInProgress,
    );
  }

  /// First-time passphrase + recovery code setup. Generates a fresh 256-bit DEK,
  /// wraps it twice with KDF-hardened AADs, persists `users/{uid}.e2ee`, and
  /// unlocks the vault.
  Future<void> completeSetup({
    required String passphrase,
    required String recoveryCode,
    required bool rememberOnDevice,
  }) async {
    final uid = state.uid ?? ref.read(currentUserProvider)?.uid;
    if (uid == null) return;
    final caps = ref.read(platformCapabilitiesProvider);
    final effectiveRemember = caps.supportsSecureDekCaching && rememberOnDevice;
    final crypto = ref.read(khataCryptoServiceProvider);
    final storage = ref.read(dekStorageProvider);
    final envRepo = ref.read(e2eeEnvelopeRepositoryProvider);

    final dek = crypto.generateDek();
    final envelope = await crypto.createKeyEnvelope(
      uid: uid,
      dek: dek,
      passphrase: passphrase,
      recoveryCode: recoveryCode,
    );

    Map<String, dynamic>? initialV2Doc;
    if (!state.hasLegacyV1Data) {
      initialV2Doc = await EncryptedDocumentCodecs.encodeUserProfile(
        crypto: crypto,
        dek: dek,
        uid: uid,
        profile: null, // onboarded: false -> router redirects to /welcome
        envelope: envelope,
        updatedAt: ref.read(clockProvider)(),
      );
    }

    await envRepo.saveKeyEnvelope(
      uid,
      envelope,
      preserveExistingFields: state.hasLegacyV1Data,
      migrationInProgress: state.hasLegacyV1Data ? true : null,
      initialV2UserDoc: initialV2Doc,
    );

    if (caps.supportsSecureDekCaching) {
      await storage.setRememberOnDevice(uid, effectiveRemember);
      if (effectiveRemember) {
        await storage.writeDek(uid, dek);
      } else {
        await storage.deleteDek(uid);
      }
    }

    state = state.copyWith(
      status: EncryptionVaultStatus.unlocked,
      uid: uid,
      dek: dek,
      envelope: envelope,
      rememberOnDevice: effectiveRemember,
      migrationInProgress: state.hasLegacyV1Data || state.migrationInProgress,
    );
  }

  /// Unlocks a locked vault with the user's passphrase. Throws
  /// [WeakKdfParametersException] if stored KDF params were weakened, or
  /// [CryptoAuthenticationException] if the passphrase is wrong.
  Future<void> unlockWithPassphrase({
    required String passphrase,
    required bool rememberOnDevice,
  }) async {
    final uid = state.uid ?? ref.read(currentUserProvider)?.uid;
    final envelope = state.envelope;
    if (uid == null || envelope == null) {
      throw const CryptoAuthenticationException('No envelope available');
    }

    final crypto = ref.read(khataCryptoServiceProvider);
    final dek = await crypto.unwrapDekWithPassphrase(
      uid: uid,
      envelope: envelope,
      passphrase: passphrase,
    );

    final caps = ref.read(platformCapabilitiesProvider);
    final effectiveRemember = caps.supportsSecureDekCaching && rememberOnDevice;
    final storage = ref.read(dekStorageProvider);
    if (caps.supportsSecureDekCaching) {
      await storage.setRememberOnDevice(uid, effectiveRemember);
      if (effectiveRemember) {
        await storage.writeDek(uid, dek);
      } else {
        await storage.deleteDek(uid);
      }
    }

    state = state.copyWith(
      status: EncryptionVaultStatus.unlocked,
      dek: dek,
      rememberOnDevice: effectiveRemember,
    );
  }

  /// Unlocks with the 128-bit recovery code and immediately re-wraps the DEK
  /// with a new passphrase.
  Future<void> unlockWithRecoveryCodeAndSetNewPassphrase({
    required String recoveryCode,
    required String newPassphrase,
    required bool rememberOnDevice,
  }) async {
    final uid = state.uid ?? ref.read(currentUserProvider)?.uid;
    final envelope = state.envelope;
    if (uid == null || envelope == null) {
      throw const CryptoAuthenticationException('No envelope available');
    }

    final crypto = ref.read(khataCryptoServiceProvider);
    final dek = await crypto.unwrapDekWithRecoveryCode(
      uid: uid,
      envelope: envelope,
      recoveryCode: recoveryCode,
    );
    final updatedEnvelope = await crypto.rewrapPassphrase(
      uid: uid,
      existing: envelope,
      dek: dek,
      newPassphrase: newPassphrase,
    );

    final envRepo = ref.read(e2eeEnvelopeRepositoryProvider);
    await envRepo.saveKeyEnvelope(
      uid,
      updatedEnvelope,
      preserveExistingFields: true,
    );

    final caps = ref.read(platformCapabilitiesProvider);
    final effectiveRemember = caps.supportsSecureDekCaching && rememberOnDevice;
    final storage = ref.read(dekStorageProvider);
    if (caps.supportsSecureDekCaching) {
      await storage.setRememberOnDevice(uid, effectiveRemember);
      if (effectiveRemember) {
        await storage.writeDek(uid, dek);
      } else {
        await storage.deleteDek(uid);
      }
    }

    state = state.copyWith(
      status: EncryptionVaultStatus.unlocked,
      dek: dek,
      envelope: updatedEnvelope,
      rememberOnDevice: effectiveRemember,
    );
  }

  /// Changes the user's passphrase by verifying [currentPassphrase] first and
  /// re-wrapping ONLY the 32-byte DEK in `users/{uid}.e2ee`.
  Future<void> changePassphrase({
    required String currentPassphrase,
    required String newPassphrase,
    String? newRecoveryCode,
  }) async {
    final uid = state.uid ?? ref.read(currentUserProvider)?.uid;
    final envelope = state.envelope;
    if (uid == null || envelope == null) {
      throw const CryptoAuthenticationException('No envelope available');
    }

    final crypto = ref.read(khataCryptoServiceProvider);
    final verifiedDek = await crypto.unwrapDekWithPassphrase(
      uid: uid,
      envelope: envelope,
      passphrase: currentPassphrase,
    );

    final updated = await crypto.rewrapPassphrase(
      uid: uid,
      existing: envelope,
      dek: verifiedDek,
      newPassphrase: newPassphrase,
      newRecoveryCode: newRecoveryCode,
    );

    await ref
        .read(e2eeEnvelopeRepositoryProvider)
        .saveKeyEnvelope(uid, updated, preserveExistingFields: true);

    state = state.copyWith(dek: verifiedDek, envelope: updated);
  }

  /// Toggles `"এই ডিভাইসে মনে রাখুন"` on mobile: caches active DEK when turned
  /// ON and wipes cached DEK when turned OFF.
  Future<void> setRememberOnDevice(bool enabled) async {
    final uid = state.uid ?? ref.read(currentUserProvider)?.uid;
    final caps = ref.read(platformCapabilitiesProvider);
    if (uid == null || !caps.supportsSecureDekCaching) return;

    final storage = ref.read(dekStorageProvider);
    await storage.setRememberOnDevice(uid, enabled);
    if (enabled && state.dek != null) {
      await storage.writeDek(uid, state.dek!);
    } else if (!enabled) {
      await storage.deleteDek(uid);
    }
    state = state.copyWith(rememberOnDevice: enabled);
  }

  /// Marks v1 -> v2 migration as completed once verified.
  void markMigrationComplete() {
    state = state.copyWith(hasLegacyV1Data: false, migrationInProgress: false);
  }

  /// Double-confirmed last-resort reset: wipes all encrypted collections and
  /// `users/{uid}`, clears local DEK cache, keeps Auth signed in, and routes to
  /// fresh passphrase setup.
  Future<void> resetEncryptedData() async {
    final uid = state.uid ?? ref.read(currentUserProvider)?.uid;
    if (uid == null) return;
    state.dek?.zeroize();
    await ref.read(dekStorageProvider).deleteDek(uid);
    await ref.read(e2eeEnvelopeRepositoryProvider).wipeAllEncryptedData(uid);
    await ref.read(onboardedUidStoreProvider).forget(uid);
    ref.read(sessionEpochProvider.notifier).bump();
    state = EncryptionVaultState(
      status: EncryptionVaultStatus.needsSetup,
      uid: uid,
      dek: null,
      envelope: null,
      rememberOnDevice: state.rememberOnDevice,
      hasLegacyV1Data: false,
      migrationInProgress: false,
    );
  }

  /// Zeroizes active DEK in memory and wipes cached DEK on explicit sign-out.
  Future<void> onSignOut() async {
    if (!ref.read(e2eeEnabledProvider)) {
      return;
    }
    final uid = state.uid ?? ref.read(currentUserProvider)?.uid;
    final currentDek = state.dek;
    if (currentDek != null && !identical(currentDek, kDemoTestDek)) {
      currentDek.zeroize();
    }
    if (uid != null) {
      try {
        await ref.read(dekStorageProvider).deleteDek(uid);
      } catch (_) {}
    }
    state = const EncryptionVaultState(
      status: EncryptionVaultStatus.locked,
      uid: null,
      dek: null,
      envelope: null,
    );
  }
}

final encryptionVaultProvider =
    NotifierProvider<EncryptionVaultController, EncryptionVaultState>(
      EncryptionVaultController.new,
    );

/// Active 256-bit DEK when unlocked (or deterministic test DEK in demo mode).
final activeDekProvider = Provider<KhataDek?>((ref) {
  final vault = ref.watch(encryptionVaultProvider);
  return vault.dek;
});
