import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/crypto/khata_crypto.dart';
import '../../../core/data/demo_seed_data.dart';
import '../../../core/utils/app_clock.dart';
import '../../ledger/data/ledger_repository.dart';
import '../../ledger/domain/ledger_models.dart';
import 'encrypted_codecs.dart';

typedef FirestoreReadCounter = void Function(String collection, int docCount);

String _clampLedgerText(String raw, int maxLen) {
  final trimmed = raw.trim();
  if (trimmed.length <= maxLen) return trimmed;
  return trimmed.substring(0, maxLen);
}

/// Encrypted Firestore [LedgerRepository] (Schema v2 + Change A):
/// - Encrypts `users/{uid}`, `entries/{id}`, and `monthSummaries/{YYYY-MM}`
///   using AES-256-GCM with location-bound AAD.
/// - ZERO `FieldValue.increment` on ciphertext: monthly summaries are computed
///   client-side from decrypted entries and rewritten atomically with each
///   mutation (and self-healed with debounce whenever a month's entries load).
/// - Opening the app reads only `users/{uid}` + `monthSummaries/*` + current
///   month `entries` (never older months' entries).
class EncryptedFirestoreLedgerRepository implements LedgerRepository {
  EncryptedFirestoreLedgerRepository({
    FirebaseFirestore? firestore,
    required this.crypto,
    required this.dek,
    this.envelopeGetter,
    this.clock,
    this.onWriteError,
    this.onDocsRead,
    this.selfHealDebounce = const Duration(milliseconds: 250),
  }) : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;
  final KhataCryptoService crypto;
  final KhataDek dek;
  final E2eeKeyEnvelope? Function()? envelopeGetter;
  final Clock? clock;
  final WriteErrorCallback? onWriteError;
  final FirestoreReadCounter? onDocsRead;
  final Duration selfHealDebounce;

  static const int _deleteBatchLimit = 400;

  final Map<String, String> _openingDateByUid = {};
  final Map<String, UserLedgerProfile> _profileCache = {};
  final Map<String, E2eeKeyEnvelope> _envelopeCache = {};
  final Map<String, Map<String, EncryptedMonthSummaryPayload>> _summaryCache =
      {};
  final Set<String> _summariesLoadedUids = {};
  final Map<String, List<LedgerEntry>> _latestMonthEntries = {};
  final Map<String, ({String ct, LedgerEntry entry})> _entryDecryptCache = {};
  final Map<String, Timer> _selfHealTimers = {};
  final List<Future<void>> _inFlightCommits = [];
  Future<void> _writeQueue = Future<void>.value();

  DateTime _now() =>
      clock?.call() ?? resolveClockNow(isDebugMode: false, fakeTodayOverride: '');

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _firestore.collection('users').doc(uid);

  CollectionReference<Map<String, dynamic>> _entriesCol(String uid) =>
      _userDoc(uid).collection('entries');

  CollectionReference<Map<String, dynamic>> _summariesCol(String uid) =>
      _userDoc(uid).collection('monthSummaries');

  void _recordRead(String collection, int count) {
    if (count > 0) onDocsRead?.call(collection, count);
  }

  void _assertDateAllowed(String uid, String dateKey) {
    final openingDate = _openingDateByUid[uid];
    if (openingDate != null &&
        openingDate.isNotEmpty &&
        dateKey.compareTo(openingDate) < 0) {
      throw const OpeningDateViolationException('entry-before-opening-date');
    }
  }

  void _fireNonBlocking(Future<void> writeFuture) {
    _inFlightCommits.add(writeFuture);
    unawaited(
      writeFuture
          .catchError((Object error, StackTrace _) {
            onWriteError?.call(error);
          })
          .whenComplete(() {
            _inFlightCommits.remove(writeFuture);
          }),
    );
  }

  void _enqueue(Future<void> Function() task) {
    _writeQueue = _writeQueue
        .then((_) => task())
        .catchError((Object error, StackTrace _) {
          onWriteError?.call(error);
        });
  }

  /// Waits for all queued background encrypt+commit tasks to finish (used by
  /// tests and migration verification).
  Future<void> flushPendingWrites() async {
    await _writeQueue;
    if (_inFlightCommits.isNotEmpty) {
      await Future.wait(List<Future<void>>.of(_inFlightCommits));
    }
  }

