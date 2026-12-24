# Architecture & Engineering Decisions — Lal Khata (লাল খাতা)

## 1. Integer Poisha Money Representation (No `double`)
All monetary values across domain models, calculators, Firestore documents, and UI formatters are stored as signed or positive `int` poisha (`100` poisha = `৳ 1`), capped at `9,999,999,999` poisha (`৳ ৯,৯৯,৯৯,৯৯৯.৯৯`). `BanglaFormatters.parseTakaToPaisa` parses whole and fractional parts directly as integers without `double.parse`, and category percentages in `খণ্ডের যোগফল` use rounded integer division.

## 2. Denormalized `monthSummaries/{YYYY-MM}` & Date-Range Queries
Every `addEntry`, `updateEntry`, and `deleteEntry` computes `LedgerCalculator.monthSummaryDelta(previous: ..., next: ...)` and updates `entries/{id}` alongside every affected `monthSummaries/{YYYY-MM}` doc in a single Firestore `WriteBatch` using `FieldValue.increment`. Month pages, `খণ্ডের যোগফল`, and `তারিখে যান` 12-month search query `entries` strictly by single-field `date` ranges (`>= startDateKey` and `<= endDateKey`) — zero full-collection rebuild reads and zero composite index requirements.

## 3. Non-Awaited Batch Commits & Localized Error Snackbars
Firestore persistence is enabled (`persistenceEnabled: true`, `CACHE_SIZE_UNLIMITED`). Normal offline writes (`addEntry`, `updateEntry`, `deleteEntry`, `saveProfile`, `updateOpeningBalances`, Baki and Milan writes) never await `batch.commit()`, attaching `.catchError(...)` callbacks that display a localized Bangla snackbar via `rootScaffoldMessengerKey` (never raw exceptions).
- **Exception for B5 Account Deletion (`deleteAllUserData`):** Deleting an account must commit its ≤400-operation Firestore deletion batches *before* calling `FirebaseAuth.currentUser.delete()`, because deleting the Auth user immediately revokes `request.auth` and causes Firestore rules to reject subsequent deletes.

## 4. Strict `firestore.rules` Compliance & B5 Delete Rule
Every client write enforces the exact `firestore.rules` constraints (`description` 1–200 chars, `name` 1–120 chars, `amountPaisa` integer `> 0`, `category` string `""` when unselected, non-empty fallback for `people/{id}/txns/{txnId}.description` when a Baki memo is left empty). The single security-rules change made is updating `users/{userId}` from `allow delete: if false;` to `allow delete: if isOwner(userId);` to enable B5 account deletion.

## 5. Multi-User Session Isolation
`sessionEpochProvider` increments on every sign-out and account deletion, forcing every user-scoped Riverpod stream/family provider (`userProfileProvider`, `monthSummariesProvider`, `monthEntriesProvider`, `entriesRangeProvider`, `bakiPeopleProvider`, `bakiPersonTxnsProvider`, `todayReconciliationProvider`, `milanNoteCountsProvider`) to tear down and evict caches. All in-memory fallback repositories (`InMemoryLedgerRepository`, `InMemoryBakiRepository`, `InMemoryMilanRepository`) partition data strictly by `uid`.

## 6. Bundled Offline Fonts & Shared Paper Widgets
`TiroBangla` and `HindSiliguri` TTFs are bundled in `assets/fonts/` with `GoogleFonts.config.allowRuntimeFetching = false`. New features reuse `PaperScaffold`, `KhataHeader`, `LedgerTable`, `SegmentedToggle`, and `BanglaKeypad` — maintaining the flat paper-and-ink aesthetic with no charts, no gradients, no emoji, and no `DataTable`.

## 7. First-Time `/welcome` Gate, `/sign-in` Route & Live `clockProvider`
`FirebaseAuthRepository` does not auto-create `users/{uid}`; missing profiles redirect to `/welcome` (saving `openingDate` alongside opening balances). The canonical auth route is `/sign-in` (with `/auth` redirecting to `/sign-in`). All dates read `clockProvider` (`--dart-define=FAKE_TODAY=YYYY-MM-DD` in debug builds only, ignored in release) and roll over automatically at midnight and on app resume.

