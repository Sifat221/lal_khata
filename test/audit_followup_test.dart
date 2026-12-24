import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lal_khata/app.dart';
import 'package:lal_khata/core/data/demo_seed_data.dart';
import 'package:lal_khata/core/utils/date_key.dart';
import 'package:lal_khata/features/auth/data/auth_repository.dart';
import 'package:lal_khata/features/auth/domain/app_user.dart';
import 'package:lal_khata/features/auth/presentation/auth_providers.dart';
import 'package:lal_khata/features/baki/data/baki_repository.dart';
import 'package:lal_khata/features/baki/domain/baki_models.dart';
import 'package:lal_khata/features/baki/presentation/baki_providers.dart';
import 'package:lal_khata/features/baki/presentation/baki_screen.dart';
import 'package:lal_khata/features/ledger/data/ledger_repository.dart';
import 'package:lal_khata/features/ledger/domain/ledger_calculator.dart';
import 'package:lal_khata/features/ledger/domain/ledger_models.dart';
import 'package:lal_khata/features/ledger/presentation/ledger_providers.dart';
import 'package:lal_khata/features/ledger/presentation/opening_balances_sheet.dart';
import 'package:lal_khata/features/milan/domain/milan_models.dart';
import 'package:lal_khata/features/security/app_lock.dart';
import 'package:lal_khata/features/write/presentation/write_entry_screen.dart';
import 'package:lal_khata/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeLocalAuth implements LocalAuthGateway {
  _FakeLocalAuth({this.supported = true, this.authResult = true});
  bool supported;
  bool authResult;
  @override
  Future<bool> isDeviceSupported() async => supported;
  @override
  Future<bool> authenticate({required String localizedReason}) async =>
      authResult;
}

class _CountingDeleteLedgerRepo extends InMemoryLedgerRepository {
  _CountingDeleteLedgerRepo({super.seedUid});
  int deleteAllCalls = 0;
  @override
  Future<void> deleteAllUserData(String uid) async {
    deleteAllCalls++;
    return super.deleteAllUserData(uid);
  }
}

class _ConfigurableAuthRepo extends DemoAuthRepository {
  _ConfigurableAuthRepo({
    super.initialUser,
    this.reauthPasswordError,
    this.reauthGoogleError,
  });

  AuthFailure? reauthPasswordError;
  AuthFailure? reauthGoogleError;
  AuthFailure? deleteAccountError;
  int reauthPasswordCalls = 0;
  int reauthGoogleCalls = 0;
  int deleteAccountCalls = 0;
  final List<String> callOrder = [];

  @override
  Future<void> reauthenticateWithPassword(String password) async {
    reauthPasswordCalls++;
    callOrder.add('reauthPassword');
    if (reauthPasswordError != null) throw reauthPasswordError!;
  }

  @override
  Future<void> reauthenticateWithGoogle() async {
    reauthGoogleCalls++;
    callOrder.add('reauthGoogle');
    if (reauthGoogleError != null) throw reauthGoogleError!;
  }