  Future<E2eeKeyEnvelope> _resolveEnvelope(String uid) async {
    final fromProvider = envelopeGetter?.call();
    if (fromProvider != null) {
      _envelopeCache[uid] = fromProvider;
      return fromProvider;
    }
    final cached = _envelopeCache[uid];
    if (cached != null) return cached;
    final snap = await _userDoc(uid).get();
    _recordRead('users', 1);
    final raw = snap.data()?['e2ee'];
    if (raw is Map) {
      final env = E2eeKeyEnvelope.fromMap(Map<String, dynamic>.from(raw));
      _envelopeCache[uid] = env;
      return env;
    }
    throw StateError('Missing E2EE key envelope on users/$uid');
  }

  Future<LedgerEntry> _decodeEntryCached(
    String uid,
    DocumentSnapshot<Map<String, dynamic>> snap,
  ) async {
    final data = snap.data();
    final ct = data?['ct'];
    final cacheKey = '$uid/${snap.id}';
    if (ct is String) {
      final hit = _entryDecryptCache[cacheKey];
      if (hit != null && hit.ct == ct) {
        return hit.entry;
      }
      final entry = await EncryptedDocumentCodecs.decodeEntry(
        crypto: crypto,
        dek: dek,
        uid: uid,
        snap: snap,
      );
      _entryDecryptCache[cacheKey] = (ct: ct, entry: entry);
      return entry;
    }
    return EncryptedDocumentCodecs.decodeEntry(
      crypto: crypto,
      dek: dek,
      uid: uid,
      snap: snap,
    );
  }

  /// Loads all entries for a single [monthKey], computes its encrypted summary
  /// payload, and writes or deletes `monthSummaries/{monthKey}`.
  Future<void> recomputeAndWriteMonthSummary(
    String uid,
    String monthKey, {
    int? sealCountOverride,
    WriteBatch? existingBatch,
    List<LedgerEntry>? knownEntries,
  }) async {
    final List<LedgerEntry> entries;
    if (knownEntries != null) {
      entries = knownEntries;
    } else {
      final snap = await _entriesCol(uid)
          .where('monthKey', isEqualTo: monthKey)
          .get();
      _recordRead('entries', snap.docs.length);
      entries = <LedgerEntry>[];
      for (final d in snap.docs) {
        entries.add(await _decodeEntryCached(uid, d));
      }
    }

    final existingSealCount =
        sealCountOverride ??
        _summaryCache[uid]?[monthKey]?.sealCount ??
        0;
    final payload = EncryptedMonthSummaryPayload.compute(
      monthKey: monthKey,
      entries: entries,
      sealCount: existingSealCount,
    );
    final summaryRef = _summariesCol(uid).doc(monthKey);
    final batch = existingBatch ?? _firestore.batch();

    if (payload.summary.entryCount <= 0 && payload.sealCount <= 0) {
      batch.delete(summaryRef);
      _summaryCache[uid]?.remove(monthKey);
    } else {
      final docData = await EncryptedDocumentCodecs.encodeMonthSummary(
        crypto: crypto,
        dek: dek,
        uid: uid,
        payload: payload,
        updatedAt: _now(),
      );
      batch.set(summaryRef, docData);
      (_summaryCache[uid] ??= {})[monthKey] = payload;
    }

    if (existingBatch == null) {
      _fireNonBlocking(batch.commit());
    }
  }

  /// Debounced self-healing check (Change A): whenever a month's entries are
  /// loaded, recompute the expected summary and rewrite `monthSummaries/{monthKey}`
  /// if it differs from the stored summary.
  void _scheduleSelfHealIfNeeded(
    String uid,
    String monthKey,
    List<LedgerEntry> monthEntries,
  ) {
    final timerKey = '$uid|$monthKey';
    if (!_summariesLoadedUids.contains(uid)) {
      return;
    }
    final stored = _summaryCache[uid]?[monthKey];
    final computed = EncryptedMonthSummaryPayload.compute(
      monthKey: monthKey,
      entries: monthEntries,
      sealCount: stored?.sealCount ?? 0,
    );

    final bool differs;
    if (stored == null) {
      differs = computed.summary.entryCount > 0;
    } else {
      differs = !stored.matchesContent(computed);
    }
    if (!differs) {
      _selfHealTimers.remove(timerKey)?.cancel();
      return;
    }

    _selfHealTimers[timerKey]?.cancel();
    _selfHealTimers[timerKey] = Timer(selfHealDebounce, () {
      _selfHealTimers.remove(timerKey);
      _enqueue(() async {
        await recomputeAndWriteMonthSummary(
          uid,
          monthKey,
          knownEntries: monthEntries,
        );
      });
    });
  }

