import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lal_khata/app.dart';
import 'package:lal_khata/core/crypto/khata_crypto.dart';
import 'package:lal_khata/core/crypto/recovery_code.dart';
import 'package:lal_khata/core/utils/bangla_formatters.dart';
import 'package:lal_khata/features/auth/data/auth_repository.dart';
import 'package:lal_khata/features/auth/domain/app_user.dart';
import 'package:lal_khata/features/auth/presentation/auth_providers.dart';
import 'package:lal_khata/features/baki/presentation/baki_providers.dart';
import 'package:lal_khata/features/bazar_list/presentation/bazar_list_providers.dart';
import 'package:lal_khata/features/encryption/data/dek_storage.dart';
import 'package:lal_khata/features/encryption/data/encrypted_baki_repository.dart';
import 'package:lal_khata/features/encryption/data/encrypted_bazar_list_repository.dart';
import 'package:lal_khata/features/encryption/data/encrypted_ledger_repository.dart';
import 'package:lal_khata/features/encryption/data/encrypted_milan_repository.dart';
import 'package:lal_khata/features/encryption/presentation/encryption_providers.dart';
import 'package:lal_khata/features/ledger/presentation/ledger_providers.dart';
import 'package:lal_khata/features/milan/presentation/milan_providers.dart';
import 'package:lal_khata/features/security/app_lock.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CanaryAuthRepo implements AuthRepository {
  final _controller = StreamController<AppUser?>.broadcast();
  final Map<String, ({String uid, String name, String password})> _users = {};
  AppUser? _current;

  void _emit(AppUser? next) {
    _current = next;
    if (!_controller.isClosed) _controller.add(next);
  }

  @override
  Stream<AppUser?> authStateChanges() async* {
    yield _current;
    yield* _controller.stream;
  }

  @override
  AppUser? get currentUser => _current;

  @override
  Future<AppUser> signUpWithEmail({
    required String name,
    required String email,
    required String password,
  }) async {
    final key = email.trim().toLowerCase();
    final uid = 'canary-uid-${_users.length + 1}';
    _users[key] = (uid: uid, name: name.trim(), password: password);
    final user = AppUser(
      uid: uid,
      email: email.trim(),
      displayName: name.trim(),
      providerKind: AuthProviderKind.password,
    );
    _emit(user);
    return user;
  }

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final rec = _users[email.trim().toLowerCase()];
    if (rec == null || rec.password != password) {
      throw const AuthFailure('wrong-password');
    }
    final user = AppUser(
      uid: rec.uid,
      email: email.trim(),
      displayName: rec.name,
      providerKind: AuthProviderKind.password,
    );
    _emit(user);
    return user;
  }

  @override
  Future<AppUser> signInWithGoogle() async =>
      throw const AuthFailure('cancelled');

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> signOut() async => _emit(null);

  @override
  Future<void> reauthenticateWithPassword(String password) async {}

  @override
  Future<void> reauthenticateWithGoogle() async {}

  @override
  Future<void> validateSession() async {}

  @override
  Future<void> deleteAccount() async => _emit(null);

  void dispose() => _controller.close();
}

class _SpyScreenSecurity implements ScreenSecurityGateway {
  final List<bool> calls = [];

  @override
  Future<void> setSecureFlag(bool enabled) async => calls.add(enabled);
}

Future<void> _settleAsync(WidgetTester tester, [int ms = 80]) async {
  await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await _settleAsync(tester);
}

