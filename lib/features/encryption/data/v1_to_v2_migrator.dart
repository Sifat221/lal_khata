import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show immutable;

import '../../../core/crypto/khata_crypto.dart';
import '../../../core/utils/app_clock.dart';
import '../../baki/domain/baki_models.dart';
import '../../bazar_list/domain/bazar_list_models.dart';
import '../../ledger/domain/ledger_models.dart';
import '../../milan/domain/milan_models.dart';
import 'encrypted_codecs.dart';

enum MigrationPhase {
  stageAndVerify,
  overwriteTargets,
  postOverwriteVerify,
  rebuildSummariesAndCleanStage,
  finalizeUserDoc,
}

@immutable
class MigrationProgress {
  const MigrationProgress({
    required this.phase,
    required this.done,
    required this.total,
  });

  final MigrationPhase phase;
  final int done;
  final int total;
}

@immutable
class MigrationResult {
  const MigrationResult({
    required this.migratedEntries,
    required this.migratedPeople,
    required this.migratedTxns,
    required this.migratedReconciliations,
    required this.migratedListItems,
    required this.rebuiltMonthSummaries,
    required this.alreadyMigrated,
  });

  final int migratedEntries;
  final int migratedPeople;
  final int migratedTxns;
  final int migratedReconciliations;
  final int migratedListItems;
  final int rebuiltMonthSummaries;
  final bool alreadyMigrated;

  int get totalMigratedDocs =>
      migratedEntries +
      migratedPeople +
      migratedTxns +
      migratedReconciliations +
      migratedListItems;
}

class MigrationVerificationException implements Exception {
  const MigrationVerificationException(this.message);
  final String message;

  @override
  String toString() => 'MigrationVerificationException: $message';
}

/// Resumable, idempotent v1 -> v2 E2EE migration engine (batches <= 400):
/// 1. Stage v1 docs as encrypted v2 copies into `users/{uid}/_v2Stage/*` + read-back verify.
/// 2. Overwrite real target paths with verified v2 payloads (stripping plaintext fields).
/// 3. Change E: Post-overwrite verification pass — read EVERY overwritten target
///    doc back from Firestore, decrypt, and compare against its `_v2Stage` copy
///    BEFORE deleting `_v2Stage`!
/// 4. Rebuild encrypted v2 `monthSummaries/{YYYY-MM}` + delete `_v2Stage/*`.
/// 5. Finalize `users/{uid}` into strict v2 (`v`, `ct`, `e2ee`, `updatedAt`) + verify.
class V1ToV2Migrator {
  V1ToV2Migrator({
    required FirebaseFirestore firestore,
    required this.crypto,
    required this.dek,
    this.clock,
    this.batchLimit = 400,
  }) : assert(batchLimit > 0 && batchLimit <= 400),
       _fs = firestore;

  final FirebaseFirestore _fs;
  final KhataCryptoService crypto;
  final KhataDek dek;
  final Clock? clock;
  final int batchLimit;

  DateTime _now() =>
      clock?.call() ?? resolveClockNow(isDebugMode: false, fakeTodayOverride: '');

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _fs.collection('users').doc(uid);

  CollectionReference<Map<String, dynamic>> _stageCol(String uid) =>
      _userDoc(uid).collection('_v2Stage');

  DocumentReference<Map<String, dynamic>> _resolveTargetRef(
    String uid,
    String targetCollection,
    String targetParentId,
    String targetDocId,
  ) {
    final root = _userDoc(uid);
    return switch (targetCollection) {
      'entries' => root.collection('entries').doc(targetDocId),
      'people' => root.collection('people').doc(targetDocId),
      'txns' => root
          .collection('people')
          .doc(targetParentId)
          .collection('txns')
          .doc(targetDocId),
      'reconciliations' => root.collection('reconciliations').doc(targetDocId),
      'listItems' => root.collection('listItems').doc(targetDocId),
      _ => throw StateError('Unknown target collection: $targetCollection'),
    };
  }