  @override
  Stream<UserLedgerProfile?> watchProfile(String uid) {
    return _userDoc(uid)
        .snapshots()
        .where((snap) => snap.exists || !snap.metadata.isFromCache)
        .asyncMap((snap) async {
          _recordRead('users', snap.exists ? 1 : 0);
          final rawEnv = snap.data()?['e2ee'];
          if (rawEnv is Map) {
            _envelopeCache[uid] = E2eeKeyEnvelope.fromMap(
              Map<String, dynamic>.from(rawEnv),
            );
          }
          final profile = await EncryptedDocumentCodecs.decodeUserProfile(
            crypto: crypto,
            dek: dek,
            uid: uid,
            snap: snap,
          );
          if (profile == null) {
            _openingDateByUid.remove(uid);
            _profileCache.remove(uid);
            return null;
          }
          _profileCache[uid] = profile;
          if (profile.openingDate.isNotEmpty) {
            _openingDateByUid[uid] = profile.openingDate;
          }
          return profile;
        });
  }

  @override
  void saveProfile(String uid, UserLedgerProfile profile) {
    final safeProfile = profile.copyWith(
      displayName: _clampLedgerText(profile.displayName, 120),
    );
    _profileCache[uid] = safeProfile;
    if (safeProfile.openingDate.isNotEmpty) {
      _openingDateByUid[uid] = safeProfile.openingDate;
    }
    _enqueue(() async {
      final env = await _resolveEnvelope(uid);
      final encoded = await EncryptedDocumentCodecs.encodeUserProfile(
        crypto: crypto,
        dek: dek,
        uid: uid,
        profile: safeProfile,
        envelope: env,
        updatedAt: _now(),
      );
      _fireNonBlocking(_userDoc(uid).set(encoded));
    });
  }

  @override
  void updateOpeningBalances(
    String uid, {
    required int cashPaisa,
    required int bkashPaisa,
    required int cardPaisa,
  }) {
    _enqueue(() async {
      var current = _profileCache[uid];
      if (current == null) {
        final snap = await _userDoc(uid).get();
        _recordRead('users', 1);
        current =
            await EncryptedDocumentCodecs.decodeUserProfile(
              crypto: crypto,
              dek: dek,
              uid: uid,
              snap: snap,
            ) ??
            const UserLedgerProfile();
      }
      final updated = current.copyWith(
        openingCashPaisa: cashPaisa,
        openingBkashPaisa: bkashPaisa,
        openingCardPaisa: cardPaisa,
      );
      _profileCache[uid] = updated;
      final env = await _resolveEnvelope(uid);
      final encoded = await EncryptedDocumentCodecs.encodeUserProfile(
        crypto: crypto,
        dek: dek,
        uid: uid,
        profile: updated,
        envelope: env,
        updatedAt: _now(),
      );
      _fireNonBlocking(_userDoc(uid).set(encoded));
    });
  }

  @override
  Future<String?> getEarliestEntryDate(String uid) async {
    final snap = await _entriesCol(uid).orderBy('date').limit(1).get();
    _recordRead('entries', snap.docs.length);
    if (snap.docs.isEmpty) return null;
    final date = snap.docs.first.data()['date'] as String?;
    return (date == null || date.isEmpty) ? null : date;
  }

  @override
  Future<void> updateOpeningDate(String uid, String newOpeningDate) async {
    final earliest = await getEarliestEntryDate(uid);
    if (earliest != null && newOpeningDate.compareTo(earliest) > 0) {
      throw const OpeningDateViolationException('opening-date-after-entries');
    }
    _openingDateByUid[uid] = newOpeningDate;
    var current = _profileCache[uid];
    if (current == null) {
      final snap = await _userDoc(uid).get();
      _recordRead('users', 1);
      current =
          await EncryptedDocumentCodecs.decodeUserProfile(
            crypto: crypto,
            dek: dek,
            uid: uid,
            snap: snap,
          ) ??
          const UserLedgerProfile();
    }
    final updated = current.copyWith(openingDate: newOpeningDate);
    _profileCache[uid] = updated;
    final env = await _resolveEnvelope(uid);
    final encoded = await EncryptedDocumentCodecs.encodeUserProfile(
      crypto: crypto,
      dek: dek,
      uid: uid,
      profile: updated,
      envelope: env,
      updatedAt: _now(),
    );
    _fireNonBlocking(_userDoc(uid).set(encoded));
  }

