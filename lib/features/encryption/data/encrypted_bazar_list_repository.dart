import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/crypto/khata_crypto.dart';
import '../../../core/utils/app_clock.dart';
import '../../bazar_list/data/bazar_list_repository.dart';
import '../../bazar_list/domain/bazar_list_models.dart';
import '../../ledger/data/ledger_repository.dart' show WriteErrorCallback;
import 'encrypted_codecs.dart';

String _clampBazarName(String raw) {
  final trimmed = raw.trim();
  if (trimmed.length <= 80) return trimmed;
  return trimmed.substring(0, 80);
}

int? _sanitizeBazarEstimate(int? estimatePaisa) {
  if (estimatePaisa == null || estimatePaisa < 0) return null;
  if (estimatePaisa > 100000000000) return 100000000000;
  return estimatePaisa;
}

/// Encrypted Firestore [BazarListRepository] (Schema v2): stores all item names,
/// estimated prices, and checked flags inside AES-256-GCM ciphertext (`ct`).
class EncryptedFirestoreBazarListRepository implements BazarListRepository {
  EncryptedFirestoreBazarListRepository({
    FirebaseFirestore? firestore,
    required this.crypto,
    required this.dek,
    this.clock,
    this.onWriteError,
  }) : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;
  final KhataCryptoService crypto;
  final KhataDek dek;
  final Clock? clock;
  final WriteErrorCallback? onWriteError;

  static const int _batchLimit = 400;
  final Map<String, BazarListItem> _cache = {};
  final List<Future<void>> _inFlightCommits = [];
  Future<void> _writeQueue = Future<void>.value();

  DateTime _now([DateTime? explicit]) =>
      explicit ??
      clock?.call() ??
      resolveClockNow(isDebugMode: false, fakeTodayOverride: '');

  CollectionReference<Map<String, dynamic>> _col(String uid) =>
      _firestore.collection('users').doc(uid).collection('listItems');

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

  Future<void> flushPendingWrites() async {
    await _writeQueue;
    if (_inFlightCommits.isNotEmpty) {
      await Future.wait(List<Future<void>>.of(_inFlightCommits));
    }
  }

  @override
  Stream<List<BazarListItem>> watchItems(String uid) {
    return _col(uid).orderBy('createdAt').snapshots().asyncMap((snap) async {
      final items = <BazarListItem>[];
      for (final d in snap.docs) {
        final item = await EncryptedDocumentCodecs.decodeBazarItem(
          crypto: crypto,
          dek: dek,
          uid: uid,
          snap: d,
        );
        _cache['$uid/${item.id}'] = item;
        items.add(item);
      }
      return items;
    });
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
      name: _clampBazarName(name),
      estimatePaisa: _sanitizeBazarEstimate(estimatePaisa),
      checked: false,
      createdAt: _now(now),
    );
    _cache['$uid/${item.id}'] = item;
    _enqueue(() async {
      final encoded = await EncryptedDocumentCodecs.encodeBazarItem(
        crypto: crypto,
        dek: dek,
        uid: uid,
        item: item,
      );
      _fireNonBlocking(docRef.set(encoded));
    });
    return item;
  }

  @override
  void toggleChecked(
    String uid, {
    required String itemId,
    required bool checked,
  }) {
    _enqueue(() async {
      var existing = _cache['$uid/$itemId'];
      if (existing == null) {
        final snap = await _col(uid).doc(itemId).get();
        if (!snap.exists || snap.data() == null) return;
        existing = await EncryptedDocumentCodecs.decodeBazarItem(
          crypto: crypto,
          dek: dek,
          uid: uid,
          snap: snap,
        );
      }
      final updated = existing.copyWith(checked: checked);
      _cache['$uid/$itemId'] = updated;
      final encoded = await EncryptedDocumentCodecs.encodeBazarItem(
        crypto: crypto,
        dek: dek,
        uid: uid,
        item: updated,
      );
      _fireNonBlocking(_col(uid).doc(itemId).set(encoded));
    });
  }

  @override
  void deleteItem(String uid, String itemId) {
    _cache.remove('$uid/$itemId');
    _enqueue(() async {
      _fireNonBlocking(_col(uid).doc(itemId).delete());
    });
  }

  @override
  void deleteItems(String uid, List<String> itemIds) {
    if (itemIds.isEmpty) return;
    for (final id in itemIds) {
      _cache.remove('$uid/$id');
    }
    _enqueue(() async {
      for (var i = 0; i < itemIds.length; i += _batchLimit) {
        final end = (i + _batchLimit).clamp(0, itemIds.length);
        final batch = _firestore.batch();
        for (var j = i; j < end; j++) {
          batch.delete(_col(uid).doc(itemIds[j]));
        }
        _fireNonBlocking(batch.commit());
      }
    });
  }

  @override
  Future<void> clearUserItems(String uid) async {
    _cache.removeWhere((k, _) => k.startsWith('$uid/'));
  }
}

class LockedBazarListRepository implements BazarListRepository {
  const LockedBazarListRepository();

  @override
  Stream<List<BazarListItem>> watchItems(String uid) => const Stream.empty();

  @override
  BazarListItem addItem(
    String uid, {
    required String name,
    int? estimatePaisa,
    DateTime? now,
  }) => BazarListItem(
    id: '',
    name: name,
    estimatePaisa: estimatePaisa,
    createdAt: now ?? DateTime.fromMillisecondsSinceEpoch(0),
  );

  @override
  void toggleChecked(
    String uid, {
    required String itemId,
    required bool checked,
  }) {}

  @override
  void deleteItem(String uid, String itemId) {}

  @override
  void deleteItems(String uid, List<String> itemIds) {}

  @override
  Future<void> clearUserItems(String uid) async {}
}
