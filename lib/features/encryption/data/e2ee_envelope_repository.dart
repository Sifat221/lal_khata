import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show immutable;

import '../../../core/crypto/khata_crypto.dart';

@immutable
class E2eeUserMetadata {
  const E2eeUserMetadata({
    this.envelope,
    this.hasLegacyV1Data = false,
    this.migrationInProgress = false,
    this.schemaVersion,
  });

  final E2eeKeyEnvelope? envelope;
  final bool hasLegacyV1Data;
  final bool migrationInProgress;
  final int? schemaVersion;

  bool get hasEnvelope => envelope != null;
}

abstract interface class E2eeEnvelopeRepository {
  Future<E2eeUserMetadata> fetchMetadata(String uid);

  /// Saves (or updates) `users/{uid}.e2ee` without stripping existing v1 fields
  /// when [preserveExistingFields] is true (during setup/migration).
  /// When [initialV2UserDoc] is provided (for brand-new accounts), writes the
  /// complete strict-v2 `users/{uid}` payload (`v`, `ct`, `e2ee`, `updatedAt`).
  Future<void> saveKeyEnvelope(
    String uid,
    E2eeKeyEnvelope envelope, {
    bool preserveExistingFields = true,
    bool? migrationInProgress,
    Map<String, dynamic>? initialV2UserDoc,
  });

  /// Wipes all user data under `users/{uid}` (entries, monthSummaries, people +
  /// txns, reconciliations, listItems, `_v2Stage`, and `users/{uid}`) in batches
  /// of at most 400 operations (used by the double-confirmed E2EE Reset flow).
  Future<void> wipeAllEncryptedData(String uid);
}

class FirestoreE2eeEnvelopeRepository implements E2eeEnvelopeRepository {
  FirestoreE2eeEnvelopeRepository({FirebaseFirestore? firestore})
    : _injectedFirestore = firestore;

  final FirebaseFirestore? _injectedFirestore;

  FirebaseFirestore get _fs => _injectedFirestore ?? FirebaseFirestore.instance;

  static const int _batchLimit = 400;

  @override
  Future<E2eeUserMetadata> fetchMetadata(String uid) async {
    final snap = await _fs.collection('users').doc(uid).get();
    if (!snap.exists || snap.data() == null) {
      return const E2eeUserMetadata();
    }
    final data = snap.data()!;
    final v = (data['v'] as num?)?.toInt();
    final e2eeRaw = data['e2ee'];
    final envelope = e2eeRaw is Map
        ? E2eeKeyEnvelope.fromMap(Map<String, dynamic>.from(e2eeRaw))
        : null;
    final hasLegacyV1 =
        v != kSchemaVersionV2 &&
        (data.containsKey('displayName') ||
            data.containsKey('openingCashPaisa') ||
            data.containsKey('openingDate'));
    final migState = data['migrationState'] as String?;
    return E2eeUserMetadata(
      envelope: envelope,
      hasLegacyV1Data: hasLegacyV1,
      migrationInProgress: migState == 'in_progress',
      schemaVersion: v,
    );
  }

  @override
  Future<void> saveKeyEnvelope(
    String uid,
    E2eeKeyEnvelope envelope, {
    bool preserveExistingFields = true,
    bool? migrationInProgress,
    Map<String, dynamic>? initialV2UserDoc,
  }) async {
    final docRef = _fs.collection('users').doc(uid);
    if (initialV2UserDoc != null) {
      await docRef.set(initialV2UserDoc, SetOptions(merge: false));
      return;
    }
    final payload = <String, dynamic>{
      'e2ee': envelope.toMap(),
      'updatedAt': Timestamp.now(),
    };
    if (migrationInProgress != null) {
      payload['migrationState'] = migrationInProgress
          ? 'in_progress'
          : FieldValue.delete();
    }
    await docRef.set(payload, SetOptions(merge: preserveExistingFields));
  }

  Future<void> _deleteRefsInBatches(List<DocumentReference> refs) async {
    for (var i = 0; i < refs.length; i += _batchLimit) {
      final end = (i + _batchLimit).clamp(0, refs.length);
      final batch = _fs.batch();
      for (var j = i; j < end; j++) {
        batch.delete(refs[j]);
      }
      await batch.commit();
    }
  }

  @override
  Future<void> wipeAllEncryptedData(String uid) async {
    final userDoc = _fs.collection('users').doc(uid);
    final refs = <DocumentReference>[];

    for (final colName in const [
      'entries',
      'monthSummaries',
      'reconciliations',
      'listItems',
      '_v2Stage',
    ]) {
      final snap = await userDoc.collection(colName).get();
      for (final d in snap.docs) {
        refs.add(d.reference);
      }
    }

    final peopleSnap = await userDoc.collection('people').get();
    for (final p in peopleSnap.docs) {
      final txnsSnap = await p.reference.collection('txns').get();
      for (final t in txnsSnap.docs) {
        refs.add(t.reference);
      }
      refs.add(p.reference);
    }

    await _deleteRefsInBatches(refs);
    await userDoc.delete();
  }
}

class InMemoryE2eeEnvelopeRepository implements E2eeEnvelopeRepository {
  final Map<String, E2eeUserMetadata> _metaByUid = {};
  int wipeCalls = 0;

  void seedMetadata(String uid, E2eeUserMetadata metadata) {
    _metaByUid[uid] = metadata;
  }

  @override
  Future<E2eeUserMetadata> fetchMetadata(String uid) async {
    return _metaByUid[uid] ?? const E2eeUserMetadata();
  }

  @override
  Future<void> saveKeyEnvelope(
    String uid,
    E2eeKeyEnvelope envelope, {
    bool preserveExistingFields = true,
    bool? migrationInProgress,
    Map<String, dynamic>? initialV2UserDoc,
  }) async {
    final prev = _metaByUid[uid] ?? const E2eeUserMetadata();
    _metaByUid[uid] = E2eeUserMetadata(
      envelope: envelope,
      hasLegacyV1Data: initialV2UserDoc != null
          ? false
          : (preserveExistingFields && prev.hasLegacyV1Data),
      migrationInProgress: migrationInProgress ?? prev.migrationInProgress,
      schemaVersion: initialV2UserDoc != null
          ? kSchemaVersionV2
          : prev.schemaVersion,
    );
  }

  @override
  Future<void> wipeAllEncryptedData(String uid) async {
    wipeCalls++;
    _metaByUid.remove(uid);
  }
}
