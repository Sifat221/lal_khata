import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lal_khata/core/crypto/khata_crypto.dart';
import 'package:lal_khata/features/auth/data/auth_repository.dart';
import 'package:lal_khata/features/auth/domain/app_user.dart';
import 'package:lal_khata/features/auth/presentation/auth_providers.dart';
import 'package:lal_khata/features/encryption/data/backup_export.dart';
import 'package:lal_khata/features/encryption/data/dek_storage.dart';
import 'package:lal_khata/features/encryption/data/encrypted_codecs.dart';
import 'package:lal_khata/features/encryption/data/v1_to_v2_migrator.dart';
import 'package:lal_khata/features/encryption/presentation/encryption_providers.dart';
import 'package:lal_khata/features/encryption/presentation/encryption_screens.dart';
import 'package:lal_khata/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SimulatedCrashException implements Exception {
  const _SimulatedCrashException(this.where);
  final String where;
}

class _SpyBackupExporter implements BackupExporter {
  String? lastFileName;
  String? lastJson;
  int calls = 0;

  @override
  Future<void> exportJson({
    required String fileName,
    required String jsonContent,
  }) async {
    calls++;
    lastFileName = fileName;
    lastJson = jsonContent;
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  final crypto = KhataCryptoService(
    defaultIterations: 1000,
    minIterations: 1000,
  );
  final dek = KhataDek(
    Uint8List.fromList(List<int>.generate(32, (i) => (i * 17 + 3) & 0xFF)),
  );
  const uid = 'mig-u1';

  Future<E2eeKeyEnvelope> makeEnvelope() => crypto.createKeyEnvelope(
    uid: uid,
    dek: dek,
    passphrase: 'Migrate-Safe-Passphrase-99!',
    recoveryCode: 'ABCD-EFGH-JKLM-NPQR-STUVW-XYZ23',
  );

  /// Seeds a full realistic v1 plaintext Firestore tree under `users/mig-u1`.
  Future<void> seedV1Account(
    FakeFirebaseFirestore fs, {
    int entryCount = 450,
  }) async {
    final root = fs.collection('users').doc(uid);
    await root.set({
      'displayName': 'রাফি আহমেদ',
      'openingCashPaisa': 200000,
      'openingBkashPaisa': 300000,
      'openingCardPaisa': 50000,
      'openingDate': '2026-10-01',
    });

    const months = ['2026-10', '2026-11', '2026-12'];
    for (var i = 0; i < entryCount; i++) {
      final mk = months[i % months.length];
      final day = ((i % 28) + 1).toString().padLeft(2, '0');
      final isJoma = i % 3 == 0;
      await root.collection('entries').doc('e_$i').set({
        'type': isJoma ? 'joma' : 'khoroch',
        'amountPaisa': (i + 1) * 100,
        'description': 'এন্ট্রি #$i',
        'category': isJoma ? '' : 'food',
        'source': isJoma ? 'bkash' : 'cash',
        'date': '$mk-$day',
        'monthKey': mk,
        'createdAt': Timestamp.fromDate(DateTime(2026, 12, 1, 9, i % 60)),
      });
    }

    // Legacy v1 monthSummary (will be overwritten with encrypted v2)
    await root.collection('monthSummaries').doc('2026-12').set({
      'monthKey': '2026-12',
      'totalJomaPaisa': 999,
      'entryCount': 1,
    });

    // Legacy v1 people + txns
    await root.collection('people').doc('p1').set({
      'name': 'তানভীর ভাই',
      'phone': '01711112222',
      'note': 'মেসের বাজার',
      'netBalancePaisa': 60000,
      'firstTxnDate': '2026-12-10',
      'lastTxnDate': '2026-12-15',
      'isOngoing': true,
      'archived': false,
    });
    await root.collection('people').doc('p1').collection('txns').doc('t1').set({
      'amountPaisa': 100000,
      'deltaPaisa': 100000,
      'kind': 'pabo',
      'description': 'বাজার বাকি',
      'date': '2026-12-10',
      'createdAt': Timestamp.fromDate(DateTime(2026, 12, 10, 10)),
    });
    await root.collection('people').doc('p1').collection('txns').doc('t2').set({
      'amountPaisa': 40000,
      'deltaPaisa': -40000,
      'kind': 'received',
      'description': 'আংশিক পেলাম',
      'date': '2026-12-15',
      'createdAt': Timestamp.fromDate(DateTime(2026, 12, 15, 11)),
      'ledgerEntryId': 'e_0',
    });

    // Legacy v1 reconciliation
    await root.collection('reconciliations').doc('2026-12-21').set({
      'date': '2026-12-21',
      'monthKey': '2026-12',
      'source': 'cash',
      'bookPaisa': 285000,
      'countedPaisa': 285000,
      'differencePaisa': 0,
      'adjustmentPaisa': -5000,
      'sealed': true,
      'noteCounts': {'1000': 2, '500': 1, '100': 3, '50': 1, '20': 0, '10': 0},
      'createdAt': Timestamp.fromDate(DateTime(2026, 12, 21, 20)),
    });

    // Legacy v1 listItems
    await root.collection('listItems').doc('l1').set({
      'name': 'মিনিকেট চাল',
      'estimatePaisa': 45000,
      'checked': false,
      'createdAt': Timestamp.fromDate(DateTime(2026, 12, 21, 8)),
    });
  }

  /// Verifies EVERY document in Firestore is strict v2 ciphertext with ZERO
  /// plaintext fields and ZERO `_v2Stage` leftovers.
  Future<void> assertFullyMigratedV2(
    FakeFirebaseFirestore fs, {
    required int expectedEntries,
  }) async {
    final root = fs.collection('users').doc(uid);

    // _v2Stage must be empty
    final stageSnap = await root.collection('_v2Stage').get();
    expect(stageSnap.docs, isEmpty);

    // users/{uid} strict v2
    final userSnap = await root.get();
    final uData = userSnap.data()!;
    expect(uData['v'], 2);
    expect(uData.keys.toSet(), {'v', 'ct', 'e2ee', 'updatedAt'});
    final profile = await EncryptedDocumentCodecs.decodeUserProfile(
      crypto: crypto,
      dek: dek,
      uid: uid,
      snap: userSnap,
    );
    expect(profile?.displayName, 'রাফি আহমেদ');
    expect(profile?.openingCashPaisa, 200000);
    expect(profile?.openingBkashPaisa, 300000);
    expect(profile?.openingCardPaisa, 50000);
    expect(profile?.openingDate, '2026-10-01');

    // entries strict v2
    final entriesSnap = await root.collection('entries').get();
    expect(entriesSnap.docs.length, expectedEntries);
    for (final d in entriesSnap.docs) {
      final data = d.data();
      expect(data['v'], 2);
      expect(data.keys.toSet(), {'v', 'ct', 'date', 'monthKey', 'createdAt'});
      final decoded = await EncryptedDocumentCodecs.decodeEntry(
        crypto: crypto,
        dek: dek,
        uid: uid,
        snap: d,
      );
      expect(decoded.description, startsWith('এন্ট্রি #'));
    }

    // monthSummaries strict v2 & accurate totals + sealCount
    final summariesSnap = await root.collection('monthSummaries').get();
    expect(summariesSnap.docs.length, 3);
    for (final d in summariesSnap.docs) {
      expect(d.data()['v'], 2);
      expect(d.data().keys.toSet(), {'v', 'ct', 'monthKey', 'updatedAt'});
      final payload = await EncryptedDocumentCodecs.decodeMonthSummary(
        crypto: crypto,
        dek: dek,
        uid: uid,
        snap: d,
      );
      expect(payload.summary.entryCount, expectedEntries ~/ 3);
      if (d.id == '2026-12') {
        expect(payload.sealCount, 1);
      }
    }

    // people + txns strict v2
    final pSnap = await root.collection('people').doc('p1').get();
    expect(pSnap.data()!.keys.toSet(), {'v', 'ct', 'updatedAt'});
    final pMeta = await EncryptedDocumentCodecs.decodeBakiPersonMeta(
      crypto: crypto,
      dek: dek,
      uid: uid,
      snap: pSnap,
    );
    expect(pMeta.name, 'তানভীর ভাই');
    expect(pMeta.phone, '01711112222');
    expect(pMeta.isOngoing, isTrue);

    final t2Snap = await root
        .collection('people')
        .doc('p1')
        .collection('txns')
        .doc('t2')
        .get();
    expect(t2Snap.data()!.keys.toSet(), {'v', 'ct', 'createdAt'});
    final t2 = await EncryptedDocumentCodecs.decodeBakiTxn(
      crypto: crypto,
      dek: dek,
      uid: uid,
      personId: 'p1',
      snap: t2Snap,
    );
    expect(t2.amountPaisa, 40000);
    expect(t2.ledgerEntryId, 'e_0');

    // reconciliations strict v2
    final rSnap = await root
        .collection('reconciliations')
        .doc('2026-12-21')
        .get();
    expect(rSnap.data()!.keys.toSet(), {
      'v',
      'ct',
      'date',
      'monthKey',
      'updatedAt',
    });
    final rec = await EncryptedDocumentCodecs.decodeReconciliation(
      crypto: crypto,
      dek: dek,
      uid: uid,
      snap: rSnap,
    );
    expect(rec.sealed, isTrue);
    expect(rec.adjustmentPaisa, -5000);
    expect(rec.noteCounts[1000], 2);

    // listItems strict v2
    final lSnap = await root.collection('listItems').doc('l1').get();
    expect(lSnap.data()!.keys.toSet(), {'v', 'ct', 'createdAt'});
    final item = await EncryptedDocumentCodecs.decodeBazarItem(
      crypto: crypto,
      dek: dek,
      uid: uid,
      snap: lSnap,
    );
    expect(item.name, 'মিনিকেট চাল');
    expect(item.estimatePaisa, 45000);
  }

  group('Step 5 — Resumable v1 -> v2 Migration (batches <= 400 & Change E)', () {
    test(
      'migrates 450+ entries across multi-batch chunks (<= 400) and is idempotent on re-run',
      () async {
        final fs = FakeFirebaseFirestore();
        final env = await makeEnvelope();
        await seedV1Account(fs, entryCount: 450);

        final migrator = V1ToV2Migrator(
          firestore: fs,
          crypto: crypto,
          dek: dek,
          clock: () => DateTime(2026, 12, 21, 12),
          batchLimit: 400,
        );

        final res1 = await migrator.migrate(uid: uid, envelope: env);
        expect(res1.alreadyMigrated, isFalse);
        expect(res1.migratedEntries, 450);
        expect(res1.migratedPeople, 1);
        expect(res1.migratedTxns, 2);
        expect(res1.migratedReconciliations, 1);
        expect(res1.migratedListItems, 1);
        expect(res1.rebuiltMonthSummaries, 3);

        await assertFullyMigratedV2(fs, expectedEntries: 450);

        // Re-running migration must be a complete no-op (idempotent).
        final res2 = await migrator.migrate(uid: uid, envelope: env);
        expect(res2.alreadyMigrated, isTrue);
        expect(res2.totalMigratedDocs, 0);
      },
    );

    test(
      'recovers cleanly from crashes at EVERY phase boundary and mid-batch overwrite',
      () async {
        final env = await makeEnvelope();
        final crashPhases = [
          MigrationPhase.overwriteTargets,
          MigrationPhase.postOverwriteVerify,
          MigrationPhase.rebuildSummariesAndCleanStage,
          MigrationPhase.finalizeUserDoc,
        ];

        for (final crashAt in crashPhases) {
          final fs = FakeFirebaseFirestore();
          await seedV1Account(fs, entryCount: 30);
          final migrator = V1ToV2Migrator(
            firestore: fs,
            crypto: crypto,
            dek: dek,
            clock: () => DateTime(2026, 12, 21, 12),
            batchLimit: 12,
          );

          await expectLater(
            migrator.migrate(
              uid: uid,
              envelope: env,
              onBeforePhase: (phase) async {
                if (phase == crashAt) {
                  throw _SimulatedCrashException(phase.name);
                }
              },
            ),
            throwsA(isA<_SimulatedCrashException>()),
          );

          // Resume with a brand-new migrator instance -> must complete cleanly!
          final resumedMigrator = V1ToV2Migrator(
            firestore: fs,
            crypto: crypto,
            dek: dek,
            clock: () => DateTime(2026, 12, 21, 12),
            batchLimit: 12,
          );
          final res = await resumedMigrator.migrate(uid: uid, envelope: env);
          expect(res.alreadyMigrated, isFalse);
          await assertFullyMigratedV2(fs, expectedEntries: 30);
        }

        // Also test mid-batch crash right after chunk 0 of overwriteTargets!
        final fsMid = FakeFirebaseFirestore();
        await seedV1Account(fsMid, entryCount: 30);
        final midMigrator = V1ToV2Migrator(
          firestore: fsMid,
          crypto: crypto,
          dek: dek,
          clock: () => DateTime(2026, 12, 21, 12),
          batchLimit: 10,
        );
        await expectLater(
          midMigrator.migrate(
            uid: uid,
            envelope: env,
            onAfterChunk: (phase, chunkIndex) async {
              if (phase == MigrationPhase.overwriteTargets && chunkIndex == 0) {
                throw const _SimulatedCrashException('mid-overwrite-chunk-0');
              }
            },
          ),
          throwsA(isA<_SimulatedCrashException>()),
        );
        // Resume after partial overwrite -> must finish cleanly with zero data loss!
        await midMigrator.migrate(uid: uid, envelope: env);
        await assertFullyMigratedV2(fsMid, expectedEntries: 30);
      },
    );

    test(
      'Change E: aborts BEFORE deleting _v2Stage if post-overwrite verification detects corruption',
      () async {
        final fs = FakeFirebaseFirestore();
        final env = await makeEnvelope();
        await seedV1Account(fs, entryCount: 6);

        final migrator = V1ToV2Migrator(
          firestore: fs,
          crypto: crypto,
          dek: dek,
          clock: () => DateTime(2026, 12, 21, 12),
        );

        await expectLater(
          migrator.migrate(
            uid: uid,
            envelope: env,
            onBeforePhase: (phase) async {
              if (phase == MigrationPhase.postOverwriteVerify) {
                // Corrupt one overwritten target doc by injecting a plaintext field
                await fs
                    .collection('users')
                    .doc(uid)
                    .collection('entries')
                    .doc('e_0')
                    .set({'amountPaisa': 12345}, SetOptions(merge: true));
              }
            },
          ),
          throwsA(isA<MigrationVerificationException>()),
        );

        // CRITICAL: _v2Stage copies must STILL exist intact because verify failed!
        final stageLeft = await fs
            .collection('users')
            .doc(uid)
            .collection('_v2Stage')
            .get();
        expect(stageLeft.docs, isNotEmpty);

        // Re-running migration re-overwrites from _v2Stage, passes verification, and cleans up!
        await migrator.migrate(uid: uid, envelope: env);
        await assertFullyMigratedV2(fs, expectedEntries: 6);
      },
    );

    testWidgets(
      'MigrationScreen exports plaintext JSON backup before migrating and unlocks vault on finish',
      (tester) async {
        final fs = FakeFirebaseFirestore();
        final env = await makeEnvelope();
        await seedV1Account(fs, entryCount: 6);
        await fs.collection('users').doc(uid).set({
          'e2ee': env.toMap(),
          'migrationState': 'in_progress',
        }, SetOptions(merge: true));

        final storage = InMemoryDekStorage();
        await storage.setRememberOnDevice(uid, true);
        await storage.writeDek(uid, dek);
        final spyExporter = _SpyBackupExporter();
        final authRepo = DemoAuthRepository(
          initialUser: const AppUser(
            uid: uid,
            email: 'rafi@example.com',
            displayName: 'রাফি আহমেদ',
          ),
        );
        addTearDown(authRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              firebaseReadyProvider.overrideWithValue(true),
              e2eeEnabledProvider.overrideWithValue(true),
              firestoreInstanceProvider.overrideWithValue(fs),
              khataCryptoServiceProvider.overrideWithValue(crypto),
              dekStorageProvider.overrideWithValue(storage),
              authRepositoryProvider.overrideWithValue(authRepo),
              backupExporterProvider.overrideWithValue(spyExporter),
              clockProvider.overrideWithValue(
                () => DateTime(2026, 12, 21, 14, 0),
              ),
            ],
            child: const MaterialApp(
              locale: Locale('bn'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              home: EncryptionVaultGate(),
            ),
          ),
        );

        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pumpAndSettle();

        // Vault unlocked with legacy v1 data -> shows MigrationScreen
        expect(find.text('খাতা এনক্রিপ্ট হচ্ছে'), findsOneWidget);

        // 1. Export optional plaintext JSON backup
        await tester.tap(find.byKey(const ValueKey('e2ee_migration_backup_btn')));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pumpAndSettle();

        expect(spyExporter.calls, 1);
        expect(spyExporter.lastFileName, 'lal_khata_backup_2026-12-21.json');
        final parsed = jsonDecode(spyExporter.lastJson!) as Map<String, dynamic>;
        expect((parsed['profile'] as Map)['displayName'], 'রাফি আহমেদ');
        expect((parsed['entries'] as List).length, 6);
        expect((parsed['people'] as List).length, 1);
        expect((parsed['reconciliations'] as List).length, 1);
        expect((parsed['listItems'] as List).length, 1);

        // 2. Start migration -> completes and clears requiresMigration
        await tester.tap(find.byKey(const ValueKey('e2ee_migration_start_btn')));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 120)),
        );
        await tester.pumpAndSettle();

        await assertFullyMigratedV2(fs, expectedEntries: 6);
        expect(find.text('খাতা এনক্রিপ্ট হচ্ছে'), findsNothing);
      },
    );
  });
}
