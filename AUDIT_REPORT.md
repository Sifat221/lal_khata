# Lal Khata — Independent QA & Code Audit Report

## A. Verified
- `flutter pub get` -> `Got dependencies!` (exit 0).
- `flutter analyze` -> `No issues found! (ran in 3.3s)` (exit 0).
- `flutter test` -> `00:12 +87: All tests passed!` (up from 67 -> 87 tests; exit 0).
- `flutter build apk --debug` -> `√ Built build\app\outputs\flutter-apk\app-debug.apk` (exit 0).
- `flutter build apk --release` -> `√ Built build\app\outputs\flutter-apk\app-release.apk (58.7MB)` (exit 0).
- Static scan (`Select-String` over `lib/`): 0 `double` money fields, 0 `print`/`debugPrint`, 0 `TODO`/`FIXME`/`Lorem`, 0 `Color(0x...)` outside `AppColors`, 0 `DateTime.now()` outside `app_clock.dart` (only `tz.TZDateTime.now` inside notification scheduler), 0 awaited `batch.commit()` on UI/offline paths (only `deleteAllUserData`), `GoogleFonts.config.allowRuntimeFetching = false`.
- Merged release manifest (`build/app/intermediates/merged_manifest/release/.../AndroidManifest.xml`): `INTERNET`, `POST_NOTIFICATIONS`, `USE_BIOMETRIC`, `RECEIVE_BOOT_COMPLETED`, `ScheduledNotificationReceiver`, `ScheduledNotificationBootReceiver`, `<queries>` (`PROCESS_TEXT`, `SENDTO sms/smsto`, `VIEW sms`, `VIEW https`), `minSdk=24`, `targetSdk=36`, `label="লাল খাতা"`, `@mipmap/ic_launcher`, `LaunchTheme`; `MainActivity` extends `FlutterFragmentActivity`; `isCoreLibraryDesugaringEnabled = true` (`desugar_jdk_libs:2.1.4`).
- APK signature (`apksigner.bat verify --print-certs`): signed with `CN=Android Debug` (SHA-1 `385380db88eebdfa91a1eeebe5eae737f250d58d`).
- Live Firestore Emulator rules (`firebase emulators:exec --only firestore` with OpenJDK 25): `9 passed, 0 failed` (signed-out denied, cross-user denied, unknown collections denied, negative/zero/double/string amounts denied, `FieldValue.increment` batches on `monthSummaries` & `people` allowed, jama no-category & khoroch with category allowed, empty `txn.description` denied & fallback allowed, `reconciliations` diff check enforced, `listItems` toggle/validation passed, subcollections-then-user delete order passed).
- Money & edge logic (`test/qa_audit_test.dart`, `ledger_calculator_test.dart`, `firestore_repository_test.dart`): 500 random carry-chain sequences incl. `2026-12-31 -> 2027-01-01` & `2028-02-29`; cross-month edit/delete `monthSummaries == rebuildMonthSummaries()`; opening-balance edit recompute; negative/0/1-poisha/`9,99,99,999.99` formatting; local `00:30` & `23:45` date keys; Milan restart persistence & once-per-day/future-day seal guard; offline immediate write; User A -> User B isolation; >400-doc multi-batch account delete (`FakeFirebaseFirestore`).
- Screens & widgets (`test/qa_audit_test.dart`): all 11 screens + 5 sheets pumped at `360x640` & `411x891`, text scale `1.0` & `1.5`, light & dark -> 0 overflows, 0 leaked English words/ASCII digits in `bn`, `>= 48dp` primary targets, Semantics labels on money rows/buttons, loading/empty/error states, keypad rules, Back nav on tabs, `disableAnimations` zero-animation, App Lock >30s background lifecycle, Bazar List prefill & SMS parser.

