import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/data/demo_seed_data.dart';
import '../domain/ledger_calculator.dart';
import '../domain/ledger_models.dart';

typedef WriteErrorCallback = void Function(Object error);

/// Thrown when an entry date precedes `openingDate` or when moving `openingDate`
/// past the user's earliest existing entry.
class OpeningDateViolationException implements Exception {
  const OpeningDateViolationException(this.code);

  final String code;

  @override
  String toString() => 'OpeningDateViolationException($code)';
}

abstract interface class LedgerRepository {
  /// Emits the user profile when `users/{uid}` exists, or `null` when missing
  /// (triggering `/welcome` onboarding).
  Stream<UserLedgerProfile?> watchProfile(String uid);

  /// Creates or updates `users/{uid}` without awaiting `batch.commit()`.
  void saveProfile(String uid, UserLedgerProfile profile);

  /// Updates only the three opening balance amounts on `users/{uid}` without
  /// touching `openingDate`. Never awaits `batch.commit()`.
  void updateOpeningBalances(
    String uid, {
    required int cashPaisa,
    required int bkashPaisa,
    required int cardPaisa,
  });

  /// Returns the earliest `YYYY-MM-DD` date across existing entries for [uid],
  /// or `null` if no entries exist.
  Future<String?> getEarliestEntryDate(String uid);

  /// Updates `openingDate` on `users/{uid}` after verifying no existing entry
  /// predates [newOpeningDate]. Throws [OpeningDateViolationException] if
  /// [newOpeningDate] is later than the earliest existing entry.
  Future<void> updateOpeningDate(String uid, String newOpeningDate);

  Stream<List<MonthSummary>> watchMonthSummaries(String uid);

  /// Streams entries within [monthKey] via a single date-range query.
  Stream<List<LedgerEntry>> watchMonthEntries(String uid, String monthKey);

  /// Streams entries whose `date` lies within `[startDateKey, endDateKey]`
  /// inclusive (used by B2 12-month in-memory search).
  Stream<List<LedgerEntry>> watchEntriesInRange(
    String uid, {
    required String startDateKey,
    required String endDateKey,
  });

  /// Fetches a single entry by [entryId] (used when opening `/write?edit=id`).
  Future<LedgerEntry?> getEntryById(String uid, String entryId);

  /// Adds [entry] (generating an id if empty) and increments `monthSummaries/{monthKey}`
  /// in a single atomic batch. Never awaits `batch.commit()`.
  LedgerEntry addEntry(String uid, LedgerEntry entry);

  /// Updates [previous] -> [next] in a single atomic batch, updating both
  /// `previous.monthKey` and `next.monthKey` summaries when the month changes.
  /// Never awaits `batch.commit()`.
  void updateEntry(
    String uid, {
    required LedgerEntry previous,
    required LedgerEntry next,
  });

  /// Deletes [entry] and decrements `monthSummaries/{monthKey}` in a single
  /// atomic batch. Never awaits `batch.commit()`.
  void deleteEntry(String uid, LedgerEntry entry);

  /// Recomputes every `monthSummaries/{YYYY-MM}` document from all entries
  /// under `users/{uid}/entries`, writes them, and removes stale summaries.
  Future<List<MonthSummary>> rebuildMonthSummaries(String uid);

  /// Writes the demo profile and entries (section 13.1–13.3) into storage and
  /// rebuilds `monthSummaries`.
  Future<void> seedDemoLedger(String uid);

  /// Permanently deletes every document under `users/{uid}` (`entries`,
  /// `monthSummaries`, `people` + `txns`, `reconciliations`) in batches of at
  /// most 400 operations, followed by deleting `users/{uid}` itself.
  Future<void> deleteAllUserData(String uid);
}

String _sanitizeText(String raw, int maxLen) {
  final trimmed = raw.trim();
  if (trimmed.length <= maxLen) return trimmed;
  return trimmed.substring(0, maxLen);
}