  /// Exports a human-readable plaintext JSON backup of every document under
  /// `users/{uid}` (handles v1, v2, or mixed mid-migration states safely).
  Future<String> exportPlaintextBackupJson(String uid) async {
    final userSnap = await _userDoc(uid).get();
    final profile = await EncryptedDocumentCodecs.decodeUserProfile(
      crypto: crypto,
      dek: dek,
      uid: uid,
      snap: userSnap,
    );

    final entriesSnap = await _userDoc(uid).collection('entries').get();
    final entries = <Map<String, dynamic>>[];
    for (final d in entriesSnap.docs) {
      final e = await EncryptedDocumentCodecs.decodeEntry(
        crypto: crypto,
        dek: dek,
        uid: uid,
        snap: d,
      );
      entries.add({
        'id': e.id,
        'type': e.type.value,
        'amountPaisa': e.amountPaisa,
        'description': e.description,
        'category': e.category?.value ?? '',
        'source': e.source.value,
        'date': e.date,
        'monthKey': e.monthKey,
        'createdAt': e.createdAt.toIso8601String(),
      });
    }

    final peopleSnap = await _userDoc(uid).collection('people').get();
    final people = <Map<String, dynamic>>[];
    for (final p in peopleSnap.docs) {
      final meta = await EncryptedDocumentCodecs.decodeBakiPersonMeta(
        crypto: crypto,
        dek: dek,
        uid: uid,
        snap: p,
      );
      final txnsSnap = await p.reference.collection('txns').get();
      final txns = <Map<String, dynamic>>[];
      for (final t in txnsSnap.docs) {
        final decoded = await EncryptedDocumentCodecs.decodeBakiTxn(
          crypto: crypto,
          dek: dek,
          uid: uid,
          personId: p.id,
          snap: t,
        );
        txns.add({
          'id': decoded.id,
          'amountPaisa': decoded.amountPaisa,
          'deltaPaisa': decoded.deltaPaisa,
          'kind': decoded.kind.value,
          'description': decoded.description,
          'date': decoded.date,
          'createdAt': decoded.createdAt.toIso8601String(),
          if (decoded.ledgerEntryId != null)
            'ledgerEntryId': decoded.ledgerEntryId,
        });
      }
      people.add({
        'id': p.id,
        'name': meta.name,
        'phone': meta.phone,
        'note': meta.note,
        'isOngoing': meta.isOngoing,
        'archived': meta.archived,
        'txns': txns,
      });
    }

    final recsSnap = await _userDoc(uid).collection('reconciliations').get();
    final reconciliations = <Map<String, dynamic>>[];
    for (final r in recsSnap.docs) {
      final rec = await EncryptedDocumentCodecs.decodeReconciliation(
        crypto: crypto,
        dek: dek,
        uid: uid,
        snap: r,
      );
      reconciliations.add({
        'date': rec.date,
        'monthKey': rec.monthKey,
        'bookPaisa': rec.bookPaisa,
        'countedPaisa': rec.countedPaisa,
        'adjustmentPaisa': rec.adjustmentPaisa,
        'sealed': rec.sealed,
        'noteCounts': {
          for (final entry in rec.noteCounts.entries)
            '${entry.key}': entry.value,
        },
        'createdAt': rec.createdAt.toIso8601String(),
      });
    }

    final itemsSnap = await _userDoc(uid).collection('listItems').get();
    final listItems = <Map<String, dynamic>>[];
    for (final l in itemsSnap.docs) {
      final item = await EncryptedDocumentCodecs.decodeBazarItem(
        crypto: crypto,
        dek: dek,
        uid: uid,
        snap: l,
      );
      listItems.add({
        'id': item.id,
        'name': item.name,
        'estimatePaisa': item.estimatePaisa,
        'checked': item.checked,
        'createdAt': item.createdAt.toIso8601String(),
      });
    }

    return const JsonEncoder.withIndent('  ').convert({
      'app': 'Lal Khata',
      'backupVersion': 1,
      'accountUid': uid,
      'exportedAt': _now().toIso8601String(),
      'profile': profile == null
          ? null
          : {
              'displayName': profile.displayName,
              'openingCashPaisa': profile.openingCashPaisa,
              'openingBkashPaisa': profile.openingBkashPaisa,
              'openingCardPaisa': profile.openingCardPaisa,
              'openingDate': profile.openingDate,
            },
      'entries': entries,
      'people': people,
      'reconciliations': reconciliations,
      'listItems': listItems,
    });
  }