## B. Bugs Found and Fixed
1. `lib/core/config/app_config.dart`: `USE_EMULATOR` & `DEMO_MODE` were not ignored in release builds -> gated with `kReleaseMode` via `resolveRuntimeFlags` (`qa_audit_test.dart`).
2. `lib/features/milan/presentation/milan_screen.dart` & `milan_models.dart`: reopening/restarting Milan reset note counts to 0, clearing sealed state and prompting duplicate adjustments; lacked future-day/double-seal guard -> hydrate counts from persisted `existingRec`, lock steppers/adjustments once sealed, added `MilanCalculator.canStampSeal` (`qa_audit_test.dart`).
3. `lib/features/ledger/presentation/date_jump_search_sheet.dart` (+ `month_summary_screen.dart`): 32–35px vertical RenderFlex overflow on every calendar day cell at `textScale 1.5` -> wrapped inner content in `FittedBox(fit: BoxFit.scaleDown)` (`qa_audit_test.dart`).
4. `lib/features/write/domain/mobile_money_sms_parser.dart`: defaulted unknown text to `khoroch`, guessed first amount when 2+ amounts existed, and mistook Rocket `A/C:017... BDT` for the amount -> return `null` without keyword or when `matches.length != 1`, scrub account/phone/Bangla fee & balance clauses before amount matching, support 12-digit Rocket A/C (`qa_audit_test.dart`).
5. `lib/core/routing/app_router.dart`: Back button on `/baki`, `/milan`, `/page/:date` exited app -> added `PopScope` routing `/baki` & `/milan` -> `/page/$today` and `/page/:date` -> `/cover` (`qa_audit_test.dart`).
6. `lib/features/ledger/presentation/ledger_page_screen.dart`: `disableAnimations` still ran 200ms `SlideTransition`; FAB announced `"লিখুন"` twice; totals rows lacked container Semantics -> `Duration.zero` instant swap, `excludeSemantics: true` on FAB, added Semantics on carry/total rows (`qa_audit_test.dart`).
7. `android/app/src/main/AndroidManifest.xml`: `<queries>` missed `VIEW https` and `VIEW sms` -> added both (verified in merged release manifest).
8. `.gitignore`: missing secret/keystore patterns -> added `google-services.json`, `GoogleService-Info.plist`, `key.properties`, `*.jks`, `*.keystore`, `.env*`.
9. Code hygiene: removed `DateTime.now()` fallbacks in `baki_repository.dart`, `bazar_list_repository.dart`, `daily_reminder.dart` (injected `clockProvider`); moved 6 raw `Color(0x...)` shadow literals into `AppColors`; moved notification channel strings to ARB & localized `welcome_screen.dart` `'0'` hint; bumped primary button `minHeight` to `48dp` (`baki_screen.dart`, `milan_screen.dart`, `write_entry_screen.dart`, `bazar_list_screen.dart`).

## C. Bugs Found, NOT Fixed
1. `lib/core/data/demo_seed_data.dart` disagrees with Phase 3 demo figures (STOPPED per audit rule; `demo_seed_data.dart` is wrong vs spec):
   - Dec 15 page: spec `carry 14,050; closing 13,850` vs seed `carry 14,550; closing 14,250`.
   - Dec categories: spec `porashona 450, bill 400, jatayat 260, khabar 240, bazar 200` vs seed `bazar 450, bill 400, education 250, food 240, medicine 150, transport 60`.
   - Dec bKash jama: spec `10,000` (cash jama `0`) vs seed `bKash 9,000` + `cash 1,000`.
2. Release APK uses `signingConfigs.debug` and placeholder `applicationId com.example.lal_khata` — requires your own release keystore & final package ID.
3. App-switcher (Recents) preview can display ledger screens (`FLAG_SECURE` absent) — reported only, not added per rule.
4. Entries dated before `openingDate` still alter carry (`WriteEntryScreen._pickDate()` permits up to 10 years back, whereas `তারিখে যান` blocks pre-`openingDate`); single-Baki-txn delete has no UI/repo method (only `deletePerson` exists).
5. `firestore.rules` allows unspecified extra fields and omits field checks on `txns` `update` (app never updates a txn); `firestore.indexes.json` has 1 unused legacy composite index (all 6 app queries are single-field and need no composite index); Android 12+ `values-v31` splash uses system default instead of maroon.

## D. Reviewed Only / Could Not Verify Here
- Real Google Sign-In OAuth on physical device (needs Play Services & release SHA registered).
- Real biometric/PIN `local_auth` prompt on Android hardware.
- Real Android 13+ notification delivery & post-reboot alarm survival (`inexactAllowWhileIdle`).
- Real carrier bKash/Nagad/Rocket SMS wording (all parser tests used invented samples; Nagad, Rocket & Bangla variants are guesses).
- Real airplane-mode Firestore write + reconnect sync, real wall-clock midnight rollover, live Firebase Auth `deleteAccount()` + `requires-recent-login`, and iOS build/signing (Windows host).

