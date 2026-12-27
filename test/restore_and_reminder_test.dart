import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lal_khata/core/config/platform_capabilities.dart';
import 'package:lal_khata/core/crypto/khata_crypto.dart';
import 'package:lal_khata/core/services/text_share.dart';
import 'package:lal_khata/core/widgets/app_messenger.dart';
import 'package:lal_khata/features/auth/data/auth_repository.dart';
import 'package:lal_khata/features/auth/domain/app_user.dart';
import 'package:lal_khata/features/auth/presentation/auth_providers.dart';
import 'package:lal_khata/features/baki/data/baki_repository.dart';
import 'package:lal_khata/features/baki/domain/baki_models.dart';
import 'package:lal_khata/features/baki/presentation/baki_providers.dart';
import 'package:lal_khata/features/baki/presentation/baki_screen.dart';
import 'package:lal_khata/features/cover/presentation/cover_screen.dart';
import 'package:lal_khata/features/encryption/data/backup_export.dart';
import 'package:lal_khata/features/encryption/data/backup_file_picker.dart';
import 'package:lal_khata/features/encryption/data/backup_models.dart';
import 'package:lal_khata/features/encryption/data/backup_restore_service.dart';
import 'package:lal_khata/features/encryption/data/dek_storage.dart';
import 'package:lal_khata/features/encryption/data/encrypted_baki_repository.dart';
import 'package:lal_khata/features/encryption/data/encrypted_bazar_list_repository.dart';
import 'package:lal_khata/features/encryption/data/encrypted_codecs.dart';
import 'package:lal_khata/features/encryption/data/encrypted_ledger_repository.dart';
import 'package:lal_khata/features/encryption/data/encrypted_milan_repository.dart';
import 'package:lal_khata/features/encryption/presentation/encryption_providers.dart';
import 'package:lal_khata/features/ledger/domain/ledger_calculator.dart';
import 'package:lal_khata/features/ledger/domain/ledger_models.dart';
import 'package:lal_khata/features/milan/domain/milan_models.dart';
import 'package:lal_khata/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SimulatedInterruptException implements Exception {
  const _SimulatedInterruptException(this.chunk);
  final int chunk;
}

class _FakeBackupExporter implements BackupExporter {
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

class _FakeBackupFilePicker implements BackupFilePicker {
  _FakeBackupFilePicker({this.nextJson});

  String? nextJson;

  @override
  Future<String?> pickJsonFile() async => nextJson;
}

class _SpyTextShareGateway implements TextShareGateway {
  _SpyTextShareGateway({this.result = TextShareResult.shared});

  TextShareResult result;
  final List<String> sharedTexts = [];

