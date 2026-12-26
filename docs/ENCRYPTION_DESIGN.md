# Lal Khata — End-to-End Encryption (E2EE) Design Note (Schema v2)

> **Status:** Implemented (Schema v2, Steps 1–6 complete). Local commits only — awaiting staged rollout and deploy.

## Limits

End-to-end encryption in Lal Khata has clear, honest boundaries:
- **What it protects against:** Viewing financial/personal data in the Firebase Console or via Admin SDK / project-owner access, leaked Firestore database exports/backups, and server-side tampering or record swapping (via AES-256-GCM + location-bound AAD).
- **What it does NOT protect against:** A malicious or compromised app/web update that ships hostile client code (an attacker who controls the delivered client binary or hosted JS bundle can intercept passphrases or decrypted data at runtime).
- **Zero-knowledge irreversibility:** If a user loses **both** their passphrase **and** their 128-bit recovery code, **nobody**—including the app author or Firebase support—can recover the encrypted khata.
- **Metadata that stays visible:** Firebase Auth email addresses and UIDs, document counts and approximate ciphertext sizes, timestamps (`createdAt`/`updatedAt`), and top-level `date` (`YYYY-MM-DD`) / `monthKey` (`YYYY-MM`) on `entries`, `monthSummaries`, and `reconciliations`.

## Problem Statement

Today (schema v1), all user financial data under `users/{uid}` in Cloud Firestore is stored in plaintext. Anyone with Firebase Console / Admin SDK access—including the project owner—or anyone obtaining a Firestore export or database backup can read every user's display name, opening balances, daily income/expense descriptions and amounts, Baki counterparties/phone numbers, cash counts, and shopping lists.

Schema v2 moves all financial and personal fields into authenticated client-side ciphertext so that **only the account owner holding their passphrase (or recovery code) can decrypt their khata**.

---

## 1. Threat Model

### Protected Against
- **Project owner / Firebase Console / Admin SDK access:** Inspecting Firestore documents in the Console or via privileged service accounts reveals only opaque base64 ciphertext (`ct`) and minimal structural metadata.
- **Leaked Firestore exports / backups / misconfigured read access:** A full dump of the Firestore database cannot be decrypted without each user's passphrase or 128-bit recovery code.
- **Server-side tampering or record substitution:** Authenticated encryption (AES-256-GCM) with Additional Authenticated Data (AAD) detects modified ciphertext and rejects records copied from another user, collection, or document ID.

### NOT Protected Against
- **Compromised client device:** Malware, root/jailbreak keyloggers, compromised browser extensions, or same-origin XSS on an unlocked device can read decrypted data in memory (or intercept the passphrase as typed).
- **Shared or weak user passphrase:** Anyone given the passphrase or recovery code—or able to guess a low-entropy passphrase offline against the stored wrapped key—can decrypt the account.
- **Traffic analysis / active metadata correlation:** An adversary observing live Firestore traffic can still see *when* a user writes documents.

### What Stays Visible in Firebase (and Why)

| Visible Metadata | Where | Justification |
| --- | --- | --- |
| Firebase Auth email, UID, sign-in provider | Firebase Auth | Required by Firebase Auth for sign-in, password reset, and `request.auth.uid == userId` ownership checks in Firestore rules. |
| Collection names & document IDs | `users/{uid}/...` | Required for Firestore document addressing and owner-scoped rules. Random auto-IDs carry no sensitive data (for `reconciliations/{dateId}`, the doc ID is a date key if plaintext dates are chosen; see §2). |
| Server/client timestamps (`createdAt`, `updatedAt`) | Document metadata | Useful for deterministic ordering and sync diagnostics; optionally quantized to day granularity if desired. |
| Document counts & approximate ciphertext byte sizes | Firestore collections | Inherent to storing one document per entry/person/txn/item; small JSON padding (e.g., rounding payloads to 256-byte multiples) can optionally reduce size-based length inference. |
| `date` (`YYYY-MM-DD`) and `monthKey` (`YYYY-MM`) on `entries` and `reconciliations` *(recommended option)* | Top-level query fields | Enables single-month range queries, 12-month search bounding, and Firestore rules format validation without downloading a user's entire multi-year history on every cold start. See §2 for the blinded-date alternative. |
| KDF metadata (`kdf`, `kdfParams`, `salt`, `wrappedDek`) | `users/{uid}` | Non-secret cryptographic parameters needed by any new device to derive the KEK and unwrap the user's DEK. |

---

## 2. What Is Encrypted & Date-Key Trade-Off

Every financial and personal field across all six user collections moves into a single encrypted JSON payload stored in `ct`:

