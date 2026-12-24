import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/data/demo_seed_data.dart';
import '../../../core/utils/app_clock.dart';
import '../../../core/utils/date_key.dart';
import '../../ledger/data/ledger_repository.dart' show WriteErrorCallback;
import '../domain/baki_models.dart';

abstract interface class BakiRepository {
  Stream<List<BakiPerson>> watchPeople(String uid);
  Stream<List<BakiTxn>> watchPersonTxns(String uid, String personId);

  /// Creates a new person and their initial transaction in one atomic batch.
  /// Keeps [note] optional while guaranteeing a non-empty `txn.description`
  /// via [defaultTxnDescription] to satisfy `firestore.rules`.
  /// Never awaits `batch.commit()`.
  void addPersonWithTxn({
    required String uid,
    required String name,
    required String phone,
    required String note,
    String? defaultTxnDescription,
    required int amountPaisa,
    required BakiDirection direction,
    required String dateKey,
    DateTime? now,
  });

  /// Records a new transaction or repayment on an existing person and updates
  /// `netBalancePaisa` atomically via `FieldValue.increment`. Never awaits commit.
  void addTxnToPerson({
    required String uid,
    required BakiPerson person,
    required int amountPaisa,
    required int deltaPaisa,
    required BakiTxnKind kind,
    required String description,
    required String dateKey,
    DateTime? now,
  });

  /// Updates an existing transaction and atomically adjusts `netBalancePaisa`
  /// via `FieldValue.increment(newDelta - oldDelta)` in one WriteBatch.
  /// Never awaits `batch.commit()`.
  void updateTxn({
    required String uid,
    required BakiPerson person,
    required BakiTxn previous,
    required int newAmountPaisa,
    required String newDescription,
    BakiTxnKind? newKind,
    String? newDateKey,
  });

  /// Deletes a single transaction and atomically reverses its effect on
  /// `netBalancePaisa` via `FieldValue.increment(-txn.deltaPaisa)` in one
  /// WriteBatch. Never awaits `batch.commit()`.
  void deleteTxn({
    required String uid,
    required BakiPerson person,
    required BakiTxn txn,
  });

  /// Updates a person's metadata (`name`, `phone`, `note`). Never awaits commit.
  void updatePerson({
    required String uid,
    required BakiPerson person,
    required String name,
    required String phone,
    required String note,
  });

  /// Archives a person (`archived: true`), hiding them from active Baki views.
  void archivePerson({required String uid, required String personId});

  /// Deletes a person and all of their transactions. Never awaits batch commit.
  Future<void> deletePerson({required String uid, required String personId});

  /// Seeds the demo Baki people and transactions (section 13.1–13.3).
  Future<void> seedDemoBaki(String uid);

  /// Clears all Baki data for [uid] in memory (Firestore deletion is handled
  /// centrally by `LedgerRepository.deleteAllUserData`).
  Future<void> clearUserBaki(String uid);
}

String _clampText(String raw, int maxLen) {
  final trimmed = raw.trim();
  if (trimmed.length <= maxLen) return trimmed;
  return trimmed.substring(0, maxLen);
}

String _nonEmptyTxnDesc(String raw, BakiTxnKind kind, {String? fallback}) {
  final clamped = _clampText(raw, 200);
  if (clamped.isNotEmpty) return clamped;
  final fb = _clampText(fallback ?? '', 200);
  if (fb.isNotEmpty) return fb;
  return '-';
}

class FirestoreBakiRepository implements BakiRepository {
  FirestoreBakiRepository({
    FirebaseFirestore? firestore,
    this.onWriteError,
    this.clock,
  }) : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;
  final WriteErrorCallback? onWriteError;
  final Clock? clock;

  DateTime _resolveNow(DateTime? explicit, String dateKey) =>
      explicit ?? clock?.call() ?? DateKey.parse(dateKey);

  static const int _deleteBatchLimit = 400;

  CollectionReference<Map<String, dynamic>> _peopleCol(String uid) =>
      _firestore.collection('users').doc(uid).collection('people');

