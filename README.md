# Lal Khata (লাল খাতা)

A Bangla-first, cloth-bound daily money-book app built with Flutter and Firebase.

- **One page = one day (পাতা)**, **one month = one volume (খণ্ড)**
- Authentic red-cloth cover, ruled ledger paper (`নং | বিবরণ | জমা | খরচ`), carry row (`পূর্বের জের`), daily totals (`আজকের যোগফল`), and closing balance (`পরের পাতায় জের`)
- **Integer poisha** money arithmetic (`int amountPaisa`, never `double`) with Bangla digits, `৳`, and Indian grouping (`১২,৩৪,৫৬৭`)
- Offline-first Firestore writes (persistent cache enabled; `WriteBatch.commit()` is never awaited for normal writes, with localized Bangla error snackbars)
- Bundled offline `Tiro Bangla` & `Hind Siliguri` fonts (`assets/fonts/`, runtime font fetching disabled)
- Bangla (`bn`) default localization with live `বাংলা / English` switching and zero hard-coded widget strings

---

## Screens & Features

1. **Sign In (`/sign-in`) & Onboarding (`/welcome`)** — Email/Password sign-in, sign-up (`নতুন খাতা খুলুন`), `"পাসওয়ার্ড ভুলে গেছেন?"` reset dialog, Google Sign-In, Bangla Firebase error table, and first-time `/welcome` onboarding collecting name + three opening balances (`হাতে নগদ`, `বিকাশ`, `কার্ড`, with shared Bangla keypad) to create `users/{uid}` and save `openingDate`.
2. **Cover (`/cover`)** — Maroon cloth weave, gold stitched spine, double gold frame, solid gold swallowtail ribbon, cream label card (`নাম` opens Settings, `খণ্ড` opens Volume Summary, `পাতা` opens Date-Jump & Search), scrollable past-months shelf (`পুরনো খাতা`, opening each month's first page), outlined gold **`বাজারের ফর্দ`** CTA above gold **`আজকের পাতা খুলুন`**, and debug-only long-press title `"Load demo data"`.
3. **Today's Page (`/page/:date`)** — Custom ruled ledger (no `DataTable`), tappable `পাতা ২১` badge (`তারিখে যান` + 12-month search), `পূর্বের জের`, tap row to edit, swipe-to-delete with Undo, 250 ms fade-in for newly written rows, blank ruled filler lines, footer totals, floating `লিখুন` pill, 350 ms 3D perspective page-turn animation around the left spine (falling back to 200 ms slide when `MediaQuery.disableAnimations` is true) capped at tomorrow, and dedicated empty/loading/error states.
4. **Volume Summary (`/month/:yyyy-mm`, full-screen)** — `খণ্ডের যোগফল` with `‹ ›` month navigation, `শুরুর জের / মোট জমা / মোট খরচ / শেষ জের`, `খরচের খাত` category breakdown with counts and Bangla percentages (uncategorized expenses grouped in `অন্যান্য`), `কোথায় কত` source table (`হাতে নগদ`, `বিকাশ`, `কার্ড`), **`হিসাব মিলান` (`সিলের খাতা`)** table (`সিল দেওয়া দিন`, `অজানা খরচ`, `অজানা জমা`) + interactive 28–31 day seal circles strip, and `প্রথম পাতা খুলুন`.
5. **Bazar List (`/list`, full-screen)** — `বাজারের ফর্দ` ruled shopping checklist (`users/{uid}/listItems`), swipe-to-delete, Bangla keypad optional estimated price, pinned `আনুমানিক মোট` footer, and `বাজার শেষ, খাতায় লিখুন` prefilled handoff into Write (removing checked items after save while keeping unchecked items).
6. **Date-Jump & Search (`তারিখে যান`)** — Paper bottom sheet with month calendar (entry ink dots, today ring, `আজ` button, disabled dates before opening date or after tomorrow) and 12-month in-memory Bangla/English case-insensitive search (newest first, up to 50 results).
7. **Write Entry (`/write` & `/write?edit=id`)** — `জমা | খরচ` toggle, header paste-only **`মেসেজ থেকে লিখুন`** bKash SMS parser (never reads SMS inbox / zero SMS permissions), underlined `বিবরণ` (200-char max), large `৳` display (up to `৳ ৯,৯৯,৯৯,৯৯৯.৯৯`), optional deselectable category chips, source selector (`হাতে নগদ | বিকাশ | কার্ড`), custom Bangla keypad with poisha decimal support, tappable date caption picker, edit mode (`লেখা সম্পাদনা`, `সংরক্ষণ করুন`, delete confirmation), and atomic cross-month summary updates.
8. **Baki (`/baki`)** — Person ledger with `মোট পাবো` / `মোট দেবো` cards, net line, `সবাই | পাবো | দেবো` filter, expandable person cards with history, `তাগাদা পাঠান` (`sms:` reminder, disabled when phone is empty), `টাকা পেলাম` (for পাবো) / `শোধ করলাম` & `আরও বাকি` (for দেবো), Bangla keypad settle sheet with `সব টাকা মিটিয়ে দিন` and overpay guard (`বাকির চেয়ে বেশি লেখা যাবে না`), settled people archive/delete support, and long-press menu (`সম্পাদনা`, `আর্কাইভ করুন`, `মুছে ফেলুন`).
9. **Hisab Milan (`/milan`)** — Cash-in-hand reconciliation (`খাতায় আছে` vs `আপনি গুনলেন`), consecutive seal streak line (`টানা X দিন সিল দিয়েছেন`), ruled note counter (`১০০০`, `৫০০`, `১০০`, `৫০`, `২০`, `১০`), shortfall/surplus adjustment buttons (`অজানা খরচ হিসেবে লিখুন` / `অজানা জমা হিসেবে লিখুন`, storing `adjustmentPaisa`), and animated drop-in rubber-stamp seal (`হিসাব মিলেছে`, `সিল দিন`, `HapticFeedback.heavyImpact()`).
10. **Khata Settings Sheet** — Scrollable paper sheet in 4 sections:
   - **ভাষা**: `বাংলা / English` switch
   - **নিরাপত্তা**: **অ্যাপ লক** (`local_auth` + `shared_preferences`, device PIN/pattern/biometrics, locks on start and >30s background) & **রোজ মনে করিয়ে দিন** (`flutter_local_notifications`, default `৯:০০ রাত`, permission requested only when enabled)
   - **শুরুর টাকা**: Edit starting `হাতে নগদ`, `বিকাশ`, `কার্ড` amounts with the Bangla keypad (preserving `openingDate`)
   - **অ্যাকাউন্ট**: `বেরিয়ে যান` (invalidating all user caches) & `অ্যাকাউন্ট মুছে ফেলুন` (chunked ≤400-op Firestore cleanup + Auth deletion with `requires-recent-login` handling)

---

## Getting Started

### 1. Install dependencies & generate localizations

```bash
flutter pub get
flutter gen-l10n
```

### 2. Run in Debug Preview Mode with `FAKE_TODAY` (no Firebase credentials required)

In **debug builds** (`kDebugMode`), pass `--dart-define=FAKE_TODAY=2026-12-21` so `clockProvider` pins "today" to **21 December 2026** (release builds always ignore `FAKE_TODAY`). When `flutterfire configure` has not been run yet, tap **`ডেমো খাতা খুলুন`** on the sign-in screen to inspect the 21 Dec 2026 verification dataset (`পাতা ২১ / ৩১`, Dec monthly `জমা ১০,০০০`, `খরচ ১,৫৫০`, today carry `১৩,৮৫০`, today জমা `৫,০০০`, today খরচ `৪০০`, closing `১৮,৪৫০`, book cash `২,৮৫০`, Baki `২,৩০০` / `৮০০`, counted cash `২,৮০০`):

```bash
flutter run --dart-define=FAKE_TODAY=2026-12-21
```

### 3. Run against the Local Firebase Emulator Suite

```bash
firebase emulators:start
flutter run --dart-define=USE_EMULATOR=true --dart-define=FAKE_TODAY=2026-12-21
```

After signing in and completing `/welcome`, **long-press `লাল খাতা`** on the Cover screen (debug builds only) to seed the 21 December 2026 demo dataset into Firestore and rebuild `monthSummaries`.

### 4. Connect a Real Firebase Project & Deploy Security Rules

```bash
flutterfire configure
firebase deploy --only firestore:rules
```

> **Important:** `firestore.rules` validates owner-only writes on all collections including `users/{uid}` delete, `people/{personId}/txns/{txnId}` create & update, `reconciliations/{dateId}`, and `users/{uid}/listItems/{itemId}` (`বাজারের ফর্দ`). Run `firebase deploy --only firestore:rules` before shipping.

---

## Still Needs a Real-Device Check

Verify these on a physical Android phone signed with your release keystore before shipping:
- **Google sign-in** (with release SHA-1 & SHA-256 registered in Firebase Console)
- **Daily reminder notification after reboot** (Android 13+ permission + post-reboot delivery)
- **App lock and Recents preview** (biometric/PIN unlock, >30s background relock, `FLAG_SECURE` hides Recents when ON and allows screenshots when OFF)
- **Real bKash SMS paste** (test Received, Send Money, Cash Out, Payment against live carrier templates)
- **Airplane-mode sync** (write entries & stamp Milan offline, restart offline, then reconnect and verify Firestore sync)
- **Account delete on a throwaway account** (re-auth prompt -> all Firestore docs & Auth user removed)

---

## Verification & Build

```bash
flutter analyze
flutter test
flutter build apk
```

Test suites:
- [test/money_formatter_test.dart](test/money_formatter_test.dart) — Poisha formatting, Indian grouping, Bangla digits, parsing
- [test/ledger_calculator_test.dart](test/ledger_calculator_test.dart) — Carry, totals, book cash, `monthSummaryDelta`, `summarizePerson`
- [test/firestore_repository_test.dart](test/firestore_repository_test.dart) — `fake_cloud_firestore` sync vs `rebuildMonthSummaries()`, Baki & Milan persistence
- [test/reconciliation_test.dart](test/reconciliation_test.dart) — Hisab Milan calculation & seal matching
- [test/time_rollover_test.dart](test/time_rollover_test.dart) — Year rollover (`2026-12-31` -> `2027-01-01`), leap year (`2028-02-29`), multi-month shelf scroll, midnight/resume rollover
- [test/widget_test.dart](test/widget_test.dart) — Core screens, auth errors, `/welcome`, edit/delete, Baki keypad settle & overpay guard, Milan, `1.3x` text scale on `360x800` & `430x932`
- [test/part_a_and_b_test.dart](test/part_a_and_b_test.dart) — Demo Dec summary (`১০,০০০` / `১,৫৫০` / `১৮,৪৫০`), `খরচের খাত` percentages, B2 date-jump & search, B3 App Lock logic, B4 opening balance carry updates, B5 >400-doc multi-batch account delete & `requires-recent-login`, B6 daily reminder, multi-user sign-out isolation, empty states, and extreme amount/text overflow tests
- [test/part_c_features_test.dart](test/part_c_features_test.dart) — C1 page-turn & seal drop math + `disableAnimations` fallback, C2 seal streak + month seal log + day circles, C3 `বাজারের ফর্দ` CRUD/delete-account/prefilled Write handoff, and C4 paste-only bKash SMS parser & sheet UI
- [test/qa_audit_test.dart](test/qa_audit_test.dart) & [test/audit_followup_test.dart](test/audit_followup_test.dart) — Release-flag guards, 500-sequence carry property tests, full light/dark/1.5x layout matrix, re-auth-first account delete, opening-date guards, single Baki txn edit/delete, `FLAG_SECURE` sync, and spec-aligned demo data verification
