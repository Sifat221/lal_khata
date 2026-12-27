import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lal_khata/core/crypto/khata_crypto.dart';
import 'package:lal_khata/features/baki/domain/baki_models.dart';
import 'package:lal_khata/features/encryption/data/backup_models.dart';
import 'package:lal_khata/features/encryption/data/backup_restore_service.dart';
import 'package:lal_khata/features/encryption/data/encrypted_baki_repository.dart';
import 'package:lal_khata/features/encryption/data/encrypted_bazar_list_repository.dart';
import 'package:lal_khata/features/encryption/data/encrypted_codecs.dart';
import 'package:lal_khata/features/encryption/data/encrypted_ledger_repository.dart';
import 'package:lal_khata/features/encryption/data/encrypted_milan_repository.dart';
import 'package:lal_khata/features/encryption/data/v1_to_v2_migrator.dart';
import 'package:lal_khata/features/ledger/domain/ledger_models.dart';

import 'helpers/recording_firestore.dart';

/// Generates exact write & WriteBatch replay traces for:
/// 1. Full restore (520 entries + people + linked/unlinked txns + reconciliations + list items)
/// 2. Partial restore (pre-existing encrypted records + overlapping linked pair + missing records)
/// 3. Full v1 -> v2 migration of the same 520-entry dataset (stage, overwrite, summaries, deletes, user finalize)
///
/// Uses real production PBKDF2-HMAC-SHA256 (600,000 iterations) so every `e2ee`
/// envelope satisfies both `firestore.rules` and `firestore.strict.rules`.
/// Writes JSON traces to `build/rules_replay_traces.json` for Node emulator replay.
void main() {
  test(
    'dumps exact Firestore write & batch traces for full restore, partial restore, and v1->v2 migration',
    () async {
      // Production crypto service (real 600,000 PBKDF2 iterations!).
      final prodCrypto = KhataCryptoService();
      DateTime clock() => DateTime(2026, 12, 27, 15, 30);

      const entryCount = 520;
      const months = ['2026-10', '2026-11', '2026-12'];

      // Build a rich 520-entry + people + linked/unlinked txns + reconciliations + listItems dataset.
      List<Map<String, dynamic>> buildBackupEntries() {
        final list = <Map<String, dynamic>>[];
        for (var i = 0; i < entryCount; i++) {
          final mk = months[i % months.length];
          final day = ((i % 28) + 1).toString().padLeft(2, '0');
          final isJoma = i % 4 == 0;
          list.add({
            'id': 'e_$i',
            'type': isJoma ? 'joma' : 'khoroch',
            'amountPaisa': (i + 1) * 100,
            'description': isJoma ? 'জমা লেখা $i' : 'খরচ লেখা $i',
            'category': isJoma ? '' : 'food',
            'source': isJoma ? 'bkash' : 'cash',
            'date': '$mk-$day',
            'monthKey': mk,
            'createdAt': '$mk-${day}T09:${(i % 60).toString().padLeft(2, '0')}:00.000Z',
          });
        }
        // Add 3 linked ledger entries corresponding to Baki settlement txns
        for (var k = 0; k < 3; k++) {
          final day = (20 + k).toString().padLeft(2, '0');
          list.add({
            'id': 'e_linked_$k',
            'type': k == 2 ? 'khoroch' : 'joma',
            'amountPaisa': (k + 1) * 20000,
            'description': 'বাকি নিষ্পত্তি #$k',
            'category': '',
            'source': 'cash',
            'date': '2026-12-$day',
            'monthKey': '2026-12',
            'createdAt': '2026-12-${day}T14:00:00.000Z',
          });
        }
        return list;
      }

      List<Map<String, dynamic>> buildBackupPeople() => [
        {
          'id': 'p_tanvir',
          'name': 'তানভীর ভাই',
          'phone': '01711112222',
          'note': 'মেসের বাজার',
          'isOngoing': true,
          'archived': false,
          'txns': [
            {
              'id': 't_tanvir_1',
              'amountPaisa': 120000,
              'deltaPaisa': 120000,
              'kind': 'pabo',
              'description': 'বাজার বাকি',
              'date': '2026-12-10',
              'createdAt': '2026-12-10T10:00:00.000Z',
            },
            {
              'id': 't_tanvir_2',
              'amountPaisa': 20000,
              'deltaPaisa': -20000,
              'kind': 'received',
              'description': 'টাকা পেলাম',
              'date': '2026-12-20',
              'createdAt': '2026-12-20T14:00:00.000Z',
              'ledgerEntryId': 'e_linked_0',
            },
          ],
        },
        {
          'id': 'p_rakib',
          'name': 'রাকিব',
          'phone': '',
          'note': 'বই ধার',
          'isOngoing': false,
          'archived': false,
          'txns': [
            {
              'id': 't_rakib_1',
              'amountPaisa': 80000,
              'deltaPaisa': 80000,
              'kind': 'pabo',
              'description': 'বই কেনা',
              'date': '2026-12-12',
              'createdAt': '2026-12-12T11:00:00.000Z',
            },
            {
              'id': 't_rakib_2',
              'amountPaisa': 40000,
              'deltaPaisa': -40000,
              'kind': 'received',
              'description': 'আংশিক পরিশোধ',
              'date': '2026-12-21',
              'createdAt': '2026-12-21T14:00:00.000Z',
              'ledgerEntryId': 'e_linked_1',
            },
          ],
        },
        {
          'id': 'p_grocery',
          'name': 'মুদির দোকান',
          'phone': '01822223333',
          'note': 'মাসের বাকি',
          'isOngoing': true,
          'archived': false,
          'txns': [
            {
              'id': 't_grocery_1',
              'amountPaisa': 100000,
              'deltaPaisa': -100000,
              'kind': 'debo',
              'description': 'দোকান বাকি',
              'date': '2026-12-15',
              'createdAt': '2026-12-15T12:00:00.000Z',
            },
            {
              'id': 't_grocery_2',
              'amountPaisa': 60000,
              'deltaPaisa': 60000,
              'kind': 'paid',
              'description': 'শোধ করলাম',
              'date': '2026-12-22',
              'createdAt': '2026-12-22T14:00:00.000Z',
              'ledgerEntryId': 'e_linked_2',
            },
          ],
        },
      ];

      List<Map<String, dynamic>> buildBackupReconciliations() => [
        {
          'date': '2026-11-28',
          'monthKey': '2026-11',
          'bookPaisa': 250000,
          'countedPaisa': 250000,
          'adjustmentPaisa': 0,
          'sealed': true,
          'noteCounts': {'1000': 2, '500': 1, '100': 0, '50': 0, '20': 0, '10': 0},
          'createdAt': '2026-11-28T20:00:00.000Z',
        },
        {
          'date': '2026-12-21',
          'monthKey': '2026-12',
          'bookPaisa': 285000,
          'countedPaisa': 285000,
          'adjustmentPaisa': -5000,
          'sealed': true,
          'noteCounts': {'1000': 2, '500': 1, '100': 3, '50': 1, '20': 0, '10': 0},
          'createdAt': '2026-12-21T20:00:00.000Z',
        },
        {
          'date': '2026-12-22',
          'monthKey': '2026-12',
          'bookPaisa': 310000,
          'countedPaisa': 310000,
          'adjustmentPaisa': 2000,
          'sealed': true,
          'noteCounts': {'1000': 3, '500': 0, '100': 1, '50': 0, '20': 0, '10': 0},
          'createdAt': '2026-12-22T20:00:00.000Z',
        },
      ];

      List<Map<String, dynamic>> buildBackupListItems() => [
        for (var i = 0; i < 6; i++)
          {
            'id': 'item_$i',
            'name': 'বাজার জিনিস $i',
            'estimatePaisa': i.isEven ? (i + 1) * 10000 : null,
            'checked': i == 0,
            'createdAt': '2026-12-25T08:0$i:00.000Z',
          },
      ];

      final fullBackupJson = jsonEncode({
        'app': 'Lal Khata',
        'backupVersion': 1,
        'accountUid': 'restoreFullUser',
        'exportedAt': '2026-12-27T15:00:00.000Z',
        'profile': {
          'displayName': 'রাফি আহমেদ',
          'openingCashPaisa': 200000,
          'openingBkashPaisa': 300000,
          'openingCardPaisa': 50000,
          'openingDate': '2026-10-01',
        },
        'entries': buildBackupEntries(),
        'people': buildBackupPeople(),
        'reconciliations': buildBackupReconciliations(),
        'listItems': buildBackupListItems(),
      });
      final parsedBackup = BackupValidator.parseAndValidate(fullBackupJson);
      expect(parsedBackup.entries.length, 523); // 520 + 3 linked

      // =====================================================================
      // SCENARIO A: FULL RESTORE (523 entries + 3 people + 6 txns + 3 recs + 6 items)
      // =====================================================================
      const fullRestoreUid = 'restoreFullUser';
      final fullRestoreDek = KhataDek(
        Uint8List.fromList(List<int>.generate(32, (i) => (i * 7 + 1) & 0xFF)),
      );
      final fullRestoreEnv = await prodCrypto.createKeyEnvelope(
        uid: fullRestoreUid,
        dek: fullRestoreDek,
        passphrase: 'Replay-Full-Restore-Pass-2026!',
        recoveryCode: 'ABCD-EFGH-JKLM-NPQR-STUVW-XYZ23',
      );
      final fullRestoreRec = RecordingFirebaseFirestore(FakeFirebaseFirestore());
      final fullRestoreLedger = EncryptedFirestoreLedgerRepository(
        firestore: fullRestoreRec,
        crypto: prodCrypto,
        dek: fullRestoreDek,
        envelopeGetter: () => fullRestoreEnv,
        clock: clock,
      );
      addTearDown(fullRestoreLedger.dispose);
      final fullRestoreService = BackupRestoreService(
        ledgerRepository: fullRestoreLedger,
        bakiRepository: EncryptedFirestoreBakiRepository(
          firestore: fullRestoreRec,
          crypto: prodCrypto,
          dek: fullRestoreDek,
          ledgerRepository: fullRestoreLedger,
          clock: clock,
        ),
        milanRepository: EncryptedFirestoreMilanRepository(
          firestore: fullRestoreRec,
          crypto: prodCrypto,
          dek: fullRestoreDek,
          ledgerRepository: fullRestoreLedger,
          clock: clock,
        ),
        bazarListRepository: EncryptedFirestoreBazarListRepository(
          firestore: fullRestoreRec,
          crypto: prodCrypto,
          dek: fullRestoreDek,
          clock: clock,
        ),
        clock: clock,
      );

      // Seed initial empty v2 user doc (strict v2 onboarding state before restore)
      fullRestoreRec.recording = false;
      final fullInitUserDoc = await EncryptedDocumentCodecs.encodeUserProfile(
        crypto: prodCrypto,
        dek: fullRestoreDek,
        uid: fullRestoreUid,
        profile: null,
        envelope: fullRestoreEnv,
        updatedAt: clock(),
      );
      await fullRestoreRec.inner
          .collection('users')
          .doc(fullRestoreUid)
          .set(fullInitUserDoc);
      final fullSetupBatches = [
        RecordedBatch(
          index: 0,
          fromWriteBatch: false,
          ops: [
            RecordedOp(
              kind: 'set',
              path: 'users/$fullRestoreUid',
              fields: toFirestoreRestFields(fullInitUserDoc),
              merge: false,
            ),
          ],
        ),
      ];

      fullRestoreRec.recording = true;
      final fullPlan = await fullRestoreService.planRestore(
        uid: fullRestoreUid,
        backup: parsedBackup,
      );
      expect(fullPlan.entriesToAdd.length, 523);
      expect(fullPlan.peopleToAdd.length, 3);
      expect(fullPlan.txnsToAdd.length, 6);
      expect(fullPlan.reconciliationsToAdd.length, 3);
      expect(fullPlan.listItemsToAdd.length, 6);
      final fullResult = await fullRestoreService.executeRestore(
        uid: fullRestoreUid,
        plan: fullPlan,
      );
      expect(fullResult.rebuiltMonthSummaries, 3);
      for (final b in fullRestoreRec.batches) {
        expect(b.ops.length, lessThanOrEqualTo(400));
      }

      // =====================================================================
      // SCENARIO B: PARTIAL RESTORE (some entries, people, linked txn/entry, rec, item exist)
      // =====================================================================
      const partialUid = 'restorePartialUser';
      final partialDek = KhataDek(
        Uint8List.fromList(List<int>.generate(32, (i) => (i * 9 + 3) & 0xFF)),
      );
      final partialEnv = await prodCrypto.createKeyEnvelope(
        uid: partialUid,
        dek: partialDek,
        passphrase: 'Replay-Partial-Restore-Pass-2026!',
        recoveryCode: 'BCDE-FGHJ-KMNP-QRST-UVWXY-Z2345',
      );
      final partialRec = RecordingFirebaseFirestore(FakeFirebaseFirestore());
      final partialLedger = EncryptedFirestoreLedgerRepository(
        firestore: partialRec,
        crypto: prodCrypto,
        dek: partialDek,
        envelopeGetter: () => partialEnv,
        clock: clock,
      );
      addTearDown(partialLedger.dispose);
      final partialService = BackupRestoreService(
        ledgerRepository: partialLedger,
        bakiRepository: EncryptedFirestoreBakiRepository(
          firestore: partialRec,
          crypto: prodCrypto,
          dek: partialDek,
          ledgerRepository: partialLedger,
          clock: clock,
        ),
        milanRepository: EncryptedFirestoreMilanRepository(
          firestore: partialRec,
          crypto: prodCrypto,
          dek: partialDek,
          ledgerRepository: partialLedger,
          clock: clock,
        ),
        bazarListRepository: EncryptedFirestoreBazarListRepository(
          firestore: partialRec,
          crypto: prodCrypto,
          dek: partialDek,
          clock: clock,
        ),
        clock: clock,
      );

      // Seed existing encrypted v2 state via recorded setup batches:
      // - Profile with openingDate 2026-10-01
      // - 100 existing entries (e_0..e_99) + e_linked_0 (causing linked pair t_tanvir_2 + e_linked_0 to skip!)
      // - Existing person p_tanvir + t_tanvir_1
      // - Existing reconciliation 2026-12-21
      // - Existing listItems item_0, item_1
      partialRec.recording = true;
      await partialLedger.saveProfileEncryptedForRestore(
        partialUid,
        const UserLedgerProfile(
          displayName: 'আগের ইউজার',
          openingCashPaisa: 999000,
          openingBkashPaisa: 111000,
          openingCardPaisa: 0,
          openingDate: '2026-10-01',
        ),
      );
      final existingEntries = <LedgerEntry>[
        for (var i = 0; i < 100; i++) parsedBackup.entries[i],
        parsedBackup.entries.firstWhere((e) => e.id == 'e_linked_0'),
      ];
      final tanvir = parsedBackup.people.firstWhere((p) => p.id == 'p_tanvir');
      await partialLedger.commitEncryptedRestoreBatch(
        partialUid,
        people: [tanvir],
        txns: [(personId: tanvir.id, txn: tanvir.txns.first)],
        entries: existingEntries,
        reconciliations: [
          parsedBackup.reconciliations.firstWhere(
            (r) => r.date == '2026-12-21',
          ),
        ],
        listItems: parsedBackup.listItems.take(2).toList(),
      );
      await partialLedger.rebuildMonthSummaries(partialUid);
      final partialSetupBatches = List<RecordedBatch>.of(partialRec.batches);

      // Now record ONLY the partial restore itself!
      partialRec.clearRecorded();
      final partialPlan = await partialService.planRestore(
        uid: partialUid,
        backup: parsedBackup,
      );
      expect(partialPlan.accountIsEmpty, isFalse);
      expect(partialPlan.willImportOpeningBalances, isFalse);
      expect(partialPlan.blockedByOpeningDate, isFalse);
      expect(partialPlan.entriesToAdd.length, 422); // 523 - 101 existing
      expect(partialPlan.peopleToAdd.length, 2); // p_rakib, p_grocery
      expect(partialPlan.txnsToAdd.length, 4); // 6 - t_tanvir_1 (exists) - t_tanvir_2 (linked skipped!)
      expect(partialPlan.reconciliationsToAdd.length, 2);
      expect(partialPlan.listItemsToAdd.length, 4);

      final partialResult = await partialService.executeRestore(
        uid: partialUid,
        plan: partialPlan,
      );
      expect(partialResult.importedProfile, isFalse);
      expect(partialResult.rebuiltMonthSummaries, 3);
      for (final b in partialRec.batches) {
        expect(b.ops.length, lessThanOrEqualTo(400));
      }

      // =====================================================================
      // SCENARIO C: FULL v1 -> v2 MIGRATION (same 523 entries + people + txns + recs + items)
      // =====================================================================
      const migUid = 'migrateV1User';
      final migDek = KhataDek(
        Uint8List.fromList(List<int>.generate(32, (i) => (i * 11 + 5) & 0xFF)),
      );
      final migEnv = await prodCrypto.createKeyEnvelope(
        uid: migUid,
        dek: migDek,
        passphrase: 'Replay-Migration-Pass-2026!',
        recoveryCode: 'CDEF-GHJK-MNPQ-RSTU-VWXYZ-23456',
      );
      final migRec = RecordingFirebaseFirestore(FakeFirebaseFirestore());

      // Seed v1 plaintext docs (recorded into migSetupBatches so emulator starts with real v1 data!)
      migRec.recording = true;
      await migRec.collection('users').doc(migUid).set({
        'displayName': 'রাফি আহমেদ',
        'openingCashPaisa': 200000,
        'openingBkashPaisa': 300000,
        'openingCardPaisa': 50000,
        'openingDate': '2026-10-01',
      });

      final v1Ops = <void Function(WriteBatch)>[];
      for (final e in parsedBackup.entries) {
        v1Ops.add((b) {
          b.set(
            migRec.collection('users').doc(migUid).collection('entries').doc(e.id),
            e.toFirestore(),
          );
        });
      }
      for (final mk in months) {
        v1Ops.add((b) {
          b.set(
            migRec
                .collection('users')
                .doc(migUid)
                .collection('monthSummaries')
                .doc(mk),
            {
              'monthKey': mk,
              'totalJomaPaisa': 1000,
              'entryCount': 1,
            },
          );
        });
      }
      for (final p in parsedBackup.people) {
        final summary = BakiCalculator.summarizePerson(p.txns);
        v1Ops.add((b) {
          b.set(
            migRec.collection('users').doc(migUid).collection('people').doc(p.id),
            {
              'name': p.name,
              'phone': p.phone,
              'note': p.note,
              'netBalancePaisa': summary.netBalancePaisa,
              'firstTxnDate': summary.firstTxnDate,
              'lastTxnDate': summary.lastTxnDate,
              'isOngoing': p.isOngoing,
              'archived': p.archived,
            },
          );
        });
        for (final t in p.txns) {
          v1Ops.add((b) {
            b.set(
              migRec
                  .collection('users')
                  .doc(migUid)
                  .collection('people')
                  .doc(p.id)
                  .collection('txns')
                  .doc(t.id),
              t.toFirestore(),
            );
          });
        }
      }
      for (final r in parsedBackup.reconciliations) {
        v1Ops.add((b) {
          b.set(
            migRec
                .collection('users')
                .doc(migUid)
                .collection('reconciliations')
                .doc(r.date),
            r.toFirestore(),
          );
        });
      }
      for (final item in parsedBackup.listItems) {
        v1Ops.add((b) {
          b.set(
            migRec
                .collection('users')
                .doc(migUid)
                .collection('listItems')
                .doc(item.id),
            item.toFirestore(),
          );
        });
      }
      for (var i = 0; i < v1Ops.length; i += 400) {
        final end = (i + 400).clamp(0, v1Ops.length);
        final batch = migRec.batch();
        for (var j = i; j < end; j++) {
          v1Ops[j](batch);
        }
        await batch.commit();
      }
      final migSetupBatches = List<RecordedBatch>.of(migRec.batches);

      // Now run REAL V1ToV2Migrator and capture EVERY batch (stage, overwrite, summaries, deletes, finalize)!
      migRec.clearRecorded();
      final migrator = V1ToV2Migrator(
        firestore: migRec,
        crypto: prodCrypto,
        dek: migDek,
        clock: clock,
        batchLimit: 400,
      );
      final migResult = await migrator.migrate(uid: migUid, envelope: migEnv);
      expect(migResult.migratedEntries, 523);
      expect(migResult.migratedPeople, 3);
      expect(migResult.migratedTxns, 6);
      expect(migResult.migratedReconciliations, 3);
      expect(migResult.migratedListItems, 6);
      expect(migResult.rebuiltMonthSummaries, 3);
      for (final b in migRec.batches) {
        expect(b.ops.length, lessThanOrEqualTo(400));
      }

      // Write exact traces to build/rules_replay_traces.json
      final outFile = File('build/rules_replay_traces.json');
      await outFile.parent.create(recursive: true);
      final payload = {
        'generatedAt': clock().toIso8601String(),
        'fullRestore': {
          'uid': fullRestoreUid,
          'setupBatches': [for (final b in fullSetupBatches) b.toJson()],
          'replayBatches': [for (final b in fullRestoreRec.batches) b.toJson()],
          'expectedCounts': {
            'entries': 523,
            'people': 3,
            'txns': 6,
            'reconciliations': 3,
            'listItems': 6,
            'monthSummaries': 3,
          },
        },
        'partialRestore': {
          'uid': partialUid,
          'setupBatches': [for (final b in partialSetupBatches) b.toJson()],
          'replayBatches': [for (final b in partialRec.batches) b.toJson()],
          'expectedAdded': {
            'entries': 422,
            'people': 2,
            'txns': 4,
            'reconciliations': 2,
            'listItems': 4,
          },
        },
        'migration': {
          'uid': migUid,
          'setupBatches': [for (final b in migSetupBatches) b.toJson()],
          'replayBatches': [for (final b in migRec.batches) b.toJson()],
          'expectedMigrated': {
            'entries': 523,
            'people': 3,
            'txns': 6,
            'reconciliations': 3,
            'listItems': 6,
            'monthSummaries': 3,
          },
        },
      };
      await outFile.writeAsString(jsonEncode(payload));

      // ignore: avoid_print
      print(
        'TRACES_WRITTEN: fullRestore=${fullRestoreRec.batches.length} batches, '
        'partialRestore=${partialRec.batches.length} batches, '
        'migration=${migRec.batches.length} batches',
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
