import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../ledger/data/ledger_repository.dart' show WriteErrorCallback;
import '../domain/milan_models.dart';

abstract interface class MilanRepository {
  Stream<ReconciliationRecord?> watchReconciliation(
    String uid,
    String dateKey,
  );

  /// Streams all reconciliations in [monthKey] via a single date-range query.
  Stream<List<ReconciliationRecord>> watchMonthReconciliations(
    String uid,
    String monthKey,
  );

  /// Streams reconciliations within `[startDateKey, endDateKey]` inclusive
  /// (used for computing the consecutive seal streak).
  Stream<List<ReconciliationRecord>> watchReconciliationsInRange(
    String uid, {
    required String startDateKey,
    required String endDateKey,
  });

  /// Persists a reconciliation record in a WriteBatch without awaiting commit.
  void saveReconciliation(String uid, ReconciliationRecord record);

  /// Clears in-memory reconciliations for [uid] on account deletion.
  Future<void> clearUserReconciliations(String uid);
}

class FirestoreMilanRepository implements MilanRepository {
  FirestoreMilanRepository({
    FirebaseFirestore? firestore,
    this.onWriteError,
  }) : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;
  final WriteErrorCallback? onWriteError;

  CollectionReference<Map<String, dynamic>> _col(String uid) =>
      _firestore.collection('users').doc(uid).collection('reconciliations');

  DocumentReference<Map<String, dynamic>> _doc(String uid, String dateKey) =>
      _col(uid).doc(dateKey);

  @override
  Stream<ReconciliationRecord?> watchReconciliation(
    String uid,
    String dateKey,
  ) {
    return _doc(uid, dateKey).snapshots().map((snap) {
      if (!snap.exists) return null;
      return ReconciliationRecord.fromFirestore(snap);
    });
  }

  @override
  Stream<List<ReconciliationRecord>> watchMonthReconciliations(
    String uid,
    String monthKey,
  ) {
    return watchReconciliationsInRange(
      uid,
      startDateKey: '$monthKey-01',
      endDateKey: '$monthKey-31',
    );
  }

  @override
  Stream<List<ReconciliationRecord>> watchReconciliationsInRange(
    String uid, {
    required String startDateKey,
    required String endDateKey,
  }) {
    return _col(uid)
        .where('date', isGreaterThanOrEqualTo: startDateKey)
        .where('date', isLessThanOrEqualTo: endDateKey)
        .snapshots()
        .map((snap) => snap.docs.map(ReconciliationRecord.fromFirestore).toList());
  }

  @override
  void saveReconciliation(String uid, ReconciliationRecord record) {
    final batch = _firestore.batch();
    batch.set(_doc(uid, record.date), record.toFirestore());
    unawaited(
      batch.commit().catchError((Object error, StackTrace _) {
        onWriteError?.call(error);
      }),
    );
  }

  @override
  Future<void> clearUserReconciliations(String uid) async {
    // Handled centrally by FirestoreLedgerRepository.deleteAllUserData.
  }
}

class _UserMilanStore {
  _UserMilanStore([Map<String, ReconciliationRecord>? initial])
    : records = Map<String, ReconciliationRecord>.from(initial ?? const {});

  final Map<String, ReconciliationRecord> records;
  final controllers = <String, StreamController<ReconciliationRecord?>>{};
  final allController = StreamController<List<ReconciliationRecord>>.broadcast();

  void emitAll() {
    if (!allController.isClosed) {
      allController.add(List.unmodifiable(records.values));
    }
  }

  void dispose() {
    allController.close();
    for (final c in controllers.values) {
      c.close();
    }
  }
}

/// Per-uid isolated in-memory Milan repository.
class InMemoryMilanRepository implements MilanRepository {
  InMemoryMilanRepository({
    String seedUid = 'demo-rafi',
    Map<String, ReconciliationRecord>? initialRecords,
  }) {
    if (initialRecords != null && initialRecords.isNotEmpty) {
      _stores[seedUid] = _UserMilanStore(initialRecords);
    }
  }

  final Map<String, _UserMilanStore> _stores = {};

  _UserMilanStore _storeFor(String uid) {
    return _stores.putIfAbsent(uid, _UserMilanStore.new);
  }

  @override
  Stream<ReconciliationRecord?> watchReconciliation(
    String uid,
    String dateKey,
  ) async* {
    final store = _storeFor(uid);
    final controller = store.controllers.putIfAbsent(
      dateKey,
      () => StreamController<ReconciliationRecord?>.broadcast(),
    );
    yield store.records[dateKey];
    yield* controller.stream;
  }

  @override
  Stream<List<ReconciliationRecord>> watchMonthReconciliations(
    String uid,
    String monthKey,
  ) {
    return watchReconciliationsInRange(
      uid,
      startDateKey: '$monthKey-01',
      endDateKey: '$monthKey-31',
    );
  }

  @override
  Stream<List<ReconciliationRecord>> watchReconciliationsInRange(
    String uid, {
    required String startDateKey,
    required String endDateKey,
  }) async* {
    final store = _storeFor(uid);
    List<ReconciliationRecord> filter(Iterable<ReconciliationRecord> list) =>
        list
            .where(
              (r) =>
                  r.date.compareTo(startDateKey) >= 0 &&
                  r.date.compareTo(endDateKey) <= 0,
            )
            .toList();

    yield filter(store.records.values);
    yield* store.allController.stream.map(filter);
  }

  @override
  void saveReconciliation(String uid, ReconciliationRecord record) {
    final store = _storeFor(uid);
    store.records[record.date] = record;
    final controller = store.controllers[record.date];
    if (controller != null && !controller.isClosed) {
      controller.add(record);
    }
    store.emitAll();
  }

  @override
  Future<void> clearUserReconciliations(String uid) async {
    final store = _stores[uid];
    if (store == null) return;
    final keys = store.records.keys.toList();
    store.records.clear();
    for (final key in keys) {
      final controller = store.controllers[key];
      if (controller != null && !controller.isClosed) {
        controller.add(null);
      }
    }
    store.emitAll();
  }

  void dispose() {
    for (final store in _stores.values) {
      store.dispose();
    }
    _stores.clear();
  }
}