| Collection | Encrypted inside `ct` (Zero Plaintext in Firestore) | Plaintext Top-Level Fields (v2) |
| --- | --- | --- |
| `users/{uid}` | `displayName`, `openingCashPaisa`, `openingBkashPaisa`, `openingCardPaisa`, `openingDate` | `v: 2`, `e2ee` key-envelope block (`kdf`, `kdfParams`, `passSalt`, `wrappedDekPass`, `recSalt`, `wrappedDekRec`, `keyVersion`), `updatedAt` |
| `users/{uid}/entries/{entryId}` | `type` (`joma`/`khoroch`), `amountPaisa`, `description`, `category`, `source` (`cash`/`bkash`/`card`), `date`, `monthKey`, `createdAtMs` | `v: 2`, `ct`, `date`, `monthKey`, `createdAt` |
| `users/{uid}/monthSummaries/{YYYY-MM}` | `monthKey`, per-source & per-category joma/khoroch, `netPaisa`, `entryCount`, `sealCount` *(client-computed & self-healing; Change A)* | `v: 2`, `ct`, `monthKey`, `updatedAt` |
| `users/{uid}/people/{personId}` | `name`, `phone`, `note`, `isOngoing`, `archived` *(balances computed client-side from `txns`)* | `v: 2`, `ct`, `updatedAt` |
| `users/{uid}/people/{personId}/txns/{txnId}` | `amountPaisa`, `deltaPaisa`, `kind`, `description`, `date`, `ledgerEntryId`, `createdAtMs` | `v: 2`, `ct`, `createdAt` |
| `users/{uid}/reconciliations/{dateId}` | `source`, `bookPaisa`, `countedPaisa`, `differencePaisa`, `adjustmentPaisa`, `sealed`, `noteCounts`, `date`, `monthKey`, `createdAtMs` | `v: 2`, `ct`, `date`, `monthKey`, `updatedAt` |
| `users/{uid}/listItems/{itemId}` | `name`, `estimatePaisa`, `checked`, `createdAtMs` | `v: 2`, `ct`, `createdAt` |

*(Plaintext `date` and `monthKey` on `entries`, `monthSummaries`, and `reconciliations` are ALSO duplicated inside `ct` and verified against the top-level metadata on decrypt so a server cannot silently move an entry to a different day or month.)*

### Plaintext Date Key vs. Blinded Date Key

- **Option A — Plaintext `date` (`YYYY-MM-DD`) and `monthKey` (`YYYY-MM`) on `entries` and `reconciliations` (Recommended):**
  - Preserves existing month-scoped queries (`where('monthKey', isEqualTo: ...)`), 12-month search window queries (`date >= start && date <= end`), Firestore rules date validation (`isDateKey`), and low read costs as a ledger grows over years.
  - Note that `people`, `txns`, and `listItems` keep **all** dates encrypted inside `ct` (no plaintext dates needed there).
  - **What it leaks:** Which days/months the user entered ledger items or sealed cash, and how many entries were created on each day (activity cadence). It leaks **no** amounts, directions, categories, sources, descriptions, balances, or counterparties.
- **Option B — Blinded Date Key (`monthTag = HMAC-SHA256(indexKey, monthKey)`):**
  - Hides exact calendar dates and months from Console inspection.
  - **Costs:** Breaks range queries (`date >= start && date <= end`), breaks Firestore rules `isDateKey` validation, requires 12 separate `whereIn` queries for 12-month search (or downloading the entire collection), prevents `reconciliations/{YYYY-MM-DD}` deterministic date doc IDs (requiring HMAC doc IDs), and *still* leaks bucket cardinality (how many entries share a blinded month tag).

