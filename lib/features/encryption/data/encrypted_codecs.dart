import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show immutable;

import '../../../core/crypto/khata_crypto.dart';
import '../../baki/domain/baki_models.dart';
import '../../bazar_list/domain/bazar_list_models.dart';
import '../../ledger/domain/ledger_calculator.dart';
import '../../ledger/domain/ledger_models.dart';
import '../../milan/domain/milan_models.dart';

/// Extended client-computed monthly summary encrypted inside
/// `monthSummaries/{YYYY-MM}` (Change A): per-source & per-category joma /
/// khoroch, net, entry count, and seal count.
@immutable
class EncryptedMonthSummaryPayload {
  const EncryptedMonthSummaryPayload({
    required this.summary,
    required this.categoryKhorochPaisa,
    required this.categoryJomaPaisa,
    this.sealCount = 0,
  });

  final MonthSummary summary;
  final Map<String, int> categoryKhorochPaisa;
  final Map<String, int> categoryJomaPaisa;
  final int sealCount;

  int get netPaisa => summary.totalJomaPaisa - summary.totalKhorochPaisa;

  static EncryptedMonthSummaryPayload compute({
    required String monthKey,
    required List<LedgerEntry> entries,
    int sealCount = 0,
  }) {
    final monthEntries = entries.where((e) => e.monthKey == monthKey).toList();
    final rebuilt = LedgerCalculator.rebuildMonthSummaries(monthEntries);
    final base = rebuilt.isEmpty
        ? MonthSummary(monthKey: monthKey)
        : rebuilt.single;

    final catKhoroch = <String, int>{};
    final catJoma = <String, int>{};
    for (final e in monthEntries) {
      final catKey = (e.category ?? EntryCategory.other).value;
      if (e.type == EntryType.khoroch) {
        catKhoroch[catKey] = (catKhoroch[catKey] ?? 0) + e.amountPaisa;
      } else {
        catJoma[catKey] = (catJoma[catKey] ?? 0) + e.amountPaisa;
      }
    }

    return EncryptedMonthSummaryPayload(
      summary: base,
      categoryKhorochPaisa: catKhoroch,
      categoryJomaPaisa: catJoma,
      sealCount: sealCount,
    );
  }

  Map<String, dynamic> toJson() => {
    'monthKey': summary.monthKey,
    'totalJomaPaisa': summary.totalJomaPaisa,
    'totalKhorochPaisa': summary.totalKhorochPaisa,
    'cashJomaPaisa': summary.cashJomaPaisa,
    'cashKhorochPaisa': summary.cashKhorochPaisa,
    'bkashJomaPaisa': summary.bkashJomaPaisa,
    'bkashKhorochPaisa': summary.bkashKhorochPaisa,
    'cardJomaPaisa': summary.cardJomaPaisa,
    'cardKhorochPaisa': summary.cardKhorochPaisa,
    'netPaisa': netPaisa,
    'entryCount': summary.entryCount,
    'categoryKhorochPaisa': categoryKhorochPaisa,
    'categoryJomaPaisa': categoryJomaPaisa,
    'sealCount': sealCount,
  };

