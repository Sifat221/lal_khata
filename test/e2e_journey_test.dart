import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lal_khata/app.dart';
import 'package:lal_khata/core/theme/app_colors.dart';
import 'package:lal_khata/core/utils/bangla_formatters.dart';
import 'package:lal_khata/core/widgets/segmented_toggle.dart';
import 'package:lal_khata/features/auth/data/auth_repository.dart';
import 'package:lal_khata/features/auth/domain/app_user.dart';
import 'package:lal_khata/features/auth/presentation/auth_providers.dart';
import 'package:lal_khata/features/baki/data/baki_repository.dart';
import 'package:lal_khata/features/baki/presentation/baki_providers.dart';
import 'package:lal_khata/features/bazar_list/data/bazar_list_repository.dart';
import 'package:lal_khata/features/bazar_list/presentation/bazar_list_providers.dart';
import 'package:lal_khata/features/ledger/data/ledger_repository.dart';
import 'package:lal_khata/features/ledger/domain/ledger_models.dart';
import 'package:lal_khata/features/ledger/presentation/ledger_providers.dart';
import 'package:lal_khata/features/milan/data/milan_repository.dart';
import 'package:lal_khata/features/milan/presentation/milan_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RegisteredUser {
  _RegisteredUser({
    required this.uid,
    required this.email,
    required this.name,
    required this.password,
  });

  final String uid;
  final String email;
  final String name;
  final String password;

  AppUser toAppUser() => AppUser(
    uid: uid,
    email: email,
    displayName: name,
    providerKind: AuthProviderKind.password,
  );
}

/// Fake AuthRepository that enforces email/password sign-up, sign-in,
/// multi-user switching, and real password checks on re-authentication.
class _PasswordFakeAuthRepository implements AuthRepository {
  final _controller = StreamController<AppUser?>.broadcast();
  final Map<String, _RegisteredUser> _usersByEmail = {};
  AppUser? _current;

  void _emit(AppUser? next) {
    _current = next;
    if (!_controller.isClosed) {
      _controller.add(next);
    }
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
    if (_usersByEmail.containsKey(key)) {
      throw const AuthFailure('email-already-in-use');
    }
    final record = _RegisteredUser(
      uid: 'uid-$key',
      email: email.trim(),
      name: name.trim(),
      password: password,
    );
    _usersByEmail[key] = record;
    final user = record.toAppUser();
    _emit(user);
    return user;
  }

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final key = email.trim().toLowerCase();
    final record = _usersByEmail[key];
    if (record == null) {
      throw const AuthFailure('user-not-found');
    }
    if (record.password != password) {
      throw const AuthFailure('wrong-password');
    }
    final user = record.toAppUser();
    _emit(user);
    return user;
  }

  @override
  Future<AppUser> signInWithGoogle() async {
    throw const AuthFailure('cancelled');
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> signOut() async {
    _emit(null);
  }

  @override
  Future<void> reauthenticateWithPassword(String password) async {
    final active = _current;
    if (active == null) throw const AuthFailure('user-not-found');
    final record = _usersByEmail[active.email.toLowerCase()];
    if (record == null || record.password != password) {
      throw const AuthFailure('wrong-password');
    }
  }

  @override
  Future<void> reauthenticateWithGoogle() async {
    throw const AuthFailure('cancelled');
  }

  @override
  Future<void> validateSession() async {}

  @override
  Future<void> deleteAccount() async {
    final active = _current;
    if (active != null) {
      _usersByEmail.remove(active.email.toLowerCase());
    }
    _emit(null);
  }

  void dispose() {
    _controller.close();
  }
}

/// Delegates to the real [FirestoreLedgerRepository] (backed by
/// [FakeFirebaseFirestore]) and simulates offline mode by holding pending
/// server-ack completers while local writes emit to streams immediately.
class _OfflineSimulatingLedgerRepository implements LedgerRepository {
  _OfflineSimulatingLedgerRepository(this._inner);

  final FirestoreLedgerRepository _inner;
  bool isOffline = false;
  final List<Completer<void>> pendingServerAcks = [];

  @override
  Stream<UserLedgerProfile?> watchProfile(String uid) =>
      _inner.watchProfile(uid);

  @override
  void saveProfile(String uid, UserLedgerProfile profile) =>
      _inner.saveProfile(uid, profile);

  @override
  void updateOpeningBalances(
    String uid, {
    required int cashPaisa,
    required int bkashPaisa,
    required int cardPaisa,
  }) => _inner.updateOpeningBalances(
    uid,
    cashPaisa: cashPaisa,
    bkashPaisa: bkashPaisa,
    cardPaisa: cardPaisa,
  );

  @override
  Future<String?> getEarliestEntryDate(String uid) =>
      _inner.getEarliestEntryDate(uid);

  @override
  Future<void> updateOpeningDate(String uid, String newOpeningDate) =>
      _inner.updateOpeningDate(uid, newOpeningDate);