  Future<void> _commitOpsInChunks(
    List<void Function(WriteBatch batch)> ops, {
    void Function(int completed)? onChunkDone,
  }) async {
    var done = 0;
    for (var i = 0; i < ops.length; i += batchLimit) {
      final end = (i + batchLimit).clamp(0, ops.length);
      final batch = _fs.batch();
      for (var j = i; j < end; j++) {
        ops[j](batch);
      }
      await batch.commit();
      done = end;
      onChunkDone?.call(done);
    }
  }

  /// Runs the full resumable v1 -> v2 migration for [uid].
  ///
  /// [onBeforePhase] is an optional test hook invoked right before each phase
  /// executes (allowing crash-resume tests to throw at every phase boundary).
  /// [onMidBatchCrash] is an optional test hook invoked after a chunk inside a
  /// phase commits (allowing mid-batch crash simulation).
  Future<MigrationResult> migrate({
    required String uid,
    required E2eeKeyEnvelope envelope,
    void Function(MigrationProgress progress)? onProgress,
    Future<void> Function(MigrationPhase phase)? onBeforePhase,
    Future<void> Function(MigrationPhase phase, int chunkIndex)?
    onAfterChunk,
  }) async {
    final userSnap = await _userDoc(uid).get();
    final userData = userSnap.data();
    final existingStageSnap = await _stageCol(uid).get();

    final isUserAlreadyV2 =
        userData != null &&
        (userData['v'] as num?)?.toInt() == kSchemaVersionV2 &&
        userData['migrationState'] == null;
    if (isUserAlreadyV2 && existingStageSnap.docs.isEmpty) {
      return const MigrationResult(
        migratedEntries: 0,
        migratedPeople: 0,
        migratedTxns: 0,
        migratedReconciliations: 0,
        migratedListItems: 0,
        rebuiltMonthSummaries: 0,
        alreadyMigrated: true,
      );
    }

    // Mark migration in_progress on v1 user doc so restarts auto-resume.
    if (!isUserAlreadyV2) {
      await _userDoc(uid).set({
        'e2ee': envelope.toMap(),
        'migrationState': 'in_progress',
        'updatedAt': Timestamp.fromDate(_now()),
      }, SetOptions(merge: true));
    }

    // ===================== PHASE 1: STAGE + VERIFY =====================
    await onBeforePhase?.call(MigrationPhase.stageAndVerify);

    final stageWrites = <void Function(WriteBatch)>[];
    final stagedSources = <String, Map<String, dynamic>>{};
    var entriesCount = 0;
    var peopleCount = 0;
    var txnsCount = 0;
    var recsCount = 0;
    var listItemsCount = 0;

    final entriesSnap = await _userDoc(uid).collection('entries').get();
    for (final d in entriesSnap.docs) {
      if ((d.data()['v'] as num?)?.toInt() == kSchemaVersionV2) continue;
      final entry = LedgerEntry.fromFirestore(d);
      final encoded = await EncryptedDocumentCodecs.encodeEntry(
        crypto: crypto,
        dek: dek,
        uid: uid,
        entry: entry,
      );
      final stageId = 'entries__${d.id}';
      stagedSources[stageId] = {
        'type': entry.type.value,
        'amountPaisa': entry.amountPaisa,
        'description': entry.description,
        'category': entry.category?.value ?? '',
        'source': entry.source.value,
        'date': entry.date,
        'monthKey': entry.monthKey,
        'createdAtMs': entry.createdAt.millisecondsSinceEpoch,
      };
      stageWrites.add((b) {
        b.set(_stageCol(uid).doc(stageId), {
          'v': kSchemaVersionV2,
          'targetCollection': 'entries',
          'targetParentId': '',
          'targetDocId': d.id,
          'docData': encoded,
          'updatedAt': Timestamp.fromDate(_now()),
        });
      });
      entriesCount++;
    }

    final peopleSnap = await _userDoc(uid).collection('people').get();
    for (final p in peopleSnap.docs) {
      if ((p.data()['v'] as num?)?.toInt() != kSchemaVersionV2) {
        final person = BakiPerson.fromFirestore(p);
        final encoded = await EncryptedDocumentCodecs.encodeBakiPersonMeta(
          crypto: crypto,
          dek: dek,
          uid: uid,
          personId: p.id,
          name: person.name,
          phone: person.phone,
          note: person.note,
          isOngoing: person.isOngoing,
          archived: person.archived,
          updatedAt: _now(),
        );
        final stageId = 'people__${p.id}';
        stagedSources[stageId] = {
          'name': person.name,
          'phone': person.phone,
          'note': person.note,
          'isOngoing': person.isOngoing,
          'archived': person.archived,
        };
        stageWrites.add((b) {
          b.set(_stageCol(uid).doc(stageId), {
            'v': kSchemaVersionV2,
            'targetCollection': 'people',
            'targetParentId': '',
            'targetDocId': p.id,
            'docData': encoded,
            'updatedAt': Timestamp.fromDate(_now()),
          });
        });
        peopleCount++;
      }

      final txnsSnap = await p.reference.collection('txns').get();
      for (final t in txnsSnap.docs) {
        if ((t.data()['v'] as num?)?.toInt() == kSchemaVersionV2) continue;
        final txn = BakiTxn.fromFirestore(t);
        final encoded = await EncryptedDocumentCodecs.encodeBakiTxn(
          crypto: crypto,
          dek: dek,
          uid: uid,
          personId: p.id,
          txn: txn,
        );
        final stageId = 'txns__${p.id}__${t.id}';
        stagedSources[stageId] = {
          'amountPaisa': txn.amountPaisa,
          'deltaPaisa': txn.deltaPaisa,
          'kind': txn.kind.value,
          'description': txn.description,
          'date': txn.date,
          'createdAtMs': txn.createdAt.millisecondsSinceEpoch,
          if (txn.ledgerEntryId != null && txn.ledgerEntryId!.isNotEmpty)
            'ledgerEntryId': txn.ledgerEntryId,
        };
        stageWrites.add((b) {
          b.set(_stageCol(uid).doc(stageId), {
            'v': kSchemaVersionV2,
            'targetCollection': 'txns',
            'targetParentId': p.id,
            'targetDocId': t.id,
            'docData': encoded,
            'updatedAt': Timestamp.fromDate(_now()),
          });
        });
        txnsCount++;
      }
    }

    final recsSnap = await _userDoc(uid).collection('reconciliations').get();
    for (final r in recsSnap.docs) {
      if ((r.data()['v'] as num?)?.toInt() == kSchemaVersionV2) continue;
      final rec = ReconciliationRecord.fromFirestore(r);
      final encoded = await EncryptedDocumentCodecs.encodeReconciliation(
        crypto: crypto,
        dek: dek,
        uid: uid,
        record: rec,
        updatedAt: _now(),
      );
      final stageId = 'reconciliations__${r.id}';
      stagedSources[stageId] = {
        'date': rec.date,
        'monthKey': rec.monthKey,
        'source': 'cash',
        'bookPaisa': rec.bookPaisa,
        'countedPaisa': rec.countedPaisa,
        'differencePaisa': rec.differencePaisa,
        'adjustmentPaisa': rec.adjustmentPaisa,
        'sealed': rec.sealed,
        'createdAtMs': rec.createdAt.millisecondsSinceEpoch,
        'noteCounts': {
          for (final d in kMilanDenominationsTaka)
            '$d': rec.noteCounts[d] ?? 0,
        },
      };
      stageWrites.add((b) {
        b.set(_stageCol(uid).doc(stageId), {
          'v': kSchemaVersionV2,
          'targetCollection': 'reconciliations',
          'targetParentId': '',
          'targetDocId': r.id,
          'docData': encoded,
          'updatedAt': Timestamp.fromDate(_now()),
        });
      });
      recsCount++;
    }

    final itemsSnap = await _userDoc(uid).collection('listItems').get();
    for (final l in itemsSnap.docs) {
      if ((l.data()['v'] as num?)?.toInt() == kSchemaVersionV2) continue;
      final item = BazarListItem.fromFirestore(l);
      final encoded = await EncryptedDocumentCodecs.encodeBazarItem(
        crypto: crypto,
        dek: dek,
        uid: uid,
        item: item,
      );
      final stageId = 'listItems__${l.id}';
      stagedSources[stageId] = {
        'name': item.name,
        'estimatePaisa': item.estimatePaisa,
        'checked': item.checked,
        'createdAtMs': item.createdAt.millisecondsSinceEpoch,
      };
      stageWrites.add((b) {
        b.set(_stageCol(uid).doc(stageId), {
          'v': kSchemaVersionV2,
          'targetCollection': 'listItems',
          'targetParentId': '',
          'targetDocId': l.id,
          'docData': encoded,
          'updatedAt': Timestamp.fromDate(_now()),
        });
      });
      listItemsCount++;
    }

    final totalWork = stageWrites.length + existingStageSnap.docs.length + 1;
    var stageChunkIdx = 0;
    for (var i = 0; i < stageWrites.length; i += batchLimit) {
      final end = (i + batchLimit).clamp(0, stageWrites.length);
      final batch = _fs.batch();
      for (var j = i; j < end; j++) {
        stageWrites[j](batch);
      }
      await batch.commit();
      onProgress?.call(
        MigrationProgress(
          phase: MigrationPhase.stageAndVerify,
          done: end,
          total: totalWork,
        ),
      );
      await onAfterChunk?.call(MigrationPhase.stageAndVerify, stageChunkIdx++);
    }

    // Read back newly staged copies and verify decrypt parity BEFORE overwriting.
    final allStagedSnap = await _stageCol(uid).get();
    for (final stageDoc in allStagedSnap.docs) {
      final expected = stagedSources[stageDoc.id];
      final sData = stageDoc.data();
      final col = sData['targetCollection'] as String;
      final parentId = sData['targetParentId'] as String;
      final docId = sData['targetDocId'] as String;
      final docData = Map<String, dynamic>.from(sData['docData'] as Map);
      final aadCol = col == 'txns' ? 'people/$parentId/txns' : col;
      final decrypted = await crypto.decryptJson(
        dek: dek,
        uid: uid,
        collectionPath: aadCol,
        docId: docId,
        envelopeBase64: docData['ct'] as String,
      );
      if (expected != null && jsonEncode(decrypted) != jsonEncode(expected)) {
        throw MigrationVerificationException(
          'Stage read-back mismatch on ${stageDoc.id}',
        );
      }
    }

    // ===================== PHASE 2: OVERWRITE TARGETS =====================
    await onBeforePhase?.call(MigrationPhase.overwriteTargets);
    final overwriteOps = <void Function(WriteBatch)>[];
    for (final stageDoc in allStagedSnap.docs) {
      final sData = stageDoc.data();
      final targetRef = _resolveTargetRef(
        uid,
        sData['targetCollection'] as String,
        sData['targetParentId'] as String,
        sData['targetDocId'] as String,
      );
      final docData = Map<String, dynamic>.from(sData['docData'] as Map);
      overwriteOps.add((b) {
        b.set(targetRef, docData, SetOptions(merge: false));
      });
    }

    var overwriteChunkIdx = 0;
    for (var i = 0; i < overwriteOps.length; i += batchLimit) {
      final end = (i + batchLimit).clamp(0, overwriteOps.length);
      final batch = _fs.batch();
      for (var j = i; j < end; j++) {
        overwriteOps[j](batch);
      }
      await batch.commit();
      onProgress?.call(
        MigrationProgress(
          phase: MigrationPhase.overwriteTargets,
          done: end,
          total: overwriteOps.length + 1,
        ),
      );
      await onAfterChunk?.call(
        MigrationPhase.overwriteTargets,
        overwriteChunkIdx++,
      );
    }

    // ===================== PHASE 3 (Change E): POST-OVERWRITE VERIFY =====================
    // MUST read back every overwritten target doc, decrypt, and compare against
    // its stage copy BEFORE deleting ANY _v2Stage documents!
    await onBeforePhase?.call(MigrationPhase.postOverwriteVerify);
    var verifiedCount = 0;
    for (final stageDoc in allStagedSnap.docs) {
      final sData = stageDoc.data();
      final col = sData['targetCollection'] as String;
      final parentId = sData['targetParentId'] as String;
      final docId = sData['targetDocId'] as String;
      final stageDocData = Map<String, dynamic>.from(sData['docData'] as Map);
      final targetRef = _resolveTargetRef(uid, col, parentId, docId);

      final targetSnap = await targetRef.get();
      if (!targetSnap.exists || targetSnap.data() == null) {
        throw MigrationVerificationException(
          'Post-overwrite missing target $col/$docId',
        );
      }
      final tData = targetSnap.data()!;
      if ((tData['v'] as num?)?.toInt() != kSchemaVersionV2 ||
          tData['ct'] is! String) {
        throw MigrationVerificationException(
          'Post-overwrite target $col/$docId is not v2 ciphertext',
        );
      }
      for (final forbidden in const [
        'amountPaisa',
        'description',
        'category',
        'name',
        'phone',
        'note',
        'netBalancePaisa',
        'bookPaisa',
        'countedPaisa',
        'estimatePaisa',
      ]) {
        if (tData.containsKey(forbidden)) {
          throw MigrationVerificationException(
            'Post-overwrite plaintext field "$forbidden" leaked on $col/$docId',
          );
        }
      }

      final aadCol = col == 'txns' ? 'people/$parentId/txns' : col;
      final targetPlain = await crypto.decryptJson(
        dek: dek,
        uid: uid,
        collectionPath: aadCol,
        docId: docId,
        envelopeBase64: tData['ct'] as String,
      );
      final stagePlain = await crypto.decryptJson(
        dek: dek,
        uid: uid,
        collectionPath: aadCol,
        docId: docId,
        envelopeBase64: stageDocData['ct'] as String,
      );
      if (jsonEncode(targetPlain) != jsonEncode(stagePlain)) {
        throw MigrationVerificationException(
          'Post-overwrite decrypt mismatch on $col/$docId',
        );
      }
      verifiedCount++;
      onProgress?.call(
        MigrationProgress(
          phase: MigrationPhase.postOverwriteVerify,
          done: verifiedCount,
          total: allStagedSnap.docs.length + 1,
        ),
      );
    }

    // ===================== PHASE 4: REBUILD v2 SUMMARIES & CLEAN _v2Stage =====================
    await onBeforePhase?.call(MigrationPhase.rebuildSummariesAndCleanStage);

    // Recompute encrypted v2 monthSummaries from now-verified v2 entries & recs.
    final v2EntriesSnap = await _userDoc(uid).collection('entries').get();
    final entriesByMonth = <String, List<LedgerEntry>>{};
    for (final d in v2EntriesSnap.docs) {
      final e = await EncryptedDocumentCodecs.decodeEntry(
        crypto: crypto,
        dek: dek,
        uid: uid,
        snap: d,
      );
      (entriesByMonth[e.monthKey] ??= []).add(e);
    }

    final v2RecsSnap = await _userDoc(uid).collection('reconciliations').get();
    final sealsByMonth = <String, int>{};
    for (final r in v2RecsSnap.docs) {
      final rec = await EncryptedDocumentCodecs.decodeReconciliation(
        crypto: crypto,
        dek: dek,
        uid: uid,
        snap: r,
      );
      if (rec.sealed) {
        sealsByMonth[rec.monthKey] = (sealsByMonth[rec.monthKey] ?? 0) + 1;
      }
    }

    final allSummaryMonths = <String>{
      ...entriesByMonth.keys,
      ...sealsByMonth.keys,
    }.toList()..sort();

    final existingSummariesSnap = await _userDoc(
      uid,
    ).collection('monthSummaries').get();
    final existingSummaryIds = existingSummariesSnap.docs
        .map((d) => d.id)
        .toSet();

    final summaryOps = <void Function(WriteBatch)>[];
    for (final mk in allSummaryMonths) {
      final payload = EncryptedMonthSummaryPayload.compute(
        monthKey: mk,
        entries: entriesByMonth[mk] ?? const [],
        sealCount: sealsByMonth[mk] ?? 0,
      );
      final encoded = await EncryptedDocumentCodecs.encodeMonthSummary(
        crypto: crypto,
        dek: dek,
        uid: uid,
        payload: payload,
        updatedAt: _now(),
      );
      summaryOps.add((b) {
        b.set(
          _userDoc(uid).collection('monthSummaries').doc(mk),
          encoded,
          SetOptions(merge: false),
        );
      });
    }
    for (final stale in existingSummaryIds.difference(
      allSummaryMonths.toSet(),
    )) {
      summaryOps.add((b) {
        b.delete(_userDoc(uid).collection('monthSummaries').doc(stale));
      });
    }
    await _commitOpsInChunks(summaryOps);

    // Verify written summaries decrypt cleanly before deleting _v2Stage
    for (final mk in allSummaryMonths) {
      final sSnap = await _userDoc(
        uid,
      ).collection('monthSummaries').doc(mk).get();
      if (!sSnap.exists || (sSnap.data()?['v'] as num?)?.toInt() != 2) {
        throw MigrationVerificationException(
          'Rebuilt v2 monthSummary missing or invalid for $mk',
        );
      }
      await EncryptedDocumentCodecs.decodeMonthSummary(
        crypto: crypto,
        dek: dek,
        uid: uid,
        snap: sSnap,
      );
    }

    // Now safe to delete all _v2Stage docs in <= 400 batches!
    final deleteStageOps = <void Function(WriteBatch)>[
      for (final d in allStagedSnap.docs) (b) => b.delete(d.reference),
    ];
    await _commitOpsInChunks(deleteStageOps);

    // ===================== PHASE 5: FINALIZE users/{uid} =====================
    await onBeforePhase?.call(MigrationPhase.finalizeUserDoc);
    final freshUserSnap = await _userDoc(uid).get();
    final freshUserData = freshUserSnap.data();
    if (freshUserData == null ||
        (freshUserData['v'] as num?)?.toInt() != kSchemaVersionV2 ||
        freshUserData.containsKey('migrationState')) {
      final decodedProfile = await EncryptedDocumentCodecs.decodeUserProfile(
        crypto: crypto,
        dek: dek,
        uid: uid,
        snap: freshUserSnap,
      );
      final encodedUser = await EncryptedDocumentCodecs.encodeUserProfile(
        crypto: crypto,
        dek: dek,
        uid: uid,
        profile: decodedProfile,
        envelope: envelope,
        updatedAt: _now(),
      );
      await _userDoc(uid).set(encodedUser, SetOptions(merge: false));

      // Post-write verify users/{uid}
      final verifiedUserSnap = await _userDoc(uid).get();
      final vData = verifiedUserSnap.data();
      if (vData == null ||
          (vData['v'] as num?)?.toInt() != kSchemaVersionV2 ||
          vData.containsKey('displayName') ||
          vData.containsKey('openingCashPaisa') ||
          vData.containsKey('migrationState')) {
        throw const MigrationVerificationException(
          'Finalized users/{uid} failed strict v2 verification',
        );
      }
      final verifyProfile = await EncryptedDocumentCodecs.decodeUserProfile(
        crypto: crypto,
        dek: dek,
        uid: uid,
        snap: verifiedUserSnap,
      );
      if (verifyProfile != decodedProfile) {
        throw const MigrationVerificationException(
          'Finalized users/{uid} profile decrypt mismatch',
        );
      }
    }

    onProgress?.call(
      MigrationProgress(
        phase: MigrationPhase.finalizeUserDoc,
        done: totalWork,
        total: totalWork,
      ),
    );

    return MigrationResult(
      migratedEntries: entriesCount,
      migratedPeople: peopleCount,
      migratedTxns: txnsCount,
      migratedReconciliations: recsCount,
      migratedListItems: listItemsCount,
      rebuiltMonthSummaries: allSummaryMonths.length,
      alreadyMigrated: false,
    );
  }
}