  factory EncryptedMonthSummaryPayload.fromJson(
    String expectedMonthKey,
    Map<String, dynamic> map,
  ) {
    final storedMonthKey = map['monthKey'] as String? ?? '';
    if (storedMonthKey != expectedMonthKey) {
      throw const CryptoAuthenticationException('MonthSummary monthKey mismatch');
    }
    Map<String, int> parseMap(Object? raw) {
      if (raw is! Map) return const {};
      return {
        for (final entry in raw.entries)
          entry.key.toString(): (entry.value as num).toInt(),
      };
    }

    return EncryptedMonthSummaryPayload(
      summary: MonthSummary(
        monthKey: storedMonthKey,
        totalJomaPaisa: (map['totalJomaPaisa'] as num?)?.toInt() ?? 0,
        totalKhorochPaisa: (map['totalKhorochPaisa'] as num?)?.toInt() ?? 0,
        cashJomaPaisa: (map['cashJomaPaisa'] as num?)?.toInt() ?? 0,
        cashKhorochPaisa: (map['cashKhorochPaisa'] as num?)?.toInt() ?? 0,
        bkashJomaPaisa: (map['bkashJomaPaisa'] as num?)?.toInt() ?? 0,
        bkashKhorochPaisa: (map['bkashKhorochPaisa'] as num?)?.toInt() ?? 0,
        cardJomaPaisa: (map['cardJomaPaisa'] as num?)?.toInt() ?? 0,
        cardKhorochPaisa: (map['cardKhorochPaisa'] as num?)?.toInt() ?? 0,
        entryCount: (map['entryCount'] as num?)?.toInt() ?? 0,
      ),
      categoryKhorochPaisa: parseMap(map['categoryKhorochPaisa']),
      categoryJomaPaisa: parseMap(map['categoryJomaPaisa']),
      sealCount: (map['sealCount'] as num?)?.toInt() ?? 0,
    );
  }

  bool matchesContent(EncryptedMonthSummaryPayload other) {
    if (summary != other.summary) return false;
    if (sealCount != other.sealCount) return false;
    if (categoryKhorochPaisa.length != other.categoryKhorochPaisa.length) {
      return false;
    }
    for (final e in categoryKhorochPaisa.entries) {
      if (other.categoryKhorochPaisa[e.key] != e.value) return false;
    }
    if (categoryJomaPaisa.length != other.categoryJomaPaisa.length) {
      return false;
    }
    for (final e in categoryJomaPaisa.entries) {
      if (other.categoryJomaPaisa[e.key] != e.value) return false;
    }
    return true;
  }
}

/// Pure encryption/decryption codecs for every Lal Khata v2 Firestore document.
/// Also handles Stage 1 transition reads of unmigrated v1 plaintext docs.
abstract final class EncryptedDocumentCodecs {
  // ---------------- users/{uid} ----------------
  static Future<Map<String, dynamic>> encodeUserProfile({
    required KhataCryptoService crypto,
    required KhataDek dek,
    required String uid,
    required UserLedgerProfile? profile,
    required E2eeKeyEnvelope envelope,
    DateTime? updatedAt,
  }) async {
    final onboarded = profile != null;
    final payload = <String, dynamic>{
      'onboarded': onboarded,
      'displayName': profile?.displayName ?? '',
      'openingCashPaisa': profile?.openingCashPaisa ?? 0,
      'openingBkashPaisa': profile?.openingBkashPaisa ?? 0,
      'openingCardPaisa': profile?.openingCardPaisa ?? 0,
      'openingDate': profile?.openingDate ?? '',
    };
    final ct = await crypto.encryptJson(
      dek: dek,
      uid: uid,
      collectionPath: 'users',
      docId: uid,
      payload: payload,
    );
    return {
      'v': kSchemaVersionV2,
      'ct': ct,
      'e2ee': envelope.toMap(),
      'updatedAt': Timestamp.fromDate(
        updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
      ),
    };
  }

  static Future<UserLedgerProfile?> decodeUserProfile({
    required KhataCryptoService crypto,
    required KhataDek dek,
    required String uid,
    required DocumentSnapshot<Map<String, dynamic>> snap,
  }) async {
    if (!snap.exists || snap.data() == null) return null;
    final data = snap.data()!;
    final v = (data['v'] as num?)?.toInt();
    if (v == kSchemaVersionV2 && data['ct'] is String) {
      final map = await crypto.decryptJson(
        dek: dek,
        uid: uid,
        collectionPath: 'users',
        docId: uid,
        envelopeBase64: data['ct'] as String,
      );
      if (map['onboarded'] == false) return null;
      return UserLedgerProfile(
        displayName: map['displayName'] as String? ?? '',
        openingCashPaisa: (map['openingCashPaisa'] as num?)?.toInt() ?? 0,
        openingBkashPaisa: (map['openingBkashPaisa'] as num?)?.toInt() ?? 0,
        openingCardPaisa: (map['openingCardPaisa'] as num?)?.toInt() ?? 0,
        openingDate: map['openingDate'] as String? ?? '',
      );
    }
    // Stage 1 fallback: legacy v1 user doc (only when actual profile fields exist).
    if (data.containsKey('displayName') ||
        data.containsKey('openingCashPaisa') ||
        data.containsKey('openingDate')) {
      return UserLedgerProfile.fromFirestore(snap);
    }
    return null;
  }