  @override
  Future<TextShareResult> shareText(String text) async {
    sharedTexts.add(text);
    return result;
  }
}

Object? _jsonSafe(Object? value) {
  if (value is Timestamp) return value.toDate().toIso8601String();
  if (value is Map) {
    return {for (final e in value.entries) e.key.toString(): _jsonSafe(e.value)};
  }
  if (value is List) return value.map(_jsonSafe).toList();
  return value;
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

  KhataDek makeDek(int seed) => KhataDek(
    Uint8List.fromList(List<int>.generate(32, (i) => (i * 13 + seed) & 0xFF)),
  );

  Future<E2eeKeyEnvelope> makeEnv(String uid, KhataDek dek) =>
      crypto.createKeyEnvelope(
        uid: uid,
        dek: dek,
        passphrase: 'Restore-Secret-Passphrase-99!',
        recoveryCode: 'ABCD-EFGH-JKLM-NPQR-STUVW-XYZ23',
      );

  /// Creates an initialized strict-v2 encrypted environment for a single user.
  Future<
    ({
      FakeFirebaseFirestore fs,
      KhataDek dek,
      E2eeKeyEnvelope env,
      EncryptedFirestoreLedgerRepository ledger,
      EncryptedFirestoreBakiRepository baki,
      EncryptedFirestoreMilanRepository milan,
      EncryptedFirestoreBazarListRepository bazar,
      BackupRestoreService service,
    })
  >
  createEncryptedAccount({
    required String uid,
    int dekSeed = 7,
    UserLedgerProfile? initialProfile,
    int batchLimit = 400,
  }) async {
    final fs = FakeFirebaseFirestore();
    final dek = makeDek(dekSeed);
    final env = await makeEnv(uid, dek);
    DateTime clock() => DateTime(2026, 12, 27, 15, 0);

    await fs.collection('users').doc(uid).set(
      await EncryptedDocumentCodecs.encodeUserProfile(
        crypto: crypto,
        dek: dek,
        uid: uid,
        profile: initialProfile,
        envelope: env,
        updatedAt: clock(),
      ),
    );

    final ledger = EncryptedFirestoreLedgerRepository(
      firestore: fs,
      crypto: crypto,
      dek: dek,
      envelopeGetter: () => env,
      clock: clock,
    );
    final baki = EncryptedFirestoreBakiRepository(
      firestore: fs,
      crypto: crypto,
      dek: dek,
      ledgerRepository: ledger,
      clock: clock,
    );
    final milan = EncryptedFirestoreMilanRepository(
      firestore: fs,
      crypto: crypto,
      dek: dek,
      ledgerRepository: ledger,
      clock: clock,
    );
    final bazar = EncryptedFirestoreBazarListRepository(
      firestore: fs,
      crypto: crypto,
      dek: dek,
      clock: clock,
    );
    final service = BackupRestoreService(
      ledgerRepository: ledger,
      bakiRepository: baki,
      milanRepository: milan,
      bazarListRepository: bazar,
      clock: clock,
      batchLimit: batchLimit,
    );
    return (
      fs: fs,
      dek: dek,
      env: env,
      ledger: ledger,
      baki: baki,
      milan: milan,
      bazar: bazar,
      service: service,
    );
  }

  group('Feature A — JSON Backup Validation & Encrypted v2 Restore', () {
    test(
      'export then restore into an empty account yields identical balances & privacy canary passes',
      () async {
        final capturedLogs = <String>[];
        final origDebugPrint = debugPrint;
        debugPrint = (String? msg, {int? wrapWidth}) {
          if (msg != null) capturedLogs.add(msg);
        };
        addTearDown(() => debugPrint = origDebugPrint);

        // Source account with rich encrypted data across all collections
        const srcUid = 'user-src';
        final src = await createEncryptedAccount(
          uid: srcUid,
          dekSeed: 11,
          initialProfile: const UserLedgerProfile(
            displayName: 'সিফাত খান',
            openingCashPaisa: 300000, // ৳ 3,000
            openingBkashPaisa: 400000, // ৳ 4,000
            openingCardPaisa: 50000, // ৳ 500
            openingDate: '2026-11-01',
          ),
        );
        addTearDown(src.ledger.dispose);

        src.ledger.addEntry(
          srcUid,
          LedgerEntry(
            id: 'e_nov_1',
            type: EntryType.joma,
            amountPaisa: 100000, // ৳ 1,000
            description: 'নভেম্বর টিউশনি',
            source: PaymentSource.bkash,
            date: '2026-11-15',
            monthKey: '2026-11',
            createdAt: DateTime(2026, 11, 15, 10),
          ),
        );
        src.ledger.addEntry(
          srcUid,
          LedgerEntry(
            id: 'e_dec_1',
            type: EntryType.khoroch,
            amountPaisa: 25000, // ৳ 250
            description: 'দুপুরের বিরিয়ানি',
            category: EntryCategory.food,
            source: PaymentSource.cash,
            date: '2026-12-21',
            monthKey: '2026-12',
            createdAt: DateTime(2026, 12, 21, 13),
          ),
        );
        await src.ledger.flushPendingWrites();

        src.baki.addPersonWithTxn(
          uid: srcUid,
          name: 'তানভীর আহমেদ',
          phone: '01788112233',
          note: 'মেসের বাজার',
          amountPaisa: 120000, // ৳ 1,200 pabo
          direction: BakiDirection.pabo,
          dateKey: '2026-12-10',
        );
        await src.baki.flushPendingWrites();
        final srcPerson = (await src.baki.watchPeople(srcUid).first).single;

        // Linked partial settlement of ৳ 400 into cash book
        src.baki.addTxnToPerson(
          uid: srcUid,
          person: srcPerson,
          amountPaisa: 40000,
          deltaPaisa: -40000,
          kind: BakiTxnKind.received,
          description: 'টাকা পেলাম',
          dateKey: '2026-12-21',
          linkedLedgerEntry: LedgerEntry(
            id: 'e_linked_400',
            type: EntryType.joma,
            amountPaisa: 40000,
            description: 'বাকি আদায় · তানভীর আহমেদ',
            source: PaymentSource.cash,
            date: '2026-12-21',
            monthKey: '2026-12',
            createdAt: DateTime(2026, 12, 21, 16),
          ),
        );
        await src.baki.flushPendingWrites();

        // Book cash on Dec 21 = 3,000 - 250 + 400 = 3,150
        src.milan.saveReconciliation(
          srcUid,
          ReconciliationRecord(
            date: '2026-12-21',
            monthKey: '2026-12',
            bookPaisa: 315000,
            countedPaisa: 315000,
            noteCounts: const {
              1000: 3,
              500: 0,
              100: 1,
              50: 1,
              20: 0,
              10: 0,
            },
            sealed: true,
            createdAt: DateTime(2026, 12, 21, 21),
          ),
        );
        await src.milan.flushPendingWrites();

        src.bazar.addItem(srcUid, name: 'বাসমতি চাল', estimatePaisa: 32000);
        await src.bazar.flushPendingWrites();

        // Export JSON backup
        final exportedJson = await src.service.exportBackupJson(srcUid);
        final decodedRaw = jsonDecode(exportedJson) as Map<String, dynamic>;
        expect(decodedRaw['backupVersion'], kCurrentBackupVersion);
        expect(decodedRaw['accountUid'], srcUid);
        expect(decodedRaw.containsKey('monthSummaries'), isFalse);

        // Compute expected balances on source
        final srcProfile = (await src.ledger.watchProfile(srcUid).first)!;
        final srcSummaries = await src.ledger.watchMonthSummaries(srcUid).first;
        final srcDecEntries = await src.ledger
            .watchMonthEntries(srcUid, '2026-12')
            .first;
        final srcDaySnap = LedgerCalculator.computeDaySnapshot(
          dateKey: '2026-12-21',
          profile: srcProfile,
          allMonthSummaries: srcSummaries,
          currentMonthEntries: srcDecEntries,
        );
        final srcBookCash = LedgerCalculator.computeBookCashPaisa(
          upToDateKey: '2026-12-21',
          profile: srcProfile,
          allMonthSummaries: srcSummaries,
          currentMonthEntries: srcDecEntries,
        );
        final srcBakiTotals = BakiCalculator.computeTotals(
          await src.baki.watchPeople(srcUid).first,
        );

        // Restore into a BRAND-NEW empty encrypted account (different UID & DEK!)
        const dstUid = 'user-dst';
        final dst = await createEncryptedAccount(
          uid: dstUid,
          dekSeed: 29,
          initialProfile: const UserLedgerProfile(
            displayName: '',
            openingCashPaisa: 0,
            openingBkashPaisa: 0,
            openingCardPaisa: 0,
            openingDate: '2026-12-27',
          ),
        );
        addTearDown(dst.ledger.dispose);

        final parsed = BackupValidator.parseAndValidate(exportedJson);
        final plan = await dst.service.planRestore(uid: dstUid, backup: parsed);
        expect(plan.accountIsEmpty, isTrue);
        expect(plan.differentAccountWarning, isTrue);
        expect(plan.blockedByOpeningDate, isFalse);
        expect(plan.willImportOpeningBalances, isTrue);
        expect(plan.entriesToAdd.length, 3);
        expect(plan.peopleToAdd.length, 1);
        expect(plan.txnsToAdd.length, 2);
        expect(plan.reconciliationsToAdd.length, 1);
        expect(plan.listItemsToAdd.length, 1);

        final result = await dst.service.executeRestore(
          uid: dstUid,
          plan: plan,
        );
        expect(result.importedProfile, isTrue);
        expect(result.rebuiltMonthSummaries, 2); // 2026-11 & 2026-12

        // Assert IDENTICAL balances in destination account!
        final dstProfile = (await dst.ledger.watchProfile(dstUid).first)!;
        final dstSummaries = await dst.ledger.watchMonthSummaries(dstUid).first;
        final dstDecEntries = await dst.ledger
            .watchMonthEntries(dstUid, '2026-12')
            .first;
        final dstDaySnap = LedgerCalculator.computeDaySnapshot(
          dateKey: '2026-12-21',
          profile: dstProfile,
          allMonthSummaries: dstSummaries,
          currentMonthEntries: dstDecEntries,
        );
        final dstBookCash = LedgerCalculator.computeBookCashPaisa(
          upToDateKey: '2026-12-21',
          profile: dstProfile,
          allMonthSummaries: dstSummaries,
          currentMonthEntries: dstDecEntries,
        );
        final dstBakiTotals = BakiCalculator.computeTotals(
          await dst.baki.watchPeople(dstUid).first,
        );

        expect(dstProfile, srcProfile);
        expect(dstSummaries, srcSummaries);
        expect(dstDaySnap.carryForwardPaisa, srcDaySnap.carryForwardPaisa);
        expect(dstDaySnap.closingCarryPaisa, srcDaySnap.closingCarryPaisa);
        expect(dstBookCash, srcBookCash);
        expect(dstBakiTotals.totalPaboPaisa, srcBakiTotals.totalPaboPaisa);
        expect(dstBakiTotals.totalDeboPaisa, srcBakiTotals.totalDeboPaisa);

        // Seal count preserved in recomputed encrypted monthSummary!
        final decSumSnap = await dst.fs
            .collection('users')
            .doc(dstUid)
            .collection('monthSummaries')
            .doc('2026-12')
            .get();
        final decPayload = await EncryptedDocumentCodecs.decodeMonthSummary(
          crypto: crypto,
          dek: dst.dek,
          uid: dstUid,
          snap: decSumSnap,
        );
        expect(decPayload.sealCount, 1);

        // Restoring a SECOND time adds NOTHING!
        final plan2 = await dst.service.planRestore(
          uid: dstUid,
          backup: parsed,
        );
        expect(plan2.accountIsEmpty, isFalse);
        expect(plan2.totalToAdd, 0);
        expect(plan2.willImportOpeningBalances, isFalse);
        expect(plan2.totalSkipped, parsed.totalRecordCount);
        final res2 = await dst.service.executeRestore(uid: dstUid, plan: plan2);
        expect(res2.totalAdded, 0);

        // PRIVACY CANARY AFTER RESTORE: inspect EVERY raw Firestore doc in dst!
        final dump = <String, Map<String, dynamic>>{};
        final root = dst.fs.collection('users').doc(dstUid);
        final uDoc = (await root.get()).data()!;
        expect(uDoc.keys.toSet(), {'v', 'ct', 'e2ee', 'updatedAt'});
        dump['users/$dstUid'] = uDoc;

        for (final col in const [
          'entries',
          'monthSummaries',
          'reconciliations',
          'listItems',
        ]) {
          final snap = await root.collection(col).get();
          expect(snap.docs, isNotEmpty);
          for (final d in snap.docs) {
            expect(d.data()['v'], 2);
            expect(d.data()['ct'], isA<String>());
            dump['$col/${d.id}'] = d.data();
          }
        }
        final pSnap = await root.collection('people').get();
        expect(pSnap.docs, isNotEmpty);
        for (final p in pSnap.docs) {
          expect(p.data().keys.toSet(), {'v', 'ct', 'updatedAt'});
          dump['people/${p.id}'] = p.data();
          final tSnap = await p.reference.collection('txns').get();
          expect(tSnap.docs, isNotEmpty);
          for (final t in tSnap.docs) {
            expect(t.data().keys.toSet(), {'v', 'ct', 'createdAt'});
            dump['people/${p.id}/txns/${t.id}'] = t.data();
          }
        }

        final rawText = jsonEncode(_jsonSafe(dump));
        for (final forbidden in const [
          'সিফাত খান',
          'নভেম্বর টিউশনি',
          'দুপুরের বিরিয়ানি',
          'তানভীর আহমেদ',
          '01788112233',
          'মেসের বাজার',
          'বাসমতি চাল',
          '300000',
          '400000',
          '120000',
          '315000',
          '32000',
          'amountPaisa',
          'description',
          'displayName',
          'openingCashPaisa',
          'netBalancePaisa',
        ]) {
          expect(
            rawText,
            isNot(contains(forbidden)),
            reason: 'Privacy canary leak after restore: "$forbidden"',
          );
        }

        // Verify zero sensitive data or keys logged during export/restore
        final allLogs = capturedLogs.join('\n');
        for (final secret in [
          dst.dek.toBase64(),
          src.dek.toBase64(),
          'সিফাত খান',
          'দুপুরের বিরিয়ানি',
          '01788112233',
        ]) {
          expect(allLogs, isNot(contains(secret)));
        }
      },
    );

    test(
      'migration-era backup (without backupVersion or accountUid) validates and restores cleanly',
      () async {
        const uid = 'mig-era-user';
        final acc = await createEncryptedAccount(uid: uid, dekSeed: 31);
        addTearDown(acc.ledger.dispose);

        // Exact migration-era JSON format (no backupVersion, no accountUid)
        final migrationEraJson = jsonEncode({
          'app': 'Lal Khata',
          'exportedAt': '2026-12-21T12:00:00.000',
          'profile': {
            'displayName': 'রাফি',
            'openingCashPaisa': 150000,
            'openingBkashPaisa': 200000,
            'openingCardPaisa': 0,
            'openingDate': '2026-10-01',
          },
          'entries': [
            {
              'id': 'mig_e1',
              'type': 'joma',
              'amountPaisa': 50000,
              'description': 'পুরনো ব্যাকআপ আয়',
              'category': '',
              'source': 'cash',
              'date': '2026-12-20',
              'monthKey': '2026-12',
              'createdAt': '2026-12-20T09:00:00.000',
            },
          ],
          'people': [],
          'reconciliations': [],
          'listItems': [
            {
              'id': 'mig_l1',
              'name': 'আটা ২ কেজি',
              'estimatePaisa': 14000,
              'checked': false,
              'createdAt': '2026-12-20T08:00:00.000',
            },
          ],
        });

        final parsed = BackupValidator.parseAndValidate(migrationEraJson);
        expect(parsed.backupVersion, isNull);
        expect(parsed.accountUid, isNull);

        final plan = await acc.service.planRestore(uid: uid, backup: parsed);
        expect(plan.differentAccountWarning, isFalse);
        expect(plan.willImportOpeningBalances, isTrue);

        final res = await acc.service.executeRestore(uid: uid, plan: plan);
        expect(res.addedEntries, 1);
        expect(res.addedListItems, 1);

        final entries = await acc.ledger.watchMonthEntries(uid, '2026-12').first;
        expect(entries.single.id, 'mig_e1');
        expect(entries.single.amountPaisa, 50000);
        final items = await acc.bazar.watchItems(uid).first;
        expect(items.single.name, 'আটা ২ কেজি');
      },
    );

    test(
      'corrupt or invalid backup files fail validation and write NOTHING to Firestore',
      () async {
        const uid = 'corrupt-user';
        final acc = await createEncryptedAccount(uid: uid, dekSeed: 41);
        addTearDown(acc.ledger.dispose);

        Map<String, dynamic> validTemplate() => {
          'app': 'Lal Khata',
          'backupVersion': 1,
          'exportedAt': '2026-12-21T10:00:00.000',
          'profile': {
            'displayName': 'টেস্ট',
            'openingCashPaisa': 10000,
            'openingBkashPaisa': 0,
            'openingCardPaisa': 0,
            'openingDate': '2026-12-01',
          },
          'entries': [
            {
              'id': 'e1',
              'type': 'khoroch',
              'amountPaisa': 5000,
              'description': 'চা',
              'category': 'food',
              'source': 'cash',
              'date': '2026-12-21',
              'monthKey': '2026-12',
              'createdAt': '2026-12-21T10:00:00.000',
            },
          ],
          'people': [],
          'reconciliations': [],
          'listItems': [],
        };

        // 1. Not JSON
        expect(
          () => BackupValidator.parseAndValidate('{broken json'),
          throwsA(
            isA<BackupValidationException>().having(
              (e) => e.code,
              'code',
              BackupValidationErrorCode.invalidJson,
            ),
          ),
        );

        // 2. Unsupported version
        final badVer = validTemplate()..['backupVersion'] = 99;
        expect(
          () => BackupValidator.parseAndValidate(jsonEncode(badVer)),
          throwsA(
            isA<BackupValidationException>().having(
              (e) => e.code,
              'code',
              BackupValidationErrorCode.unsupportedFormatOrVersion,
            ),
          ),
        );

        // 3. Double/float amountPaisa instead of int poisha
        final floatAmt = validTemplate();
        (floatAmt['entries'] as List)[0]['amountPaisa'] = 50.5;
        expect(
          () => BackupValidator.parseAndValidate(jsonEncode(floatAmt)),
          throwsA(
            isA<BackupValidationException>().having(
              (e) => e.code,
              'code',
              BackupValidationErrorCode.invalidAmount,
            ),
          ),
        );

        // 4. Invalid Gregorian calendar date (Feb 30)
        final badDate = validTemplate();
        (badDate['entries'] as List)[0]['date'] = '2026-02-30';
        (badDate['entries'] as List)[0]['monthKey'] = '2026-02';
        expect(
          () => BackupValidator.parseAndValidate(jsonEncode(badDate)),
          throwsA(
            isA<BackupValidationException>().having(
              (e) => e.code,
              'code',
              BackupValidationErrorCode.invalidDate,
            ),
          ),
        );

        // 5. Broken ledgerEntryId reference from Baki txn
        final brokenRef = validTemplate();
        brokenRef['people'] = [
          {
            'id': 'p1',
            'name': 'করিম',
            'phone': '',
            'note': '',
            'isOngoing': false,
            'archived': false,
            'txns': [
              {
                'id': 't1',
                'amountPaisa': 5000,
                'deltaPaisa': -5000,
                'kind': 'received',
                'description': 'আদায়',
                'date': '2026-12-21',
                'createdAt': '2026-12-21T10:00:00.000',
                'ledgerEntryId': 'non_existent_entry',
              },
            ],
          },
        ];
        expect(
          () => BackupValidator.parseAndValidate(jsonEncode(brokenRef)),
          throwsA(
            isA<BackupValidationException>().having(
              (e) => e.code,
              'code',
              BackupValidationErrorCode.brokenReference,
            ),
          ),
        );

        // 6. Oversized file (> 10 MiB)
        final huge = 'a' * (kMaxBackupBytes + 64);
        expect(
          () => BackupValidator.parseAndValidate(huge),
          throwsA(
            isA<BackupValidationException>().having(
              (e) => e.code,
              'code',
              BackupValidationErrorCode.fileTooLarge,
            ),
          ),
        );

        // Confirm ZERO records were written to Firestore
        final entries = await acc.fs
            .collection('users')
            .doc(uid)
            .collection('entries')
            .get();
        expect(entries.docs, isEmpty);
      },
    );

    test(
      'interrupted multi-batch restore resumes cleanly without duplicates or split linked pairs',
      () async {
        const uid = 'resume-user';
        final acc = await createEncryptedAccount(
          uid: uid,
          dekSeed: 53,
          batchLimit: 100, // Force 5+ chunks on 420 entries + linked pair
        );
        addTearDown(acc.ledger.dispose);

        final rawEntries = <Map<String, dynamic>>[];
        for (var i = 0; i < 420; i++) {
          final mk = i.isEven ? '2026-11' : '2026-12';
          final day = ((i % 28) + 1).toString().padLeft(2, '0');
          rawEntries.add({
            'id': 'bulk_$i',
            'type': i % 3 == 0 ? 'joma' : 'khoroch',
            'amountPaisa': 1000,
            'description': 'লেখা $i',
            'category': i % 3 == 0 ? '' : 'food',
            'source': 'cash',
            'date': '$mk-$day',
            'monthKey': mk,
            'createdAt': '2026-12-01T10:00:00.000',
          });
        }
        // Add a linked entry + txn pair
        rawEntries.add({
          'id': 'linked_entry_1',
          'type': 'joma',
          'amountPaisa': 50000,
          'description': 'বাকি আদায় · সাকিব',
          'category': '',
          'source': 'cash',
          'date': '2026-12-20',
          'monthKey': '2026-12',
          'createdAt': '2026-12-20T12:00:00.000',
        });

        final jsonStr = jsonEncode({
          'app': 'Lal Khata',
          'backupVersion': 1,
          'accountUid': uid,
          'exportedAt': '2026-12-27T10:00:00.000',
          'profile': {
            'displayName': 'রিজিউম ইউজার',
            'openingCashPaisa': 100000,
            'openingBkashPaisa': 0,
            'openingCardPaisa': 0,
            'openingDate': '2026-11-01',
          },
          'entries': rawEntries,
          'people': [
            {
              'id': 'p_sakib',
              'name': 'সাকিব',
              'phone': '',
              'note': 'ধার',
              'isOngoing': false,
              'archived': false,
              'txns': [
                {
                  'id': 't_pabo',
                  'amountPaisa': 80000,
                  'deltaPaisa': 80000,
                  'kind': 'pabo',
                  'description': 'ধার দিলাম',
                  'date': '2026-12-10',
                  'createdAt': '2026-12-10T10:00:00.000',
                },
                {
                  'id': 't_recv',
                  'amountPaisa': 50000,
                  'deltaPaisa': -50000,
                  'kind': 'received',
                  'description': 'টাকা পেলাম',
                  'date': '2026-12-20',
                  'createdAt': '2026-12-20T12:00:00.000',
                  'ledgerEntryId': 'linked_entry_1',
                },
              ],
            },
          ],
          'reconciliations': [],
          'listItems': [],
        });

        final parsed = BackupValidator.parseAndValidate(jsonStr);

        // Run 1: crash right after chunk 1 commits!
        final plan1 = await acc.service.planRestore(uid: uid, backup: parsed);
        await expectLater(
          acc.service.executeRestore(
            uid: uid,
            plan: plan1,
            onAfterChunk: (idx) async {
              if (idx == 1) throw const _SimulatedInterruptException(1);
            },
          ),
          throwsA(isA<_SimulatedInterruptException>()),
        );

        // Some records are already persisted, but NOT all 421 yet!
        final midEntries = await acc.fs
            .collection('users')
            .doc(uid)
            .collection('entries')
            .get();
        expect(midEntries.docs.length, greaterThan(0));
        expect(midEntries.docs.length, lessThan(421));

        // Run 2: resume cleanly -> adds ONLY the remaining missing records!
        final plan2 = await acc.service.planRestore(uid: uid, backup: parsed);
        expect(plan2.totalSkipped, greaterThan(0));
        expect(plan2.totalToAdd, greaterThan(0));
        await acc.service.executeRestore(uid: uid, plan: plan2);

        final finalEntries = await acc.fs
            .collection('users')
            .doc(uid)
            .collection('entries')
            .get();
        expect(finalEntries.docs.length, 421);

        final sakib = (await acc.baki.watchPeople(uid).first).single;
        expect(sakib.netBalancePaisa, 30000); // 800 - 500 = 300

        // Summaries match exact recomputation
        final storedSummaries = await acc.ledger.watchMonthSummaries(uid).first;
        final rebuilt = await acc.ledger.rebuildMonthSummaries(uid);
        expect(storedSummaries, rebuilt);
      },
    );

    test(
      'non-empty account keeps opening balances, blocks pre-opening backup, and skips linked pair if either half exists',
      () async {
        const uid = 'existing-user';
        final acc = await createEncryptedAccount(
          uid: uid,
          dekSeed: 61,
          initialProfile: const UserLedgerProfile(
            displayName: 'বর্তমান ইউজার',
            openingCashPaisa: 500000,
            openingBkashPaisa: 0,
            openingCardPaisa: 0,
            openingDate: '2026-12-10',
          ),
        );
        addTearDown(acc.ledger.dispose);

        // Seed 1 existing entry (keeps existing value, must NOT be overwritten!)
        acc.ledger.addEntry(
          uid,
          LedgerEntry(
            id: 'e_existing',
            type: EntryType.khoroch,
            amountPaisa: 99900,
            description: 'আগের আসল লেখা',
            category: EntryCategory.food,
            source: PaymentSource.cash,
            date: '2026-12-15',
            monthKey: '2026-12',
            createdAt: DateTime(2026, 12, 15, 10),
          ),
        );
        await acc.ledger.flushPendingWrites();

        // 1. Backup with a record BEFORE current openingDate (2026-12-05 < 2026-12-10) -> REFUSED!
        final tooOldBackup = BackupValidator.parseAndValidate(
          jsonEncode({
            'app': 'Lal Khata',
            'backupVersion': 1,
            'profile': {
              'displayName': 'অন্য নাম',
              'openingCashPaisa': 10000,
              'openingBkashPaisa': 0,
              'openingCardPaisa': 0,
              'openingDate': '2026-11-01',
            },
            'entries': [
              {
                'id': 'e_old',
                'type': 'joma',
                'amountPaisa': 10000,
                'description': 'পুরনো',
                'category': '',
                'source': 'cash',
                'date': '2026-12-05',
                'monthKey': '2026-12',
                'createdAt': '2026-12-05T10:00:00.000',
              },
            ],
            'people': [],
            'reconciliations': [],
            'listItems': [],
          }),
        );
        final blockedPlan = await acc.service.planRestore(
          uid: uid,
          backup: tooOldBackup,
        );
        expect(blockedPlan.blockedByOpeningDate, isTrue);
        await expectLater(
          acc.service.executeRestore(uid: uid, plan: blockedPlan),
          throwsA(isA<RestoreBlockedByOpeningDateException>()),
        );
        expect(
          (await acc.ledger.watchMonthEntries(uid, '2026-12').first).length,
          1,
        );

        // 2. Backup after openingDate with:
        //    - e_existing (linked to a NEW txn t_linked -> BOTH must be skipped!)
        //    - e_missing (must be added!)
        final mergeBackup = BackupValidator.parseAndValidate(
          jsonEncode({
            'app': 'Lal Khata',
            'backupVersion': 1,
            'profile': {
              'displayName': 'অন্য নাম',
              'openingCashPaisa': 100, // MUST NOT overwrite 500000
              'openingBkashPaisa': 0,
              'openingCardPaisa': 0,
              'openingDate': '2026-12-10',
            },
            'entries': [
              {
                'id': 'e_existing',
                'type': 'joma',
                'amountPaisa': 10000, // Different from 99900 -> MUST NOT overwrite!
                'description': 'বদলে দেওয়া লেখা',
                'category': '',
                'source': 'cash',
                'date': '2026-12-15',
                'monthKey': '2026-12',
                'createdAt': '2026-12-15T10:00:00.000',
              },
              {
                'id': 'e_missing',
                'type': 'joma',
                'amountPaisa': 20000,
                'description': 'হারানো লেখা ফিরে এল',
                'category': '',
                'source': 'cash',
                'date': '2026-12-18',
                'monthKey': '2026-12',
                'createdAt': '2026-12-18T10:00:00.000',
              },
            ],
            'people': [
              {
                'id': 'p_new',
                'name': 'নতুন ব্যক্তি',
                'phone': '',
                'note': '',
                'isOngoing': false,
                'archived': false,
                'txns': [
                  {
                    'id': 't_linked_to_existing',
                    'amountPaisa': 10000,
                    'deltaPaisa': -10000,
                    'kind': 'received',
                    'description': 'আদায়',
                    'date': '2026-12-15',
                    'createdAt': '2026-12-15T10:00:00.000',
                    'ledgerEntryId': 'e_existing',
                  },
                ],
              },
            ],
            'reconciliations': [],
            'listItems': [],
          }),
        );

        final mergePlan = await acc.service.planRestore(
          uid: uid,
          backup: mergeBackup,
        );
        expect(mergePlan.blockedByOpeningDate, isFalse);
        expect(mergePlan.willImportOpeningBalances, isFalse);
        expect(mergePlan.entriesToAdd.map((e) => e.id), ['e_missing']);
        expect(mergePlan.txnsToAdd, isEmpty); // Linked pair skipped together!
        expect(mergePlan.skippedEntries, 1);
        expect(mergePlan.skippedTxns, 1);

        await acc.service.executeRestore(uid: uid, plan: mergePlan);

        final profileAfter = (await acc.ledger.watchProfile(uid).first)!;
        expect(profileAfter.openingCashPaisa, 500000); // Preserved!
        final entriesAfter = await acc.ledger
            .watchMonthEntries(uid, '2026-12')
            .first;
        expect(entriesAfter.length, 2);
        final kept = entriesAfter.firstWhere((e) => e.id == 'e_existing');
        expect(kept.amountPaisa, 99900); // Never overwritten!
        expect(kept.description, 'আগের আসল লেখা');
      },
    );

    testWidgets(
      'Settings UI shows backup download (with exact warning) and restore preview on Android and Web',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const uid = 'ui-backup-user';
        final acc = await createEncryptedAccount(
          uid: uid,
          dekSeed: 73,
          initialProfile: const UserLedgerProfile(
            displayName: 'রফিক',
            openingCashPaisa: 100000,
            openingDate: '2026-12-01',
          ),
        );
        addTearDown(acc.ledger.dispose);

        final dekStorage = InMemoryDekStorage();
        await dekStorage.setRememberOnDevice(uid, true);
        await dekStorage.writeDek(uid, acc.dek);

        final exporter = _FakeBackupExporter();
        final backupJsonFromOther = jsonEncode({
          'app': 'Lal Khata',
          'backupVersion': 1,
          'accountUid': 'other-uid-999',
          'exportedAt': '2026-12-25T10:00:00.000',
          'profile': {
            'displayName': 'রফিক',
            'openingCashPaisa': 250000,
            'openingBkashPaisa': 0,
            'openingCardPaisa': 0,
            'openingDate': '2026-12-01',
          },
          'entries': [
            {
              'id': 'ui_e1',
              'type': 'joma',
              'amountPaisa': 75000,
              'description': 'বোনাস',
              'category': '',
              'source': 'cash',
              'date': '2026-12-20',
              'monthKey': '2026-12',
              'createdAt': '2026-12-20T10:00:00.000',
            },
          ],
          'people': [],
          'reconciliations': [],
          'listItems': [],
        });
        final picker = _FakeBackupFilePicker(nextJson: backupJsonFromOther);
        final authRepo = DemoAuthRepository(
          initialUser: const AppUser(
            uid: uid,
            email: 'rafiq@example.com',
            displayName: 'রফিক',
          ),
        );
        addTearDown(authRepo.dispose);

        // Verify on BOTH Web (unlocked session DEK in memory) and Android (cached DEK)!
        final container = ProviderContainer(
          overrides: [
            firebaseReadyProvider.overrideWithValue(true),
            e2eeEnabledProvider.overrideWithValue(true),
            firestoreInstanceProvider.overrideWithValue(acc.fs),
            khataCryptoServiceProvider.overrideWithValue(crypto),
            dekStorageProvider.overrideWithValue(dekStorage),
            authRepositoryProvider.overrideWithValue(authRepo),
            backupExporterProvider.overrideWithValue(exporter),
            backupFilePickerProvider.overrideWithValue(picker),
            platformCapabilitiesProvider.overrideWithValue(
              PlatformCapabilities.web(),
            ),
            clockProvider.overrideWithValue(
              () => DateTime(2026, 12, 27, 15, 0),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              scaffoldMessengerKey: rootScaffoldMessengerKey,
              locale: const Locale('bn'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              home: const CoverScreen(),
            ),
          ),
        );

        // Unlock vault in Web session memory (mirrors real VaultUnlockScreen)
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 60));
          await container
              .read(encryptionVaultProvider.notifier)
              .unlockWithPassphrase(
                passphrase: 'Restore-Secret-Passphrase-99!',
                rememberOnDevice: false,
              );
          await Future<void>.delayed(const Duration(milliseconds: 60));
        });
        await tester.pumpAndSettle();

        // Open Settings sheet
        await tester.tap(find.byKey(const ValueKey('cover_name_row')));
        await tester.pumpAndSettle();

        // Both download & restore rows exist on Web
        final dlRow = find.byKey(const ValueKey('settings_backup_download_row'));
        final restoreRow = find.byKey(
          const ValueKey('settings_backup_restore_row'),
        );
        await tester.ensureVisible(dlRow);
        expect(find.text('ব্যাকআপ ডাউনলোড করুন (JSON)'), findsOneWidget);
        expect(
          find.text(
            'এই ফাইলে আপনার হিসাব খোলা অবস্থায় থাকবে। নিরাপদ জায়গায় রাখুন।',
          ),
          findsOneWidget,
        );
        expect(find.text('ব্যাকআপ থেকে ফেরত আনুন'), findsOneWidget);

        // 1. Download flow shows exact warning dialog -> exports JSON
        await tester.tap(dlRow);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('backup_download_warning_text')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('backup_download_confirm_btn')),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pumpAndSettle();
        expect(exporter.calls, 1);

