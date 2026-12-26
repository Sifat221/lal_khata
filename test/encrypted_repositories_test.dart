import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lal_khata/app.dart';
import 'package:lal_khata/core/crypto/khata_crypto.dart';
import 'package:lal_khata/core/utils/bangla_formatters.dart';
import 'package:lal_khata/features/auth/data/auth_repository.dart';
import 'package:lal_khata/features/auth/domain/app_user.dart';
import 'package:lal_khata/features/auth/presentation/auth_providers.dart';
import 'package:lal_khata/features/baki/domain/baki_models.dart';
import 'package:lal_khata/features/encryption/data/dek_storage.dart';
import 'package:lal_khata/features/encryption/data/encrypted_baki_repository.dart';
import 'package:lal_khata/features/encryption/data/encrypted_bazar_list_repository.dart';
import 'package:lal_khata/features/encryption/data/encrypted_codecs.dart';
import 'package:lal_khata/features/encryption/data/encrypted_ledger_repository.dart';
import 'package:lal_khata/features/encryption/data/encrypted_milan_repository.dart';
import 'package:lal_khata/features/encryption/presentation/encryption_providers.dart';
import 'package:lal_khata/features/ledger/domain/ledger_models.dart';
import 'package:lal_khata/features/milan/domain/milan_models.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    Uint8List.fromList(List<int>.generate(32, (i) => (i * 11 + 5) & 0xFF)),
  );
  const uid = 'u-enc-1';

  Future<E2eeKeyEnvelope> makeEnvelope() => crypto.createKeyEnvelope(
    uid: uid,
    dek: dek,
    passphrase: 'Test-Passphrase-Alpha-99!',
    recoveryCode: 'ABCD-EFGH-JKLM-NPQR-STUVW-XYZ23',
  );

  group('Step 3 — Encrypted repositories CRUD & ciphertext guarantees', () {
    test(
      'encrypts all 7 collections, hides plaintext, and updates summaries on edit/move/delete',
      () async {
        final fs = FakeFirebaseFirestore();
        final env = await makeEnvelope();
        DateTime clock() => DateTime(2026, 12, 21, 10, 0);

        final ledgerRepo = EncryptedFirestoreLedgerRepository(
          firestore: fs,
          crypto: crypto,
          dek: dek,
          envelopeGetter: () => env,
          clock: clock,
          selfHealDebounce: const Duration(milliseconds: 20),
        );
        addTearDown(ledgerRepo.dispose);
        final bakiRepo = EncryptedFirestoreBakiRepository(
          firestore: fs,
          crypto: crypto,
          dek: dek,
          ledgerRepository: ledgerRepo,
          clock: clock,
        );
        final milanRepo = EncryptedFirestoreMilanRepository(
          firestore: fs,
          crypto: crypto,
          dek: dek,
          ledgerRepository: ledgerRepo,
          clock: clock,
        );
        final bazarRepo = EncryptedFirestoreBazarListRepository(
          firestore: fs,
          crypto: crypto,
          dek: dek,
          clock: clock,
        );

        // 1. Save encrypted user profile
        const profile = UserLedgerProfile(
          displayName: 'রফিকুল ইসলাম',
          openingCashPaisa: 300000,
          openingBkashPaisa: 400000,
          openingCardPaisa: 100000,
          openingDate: '2026-11-01',
        );
        ledgerRepo.saveProfile(uid, profile);
        await ledgerRepo.flushPendingWrites();

        final rawUser = (await fs.collection('users').doc(uid).get()).data()!;
        expect(rawUser['v'], 2);
        expect(rawUser['ct'], isA<String>());
        expect(jsonEncode(rawUser['ct']), isNot(contains('রফিকুল')));
        expect(rawUser.containsKey('displayName'), isFalse);
        expect(rawUser.containsKey('openingCashPaisa'), isFalse);
        final loadedProfile = await ledgerRepo.watchProfile(uid).first;
        expect(loadedProfile, profile);

        // 2. Add, edit (including cross-month move), and delete entries
        ledgerRepo.addEntry(
          uid,
          LedgerEntry(
            id: '',
            type: EntryType.joma,
            amountPaisa: 50000,
            description: 'ফ্রিল্যান্স বিল',
            category: null,
            source: PaymentSource.bkash,
            date: '2026-12-21',
            monthKey: '2026-12',
            createdAt: DateTime(2026, 12, 21, 9, 0),
          ),
        );
        final e2 = ledgerRepo.addEntry(
          uid,
          LedgerEntry(
            id: '',
            type: EntryType.khoroch,
            amountPaisa: 20000,
            description: 'সকালের নাস্তা',
            category: EntryCategory.food,
            source: PaymentSource.cash,
            date: '2026-12-21',
            monthKey: '2026-12',
            createdAt: DateTime(2026, 12, 21, 9, 30),
          ),
        );
        await ledgerRepo.flushPendingWrites();

        final rawEntry = (await fs
                .collection('users')
                .doc(uid)
                .collection('entries')
                .doc(e2.id)
                .get())
            .data()!;
        expect(rawEntry['v'], 2);
        expect(rawEntry['date'], '2026-12-21');
        expect(rawEntry['monthKey'], '2026-12');
        expect(rawEntry.containsKey('amountPaisa'), isFalse);
        expect(rawEntry.containsKey('description'), isFalse);
        expect(rawEntry.containsKey('category'), isFalse);

        // Move e2 from 2026-12 to 2026-11 and change amount 200 -> 350
        final e2Moved = e2.copyWith(
          amountPaisa: 35000,
          date: '2026-11-15',
          monthKey: '2026-11',
        );
        ledgerRepo.updateEntry(uid, previous: e2, next: e2Moved);
        await ledgerRepo.flushPendingWrites();

        final summaries = await ledgerRepo.watchMonthSummaries(uid).first;
        expect(summaries.length, 2);
        final nov = summaries.firstWhere((s) => s.monthKey == '2026-11');
        final dec = summaries.firstWhere((s) => s.monthKey == '2026-12');
        expect(nov.totalKhorochPaisa, 35000);
        expect(nov.cashKhorochPaisa, 35000);
        expect(dec.totalJomaPaisa, 50000);
        expect(dec.totalKhorochPaisa, 0);

        // Rebuild from scratch must match stored encrypted summaries identically
        final rebuilt = await ledgerRepo.rebuildMonthSummaries(uid);
        expect(rebuilt, summaries);

        // Delete moved entry -> 2026-11 summary deleted
        ledgerRepo.deleteEntry(uid, e2Moved);
        await ledgerRepo.flushPendingWrites();
        final afterDelete = await ledgerRepo.watchMonthSummaries(uid).first;
        expect(afterDelete.map((s) => s.monthKey), ['2026-12']);

        // 3. Baki client-side balances + linked entry consistency
        bakiRepo.addPersonWithTxn(
          uid: uid,
          name: 'তানভীর ভাই',
          phone: '01711112222',
          note: 'মেসের বাজার',
          amountPaisa: 100000,
          direction: BakiDirection.pabo,
          dateKey: '2026-12-21',
        );
        await bakiRepo.flushPendingWrites();

        final people1 = await bakiRepo.watchPeople(uid).first;
        expect(people1.length, 1);
        final person = people1.single;
        expect(person.name, 'তানভীর ভাই');
        expect(person.netBalancePaisa, 100000);

        // Verify raw person doc has ZERO plaintext name/phone/balance
        final rawPerson = (await fs
                .collection('users')
                .doc(uid)
                .collection('people')
                .doc(person.id)
                .get())
            .data()!;
        expect(rawPerson['v'], 2);
        expect(rawPerson.containsKey('name'), isFalse);
        expect(rawPerson.containsKey('phone'), isFalse);
        expect(rawPerson.containsKey('netBalancePaisa'), isFalse);

        // Partial payment 400 linked to ledger
        bakiRepo.addTxnToPerson(
          uid: uid,
          person: person,
          amountPaisa: 40000,
          deltaPaisa: -40000,
          kind: BakiTxnKind.received,
          description: 'আংশিক পরিশোধ',
          dateKey: '2026-12-21',
          linkedLedgerEntry: LedgerEntry(
            id: '',
            type: EntryType.joma,
            amountPaisa: 40000,
            description: 'তানভীর ভাই — বাকি আদায়',
            source: PaymentSource.cash,
            date: '2026-12-21',
            monthKey: '2026-12',
            createdAt: DateTime(2026, 12, 21, 11, 0),
          ),
        );
        await bakiRepo.flushPendingWrites();

        final people2 = await bakiRepo.watchPeople(uid).first;
        expect(people2.single.netBalancePaisa, 60000);
        final decAfterSettle = (await ledgerRepo.watchMonthSummaries(uid).first)
            .firstWhere((s) => s.monthKey == '2026-12');
        expect(decAfterSettle.totalJomaPaisa, 90000); // 500 + 400
        expect(decAfterSettle.cashJomaPaisa, 40000);

        // Edit linked txn 400 -> 300
        final txns = await bakiRepo.watchPersonTxns(uid, person.id).first;
        final settleTxn = txns.firstWhere((t) => t.kind == BakiTxnKind.received);
        expect(settleTxn.hasLinkedLedgerEntry, isTrue);
        bakiRepo.updateTxn(
          uid: uid,
          person: people2.single,
          previous: settleTxn,
          newAmountPaisa: 30000,
          newDescription: 'সংশোধিত আদায়',
        );
        await bakiRepo.flushPendingWrites();
        expect((await bakiRepo.watchPeople(uid).first).single.netBalancePaisa, 70000);
        final decAfterEdit = (await ledgerRepo.watchMonthSummaries(uid).first)
            .firstWhere((s) => s.monthKey == '2026-12');
        expect(decAfterEdit.totalJomaPaisa, 80000); // 500 + 300

        // Delete linked txn -> restores balance to 1,000 & reverses ledger
        final txnsAfterEdit = await bakiRepo.watchPersonTxns(uid, person.id).first;
        final editedTxn = txnsAfterEdit.firstWhere(
          (t) => t.id == settleTxn.id,
        );
        bakiRepo.deleteTxn(uid: uid, person: people2.single, txn: editedTxn);
        await bakiRepo.flushPendingWrites();
        expect((await bakiRepo.watchPeople(uid).first).single.netBalancePaisa, 100000);
        final decAfterTxnDel = (await ledgerRepo.watchMonthSummaries(uid).first)
            .firstWhere((s) => s.monthKey == '2026-12');
        expect(decAfterTxnDel.totalJomaPaisa, 50000);

        // 4. Milan encrypted reconciliation + sealCount on encrypted monthSummary
        final rec = ReconciliationRecord(
          date: '2026-12-21',
          monthKey: '2026-12',
          bookPaisa: 300000,
          countedPaisa: 300000,
          noteCounts: const {1000: 3, 500: 0, 100: 0, 50: 0, 20: 0, 10: 0},
          sealed: true,
          createdAt: DateTime(2026, 12, 21, 18, 0),
        );
        milanRepo.saveReconciliation(uid, rec);
        await milanRepo.flushPendingWrites();

        final rawRec = (await fs
                .collection('users')
                .doc(uid)
                .collection('reconciliations')
                .doc('2026-12-21')
                .get())
            .data()!;
        expect(rawRec['v'], 2);
        expect(rawRec['date'], '2026-12-21');
        expect(rawRec['monthKey'], '2026-12');
        expect(rawRec.containsKey('bookPaisa'), isFalse);
        expect(rawRec.containsKey('noteCounts'), isFalse);

        final loadedRec = await milanRepo
            .watchReconciliation(uid, '2026-12-21')
            .first;
        expect(loadedRec?.sealed, isTrue);
        expect(loadedRec?.countedPaisa, 300000);

        final rawDecSummarySnap = await fs
            .collection('users')
            .doc(uid)
            .collection('monthSummaries')
            .doc('2026-12')
            .get();
        final decodedSummary = await EncryptedDocumentCodecs.decodeMonthSummary(
          crypto: crypto,
          dek: dek,
          uid: uid,
          snap: rawDecSummarySnap,
        );
        expect(decodedSummary.sealCount, 1);

        // 5. Bazar list encrypted CRUD
        final item = bazarRepo.addItem(
          uid,
          name: 'চাল ৫ কেজি',
          estimatePaisa: 35000,
        );
        await bazarRepo.flushPendingWrites();
        bazarRepo.toggleChecked(uid, itemId: item.id, checked: true);
        await bazarRepo.flushPendingWrites();

        final rawItem = (await fs
                .collection('users')
                .doc(uid)
                .collection('listItems')
                .doc(item.id)
                .get())
            .data()!;
        expect(rawItem['v'], 2);
        expect(rawItem.containsKey('name'), isFalse);
        expect(rawItem.containsKey('estimatePaisa'), isFalse);
        expect(rawItem.containsKey('checked'), isFalse);

        final items = await bazarRepo.watchItems(uid).first;
        expect(items.single.name, 'চাল ৫ কেজি');
        expect(items.single.estimatePaisa, 35000);
        expect(items.single.checked, isTrue);
      },
    );

    test(
      'self-healing recomputes and rewrites stale or missing encrypted monthSummary',
      () async {
        final fs = FakeFirebaseFirestore();
        final env = await makeEnvelope();
        final repo = EncryptedFirestoreLedgerRepository(
          firestore: fs,
          crypto: crypto,
          dek: dek,
          envelopeGetter: () => env,
          clock: () => DateTime(2026, 12, 21),
          selfHealDebounce: const Duration(milliseconds: 30),
        );
        addTearDown(repo.dispose);

        // Seed 2 encrypted entries directly without creating monthSummaries/2026-12
        final e1 = LedgerEntry(
          id: 'sh1',
          type: EntryType.joma,
          amountPaisa: 100000,
          description: 'বেতন',
          source: PaymentSource.bkash,
          date: '2026-12-05',
          monthKey: '2026-12',
          createdAt: DateTime(2026, 12, 5),
        );
        final e2 = LedgerEntry(
          id: 'sh2',
          type: EntryType.khoroch,
          amountPaisa: 25000,
          description: 'বাজার',
          category: EntryCategory.bazar,
          source: PaymentSource.cash,
          date: '2026-12-10',
          monthKey: '2026-12',
          createdAt: DateTime(2026, 12, 10),
        );
        final entriesCol = fs
            .collection('users')
            .doc(uid)
            .collection('entries');
        await entriesCol.doc(e1.id).set(
          await EncryptedDocumentCodecs.encodeEntry(
            crypto: crypto,
            dek: dek,
            uid: uid,
            entry: e1,
          ),
        );
        await entriesCol.doc(e2.id).set(
          await EncryptedDocumentCodecs.encodeEntry(
            crypto: crypto,
            dek: dek,
            uid: uid,
            entry: e2,
          ),
        );

        // Subscribe to summaries + month entries (missing summary triggers self-heal)
        final subSummaries = repo.watchMonthSummaries(uid).listen((_) {});
        final subEntries = repo.watchMonthEntries(uid, '2026-12').listen((_) {});
        addTearDown(subSummaries.cancel);
        addTearDown(subEntries.cancel);

        await Future<void>.delayed(const Duration(milliseconds: 120));
        await repo.flushPendingWrites();

        final healedSnap = await fs
            .collection('users')
            .doc(uid)
            .collection('monthSummaries')
            .doc('2026-12')
            .get();
        expect(healedSnap.exists, isTrue);
        final healed = await EncryptedDocumentCodecs.decodeMonthSummary(
          crypto: crypto,
          dek: dek,
          uid: uid,
          snap: healedSnap,
        );
        expect(healed.summary.totalJomaPaisa, 100000);
        expect(healed.summary.totalKhorochPaisa, 25000);
        expect(healed.categoryKhorochPaisa['bazar'], 25000);
      },
    );
  });

  group('Change A — 5,000 old entries read-count verification', () {
    testWidgets(
      'opening app with 5,000 old entries reads <= (months + current entries + small constant)',
      (tester) async {
        final fs = FakeFirebaseFirestore();
        final env = await makeEnvelope();
        final storage = InMemoryDekStorage();
        await storage.setRememberOnDevice(uid, true);
        await storage.writeDek(uid, dek);

        // Build 25 past months: 2024-11 through 2026-11 (200 entries each = 5,000 old entries)
        const oldMonthsCount = 25;
        const entriesPerOldMonth = 200;
        const currentMonthEntriesCount = 5;

        await tester.runAsync(() async {
          final userDoc = fs.collection('users').doc(uid);
          const profile = UserLedgerProfile(
            displayName: 'সাজিদ',
            openingCashPaisa: 100000, // ৳ 1,000
            openingBkashPaisa: 0,
            openingCardPaisa: 0,
            openingDate: '2024-11-01',
          );
          await userDoc.set(
            await EncryptedDocumentCodecs.encodeUserProfile(
              crypto: crypto,
              dek: dek,
              uid: uid,
              profile: profile,
              envelope: env,
              updatedAt: DateTime(2026, 12, 21),
            ),
          );

          // Pre-encrypt one representative old-month entry template ciphertext
          // per month and seed 5,000 genuine v2-schema documents across 25 old months
          // (200 per month: each ৳ 10 joma = +৳ 2,000/month -> +৳ 50,000 across 25 months).
          final entriesCol = userDoc.collection('entries');
          final summariesCol = userDoc.collection('monthSummaries');
          final sampleCt = await crypto.encryptJson(
            dek: dek,
            uid: uid,
            collectionPath: 'entries',
            docId: 'old-sample',
            payload: const {
              'type': 'joma',
              'amountPaisa': 1000,
              'description': 'পুরোনো জমা',
              'category': '',
              'source': 'cash',
              'date': '2024-11-01',
              'monthKey': '2024-11',
              'createdAtMs': 1730419200000,
            },
          );

          var year = 2024;
          var month = 11;
          for (var m = 0; m < oldMonthsCount; m++) {
            final mk =
                '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';
            final batch = fs.batch();
            for (var i = 0; i < entriesPerOldMonth; i++) {
              final day = ((i % 28) + 1).toString().padLeft(2, '0');
              final dateKey = '$mk-$day';
              batch.set(entriesCol.doc('old_${m}_$i'), {
                'v': kSchemaVersionV2,
                'ct': sampleCt,
                'date': dateKey,
                'monthKey': mk,
                'createdAt': Timestamp.fromDate(DateTime(year, month, 1)),
              });
            }
            // Write matching encrypted monthSummary for this past month
            final payload = EncryptedMonthSummaryPayload(
              summary: MonthSummary(
                monthKey: mk,
                totalJomaPaisa: entriesPerOldMonth * 1000, // 200 * ৳10 = ৳2,000
                cashJomaPaisa: entriesPerOldMonth * 1000,
                entryCount: entriesPerOldMonth,
              ),
              categoryKhorochPaisa: const {},
              categoryJomaPaisa: const {'other': entriesPerOldMonth * 1000},
            );
            batch.set(
              summariesCol.doc(mk),
              await EncryptedDocumentCodecs.encodeMonthSummary(
                crypto: crypto,
                dek: dek,
                uid: uid,
                payload: payload,
                updatedAt: DateTime(year, month, 28),
              ),
            );
            await batch.commit();

            month++;
            if (month > 12) {
              month = 1;
              year++;
            }
          }

          // Seed 5 genuine encrypted entries in current month 2026-12 + its summary
          final decEntries = <LedgerEntry>[];
          final decBatch = fs.batch();
          for (var i = 0; i < currentMonthEntriesCount; i++) {
            final entry = LedgerEntry(
              id: 'dec_$i',
              type: EntryType.khoroch,
              amountPaisa: 5000, // ৳ 50 each -> ৳ 250 total on Dec 21
              description: 'খরচ ${i + 1}',
              category: EntryCategory.food,
              source: PaymentSource.cash,
              date: '2026-12-21',
              monthKey: '2026-12',
              createdAt: DateTime(2026, 12, 21, 9, i),
            );
            decEntries.add(entry);
            decBatch.set(
              entriesCol.doc(entry.id),
              await EncryptedDocumentCodecs.encodeEntry(
                crypto: crypto,
                dek: dek,
                uid: uid,
                entry: entry,
              ),
            );
          }
          final decSummary = EncryptedMonthSummaryPayload.compute(
            monthKey: '2026-12',
            entries: decEntries,
          );
          decBatch.set(
            summariesCol.doc('2026-12'),
            await EncryptedDocumentCodecs.encodeMonthSummary(
              crypto: crypto,
              dek: dek,
              uid: uid,
              payload: decSummary,
              updatedAt: DateTime(2026, 12, 21),
            ),
          );
          await decBatch.commit();
        });

        // Confirm 5,005 entries actually exist in FakeFirebaseFirestore
        final totalSeededEntries = (await fs
                .collection('users')
                .doc(uid)
                .collection('entries')
                .get())
            .docs
            .length;
        expect(totalSeededEntries, 5005);

        // Now boot the REAL app and count every single Firestore document read!
        final readsByCollection = <String, int>{};
        var totalDocsRead = 0;
        final authRepo = DemoAuthRepository(
          initialUser: const AppUser(
            uid: uid,
            email: 'sajid@example.com',
            displayName: 'সাজিদ',
          ),
        );
        addTearDown(authRepo.dispose);

        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              firebaseReadyProvider.overrideWithValue(true),
              e2eeEnabledProvider.overrideWithValue(true),
              firestoreInstanceProvider.overrideWithValue(fs),
              khataCryptoServiceProvider.overrideWithValue(crypto),
              dekStorageProvider.overrideWithValue(storage),
              authRepositoryProvider.overrideWithValue(authRepo),
              clockProvider.overrideWithValue(
                () => DateTime(2026, 12, 21, 14, 0),
              ),
              ledgerReadCounterProvider.overrideWithValue((
                String col,
                int docCount,
              ) {
                readsByCollection[col] =
                    (readsByCollection[col] ?? 0) + docCount;
                totalDocsRead += docCount;
              }),
            ],
            child: const LalKhataApp(),
          ),
        );

        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 120)),
        );
        await tester.pumpAndSettle();

        // Cover renders with user's decrypted name
        expect(find.text('সাজিদ'), findsOneWidget);

        // Open Today's page (2026-12-21)
        await tester.tap(find.text('আজকের পাতা খুলুন'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 120)),
        );
        await tester.pumpAndSettle();

        // Expected carry = opening ৳1,000 + 25 months * ৳2,000 = ৳51,000
        // Expected closing = ৳51,000 - ৳250 = ৳50,750
        expect(
          find.text(BanglaFormatters.formatPaisa(5100000)),
          findsOneWidget,
        );
        expect(
          find.text(BanglaFormatters.formatPaisa(5075000)),
          findsOneWidget,
        );

        // Verify Change A bound:
        // totalDocsRead <= (26 months) + (5 current month entries) + small constant (10)
        // Expected: users (1-2) + monthSummaries (26) + current month entries (5) = ~32-33 docs!
        const maxAllowed =
            (oldMonthsCount + 1) + currentMonthEntriesCount + 10;
        // ignore: avoid_print
        print(
          'CHANGE_A_MEASURED_READS: total=$totalDocsRead breakdown=$readsByCollection '
          '(seededEntries=$totalSeededEntries, bound=$maxAllowed)',
        );
        expect(totalDocsRead, lessThanOrEqualTo(maxAllowed));
        expect(readsByCollection['entries'], currentMonthEntriesCount);
        expect(readsByCollection['monthSummaries'], oldMonthsCount + 1);
      },
    );
  });
}