  @override
  Stream<List<MonthSummary>> watchMonthSummaries(String uid) {
    return _summariesCol(uid).snapshots().asyncMap((snap) async {
      _recordRead('monthSummaries', snap.docs.length);
      final map = <String, EncryptedMonthSummaryPayload>{};
      final list = <MonthSummary>[];
      for (final d in snap.docs) {
        final payload = await EncryptedDocumentCodecs.decodeMonthSummary(
          crypto: crypto,
          dek: dek,
          uid: uid,
          snap: d,
        );
        map[payload.summary.monthKey] = payload;
        list.add(payload.summary);
      }
      _summaryCache[uid] = map;
      _summariesLoadedUids.add(uid);
      for (final entry in _latestMonthEntries.entries) {
        if (entry.key.startsWith('$uid|')) {
          final mk = entry.key.substring(uid.length + 1);
          _scheduleSelfHealIfNeeded(uid, mk, entry.value);
        }
      }
      list.sort((a, b) => a.monthKey.compareTo(b.monthKey));
      return list;
    });
  }

  @override
  Stream<List<LedgerEntry>> watchMonthEntries(String uid, String monthKey) {
    return _entriesCol(uid)
        .where('monthKey', isEqualTo: monthKey)
        .snapshots()
        .asyncMap((snap) async {
          _recordRead('entries', snap.docs.length);
          final entries = <LedgerEntry>[];
          for (final d in snap.docs) {
            entries.add(await _decodeEntryCached(uid, d));
          }
          entries.sort((a, b) {
            final cmp = a.date.compareTo(b.date);
            if (cmp != 0) return cmp;
            return a.createdAt.compareTo(b.createdAt);
          });
          _latestMonthEntries['$uid|$monthKey'] = entries;
          _scheduleSelfHealIfNeeded(uid, monthKey, entries);
          return entries;
        });
  }

  @override
  Stream<List<LedgerEntry>> watchEntriesInRange(
    String uid, {
    required String startDateKey,
    required String endDateKey,
  }) {
    return _entriesCol(uid)
        .where('date', isGreaterThanOrEqualTo: startDateKey)
        .where('date', isLessThanOrEqualTo: endDateKey)
        .snapshots()
        .asyncMap((snap) async {
          _recordRead('entries', snap.docs.length);
          final entries = <LedgerEntry>[];
          for (final d in snap.docs) {
            entries.add(await _decodeEntryCached(uid, d));
          }
          entries.sort((a, b) {
            final cmp = a.date.compareTo(b.date);
            if (cmp != 0) return cmp;
            return a.createdAt.compareTo(b.createdAt);
          });
          return entries;
        });
  }

  @override
  Future<LedgerEntry?> getEntryById(String uid, String entryId) async {
    final snap = await _entriesCol(uid).doc(entryId).get();
    _recordRead('entries', snap.exists ? 1 : 0);
    if (!snap.exists || snap.data() == null) return null;
    return _decodeEntryCached(uid, snap);
  }

  @override
  LedgerEntry addEntry(String uid, LedgerEntry entry) {
    _assertDateAllowed(uid, entry.date);
    final docRef = entry.id.isEmpty
        ? _entriesCol(uid).doc()
        : _entriesCol(uid).doc(entry.id);
    final saved = entry.copyWith(
      id: docRef.id,
      description: _clampLedgerText(entry.description, 200),
    );
    _enqueue(() async {
      final monthSnap = await _entriesCol(uid)
          .where('monthKey', isEqualTo: saved.monthKey)
          .get();
      _recordRead('entries', monthSnap.docs.length);
      final existing = <LedgerEntry>[];
      for (final d in monthSnap.docs) {
        if (d.id != saved.id) {
          existing.add(await _decodeEntryCached(uid, d));
        }
      }
      existing.add(saved);

      final batch = _firestore.batch();
      final encodedEntry = await EncryptedDocumentCodecs.encodeEntry(
        crypto: crypto,
        dek: dek,
        uid: uid,
        entry: saved,
      );
      batch.set(docRef, encodedEntry);
      await recomputeAndWriteMonthSummary(
        uid,
        saved.monthKey,
        existingBatch: batch,
        knownEntries: existing,
      );
      _fireNonBlocking(batch.commit());
    });
    return saved;
  }