        // 2. Restore flow shows preview (counts, date range, deleted-records notice, different-account warning)
        await tester.ensureVisible(restoreRow);
        await tester.tap(restoreRow);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('restore_preview_sheet')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('restore_preview_counts')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('restore_preview_date_range')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('restore_deleted_return_notice')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('restore_diff_account_warning')),
          findsOneWidget,
        );

        // Confirm restore
        final confirmBtn = find.byKey(const ValueKey('restore_confirm_btn'));
        await tester.ensureVisible(confirmBtn);
        await tester.tap(confirmBtn);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();

        final restoredEntries = await acc.ledger
            .watchMonthEntries(uid, '2026-12')
            .first;
        expect(restoredEntries.map((e) => e.id), ['ui_e1']);
      },
    );
  });

  group('Feature B — Polite বাকি Reminder (মনে করিয়ে দিন)', () {
    testWidgets(
      'shows "মনে করিয়ে দিন" ONLY when money is owed to user, prefills exact editable template, and shares/copies without saving or logging',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final capturedLogs = <String>[];
        final origDebugPrint = debugPrint;
        debugPrint = (String? msg, {int? wrapWidth}) {
          if (msg != null) capturedLogs.add(msg);
        };
        addTearDown(() => debugPrint = origDebugPrint);

        final authRepo = DemoAuthRepository(
          initialUser: DemoAuthRepository.defaultDemoUser,
        );
        final bakiRepo = InMemoryBakiRepository();
        addTearDown(() {
          authRepo.dispose();
          bakiRepo.dispose();
        });

        // Add a settled person (balance == 0) too to assert button is absent for settled!
        bakiRepo.addPersonWithTxn(
          uid: DemoAuthRepository.defaultDemoUser.uid,
          name: 'শোধ ব্যক্তি',
          phone: '',
          note: 'শেষ',
          amountPaisa: 10000,
          direction: BakiDirection.pabo,
          dateKey: '2026-12-20',
        );
        final peopleInitial = await bakiRepo
            .watchPeople(DemoAuthRepository.defaultDemoUser.uid)
            .first;
        final settledTarget = peopleInitial.firstWhere(
          (p) => p.name == 'শোধ ব্যক্তি',
        );
        bakiRepo.addTxnToPerson(
          uid: DemoAuthRepository.defaultDemoUser.uid,
          person: settledTarget,
          amountPaisa: 10000,
          deltaPaisa: -10000,
          kind: BakiTxnKind.received,
          description: 'শোধ',
          dateKey: '2026-12-21',
        );

        final shareSpy = _SpyTextShareGateway(
          result: TextShareResult.copiedToClipboard,
        );

        // Test on Web (no SMS, no phone required!)
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              firebaseReadyProvider.overrideWithValue(false),
              e2eeEnabledProvider.overrideWithValue(false),
              authRepositoryProvider.overrideWithValue(authRepo),
              bakiRepositoryProvider.overrideWithValue(bakiRepo),
              textShareGatewayProvider.overrideWithValue(shareSpy),
              platformCapabilitiesProvider.overrideWithValue(
                PlatformCapabilities.web(),
              ),
              clockProvider.overrideWithValue(
                () => DateTime(2026, 12, 21, 15, 0),
              ),
            ],
            child: MaterialApp(
              scaffoldMessengerKey: rootScaffoldMessengerKey,
              locale: const Locale('bn'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              home: const BakiScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. First person (তানভীর ভাই, পabo ৳ ১,২০০) is expanded -> "মনে করিয়ে দিন" IS shown!
        final tanvirRemindBtn = find.byKey(
          const ValueKey('baki_polite_reminder_person-tanvir'),
        );
        expect(tanvirRemindBtn, findsOneWidget);
        expect(find.text('মনে করিয়ে দিন'), findsOneWidget);

        // Open editable reminder sheet
        await tester.ensureVisible(tanvirRemindBtn);
        await tester.tap(tanvirRemindBtn);
        await tester.pumpAndSettle();

        final fieldFinder = find.byKey(
          const ValueKey('baki_reminder_message_field'),
        );
        expect(fieldFinder, findsOneWidget);
        final prefilled = tester.widget<TextField>(fieldFinder).controller!.text;
        expect(
          prefilled,
          'তানভীর ভাই, কেমন আছেন? আমার হিসাবে আপনার কাছে ৳ ১,২০০ বাকি আছে। সুবিধামতো দিয়ে দিলে ভালো হয়। ধন্যবাদ।',
        );

        // User edits the message and shares -> Web clipboard fallback snackbar shown
        const edited =
            'তানভীর ভাই, কেমন আছেন? আমার হিসাবে আপনার কাছে ৳ ১,২০০ বাকি আছে। কাল দেখা হলে দেবেন। ধন্যবাদ।';
        await tester.enterText(fieldFinder, edited);
        await tester.tap(
          find.byKey(const ValueKey('baki_reminder_share_btn')),
        );
        await tester.pumpAndSettle();

        expect(shareSpy.sharedTexts, [edited]);
        expect(find.text('মেসেজ কপি করা হয়েছে'), findsOneWidget);
        // Never logged!
        expect(capturedLogs.join('\n'), isNot(contains('১,২০০')));
        expect(capturedLogs.join('\n'), isNot(contains(edited)));

        // 2. Person with NO phone who owes the user (সাদিয়া, pabo ৳ ৫০০) -> STILL shows "মনে করিয়ে দিন"!
        final sadiaHeader = find.text('সাদিয়া');
        await tester.ensureVisible(sadiaHeader);
        await tester.tap(sadiaHeader);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('baki_polite_reminder_person-sadia')),
          findsOneWidget,
        );

        // 3. Person the user owes (মুদির দোকান, দেবো ৳ ৮০০) -> MUST NOT show "মনে করিয়ে দিন"!
        final groceryHeader = find.text('মুদির দোকান');
        await tester.ensureVisible(groceryHeader);
        await tester.tap(groceryHeader);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('baki_polite_reminder_person-grocery')),
          findsNothing,
        );
        expect(find.text('মনে করিয়ে দিন'), findsNothing);

        // 4. Settled person (balance == 0) -> MUST NOT show "মনে করিয়ে দিন"!
        expect(
          find.byKey(ValueKey('baki_polite_reminder_${settledTarget.id}')),
          findsNothing,
        );
      },
    );
  });

  group('Platform Channel Gateways — Backup Export/Picker & Text Share', () {
    test(
      'mobile MethodChannels invoke saveBackupJson, pickBackupJson (with TOO_LARGE), shareText, and fall back safely on MissingPluginException',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        const backupChannel = MethodChannel('com.lal_khata/backup_export');
        const shareChannel = MethodChannel('com.lal_khata/text_share');
        const clipboardChannel = SystemChannels.platform;

        final calls = <String>[];
        String? clipboardData;
        var throwTooLarge = false;
        var simulateMissingPlugin = false;

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(backupChannel, (call) async {
              calls.add('backup:${call.method}');
              if (simulateMissingPlugin) {
                throw MissingPluginException('not implemented');
              }
              if (call.method == 'saveBackupJson') return true;
              if (call.method == 'pickBackupJson') {
                if (throwTooLarge) {
                  throw PlatformException(code: 'TOO_LARGE');
                }
                return '{"app":"Lal Khata"}';
              }
              return null;
            });
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(shareChannel, (call) async {
              calls.add('share:${call.method}');
              if (simulateMissingPlugin) {
                throw MissingPluginException('not implemented');
              }
              return true;
            });
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(clipboardChannel, (call) async {
              if (call.method == 'Clipboard.setData') {
                final args = Map<Object?, Object?>.from(call.arguments as Map);
                clipboardData = args['text'] as String?;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(backupChannel, null);
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(shareChannel, null);
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(clipboardChannel, null);
        });

        final container = ProviderContainer();
        addTearDown(container.dispose);

        final exporter = container.read(backupExporterProvider);
        final picker = container.read(backupFilePickerProvider);
        final sharer = container.read(textShareGatewayProvider);

        // 1. Android happy path
        await exporter.exportJson(
          fileName: 'lal_khata_backup_2026-12-27.json',
          jsonContent: '{"app":"Lal Khata"}',
        );
        expect(await picker.pickJsonFile(), '{"app":"Lal Khata"}');
        expect(
          await sharer.shareText('Reminder message'),
          TextShareResult.shared,
        );
        expect(calls, [
          'backup:saveBackupJson',
          'backup:pickBackupJson',
          'share:shareText',
        ]);

        // 2. TOO_LARGE error maps to BackupValidationException(fileTooLarge)
        throwTooLarge = true;
        await expectLater(
          picker.pickJsonFile(),
          throwsA(
            isA<BackupValidationException>().having(
              (e) => e.code,
              'code',
              BackupValidationErrorCode.fileTooLarge,
            ),
          ),
        );

        // 3. MissingPluginException (e.g., unimplemented native channel on iOS/desktop)
        //    degrades gracefully: picker returns null, share & export copy to clipboard!
        throwTooLarge = false;
        simulateMissingPlugin = true;
        expect(await picker.pickJsonFile(), isNull);
        expect(
          await sharer.shareText('Fallback reminder'),
          TextShareResult.copiedToClipboard,
        );
        expect(clipboardData, 'Fallback reminder');
        await exporter.exportJson(
          fileName: 'backup.json',
          jsonContent: '{"fallback":true}',
        );
        expect(clipboardData, '{"fallback":true}');
      },
    );
  });
}