Future<void> _tapKeypadDigits(
  WidgetTester tester,
  String digits, {
  String prefix = 'keypad',
}) async {
  for (final ch in digits.split('')) {
    final suffix = ch == '.' ? 'dot' : ch;
    final finder = find.byKey(ValueKey('${prefix}_$suffix'));
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pump();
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

  testWidgets(
    'Step 6 — Full E2EE journey + Privacy Canary (zero plaintext in Firestore, zero secret logs, re-unlock verified)',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      SharedPreferences.setMockInitialValues({});

      // Capture all debugPrint output to verify Change D (zero secret logging).
      final capturedLogs = <String>[];
      final origDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) capturedLogs.add(message);
      };
      addTearDown(() => debugPrint = origDebugPrint);

      final fakeFs = FakeFirebaseFirestore();
      final authRepo = _CanaryAuthRepo();
      final dekStorage = InMemoryDekStorage();
      final screenSpy = _SpyScreenSecurity();
      final fastCrypto = KhataCryptoService(
        defaultIterations: 1000,
        minIterations: 1000,
      );
      addTearDown(authRepo.dispose);

      const passphrase = 'Canary-Secret-River-2026!';
      const displayName = 'ক্যানারি ব্যবহারকারী';
      const jomaMemo = 'গোপন টিউশনি আয়';
      const khorochMemo = 'বিরিয়ানি দুপুরের খাবার';
      const bakiPersonName = 'তানভীর চৌধুরী';
      const bakiPhone = '01799887766';
      const bakiNote = 'মেসের গোপন হিসাব';
      const bazarItem1 = 'বাসমতি চাল';
      const bazarItem2 = 'মসুর ডাল';

      final container = ProviderContainer(
        overrides: [
          firebaseReadyProvider.overrideWithValue(true),
          e2eeEnabledProvider.overrideWithValue(true),
          firestoreInstanceProvider.overrideWithValue(fakeFs),
          khataCryptoServiceProvider.overrideWithValue(fastCrypto),
          dekStorageProvider.overrideWithValue(dekStorage),
          authRepositoryProvider.overrideWithValue(authRepo),
          screenSecurityGatewayProvider.overrideWithValue(screenSpy),
          clockProvider.overrideWithValue(
            () => DateTime(2026, 12, 21, 11, 0),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const LalKhataApp(),
        ),
      );
      await _settleAsync(tester);

      // 1. Sign up with email
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('auth_toggle_mode_btn')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth_name_field')),
        displayName,
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth_email_field')),
        'canary@example.com',
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth_password_field')),
        'AuthPass123!',
      );
      await _tapVisible(tester, find.byKey(const ValueKey('auth_submit_btn')));

      // 2. E2EE Passphrase setup + Recovery Code confirmation (with FLAG_SECURE)
      expect(find.text('গোপন পাসফ্রেজ সেট করুন'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('e2ee_setup_pass_field')),
        passphrase,
      );
      await tester.enterText(
        find.byKey(const ValueKey('e2ee_setup_confirm_field')),
        passphrase,
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('e2ee_setup_continue_btn')),
      );

      expect(find.text('রিকভারি কোড সংরক্ষণ করুন'), findsOneWidget);
      expect(screenSpy.calls, contains(true)); // FLAG_SECURE enabled!
      final displayedRecoveryCode = tester
          .widget<SelectableText>(
            find.byKey(const ValueKey('e2ee_recovery_code_text')),
          )
          .data!;
      final groups = RecoveryCode.splitGroups(displayedRecoveryCode);
      int parseGroupIdx(String label) {
        final ascii = BanglaFormatters.toAsciiDigits(label);
        final m = RegExp(r'\d+').firstMatch(ascii)!;
        return int.parse(m.group(0)!) - 1;
      }

      final g1Label = tester
          .widget<TextField>(
            find.byKey(const ValueKey('e2ee_recovery_g1_field')),
          )
          .decoration!
          .labelText!;
      final g2Label = tester
          .widget<TextField>(
            find.byKey(const ValueKey('e2ee_recovery_g2_field')),
          )
          .decoration!
          .labelText!;
      await tester.enterText(
        find.byKey(const ValueKey('e2ee_recovery_g1_field')),
        groups[parseGroupIdx(g1Label)],
      );
      await tester.enterText(
        find.byKey(const ValueKey('e2ee_recovery_g2_field')),
        groups[parseGroupIdx(g2Label)],
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('e2ee_recovery_saved_checkbox')),
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('e2ee_recovery_finish_btn')),
      );

      // Record active DEK base64 for secret-leak assertions later
      final uid = authRepo.currentUser!.uid;
      final activeDekBase64 = container.read(activeDekProvider)!.toBase64();

      // 3. /welcome onboarding -> encrypted users/{uid}
      expect(find.text('স্বাগতম'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('welcome_name_field')),
        displayName,
      );
      await tester.enterText(
        find.byKey(const ValueKey('welcome_cash_field')),
        '3000',
      );
      await tester.enterText(
        find.byKey(const ValueKey('welcome_bkash_field')),
        '4000',
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('welcome_submit_button')),
      );

      // Cover renders decrypted name
      expect(find.text(displayName), findsOneWidget);

      // 4. Today's page: write জমা 500 (cash) & খরচ 200 (cash, খাবার)
      await _tapVisible(tester, find.text('আজকের পাতা খুলুন'));
      await _tapVisible(tester, find.text('লিখুন'));
      await _tapVisible(tester, find.byKey(const ValueKey('write_type_joma')));
      await tester.enterText(
        find.byKey(const ValueKey('write_desc_field')),
        jomaMemo,
      );
      await _tapKeypadDigits(tester, '500');
      await _tapVisible(tester, find.byKey(const ValueKey('write_submit_btn')));

      await _tapVisible(tester, find.text('লিখুন'));
      await tester.enterText(
        find.byKey(const ValueKey('write_desc_field')),
        khorochMemo,
      );
      await _tapKeypadDigits(tester, '200');
      await _tapVisible(tester, find.text('খাবার'));
      await _tapVisible(tester, find.byKey(const ValueKey('write_submit_btn')));

      expect(find.text(jomaMemo), findsOneWidget);
      expect(find.text(khorochMemo), findsOneWidget);
      expect(
        find.text(BanglaFormatters.formatPaisa(730000)),
        findsAtLeastNWidgets(1),
      );

      // 5. Baki: add person with phone & note (pabo 1,000) + linked partial payment 400
      await _tapVisible(tester, find.text('বাকি'));
      await _tapVisible(tester, find.byKey(const ValueKey('baki_add_button')));
      await tester.enterText(
        find.byKey(const ValueKey('baki_add_name')),
        bakiPersonName,
      );
      await tester.enterText(
        find.byKey(const ValueKey('baki_add_phone')),
        bakiPhone,
      );
      await tester.enterText(
        find.byKey(const ValueKey('baki_add_note')),
        bakiNote,
      );
      await tester.enterText(
        find.byKey(const ValueKey('baki_add_amount')),
        '1000',
      );
      await _tapVisible(tester, find.byKey(const ValueKey('baki_add_save')));

      final personId = container.read(bakiPeopleProvider).requireValue.single.id;
      await _tapVisible(tester, find.byKey(ValueKey('baki_settle_$personId')));
      await _tapKeypadDigits(tester, '400', prefix: 'settle_keypad');
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('settle_confirm_btn')),
      );
      expect(container.read(bookCashPaisaProvider).requireValue, 370000);

      // 6. Milan: count 3,700 (3x1000 + 1x500 + 2x100) and stamp seal
      await _tapVisible(tester, find.text('মিলান'));
      for (var i = 0; i < 3; i++) {
        await _tapVisible(tester, find.byKey(const ValueKey('milan_inc_1000')));
      }
      await _tapVisible(tester, find.byKey(const ValueKey('milan_inc_500')));
      for (var i = 0; i < 2; i++) {
        await _tapVisible(tester, find.byKey(const ValueKey('milan_inc_100')));
      }
      expect(find.text('হিসাব মিলেছে'), findsOneWidget);
      await _tapVisible(tester, find.text('সিল দিন'));
      expect(find.text('সিল দেওয়া হয়েছে'), findsOneWidget);

      // 7. Bazar list: add 2 encrypted items
      await _tapVisible(tester, find.text('খাতা'));
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('cover_bazar_list_btn')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('bazar_item_name_field')),
        bazarItem1,
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('bazar_item_estimate_btn')),
      );
      await _tapKeypadDigits(tester, '120', prefix: 'bazar_estimate_kp');
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('bazar_estimate_kp_done')),
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('bazar_item_add_btn')),
      );

      await tester.enterText(
        find.byKey(const ValueKey('bazar_item_name_field')),
        bazarItem2,
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('bazar_item_estimate_btn')),
      );
      await _tapKeypadDigits(tester, '100', prefix: 'bazar_estimate_kp');
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('bazar_estimate_kp_done')),
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('bazar_item_add_btn')),
      );

      // Flush every encrypted repository's pending background writes
      await tester.runAsync(() async {
        await (container.read(ledgerRepositoryProvider)
                as EncryptedFirestoreLedgerRepository)
            .flushPendingWrites();
        await (container.read(bakiRepositoryProvider)
                as EncryptedFirestoreBakiRepository)
            .flushPendingWrites();
        await (container.read(milanRepositoryProvider)
                as EncryptedFirestoreMilanRepository)
            .flushPendingWrites();
        await (container.read(bazarListRepositoryProvider)
                as EncryptedFirestoreBazarListRepository)
            .flushPendingWrites();
      });

      // =======================================================================
      // PRIVACY CANARY: Dump EVERY document in FakeFirebaseFirestore and prove
      // ZERO plaintext values, keys, passphrases, or secrets exist!
      // =======================================================================
      final dumpedDocs = <String, Map<String, dynamic>>{};

      Future<void> collectAll() async {
        final userDoc = fakeFs.collection('users').doc(uid);
        final uSnap = await userDoc.get();
        expect(uSnap.exists, isTrue);
        dumpedDocs['users/$uid'] = uSnap.data()!;
        expect(uSnap.data()!.keys.toSet(), {'v', 'ct', 'e2ee', 'updatedAt'});

        final entries = await userDoc.collection('entries').get();
        expect(entries.docs.length, 3); // joma 500, khoroch 200, linked baki 400
        for (final d in entries.docs) {
          dumpedDocs['entries/${d.id}'] = d.data();
          expect(d.data().keys.toSet(), {
            'v',
            'ct',
            'date',
            'monthKey',
            'createdAt',
          });
        }

        final summaries = await userDoc.collection('monthSummaries').get();
        expect(summaries.docs.length, 1);
        for (final d in summaries.docs) {
          dumpedDocs['monthSummaries/${d.id}'] = d.data();
          expect(d.data().keys.toSet(), {'v', 'ct', 'monthKey', 'updatedAt'});
        }

        final people = await userDoc.collection('people').get();
        expect(people.docs.length, 1);
        for (final p in people.docs) {
          dumpedDocs['people/${p.id}'] = p.data();
          expect(p.data().keys.toSet(), {'v', 'ct', 'updatedAt'});
          final txns = await p.reference.collection('txns').get();
          expect(txns.docs.length, 2);
          for (final t in txns.docs) {
            dumpedDocs['people/${p.id}/txns/${t.id}'] = t.data();
            expect(t.data().keys.toSet(), {'v', 'ct', 'createdAt'});
          }
        }

        final recs = await userDoc.collection('reconciliations').get();
        expect(recs.docs.length, 1);
        for (final d in recs.docs) {
          dumpedDocs['reconciliations/${d.id}'] = d.data();
          expect(d.data().keys.toSet(), {
            'v',
            'ct',
            'date',
            'monthKey',
            'updatedAt',
          });
        }

        final items = await userDoc.collection('listItems').get();
        expect(items.docs.length, 2);
        for (final d in items.docs) {
          dumpedDocs['listItems/${d.id}'] = d.data();
          expect(d.data().keys.toSet(), {'v', 'ct', 'createdAt'});
        }
      }

      await tester.runAsync(collectAll);

      // Every single stored document MUST have v == 2 and bounded base64 ct!
      for (final entry in dumpedDocs.entries) {
        final data = entry.value;
        expect(data['v'], 2, reason: 'Expected v=2 on ${entry.key}');
        final ct = data['ct'];
        expect(ct, isA<String>(), reason: 'Missing ct on ${entry.key}');
        expect(
          (ct as String).length,
          inInclusiveRange(44, 8192),
          reason: 'Out-of-bounds ct on ${entry.key}',
        );
      }

      final rawFirestoreDump = jsonEncode(_jsonSafe(dumpedDocs));

      const forbiddenPlaintext = [
        // Secrets
        passphrase,
        // Personal & financial strings
        displayName,
        jomaMemo,
        khorochMemo,
        bakiPersonName,
        bakiPhone,
        bakiNote,
        bazarItem1,
        bazarItem2,
        'বাকি আদায়',
        'খাবার',
        'বাজার',
        'food',
        'bazar',
        // Financial amounts (both poisha and taka)
        '300000',
        '400000',
        '100000',
        '50000',
        '40000',
        '20000',
        '12000',
        '10000',
        '370000',
        // Plaintext schema v1 field names
        'amountPaisa',
        'description',
        'displayName',
        'openingCashPaisa',
        'openingBkashPaisa',
        'netBalancePaisa',
        'noteCounts',
        'estimatePaisa',
      ];

      for (final forbidden in forbiddenPlaintext) {
        expect(
          rawFirestoreDump,
          isNot(contains(forbidden)),
          reason: 'PRIVACY CANARY LEAK DETECTED in Firestore dump: "$forbidden"',
        );
      }
      expect(rawFirestoreDump, isNot(contains(displayedRecoveryCode)));
      expect(rawFirestoreDump, isNot(contains(activeDekBase64)));

      // Change D: Scan all captured logs for zero leaked secrets or plaintext
      final allLogs = capturedLogs.join('\n');
      for (final secret in [
        passphrase,
        displayedRecoveryCode,
        activeDekBase64,
        jomaMemo,
        khorochMemo,
        bakiPhone,
        bakiPersonName,
      ]) {
        expect(
          allLogs,
          isNot(contains(secret)),
          reason: 'SECRET LEAK DETECTED in captured logs: "$secret"',
        );
      }

      // 8. Sign out -> DEK wiped -> sign in again -> VaultUnlockScreen -> unlock -> data intact!
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('bazar_list_back_btn')),
      );
      await _tapVisible(tester, find.byKey(const ValueKey('cover_name_row')));
      await _tapVisible(tester, find.byKey(const ValueKey('cover_sign_out_btn')));
      expect(dekStorage.hasStoredDek(uid), isFalse);
      expect(find.text('খাতায় প্রবেশ করুন'), findsOneWidget);

      // Sign back in -> must show VaultUnlockScreen because cached DEK was cleared!
      await tester.enterText(
        find.byKey(const ValueKey('auth_email_field')),
        'canary@example.com',
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth_password_field')),
        'AuthPass123!',
      );
      await _tapVisible(tester, find.byKey(const ValueKey('auth_submit_btn')));

      expect(find.byKey(const ValueKey('e2ee_unlock_pass_field')), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('e2ee_unlock_pass_field')),
        passphrase,
      );
      await _tapVisible(tester, find.byKey(const ValueKey('e2ee_unlock_btn')));

      // Decrypted Cover & Today's page show all previously encrypted data!
      expect(find.text(displayName), findsOneWidget);
      await _tapVisible(tester, find.text('আজকের পাতা খুলুন'));
      expect(find.text(jomaMemo), findsOneWidget);
      expect(find.text(khorochMemo), findsOneWidget);
    },
  );
}