class FirestoreLedgerRepository implements LedgerRepository {
  FirestoreLedgerRepository({
    FirebaseFirestore? firestore,
    this.onWriteError,
  }) : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;
  final WriteErrorCallback? onWriteError;
  final Map<String, String> _openingDateByUid = {};

  static const int _deleteBatchLimit = 400;

  void _assertDateAllowed(String uid, String dateKey) {
    final openingDate = _openingDateByUid[uid];
    if (openingDate != null &&
        openingDate.isNotEmpty &&
        dateKey.compareTo(openingDate) < 0) {
      throw const OpeningDateViolationException('entry-before-opening-date');
    }
  }

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _firestore.collection('users').doc(uid);

  CollectionReference<Map<String, dynamic>> _entriesCol(String uid) =>
      _userDoc(uid).collection('entries');

  CollectionReference<Map<String, dynamic>> _summariesCol(String uid) =>
      _userDoc(uid).collection('monthSummaries');

  void _commitOffline(WriteBatch batch) {
    unawaited(
      batch.commit().catchError((Object error, StackTrace _) {
        onWriteError?.call(error);
      }),
    );
  }

  @override
  Stream<UserLedgerProfile?> watchProfile(String uid) {
    return _userDoc(uid)
        .snapshots()
        .where((snap) => snap.exists || !snap.metadata.isFromCache)
        .map((snap) {
          if (!snap.exists || snap.data() == null) {
            _openingDateByUid.remove(uid);
            return null;
          }
          final profile = UserLedgerProfile.fromFirestore(snap);
          if (profile.openingDate.isNotEmpty) {
            _openingDateByUid[uid] = profile.openingDate;
          }
          return profile;
        });
  }