  @override
  Future<void> deleteAccount() async {
    deleteAccountCalls++;
    callOrder.add('deleteAccount');
    if (deleteAccountError != null) throw deleteAccountError!;
    await super.deleteAccount();
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Item 1 — Account delete order (re-auth FIRST, zero data loss on fail)', () {
    testWidgets(
      'Email user: cancel or wrong password deletes ZERO Firestore data; valid password deletes data then Auth user',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const emailUser = AppUser(
          uid: 'email-u1',
          email: 'rafi@example.com',
          displayName: 'রাফি',
          providerKind: AuthProviderKind.password,
        );
        final authRepo = _ConfigurableAuthRepo(
          initialUser: emailUser,
          reauthPasswordError: const AuthFailure('wrong-password'),
        );
        final ledgerRepo = _CountingDeleteLedgerRepo(seedUid: emailUser.uid);
        addTearDown(authRepo.dispose);
        addTearDown(ledgerRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              firebaseReadyProvider.overrideWithValue(false),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
              authRepositoryProvider.overrideWithValue(authRepo),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Open Settings -> Delete Account -> confirm -> Cancel password dialog.
        await tester.tap(find.byKey(const ValueKey('cover_name_row')));
        await tester.pumpAndSettle();
        final deleteRow = find.byKey(
          const ValueKey('settings_delete_account_row'),
        );
        await tester.ensureVisible(deleteRow);
        await tester.tap(deleteRow);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('delete_account_confirm_btn')));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('reauth_password_field')), findsOneWidget);
        expect(ledgerRepo.deleteAllCalls, 0);
        await tester.tap(find.byKey(const ValueKey('reauth_cancel_btn')));
        await tester.pumpAndSettle();
        expect(ledgerRepo.deleteAllCalls, 0);
        expect(authRepo.currentUser, isNotNull);
        expect(
          find.text('পরিচয় যাচাই বাতিল হয়েছে। কোনো লেখা মুছে যায়নি।'),
          findsOneWidget,
        );

        // 2. Try again with wrong password -> re-auth fails -> ZERO data deleted!
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await tester.ensureVisible(deleteRow);
        await tester.tap(deleteRow);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('delete_account_confirm_btn')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('reauth_password_field')),
          'badpass',
        );
        await tester.tap(find.byKey(const ValueKey('reauth_confirm_btn')));
        await tester.pumpAndSettle();

        expect(authRepo.reauthPasswordCalls, 1);
        expect(ledgerRepo.deleteAllCalls, 0);
        expect(authRepo.deleteAccountCalls, 0);
        expect(authRepo.currentUser, isNotNull);
        expect(
          find.text('পরিচয় যাচাই করা যায়নি। কোনো লেখা মুছে যায়নি।'),
          findsOneWidget,
        );
        expect(
          await ledgerRepo.watchMonthEntries(emailUser.uid, '2026-12').first,
          isNotEmpty,
        );

        // 3. Now re-auth succeeds -> ALL data deleted AND Auth deleted AND signed out!
        authRepo.reauthPasswordError = null;
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await tester.ensureVisible(deleteRow);
        await tester.tap(deleteRow);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('delete_account_confirm_btn')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('reauth_password_field')),
          'correctpass',
        );
        await tester.tap(find.byKey(const ValueKey('reauth_confirm_btn')));
        await tester.pumpAndSettle();

        expect(ledgerRepo.deleteAllCalls, 1);
        expect(authRepo.deleteAccountCalls, 1);
        expect(authRepo.currentUser, isNull);
        expect(
          await ledgerRepo.watchMonthEntries(emailUser.uid, '2026-12').first,
          isEmpty,
        );
        expect(find.text('খাতায় প্রবেশ করুন'), findsOneWidget);
      },
    );

    testWidgets(
      'Google user: failed Google re-auth deletes ZERO data; if deleteAccount fails after re-auth, signs out with data-deleted message',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const googleUser = AppUser(
          uid: 'google-u1',
          email: 'rafi@gmail.com',
          displayName: 'রাফি',
          providerKind: AuthProviderKind.google,
        );
        final authRepo = _ConfigurableAuthRepo(
          initialUser: googleUser,
          reauthGoogleError: const AuthFailure('cancelled'),
        );
        final ledgerRepo = _CountingDeleteLedgerRepo(seedUid: googleUser.uid);
        addTearDown(authRepo.dispose);
        addTearDown(ledgerRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              firebaseReadyProvider.overrideWithValue(false),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
              authRepositoryProvider.overrideWithValue(authRepo),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('cover_name_row')));
        await tester.pumpAndSettle();
        final deleteRow = find.byKey(
          const ValueKey('settings_delete_account_row'),
        );
        await tester.ensureVisible(deleteRow);
        await tester.tap(deleteRow);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('delete_account_confirm_btn')));
        await tester.pumpAndSettle();

        // Cancelled Google re-auth -> ZERO data deleted!
        expect(authRepo.reauthGoogleCalls, 1);
        expect(ledgerRepo.deleteAllCalls, 0);
        expect(authRepo.currentUser, isNotNull);

        // Now Google re-auth succeeds, but Auth deleteAccount() still fails -> step (d):
        // Firestore deleted, user signed out, clear Bangla message saying data was deleted.
        authRepo.reauthGoogleError = null;
        authRepo.deleteAccountError = const AuthFailure('network-request-failed');
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await tester.ensureVisible(deleteRow);
        await tester.tap(deleteRow);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('delete_account_confirm_btn')));
        await tester.pumpAndSettle();

        expect(ledgerRepo.deleteAllCalls, 1);
        expect(authRepo.deleteAccountCalls, 1);
        expect(authRepo.currentUser, isNull);
        expect(
          find.text(
            'সব লেখা মুছে ফেলা হয়েছে, তবে অ্যাকাউন্টটি মুছতে সমস্যা হয়েছে। আবার ঢুকে চেষ্টা করুন।',
          ),
          findsOneWidget,
        );
        expect(find.text('খাতায় প্রবেশ করুন'), findsOneWidget);
      },
    );
  });

  group('Item 2 — Opening date enforcement across picker, repo, and edit', () {
    test(
      'Repository rejects adding or moving an entry before openingDate, and blocks moving openingDate past earliest entry',
      () async {
        final fakeFs = FakeFirebaseFirestore();
        final repo = FirestoreLedgerRepository(firestore: fakeFs);
        const uid = 'open-guard-1';

        repo.saveProfile(
          uid,
          const UserLedgerProfile(
            displayName: 'রাফি',
            openingCashPaisa: 100000,
            openingDate: '2026-12-10',
          ),
        );
        await Future<void>.delayed(Duration.zero);

        // 1. Adding before openingDate throws OpeningDateViolationException and writes nothing.
        expect(
          () => repo.addEntry(
            uid,
            LedgerEntry(
              id: '',
              type: EntryType.khoroch,
              amountPaisa: 5000,
              description: 'আগের তারিখ',
              category: EntryCategory.food,
              source: PaymentSource.cash,
              date: '2026-12-05',
              monthKey: '2026-12',
              createdAt: DateTime(2026, 12, 5, 10),
            ),
          ),
          throwsA(isA<OpeningDateViolationException>()),
        );
        await Future<void>.delayed(Duration.zero);
        expect(await repo.watchMonthEntries(uid, '2026-12').first, isEmpty);

        // 2. Adding ON openingDate succeeds, but editing it to before openingDate throws.
        final valid = repo.addEntry(
          uid,
          LedgerEntry(
            id: '',
            type: EntryType.khoroch,
            amountPaisa: 5000,
            description: 'ঠিক তারিখ',
            category: EntryCategory.food,
            source: PaymentSource.cash,
            date: '2026-12-12',
            monthKey: '2026-12',
            createdAt: DateTime(2026, 12, 12, 10),
          ),
        );
        await Future<void>.delayed(Duration.zero);

        expect(
          () => repo.updateEntry(
            uid,
            previous: valid,
            next: valid.copyWith(date: '2026-12-09', monthKey: '2026-12'),
          ),
          throwsA(isA<OpeningDateViolationException>()),
        );

        // 3. Moving openingDate AFTER earliest entry (2026-12-12 -> 2026-12-15) throws!
        await expectLater(
          repo.updateOpeningDate(uid, '2026-12-15'),
          throwsA(isA<OpeningDateViolationException>()),
        );
        expect((await repo.watchProfile(uid).first)?.openingDate, '2026-12-10');

        // 4. Moving openingDate ON or BEFORE earliest entry (2026-12-12) succeeds!
        await repo.updateOpeningDate(uid, '2026-12-12');
        await Future<void>.delayed(Duration.zero);
        expect((await repo.watchProfile(uid).first)?.openingDate, '2026-12-12');
      },
    );

    testWidgets(
      'WriteEntryScreen date picker sets firstDate = openingDate',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const user = AppUser(
          uid: 'open-picker-1',
          email: 'a@b.com',
          displayName: 'রাফি',
        );
        final authRepo = DemoAuthRepository(initialUser: user);
        final ledgerRepo = InMemoryLedgerRepository(
          seedUid: user.uid,
          profile: const UserLedgerProfile(
            displayName: 'রাফি',
            openingDate: '2026-12-15',
          ),
          entries: const [],
          summaries: const [],
        );
        addTearDown(authRepo.dispose);
        addTearDown(ledgerRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              firebaseReadyProvider.overrideWithValue(false),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
              authRepositoryProvider.overrideWithValue(authRepo),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
            ],
            child: const MaterialApp(
              locale: Locale('bn'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              home: WriteEntryScreen(dateKey: '2026-12-21'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final dateCaption = find.byKey(const ValueKey('write_date_caption'));
        await tester.ensureVisible(dateCaption);
        await tester.tap(dateCaption);
        await tester.pumpAndSettle();

        final picker = tester.widget<CalendarDatePicker>(
          find.byType(CalendarDatePicker),
        );
        expect(picker.firstDate, DateTime(2026, 12, 15));
      },
    );

    testWidgets(
      'OpeningBalancesEditSheet blocks editing openingDate later than earliest existing entry with Bangla message',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const user = AppUser(
          uid: 'open-edit-ui',
          email: 'a@b.com',
          displayName: 'রাফি',
        );
        final authRepo = DemoAuthRepository(initialUser: user);
        final ledgerRepo = InMemoryLedgerRepository(
          seedUid: user.uid,
          profile: const UserLedgerProfile(
            displayName: 'রাফি',
            openingCashPaisa: 100000,
            openingDate: '2026-12-01',
          ),
          entries: [
            LedgerEntry(
              id: 'e-1',
              type: EntryType.khoroch,
              amountPaisa: 5000,
              description: 'নাস্তা',
              category: EntryCategory.food,
              source: PaymentSource.cash,
              date: '2026-12-10',
              monthKey: '2026-12',
              createdAt: DateTime(2026, 12, 10, 9),
            ),
          ],
          summaries: const [],
        );
        addTearDown(authRepo.dispose);
        addTearDown(ledgerRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              firebaseReadyProvider.overrideWithValue(false),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
              authRepositoryProvider.overrideWithValue(authRepo),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
            ],
            child: MaterialApp(
              locale: const Locale('bn'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              home: Builder(
                builder: (ctx) => Scaffold(
                  body: ElevatedButton(
                    key: const ValueKey('open_btn'),
                    onPressed: () => showOpeningBalancesEditSheet(
                      ctx,
                      currentProfile: const UserLedgerProfile(
                        displayName: 'রাফি',
                        openingCashPaisa: 100000,
                        openingDate: '2026-12-01',
                      ),
                    ),
                    child: const Text('খুলুন'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('open_btn')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('opening_edit_date_row')),
          findsOneWidget,
        );

        // Tap opening date row -> pick Dec 15 (Bangla '১৫' > earliest entry Dec 10) -> blocked!
        await tester.tap(find.byKey(const ValueKey('opening_edit_date_row')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('১৫'));
        await tester.tap(find.byType(TextButton).last);
        await tester.pumpAndSettle();

        expect(
          find.text(
            'আগের তারিখে লেখা আছে, তাই শুরুর তারিখ এর পরে দেওয়া যাবে না',
          ),
          findsOneWidget,
        );
        expect(
          (await ledgerRepo.watchProfile(user.uid).first)?.openingDate,
          '2026-12-01',
        );
      },
    );
  });

  group('Item 3 — Delete and edit single Baki transaction', () {
    test(
      'FirestoreBakiRepository.updateTxn & deleteTxn adjust balance via single atomic WriteBatch and reach settled=0',
      () async {
        final fakeFs = FakeFirebaseFirestore();
        final repo = FirestoreBakiRepository(firestore: fakeFs);
        const uid = 'baki-txn-repo-1';

        repo.addPersonWithTxn(
          uid: uid,
          name: 'তানভীর',
          phone: '01711000001',
          note: 'বাজার',
          amountPaisa: 80000, // +800
          direction: BakiDirection.pabo,
          dateKey: '2026-12-15',
        );
        await Future<void>.delayed(Duration.zero);

        var person = (await repo.watchPeople(uid).first).single;
        repo.addTxnToPerson(
          uid: uid,
          person: person,
          amountPaisa: 40000, // +400 => 1,200
          deltaPaisa: 40000,
          kind: BakiTxnKind.pabo,
          description: 'চা-নাস্তা',
          dateKey: '2026-12-18',
        );
        await Future<void>.delayed(Duration.zero);

        person = (await repo.watchPeople(uid).first).single;
        var txns = await repo.watchPersonTxns(uid, person.id).first;
        expect(person.netBalancePaisa, 120000);
        final secondTxn = txns.firstWhere((t) => t.description == 'চা-নাস্তা');

        // Edit second txn 400 -> 550 (+150 adjustment => net 1,350)
        repo.updateTxn(
          uid: uid,
          person: person,
          previous: secondTxn,
          newAmountPaisa: 55000,
          newDescription: 'চা-নাস্তা ও খাবার',
        );
        await Future<void>.delayed(Duration.zero);
        person = (await repo.watchPeople(uid).first).single;
        txns = await repo.watchPersonTxns(uid, person.id).first;
        expect(person.netBalancePaisa, 135000);
        expect(BakiCalculator.summarizePerson(txns).netBalancePaisa, 135000);

        // Delete edited txn (-550 => restores balance to 800)
        final updatedSecond = txns.firstWhere((t) => t.id == secondTxn.id);
        repo.deleteTxn(uid: uid, person: person, txn: updatedSecond);
        await Future<void>.delayed(Duration.zero);
        person = (await repo.watchPeople(uid).first).single;
        txns = await repo.watchPersonTxns(uid, person.id).first;
        expect(person.netBalancePaisa, 80000);
        expect(txns.length, 1);

        // Delete remaining txn -> balance becomes 0 (isSettled == true)
        repo.deleteTxn(uid: uid, person: person, txn: txns.single);
        await Future<void>.delayed(Duration.zero);
        person = (await repo.watchPeople(uid).first).single;
        expect(person.netBalancePaisa, 0);
        expect(person.isSettled, isTrue);
      },
    );

    testWidgets(
      'BakiScreen long-press edit & delete of single txns updates balance and moves zero-balance person to settled card',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final authRepo = DemoAuthRepository(
          initialUser: DemoAuthRepository.defaultDemoUser,
        );
        final bakiRepo = InMemoryBakiRepository();
        addTearDown(authRepo.dispose);
        addTearDown(bakiRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              firebaseReadyProvider.overrideWithValue(false),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
              authRepositoryProvider.overrideWithValue(authRepo),
              bakiRepositoryProvider.overrideWithValue(bakiRepo),
            ],
            child: const MaterialApp(
              locale: Locale('bn'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              home: BakiScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // তানভীর ভাই starts at ৳ ১,২০০ (txn-t1 800 + txn-t2 400).
        // 1. Long-press txn-t2 -> Edit 400 -> 500 => তানভীর ভাই becomes ৳ ১,৩০০!
        await tester.longPress(find.byKey(const ValueKey('baki_txn_txn-t2')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('baki_txn_menu_edit')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('baki_txn_edit_amount')),
          '500',
        );
        await tester.tap(find.byKey(const ValueKey('baki_txn_edit_save')));
        await tester.pumpAndSettle();
        expect(find.text('৳ ১,৩০০'), findsOneWidget);

        // 2. Long-press txn-t2 -> Delete with confirm dialog => restores ৳ ৮০০!
        await tester.longPress(find.byKey(const ValueKey('baki_txn_txn-t2')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('baki_txn_menu_delete')));
        await tester.pumpAndSettle();
        expect(find.text('লেনদেনটি মুছে ফেলবেন?'), findsOneWidget);
        await tester.tap(
          find.byKey(const ValueKey('baki_txn_delete_confirm_btn')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('baki_txn_txn-t2')), findsNothing);

        // 3. Delete remaining txn-t1 => balance 0 -> shows settled card with "পরিশোধিত"!
        await tester.longPress(find.byKey(const ValueKey('baki_txn_txn-t1')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('baki_txn_menu_delete')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('baki_txn_delete_confirm_btn')),
        );
        await tester.pumpAndSettle();

        final settledCard = find.byKey(
          const ValueKey('baki_settled_card_person-tanvir'),
        );
        await tester.scrollUntilVisible(settledCard, 200);
        expect(settledCard, findsOneWidget);
        expect(find.text('পরিশোধিত'), findsOneWidget);
      },
    );
  });

  group('Item 4 — FLAG_SECURE tied strictly to App Lock setting', () {
    test('AppLockNotifier toggles FLAG_SECURE via MethodChannel when lock is ON/OFF and on startup', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final channelCalls = <bool>[];
      const channel = MethodChannel('com.lal_khata/screen_security');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'setSecureFlag') {
              final args = call.arguments as Map<Object?, Object?>;
              channelCalls.add(args['enabled']! as bool);
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final fakeAuth = _FakeLocalAuth(supported: true, authResult: true);
      final container = ProviderContainer(
        overrides: [localAuthGatewayProvider.overrideWithValue(fakeAuth)],
      );
      addTearDown(container.dispose);

      await container.read(appLockProvider.notifier).initialize();
      expect(channelCalls.isNotEmpty, isTrue);
      expect(channelCalls.last, isFalse);

      await container
          .read(appLockProvider.notifier)
          .setEnabled(true, reason: 'auth');
      expect(channelCalls.last, isTrue);

      // Cold restart with lock persisted ON -> sets FLAG_SECURE true at start!
      final restartContainer = ProviderContainer(
        overrides: [localAuthGatewayProvider.overrideWithValue(fakeAuth)],
      );
      addTearDown(restartContainer.dispose);
      await restartContainer.read(appLockProvider.notifier).initialize();
      expect(channelCalls.last, isTrue);

      // Turn lock OFF -> clears FLAG_SECURE so screenshots work again!
      await restartContainer
          .read(appLockProvider.notifier)
          .setEnabled(false, reason: 'auth');
      expect(channelCalls.last, isFalse);
    });
  });

  group('Item 6 — DemoSeedData matches exact Phase 3 / Item 6 specification', () {
    test('DemoSeedData matches Dec 15, Dec 21, Dec totals, categories, sources, Baki, cash balance & full carry chain', () {
      final entries = DemoSeedData.initialEntries();
      final summaries = DemoSeedData.initialMonthSummaries();
      final decEntries = entries.where((e) => e.monthKey == '2026-12').toList();

      // Dec 15: carry 14,050; closing 13,850
      final dec15 = LedgerCalculator.computeDaySnapshot(
        dateKey: '2026-12-15',
        profile: DemoSeedData.profile,
        allMonthSummaries: summaries,
        currentMonthEntries: decEntries,
      );
      expect(dec15.carryForwardPaisa, 1405000);
      expect(dec15.closingCarryPaisa, 1385000);

      // Dec 21: carry 13,850; joma 5,000; khoroch 400; closing 18,450
      final dec21 = LedgerCalculator.computeDaySnapshot(
        dateKey: '2026-12-21',
        profile: DemoSeedData.profile,
        allMonthSummaries: summaries,
        currentMonthEntries: decEntries,
      );
      expect(dec21.carryForwardPaisa, 1385000);
      expect(dec21.dayJomaPaisa, 500000);
      expect(dec21.dayKhorochPaisa, 40000);
      expect(dec21.closingCarryPaisa, 1845000);

      // December totals & sources
      final report = LedgerCalculator.computeMonthReport(
        monthKey: '2026-12',
        profile: DemoSeedData.profile,
        allMonthSummaries: summaries,
        monthEntries: decEntries,
      );
      expect(report.totalJomaPaisa, 1000000); // 10,000
      expect(report.totalKhorochPaisa, 155000); // 1,550
      expect(report.cashJomaPaisa, 0);
      expect(report.cashKhorochPaisa, 115000); // 1,150
      expect(report.bkashJomaPaisa, 1000000); // 10,000
      expect(report.bkashKhorochPaisa, 40000); // 400
      expect(report.cardJomaPaisa, 0);
      expect(report.cardKhorochPaisa, 0);

      // Categories: porashona 450, bill 400, jatayat 260, khabar 240, bazar 200
      final byCat = {
        for (final row in report.expenseCategories) row.category: row.totalPaisa,
      };
      expect(byCat, {
        EntryCategory.education: 45000,
        EntryCategory.bill: 40000,
        EntryCategory.transport: 26000,
        EntryCategory.food: 24000,
        EntryCategory.bazar: 20000,
      });

      // Book cash balance 2,850
      final cashBalance = LedgerCalculator.computeBookCashPaisa(
        upToDateKey: '2026-12-21',
        profile: DemoSeedData.profile,
        allMonthSummaries: summaries,
        currentMonthEntries: decEntries,
      );
      expect(cashBalance, 285000);

      // Baki: pabo 2,300, debo 800
      final bakiTotals = BakiCalculator.computeTotals(
        DemoSeedData.initialBakiPeople(),
      );
      expect(bakiTotals.totalPaboPaisa, 230000);
      expect(bakiTotals.totalDeboPaisa, 80000);

      // Contiguous daily carry chain across every single day from 2026-10-01 to 2026-12-31
      DayLedgerSnapshot? prev;
      var cursor = '2026-10-01';
      while (cursor.compareTo('2026-12-31') <= 0) {
        final mk = DateKey.monthOf(cursor);
        final snap = LedgerCalculator.computeDaySnapshot(
          dateKey: cursor,
          profile: DemoSeedData.profile,
          allMonthSummaries: summaries,
          currentMonthEntries: entries.where((e) => e.monthKey == mk).toList(),
        );
        if (prev != null) {
          expect(snap.carryForwardPaisa, prev.closingCarryPaisa);
        }
        prev = snap;
        cursor = DateKey.shiftDays(cursor, 1);
      }
    });
  });

  group('E2E Follow-up Fix 1 — Baki <-> Cash Book consistency', () {
    test(
      'Linked Baki settle txn (pabo & debo): edit updates linked entry & monthSummaries; delete removes linked entry & reverses monthSummaries; unlinked never touches ledger',
      () async {
        final firestore = FakeFirebaseFirestore();
        final ledgerRepo = FirestoreLedgerRepository(firestore: firestore);
        final bakiRepo = FirestoreBakiRepository(
          firestore: firestore,
          clock: () => DateTime(2026, 12, 22, 10, 0),
        );
        const uid = 'u-link';

        // Seed opening balance (cash 3,000, bKash 4,000) and base Dec 21 entries
        // (jama 500 cash, khoroch 200 cash) -> book cash = 3,300.
        ledgerRepo.saveProfile(
          uid,
          const UserLedgerProfile(
            displayName: 'রাফি',
            openingCashPaisa: 300000,
            openingBkashPaisa: 400000,
            openingCardPaisa: 0,
            openingDate: '2026-12-21',
          ),
        );
        ledgerRepo.addEntry(
          uid,
          LedgerEntry(
            id: '',
            type: EntryType.joma,
            amountPaisa: 50000,
            description: 'টিউশনি',
            category: null,
            source: PaymentSource.cash,
            date: '2026-12-21',
            monthKey: '2026-12',
            createdAt: DateTime(2026, 12, 21, 10),
          ),
        );
        ledgerRepo.addEntry(
          uid,
          LedgerEntry(
            id: '',
            type: EntryType.khoroch,
            amountPaisa: 20000,
            description: 'খাবার',
            category: EntryCategory.food,
            source: PaymentSource.cash,
            date: '2026-12-21',
            monthKey: '2026-12',
            createdAt: DateTime(2026, 12, 21, 11),
          ),
        );

        bakiRepo.addPersonWithTxn(
          uid: uid,
          name: 'করিম',
          phone: '',
          note: 'ধার',
          amountPaisa: 100000,
          direction: BakiDirection.pabo,
          dateKey: '2026-12-22',
          now: DateTime(2026, 12, 22, 9),
        );
        await Future<void>.delayed(Duration.zero);

        Future<int> currentBookCash() async {
          final profile = (await ledgerRepo.watchProfile(uid).first)!;
          final summaries = await ledgerRepo.watchMonthSummaries(uid).first;
          final decEntries = await ledgerRepo
              .watchMonthEntries(uid, '2026-12')
              .first;
          return LedgerCalculator.computeBookCashPaisa(
            upToDateKey: '2026-12-22',
            profile: profile,
            allMonthSummaries: summaries,
            currentMonthEntries: decEntries,
          );
        }

        Future<void> assertSummariesMatchRebuild() async {
          final stored = await ledgerRepo.watchMonthSummaries(uid).first;
          final allEntriesSnap = await firestore
              .collection('users')
              .doc(uid)
              .collection('entries')
              .get();
          final allEntries = allEntriesSnap.docs
              .map(LedgerEntry.fromFirestore)
              .toList();
          final rebuilt = LedgerCalculator.rebuildMonthSummaries(allEntries);
          expect(stored.length, rebuilt.length);
          for (var i = 0; i < stored.length; i++) {
            expect(stored[i].monthKey, rebuilt[i].monthKey);
            expect(stored[i].totalJomaPaisa, rebuilt[i].totalJomaPaisa);
            expect(stored[i].totalKhorochPaisa, rebuilt[i].totalKhorochPaisa);
            expect(stored[i].cashJomaPaisa, rebuilt[i].cashJomaPaisa);
            expect(stored[i].cashKhorochPaisa, rebuilt[i].cashKhorochPaisa);
            expect(stored[i].entryCount, rebuilt[i].entryCount);
          }
        }

        expect(await currentBookCash(), 330000);
        var karim = (await bakiRepo.watchPeople(uid).first).single;

        // 1) Settle 400 with "আজকের খাতাতেও লিখুন" ON -> book cash 3,700.
        bakiRepo.addTxnToPerson(
          uid: uid,
          person: karim,
          amountPaisa: 40000,
          deltaPaisa: -40000,
          kind: BakiTxnKind.received,
          description: 'টাকা পেলাম',
          dateKey: '2026-12-22',
          now: DateTime(2026, 12, 22, 10),
          linkedLedgerEntry: LedgerEntry(
            id: '',
            type: EntryType.joma,
            amountPaisa: 40000,
            description: 'বাকি আদায় · করিম',
            category: null,
            source: PaymentSource.cash,
            date: '2026-12-22',
            monthKey: '2026-12',
            createdAt: DateTime(2026, 12, 22, 10),
          ),
        );
        await Future<void>.delayed(Duration.zero);

        karim = (await bakiRepo.watchPeople(uid).first).single;
        final txns1 = await bakiRepo.watchPersonTxns(uid, karim.id).first;
        final linkedTxn = txns1.firstWhere((t) => t.amountPaisa == 40000);
        expect(linkedTxn.hasLinkedLedgerEntry, isTrue);
        expect(karim.netBalancePaisa, 60000);
        expect(await currentBookCash(), 370000);
        await assertSummariesMatchRebuild();

        // 2) Edit linked txn 400 -> 300 -> balance 700, book cash 3,600,
        //    linked entry amountPaisa updated & monthSummaries incremented.
        bakiRepo.updateTxn(
          uid: uid,
          person: karim,
          previous: linkedTxn,
          newAmountPaisa: 30000,
          newDescription: 'আংশিক পেলাম',
        );
        await Future<void>.delayed(Duration.zero);

        karim = (await bakiRepo.watchPeople(uid).first).single;
        final txns2 = await bakiRepo.watchPersonTxns(uid, karim.id).first;
        final editedTxn = txns2.firstWhere((t) => t.id == linkedTxn.id);
        expect(editedTxn.ledgerEntryId, linkedTxn.ledgerEntryId);
        expect(karim.netBalancePaisa, 70000);
        expect(await currentBookCash(), 360000);
        final linkedEntryAfterEdit = await ledgerRepo.getEntryById(
          uid,
          linkedTxn.ledgerEntryId!,
        );
        expect(linkedEntryAfterEdit, isNotNull);
        expect(linkedEntryAfterEdit!.amountPaisa, 30000);
        expect(linkedEntryAfterEdit.description, 'বাকি আদায় · করিম');
        await assertSummariesMatchRebuild();

        // 3) Delete linked txn -> balance 1,000, linked entry deleted,
        //    book cash back to 3,300 & monthSummaries reversed.
        bakiRepo.deleteTxn(uid: uid, person: karim, txn: editedTxn);
        await Future<void>.delayed(Duration.zero);

        karim = (await bakiRepo.watchPeople(uid).first).single;
        expect(karim.netBalancePaisa, 100000);
        expect(await currentBookCash(), 330000);
        expect(
          await ledgerRepo.getEntryById(uid, linkedTxn.ledgerEntryId!),
          isNull,
        );
        await assertSummariesMatchRebuild();

        // 4) Unlinked txn (toggle OFF): edit & delete NEVER touch ledger.
        bakiRepo.addTxnToPerson(
          uid: uid,
          person: karim,
          amountPaisa: 25000,
          deltaPaisa: -25000,
          kind: BakiTxnKind.received,
          description: 'খাতা ছাড়া',
          dateKey: '2026-12-22',
          now: DateTime(2026, 12, 22, 11),
        );
        await Future<void>.delayed(Duration.zero);

        karim = (await bakiRepo.watchPeople(uid).first).single;
        final txns3 = await bakiRepo.watchPersonTxns(uid, karim.id).first;
        final unlinkedTxn = txns3.firstWhere((t) => t.amountPaisa == 25000);
        expect(unlinkedTxn.hasLinkedLedgerEntry, isFalse);
        expect(await currentBookCash(), 330000);

        bakiRepo.updateTxn(
          uid: uid,
          person: karim,
          previous: unlinkedTxn,
          newAmountPaisa: 20000,
          newDescription: 'খাতা ছাড়া আপডেট',
        );
        await Future<void>.delayed(Duration.zero);
        expect(await currentBookCash(), 330000);

        final txns4 = await bakiRepo.watchPersonTxns(uid, karim.id).first;
        final unlinkedEdited = txns4.firstWhere((t) => t.id == unlinkedTxn.id);
        bakiRepo.deleteTxn(uid: uid, person: karim, txn: unlinkedEdited);
        await Future<void>.delayed(Duration.zero);
        expect(await currentBookCash(), 330000);
        await assertSummariesMatchRebuild();

        // 5) Debo (payable) linked settle: edit & delete adjust khoroch & cash.
        bakiRepo.addPersonWithTxn(
          uid: uid,
          name: 'মুদির দোকান',
          phone: '',
          note: 'বাকি',
          amountPaisa: 50000,
          direction: BakiDirection.debo,
          dateKey: '2026-12-22',
          now: DateTime(2026, 12, 22, 12),
        );
        await Future<void>.delayed(Duration.zero);
        var shop = (await bakiRepo.watchPeople(uid).first).firstWhere(
          (p) => p.name == 'মুদির দোকান',
        );
        bakiRepo.addTxnToPerson(
          uid: uid,
          person: shop,
          amountPaisa: 30000,
          deltaPaisa: 30000,
          kind: BakiTxnKind.paid,
          description: 'শোধ করলাম',
          dateKey: '2026-12-22',
          now: DateTime(2026, 12, 22, 12, 5),
          linkedLedgerEntry: LedgerEntry(
            id: '',
            type: EntryType.khoroch,
            amountPaisa: 30000,
            description: 'বাকি শোধ · মুদির দোকান',
            category: null,
            source: PaymentSource.cash,
            date: '2026-12-22',
            monthKey: '2026-12',
            createdAt: DateTime(2026, 12, 22, 12, 5),
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(await currentBookCash(), 300000); // 3,300 - 300
        shop = (await bakiRepo.watchPeople(uid).first).firstWhere(
          (p) => p.id == shop.id,
        );
        final paidTxn = (await bakiRepo.watchPersonTxns(uid, shop.id).first)
            .firstWhere((t) => t.kind == BakiTxnKind.paid);
        bakiRepo.updateTxn(
          uid: uid,
          person: shop,
          previous: paidTxn,
          newAmountPaisa: 20000,
          newDescription: 'শোধ করলাম',
        );
        await Future<void>.delayed(Duration.zero);
        expect(await currentBookCash(), 310000); // 3,300 - 200
        await assertSummariesMatchRebuild();

        final paidEdited = (await bakiRepo.watchPersonTxns(uid, shop.id).first)
            .firstWhere((t) => t.id == paidTxn.id);
        bakiRepo.deleteTxn(uid: uid, person: shop, txn: paidEdited);
        await Future<void>.delayed(Duration.zero);
        expect(await currentBookCash(), 330000);
        await assertSummariesMatchRebuild();
      },
    );

    testWidgets(
      'Baki delete dialog mentions linked খাতার লেখা ONLY when txn has a link',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final firestore = FakeFirebaseFirestore();
        final ledgerRepo = FirestoreLedgerRepository(firestore: firestore);
        final bakiRepo = FirestoreBakiRepository(
          firestore: firestore,
          clock: () => DateTime(2026, 12, 22, 10),
        );
        final authRepo = DemoAuthRepository(
          initialUser: DemoAuthRepository.defaultDemoUser,
        );
        addTearDown(authRepo.dispose);

        const uid = 'demo-rafi';
        ledgerRepo.saveProfile(
          uid,
          const UserLedgerProfile(
            displayName: 'রাফি',
            openingCashPaisa: 300000,
            openingDate: '2026-12-21',
          ),
        );
        bakiRepo.addPersonWithTxn(
          uid: uid,
          name: 'করিম',
          phone: '',
          note: 'ধার',
          amountPaisa: 100000,
          direction: BakiDirection.pabo,
          dateKey: '2026-12-22',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 22, 10)),
              authRepositoryProvider.overrideWithValue(authRepo),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
              bakiRepositoryProvider.overrideWithValue(bakiRepo),
            ],
            child: const MaterialApp(
              locale: Locale('bn'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              home: BakiScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final person = (await bakiRepo.watchPeople(uid).first).single;
        final initialTxn =
            (await bakiRepo.watchPersonTxns(uid, person.id).first).single;

        // 1) Long-press unlinked initial txn -> delete dialog must NOT mention খাতার লেখা.
        await tester.longPress(find.byKey(ValueKey('baki_txn_${initialTxn.id}')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('baki_txn_menu_delete')));
        await tester.pumpAndSettle();
        expect(find.textContaining('খাতার লেখা'), findsNothing);
        expect(
          find.text('এই লেনদেনটি মুছে যাবে এবং বাকির হিসাব নতুন করে মিলবে।'),
          findsOneWidget,
        );
        await tester.tap(find.text('বাতিল'));
        await tester.pumpAndSettle();

        // 2) Settle 400 with default toggle ON -> long-press linked txn -> dialog MUST mention খাতার লেখা.
        await tester.tap(find.byKey(ValueKey('baki_settle_${person.id}')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('settle_keypad_4')));
        await tester.tap(find.byKey(const ValueKey('settle_keypad_0')));
        await tester.tap(find.byKey(const ValueKey('settle_keypad_0')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('settle_confirm_btn')));
        await tester.pumpAndSettle();

        final txns = await bakiRepo.watchPersonTxns(uid, person.id).first;
        final linkedTxn = txns.firstWhere((t) => t.hasLinkedLedgerEntry);

        await tester.longPress(find.byKey(ValueKey('baki_txn_${linkedTxn.id}')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('baki_txn_menu_delete')));
        await tester.pumpAndSettle();
        expect(find.textContaining('খাতার লেখাটিও মুছে যাবে'), findsOneWidget);
        await tester.tap(find.text('বাতিল'));
        await tester.pumpAndSettle();
      },
    );
  });

  group('E2E Follow-up Fix 2 — Seal denominator & openingDate bounds', () {
    ReconciliationRecord sealOn(String date) => ReconciliationRecord(
      date: date,
      monthKey: DateKey.monthOf(date),
      bookPaisa: 100000,
      countedPaisa: 100000,
      noteCounts: const {1000: 1},
      sealed: true,
      createdAt: DateKey.parse(date),
    );

    test(
      'Y = inclusive days from max(openingDate, monthFirst) to min(today, monthLast); X & streak exclude pre-opening and future days',
      () {
        // Opening 2026-12-21, today 2026-12-22 -> Y = 2.
        // Seals on Dec 20 (before opening), Dec 22 (valid), Dec 23 (future):
        // X must be 1 (only Dec 22) and Y must be 2.
        final decSummary = MilanCalculator.computeMonthSealSummary(
          monthKey: '2026-12',
          todayKey: '2026-12-22',
          openingDate: '2026-12-21',
          records: [
            sealOn('2026-12-20'),
            sealOn('2026-12-22'),
            sealOn('2026-12-23'),
          ],
        );
        expect(decSummary.daysPassed, 2);
        expect(decSummary.sealedDaysCount, 1);
        expect(decSummary.sealedDates, {'2026-12-22'});

        // Demo data unchanged: opening 2026-10-01, today 2026-12-21 -> 1 / 21.
        final demoSummary = MilanCalculator.computeMonthSealSummary(
          monthKey: '2026-12',
          todayKey: '2026-12-21',
          openingDate: DemoSeedData.profile.openingDate,
          records: [sealOn('2026-12-21')],
        );
        expect(demoSummary.daysPassed, 21);
        expect(demoSummary.sealedDaysCount, 1);

        // Past month starting mid-month: opening 2026-10-15 -> Oct 15..31 = 17 days.
        final octSummary = MilanCalculator.computeMonthSealSummary(
          monthKey: '2026-10',
          todayKey: '2026-12-21',
          openingDate: '2026-10-15',
          records: [sealOn('2026-10-14'), sealOn('2026-10-15')],
        );
        expect(octSummary.daysPassed, 17);
        expect(octSummary.sealedDaysCount, 1);

        // Month completely before openingDate -> Y = 0, X = 0.
        final beforeOpening = MilanCalculator.computeMonthSealSummary(
          monthKey: '2026-09',
          todayKey: '2026-12-21',
          openingDate: '2026-10-01',
          records: [sealOn('2026-09-25')],
        );
        expect(beforeOpening.daysPassed, 0);
        expect(beforeOpening.sealedDaysCount, 0);

        // Streak must never count days before openingDate or after today.
        final streak = MilanCalculator.computeSealStreak(
          todayKey: '2026-12-22',
          openingDate: '2026-12-21',
          records: [
            sealOn('2026-12-19'),
            sealOn('2026-12-20'),
            sealOn('2026-12-21'),
            sealOn('2026-12-22'),
            sealOn('2026-12-23'),
          ],
        );
        expect(streak, 2);
      },
    );
  });
}