  // ---------------- entries/{entryId} ----------------
  static Future<Map<String, dynamic>> encodeEntry({
    required KhataCryptoService crypto,
    required KhataDek dek,
    required String uid,
    required LedgerEntry entry,
  }) async {
    final payload = <String, dynamic>{
      'type': entry.type.value,
      'amountPaisa': entry.amountPaisa,
      'description': entry.description,
      'category': entry.category?.value ?? '',
      'source': entry.source.value,
      'date': entry.date,
      'monthKey': entry.monthKey,
      'createdAtMs': entry.createdAt.millisecondsSinceEpoch,
    };
    final ct = await crypto.encryptJson(
      dek: dek,
      uid: uid,
      collectionPath: 'entries',
      docId: entry.id,
      payload: payload,
    );
    return {
      'v': kSchemaVersionV2,
      'ct': ct,
      'date': entry.date,
      'monthKey': entry.monthKey,
      'createdAt': Timestamp.fromDate(entry.createdAt),
    };
  }

  static Future<LedgerEntry> decodeEntry({
    required KhataCryptoService crypto,
    required KhataDek dek,
    required String uid,
    required DocumentSnapshot<Map<String, dynamic>> snap,
  }) async {
    final data = snap.data() ?? const <String, dynamic>{};
    final v = (data['v'] as num?)?.toInt();
    if (v != kSchemaVersionV2) {
      return LedgerEntry.fromFirestore(snap);
    }
    final ct = data['ct'] as String;
    final map = await crypto.decryptJson(
      dek: dek,
      uid: uid,
      collectionPath: 'entries',
      docId: snap.id,
      envelopeBase64: ct,
    );
    final topDate = data['date'] as String? ?? '';
    final topMonth = data['monthKey'] as String? ?? '';
    final innerDate = map['date'] as String? ?? '';
    final innerMonth = map['monthKey'] as String? ?? '';
    if (innerDate != topDate || innerMonth != topMonth) {
      throw const CryptoAuthenticationException(
        'Entry date/monthKey metadata tampering detected',
      );
    }
    final createdMs = (map['createdAtMs'] as num?)?.toInt();
    final created = createdMs != null
        ? DateTime.fromMillisecondsSinceEpoch(createdMs)
        : (data['createdAt'] is Timestamp
              ? (data['createdAt'] as Timestamp).toDate()
              : DateTime.fromMillisecondsSinceEpoch(0));
    return LedgerEntry(
      id: snap.id,
      type: EntryType.fromString(map['type'] as String? ?? 'khoroch'),
      amountPaisa: (map['amountPaisa'] as num?)?.toInt() ?? 0,
      description: map['description'] as String? ?? '',
      category: EntryCategory.tryFromString(map['category'] as String?),
      source: PaymentSource.fromString(map['source'] as String? ?? 'cash'),
      date: innerDate,
      monthKey: innerMonth,
      createdAt: created,
    );
  }

  // ---------------- monthSummaries/{monthKey} ----------------
  static Future<Map<String, dynamic>> encodeMonthSummary({
    required KhataCryptoService crypto,
    required KhataDek dek,
    required String uid,
    required EncryptedMonthSummaryPayload payload,
    DateTime? updatedAt,
  }) async {
    final ct = await crypto.encryptJson(
      dek: dek,
      uid: uid,
      collectionPath: 'monthSummaries',
      docId: payload.summary.monthKey,
      payload: payload.toJson(),
    );
    return {
      'v': kSchemaVersionV2,
      'ct': ct,
      'monthKey': payload.summary.monthKey,
      'updatedAt': Timestamp.fromDate(
        updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
      ),
    };
  }