## E. Manual Test Checklist for Me
1. **Google Sign-In (release key)**: Install release-signed APK -> tap `গুগল দিয়ে প্রবেশ করুন` -> pick account -> expect `/welcome` (new user) or `/cover` (returning) with no `ApiException: 10`.
2. **Daily reminder after reboot**: Cover -> tap name row -> toggle `রোজ মনে করিয়ে দিন` ON -> allow notification permission -> tap `সময়` and set 3 min ahead -> reboot phone -> at set time expect notification `লাল খাতা` / `আজকের খরচ লিখেছেন?` (note: inexact alarm may fire a few minutes late).
3. **Biometric lock**: Cover -> tap name row -> toggle `অ্যাপ লক` ON -> verify fingerprint/PIN -> press Home -> wait >35s -> reopen app -> expect maroon `খাতা বন্ধ আছে` screen -> tap `খুলুন` -> verify -> returns to ledger.
4. **Real bKash SMS paste**: Today's page -> `লিখুন` -> tap paste icon in header -> paste a real Received, Send Money, Cash Out, and Payment SMS -> tap `পড়ুন` -> verify exact type, amount (never fee/balance), and number -> tap `ফর্মে নিন` and save.
5. **Real midnight rollover**: Leave Today's page open at 23:59 -> wait past 00:01 (or lock screen 23:59 and unlock 00:01) -> expect header & Cover `পাতা` to advance to the new date with carry equal to yesterday's closing without restarting.
6. **Airplane mode write & sync**: Turn ON Airplane Mode -> write a new entry & stamp Milan -> expect instant UI update with no spinner -> kill & reopen app offline -> entry and seal persist -> turn OFF Airplane Mode -> verify documents appear in Firebase Console.
7. **Account delete (throwaway account)**: Sign up with a throwaway email -> add 1 entry, 1 Baki, 1 Bazar item, 1 Milan seal -> Cover -> tap name row -> `অ্যাকাউন্ট মুছে ফেলুন` -> confirm -> expect redirect to `/sign-in`, zero docs under `users/{uid}` in Console, and signing in again fails with user-not-found.

## F. Things I Must Act On
- `android/app/src/main/AndroidManifest.xml` changed (`<queries>` updated) -> rebuild and reinstall APK.
- `firestore.rules` was NOT modified in this audit, but if not deployed since adding `listItems` & `users/{uid}` delete, run: `firebase deploy --only firestore:rules` (and optionally `firebase deploy --only firestore:indexes`).
- `pubspec.yaml` and `firestore.indexes.json`: unchanged (no new packages).
- Before shipping: change `applicationId` from `com.example.lal_khata`, create a release keystore + `android/key.properties`, wire `signingConfigs.release` in `android/app/build.gradle.kts`, register release SHA-1 & SHA-256 in Firebase Console, re-download `google-services.json`, and decide whether to align `demo_seed_data.dart` with the Phase 3 spec numbers.

## G. Honest Risk List (Top 5 Real-User Failure Modes)
1. **Google Sign-In & Play Store blocked by debug signing / placeholder ID**: Release APK is signed with the debug key and uses `com.example.lal_khata`; Google Sign-In will fail with `DEVELOPER_ERROR` until release SHA-1/SHA-256 are registered.
2. **Halfway account deletion leaves blank account**: `deleteAllUserData` wipes Firestore before `FirebaseAuth.currentUser.delete()`; if `requires-recent-login` or network failure triggers, all user data is already gone while the Auth account survives.
3. **Real SMS wording drift**: bKash/Nagad/Rocket carrier templates vary (especially Bangla SMS and new promos); untested real templates may return `মেসেজ থেকে টাকা পাওয়া যায়নি` or extract wrong counterparties.
4. **OEM battery optimization killing daily reminders**: `inexactAllowWhileIdle` avoids Android 14 exact-alarm rejection, but Xiaomi/Samsung/Oppo aggressive background limits can delay or drop notifications after reboot.
5. **Stale live `firestore.rules`**: If production rules haven't been redeployed with `listItems` and `users/{uid}` delete, Bazar List writes and Account Deletion will fail silently at sync time with a generic error snackbar.
