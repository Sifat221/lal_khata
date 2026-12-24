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
}