  @override
  void updateEntry(
    String uid, {
    required LedgerEntry previous,
    required LedgerEntry next,
  }) {
    _assertDateAllowed(uid, next.date);
    final sanitizedNext = next.copyWith(
      description: _clampLedgerText(next.description, 200),
    );
    _enqueue(() async {
      final batch = _firestore.batch();
      final encodedEntry = await EncryptedDocumentCodecs.encodeEntry(
        crypto: crypto,
        dek: dek,
        uid: uid,
        entry: sanitizedNext,
      );
      batch.set(_entriesCol(uid).doc(sanitizedNext.id), encodedEntry);

      final affectedMonths = <String>{previous.monthKey, sanitizedNext.monthKey};
      for (final mk in affectedMonths) {
        final monthSnap = await _entriesCol(uid)
            .where('monthKey', isEqualTo: mk)
            .get();
        _recordRead('entries', monthSnap.docs.length);
        final entries = <LedgerEntry>[];
        for (final d in monthSnap.docs) {
          if (d.id != sanitizedNext.id) {
            entries.add(await _decodeEntryCached(uid, d));
          }
        }
        if (mk == sanitizedNext.monthKey) {
          entries.add(sanitizedNext);
        }
        await recomputeAndWriteMonthSummary(
          uid,
          mk,
          existingBatch: batch,
          knownEntries: entries,
        );
      }
      _fireNonBlocking(batch.commit());
    });
  }

  @override
  void deleteEntry(String uid, LedgerEntry entry) {
    _enqueue(() async {
      final monthSnap = await _entriesCol(uid)
          .where('monthKey', isEqualTo: entry.monthKey)
          .get();
      _recordRead('entries', monthSnap.docs.length);
      final remaining = <LedgerEntry>[];
      for (final d in monthSnap.docs) {
        if (d.id != entry.id) {
          remaining.add(await _decodeEntryCached(uid, d));
        }
      }
      final batch = _firestore.batch();
      batch.delete(_entriesCol(uid).doc(entry.id));
      await recomputeAndWriteMonthSummary(
        uid,
        entry.monthKey,
        existingBatch: batch,
        knownEntries: remaining,
      );
      _fireNonBlocking(batch.commit());
      _entryDecryptCache.remove('$uid/${entry.id}');
    });
  }

  @override
  Future<List<MonthSummary>> rebuildMonthSummaries(String uid) async {
    await flushPendingWrites();
    final entriesSnap = await _entriesCol(uid).get();
    _recordRead('entries', entriesSnap.docs.length);
    final entries = <LedgerEntry>[];
    for (final d in entriesSnap.docs) {
      entries.add(await _decodeEntryCached(uid, d));
    }

    final byMonth = <String, List<LedgerEntry>>{};
    for (final e in entries) {
      (byMonth[e.monthKey] ??= []).add(e);
    }

    final existingSnap = await _summariesCol(uid).get();
    _recordRead('monthSummaries', existingSnap.docs.length);
    final existingIds = existingSnap.docs.map((d) => d.id).toSet();

    final batch = _firestore.batch();
    final results = <MonthSummary>[];
    final sortedMonths = byMonth.keys.toList()..sort();
    for (final mk in sortedMonths) {
      final payload = EncryptedMonthSummaryPayload.compute(
        monthKey: mk,
        entries: byMonth[mk]!,
        sealCount: _summaryCache[uid]?[mk]?.sealCount ?? 0,
      );
      final docData = await EncryptedDocumentCodecs.encodeMonthSummary(
        crypto: crypto,
        dek: dek,
        uid: uid,
        payload: payload,
        updatedAt: _now(),
      );
      batch.set(_summariesCol(uid).doc(mk), docData);
      results.add(payload.summary);
    }
    for (final stale in existingIds.difference(byMonth.keys.toSet())) {
      batch.delete(_summariesCol(uid).doc(stale));
    }
    await batch.commit();
    return results;
  }