  static Future<EncryptedMonthSummaryPayload> decodeMonthSummary({
    required KhataCryptoService crypto,
    required KhataDek dek,
    required String uid,
    required DocumentSnapshot<Map<String, dynamic>> snap,
  }) async {
    final data = snap.data() ?? const <String, dynamic>{};
    final v = (data['v'] as num?)?.toInt();
    if (v != kSchemaVersionV2) {
      final legacy = MonthSummary.fromFirestore(snap);
      return EncryptedMonthSummaryPayload(
        summary: legacy,
        categoryKhorochPaisa: const {},
        categoryJomaPaisa: const {},
      );
    }
    final topMonthKey = data['monthKey'] as String? ?? '';
    if (topMonthKey != snap.id) {
      throw const CryptoAuthenticationException(
        'MonthSummary docId/monthKey mismatch',
      );
    }
    final map = await crypto.decryptJson(
      dek: dek,
      uid: uid,
      collectionPath: 'monthSummaries',
      docId: snap.id,
      envelopeBase64: data['ct'] as String,
    );
    return EncryptedMonthSummaryPayload.fromJson(snap.id, map);
  }

  // ---------------- people/{personId} ----------------
  static Future<Map<String, dynamic>> encodeBakiPersonMeta({
    required KhataCryptoService crypto,
    required KhataDek dek,
    required String uid,
    required String personId,
    required String name,
    required String phone,
    required String note,
    bool isOngoing = false,
    required bool archived,
    DateTime? updatedAt,
  }) async {
    final ct = await crypto.encryptJson(
      dek: dek,
      uid: uid,
      collectionPath: 'people',
      docId: personId,
      payload: {
        'name': name,
        'phone': phone,
        'note': note,
        'isOngoing': isOngoing,
        'archived': archived,
      },
    );
    return {
      'v': kSchemaVersionV2,
      'ct': ct,
      'updatedAt': Timestamp.fromDate(
        updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
      ),
    };
  }

  static Future<
    ({String name, String phone, String note, bool isOngoing, bool archived})
  >
  decodeBakiPersonMeta({
    required KhataCryptoService crypto,
    required KhataDek dek,
    required String uid,
    required DocumentSnapshot<Map<String, dynamic>> snap,
  }) async {
    final data = snap.data() ?? const <String, dynamic>{};
    final v = (data['v'] as num?)?.toInt();
    if (v != kSchemaVersionV2) {
      final legacy = BakiPerson.fromFirestore(snap);
      return (
        name: legacy.name,
        phone: legacy.phone,
        note: legacy.note,
        isOngoing: legacy.isOngoing,
        archived: legacy.archived,
      );
    }
    final map = await crypto.decryptJson(
      dek: dek,
      uid: uid,
      collectionPath: 'people',
      docId: snap.id,
      envelopeBase64: data['ct'] as String,
    );
    return (
      name: map['name'] as String? ?? '',
      phone: map['phone'] as String? ?? '',
      note: map['note'] as String? ?? '',
      isOngoing: map['isOngoing'] as bool? ?? false,
      archived: map['archived'] as bool? ?? false,
    );
  }

  // ---------------- people/{personId}/txns/{txnId} ----------------
  static Future<Map<String, dynamic>> encodeBakiTxn({
    required KhataCryptoService crypto,
    required KhataDek dek,
    required String uid,
    required String personId,
    required BakiTxn txn,
  }) async {
    final payload = <String, dynamic>{
      'amountPaisa': txn.amountPaisa,
      'deltaPaisa': txn.deltaPaisa,
      'kind': txn.kind.value,
      'description': txn.description,
      'date': txn.date,
      'createdAtMs': txn.createdAt.millisecondsSinceEpoch,
      if (txn.ledgerEntryId != null && txn.ledgerEntryId!.isNotEmpty)
        'ledgerEntryId': txn.ledgerEntryId,
    };
    final ct = await crypto.encryptJson(
      dek: dek,
      uid: uid,
      collectionPath: 'people/$personId/txns',
      docId: txn.id,
      payload: payload,
    );
    return {
      'v': kSchemaVersionV2,
      'ct': ct,
      'createdAt': Timestamp.fromDate(txn.createdAt),
    };
  }