  @override
  void saveProfile(String uid, UserLedgerProfile profile) {
    final safeProfile = profile.copyWith(
      displayName: _sanitizeText(profile.displayName, 120),
    );
    if (safeProfile.openingDate.isNotEmpty) {
      _openingDateByUid[uid] = safeProfile.openingDate;
    }
    final batch = _firestore.batch();
    batch.set(
      _userDoc(uid),
      {
        ...safeProfile.toFirestore(),
        'createdAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    _commitOffline(batch);
  }

  @override
  void updateOpeningBalances(
    String uid, {
    required int cashPaisa,
    required int bkashPaisa,
    required int cardPaisa,
  }) {
    final batch = _firestore.batch();
    batch.set(
      _userDoc(uid),
      {
        'openingCashPaisa': cashPaisa,
        'openingBkashPaisa': bkashPaisa,
        'openingCardPaisa': cardPaisa,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    _commitOffline(batch);
  }

  @override
  Future<String?> getEarliestEntryDate(String uid) async {
    final snap = await _entriesCol(uid).orderBy('date').limit(1).get();
    if (snap.docs.isEmpty) return null;
    final date = snap.docs.first.data()['date'] as String?;
    return (date == null || date.isEmpty) ? null : date;
  }

  @override
  Future<void> updateOpeningDate(String uid, String newOpeningDate) async {
    final earliest = await getEarliestEntryDate(uid);
    if (earliest != null && newOpeningDate.compareTo(earliest) > 0) {
      throw const OpeningDateViolationException(
        'opening-date-after-earliest-entry',
      );
    }
    _openingDateByUid[uid] = newOpeningDate;
    final batch = _firestore.batch();
    batch.set(
      _userDoc(uid),
      {
        'openingDate': newOpeningDate,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    _commitOffline(batch);
  }

  @override
  Stream<List<MonthSummary>> watchMonthSummaries(String uid) {
    return _summariesCol(uid)
        .orderBy('monthKey')
        .snapshots()
        .map((snap) => snap.docs.map(MonthSummary.fromFirestore).toList());
  }

  @override
  Stream<List<LedgerEntry>> watchMonthEntries(String uid, String monthKey) {
    return watchEntriesInRange(
      uid,
      startDateKey: '$monthKey-01',
      endDateKey: '$monthKey-31',
    );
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
        .map((snap) => snap.docs.map(LedgerEntry.fromFirestore).toList());
  }

  @override
  Future<LedgerEntry?> getEntryById(String uid, String entryId) async {
    final doc = await _entriesCol(uid).doc(entryId).get();
    if (!doc.exists) return null;
    return LedgerEntry.fromFirestore(doc);
  }

  @override
  LedgerEntry addEntry(String uid, LedgerEntry entry) {
    _assertDateAllowed(uid, entry.date);
    final docRef = entry.id.isEmpty
        ? _entriesCol(uid).doc()
        : _entriesCol(uid).doc(entry.id);
    final saved = entry.copyWith(
      id: docRef.id,
      description: _sanitizeText(entry.description, 200),
    );
    final deltas = LedgerCalculator.monthSummaryDelta(next: saved);

    final batch = _firestore.batch();
    batch.set(docRef, saved.toFirestore());
    for (final delta in deltas.values) {
      batch.set(
        _summariesCol(uid).doc(delta.monthKey),
        delta.toFirestoreIncrementPayload(),
        SetOptions(merge: true),
      );
    }
    _commitOffline(batch);
    return saved;
  }

  @override
  void updateEntry(
    String uid, {
    required LedgerEntry previous,
    required LedgerEntry next,
  }) {
    _assertDateAllowed(uid, next.date);
    final updated = next.copyWith(
      id: previous.id,
      description: _sanitizeText(next.description, 200),
    );
    final docRef = _entriesCol(uid).doc(previous.id);
    final deltas = LedgerCalculator.monthSummaryDelta(
      previous: previous,
      next: updated,
    );

    final batch = _firestore.batch();
    batch.set(docRef, updated.toFirestore());
    for (final delta in deltas.values) {
      batch.set(
        _summariesCol(uid).doc(delta.monthKey),
        delta.toFirestoreIncrementPayload(),
        SetOptions(merge: true),
      );
    }
    _commitOffline(batch);
  }

  @override
  void deleteEntry(String uid, LedgerEntry entry) {
    final docRef = _entriesCol(uid).doc(entry.id);
    final deltas = LedgerCalculator.monthSummaryDelta(previous: entry);

    final batch = _firestore.batch();
    batch.delete(docRef);
    for (final delta in deltas.values) {
      batch.set(
        _summariesCol(uid).doc(delta.monthKey),
        delta.toFirestoreIncrementPayload(),
        SetOptions(merge: true),
      );
    }
    _commitOffline(batch);
  }

  @override
  Future<List<MonthSummary>> rebuildMonthSummaries(String uid) async {
    final entrySnap = await _entriesCol(uid).get();
    final entries = entrySnap.docs.map(LedgerEntry.fromFirestore).toList();
    final rebuilt = LedgerCalculator.rebuildMonthSummaries(entries);

    final existingSummaries = await _summariesCol(uid).get();
    final rebuiltKeys = rebuilt.map((s) => s.monthKey).toSet();

    final batch = _firestore.batch();
    for (final doc in existingSummaries.docs) {
      if (!rebuiltKeys.contains(doc.id)) {
        batch.delete(doc.reference);
      }
    }
    for (final summary in rebuilt) {
      batch.set(_summariesCol(uid).doc(summary.monthKey), summary.toFirestore());
    }
    _commitOffline(batch);
    return rebuilt;
  }

  @override
  Future<void> seedDemoLedger(String uid) async {
    final existingSummaries = await _summariesCol(uid).get();
    final demoEntries = DemoSeedData.initialEntries();
    final demoSummaries = LedgerCalculator.rebuildMonthSummaries(demoEntries);
    final demoMonthKeys = demoSummaries.map((s) => s.monthKey).toSet();
    if (DemoSeedData.profile.openingDate.isNotEmpty) {
      _openingDateByUid[uid] = DemoSeedData.profile.openingDate;
    }

    final batch = _firestore.batch();
    batch.set(
      _userDoc(uid),
      {
        ...DemoSeedData.profile.toFirestore(),
        'createdAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    for (final entry in demoEntries) {
      batch.set(_entriesCol(uid).doc(entry.id), entry.toFirestore());
    }
    for (final doc in existingSummaries.docs) {
      if (!demoMonthKeys.contains(doc.id)) {
        batch.delete(doc.reference);
      }
    }
    for (final summary in demoSummaries) {
      batch.set(_summariesCol(uid).doc(summary.monthKey), summary.toFirestore());
    }
    _commitOffline(batch);
  }

  @override
  Future<void> deleteAllUserData(String uid) async {
    final userRef = _userDoc(uid);
    final toDelete = <DocumentReference<Map<String, dynamic>>>[];

    final entriesSnap = await _entriesCol(uid).get();
    for (final doc in entriesSnap.docs) {
      toDelete.add(doc.reference);
    }

    final summariesSnap = await _summariesCol(uid).get();
    for (final doc in summariesSnap.docs) {
      toDelete.add(doc.reference);
    }

    final peopleSnap = await userRef.collection('people').get();
    for (final personDoc in peopleSnap.docs) {
      final txnsSnap = await personDoc.reference.collection('txns').get();
      for (final txnDoc in txnsSnap.docs) {
        toDelete.add(txnDoc.reference);
      }
      toDelete.add(personDoc.reference);
    }

    final recSnap = await userRef.collection('reconciliations').get();
    for (final doc in recSnap.docs) {
      toDelete.add(doc.reference);
    }

    final listItemsSnap = await userRef.collection('listItems').get();
    for (final doc in listItemsSnap.docs) {
      toDelete.add(doc.reference);
    }

    for (var i = 0; i < toDelete.length; i += _deleteBatchLimit) {
      final end = (i + _deleteBatchLimit).clamp(0, toDelete.length);
      final batch = _firestore.batch();
      for (var j = i; j < end; j++) {
        batch.delete(toDelete[j]);
      }
      await batch.commit();
    }

    final userBatch = _firestore.batch();
    userBatch.delete(userRef);
    await userBatch.commit();
    _openingDateByUid.remove(uid);
  }
}

class _UserLedgerStore {
  _UserLedgerStore({
    this.profile,
    Map<String, MonthSummary>? summaries,
    List<LedgerEntry>? entries,
  }) : summaries = Map<String, MonthSummary>.from(summaries ?? const {}),
       entries = List<LedgerEntry>.from(entries ?? const []);

  UserLedgerProfile? profile;
  final Map<String, MonthSummary> summaries;
  final List<LedgerEntry> entries;

  final profileController = StreamController<UserLedgerProfile?>.broadcast();
  final summaryController = StreamController<List<MonthSummary>>.broadcast();
  final entriesController = StreamController<List<LedgerEntry>>.broadcast();

  List<MonthSummary> sortedSummaries() {
    final list = summaries.values.toList()
      ..sort((a, b) => a.monthKey.compareTo(b.monthKey));
    return List.unmodifiable(list);
  }

  void emitProfile() {
    if (!profileController.isClosed) {
      profileController.add(profile);
    }
  }

  void emitLedger() {
    if (!summaryController.isClosed) {
      summaryController.add(sortedSummaries());
    }
    if (!entriesController.isClosed) {
      entriesController.add(List.unmodifiable(entries));
    }
  }

  void dispose() {
    profileController.close();
    summaryController.close();
    entriesController.close();
  }
}

/// Reactive in-memory repository partitioned strictly per `uid`, used for
/// tests and debug demo preview mode.
class InMemoryLedgerRepository implements LedgerRepository {
  InMemoryLedgerRepository({
    String seedUid = 'demo-rafi',
    UserLedgerProfile? profile,
    bool omitProfile = false,
    List<MonthSummary>? summaries,
    List<LedgerEntry>? entries,
  }) {
    final seededSummaries = {
      for (final s in (summaries ?? DemoSeedData.initialMonthSummaries()))
        s.monthKey: s,
    };
    _stores[seedUid] = _UserLedgerStore(
      profile: omitProfile ? null : (profile ?? DemoSeedData.profile),
      summaries: seededSummaries,
      entries: entries ?? DemoSeedData.initialEntries(),
    );
  }

  final Map<String, _UserLedgerStore> _stores = {};
  int _nextId = 1;

  _UserLedgerStore _storeFor(String uid) {
    return _stores.putIfAbsent(uid, _UserLedgerStore.new);
  }

  void _applyDeltas(_UserLedgerStore store, Map<String, MonthSummaryDelta> deltas) {
    for (final delta in deltas.values) {
      final current =
          store.summaries[delta.monthKey] ?? MonthSummary(monthKey: delta.monthKey);
      final updated = current.applyDelta(delta);
      if (updated.entryCount <= 0 &&
          updated.totalJomaPaisa == 0 &&
          updated.totalKhorochPaisa == 0) {
        store.summaries.remove(delta.monthKey);
      } else {
        store.summaries[delta.monthKey] = updated;
      }
    }
  }

  @override
  Stream<UserLedgerProfile?> watchProfile(String uid) async* {
    final store = _storeFor(uid);
    yield store.profile;
    yield* store.profileController.stream;
  }

  @override
  void saveProfile(String uid, UserLedgerProfile profile) {
    final store = _storeFor(uid);
    store.profile = profile.copyWith(
      displayName: _sanitizeText(profile.displayName, 120),
    );
    store.emitProfile();
  }

  @override
  void updateOpeningBalances(
    String uid, {
    required int cashPaisa,
    required int bkashPaisa,
    required int cardPaisa,
  }) {
    final store = _storeFor(uid);
    final current = store.profile ?? const UserLedgerProfile();
    store.profile = current.copyWith(
      openingCashPaisa: cashPaisa,
      openingBkashPaisa: bkashPaisa,
      openingCardPaisa: cardPaisa,
    );
    store.emitProfile();
  }

  @override
  Future<String?> getEarliestEntryDate(String uid) async {
    final store = _storeFor(uid);
    String? earliest;
    for (final e in store.entries) {
      if (e.date.isEmpty) continue;
      if (earliest == null || e.date.compareTo(earliest) < 0) {
        earliest = e.date;
      }
    }
    return earliest;
  }

  @override
  Future<void> updateOpeningDate(String uid, String newOpeningDate) async {
    final earliest = await getEarliestEntryDate(uid);
    if (earliest != null && newOpeningDate.compareTo(earliest) > 0) {
      throw const OpeningDateViolationException(
        'opening-date-after-earliest-entry',
      );
    }
    final store = _storeFor(uid);
    final current = store.profile ?? const UserLedgerProfile();
    store.profile = current.copyWith(openingDate: newOpeningDate);
    store.emitProfile();
  }

  @override
  Stream<List<MonthSummary>> watchMonthSummaries(String uid) async* {
    final store = _storeFor(uid);
    yield store.sortedSummaries();
    yield* store.summaryController.stream;
  }

  @override
  Stream<List<LedgerEntry>> watchMonthEntries(
    String uid,
    String monthKey,
  ) {
    return watchEntriesInRange(
      uid,
      startDateKey: '$monthKey-01',
      endDateKey: '$monthKey-31',
    );
  }

  @override
  Stream<List<LedgerEntry>> watchEntriesInRange(
    String uid, {
    required String startDateKey,
    required String endDateKey,
  }) async* {
    final store = _storeFor(uid);
    List<LedgerEntry> filter(List<LedgerEntry> list) => list
        .where(
          (e) =>
              e.date.compareTo(startDateKey) >= 0 &&
              e.date.compareTo(endDateKey) <= 0,
        )
        .toList();

    yield filter(store.entries);
    yield* store.entriesController.stream.map(filter);
  }

  /// Synchronous lookup used by [InMemoryBakiRepository] when editing or
  /// deleting a Baki transaction linked to a ledger entry.
  LedgerEntry? findEntrySync(String uid, String entryId) {
    final store = _storeFor(uid);
    for (final e in store.entries) {
      if (e.id == entryId) return e;
    }
    return null;
  }

  @override
  Future<LedgerEntry?> getEntryById(String uid, String entryId) async {
    return findEntrySync(uid, entryId);
  }

  @override
  LedgerEntry addEntry(String uid, LedgerEntry entry) {
    final store = _storeFor(uid);
    final openingDate = store.profile?.openingDate ?? '';
    if (openingDate.isNotEmpty && entry.date.compareTo(openingDate) < 0) {
      throw const OpeningDateViolationException('entry-before-opening-date');
    }
    final id = entry.id.isEmpty ? 'mem-entry-${_nextId++}' : entry.id;
    final saved = entry.copyWith(
      id: id,
      description: _sanitizeText(entry.description, 200),
    );
    store.entries.removeWhere((e) => e.id == id);
    store.entries.add(saved);
    _applyDeltas(store, LedgerCalculator.monthSummaryDelta(next: saved));
    store.emitLedger();
    return saved;
  }

  @override
  void updateEntry(
    String uid, {
    required LedgerEntry previous,
    required LedgerEntry next,
  }) {
    final store = _storeFor(uid);
    final openingDate = store.profile?.openingDate ?? '';
    if (openingDate.isNotEmpty && next.date.compareTo(openingDate) < 0) {
      throw const OpeningDateViolationException('entry-before-opening-date');
    }
    final updated = next.copyWith(
      id: previous.id,
      description: _sanitizeText(next.description, 200),
    );
    final idx = store.entries.indexWhere((e) => e.id == previous.id);
    if (idx == -1) {
      store.entries.add(updated);
    } else {
      store.entries[idx] = updated;
    }
    _applyDeltas(
      store,
      LedgerCalculator.monthSummaryDelta(previous: previous, next: updated),
    );
    store.emitLedger();
  }

  @override
  void deleteEntry(String uid, LedgerEntry entry) {
    final store = _storeFor(uid);
    final existed = store.entries.any((e) => e.id == entry.id);
    if (!existed) return;
    store.entries.removeWhere((e) => e.id == entry.id);
    _applyDeltas(store, LedgerCalculator.monthSummaryDelta(previous: entry));
    store.emitLedger();
  }

  @override
  Future<List<MonthSummary>> rebuildMonthSummaries(String uid) async {
    final store = _storeFor(uid);
    final rebuilt = LedgerCalculator.rebuildMonthSummaries(store.entries);
    store.summaries
      ..clear()
      ..addEntries(rebuilt.map((s) => MapEntry(s.monthKey, s)));
    store.emitLedger();
    return rebuilt;
  }

  @override
  Future<void> seedDemoLedger(String uid) async {
    final store = _storeFor(uid);
    store.profile = DemoSeedData.profile;
    store.entries
      ..clear()
      ..addAll(DemoSeedData.initialEntries());
    store.emitProfile();
    await rebuildMonthSummaries(uid);
  }

  @override
  Future<void> deleteAllUserData(String uid) async {
    final store = _stores[uid];
    if (store == null) return;
    store.profile = null;
    store.entries.clear();
    store.summaries.clear();
    store.emitProfile();
    store.emitLedger();
  }

  void dispose() {
    for (final store in _stores.values) {
      store.dispose();
    }
    _stores.clear();
  }
}