## 8. Debug-Only Demo Convenience & Shelf Behavior
- In debug builds (`kDebugMode`), `/sign-in` exposes `"ডেমো খাতা খুলুন"` when Firebase is unconfigured, and long-pressing `লাল খাতা` on Cover writes the 21 December 2026 demo dataset (`জমা ১০,০০০`, `খরচ ১,৫৫০`, closing `১৮,৪৫০`) into Firestore and rebuilds `monthSummaries`.
- Tapping the Cover `খণ্ড` row opens `/month/:yyyy-mm`, tapping the Cover `পাতা` row (or Today's `পাতা ২১` badge) opens `তারিখে যান` & search, and tapping a mini-book on the Cover shelf opens that month's first page (`/page/<yyyy-mm>-01`).

## 9. On-Device App Lock (`local_auth`) & Daily Reminder (`flutter_local_notifications`)
- **App Lock (B3):** Stored per-device in `shared_preferences` (never Firestore). `MainActivity` inherits `FlutterFragmentActivity`, `AndroidManifest.xml` declares `USE_BIOMETRIC`, `styles.xml` inherits `Theme.AppCompat`, and `ios/Runner/Info.plist` includes `NSFaceIDUsageDescription`. Availability checks `LocalAuthentication.isDeviceSupported()` (requiring actual screen lock or enrolled biometrics) and `authenticate(..., options: AuthenticationOptions(biometricOnly: false, stickyAuth: true))` accepts PIN, pattern, passcode, and biometrics. Locks on app start and after `> 30s` in background.
- **Daily Reminder (B6):** Uses `flutter_local_notifications` with core library desugaring enabled in `android/app/build.gradle.kts`, `POST_NOTIFICATIONS` + `RECEIVE_BOOT_COMPLETED` + scheduled boot receivers in `AndroidManifest.xml`, and `AndroidScheduleMode.inexactAllowWhileIdle` for reliable Android 13+ daily delivery without Play-Store-restricted exact-alarm permissions. Notification permission is requested only when the user enables the switch.

## 10. Tactile Ledger Animations & Reduced-Motion Respect (C1)
All C1 animations use built-in Flutter primitives (zero third-party animation packages): a 350 ms `Curves.easeInOut` perspective `rotateY` page turn around the left spine with a flat translucent edge shadow strip (falling back to the 200 ms `SlideTransition` when `MediaQuery.disableAnimations` is true), a 250 ms fade-in for newly created entry rows, and a 300 ms `Curves.easeOut` seal drop-in (`1.6x`, `8°` -> `1x`, `0°`) paired with `HapticFeedback.heavyImpact()`.

## 11. Seal Log (`সিলের খাতা`), Bazar List (`বাজারের ফর্দ`) & Paste-Only SMS Parsing (C2–C4)
- **Seal Log (C2):** Reuses `users/{uid}/reconciliations/{date}` by storing `adjustmentPaisa` (`< 0` for `অজানা খরচ`, `> 0` for `অজানা জমা`) with no new collection; month seal circles and consecutive streak read bounded date-range queries.
- **Bazar List (C3):** Stored under `users/{uid}/listItems/{id}` with owner-only validated `firestore.rules` (`name` 1–80 chars, `estimatePaisa` null or int `>= 0`, `checked` bool), included in `deleteAllUserData(uid)`. Finishing shopping passes a `WritePrefill` via `GoRouter` `extra` so checked items are deleted only after the ledger entry is actually saved.
- **Paste-Only SMS Parser (C4):** Strictly user-pasted text (zero SMS permissions, never reads SMS inbox). `parseMobileMoneySms` strips fee and balance clauses before scanning for `Tk`/`৳` amounts so fees and balances are never misread as the transaction amount; formats should still be verified against real carrier/bKash messages on device.