  static Future<BakiTxn> decodeBakiTxn({
    required KhataCryptoService crypto,
    required KhataDek dek,
    required String uid,
    required String personId,
    required DocumentSnapshot<Map<String, dynamic>> snap,
  }) async {
    final data = snap.data() ?? const <String, dynamic>{};
    final v = (data['v'] as num?)?.toInt();
    if (v != kSchemaVersionV2) {
      return BakiTxn.fromFirestore(snap);
    }
    final map = await crypto.decryptJson(
      dek: dek,
      uid: uid,
      collectionPath: 'people/$personId/txns',
      docId: snap.id,
      envelopeBase64: data['ct'] as String,
    );
    final createdMs = (map['createdAtMs'] as num?)?.toInt();
    final created = createdMs != null
        ? DateTime.fromMillisecondsSinceEpoch(createdMs)
        : (data['createdAt'] is Timestamp
              ? (data['createdAt'] as Timestamp).toDate()
              : DateTime.fromMillisecondsSinceEpoch(0));
    final linked = map['ledgerEntryId'] as String?;
    return BakiTxn(
      id: snap.id,
      amountPaisa: (map['amountPaisa'] as num?)?.toInt() ?? 0,
      deltaPaisa: (map['deltaPaisa'] as num?)?.toInt() ?? 0,
      kind: BakiTxnKind.fromString(map['kind'] as String? ?? 'pabo'),
      description: map['description'] as String? ?? '',
      date: map['date'] as String? ?? '',
      createdAt: created,
      ledgerEntryId: (linked != null && linked.isNotEmpty) ? linked : null,
    );
  }

  // ---------------- reconciliations/{dateId} ----------------
  static Future<Map<String, dynamic>> encodeReconciliation({
    required KhataCryptoService crypto,
    required KhataDek dek,
    required String uid,
    required ReconciliationRecord record,
    DateTime? updatedAt,
  }) async {
    final payload = <String, dynamic>{
      'date': record.date,
      'monthKey': record.monthKey,
      'source': 'cash',
      'bookPaisa': record.bookPaisa,
      'countedPaisa': record.countedPaisa,
      'differencePaisa': record.differencePaisa,
      'adjustmentPaisa': record.adjustmentPaisa,
      'sealed': record.sealed,
      'createdAtMs': record.createdAt.millisecondsSinceEpoch,
      'noteCounts': {
        for (final d in kMilanDenominationsTaka) '$d': record.noteCounts[d] ?? 0,
      },
    };
    final ct = await crypto.encryptJson(
      dek: dek,
      uid: uid,
      collectionPath: 'reconciliations',
      docId: record.date,
      payload: payload,
    );
    return {
      'v': kSchemaVersionV2,
      'ct': ct,
      'date': record.date,
      'monthKey': record.monthKey,
      'updatedAt': Timestamp.fromDate(
        updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
      ),
    };
  }