  @override
  Stream<List<MonthSummary>> watchMonthSummaries(String uid) =>
      _inner.watchMonthSummaries(uid);

  @override
  Stream<List<LedgerEntry>> watchMonthEntries(String uid, String monthKey) =>
      _inner.watchMonthEntries(uid, monthKey);

  @override
  Stream<List<LedgerEntry>> watchEntriesInRange(
    String uid, {
    required String startDateKey,
    required String endDateKey,
  }) => _inner.watchEntriesInRange(
    uid,
    startDateKey: startDateKey,
    endDateKey: endDateKey,
  );

  @override
  Future<LedgerEntry?> getEntryById(String uid, String entryId) =>
      _inner.getEntryById(uid, entryId);

  @override
  LedgerEntry addEntry(String uid, LedgerEntry entry) {
    final saved = _inner.addEntry(uid, entry);
    if (isOffline) {
      pendingServerAcks.add(Completer<void>());
    }
    return saved;
  }

  @override
  void updateEntry(
    String uid, {
    required LedgerEntry previous,
    required LedgerEntry next,
  }) => _inner.updateEntry(uid, previous: previous, next: next);

  @override
  void deleteEntry(String uid, LedgerEntry entry) =>
      _inner.deleteEntry(uid, entry);

  @override
  Future<List<MonthSummary>> rebuildMonthSummaries(String uid) =>
      _inner.rebuildMonthSummaries(uid);

  @override
  Future<void> seedDemoLedger(String uid) => _inner.seedDemoLedger(uid);

  @override
  Future<void> deleteAllUserData(String uid) => _inner.deleteAllUserData(uid);
}

String _bnTaka(int taka, {bool withSymbol = false}) =>
    BanglaFormatters.formatPaisa(
      taka * 100,
      withSymbol: withSymbol,
      bangla: true,
    );