  void _commitOffline(WriteBatch batch) {
    unawaited(
      batch.commit().catchError((Object error, StackTrace _) {
        onWriteError?.call(error);
      }),
    );
  }

  @override
  Stream<List<BakiPerson>> watchPeople(String uid) {
    return _peopleCol(uid)
        .orderBy('lastTxnDate', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(BakiPerson.fromFirestore).toList());
  }

  @override
  Stream<List<BakiTxn>> watchPersonTxns(String uid, String personId) {
    return _peopleCol(uid)
        .doc(personId)
        .collection('txns')
        .orderBy('createdAt')
        .snapshots()
        .map((snap) => snap.docs.map(BakiTxn.fromFirestore).toList());
  }

  @override
  void addPersonWithTxn({
    required String uid,
    required String name,
    required String phone,
    required String note,
    String? defaultTxnDescription,
    required int amountPaisa,
    required BakiDirection direction,
    required String dateKey,
    DateTime? now,
  }) {
    final timestamp = _resolveNow(now, dateKey);
    final personRef = _peopleCol(uid).doc();
    final txnRef = personRef.collection('txns').doc();

    final signed = direction == BakiDirection.pabo ? amountPaisa : -amountPaisa;
    final kind = direction == BakiDirection.pabo
        ? BakiTxnKind.pabo
        : BakiTxnKind.debo;

    final safeNote = _clampText(note, 200);
    final person = BakiPerson(
      id: personRef.id,
      name: _clampText(name, 120),
      phone: _clampText(phone, 40),
      note: safeNote,
      netBalancePaisa: signed,
      firstTxnDate: dateKey,
      lastTxnDate: dateKey,
    );

    final txn = BakiTxn(
      id: txnRef.id,
      amountPaisa: amountPaisa,
      deltaPaisa: signed,
      kind: kind,
      description: _nonEmptyTxnDesc(
        safeNote,
        kind,
        fallback: defaultTxnDescription,
      ),
      date: dateKey,
      createdAt: timestamp,
    );

    final batch = _firestore.batch();
    batch.set(personRef, {
      ...person.toFirestore(),
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(txnRef, txn.toFirestore());
    _commitOffline(batch);
  }

  @override
  void addTxnToPerson({
    required String uid,
    required BakiPerson person,
    required int amountPaisa,
    required int deltaPaisa,
    required BakiTxnKind kind,
    required String description,
    required String dateKey,
    DateTime? now,
  }) {
    final timestamp = _resolveNow(now, dateKey);
    final personRef = _peopleCol(uid).doc(person.id);
    final txnRef = personRef.collection('txns').doc();

    final txn = BakiTxn(
      id: txnRef.id,
      amountPaisa: amountPaisa,
      deltaPaisa: deltaPaisa,
      kind: kind,
      description: _nonEmptyTxnDesc(description, kind),
      date: dateKey,
      createdAt: timestamp,
    );

    final batch = _firestore.batch();
    batch.set(txnRef, txn.toFirestore());
    batch.update(personRef, {
      'netBalancePaisa': FieldValue.increment(deltaPaisa),
      'lastTxnDate': dateKey,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _commitOffline(batch);
  }

  @override
  void updateTxn({
    required String uid,
    required BakiPerson person,
    required BakiTxn previous,
    required int newAmountPaisa,
    required String newDescription,
    BakiTxnKind? newKind,
    String? newDateKey,
  }) {
    if (newAmountPaisa <= 0) return;
    final kind = newKind ?? previous.kind;
    final newDelta = BakiCalculator.signedDeltaForKind(kind, newAmountPaisa);
    final balanceDiff = newDelta - previous.deltaPaisa;

    final updated = BakiTxn(
      id: previous.id,
      amountPaisa: newAmountPaisa,
      deltaPaisa: newDelta,
      kind: kind,
      description: _nonEmptyTxnDesc(
        newDescription,
        kind,
        fallback: previous.description,
      ),
      date: newDateKey ?? previous.date,
      createdAt: previous.createdAt,
    );

    final personRef = _peopleCol(uid).doc(person.id);
    final txnRef = personRef.collection('txns').doc(previous.id);

    final batch = _firestore.batch();
    batch.set(txnRef, updated.toFirestore());
    batch.update(personRef, {
      if (balanceDiff != 0)
        'netBalancePaisa': FieldValue.increment(balanceDiff),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _commitOffline(batch);
  }

  @override
  void deleteTxn({
    required String uid,
    required BakiPerson person,
    required BakiTxn txn,
  }) {
    final personRef = _peopleCol(uid).doc(person.id);
    final txnRef = personRef.collection('txns').doc(txn.id);

    final batch = _firestore.batch();
    batch.delete(txnRef);
    batch.update(personRef, {
      'netBalancePaisa': FieldValue.increment(-txn.deltaPaisa),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _commitOffline(batch);
  }

  @override
  void updatePerson({
    required String uid,
    required BakiPerson person,
    required String name,
    required String phone,
    required String note,
  }) {
    final batch = _firestore.batch();
    batch.update(_peopleCol(uid).doc(person.id), {
      'name': _clampText(name, 120),
      'phone': _clampText(phone, 40),
      'note': _clampText(note, 200),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _commitOffline(batch);
  }

  @override
  void archivePerson({required String uid, required String personId}) {
    final batch = _firestore.batch();
    batch.update(_peopleCol(uid).doc(personId), {
      'archived': true,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _commitOffline(batch);
  }

  @override
  Future<void> deletePerson({
    required String uid,
    required String personId,
  }) async {
    final personRef = _peopleCol(uid).doc(personId);
    final txnsSnap = await personRef.collection('txns').get();
    final refs = [
      for (final doc in txnsSnap.docs) doc.reference,
      personRef,
    ];
    for (var i = 0; i < refs.length; i += _deleteBatchLimit) {
      final end = (i + _deleteBatchLimit).clamp(0, refs.length);
      final batch = _firestore.batch();
      for (var j = i; j < end; j++) {
        batch.delete(refs[j]);
      }
      _commitOffline(batch);
    }
  }

  @override
  Future<void> seedDemoBaki(String uid) async {
    final batch = _firestore.batch();
    final txnsByPerson = DemoSeedData.initialBakiTxns();
    for (final person in DemoSeedData.initialBakiPeople()) {
      final personRef = _peopleCol(uid).doc(person.id);
      batch.set(personRef, {
        ...person.toFirestore(),
        'createdAt': FieldValue.serverTimestamp(),
      });
      for (final txn in txnsByPerson[person.id] ?? const <BakiTxn>[]) {
        batch.set(personRef.collection('txns').doc(txn.id), txn.toFirestore());
      }
    }
    _commitOffline(batch);
  }

  @override
  Future<void> clearUserBaki(String uid) async {
    // Handled centrally by FirestoreLedgerRepository.deleteAllUserData.
  }
}

class _UserBakiStore {
  _UserBakiStore({
    List<BakiPerson>? people,
    Map<String, List<BakiTxn>>? txnsByPerson,
  }) : people = List<BakiPerson>.from(people ?? const []),
       txnsByPerson = {
         for (final entry in (txnsByPerson ?? const <String, List<BakiTxn>>{}).entries)
           entry.key: List<BakiTxn>.from(entry.value),
       };

  final List<BakiPerson> people;
  final Map<String, List<BakiTxn>> txnsByPerson;
  final peopleController = StreamController<List<BakiPerson>>.broadcast();
  final txnControllers = <String, StreamController<List<BakiTxn>>>{};

  void emitPeople() {
    if (!peopleController.isClosed) {
      peopleController.add(List.unmodifiable(people));
    }
  }

  void emitTxns(String personId) {
    final controller = txnControllers[personId];
    if (controller != null && !controller.isClosed) {
      controller.add(List.unmodifiable(txnsByPerson[personId] ?? const []));
    }
  }

  void dispose() {
    peopleController.close();
    for (final c in txnControllers.values) {
      c.close();
    }
  }
}

/// Per-uid isolated in-memory Baki repository.
class InMemoryBakiRepository implements BakiRepository {
  InMemoryBakiRepository({
    String seedUid = 'demo-rafi',
    List<BakiPerson>? people,
    Map<String, List<BakiTxn>>? txnsByPerson,
    this.clock,
  }) {
    _stores[seedUid] = _UserBakiStore(
      people: people ?? DemoSeedData.initialBakiPeople(),
      txnsByPerson: txnsByPerson ?? DemoSeedData.initialBakiTxns(),
    );
  }

  final Clock? clock;
  final Map<String, _UserBakiStore> _stores = {};
  int _nextId = 1;

  DateTime _resolveNow(DateTime? explicit, String dateKey) =>
      explicit ?? clock?.call() ?? DateKey.parse(dateKey);

  _UserBakiStore _storeFor(String uid) {
    return _stores.putIfAbsent(uid, _UserBakiStore.new);
  }

  @override
  Stream<List<BakiPerson>> watchPeople(String uid) async* {
    final store = _storeFor(uid);
    yield List.unmodifiable(store.people);
    yield* store.peopleController.stream;
  }

  @override
  Stream<List<BakiTxn>> watchPersonTxns(String uid, String personId) async* {
    final store = _storeFor(uid);
    final controller = store.txnControllers.putIfAbsent(
      personId,
      () => StreamController<List<BakiTxn>>.broadcast(),
    );
    yield List.unmodifiable(store.txnsByPerson[personId] ?? const []);
    yield* controller.stream;
  }

  @override
  void addPersonWithTxn({
    required String uid,
    required String name,
    required String phone,
    required String note,
    String? defaultTxnDescription,
    required int amountPaisa,
    required BakiDirection direction,
    required String dateKey,
    DateTime? now,
  }) {
    final store = _storeFor(uid);
    final personId = 'mem-person-${_nextId++}';
    final txnId = 'mem-txn-${_nextId++}';
    final signed = direction == BakiDirection.pabo ? amountPaisa : -amountPaisa;
    final kind = direction == BakiDirection.pabo
        ? BakiTxnKind.pabo
        : BakiTxnKind.debo;

    final safeNote = _clampText(note, 200);
    final person = BakiPerson(
      id: personId,
      name: _clampText(name, 120),
      phone: _clampText(phone, 40),
      note: safeNote,
      netBalancePaisa: signed,
      firstTxnDate: dateKey,
      lastTxnDate: dateKey,
    );
    final txn = BakiTxn(
      id: txnId,
      amountPaisa: amountPaisa,
      deltaPaisa: signed,
      kind: kind,
      description: _nonEmptyTxnDesc(
        safeNote,
        kind,
        fallback: defaultTxnDescription,
      ),
      date: dateKey,
      createdAt: _resolveNow(now, dateKey),
    );

    store.people.insert(0, person);
    store.txnsByPerson[personId] = [txn];
    store.emitPeople();
    store.emitTxns(personId);
  }

  @override
  void addTxnToPerson({
    required String uid,
    required BakiPerson person,
    required int amountPaisa,
    required int deltaPaisa,
    required BakiTxnKind kind,
    required String description,
    required String dateKey,
    DateTime? now,
  }) {
    final store = _storeFor(uid);
    final idx = store.people.indexWhere((p) => p.id == person.id);
    if (idx == -1) return;

    final txn = BakiTxn(
      id: 'mem-txn-${_nextId++}',
      amountPaisa: amountPaisa,
      deltaPaisa: deltaPaisa,
      kind: kind,
      description: _nonEmptyTxnDesc(description, kind),
      date: dateKey,
      createdAt: _resolveNow(now, dateKey),
    );

    final updated = store.people[idx].copyWith(
      netBalancePaisa: store.people[idx].netBalancePaisa + deltaPaisa,
      lastTxnDate: dateKey,
    );
    store.people[idx] = updated;
    store.txnsByPerson.putIfAbsent(person.id, () => []).add(txn);

    store.emitPeople();
    store.emitTxns(person.id);
  }

  @override
  void updateTxn({
    required String uid,
    required BakiPerson person,
    required BakiTxn previous,
    required int newAmountPaisa,
    required String newDescription,
    BakiTxnKind? newKind,
    String? newDateKey,
  }) {
    if (newAmountPaisa <= 0) return;
    final store = _storeFor(uid);
    final personIdx = store.people.indexWhere((p) => p.id == person.id);
    if (personIdx == -1) return;
    final txns = store.txnsByPerson[person.id];
    if (txns == null) return;
    final txnIdx = txns.indexWhere((t) => t.id == previous.id);
    if (txnIdx == -1) return;

    final kind = newKind ?? previous.kind;
    final newDelta = BakiCalculator.signedDeltaForKind(kind, newAmountPaisa);
    final balanceDiff = newDelta - previous.deltaPaisa;

    txns[txnIdx] = BakiTxn(
      id: previous.id,
      amountPaisa: newAmountPaisa,
      deltaPaisa: newDelta,
      kind: kind,
      description: _nonEmptyTxnDesc(
        newDescription,
        kind,
        fallback: previous.description,
      ),
      date: newDateKey ?? previous.date,
      createdAt: previous.createdAt,
    );
    store.people[personIdx] = store.people[personIdx].copyWith(
      netBalancePaisa: store.people[personIdx].netBalancePaisa + balanceDiff,
    );
    store.emitPeople();
    store.emitTxns(person.id);
  }

  @override
  void deleteTxn({
    required String uid,
    required BakiPerson person,
    required BakiTxn txn,
  }) {
    final store = _storeFor(uid);
    final personIdx = store.people.indexWhere((p) => p.id == person.id);
    if (personIdx == -1) return;
    final txns = store.txnsByPerson[person.id];
    if (txns == null) return;
    final beforeLen = txns.length;
    txns.removeWhere((t) => t.id == txn.id);
    if (txns.length == beforeLen) return;

    store.people[personIdx] = store.people[personIdx].copyWith(
      netBalancePaisa: store.people[personIdx].netBalancePaisa - txn.deltaPaisa,
    );
    store.emitPeople();
    store.emitTxns(person.id);
  }

  @override
  void updatePerson({
    required String uid,
    required BakiPerson person,
    required String name,
    required String phone,
    required String note,
  }) {
    final store = _storeFor(uid);
    final idx = store.people.indexWhere((p) => p.id == person.id);
    if (idx == -1) return;
    store.people[idx] = store.people[idx].copyWith(
      name: _clampText(name, 120),
      phone: _clampText(phone, 40),
      note: _clampText(note, 200),
    );
    store.emitPeople();
  }

  @override
  void archivePerson({required String uid, required String personId}) {
    final store = _storeFor(uid);
    final idx = store.people.indexWhere((p) => p.id == personId);
    if (idx == -1) return;
    store.people[idx] = store.people[idx].copyWith(archived: true);
    store.emitPeople();
  }

  @override
  Future<void> deletePerson({
    required String uid,
    required String personId,
  }) async {
    final store = _storeFor(uid);
    store.people.removeWhere((p) => p.id == personId);
    store.txnsByPerson.remove(personId);
    store.emitPeople();
    store.emitTxns(personId);
  }

  @override
  Future<void> seedDemoBaki(String uid) async {
    final store = _storeFor(uid);
    store.people
      ..clear()
      ..addAll(DemoSeedData.initialBakiPeople());
    store.txnsByPerson
      ..clear()
      ..addAll({
        for (final entry in DemoSeedData.initialBakiTxns().entries)
          entry.key: List<BakiTxn>.from(entry.value),
      });
    store.emitPeople();
    for (final p in store.people) {
      store.emitTxns(p.id);
    }
  }

  @override
  Future<void> clearUserBaki(String uid) async {
    final store = _stores[uid];
    if (store == null) return;
    final ids = store.people.map((p) => p.id).toList();
    store.people.clear();
    store.txnsByPerson.clear();
    store.emitPeople();
    for (final id in ids) {
      store.emitTxns(id);
    }
  }

  void dispose() {
    for (final store in _stores.values) {
      store.dispose();
    }
    _stores.clear();
  }
}
