import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/crypto/khata_crypto.dart';
import '../../../core/data/demo_seed_data.dart';
import '../../../core/utils/app_clock.dart';
import '../../../core/utils/date_key.dart';
import '../../baki/data/baki_repository.dart';
import '../../baki/domain/baki_models.dart';
import '../../ledger/data/ledger_repository.dart' show WriteErrorCallback;
import '../../ledger/domain/ledger_models.dart';
import 'encrypted_codecs.dart';
import 'encrypted_ledger_repository.dart';

String _clampBakiText(String raw, int maxLen) {
  final trimmed = raw.trim();
  if (trimmed.length <= maxLen) return trimmed;
  return trimmed.substring(0, maxLen);
}

String _nonEmptyBakiDesc(String raw, {String? fallback}) {
  final c = _clampBakiText(raw, 200);
  if (c.isNotEmpty) return c;
  final fb = _clampBakiText(fallback ?? '', 200);
  return fb.isNotEmpty ? fb : '-';
}

/// Encrypted Firestore [BakiRepository] (Schema v2 + Change A):
/// - Encrypts `people/{personId}` and `people/{personId}/txns/{txnId}`.
/// - Computes `netBalancePaisa`, `firstTxnDate`, and `lastTxnDate` 100%
///   client-side from decrypted `txns` (ZERO `FieldValue.increment` on
///   ciphertext!).
/// - Keeps linked ledger entries (`ledgerEntryId`) encrypted and updates their
///   encrypted `monthSummaries/{YYYY-MM}` in the same write flow.
class EncryptedFirestoreBakiRepository implements BakiRepository {
  EncryptedFirestoreBakiRepository({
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

  DateTime _now([DateTime? explicit]) =>
      explicit ??
      clock?.call() ??
      resolveClockNow(isDebugMode: false, fakeTodayOverride: '');

  CollectionReference<Map<String, dynamic>> _peopleCol(String uid) =>
      _firestore.collection('users').doc(uid).collection('people');

  CollectionReference<Map<String, dynamic>> _txnsCol(
    String uid,
    String personId,
  ) => _peopleCol(uid).doc(personId).collection('txns');

  CollectionReference<Map<String, dynamic>> _entriesCol(String uid) =>
      _firestore.collection('users').doc(uid).collection('entries');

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

  Future<List<BakiTxn>> _loadPersonTxns(String uid, String personId) async {
    final snap = await _txnsCol(uid, personId).orderBy('createdAt').get();
    final txns = <BakiTxn>[];
    for (final d in snap.docs) {
      txns.add(
        await EncryptedDocumentCodecs.decodeBakiTxn(
          crypto: crypto,
          dek: dek,
          uid: uid,
          personId: personId,
          snap: d,
        ),
      );
    }
    return txns;
  }

  Future<void> _recomputeMonthSummaryForLinkedEntry(
    String uid,
    String monthKey, {
    required WriteBatch batch,
    LedgerEntry? upsertEntry,
    String? deleteEntryId,
  }) async {
    final snap = await _entriesCol(uid)
        .where('monthKey', isEqualTo: monthKey)
        .get();
    final entries = <LedgerEntry>[];
    for (final d in snap.docs) {
      if (d.id == deleteEntryId || d.id == upsertEntry?.id) continue;
      entries.add(
        await EncryptedDocumentCodecs.decodeEntry(
          crypto: crypto,
          dek: dek,
          uid: uid,
          snap: d,
        ),
      );
    }
    if (upsertEntry != null && upsertEntry.monthKey == monthKey) {
      entries.add(upsertEntry);
    }

    if (ledgerRepository != null) {
      await ledgerRepository!.recomputeAndWriteMonthSummary(
        uid,
        monthKey,
        existingBatch: batch,
        knownEntries: entries,
      );
      return;
    }

    final payload = EncryptedMonthSummaryPayload.compute(
      monthKey: monthKey,
      entries: entries,
    );
    final summaryRef = _firestore
        .collection('users')
        .doc(uid)
        .collection('monthSummaries')
        .doc(monthKey);
    if (payload.summary.entryCount <= 0) {
      batch.delete(summaryRef);
    } else {
      final encoded = await EncryptedDocumentCodecs.encodeMonthSummary(
        crypto: crypto,
        dek: dek,
        uid: uid,
        payload: payload,
        updatedAt: _now(),
      );
      batch.set(summaryRef, encoded);
    }
  }

  @override
  Stream<List<BakiPerson>> watchPeople(String uid) {
    // Re-computes each person's balance from decrypted txns whenever the people
    // collection emits (every txn mutation bumps `updatedAt` on the person doc
    // so live listeners always refresh immediately!).
    return _peopleCol(uid).snapshots().asyncMap((snap) async {
      final people = <BakiPerson>[];
      for (final d in snap.docs) {
        final meta = await EncryptedDocumentCodecs.decodeBakiPersonMeta(
          crypto: crypto,
          dek: dek,
          uid: uid,
          snap: d,
        );
        final txns = await _loadPersonTxns(uid, d.id);
        final summary = BakiCalculator.summarizePerson(txns);
        final dates = txns.map((t) => t.date).where((s) => s.isNotEmpty).toList()
          ..sort();
        people.add(
          BakiPerson(
            id: d.id,
            name: meta.name,
            phone: meta.phone,
            note: meta.note,
            netBalancePaisa: summary.netBalancePaisa,
            firstTxnDate: dates.isEmpty ? '' : dates.first,
            lastTxnDate: dates.isEmpty ? '' : dates.last,
            isOngoing: meta.isOngoing,
            archived: meta.archived,
          ),
        );
      }
      people.sort((a, b) {
        if (a.isSettled != b.isSettled) return a.isSettled ? 1 : -1;
        return b.absBalancePaisa.compareTo(a.absBalancePaisa);
      });
      return people;
    });
  }

  @override
  Stream<List<BakiTxn>> watchPersonTxns(String uid, String personId) {
    return _txnsCol(uid, personId).orderBy('createdAt').snapshots().asyncMap((
      snap,
    ) async {
      final txns = <BakiTxn>[];
      for (final d in snap.docs) {
        txns.add(
          await EncryptedDocumentCodecs.decodeBakiTxn(
            crypto: crypto,
            dek: dek,
            uid: uid,
            personId: personId,
            snap: d,
          ),
        );
      }
      return txns;
    });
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
    final ts = _now(now);
    final personRef = _peopleCol(uid).doc();
    final txnRef = _txnsCol(uid, personRef.id).doc();
    final safeName = _clampBakiText(name, 120);
    final safePhone = _clampBakiText(phone, 40);
    final safeNote = _clampBakiText(note, 200);
    final txnDesc = _nonEmptyBakiDesc(
      safeNote,
      fallback: defaultTxnDescription ?? safeName,
    );
    final delta = direction == BakiDirection.pabo ? amountPaisa : -amountPaisa;
    final txn = BakiTxn(
      id: txnRef.id,
      amountPaisa: amountPaisa,
      deltaPaisa: delta,
      kind: direction == BakiDirection.pabo
          ? BakiTxnKind.pabo
          : BakiTxnKind.debo,
      description: txnDesc,
      date: dateKey,
      createdAt: ts,
    );

    _enqueue(() async {
      final batch = _firestore.batch();
      final personDoc = await EncryptedDocumentCodecs.encodeBakiPersonMeta(
        crypto: crypto,
        dek: dek,
        uid: uid,
        personId: personRef.id,
        name: safeName,
        phone: safePhone,
        note: safeNote,
        archived: false,
        updatedAt: ts,
      );
      final txnDoc = await EncryptedDocumentCodecs.encodeBakiTxn(
        crypto: crypto,
        dek: dek,
        uid: uid,
        personId: personRef.id,
        txn: txn,
      );
      // Write txn BEFORE person so any _peopleCol snapshot sees the initial txn immediately.
      batch.set(txnRef, txnDoc);
      batch.set(personRef, personDoc);
      _fireNonBlocking(batch.commit());
    });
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
    LedgerEntry? linkedLedgerEntry,
  }) {
    final ts = _now(now);
    final txnRef = _txnsCol(uid, person.id).doc();
    final entryRef = linkedLedgerEntry != null
        ? (linkedLedgerEntry.id.isEmpty
              ? _entriesCol(uid).doc()
              : _entriesCol(uid).doc(linkedLedgerEntry.id))
        : null;
    final txn = BakiTxn(
      id: txnRef.id,
      amountPaisa: amountPaisa,
      deltaPaisa: deltaPaisa,
      kind: kind,
      description: _nonEmptyBakiDesc(description, fallback: person.name),
      date: dateKey,
      createdAt: ts,
      ledgerEntryId: entryRef?.id,
    );
    final savedEntry = linkedLedgerEntry?.copyWith(
      id: entryRef!.id,
      description: _clampBakiText(linkedLedgerEntry.description, 200),
    );

    _enqueue(() async {
      final batch = _firestore.batch();
      final txnDoc = await EncryptedDocumentCodecs.encodeBakiTxn(
        crypto: crypto,
        dek: dek,
        uid: uid,
        personId: person.id,
        txn: txn,
      );
      final personDoc = await EncryptedDocumentCodecs.encodeBakiPersonMeta(
        crypto: crypto,
        dek: dek,
        uid: uid,
        personId: person.id,
        name: person.name,
        phone: person.phone,
        note: person.note,
        isOngoing: person.isOngoing,
        archived: false,
        updatedAt: ts,
      );
      batch.set(txnRef, txnDoc);
      batch.set(_peopleCol(uid).doc(person.id), personDoc);

      if (savedEntry != null && entryRef != null) {
        final entryDoc = await EncryptedDocumentCodecs.encodeEntry(
          crypto: crypto,
          dek: dek,
          uid: uid,
          entry: savedEntry,
        );
        batch.set(entryRef, entryDoc);
        await _recomputeMonthSummaryForLinkedEntry(
          uid,
          savedEntry.monthKey,
          batch: batch,
          upsertEntry: savedEntry,
        );
      }
      _fireNonBlocking(batch.commit());
    });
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
    final kind = newKind ?? previous.kind;
    final dateKey = newDateKey ?? previous.date;
    final newDelta =
        (kind == BakiTxnKind.pabo || kind == BakiTxnKind.paid)
        ? newAmountPaisa
        : -newAmountPaisa;
    final updated = BakiTxn(
      id: previous.id,
      amountPaisa: newAmountPaisa,
      deltaPaisa: newDelta,
      kind: kind,
      description: _nonEmptyBakiDesc(
        newDescription,
        fallback: previous.description,
      ),
      date: dateKey,
      createdAt: previous.createdAt,
      ledgerEntryId: previous.ledgerEntryId,
    );

    _enqueue(() async {
      final ts = _now();
      final batch = _firestore.batch();
      final txnDoc = await EncryptedDocumentCodecs.encodeBakiTxn(
        crypto: crypto,
        dek: dek,
        uid: uid,
        personId: person.id,
        txn: updated,
      );
      final personDoc = await EncryptedDocumentCodecs.encodeBakiPersonMeta(
        crypto: crypto,
        dek: dek,
        uid: uid,
        personId: person.id,
        name: person.name,
        phone: person.phone,
        note: person.note,
        isOngoing: person.isOngoing,
        archived: person.archived,
        updatedAt: ts,
      );
      batch.set(_txnsCol(uid, person.id).doc(updated.id), txnDoc);
      batch.set(_peopleCol(uid).doc(person.id), personDoc);

      if (previous.hasLinkedLedgerEntry &&
          newAmountPaisa != previous.amountPaisa) {
        final entryRef = _entriesCol(uid).doc(previous.ledgerEntryId!);
        final entrySnap = await entryRef.get();
        if (entrySnap.exists && entrySnap.data() != null) {
          final prevEntry = await EncryptedDocumentCodecs.decodeEntry(
            crypto: crypto,
            dek: dek,
            uid: uid,
            snap: entrySnap,
          );
          final nextEntry = prevEntry.copyWith(amountPaisa: newAmountPaisa);
          final encodedEntry = await EncryptedDocumentCodecs.encodeEntry(
            crypto: crypto,
            dek: dek,
            uid: uid,
            entry: nextEntry,
          );
          batch.set(entryRef, encodedEntry);
          await _recomputeMonthSummaryForLinkedEntry(
            uid,
            nextEntry.monthKey,
            batch: batch,
            upsertEntry: nextEntry,
          );
        }
      }
      _fireNonBlocking(batch.commit());
    });
  }

  @override
  void deleteTxn({
    required String uid,
    required BakiPerson person,
    required BakiTxn txn,
  }) {
    _enqueue(() async {
      final ts = _now();
      final batch = _firestore.batch();
      batch.delete(_txnsCol(uid, person.id).doc(txn.id));
      final personDoc = await EncryptedDocumentCodecs.encodeBakiPersonMeta(
        crypto: crypto,
        dek: dek,
        uid: uid,
        personId: person.id,
        name: person.name,
        phone: person.phone,
        note: person.note,
        isOngoing: person.isOngoing,
        archived: person.archived,
        updatedAt: ts,
      );
      batch.set(_peopleCol(uid).doc(person.id), personDoc);

      if (txn.hasLinkedLedgerEntry) {
        final entryRef = _entriesCol(uid).doc(txn.ledgerEntryId!);
        final entrySnap = await entryRef.get();
        if (entrySnap.exists && entrySnap.data() != null) {
          final prevEntry = await EncryptedDocumentCodecs.decodeEntry(
            crypto: crypto,
            dek: dek,
            uid: uid,
            snap: entrySnap,
          );
          batch.delete(entryRef);
          await _recomputeMonthSummaryForLinkedEntry(
            uid,
            prevEntry.monthKey,
            batch: batch,
            deleteEntryId: prevEntry.id,
          );
        } else {
          final mk = DateKey.monthOf(txn.date);
          batch.delete(entryRef);
          await _recomputeMonthSummaryForLinkedEntry(
            uid,
            mk,
            batch: batch,
            deleteEntryId: txn.ledgerEntryId,
          );
        }
      }
      _fireNonBlocking(batch.commit());
    });
  }

  @override
  void updatePerson({
    required String uid,
    required BakiPerson person,
    required String name,
    required String phone,
    required String note,
  }) {
    _enqueue(() async {
      final personDoc = await EncryptedDocumentCodecs.encodeBakiPersonMeta(
        crypto: crypto,
        dek: dek,
        uid: uid,
        personId: person.id,
        name: _clampBakiText(name, 120),
        phone: _clampBakiText(phone, 40),
        note: _clampBakiText(note, 200),
        isOngoing: person.isOngoing,
        archived: person.archived,
        updatedAt: _now(),
      );
      _fireNonBlocking(_peopleCol(uid).doc(person.id).set(personDoc));
    });
  }

  @override
  void archivePerson({required String uid, required String personId}) {
    _enqueue(() async {
      final docRef = _peopleCol(uid).doc(personId);
      final snap = await docRef.get();
      if (!snap.exists || snap.data() == null) return;
      final meta = await EncryptedDocumentCodecs.decodeBakiPersonMeta(
        crypto: crypto,
        dek: dek,
        uid: uid,
        snap: snap,
      );
      final personDoc = await EncryptedDocumentCodecs.encodeBakiPersonMeta(
        crypto: crypto,
        dek: dek,
        uid: uid,
        personId: personId,
        name: meta.name,
        phone: meta.phone,
        note: meta.note,
        isOngoing: meta.isOngoing,
        archived: true,
        updatedAt: _now(),
      );
      _fireNonBlocking(docRef.set(personDoc));
    });
  }

  @override
  Future<void> deletePerson({
    required String uid,
    required String personId,
  }) async {
    final txnsSnap = await _txnsCol(uid, personId).get();
    final batch = _firestore.batch();
    for (final d in txnsSnap.docs) {
      batch.delete(d.reference);
    }
    batch.delete(_peopleCol(uid).doc(personId));
    _fireNonBlocking(batch.commit());
  }

  @override
  Future<void> seedDemoBaki(String uid) async {
    final batch = _firestore.batch();
    final seedTxns = DemoSeedData.initialBakiTxns();
    for (final p in DemoSeedData.initialBakiPeople()) {
      for (final t in seedTxns[p.id] ?? const <BakiTxn>[]) {
        final tDoc = await EncryptedDocumentCodecs.encodeBakiTxn(
          crypto: crypto,
          dek: dek,
          uid: uid,
          personId: p.id,
          txn: t,
        );
        batch.set(_txnsCol(uid, p.id).doc(t.id), tDoc);
      }
      final pDoc = await EncryptedDocumentCodecs.encodeBakiPersonMeta(
        crypto: crypto,
        dek: dek,
        uid: uid,
        personId: p.id,
        name: p.name,
        phone: p.phone,
        note: p.note,
        isOngoing: p.isOngoing,
        archived: p.archived,
        updatedAt: _now(),
      );
      batch.set(_peopleCol(uid).doc(p.id), pDoc);
    }
    await batch.commit();
  }

  @override
  Future<void> clearUserBaki(String uid) async {
    // Handled centrally by EncryptedFirestoreLedgerRepository.deleteAllUserData.
  }
}

class LockedBakiRepository implements BakiRepository {
  const LockedBakiRepository();

  @override
  Stream<List<BakiPerson>> watchPeople(String uid) => const Stream.empty();

  @override
  Stream<List<BakiTxn>> watchPersonTxns(String uid, String personId) =>
      const Stream.empty();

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
  }) {}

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
    LedgerEntry? linkedLedgerEntry,
  }) {}

  @override
  void updateTxn({
    required String uid,
    required BakiPerson person,
    required BakiTxn previous,
    required int newAmountPaisa,
    required String newDescription,
    BakiTxnKind? newKind,
    String? newDateKey,
  }) {}

  @override
  void deleteTxn({
    required String uid,
    required BakiPerson person,
    required BakiTxn txn,
  }) {}

  @override
  void updatePerson({
    required String uid,
    required BakiPerson person,
    required String name,
    required String phone,
    required String note,
  }) {}

  @override
  void archivePerson({required String uid, required String personId}) {}

  @override
  Future<void> deletePerson({
    required String uid,
    required String personId,
  }) async {}

  @override
  Future<void> seedDemoBaki(String uid) async {}

  @override
  Future<void> clearUserBaki(String uid) async {}
}