String _bnInt(int n) => BanglaFormatters.formatInt(n, bangla: true);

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

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('Full 12-step end-to-end user journey across the real app', (
    tester,
  ) async {
    // Realistic phone viewport (390x844 @ 1x) matching app design spec.
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});

    // Mock the REAL MethodChannels for local_auth and com.lal_khata/screen_security.
    const localAuthChannel = MethodChannel('plugins.flutter.io/local_auth');
    const screenSecurityChannel = MethodChannel(
      'com.lal_khata/screen_security',
    );
    final localAuthCalls = <String>[];
    final secureFlagCalls = <bool>[];
    var localAuthResult = true;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(localAuthChannel, (call) async {
          localAuthCalls.add(call.method);
          switch (call.method) {
            case 'isDeviceSupported':
              return true;
            case 'authenticate':
              return localAuthResult;
            case 'getAvailableBiometrics':
              return <String>['fingerprint'];
            case 'stopAuthentication':
              return true;
            default:
              return null;
          }
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(screenSecurityChannel, (call) async {
          if (call.method == 'setSecureFlag') {
            final args = Map<Object?, Object?>.from(
              call.arguments as Map<Object?, Object?>,
            );
            secureFlagCalls.add(args['enabled']! as bool);
          }
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(localAuthChannel, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(screenSecurityChannel, null);
    });

    // Mutable fake clock starting 2026-12-21 10:00 local time.
    var fakeNow = DateTime(2026, 12, 21, 10, 0);

    // Real Firestore repositories backed by FakeFirebaseFirestore + fake auth.
    final fakeFirestore = FakeFirebaseFirestore();
    final authRepo = _PasswordFakeAuthRepository();
    addTearDown(authRepo.dispose);

    final innerLedgerRepo = FirestoreLedgerRepository(firestore: fakeFirestore);
    final ledgerRepo = _OfflineSimulatingLedgerRepository(innerLedgerRepo);
    final bakiRepo = FirestoreBakiRepository(
      firestore: fakeFirestore,
      clock: () => fakeNow,
    );
    final milanRepo = FirestoreMilanRepository(firestore: fakeFirestore);
    final bazarRepo = FirestoreBazarListRepository(
      firestore: fakeFirestore,
      clock: () => fakeNow,
    );

    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(() => fakeNow),
        authRepositoryProvider.overrideWithValue(authRepo),
        ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
        bakiRepositoryProvider.overrideWithValue(bakiRepo),
        milanRepositoryProvider.overrideWithValue(milanRepo),
        bazarListRepositoryProvider.overrideWithValue(bazarRepo),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const LalKhataApp(),
      ),
    );
    await tester.pumpAndSettle();

    // =========================================================================
    // STEP 1: Sign up -> /welcome -> enter name, opening cash 3,000, bKash 4,000,
    //         opening date = today -> Cover shows today's page.
    // =========================================================================
    expect(find.text('খাতায় প্রবেশ করুন'), findsOneWidget);
    await _tapVisible(tester, find.byKey(const ValueKey('auth_toggle_mode_btn')));
    expect(find.text('নতুন খাতা খুলুন'), findsAtLeastNWidgets(1));

    await tester.enterText(
      find.byKey(const ValueKey('auth_name_field')),
      'রাফি',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth_email_field')),
      'rafi@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth_password_field')),
      'secret123',
    );
    await _tapVisible(tester, find.byKey(const ValueKey('auth_submit_btn')));

    // Redirected to /welcome because users/{uid} does not exist yet.
    expect(find.text('স্বাগতম'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('welcome_name_field')),
      'রাফি',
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

    // Cover displays user's name, current month volume, and today's page 21 / 31.
    expect(find.text('লাল খাতা'), findsOneWidget);
    expect(find.text('রাফি'), findsOneWidget);
    expect(find.text('ডিসেম্বর ২০২৬'), findsOneWidget);
    expect(find.text('${_bnInt(21)} / ${_bnInt(31)}'), findsOneWidget);
    expect(find.text('আজকের পাতা খুলুন'), findsOneWidget);

    final user1Uid = authRepo.currentUser!.uid;
    final savedProfileSnap = await fakeFirestore
        .collection('users')
        .doc(user1Uid)
        .get();
    expect(savedProfileSnap.data()?['openingDate'], '2026-12-21');

    // =========================================================================
    // STEP 2: Today's page: write jama 500 (cash, no category) and khoroch 200
    //         (cash, category খাবার). Assert closing 7,300 & cash balance 3,300.
    //         Edit khoroch to 250 -> closing 7,250, then change back to 200.
    // =========================================================================
    await _tapVisible(tester, find.text('আজকের পাতা খুলুন'));
    expect(find.text('আজকের পাতা'), findsOneWidget);
    expect(find.text('পাতা ${_bnInt(21)}'), findsOneWidget);
    expect(find.text('পূর্বের জের'), findsOneWidget);
    expect(find.text(_bnTaka(7000)), findsAtLeastNWidgets(1));

    // Write জমা 500 (cash, no category).
    await _tapVisible(tester, find.text('লিখুন'));
    await _tapVisible(tester, find.byKey(const ValueKey('write_type_joma')));
    await tester.enterText(
      find.byKey(const ValueKey('write_desc_field')),
      'টিউশনি',
    );
    await _tapKeypadDigits(tester, '500');
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('write_amount_display'))).data,
      _bnTaka(500, withSymbol: true),
    );
    await _tapVisible(tester, find.byKey(const ValueKey('write_submit_btn')));

    // Write খরচ 200 (cash, category খাবার — default).
    await _tapVisible(tester, find.text('লিখুন'));
    await tester.enterText(
      find.byKey(const ValueKey('write_desc_field')),
      'দুপুরের খাবার',
    );
    await _tapKeypadDigits(tester, '200');
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('write_amount_display'))).data,
      _bnTaka(200, withSymbol: true),
    );
    await _tapVisible(tester, find.byKey(const ValueKey('write_submit_btn')));

    // Assert Today's page closing 7,300, cash balance 3,300, and jama has no category.
    expect(find.text('টিউশনি'), findsOneWidget);
    expect(find.text('দুপুরের খাবার'), findsOneWidget);
    expect(find.text(_bnTaka(7300)), findsOneWidget);
    expect(container.read(bookCashPaisaProvider).requireValue, 330000);
    final dayEntriesSnap = await fakeFirestore
        .collection('users')
        .doc(user1Uid)
        .collection('entries')
        .get();
    final jamaDoc = dayEntriesSnap.docs.firstWhere(
      (d) => d.data()['type'] == 'joma',
    );
    expect(jamaDoc.data()['category'], '');

    // Also verify cash balance visually on Milan ("খাতায় আছে ৳ ৩,৩০০").
    await _tapVisible(tester, find.text('মিলান'));
    expect(find.text(_bnTaka(3300, withSymbol: true)), findsOneWidget);
    await _tapVisible(tester, find.text('আজ'));

    // Edit khoroch 200 -> 250 -> closing 7,250.
    await _tapVisible(tester, find.text('দুপুরের খাবার'));
    expect(find.text('লেখা সম্পাদনা'), findsOneWidget);
    final backspaceFinder = find.byKey(const ValueKey('keypad_backspace'));
    await tester.ensureVisible(backspaceFinder);
    await tester.longPress(backspaceFinder);
    await tester.pump();
    await _tapKeypadDigits(tester, '250');
    await _tapVisible(tester, find.byKey(const ValueKey('write_submit_btn')));
    expect(find.text(_bnTaka(7250)), findsOneWidget);

    // Change it back 250 -> 200 -> closing 7,300.
    await _tapVisible(tester, find.text('দুপুরের খাবার'));
    await tester.ensureVisible(backspaceFinder);
    await tester.longPress(backspaceFinder);
    await tester.pump();
    await _tapKeypadDigits(tester, '200');
    await _tapVisible(tester, find.byKey(const ValueKey('write_submit_btn')));
    expect(find.text(_bnTaka(7300)), findsOneWidget);
    expect(container.read(bookCashPaisaProvider).requireValue, 330000);

    // =========================================================================
    // STEP 3: Advance fake clock to 2026-12-22 without restart.
    //         Assert carry "পূর্বের জের" is 7,300, then date jump back to Dec 21.
    // =========================================================================
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    fakeNow = DateTime(2026, 12, 22, 9, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.text('আজকের পাতা'), findsOneWidget);
    expect(find.text('পাতা ${_bnInt(22)}'), findsOneWidget);
    expect(find.text('পূর্বের জের'), findsOneWidget);
    expect(find.text(_bnTaka(7300)), findsAtLeastNWidgets(1));

    // Jump back to Dec 21 via "তারিখে যান" bottom sheet.
    await _tapVisible(tester, find.byKey(const ValueKey('page_badge_btn')));
    expect(find.text('তারিখে যান'), findsOneWidget);
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('calendar_day_2026-12-21')),
    );
    expect(find.text('পাতা ${_bnInt(21)}'), findsOneWidget);
    expect(find.text('দুপুরের খাবার'), findsOneWidget);
    expect(find.text(_bnTaka(7300)), findsOneWidget);

    // =========================================================================
    // STEP 4: Baki — add pabo 1,000 -> partial payment 400 (balance 600) ->
    //         edit payment txn -> delete payment txn -> settle to zero
    //         ("পরিশোধিত"). Assert exact current cash-book behavior as-is!
    // =========================================================================
    await _tapVisible(tester, find.text('বাকি'));
    expect(find.text('বাকির খাতা'), findsOneWidget);

    await _tapVisible(tester, find.byKey(const ValueKey('baki_add_button')));
    await tester.enterText(
      find.byKey(const ValueKey('baki_add_name')),
      'করিম',
    );
    await tester.enterText(
      find.byKey(const ValueKey('baki_add_amount')),
      '1000',
    );
    await _tapVisible(tester, find.byKey(const ValueKey('baki_add_save')));

    expect(find.text('করিম'), findsOneWidget);
    expect(find.text(_bnTaka(1000, withSymbol: true)), findsAtLeastNWidgets(1));
    // Adding a Baki person does NOT affect the cash book.
    expect(container.read(bookCashPaisaProvider).requireValue, 330000);

    final personId = container.read(bakiPeopleProvider).requireValue.single.id;

    // Partial payment of 400 (default "আজকের খাতাতেও লিখুন" is checked = true).
    await _tapVisible(tester, find.byKey(ValueKey('baki_settle_$personId')));
    final ledgerCheckbox = tester.widget<CheckboxListTile>(
      find.byType(CheckboxListTile),
    );
    expect(ledgerCheckbox.value, isTrue);
    await _tapKeypadDigits(tester, '400', prefix: 'settle_keypad');
    await _tapVisible(tester, find.byKey(const ValueKey('settle_confirm_btn')));

    expect(find.text(_bnTaka(600, withSymbol: true)), findsAtLeastNWidgets(1));
    // App currently writes a ৳ ৪০০ cash জমা entry on settle when the default
    // checkbox ("আজকের খাতাতেও লিখুন") is left checked: 3,300 -> 3,700.
    expect(container.read(bookCashPaisaProvider).requireValue, 370000);

    // Edit the payment txn (400 -> 300): person balance becomes 700,
    // linked ledger entry updates to 300 -> book cash drops 3,700 -> 3,600.
    final txnsAfterPartial = container
        .read(bakiPersonTxnsProvider(personId))
        .requireValue;
    final paymentTxn = txnsAfterPartial.firstWhere(
      (t) => t.amountPaisa == 40000,
    );
    expect(paymentTxn.hasLinkedLedgerEntry, isTrue);
    final paymentTxnFinder = find.byKey(ValueKey('baki_txn_${paymentTxn.id}'));
    await tester.ensureVisible(paymentTxnFinder);
    await tester.longPress(paymentTxnFinder);
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('baki_txn_menu_edit')));
    await tester.enterText(
      find.byKey(const ValueKey('baki_txn_edit_amount')),
      '300',
    );
    await _tapVisible(tester, find.byKey(const ValueKey('baki_txn_edit_save')));
    expect(find.text(_bnTaka(700, withSymbol: true)), findsAtLeastNWidgets(1));
    expect(container.read(bookCashPaisaProvider).requireValue, 360000);

    // Delete the payment txn: confirmation mentions linked খাতার লেখা;
    // person balance returns to 1,000 and book cash returns to 3,300.
    await tester.ensureVisible(paymentTxnFinder);
    await tester.longPress(paymentTxnFinder);
    await tester.pumpAndSettle();
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('baki_txn_menu_delete')),
    );
    expect(find.textContaining('খাতার লেখাটিও মুছে যাবে'), findsOneWidget);
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('baki_txn_delete_confirm_btn')),
    );
    expect(find.text(_bnTaka(1000, withSymbol: true)), findsAtLeastNWidgets(1));
    expect(container.read(bookCashPaisaProvider).requireValue, 330000);

    // Settle full 1,000 to verify zero-balance state shows "পরিশোধিত"
    // and book cash becomes 3,300 + 1,000 = 4,300.
    await _tapVisible(tester, find.byKey(ValueKey('baki_settle_$personId')));
    await _tapVisible(tester, find.byKey(const ValueKey('settle_full_btn')));
    await _tapVisible(tester, find.byKey(const ValueKey('settle_confirm_btn')));

    expect(
      find.byKey(ValueKey('baki_settled_card_$personId')),
      findsOneWidget,
    );
    expect(find.text('পরিশোধিত'), findsOneWidget);
    expect(container.read(bookCashPaisaProvider).requireValue, 430000);

    // =========================================================================
    // STEP 5: Milan — book cash is 4,300 (3,300 from Step 2 + 1,000 from Step 4
    //         full settle). Count 4,300 -> "হিসাব মিলেছে" -> stamp seal ->
    //         streak 1 -> reopen same day: counts persist, no dup adj, locked.
    // =========================================================================
    await _tapVisible(tester, find.text('মিলান'));
    expect(find.text('হিসাব মিলান'), findsOneWidget);
    expect(find.text(_bnTaka(4300, withSymbol: true)), findsOneWidget);

    // Count 4,300 (4x1000 + 3x100).
    for (var i = 0; i < 4; i++) {
      await _tapVisible(tester, find.byKey(const ValueKey('milan_inc_1000')));
    }
    for (var i = 0; i < 3; i++) {
      await _tapVisible(tester, find.byKey(const ValueKey('milan_inc_100')));
    }
    expect(find.text('হিসাব মিলেছে'), findsOneWidget);

    // Stamp seal -> streak 1.
    await _tapVisible(tester, find.text('সিল দিন'));
    expect(find.text('সিল দেওয়া হয়েছে'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('milan_streak_text')),
      findsOneWidget,
    );
    expect(find.text('টানা ${_bnInt(1)} দিন সিল দিয়েছেন'), findsOneWidget);

    // Dismiss snackbar, navigate away and reopen Milan the same day.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.text('আজ'));
    await _tapVisible(tester, find.text('মিলান'));

    // Counts persist (4x1000, 3x100 = 4,300), no adjustment created, cannot seal twice.
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('milan_count_1000'))).data,
      _bnInt(4),
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('milan_count_100'))).data,
      _bnInt(3),
    );
    final sealedButton = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'সিল দেওয়া হয়েছে'),
    );
    expect(sealedButton.onPressed, isNull);
    final decEntriesBeforeReopen =
        (await fakeFirestore
                .collection('users')
                .doc(user1Uid)
                .collection('entries')
                .get())
            .docs;
    expect(
      decEntriesBeforeReopen.where(
        (d) =>
            (d.data()['description'] as String).contains('অজানা'),
      ),
      isEmpty,
    );

    // =========================================================================
    // STEP 6: Month summary — jama 1,500 (500 + 1,000 settle), khoroch 200,
    //         category খাবার 200, seal count 1 / 2 (opening Dec 21..today Dec 22).
    // =========================================================================
    await _tapVisible(tester, find.text('খাতা'));
    await _tapVisible(tester, find.byKey(const ValueKey('cover_volume_row')));
    expect(find.text('খণ্ডের যোগফল'), findsOneWidget);
    expect(find.text('ডিসেম্বর ২০২৬'), findsOneWidget);

    expect(find.text(_bnTaka(1500)), findsAtLeastNWidgets(1));
    expect(find.text(_bnTaka(200)), findsAtLeastNWidgets(1));
    expect(find.text('খাবার'), findsOneWidget);
    expect(find.text('${_bnInt(100)}%'), findsAtLeastNWidgets(1));

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('month_sealed_days_value')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('month_sealed_days_value')))
          .data,
      '${_bnInt(1)} / ${_bnInt(2)}',
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('seal_circle_stamped_2026-12-22')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.byKey(const ValueKey('seal_circle_stamped_2026-12-22')),
      findsOneWidget,
    );

    // =========================================================================
    // STEP 7: Bazar list — add চাল 120 and ডাল 100 -> "বাজার শেষ, খাতায় লিখুন"
    //         opens Write prefilled: khoroch, category বাজার, ৳ ২২০, "চাল, ডাল".
    // =========================================================================
    await _tapVisible(tester, find.byKey(const ValueKey('month_back_btn')));
    await _tapVisible(tester, find.byKey(const ValueKey('cover_bazar_list_btn')));
    expect(find.text('বাজারের ফর্দ'), findsOneWidget);

    // Add চাল 120
    await tester.enterText(
      find.byKey(const ValueKey('bazar_item_name_field')),
      'চাল',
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
    await _tapVisible(tester, find.byKey(const ValueKey('bazar_item_add_btn')));

    // Add ডাল 100
    await tester.enterText(
      find.byKey(const ValueKey('bazar_item_name_field')),
      'ডাল',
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
    await _tapVisible(tester, find.byKey(const ValueKey('bazar_item_add_btn')));

    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('bazar_estimated_total')))
          .data,
      'আনুমানিক মোট ${_bnTaka(220, withSymbol: true)}',
    );

    // Check both items so "বাজার শেষ, খাতায় লিখুন" is enabled.
    final bazarItems = container.read(bazarListItemsProvider).requireValue;
    expect(bazarItems.length, 2);
    for (final item in bazarItems) {
      await _tapVisible(tester, find.byKey(ValueKey('bazar_check_${item.id}')));
    }

    await _tapVisible(tester, find.byKey(const ValueKey('bazar_finish_btn')));
    expect(find.text('নতুন লেখা'), findsOneWidget);

    // Assert Write prefill: খরচ, category বাজার, amount ৳ ২২০, memo "চাল, ডাল".
    final prefilledAmountText = tester.widget<Text>(
      find.byKey(const ValueKey('write_amount_display')),
    );
    expect(prefilledAmountText.data, _bnTaka(220, withSymbol: true));
    expect(prefilledAmountText.style?.color, AppColors.khoroch);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('write_desc_field')))
          .controller!
          .text,
      'চাল, ডাল',
    );
    final bazarChipText = tester.widget<Text>(find.text('বাজার'));
    expect(bazarChipText.style?.color, AppColors.paperWhite);

    // =========================================================================
    // STEP 8: SMS paste — invented bKash message -> prefill jama 500 (NOT 1,500,
    //         NOT 0); garbage text -> "মেসেজ থেকে টাকা পাওয়া যায়নি".
    // =========================================================================
    await _tapVisible(tester, find.byKey(const ValueKey('write_sms_paste_btn')));
    await tester.enterText(
      find.byKey(const ValueKey('sms_paste_input')),
      'You have received Tk 500.00 from 01XXXXXXXXX. '
      'Fee Tk 0.00. Balance Tk 1,500.00. TrxID ABC123XYZ',
    );
    await _tapVisible(tester, find.byKey(const ValueKey('sms_paste_read_btn')));

    expect(find.byKey(const ValueKey('sms_paste_preview')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('sms_paste_preview')),
        matching: find.text(_bnTaka(500, withSymbol: true)),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('sms_paste_preview')),
        matching: find.text(_bnTaka(1500, withSymbol: true)),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('sms_paste_preview')),
        matching: find.text(_bnTaka(0, withSymbol: true)),
      ),
      findsNothing,
    );

    await _tapVisible(tester, find.byKey(const ValueKey('sms_paste_fill_btn')));
    final smsAmountText = tester.widget<Text>(
      find.byKey(const ValueKey('write_amount_display')),
    );
    expect(smsAmountText.data, _bnTaka(500, withSymbol: true));
    expect(smsAmountText.style?.color, AppColors.joma);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('write_desc_field')))
          .controller!
          .text,
      contains('বিকাশ পেলাম'),
    );
    final sourceToggle = tester.widget<SegmentedToggle<PaymentSource>>(
      find.byType(SegmentedToggle<PaymentSource>),
    );
    expect(sourceToggle.selected, PaymentSource.bkash);

    // Garbage text -> "মেসেজ থেকে টাকা পাওয়া যায়নি" and nothing guessed.
    await _tapVisible(tester, find.byKey(const ValueKey('write_sms_paste_btn')));
    await tester.enterText(
      find.byKey(const ValueKey('sms_paste_input')),
      'random noise hello world 12345 xyz',
    );
    await _tapVisible(tester, find.byKey(const ValueKey('sms_paste_read_btn')));
    expect(find.byKey(const ValueKey('sms_paste_error')), findsOneWidget);
    expect(find.text('মেসেজ থেকে টাকা পাওয়া যায়নি'), findsOneWidget);
    expect(find.byKey(const ValueKey('sms_paste_preview')), findsNothing);
    expect(find.byKey(const ValueKey('sms_paste_fill_btn')), findsNothing);

    // Dismiss SMS sheet and close Write without saving so Bazar items persist.
    Navigator.of(tester.element(find.byKey(const ValueKey('sms_paste_input'))))
        .pop();
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byIcon(Icons.close));
    await _tapVisible(tester, find.byKey(const ValueKey('bazar_list_back_btn')));
    expect(find.text('লাল খাতা'), findsOneWidget);

    // =========================================================================
    // STEP 9: App lock via mocked local_auth & screen_security MethodChannels:
    //         enable -> setSecureFlag(true) -> background >30s -> lock screen ->
    //         unlock -> back on ledger -> disable -> setSecureFlag(false).
    // =========================================================================
    secureFlagCalls.clear();
    localAuthCalls.clear();
    await _tapVisible(tester, find.byKey(const ValueKey('cover_name_row')));
    await _tapVisible(tester, find.byKey(const ValueKey('app_lock_switch')));

    expect(localAuthCalls, contains('authenticate'));
    expect(secureFlagCalls.last, isTrue);

    // Close settings sheet and open Today's page (ledger).
    Navigator.of(tester.element(find.byKey(const ValueKey('app_lock_switch'))))
        .pop();
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.text('আজকের পাতা খুলুন'));
    expect(find.text('আজকের পাতা'), findsOneWidget);

    // Background for 45 seconds (> 30s threshold) -> lock screen appears.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    fakeNow = fakeNow.add(const Duration(seconds: 45));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('app_lock_screen')), findsOneWidget);
    expect(find.text('খাতা বন্ধ আছে'), findsOneWidget);

    // Unlock via mocked local_auth -> back on ledger.
    localAuthResult = true;
    await _tapVisible(tester, find.byKey(const ValueKey('app_lock_unlock_btn')));
    expect(find.byKey(const ValueKey('app_lock_screen')), findsNothing);
    expect(find.text('আজকের পাতা'), findsOneWidget);

    // Disable app lock -> setSecureFlag(false).
    await _tapVisible(tester, find.text('খাতা'));
    await _tapVisible(tester, find.byKey(const ValueKey('cover_name_row')));
    await _tapVisible(tester, find.byKey(const ValueKey('app_lock_switch')));
    expect(secureFlagCalls.last, isFalse);

    // =========================================================================
    // STEP 10: Sign out -> sign in same user: entries, baki person, seal & bazar
    //          items all persist. Sign in different user: zero User 1 data visible.
    // =========================================================================
    await _tapVisible(tester, find.byKey(const ValueKey('cover_sign_out_btn')));
    expect(find.text('খাতায় প্রবেশ করুন'), findsOneWidget);

    // Sign in again as User 1.
    await tester.enterText(
      find.byKey(const ValueKey('auth_email_field')),
      'rafi@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth_password_field')),
      'secret123',
    );
    await _tapVisible(tester, find.byKey(const ValueKey('auth_submit_btn')));
    expect(find.text('রাফি'), findsOneWidget);

    // Verify bazar items persist.
    await _tapVisible(tester, find.byKey(const ValueKey('cover_bazar_list_btn')));
    expect(find.text('চাল'), findsOneWidget);
    expect(find.text('ডাল'), findsOneWidget);
    await _tapVisible(tester, find.byKey(const ValueKey('bazar_list_back_btn')));

    // Verify entries persist (Dec 22 carry 7,300 & Dec 21 entries).
    await _tapVisible(tester, find.text('আজকের পাতা খুলুন'));
    expect(find.text(_bnTaka(7300)), findsAtLeastNWidgets(1));
    await _tapVisible(tester, find.byKey(const ValueKey('page_badge_btn')));
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('calendar_day_2026-12-21')),
    );
    expect(find.text('টিউশনি'), findsOneWidget);
    expect(find.text('দুপুরের খাবার'), findsOneWidget);

    // Verify Baki person persists.
    await _tapVisible(tester, find.text('বাকি'));
    expect(find.text('করিম'), findsOneWidget);
    expect(find.text('পরিশোধিত'), findsOneWidget);

    // Verify Milan seal & streak persist.
    await _tapVisible(tester, find.text('মিলান'));
    expect(find.text('সিল দেওয়া হয়েছে'), findsOneWidget);
    expect(find.text('টানা ${_bnInt(1)} দিন সিল দিয়েছেন'), findsOneWidget);

    // Sign out and sign up/in as a DIFFERENT user (User 2).
    await _tapVisible(tester, find.text('খাতা'));
    await _tapVisible(tester, find.byKey(const ValueKey('cover_name_row')));
    await _tapVisible(tester, find.byKey(const ValueKey('cover_sign_out_btn')));
    expect(find.text('খাতায় প্রবেশ করুন'), findsOneWidget);

    await _tapVisible(tester, find.byKey(const ValueKey('auth_toggle_mode_btn')));
    await tester.enterText(
      find.byKey(const ValueKey('auth_name_field')),
      'সাদিয়া',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth_email_field')),
      'sadia@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth_password_field')),
      'other1234',
    );
    await _tapVisible(tester, find.byKey(const ValueKey('auth_submit_btn')));
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('welcome_submit_button')),
    );

    // Assert NONE of User 1's data is visible to User 2.
    expect(find.text('সাদিয়া'), findsOneWidget);
    expect(find.text('রাফি'), findsNothing);

    await _tapVisible(tester, find.byKey(const ValueKey('cover_bazar_list_btn')));
    expect(find.text('চাল'), findsNothing);
    expect(find.text('ডাল'), findsNothing);
    expect(find.text('ফর্দ ফাঁকা। কেনার জিনিস যোগ করুন।'), findsOneWidget);
    await _tapVisible(tester, find.byKey(const ValueKey('bazar_list_back_btn')));

    await _tapVisible(tester, find.text('আজকের পাতা খুলুন'));
    expect(find.text('এই পাতায় এখনো কোনো লেখা নেই'), findsOneWidget);
    expect(find.text('টিউশনি'), findsNothing);
    expect(find.text(_bnTaka(7300)), findsNothing);

    await _tapVisible(tester, find.text('বাকি'));
    expect(find.text('করিম'), findsNothing);
    expect(find.text('এখনো কোনো বাকি লেখা হয়নি'), findsOneWidget);

    await _tapVisible(tester, find.text('মিলান'));
    expect(find.text('সিল দেওয়া হয়েছে'), findsNothing);
    expect(find.byKey(const ValueKey('milan_streak_text')), findsNothing);
    expect(find.text(_bnTaka(0, withSymbol: true)), findsAtLeastNWidgets(1));

    // Sign back in as User 1 for Step 11 (offline write) & Step 12 (account delete).
    await _tapVisible(tester, find.text('খাতা'));
    await _tapVisible(tester, find.byKey(const ValueKey('cover_name_row')));
    await _tapVisible(tester, find.byKey(const ValueKey('cover_sign_out_btn')));
    await tester.enterText(
      find.byKey(const ValueKey('auth_email_field')),
      'rafi@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth_password_field')),
      'secret123',
    );
    await _tapVisible(tester, find.byKey(const ValueKey('auth_submit_btn')));
    expect(find.text('রাফি'), findsOneWidget);

    // =========================================================================
    // STEP 11: Offline write — UI updates immediately with no spinner while
    //          server ack has not completed.
    // =========================================================================
    await _tapVisible(tester, find.text('আজকের পাতা খুলুন'));
    ledgerRepo.isOffline = true;
    await _tapVisible(tester, find.text('লিখুন'));
    await tester.enterText(
      find.byKey(const ValueKey('write_desc_field')),
      'অফলাইন চা',
    );
    await _tapKeypadDigits(tester, '50');

    final submitBtn = find.byKey(const ValueKey('write_submit_btn'));
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    // Pump immediately (without waiting for any server ack) and verify no spinner.
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('অফলাইন চা'), findsOneWidget);
    expect(ledgerRepo.pendingServerAcks.length, 1);
    expect(ledgerRepo.pendingServerAcks.single.isCompleted, isFalse);

    ledgerRepo.isOffline = false;
    await tester.pumpAndSettle();

    // =========================================================================
    // STEP 12: Account delete — wrong password deletes NOTHING; correct password
    //          deletes ALL collections, signs out, and redirects to /sign-in.
    // =========================================================================
    await _tapVisible(tester, find.text('খাতা'));
    await _tapVisible(tester, find.byKey(const ValueKey('cover_name_row')));

    // 12a. Wrong password -> nothing deleted.
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('settings_delete_account_row')),
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('delete_account_confirm_btn')),
    );
    await tester.enterText(
      find.byKey(const ValueKey('reauth_password_field')),
      'wrong-pass',
    );
    await _tapVisible(tester, find.byKey(const ValueKey('reauth_confirm_btn')));

    expect(
      find.text('পরিচয় যাচাই করা যায়নি। কোনো লেখা মুছে যায়নি।'),
      findsOneWidget,
    );
    expect(authRepo.currentUser?.uid, user1Uid);
    final user1Doc = fakeFirestore.collection('users').doc(user1Uid);
    expect((await user1Doc.get()).exists, isTrue);
    expect((await user1Doc.collection('entries').get()).docs, isNotEmpty);
    expect((await user1Doc.collection('monthSummaries').get()).docs, isNotEmpty);
    expect((await user1Doc.collection('people').get()).docs, isNotEmpty);
    expect((await user1Doc.collection('reconciliations').get()).docs, isNotEmpty);
    expect((await user1Doc.collection('listItems').get()).docs, isNotEmpty);

    // Dismiss snackbar before retrying with the correct password.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // 12b. Correct password -> all collections empty, signed out, redirected to /sign-in.
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('settings_delete_account_row')),
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('delete_account_confirm_btn')),
    );
    await tester.enterText(
      find.byKey(const ValueKey('reauth_password_field')),
      'secret123',
    );
    await _tapVisible(tester, find.byKey(const ValueKey('reauth_confirm_btn')));

    expect(authRepo.currentUser, isNull);
    expect(find.text('খাতায় প্রবেশ করুন'), findsOneWidget);

    expect((await user1Doc.get()).exists, isFalse);
    expect((await user1Doc.collection('entries').get()).docs, isEmpty);
    expect((await user1Doc.collection('monthSummaries').get()).docs, isEmpty);
    expect((await user1Doc.collection('people').get()).docs, isEmpty);
    expect(
      (await user1Doc
              .collection('people')
              .doc(personId)
              .collection('txns')
              .get())
          .docs,
      isEmpty,
    );
    expect((await user1Doc.collection('reconciliations').get()).docs, isEmpty);
    expect((await user1Doc.collection('listItems').get()).docs, isEmpty);
  });
}