  @override
  Future<void> seedDemoLedger(String uid) async {
    final env = await _resolveEnvelope(uid);
    final profileData = await EncryptedDocumentCodecs.encodeUserProfile(
      crypto: crypto,
      dek: dek,
      uid: uid,
      profile: DemoSeedData.profile,
      envelope: env,
      updatedAt: _now(),
    );
    await _userDoc(uid).set(profileData);
    _profileCache[uid] = DemoSeedData.profile;
    _openingDateByUid[uid] = DemoSeedData.profile.openingDate;

    final batch = _firestore.batch();
    for (final entry in DemoSeedData.initialEntries()) {
      final encoded = await EncryptedDocumentCodecs.encodeEntry(
        crypto: crypto,
        dek: dek,
        uid: uid,
        entry: entry,
      );
      batch.set(_entriesCol(uid).doc(entry.id), encoded);
    }
    await batch.commit();
    await rebuildMonthSummaries(uid);
  }

  Future<void> _deleteRefsInBatches(List<DocumentReference> refs) async {
    for (var i = 0; i < refs.length; i += _deleteBatchLimit) {
      final end = (i + _deleteBatchLimit).clamp(0, refs.length);
      final batch = _firestore.batch();
      for (var j = i; j < end; j++) {
        batch.delete(refs[j]);
      }
      await batch.commit();
    }
  }

  @override
  Future<void> deleteAllUserData(String uid) async {
    await flushPendingWrites();
    final refs = <DocumentReference>[];
    for (final colName in const [
      'entries',
      'monthSummaries',
      'reconciliations',
      'listItems',
      '_v2Stage',
    ]) {
      final snap = await _userDoc(uid).collection(colName).get();
      for (final d in snap.docs) {
        refs.add(d.reference);
      }
    }
    final peopleSnap = await _userDoc(uid).collection('people').get();
    for (final p in peopleSnap.docs) {
      final txnsSnap = await p.reference.collection('txns').get();
      for (final t in txnsSnap.docs) {
        refs.add(t.reference);
      }
      refs.add(p.reference);
    }
    await _deleteRefsInBatches(refs);
    await _userDoc(uid).delete();
    _openingDateByUid.remove(uid);
    _profileCache.remove(uid);
    _envelopeCache.remove(uid);
    _summaryCache.remove(uid);
  }

  void dispose() {
    for (final t in _selfHealTimers.values) {
      t.cancel();
    }
    _selfHealTimers.clear();
  }
}

/// Dormant [LedgerRepository] used while E2EE is enabled and the vault is still
/// locked/uninitialized, ensuring zero Firestore reads or plaintext writes occur
/// before the DEK is unlocked.
class LockedLedgerRepository implements LedgerRepository {
  const LockedLedgerRepository();

  @override
  Stream<UserLedgerProfile?> watchProfile(String uid) => const Stream.empty();

  @override
  void saveProfile(String uid, UserLedgerProfile profile) {}

  @override
  void updateOpeningBalances(
    String uid, {
    required int cashPaisa,
    required int bkashPaisa,
    required int cardPaisa,
  }) {}

  @override
  Future<String?> getEarliestEntryDate(String uid) async => null;

  @override
  Future<void> updateOpeningDate(String uid, String newOpeningDate) async {}

  @override
  Stream<List<MonthSummary>> watchMonthSummaries(String uid) =>
      const Stream.empty();

  @override
  Stream<List<LedgerEntry>> watchMonthEntries(String uid, String monthKey) =>
      const Stream.empty();

  @override
  Stream<List<LedgerEntry>> watchEntriesInRange(
    String uid, {
    required String startDateKey,
    required String endDateKey,
  }) => const Stream.empty();

  @override
  Future<LedgerEntry?> getEntryById(String uid, String entryId) async => null;

  @override
  LedgerEntry addEntry(String uid, LedgerEntry entry) => entry;

  @override
  void updateEntry(
    String uid, {
    required LedgerEntry previous,
    required LedgerEntry next,
  }) {}

  @override
  void deleteEntry(String uid, LedgerEntry entry) {}

  @override
  Future<List<MonthSummary>> rebuildMonthSummaries(String uid) async =>
      const [];

  @override
  Future<void> seedDemoLedger(String uid) async {}

  @override
  Future<void> deleteAllUserData(String uid) async {}
}