  static Future<ReconciliationRecord> decodeReconciliation({
    required KhataCryptoService crypto,
    required KhataDek dek,
    required String uid,
    required DocumentSnapshot<Map<String, dynamic>> snap,
  }) async {
    final data = snap.data() ?? const <String, dynamic>{};
    final v = (data['v'] as num?)?.toInt();
    if (v != kSchemaVersionV2) {
      return ReconciliationRecord.fromFirestore(snap);
    }
    final map = await crypto.decryptJson(
      dek: dek,
      uid: uid,
      collectionPath: 'reconciliations',
      docId: snap.id,
      envelopeBase64: data['ct'] as String,
    );
    final topDate = data['date'] as String? ?? '';
    final topMonth = data['monthKey'] as String? ?? '';
    final innerDate = map['date'] as String? ?? '';
    final innerMonth = map['monthKey'] as String? ?? '';
    if (innerDate != snap.id || innerDate != topDate || innerMonth != topMonth) {
      throw const CryptoAuthenticationException(
        'Reconciliation date/monthKey metadata tampering detected',
      );
    }
    final rawCounts = (map['noteCounts'] as Map?) ?? const {};
    final parsedCounts = <int, int>{
      for (final d in kMilanDenominationsTaka) d: 0,
    };
    for (final entry in rawCounts.entries) {
      final denom = int.tryParse(entry.key.toString());
      if (denom != null && parsedCounts.containsKey(denom)) {
        parsedCounts[denom] = (entry.value as num?)?.toInt() ?? 0;
      }
    }
    final createdMs = (map['createdAtMs'] as num?)?.toInt();
    final createdAt = createdMs != null
        ? DateTime.fromMillisecondsSinceEpoch(createdMs)
        : (data['updatedAt'] is Timestamp
              ? (data['updatedAt'] as Timestamp).toDate()
              : DateTime.fromMillisecondsSinceEpoch(0));
    return ReconciliationRecord(
      date: innerDate,
      monthKey: innerMonth,
      bookPaisa: (map['bookPaisa'] as num?)?.toInt() ?? 0,
      countedPaisa: (map['countedPaisa'] as num?)?.toInt() ?? 0,
      adjustmentPaisa: (map['adjustmentPaisa'] as num?)?.toInt() ?? 0,
      sealed: map['sealed'] as bool? ?? false,
      noteCounts: parsedCounts,
      createdAt: createdAt,
    );
  }

  // ---------------- listItems/{itemId} ----------------
  static Future<Map<String, dynamic>> encodeBazarItem({
    required KhataCryptoService crypto,
    required KhataDek dek,
    required String uid,
    required BazarListItem item,
  }) async {
    final payload = <String, dynamic>{
      'name': item.name,
      'estimatePaisa': item.estimatePaisa,
      'checked': item.checked,
      'createdAtMs': item.createdAt.millisecondsSinceEpoch,
    };
    final ct = await crypto.encryptJson(
      dek: dek,
      uid: uid,
      collectionPath: 'listItems',
      docId: item.id,
      payload: payload,
    );
    return {
      'v': kSchemaVersionV2,
      'ct': ct,
      'createdAt': Timestamp.fromDate(item.createdAt),
    };
  }

  static Future<BazarListItem> decodeBazarItem({
    required KhataCryptoService crypto,
    required KhataDek dek,
    required String uid,
    required DocumentSnapshot<Map<String, dynamic>> snap,
  }) async {
    final data = snap.data() ?? const <String, dynamic>{};
    final v = (data['v'] as num?)?.toInt();
    if (v != kSchemaVersionV2) {
      return BazarListItem.fromFirestore(snap);
    }
    final map = await crypto.decryptJson(
      dek: dek,
      uid: uid,
      collectionPath: 'listItems',
      docId: snap.id,
      envelopeBase64: data['ct'] as String,
    );
    final createdMs = (map['createdAtMs'] as num?)?.toInt();
    final created = createdMs != null
        ? DateTime.fromMillisecondsSinceEpoch(createdMs)
        : (data['createdAt'] is Timestamp
              ? (data['createdAt'] as Timestamp).toDate()
              : DateTime.fromMillisecondsSinceEpoch(0));
    final rawEst = map['estimatePaisa'];
    return BazarListItem(
      id: snap.id,
      name: map['name'] as String? ?? '',
      estimatePaisa: rawEst is num ? rawEst.toInt() : null,
      checked: map['checked'] as bool? ?? false,
      createdAt: created,
    );
  }
}
