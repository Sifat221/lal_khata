import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

enum BakiDirection {
  pabo('pabo'),
  debo('debo');

  const BakiDirection(this.value);
  final String value;

  static BakiDirection fromString(String raw) {
    return raw == 'debo' ? BakiDirection.debo : BakiDirection.pabo;
  }
}

enum BakiFilter { all, pabo, debo }

enum BakiTxnKind {
  pabo('pabo'),
  debo('debo'),
  received('received'),
  paid('paid');

  const BakiTxnKind(this.value);
  final String value;

  static BakiTxnKind fromString(String raw) {
    return BakiTxnKind.values.firstWhere(
      (k) => k.value == raw,
      orElse: () => BakiTxnKind.pabo,
    );
  }
}

@immutable
class BakiPerson {
  const BakiPerson({
    required this.id,
    required this.name,
    this.phone = '',
    this.note = '',
    required this.netBalancePaisa,
    required this.firstTxnDate,
    required this.lastTxnDate,
    this.isOngoing = false,
    this.archived = false,
  });

  final String id;
  final String name;
  final String phone;
  final String note;

  /// Signed integer poisha:
  /// - `> 0` means receivable (`পাবো`)
  /// - `< 0` means payable (`দেবো`)
  /// - `0` means settled
  final int netBalancePaisa;
  final String firstTxnDate; // YYYY-MM-DD
  final String lastTxnDate; // YYYY-MM-DD
  final bool isOngoing;
  final bool archived;

  BakiDirection get direction =>
      netBalancePaisa >= 0 ? BakiDirection.pabo : BakiDirection.debo;

  int get absBalancePaisa => netBalancePaisa.abs();
  bool get isSettled => netBalancePaisa == 0;
  bool get hasPhone => phone.trim().isNotEmpty;

  BakiPerson copyWith({
    String? id,
    String? name,
    String? phone,
    String? note,
    int? netBalancePaisa,
    String? firstTxnDate,
    String? lastTxnDate,
    bool? isOngoing,
    bool? archived,
  }) {
    return BakiPerson(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      note: note ?? this.note,
      netBalancePaisa: netBalancePaisa ?? this.netBalancePaisa,
      firstTxnDate: firstTxnDate ?? this.firstTxnDate,
      lastTxnDate: lastTxnDate ?? this.lastTxnDate,
      isOngoing: isOngoing ?? this.isOngoing,
      archived: archived ?? this.archived,
    );
  }

  Map<String, Object?> toFirestore() {
    return {
      'name': name,
      'phone': phone,
      'note': note,
      'netBalancePaisa': netBalancePaisa,
      'firstTxnDate': firstTxnDate,
      'lastTxnDate': lastTxnDate,
      'isOngoing': isOngoing,
      'archived': archived,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  factory BakiPerson.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? const <String, dynamic>{};
    return BakiPerson(
      id: doc.id,
      name: data['name'] as String? ?? '',
      phone: data['phone'] as String? ?? '',
      note: data['note'] as String? ?? '',
      netBalancePaisa: (data['netBalancePaisa'] as num?)?.toInt() ?? 0,
      firstTxnDate: data['firstTxnDate'] as String? ?? '',
      lastTxnDate: data['lastTxnDate'] as String? ?? '',
      isOngoing: data['isOngoing'] as bool? ?? false,
      archived: data['archived'] as bool? ?? false,
    );
  }
}

@immutable
class BakiTxn {
  const BakiTxn({
    required this.id,
    required this.amountPaisa,
    required this.deltaPaisa,
    required this.kind,
    required this.description,
    required this.date,
    required this.createdAt,
    this.ledgerEntryId,
  });

  final String id;
  final int amountPaisa;
  final int deltaPaisa;
  final BakiTxnKind kind;
  final String description;
  final String date; // YYYY-MM-DD
  final DateTime createdAt;

  /// Optional ID of the linked document in `users/{uid}/entries/{id}` created
  /// when "আজকের খাতাতেও লিখুন" was ON during settlement.
  final String? ledgerEntryId;

  bool get hasLinkedLedgerEntry =>
      ledgerEntryId != null && ledgerEntryId!.isNotEmpty;

  Map<String, Object?> toFirestore() {
    return {
      'amountPaisa': amountPaisa,
      'deltaPaisa': deltaPaisa,
      'kind': kind.value,
      'description': description,
      'date': date,
      'createdAt': Timestamp.fromDate(createdAt),
      if (ledgerEntryId != null && ledgerEntryId!.isNotEmpty)
        'ledgerEntryId': ledgerEntryId,
    };
  }