**Recommendation:** Use **Option A** (plaintext `date`/`monthKey` on `entries` & `reconciliations` only, verified against the copy inside `ct` on decrypt), unless strict date hiding is more important than bounded range queries (see Open Question #1 in §11).

---

## 3. Cipher, Nonce, AAD, and Envelope Format

- **AEAD Cipher:** **AES-256-GCM** (256-bit key, 96-bit / 12-byte nonce, 128-bit / 16-byte authentication tag).
- **Nonce Generation:** Fresh cryptographically secure random 96-bit (`12`-byte) nonce generated via `Random.secure()` / OS CSPRNG on **every single write and every update**. Re-encrypting an edited document ALWAYS mints a brand-new nonce. With random 96-bit nonces under a single 256-bit DEK, collision probability stays below $2^{-32}$ for up to $\approx 2^{32}$ (~4 billion) encryptions—vastly above a personal ledger's lifetime writes.
- **AAD (Additional Authenticated Data):** Deterministic UTF-8 byte string binding every ciphertext to its exact location and schema version:
  ```text
  lal-khata:v2:{uid}:{collectionPath}:{docId}
  ```
  Examples:
  - `lal-khata:v2:abc123:users:abc123`
  - `lal-khata:v2:abc123:entries:e_9f1a`
  - `lal-khata:v2:abc123:people/p_1/txns:t_42`
  - `lal-khata:v2:abc123:reconciliations:2026-12-21`
  - `lal-khata:v2:abc123:listItems:li_7`

  Because AAD is authenticated by GCM, moving a ciphertext between users, collections, or document IDs fails authentication immediately.
- **Versioned Envelope (`ct` field):** Single standard base64 string encoding packed binary bytes:
  ```text
  [1 byte formatVersion = 0x02] || [12 bytes nonce] || [N bytes ciphertext] || [16 bytes GCM tag]
  ```
  - Minimum raw length: `1 + 12 + 2 + 16 = 31` bytes (base64 >= 44 chars).
  - Maximum allowed `ct` string length in Firestore rules: `8192` chars (generous headroom for 200-char Bangla UTF-8 descriptions, note-count maps, and optional padding while preventing abuse).
  - Plaintext payload before encryption: compact UTF-8 JSON (`utf8.encode(jsonEncode(map))`), with all monetary fields serialized as exact `int` poisha (never `double`).

---

## 4. Key Hierarchy & KDF Choice

### Key Hierarchy
1. **DEK (Data Encryption Key):** Random 256-bit (32-byte) symmetric key generated once on the client device (`Random.secure()`). Used with AES-256-GCM to encrypt/decrypt every document under `users/{uid}`.
2. **Passphrase KEK (`kekPass`):** 256-bit key derived from the user's passphrase + random 128-bit (`16`-byte) `passSalt` via PBKDF2-HMAC-SHA256 (`>= 600,000` iterations). Wraps the 32-byte DEK using AES-256-GCM with **KDF-hardened AAD** `lal-khata:v2:{uid}:wrap:pass:{kdf}:{iterations}:{saltBase64}` (Change B) → stored as `e2ee.wrappedDekPass` in `users/{uid}`. The client strictly rejects any stored envelope with `kdf != pbkdf2-sha256`, `iterations < 600,000`, or `salt < 16 bytes`.
3. **Recovery Code & Recovery KEK (`kekRec`):**
   - Generate a random **128-bit (16-byte)** secret on device, encoded as 26 Crockford Base32 characters in 6 groups (`4-4-4-4-5-5`, unambiguous alphabet omitting `I, L, O, U`).
   - Shown **once** during setup (with Android `FLAG_SECURE` active on the recovery screen; Change D); never stored or logged in plaintext anywhere.
   - Derive `kekRec` from the normalized recovery code + random 128-bit `recSalt` using the same KDF. Wrap the same 32-byte DEK with KDF-hardened AAD `lal-khata:v2:{uid}:wrap:recovery:{kdf}:{iterations}:{saltBase64}` → stored as `e2ee.wrappedDekRec` in `users/{uid}`.
4. **Changing Passphrase:** Decrypt the DEK with the current passphrase (or cached DEK after re-entry), mint a fresh 128-bit `passSalt`, derive the new `kekPass`, and re-wrap **only the 32-byte DEK** in `users/{uid}`. Existing ledger/Baki/Milan/list documents do **not** need re-encryption. (The user may also optionally rotate the recovery code in the same flow.)

### KDF Choice: PBKDF2-HMAC-SHA256 (600,000 iterations)

| Candidate | Native Acceleration (Android / iOS / Web) | Assessment |
| --- | --- | --- |
| **PBKDF2-HMAC-SHA256 (`600,000` iterations)** *(Recommended for v2)* | **Android:** `javax.crypto` (`FlutterPbkdf2`)<br>**iOS:** Apple CommonCrypto (`FlutterPbkdf2`)<br>**Web:** Browser native `SubtleCrypto.deriveBits` (C++) | Meets OWASP 2023+ minimum (`600,000` iterations for PBKDF2-HMAC-SHA256). Uses audited OS/browser C/Java implementations on all three platforms with zero extra WASM binaries. Expected latency: ~150–600 ms on desktop/modern mobile *(exact mid-range phone timing must be benchmarked on real hardware before release)*. |
| **Argon2id via `cryptography`** | Pure Dart (`DartArgon2id`) on Web and fallback on mobile | Neither Android `javax.crypto`, Apple `CryptoKit`, nor W3C `WebCrypto` exposes native Argon2id. Pure-Dart Argon2id compiled to JS on Flutter Web emulates 64-bit integers and exceeds the 1.5 s budget at OWASP memory sizes (19–64 MiB), risking UI jank without custom Web Workers. |
| **Argon2id via `sodium_libs`** | Native `libsodium` FFI on mobile; manual `sodium.js` WASM on Web | Requires shipping/loading `sodium.js` WASM on Web, increases binary/maintenance surface, and libsodium's AES-256-GCM throws on ARM devices lacking hardware AES-CE. |

**Future-proofing:** `users/{uid}.e2ee` stores explicit `kdf: "pbkdf2-sha256"` and `kdfParams: { "iterations": 600000 }`. If native/WASM Argon2id becomes fast and ergonomic across all three platforms later, new passphrases or passphrase changes can transparently write `kdf: "argon2id"` without re-encrypting any ledger documents.

### Why a Short PIN Is Unacceptable & Minimum Passphrase Policy
- Because `passSalt` and `wrappedDekPass` live in `users/{uid}` in Firestore, a project owner or database thief can run **offline brute-force attacks** on GPUs with zero Firebase rate limits.
- A 4-digit PIN has only $10^4$ combinations (cracked in seconds even at 600k PBKDF2 iterations on a single GPU); a 6-digit PIN has $10^6$ combinations (cracked in minutes).
- **Minimum Passphrase Requirement (Decision #3):**
  - At least **12 characters** (Unicode Bangla or English allowed, UTF-8 NFKC-normalized before KDF).
  - Reject all-digit strings (blocks PINs), single repeated characters, personal info (name/email), and a bundled ~1,000-entry common-password blocklist.
  - Provides a local 4-level strength meter and an optional bundled-wordlist random passphrase suggestion button.

---

## 5. Unlock UX & Bangla Screens

### Per-Device Key Caching
- **Android & iOS:** After unlocking once with the passphrase, cache the unwrapped 256-bit DEK in platform secure storage (`flutter_secure_storage` v11: Android Keystore RSA-OAEP + AES-GCM; iOS Keychain with `KeychainAccessibility.first_unlock_this_device`, never synced to iCloud). Provide an opt-out toggle **"এই ডিভাইসে মনে রাখুন"** (default ON on mobile, shown on unlock and in Cover settings). Turning it OFF deletes the cached DEK from secure storage so the passphrase is requested on every cold start. Sign-out and account deletion ALWAYS wipe the cached DEK immediately.
- **Web (PWA / Desktop Browser):**
  - `flutter_secure_storage` on Web uses an experimental WebCrypto wrapper that stores ciphertexts in `localStorage` and explicitly warns of XSS exposure; `package:webcrypto` `0.6.4` does not expose `extractable: false`.
  - **Recommendation for v2:** Do **not** persist the DEK to `localStorage` or `IndexedDB` on Web. Keep the DEK **in Dart memory only**, asking for the passphrase **once per browser tab/session** (cleared automatically on tab close/reload and sign-out), and hide the `"এই ডিভাইসে মনে রাখুন"` toggle on Web (controlled via `platformCapabilitiesProvider`).
  - *(Feasibility note: Caching a non-extractable `CryptoKey` directly in IndexedDB via ~80 lines of `dart:js_interop` against `window.crypto.subtle.importKey(..., false, ['encrypt', 'decrypt'])` is technically feasible in modern Chrome/Safari/Firefox, but still allows an XSS attacker in the same origin to use the key as an oracle and leaves data readable on a shared browser profile. Documented as Open Question #2 in §11.)*

### Bangla UI Screens (Using Existing `PaperScaffold`, `KhataHeader`, `KhataColors`)
1. **গোপন পাসফ্রেজ সেট করুন (Setup — first time / migration):**
   - Passphrase + confirm fields, local strength hint, `"এই ডিভাইসে মনে রাখুন"` switch (mobile only), and prominent warning banner:
     > **"সতর্কতা: পাসফ্রেজ এবং রিকভারি কোড—দুটোই হারিয়ে ফেললে আপনার হিসাব আর কেউ ফিরিয়ে দিতে পারবে না, এমনকি অ্যাপের নির্মাতাও নন।"**
2. **রিকভারি কোড সংরক্ষণ করুন (Recovery Code + Confirmation):**
   - Displays the grouped 128-bit recovery code (copy button + screenshot/write-down guidance; `FLAG_SECURE` note on Android), followed by a **mandatory confirmation step** asking the user to re-enter two random groups (e.g., 2nd and 5th group) + checkbox `"আমি রিকভারি কোড নিরাপদে লিখে রেখেছি"` before enabling `"খাতা তালাবদ্ধ করুন"`.
3. **খাতা খুলুন (Unlock on a new device / session):**
   - Shown after Firebase Auth succeeds when no cached DEK is present. Passphrase field, `"এই ডিভাইসে মনে রাখুন"` toggle (mobile), `"খুলুন"` CTA, link `"পাসফ্রেজ ভুলে গেছেন? রিকভারি কোড দিন"`, and `"বেরিয়ে যান"`.
4. **রিকভারি কোড দিয়ে খুলুন (Unlock by Recovery Code):**
   - Accepts the recovery code, unwraps the DEK, and immediately prompts the user to set a new passphrase (re-wrapping `wrappedDekPass`).
5. **পাসফ্রেজ বদলান (Change Passphrase — from Cover Settings):**
   - Requires current passphrase, new passphrase + confirm; re-wraps only `wrappedDekPass` in `users/{uid}` (with optional recovery code regeneration).
6. **সব এনক্রিপ্টেড ডেটা মুছে নতুন শুরু (Reset — last resort when both passphrase & recovery code are lost):**
   - Accessible from Unlock screen (`"সব ভুলে গেছি, নতুন খাতা শুরু করুন"`). Requires **double confirmation** (dialog 1 explaining irreversible permanent loss of all encrypted entries/Baki/Milan/lists; dialog 2 requiring typing `"মুছে ফেলুন"`), wipes all subcollections + old `e2ee` block in batches of <= 400 (preserving the Firebase Auth login), and routes to fresh setup + `/welcome`.

---

## 6. Server-Side Aggregates → Encrypted Client-Computed Summaries (Change A)

`FieldValue.increment` on `monthSummaries/{YYYY-MM}` and `people/{personId}.netBalancePaisa` cannot operate on AES-GCM ciphertext.

### Implemented Architecture (Change A)
1. **Encrypted `monthSummaries/{YYYY-MM}` Retained (Zero `FieldValue.increment`):**
   - Each month stores one encrypted summary document (`{ v: 2, ct, monthKey, updatedAt }`) computed strictly on the client from decrypted entries: per-source and per-category `joma`/`khoroch`, `netPaisa`, `entryCount`, and `sealCount`.
   - Carry forward, book cash, and the Cover khata shelf read **only `monthSummaries/*` + current month's entries** — older months' entries are **never** downloaded on app start (verified by the 5,000-old-entry read-count test: **33 reads total** across 26 months and 5,005 entries).
   - **Self-healing (debounced):** Whenever a month's entries load (`watchMonthEntries`), the repository compares the computed summary against the cached summary and rewrites `monthSummaries/{YYYY-MM}` after a short debounce if any field differs. Editing or deleting an old entry recomputes affected month(s) atomically without `FieldValue.increment`.
2. **Client-Side Baki Balances:**
   - `people/{personId}` stores only encrypted contact metadata (`name`, `phone`, `note`, `isOngoing`, `archived`); `netBalancePaisa`, `firstTxnDate`, and `lastTxnDate` are computed client-side from decrypted `txns`.
3. **Impact on Rules, Queries, and Indexes:**
   - Stage 1 transition rules live in `firestore.rules` (accepting v1 or v2 per document plus temporary `_v2Stage`).
   - Stage 2 strict v2-only rules live in `firestore.strict.rules` wired via `firebase.strict.json` (`firebase deploy --only firestore:rules --config firebase.strict.json --project YOUR_PROJECT_ID`), enforcing `v == 2`, `hasOnly`, bounded `ct`, KDF `iterations >= 600000`, and rejecting all plaintext fields and `_v2Stage`.
   - Migration includes a Change E **post-overwrite verification pass** (reading every overwritten target doc back, decrypting, and comparing against `_v2Stage`) **before** deleting `_v2Stage`.

---

## 7. Firestore Rules v2 & Staged Rollout

### Staged Rollout Plan
1. **Stage 1 — Transition Rules (deployed BEFORE releasing the v2 app):**
   - Accept **either** valid v1 documents (`!('v' in data)`) **or** valid v2 documents (`data.v == 2`), per collection, so existing v1 users keep working uninterrupted while v2 builds migrate accounts gradually.
   - Still strictly owner-only (`isOwner(userId)`).
2. **Stage 2 — Strict v2-Only Rules (deployed ONLY AFTER all accounts have migrated):**
   - Remove all v1 branches. Every document under `users/{uid}` MUST satisfy `data.v == 2`, a strict `keys().hasOnly([...])` whitelist, and bounded `ct` string length (`ct is string && ct.size() >= 44 && ct.size() <= 8192`).
   - Any attempt to write plaintext fields (`amountPaisa`, `description`, `name`, `displayName`, `openingCashPaisa`, `noteCounts`, etc.) is **rejected at the Firestore rules layer** by `hasOnly`.
   - `monthSummaries` is locked to `allow read, write: if false;` (or `allow delete: if isOwner(userId);` only during cleanup).

### Strict v2 Rules Sketch (Not Yet Applied to `firestore.rules`)

```javascript
function isV2Ciphertext(ct) {
  return ct is string && ct.size() >= 44 && ct.size() <= 8192;
}
function isDateKey(v) { return v is string && v.matches('^[0-9]{4}-[0-9]{2}-[0-9]{2}$'); }
function isMonthKey(v) { return v is string && v.matches('^[0-9]{4}-[0-9]{2}$'); }

match /users/{userId} {
  allow read, delete: if isOwner(userId);
  allow create, update: if isOwner(userId)
    && request.resource.data.keys().hasOnly(['v', 'ct', 'e2ee', 'updatedAt'])
    && request.resource.data.v == 2
    && isV2Ciphertext(request.resource.data.ct)
    && request.resource.data.e2ee is map
    && request.resource.data.e2ee.keys().hasOnly([
         'kdf', 'kdfParams', 'passSalt', 'wrappedDekPass',
         'recSalt', 'wrappedDekRec', 'keyVersion'
       ]);

  match /entries/{entryId} {
    allow read, delete: if isOwner(userId);
    allow create, update: if isOwner(userId)
      && request.resource.data.keys().hasOnly(['v', 'ct', 'date', 'monthKey', 'createdAt'])
      && request.resource.data.v == 2
      && isV2Ciphertext(request.resource.data.ct)
      && isDateKey(request.resource.data.date)
      && isMonthKey(request.resource.data.monthKey)
      && request.resource.data.date.matches('^' + request.resource.data.monthKey + '-[0-9]{2}$');
  }

  match /people/{personId} {
    allow read, delete: if isOwner(userId);
    allow create, update: if isOwner(userId)
      && request.resource.data.keys().hasOnly(['v', 'ct', 'updatedAt'])
      && request.resource.data.v == 2
      && isV2Ciphertext(request.resource.data.ct);

    match /txns/{txnId} {
      allow read, delete: if isOwner(userId);
      allow create, update: if isOwner(userId)
        && request.resource.data.keys().hasOnly(['v', 'ct', 'createdAt'])
        && request.resource.data.v == 2
        && isV2Ciphertext(request.resource.data.ct);
    }
  }

  match /reconciliations/{dateId} {
    allow read, delete: if isOwner(userId);
    allow create, update: if isOwner(userId)
      && request.resource.data.keys().hasOnly(['v', 'ct', 'date', 'monthKey', 'updatedAt'])
      && request.resource.data.v == 2
      && isDateKey(dateId)
      && request.resource.data.date == dateId
      && isMonthKey(request.resource.data.monthKey)
      && isV2Ciphertext(request.resource.data.ct);
  }

  match /listItems/{itemId} {
    allow read, delete: if isOwner(userId);
    allow create, update: if isOwner(userId)
      && request.resource.data.keys().hasOnly(['v', 'ct', 'createdAt'])
      && request.resource.data.v == 2
      && isV2Ciphertext(request.resource.data.ct);
  }
}
```

### What an Old (v1) App Build Sees After Strict v2 Rules Deploy
- **Writes:** Fail immediately with Firestore `permission-denied` (v1 attempts to write plaintext fields disallowed by `hasOnly` and missing `v: 2`). Existing snackbar shows `"সংরক্ষণ করা যায়নি"` (`writeSaveError`).
- **Reads:** Old v1 `fromFirestore()` parsers see missing plaintext fields (`amountPaisa`, `description`, `name`) and default to empty/zero or show broken rows.
- **Mitigation:** Before deploying Stage 2 strict rules, confirm every personal device / APK / Web build is updated to v2 (Web updates automatically on reload via `Cache-Control: no-cache`; Android users install the new APK). In v2 we also check `doc.data()['v'] > 2` to show a clean Bangla `"অ্যাপ আপডেট করুন"` notice for future schema bumps.

---

## 8. Migration of Existing v1 Data (Resumable & Idempotent)

### Pre-Migration Optional Plaintext Backup
Before migrating, the setup screen offers an optional button **"ব্যাকআপ ডাউনলোড করুন (JSON)"** that exports all current v1 data (`profile`, `entries`, `people` + `txns`, `reconciliations`, `listItems`) as a local JSON file (with a clear notice that the backup file itself is unencrypted and should be kept private or deleted after verifying the migration).

### Crash-Safe, Idempotent Migration Protocol
Because Firestore documents are replaced in-place by doc ID (`entries/{id}`, `people/{id}`, `txns/{id}`, `reconciliations/{dateId}`, `listItems/{id}`), we avoid deleting v1 data before verifying v2 by writing into a temporary staging field or staging subcollection? **Even safer — two-phase shadow copy with verify-then-swap:**
1. **Step 1 — Persist Key Envelope (`users/{uid}`):** Generate DEK, wrap with passphrase & recovery code, verify recovery code with user, write `e2ee` + `migrationState: "in_progress"` onto `users/{uid}` (keeping v1 fields intact until the final step!). Cache DEK locally.
2. **Step 2 — Migrate Each Subcollection in Chunks of <= 400 Docs (`entries`, `people`, `txns`, `reconciliations`, `listItems`):**
   - Query docs where `v != 2` (skipping any doc already at `v == 2`, making every step **idempotent**!).
   - For each batch of up to **400** docs:
     1. Encrypt each doc into its exact v2 payload (`{ v: 2, ct, ... }`), writing to a staging collection `users/{uid}/_migV2/{collection}_{docId}` **OR** directly writing `{ v: 2, ct, ... }` with `SetOptions(merge: false)` after encrypting and verifying a round-trip decrypt + deep field equality check **in memory before commit**, then reading the committed batch back from Firestore, decrypting every doc from the read-back snapshot, and comparing every field against the original v1 snapshot!
     - **Safer Staging Variant (Zero Data-Loss Window):**
       - Phase A (Copy + Verify): Encrypt v1 doc → write v2 copy into `users/{uid}/_v2Stage/{encodedPath}` in batches of <= 400 → read back from `_v2Stage`, decrypt with DEK, deep-compare every single field (`amountPaisa`, `description`, `date`, `type`, `source`, `category`, `name`, `phone`, `noteCounts`, `estimatePaisa`, `checked`, etc.). Abort without touching v1 if any mismatch occurs.
       - Phase B (Overwrite Target): Commit verified v2 docs onto the real paths (`entries/{id}`, `people/{id}`, `txns/{id}`, `reconciliations/{dateId}`, `listItems/{id}`) with `SetOptions(merge: false)` (atomically stripping all v1 plaintext fields in <= 400-doc batches), then read back & decrypt-verify each target batch.
       - Phase C (Cleanup): Delete `users/{uid}/monthSummaries/*` and `users/{uid}/_v2Stage/*` in batches of <= 400.
       - Phase D (Finalize `users/{uid}`): Overwrite `users/{uid}` with `{ v: 2, ct: <encrypted profile>, e2ee, updatedAt }` (`SetOptions(merge: false)`), stripping plaintext `displayName` and `opening*Paisa` and removing `migrationState`.
3. **What Happens If the App Is Killed Midway:**
   - Killed during **Step 1**: No documents were altered; user simply restarts setup.
   - Killed during **Phase A**: All original v1 docs remain untouched; relaunch sees `migrationState: "in_progress"`, unlocks with the already-saved `e2ee` key envelope (or cached DEK), and resumes staging only docs not yet staged.
   - Killed during **Phase B**: Already-overwritten docs have `v == 2` and are skipped on resume; remaining docs still have v1 plaintext (plus their verified staged copy in `_v2Stage`) and resume cleanly.
   - Killed during **Phase C / D**: All target subcollections are already `v == 2`; relaunch deletes any leftover `_v2Stage` / `monthSummaries` docs and finalizes `users/{uid}`!

---

## 9. Proposed Packages (Minimum Set, Verified from `pub.dev`)

All metadata below was fetched directly from the `pub.dev` API (`https://pub.dev/api/packages/<name>`) on 2026-12-26:

| Package | Latest Version | Published | Publisher / Maintenance | Android | iOS | Web | Role in v2 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| **`cryptography`** | **`2.9.0`** | 2025-11-21 | `dint.dev` (verified, 316 likes, 130/160 pts, SDK `>=3.3.0 <4.0.0`, Apache-2.0) | Yes (pure Dart + native via companion) | Yes (pure Dart + native via companion) | Yes (native browser WebCrypto API for AES-GCM & PBKDF2) | AES-256-GCM, PBKDF2-HMAC-SHA256, `SecretKey`, `SecretBox` |
| **`cryptography_flutter`** | **`2.3.4`** | 2025-11-21 | `dint.dev` (verified, 37 likes, 160/160 pts, SDK `>=3.3.0 <4.0.0`, Apache-2.0) | Yes (`javax.crypto` native AES-GCM & `FlutterPbkdf2`) | Yes (Apple CryptoKit / native PBKDF2) | N/A (core `cryptography` already uses WebCrypto on Web) | Hardware/OS acceleration on Android & iOS |
| **`flutter_secure_storage`** | **`11.2.0`** | 2026-09-16 | `steenbakker.dev` (verified, 4,522 likes, 160/160 pts, SDK `>=3.8.0 <4.0.0`, BSD-3) | Yes (Android Keystore RSA-OAEP + AES-GCM; dropped deprecated Jetpack `EncryptedSharedPreferences`; API 24+ compatible with our `minSdk`) | Yes (iOS Keychain `first_unlock_this_device`) | Experimental (`localStorage` + WebCrypto — **not used** on Web per §5) | Cache unwrapped DEK on Android & iOS when `"এই ডিভাইসে মনে রাখুন"` is ON |

### Evaluated & Rejected Alternatives
- `argon2` (`1.0.1`, published `2021-06-18`, unverified publisher, SDK `<3.0.0`): unmaintained and incompatible with Dart 3.14.
- `sodium_libs` (`4.0.1`, published `2026-07-11`, `skycoder42.de`, 19 likes): requires manual `sodium.js` WASM bundling on Web and libsodium's AES-256-GCM is hardware-AES-CE-only.
- `webcrypto` (`0.6.4`, published `2026-12-10`, `google.dev`, 84 likes): solid Google-maintained BoringSSL/WebCrypto wrapper, viable alternative to `cryptography`+`cryptography_flutter`, but does not expose `extractable: false` for IndexedDB key caching and requires FFI native assets setup across build pipelines.

---

## 10. Test Plan

1. **Privacy Canary Test (End-to-End):**
   - Run the full 12-step real-app E2E journey (`e2e_journey_test.dart` with E2EE enabled: onboarding, entries, edits, Baki person + linked settlement, Milan seal, Bazar list, SMS paste).
   - Dump **every single document** across every collection/subcollection in `FakeFirebaseFirestore` to raw JSON strings.
   - Assert **zero** occurrences of any plaintext amount (`3000`, `4000`, `500`, `200`, `1000`, `120`), category (`food`, `bazar`, `খাবার`, `বাজার`), memo (`সকালের নাস্তা`, `চাল, ডাল`), person name, phone number, display name, or shopping item anywhere in the raw Firestore dump!
2. **Known-Answer Vectors (KAT):**
   - Verify AES-256-GCM against NIST SP 800-38D test vectors (with AAD) and PBKDF2-HMAC-SHA256 against RFC 6070 / RFC 7914 vectors so cross-platform (Android / iOS / Web) interoperability is mathematically guaranteed.
3. **Tamper & Swapped-Document Detection:**
   - Flip 1 bit in nonce, ciphertext, or GCM tag → decrypt throws `CryptoAuthenticationException` (never returns corrupted data).
   - Copy valid ciphertext from `entries/e1` to `entries/e2`, from `entries` to `listItems`, or from `userA` to `userB` → AAD mismatch fails decryption.
   - Mutate top-level `date` without updating `ct` → post-decrypt metadata integrity check rejects the tampered record.
4. **Wrong Passphrase & Recovery Code Path:**
   - Wrong passphrase fails to unwrap `wrappedDekPass` cleanly with localized Bangla error (no crash, no data touched).
   - Recovery code unwraps `wrappedDekRec`, unlocks existing data, and changing passphrase updates ONLY `users/{uid}.e2ee.wrappedDekPass` while all existing entries remain decryptable.
5. **Migration Crash-Resume & Idempotency:**
   - Seed a v1 `FakeFirebaseFirestore` with >450 entries (forcing multi-batch chunking > 400) + people/txns/reconciliations/listItems.
   - Inject simulated crashes mid-Phase A, mid-Phase B, and mid-Phase C; re-run migration and assert zero data loss, exact field-by-field parity with original v1 data, and zero remaining v1 plaintext fields after completion.
6. **Firestore Emulator Rules Tests:**
   - Test **Stage 1 transition rules** (both v1 and v2 writes allowed; cross-user denied).
   - Test **Stage 2 strict v2 rules** (valid v2 writes allowed; any plaintext field like `amountPaisa`, `description`, `name` rejected; `v != 2` rejected; oversized/undersized `ct` rejected; malformed `date` rejected; cross-user denied).

---

## 11. Risks, Unverified Items, and Open Questions

### Key Risks
- **Permanent data loss if both passphrase and recovery code are lost:** By design (zero-knowledge), neither Firebase support nor the project owner can reset or recover a locked khata. Clear UX warnings and mandatory recovery-code confirmation are essential.
- **KDF latency on low-end Android phones & mobile Web:** `600,000` PBKDF2-HMAC-SHA256 iterations is OWASP-compliant, but could exceed 1.5 s on older budget Android CPUs if not running natively; must benchmark on a real mid-range phone before locking the default iteration count.
- **Full-history client-side decryption as accounts age:** Streaming all `entries` for carry calculation works effortlessly up to several thousand entries, but accounts with 10+ years of heavy daily entries (>15,000 docs) may eventually need an encrypted local-only cache or encrypted yearly checkpoint.
- **Android Keystore key invalidation:** On some Android OEMs, changing/removing the device screen lock can invalidate Keystore keys (`flutter_secure_storage` read throws `BadPaddingException`). Recovery is graceful: catch the exception, clear the local cached DEK, and prompt once for the user's passphrase (zero cloud data loss!).

### What Could Not Be Verified in This Design Phase
- Actual wall-clock duration of `600,000` PBKDF2-HMAC-SHA256 iterations on a real mid-range Android phone, iPhone, and mobile browser.
- `flutter_secure_storage` `11.2.0` + `cryptography_flutter` `2.3.4` Gradle/Xcode/CocoaPods build integration and release ProGuard/R8 shrinking rules.
- Real iOS Keychain accessibility behavior across app restarts and iCloud backup exclusion (`this_device`).

### Open Questions for You (Before "Go")
1. **Plaintext `date`/`monthKey` on `entries` & `reconciliations` vs. blinded dates?** Do you approve Option A (keeps month range queries, 12-month search, and rules validation fast while leaking only entry dates/counts), or do you want fully blinded dates at the cost of downloading all entries on startup?
2. **Web passphrase caching:** Do you approve **memory-only per browser session** on Web (prompt once per tab/reload, zero key material written to browser storage), or do you want an optional `dart:js_interop` non-extractable `CryptoKey` cached in IndexedDB?
3. **Passphrase minimum rule:** Is **10+ characters, non-all-digit** (Bangla or English allowed) the right balance of security vs. everyday usability for Lal Khata users?
4. **Rollout timing:** Since Lal Khata is currently a personal-use build with a small number of accounts, do you want to deploy Stage 1 transition rules first, migrate your live account(s), verify in Firebase Console that zero plaintext remains, and then deploy Stage 2 strict v2 rules?
