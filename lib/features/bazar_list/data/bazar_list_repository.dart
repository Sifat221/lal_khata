import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/utils/app_clock.dart';
import '../../ledger/data/ledger_repository.dart' show WriteErrorCallback;
import '../domain/bazar_list_models.dart';

abstract interface class BazarListRepository {
  Stream<List<BazarListItem>> watchItems(String uid);

  /// Adds an item to `users/{uid}/listItems` in a non-awaited WriteBatch.
  BazarListItem addItem(
    String uid, {
    required String name,
    int? estimatePaisa,
    DateTime? now,
  });

  /// Toggles `checked` on `users/{uid}/listItems/{itemId}` (non-awaited).
  void toggleChecked(
    String uid, {
    required String itemId,
    required bool checked,
  });

  /// Deletes a single item (non-awaited).
  void deleteItem(String uid, String itemId);

  /// Deletes multiple items in chunks of <=400 (non-awaited; used after saving
  /// checked items to the ledger).
  void deleteItems(String uid, List<String> itemIds);

  /// Clears in-memory items for [uid] on account deletion.
  Future<void> clearUserItems(String uid);
}

String _clampItemName(String raw) {
  final trimmed = raw.trim();
  if (trimmed.length <= 80) return trimmed;
  return trimmed.substring(0, 80);
}

int? _sanitizeEstimate(int? estimatePaisa) {
  if (estimatePaisa == null || estimatePaisa < 0) return null;
  if (estimatePaisa > 100000000000) return 100000000000;
  return estimatePaisa;
}

class FirestoreBazarListRepository implements BazarListRepository {
  FirestoreBazarListRepository({
    FirebaseFirestore? firestore,
    this.onWriteError,
    this.clock,
  }) : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;
  final WriteErrorCallback? onWriteError;
  final Clock? clock;

  DateTime _resolveNow(DateTime? explicit) =>
      explicit ??
      clock?.call() ??
      resolveClockNow(isDebugMode: false, fakeTodayOverride: '');

  static const int _batchLimit = 400;

  CollectionReference<Map<String, dynamic>> _col(String uid) =>
      _firestore.collection('users').doc(uid).collection('listItems');

  void _commitOffline(WriteBatch batch) {
    unawaited(
      batch.commit().catchError((Object error, StackTrace _) {
        onWriteError?.call(error);
      }),
    );
  }

  @override
  Stream<List<BazarListItem>> watchItems(String uid) {
    return _col(uid)
        .orderBy('createdAt')
        .snapshots()
        .map((snap) => snap.docs.map(BazarListItem.fromFirestore).toList());
  }

  @override
  BazarListItem addItem(
    String uid, {
    required String name,
    int? estimatePaisa,
    DateTime? now,
  }) {
    final docRef = _col(uid).doc();
    final item = BazarListItem(
      id: docRef.id,
      name: _clampItemName(name),
      estimatePaisa: _sanitizeEstimate(estimatePaisa),
      checked: false,
      createdAt: _resolveNow(now),
    );
    final batch = _firestore.batch();
    batch.set(docRef, item.toFirestore());
    _commitOffline(batch);
    return item;
  }

  @override
  void toggleChecked(
    String uid, {
    required String itemId,
    required bool checked,
  }) {
    final batch = _firestore.batch();
    batch.update(_col(uid).doc(itemId), {'checked': checked});
    _commitOffline(batch);
  }

  @override
  void deleteItem(String uid, String itemId) {
    final batch = _firestore.batch();
    batch.delete(_col(uid).doc(itemId));
    _commitOffline(batch);
  }

  @override
  void deleteItems(String uid, List<String> itemIds) {
    if (itemIds.isEmpty) return;
    for (var i = 0; i < itemIds.length; i += _batchLimit) {
      final end = (i + _batchLimit).clamp(0, itemIds.length);
      final batch = _firestore.batch();
      for (var j = i; j < end; j++) {
        batch.delete(_col(uid).doc(itemIds[j]));
      }
      _commitOffline(batch);
    }
  }

  @override
  Future<void> clearUserItems(String uid) async {
    // Handled centrally by FirestoreLedgerRepository.deleteAllUserData.
  }
}

class _UserBazarStore {
  _UserBazarStore([List<BazarListItem>? initial])
    : items = List<BazarListItem>.from(initial ?? const []);

  final List<BazarListItem> items;
  final controller = StreamController<List<BazarListItem>>.broadcast();

  void emit() {
    if (!controller.isClosed) {
      controller.add(List.unmodifiable(items));
    }
  }

  void dispose() {
    controller.close();
  }
}

/// Per-uid isolated in-memory Bazar List repository.
class InMemoryBazarListRepository implements BazarListRepository {
  InMemoryBazarListRepository({
    String seedUid = 'demo-rafi',
    List<BazarListItem>? initialItems,
    this.clock,
  }) {
    if (initialItems != null && initialItems.isNotEmpty) {
      _stores[seedUid] = _UserBazarStore(initialItems);
    }
  }

  final Clock? clock;
  final Map<String, _UserBazarStore> _stores = {};
  int _nextId = 1;

  DateTime _resolveNow(DateTime? explicit) =>
      explicit ??
      clock?.call() ??
      resolveClockNow(isDebugMode: false, fakeTodayOverride: '');

  _UserBazarStore _storeFor(String uid) =>
      _stores.putIfAbsent(uid, _UserBazarStore.new);

  @override
  Stream<List<BazarListItem>> watchItems(String uid) async* {
    final store = _storeFor(uid);
    yield List.unmodifiable(store.items);
    yield* store.controller.stream;
  }

  @override
  BazarListItem addItem(
    String uid, {
    required String name,
    int? estimatePaisa,
    DateTime? now,
  }) {
    final store = _storeFor(uid);
    final item = BazarListItem(
      id: 'mem-list-${_nextId++}',
      name: _clampItemName(name),
      estimatePaisa: _sanitizeEstimate(estimatePaisa),
      checked: false,
      createdAt: _resolveNow(now),
    );
    store.items.add(item);
    store.emit();
    return item;
  }

  @override
  void toggleChecked(
    String uid, {
    required String itemId,
    required bool checked,
  }) {
    final store = _storeFor(uid);
    final idx = store.items.indexWhere((item) => item.id == itemId);
    if (idx == -1) return;
    store.items[idx] = store.items[idx].copyWith(checked: checked);
    store.emit();
  }

  @override
  void deleteItem(String uid, String itemId) {
    final store = _storeFor(uid);
    store.items.removeWhere((item) => item.id == itemId);
    store.emit();
  }

  @override
  void deleteItems(String uid, List<String> itemIds) {
    if (itemIds.isEmpty) return;
    final store = _storeFor(uid);
    final toRemove = itemIds.toSet();
    store.items.removeWhere((item) => toRemove.contains(item.id));
    store.emit();
  }

  @override
  Future<void> clearUserItems(String uid) async {
    final store = _stores[uid];
    if (store == null) return;
    store.items.clear();
    store.emit();
  }

  void dispose() {
    for (final store in _stores.values) {
      store.dispose();
    }
    _stores.clear();
  }
}