  factory BakiTxn.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const <String, dynamic>{};
    final created = data['createdAt'];
    final rawLinkedId = data['ledgerEntryId'] as String?;
    return BakiTxn(
      id: doc.id,
      amountPaisa: (data['amountPaisa'] as num?)?.toInt() ?? 0,
      deltaPaisa: (data['deltaPaisa'] as num?)?.toInt() ?? 0,
      kind: BakiTxnKind.fromString(data['kind'] as String? ?? 'pabo'),
      description: data['description'] as String? ?? '',
      date: data['date'] as String? ?? '',
      createdAt: created is Timestamp
          ? created.toDate()
          : DateTime.fromMillisecondsSinceEpoch(0),
      ledgerEntryId: (rawLinkedId != null && rawLinkedId.isNotEmpty)
          ? rawLinkedId
          : null,
    );
  }
}

@immutable
class BakiTotals {
  const BakiTotals({
    required this.totalPaboPaisa,
    required this.totalDeboPaisa,
  });

  final int totalPaboPaisa;
  final int totalDeboPaisa;

  int get netPaisa => totalPaboPaisa - totalDeboPaisa;
}

/// Pure summary of a single person's transaction history.
@immutable
class BakiPersonSummary {
  const BakiPersonSummary({
    required this.netBalancePaisa,
    required this.totalPaboPaisa,
    required this.totalDeboPaisa,
    required this.totalReceivedPaisa,
    required this.totalPaidPaisa,
    required this.txnCount,
    required this.firstTxnDate,
    required this.lastTxnDate,
  });

  final int netBalancePaisa;
  final int totalPaboPaisa;
  final int totalDeboPaisa;
  final int totalReceivedPaisa;
  final int totalPaidPaisa;
  final int txnCount;
  final String firstTxnDate;
  final String lastTxnDate;

  BakiDirection get direction =>
      netBalancePaisa >= 0 ? BakiDirection.pabo : BakiDirection.debo;

  int get absBalancePaisa => netBalancePaisa.abs();
  bool get isSettled => netBalancePaisa == 0;
}

abstract final class BakiCalculator {
  /// Returns the signed balance delta (in integer poisha) for a transaction of
  /// [kind] and positive magnitude [amountPaisa].
  static int signedDeltaForKind(BakiTxnKind kind, int amountPaisa) {
    return switch (kind) {
      BakiTxnKind.pabo => amountPaisa,
      BakiTxnKind.debo => -amountPaisa,
      BakiTxnKind.received => -amountPaisa,
      BakiTxnKind.paid => amountPaisa,
    };
  }

  /// Summarizes a person's [txns] into net balance, totals by kind, and date span.
  static BakiPersonSummary summarizePerson(List<BakiTxn> txns) {
    var net = 0;
    var totalPabo = 0;
    var totalDebo = 0;
    var totalReceived = 0;
    var totalPaid = 0;
    String? firstDate;
    String? lastDate;

    for (final txn in txns) {
      net += txn.deltaPaisa;
      switch (txn.kind) {
        case BakiTxnKind.pabo:
          totalPabo += txn.amountPaisa;
        case BakiTxnKind.debo:
          totalDebo += txn.amountPaisa;
        case BakiTxnKind.received:
          totalReceived += txn.amountPaisa;
        case BakiTxnKind.paid:
          totalPaid += txn.amountPaisa;
      }
      if (txn.date.isNotEmpty) {
        if (firstDate == null || txn.date.compareTo(firstDate) < 0) {
          firstDate = txn.date;
        }
        if (lastDate == null || txn.date.compareTo(lastDate) > 0) {
          lastDate = txn.date;
        }
      }
    }

    return BakiPersonSummary(
      netBalancePaisa: net,
      totalPaboPaisa: totalPabo,
      totalDeboPaisa: totalDebo,
      totalReceivedPaisa: totalReceived,
      totalPaidPaisa: totalPaid,
      txnCount: txns.length,
      firstTxnDate: firstDate ?? '',
      lastTxnDate: lastDate ?? '',
    );
  }

  static BakiTotals computeTotals(List<BakiPerson> people) {
    var pabo = 0;
    var debo = 0;
    for (final p in people) {
      if (p.archived) continue;
      if (p.netBalancePaisa > 0) {
        pabo += p.netBalancePaisa;
      } else if (p.netBalancePaisa < 0) {
        debo += -p.netBalancePaisa;
      }
    }
    return BakiTotals(totalPaboPaisa: pabo, totalDeboPaisa: debo);
  }

  static List<BakiPerson> filterPeople(
    List<BakiPerson> people,
    BakiFilter filter,
  ) {
    return people.where((p) {
      if (p.archived || p.isSettled) return false;
      return switch (filter) {
        BakiFilter.all => true,
        BakiFilter.pabo => p.netBalancePaisa > 0,
        BakiFilter.debo => p.netBalancePaisa < 0,
      };
    }).toList();
  }
}
