import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/crypto/khata_crypto.dart';
import '../../../core/utils/app_clock.dart';
import '../../ledger/data/ledger_repository.dart' show WriteErrorCallback;
import '../../milan/data/milan_repository.dart';
import '../../milan/domain/milan_models.dart';
import 'encrypted_codecs.dart';
import 'encrypted_ledger_repository.dart';

/// Encrypted Firestore [MilanRepository] (Schema v2): encrypts
/// `reconciliations/{dateId}` while keeping `date` and `monthKey` top-level for
/// bounded month/streak queries, and updates the encrypted `monthSummaries` seal
/// count when sealed.
class EncryptedFirestoreMilanRepository implements MilanRepository {
  EncryptedFirestoreMilanRepository({
    FirebaseFirestore? firestore,
    required this.crypto,
    required this.dek,
    this.ledgerRepository,
    this.clock,
    this.onWriteError,
  }) : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;
  final KhataCryptoService crypto;
  final KhataDek dek;
  final EncryptedFirestoreLedgerRepository? ledgerRepository;
  final Clock? clock;
  final WriteErrorCallback? onWriteError;

  final List<Future<void>> _inFlightCommits = [];
  Future<void> _writeQueue = Future<void>.value();

  DateTime _now() =>
      clock?.call() ?? resolveClockNow(isDebugMode: false, fakeTodayOverride: '');

  CollectionReference<Map<String, dynamic>> _col(String uid) =>
      _firestore.collection('users').doc(uid).collection('reconciliations');

  DocumentReference<Map<String, dynamic>> _doc(String uid, String dateKey) =>
      _col(uid).doc(dateKey);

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
    await ledgerRepository?.flushPendingWrites();
  }

  @override
  Stream<ReconciliationRecord?> watchReconciliation(
    String uid,
    String dateKey,
  ) {
    return _doc(uid, dateKey).snapshots().asyncMap((snap) async {
      if (!snap.exists || snap.data() == null) return null;
      return EncryptedDocumentCodecs.decodeReconciliation(
        crypto: crypto,
        dek: dek,
        uid: uid,
        snap: snap,
      );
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
        .asyncMap((snap) async {
          final records = <ReconciliationRecord>[];
          for (final d in snap.docs) {
            records.add(
              await EncryptedDocumentCodecs.decodeReconciliation(
                crypto: crypto,
                dek: dek,
                uid: uid,
                snap: d,
              ),
            );
          }
          return records;
        });
  }

  @override
  void saveReconciliation(String uid, ReconciliationRecord record) {
    _enqueue(() async {
      final encoded = await EncryptedDocumentCodecs.encodeReconciliation(
        crypto: crypto,
        dek: dek,
        uid: uid,
        record: record,
        updatedAt: _now(),
      );
      _fireNonBlocking(_doc(uid, record.date).set(encoded));

      if (record.sealed && ledgerRepository != null) {
        final monthRecs = await _col(uid)
            .where('monthKey', isEqualTo: record.monthKey)
            .get();
        final sealedDates = <String>{record.date};
        for (final d in monthRecs.docs) {
          if (d.id == record.date) continue;
          final decoded = await EncryptedDocumentCodecs.decodeReconciliation(
            crypto: crypto,
            dek: dek,
            uid: uid,
            snap: d,
          );
          if (decoded.sealed) sealedDates.add(decoded.date);
        }
        await ledgerRepository!.recomputeAndWriteMonthSummary(
          uid,
          record.monthKey,
          sealCountOverride: sealedDates.length,
        );
      }
    });
  }

  @override
  Future<void> clearUserReconciliations(String uid) async {
    // Handled centrally by EncryptedFirestoreLedgerRepository.deleteAllUserData.
  }
}

class LockedMilanRepository implements MilanRepository {
  const LockedMilanRepository();

  @override
  Stream<ReconciliationRecord?> watchReconciliation(
    String uid,
    String dateKey,
  ) => const Stream.empty();

  @override
  Stream<List<ReconciliationRecord>> watchMonthReconciliations(
    String uid,
    String monthKey,
  ) => const Stream.empty();

  @override
  Stream<List<ReconciliationRecord>> watchReconciliationsInRange(
    String uid, {
    required String startDateKey,
    required String endDateKey,
  }) => const Stream.empty();

  @override
  void saveReconciliation(String uid, ReconciliationRecord record) {}

  @override
  Future<void> clearUserReconciliations(String uid) async {}
}
