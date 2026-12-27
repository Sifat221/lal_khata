<div align="center">

# লাল খাতা - Lal Khata

**A ledger-book money app: one page per day, one khata per month.**

![Flutter](https://img.shields.io/badge/Flutter-3.50.0-02569B?style=flat&logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.14.0-0175C2?style=flat&logo=dart&logoColor=white)
![Firebase](https://img.shields.io/badge/Firebase-3.12.1-FFCA28?style=flat&logo=firebase&logoColor=black)
![Riverpod](https://img.shields.io/badge/Riverpod-2.6.1-2D7FF9?style=flat)
![Android](https://img.shields.io/badge/Android-API%2024%2B-3DDC84?style=flat&logo=android&logoColor=white)

</div>

---

## About

**Lal Khata (লাল খাতা)** is modeled after the traditional South Asian red cloth-bound accounting ledger. Every day is a single ruled page (**পাতা**) and every calendar month is its own volume (**খণ্ড**) stacked on the cover shelf. Each page starts with the carried-forward balance (**পূর্বের জের**), lists money in (**জমা**, green) and money out (**খরচ**, red), and closes with the next page's carry (**পরের পাতায় জের**).

---

## Features

### 📖 Daily Ledger & Monthly Volumes
- **Daily page & carry forward:** Ruled ledger (`নং | বিবরণ | জমা | খরচ`) with tap-to-edit, swipe-to-delete with Undo, page-turn animation (respecting `MediaQuery.disableAnimations`), and a **তারিখে যান** calendar & 12-month search sheet.
- **Month summary (খণ্ডের যোগফল):** Opening/closing carry, expense category breakdown (`খরচের খাত`), payment source totals (`হাতে নগদ`, `বিকাশ`, `কার্ড`), and a monthly seal log with day circles.
- **Real-calendar behaviour:** Day, month, and year rollovers plus leap years refresh live across midnight and app resume via a single `clockProvider` (with debug-only fake clock support).

### 🤝 Baki & Cash Reconciliation
- **Baki (বাকির খাতা):** Track receivable (`পাবো`) and payable (`দেবো`) balances per person with SMS reminders (`তাগাদা পাঠান` on mobile), a **polite editable reminder (`মনে করিয়ে দিন`)** shown only when money is owed to the user (Android system share sheet, Web Share API with clipboard fallback; no contacts/SMS permission and never saved or logged), keypad settle with overpay guard, single-transaction edit/delete, and an optional linked cash-book entry (`আজকের খাতাতেও লিখুন`) kept in sync in the same `WriteBatch`.
- **Hisab Milan (হিসাব মিলান):** Count cash notes (`১০০০`–`১০`) against book cash, record unknown shortfall/surplus adjustments (`অজানা খরচ` / `অজানা জমা`), and stamp the daily seal (`সিল`) with a consecutive-day streak.

### 🛒 Everyday Helpers, Backup & Security
- **Bazar list (বাজারের ফর্দ):** Ruled shopping checklist with optional estimated prices that opens the Write screen prefilled (`খরচ`, `বাজার`, combined memo and total) and removes checked items after saving.
- **Write from SMS (মেসেজ থেকে লিখুন):** Paste-only local parser for bKash, Nagad, and Rocket style messages—ignores fee and balance lines, requests no SMS permission, and never stores pasted text.
- **End-to-end encryption (v2):** Client-side AES-256-GCM encryption with location-bound AAD, 256-bit DEK wrapped via PBKDF2-HMAC-SHA256 (≥ 600,000 iterations) for passphrase and 128-bit recovery code, Android Keystore/iOS Keychain caching (Web RAM-only), and crash-safe resumable v1→v2 migration.
- **JSON Backup & Non-Destructive Restore:** Download a plaintext JSON backup (`ব্যাকআপ ডাউনলোড করুন (JSON)`) with an explicit unencrypted-file warning, and restore missing records (`ব্যাকআপ থেকে ফেরত আনুন`) after full pre-write schema/reference validation, preview confirmation, opening-date enforcement, atomic linked Baki+ledger pairing, ≤ 400-op encrypted batches, and `monthSummaries` recomputation.
- **Offline-first & Bangla-first:** Cloud Firestore persistent cache updates the UI immediately without awaiting server ack; Bangla (`bn`) is default with `en` available, using Bangla digits, `৳` Indian grouping (`১২,৩৪,৫৬৭`), and bundled Bangla fonts.
- **App lock & daily reminder:** Biometric/PIN lock (`local_auth`) on startup and after >30 seconds in background, toggling Android `FLAG_SECURE` to hide the app-switcher preview only while enabled (and on the recovery code screen), plus an optional daily local reminder.

---

## Platform support

Capabilities are controlled from a single source (`platformCapabilitiesProvider`). Unsupported features are hidden cleanly and never crash. iOS entries are marked `unverified` (or `not available` where no native iOS channel exists yet) because native iOS builds and runtime checks require macOS and Xcode.

| Feature | Android | iOS | Web |
| --- | --- | --- | --- |
| Daily page | available | unverified | available |
| Baki (SMS `তাগাদা পাঠান`)\* | available | unverified | not available |
| Polite Baki reminder (`মনে করিয়ে দিন`)‡ | available | unverified | available |
| Milan and seal | available | unverified | available |
| Month summary | available | unverified | available |
| Bazar list | available | unverified | available |
| SMS paste | available | unverified | available |
| Email sign-in | available | unverified | available |
| Google sign-in | available | unverified | available |
| End-to-end encryption (v2)§ | available | unverified | available |
| JSON backup download‡ | available | unverified | available |
| JSON backup restore‡ | available | not available | available |
| App lock | available | unverified | not available |
| App-switcher preview hiding | available | not available | not available |
| Daily reminder | available | unverified | not available |
| Account delete | available | unverified | available |
| Offline persistence† | available | unverified | available |

\* Baki's "Send SMS reminder" (`তাগাদা পাঠান`) button is hidden on Web (`sms:` links are mobile-only).  
† Web uses IndexedDB multi-tab persistence and falls back to online-only in private browsing.  
‡ On Android, backup save/pick uses SAF (`ACTION_CREATE_DOCUMENT` / `ACTION_OPEN_DOCUMENT`) and polite reminders use the Android system share sheet (`ACTION_SEND`). On Web, backup uses browser download / `<input type="file">` and polite reminders use Web Share API with clipboard fallback. On iOS, native Swift handlers for `com.lal_khata/backup_export` and `com.lal_khata/text_share` are not yet implemented (polite reminder and export degrade safely to clipboard; JSON file restore picker returns `null` until added on macOS).  
§ Mobile caches the unwrapped DEK in Keystore/Keychain with `"এই ডিভাইসে মনে রাখুন"`; Web holds the DEK in browser-tab memory only.

---

## Tech Stack

| Layer | Choice |
| --- | --- |
| Framework & Language | Flutter 3.50.0 / Dart 3.14.0 (`sdk: ^3.14.0`) |
| State Management | `flutter_riverpod` (`^2.6.1`, no codegen) |
| Navigation | `go_router` (`^14.8.1`, `ShellRoute` bottom navigation) |
| Authentication | `firebase_auth` (`^5.5.1`) + `google_sign_in` (`^6.2.2`) — Email/Password & Google |
| Database & Offline Sync | `cloud_firestore` (`^5.6.5`, offline persistence enabled) |
| End-to-End Encryption | `cryptography` (`^2.9.0`), `cryptography_flutter` (`^2.3.4`), `flutter_secure_storage` (`^11.2.0`) |
| Device Lock & Storage | `local_auth` (`^2.3.0`), `shared_preferences` (`^2.5.3`), Android `FLAG_SECURE` channel |
| Local Notifications | `flutter_local_notifications` (`^19.4.2`) + `timezone` (`^0.10.1`) |
| Localization & Intents | `flutter_localizations`, `intl` + ARB (`bn` default, `en`), `url_launcher` (`^6.3.1`) |
| Typography | Bundled `Tiro Bangla` & `Hind Siliguri` (`assets/fonts/`, runtime fetching disabled) |

---

## Project Structure

```text
lib/
├── core/
│   ├── config/        # Runtime flags (FAKE_TODAY, USE_EMULATOR, DEMO_MODE) & Firebase bootstrap
│   ├── crypto/        # AES-256-GCM v2 envelope, PBKDF2-HMAC-SHA256, recovery code & passphrase validator
│   ├── data/          # Debug-only demo seed dataset
│   ├── routing/       # GoRouter config, auth/welcome gate & bottom-nav shell
│   ├── services/      # Cross-platform plain-text share gateway (Android ACTION_SEND / Web Share + clipboard)
│   ├── theme/         # KhataColors paper-and-ink palette & bundled typography
│   ├── utils/         # App clock, DateKey helpers & Bangla money/date formatters
│   └── widgets/       # PaperScaffold, KhataHeader, LedgerTable, BanglaKeypad, animations
├── features/
│   ├── auth/          # Sign-in, sign-up, Google auth & first-time /welcome onboarding
│   ├── baki/          # Person receivable/payable ledger, settle sheet, polite reminder & txn edit/delete
│   ├── bazar_list/    # Ruled shopping checklist & prefilled Write handoff
│   ├── cover/         # Cloth-bound cover, past-months shelf & Khata settings sheet (incl. Backup & Restore)
│   ├── encryption/    # E2EE vault, encrypted v2 repos, crash-safe v1->v2 migrator, JSON backup & restore
│   ├── ledger/        # Daily ledger page, carry calculator, date-jump & 12-month search
│   ├── milan/         # Note counter, cash reconciliation, seal & streak logic
│   ├── month/         # Full-screen monthly volume summary & seal day circles
│   ├── reminders/     # Daily local notification scheduling
│   ├── security/      # Biometric/PIN App Lock & Android FLAG_SECURE bridge
│   └── write/         # Create/edit ledger entry & paste-only mobile money SMS parser
└── l10n/              # Bangla (bn) & English (en) ARB files and generated localizations
```

### Key Design Decisions
- **Integer poisha money:** Every amount is stored and computed as `int` poisha (`100` poisha = `৳ 1`), never `double`.
- **Local date strings:** Dates are stored as local-calendar `YYYY-MM-DD` strings (`DateKey`) to avoid timezone rollover drift.
- **Client-computed encrypted `monthSummaries`:** In Schema v2, `monthSummaries/{YYYY-MM}` are encrypted documents computed client-side from decrypted entries (with debounced self-healing and zero `FieldValue.increment` on ciphertext) so opening the app reads only `users/{uid}` + `monthSummaries/*` + current month's entries.
- **Non-blocking offline writes:** Normal UI mutations never await server commit acknowledgements so offline writes reflect immediately, surfacing localized snackbars on failure.
- **Owner-only staged security rules:** `firestore.rules` (Stage 1 transition) and `firestore.strict.rules` (Stage 2 strict v2-only via `firebase.strict.json`) enforce `request.auth.uid == userId`, bounded ciphertext, `hasOnly` field whitelists, and KDF iteration minimums.

```mermaid
flowchart LR
  UI["UI Screens"] --> Providers["Riverpod Providers"]
  Providers --> Repos["Repositories"]
  Repos --> Firestore["Cloud Firestore & Offline Cache"]
```

---

## Getting Started

### Prerequisites
- Flutter 3.50+ and Dart 3.14+
- Android SDK (API 24+) and JDK 17+
- Firebase CLI and FlutterFire CLI (`dart pub global activate flutterfire_cli`)

### 1. Clone & Install

```bash
git clone https://github.com/Sifat221/lal_khata.git
cd lal_khata
flutter pub get
flutter gen-l10n
```

### 2. Firebase Setup
`android/app/google-services.json` and `ios/Runner/GoogleService-Info.plist` are gitignored and **not committed** to this repository. Generate them for your own project:

1. Create a Firebase project in the Firebase Console.
2. Enable **Email/Password** and **Google** under **Authentication → Sign-in method**.
3. Create a **Cloud Firestore** database.
4. Configure FlutterFire from the project root (generates `lib/firebase_options.dart`, `android/app/google-services.json`, and `ios/Runner/GoogleService-Info.plist`):
   ```bash
   flutterfire configure --project=YOUR_PROJECT_ID
   ```
5. **Android Google Sign-In:** Register your Android debug (and release) SHA-1 / SHA-256 fingerprints in **Firebase Console → Project settings → Android app**.
6. **iOS `GoogleService-Info.plist` (macOS):** If you did not generate it via `flutterfire configure`, download `GoogleService-Info.plist` from **Firebase Console → Project settings → iOS app**, place it at `ios/Runner/GoogleService-Info.plist` (gitignored — never commit it), and add it to the `Runner` target in Xcode (`ios/Runner.xcworkspace`) before running `pod install`. Ensure the reversed iOS OAuth client ID in `ios/Runner/Info.plist` (`CFBundleURLTypes`) matches the `REVERSED_CLIENT_ID` in your `GoogleService-Info.plist`.
7. Deploy Firestore security rules:
   ```bash
   firebase deploy --only firestore:rules --project YOUR_PROJECT_ID
   ```

### 3. Run & Build

```bash
# Standard debug run
flutter run

# Debug-only flags (ignored automatically in release builds)
flutter run --dart-define=FAKE_TODAY=2026-12-21
flutter run --dart-define=DEMO_MODE=true --dart-define=FAKE_TODAY=2026-12-21

# Run against local Firebase Emulator Suite (Auth :9099, Firestore :8080)
firebase emulators:start --project YOUR_PROJECT_ID
flutter run --dart-define=USE_EMULATOR=true --dart-define=FAKE_TODAY=2026-12-21

# Build release APK
flutter build apk --release
```

> **Note:** `FAKE_TODAY`, `USE_EMULATOR`, and `DEMO_MODE` are strictly debug-only flags and are ignored when `kReleaseMode` is true.

---

## Web & Firebase Hosting

Lal Khata builds as an installable PWA (path URL strategy, bundled Bangla fonts, centered 480px ledger column on desktop viewports, mouse/trackpad swipe, and physical keyboard support on the Bangla keypad) deployable to the free Firebase Hosting Spark plan:

```bash
flutter build web --release
firebase deploy --only hosting --project YOUR_PROJECT_ID
```

**Web limitations compared to the Android app:**
- **App Lock (`অ্যাপ লক`)** and **Daily Reminder (`রোজ মনে করিয়ে দিন`)** settings are hidden on web (`local_auth`, `flutter_local_notifications`, and Android `FLAG_SECURE` are mobile-only).
- **Send SMS (`তাগাদা পাঠান`)** is hidden on web; paste-only **Write from SMS (`মেসেজ থেকে লিখুন`)** works normally.
- Google Sign-In uses browser popups (`signInWithPopup` / `reauthenticateWithPopup`); if popups are blocked, use email/password sign-in.
- Multi-tab Firestore offline persistence uses IndexedDB and falls back to online-only memory cache in private browsing.

---

## Testing

```bash
flutter analyze
flutter test
```

- **187 passing tests** across 22 test files under `test/`, covering AES-256-GCM / PBKDF2 known-answer vectors, KDF parameter hardening, encrypted repositories & 5,000-entry read bounds, crash-safe v1→v2 migration, JSON backup validation & encrypted non-destructive restore (including migration-era backups, crash-resume, partial restore, and post-restore privacy canary), polite বাকি reminder visibility/template/sharing, the encrypted E2E privacy canary, integer-poisha formatting, 500-sequence carry-chain property tests, cross-month & leap-year rollovers, linked Baki/ledger consistency, seal bounds, SMS parsing, platform capabilities (Android/iOS/Web), web desktop UX/back-routing/midnight rollover, 6-viewport × 2-scale layout & safe-area parity, concurrent Android+Web data parity, and the full 12-step real-app end-to-end journey test (`test/e2e_journey_test.dart`).
- **Firestore rules & trace replay testing:** Both Stage 1 transition rules (`firestore.rules`) and Stage 2 strict v2-only rules (`firestore.strict.rules` via `firebase.strict.json`) are exercised against the Firebase Emulator Suite via `tool/test_firestore_rules.mjs` and exact Dart-captured batch replay (`tool/replay_rules_traces.mjs`):
  ```bash
  flutter test test/rules_replay_dump_test.dart
  firebase emulators:exec --only firestore --project YOUR_PROJECT_ID "node tool/test_firestore_rules.mjs --stage=1 && node tool/replay_rules_traces.mjs --stage=1"
  firebase emulators:exec --only firestore --config firebase.strict.json --project YOUR_PROJECT_ID "node tool/test_firestore_rules.mjs --stage=2 && node tool/replay_rules_traces.mjs --stage=2"
  ```

---

## Encryption, Backup & Limits

Lal Khata uses client-side end-to-end encryption (AES-256-GCM with location-bound AAD, 256-bit DEK wrapped via PBKDF2-HMAC-SHA256 at ≥ 600,000 iterations for both user passphrase and a 128-bit recovery code). Full technical specification: [docs/ENCRYPTION_DESIGN.md](docs/ENCRYPTION_DESIGN.md).

### Limits
- **Protects against:** Reading user financial data via Firebase Console or Admin SDK access, leaked database exports/backups, and server-side tampering or record swapping.
- **Does NOT protect against:** A malicious or compromised app or web update shipping hostile client code (which could read passphrases or decrypted data on the client at runtime).
- **No recovery without passphrase or recovery code:** Losing **both** your passphrase and your recovery code means **nobody** (including the app developer or Firebase support) can recover your encrypted data.
- **Metadata that stays visible:** Firebase Auth email addresses and UIDs, document counts and ciphertext sizes, timestamps (`createdAt`/`updatedAt`), and top-level `date` / `monthKey` fields used for bounded month queries.
- **Plaintext JSON backups:** Downloaded JSON backup files store your ledger unencrypted (`"এই ফাইলে আপনার হিসাব খোলা অবস্থায় থাকবে। নিরাপদ জায়গায় রাখুন।"`); keep them private or delete them when no longer needed. Restoring never overwrites or deletes existing records, but records deleted after the backup will return.
- **Polite বাকি reminders (`মনে করিয়ে দিন`):** Require no contacts or SMS permission, do not store phone numbers, and are never saved or logged; on browsers without Web Share API (and on iOS until native share is added), the message copies to the clipboard instead.
- **Web vs Mobile key caching:** Mobile caches the unwrapped DEK in Android Keystore / iOS Keychain when `"এই ডিভাইসে মনে রাখুন"` is enabled; Web keeps the DEK strictly in RAM for the current browser session only.

---

## Status & Roadmap

**Current status:** Personal-use build. Core flows are covered by automated unit, widget, E2E, and emulator rules tests, but the following still require manual verification on a physical Android device:

- Google Sign-In with a release keystore and registered release SHA-1 / SHA-256
- Daily reminder notification delivery after a device reboot (Android 13+)
- Hardware biometric/PIN App Lock and Recents preview hiding (`FLAG_SECURE`)
- Live carrier bKash, Nagad, and Rocket SMS paste templates
- Real wall-clock midnight rollover, airplane-mode sync/reconnect, and account deletion on a throwaway Firebase account

**Known limitations:**
- Nagad, Rocket, and Bangla SMS parser templates have not been verified against real carrier messages.
- The Android release build currently uses a placeholder `applicationId` (`com.example.lal_khata`) and `debug` signing config, so it is not Play Store ready.

**Roadmap:**
- Monthly PDF summary export & share
- Recurring entries
- Play Store release (final `applicationId` and release signing keystore)

---

## Documentation, Author & License

- Architecture & design trade-offs: [DECISIONS.md](DECISIONS.md)
- Independent QA audit report: [AUDIT_REPORT.md](AUDIT_REPORT.md)
- **Author:** [Sifat](https://github.com/Sifat221)
- **License:** All rights reserved until a license is added.
