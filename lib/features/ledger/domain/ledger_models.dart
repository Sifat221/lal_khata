import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../../l10n/app_localizations.dart';

enum EntryType {
  joma('joma'),
  khoroch('khoroch');

  const EntryType(this.value);
  final String value;

  static EntryType fromString(String raw) {
    return raw == 'joma' ? EntryType.joma : EntryType.khoroch;
  }
}

enum PaymentSource {
  cash('cash'),
  bkash('bkash'),
  card('card');

  const PaymentSource(this.value);
  final String value;

  static PaymentSource fromString(String raw) {
    return switch (raw) {
      'bkash' => PaymentSource.bkash,
      'card' => PaymentSource.card,
      _ => PaymentSource.cash,
    };
  }

  String localizedLabel(AppLocalizations l10n) {
    return switch (this) {
      PaymentSource.cash => l10n.sourceCash,
      PaymentSource.bkash => l10n.sourceBkash,
      PaymentSource.card => l10n.sourceCard,
    };
  }
}

enum EntryCategory {
  food('food'),
  transport('transport'),
  bill('bill'),
  education('education'),
  bazar('bazar'),
  medicine('medicine'),
  other('other');

  const EntryCategory(this.value);
  final String value;

  /// Categories shown as selectable chips on the Write screen.
  static const List<EntryCategory> chipValues = [
    EntryCategory.food,
    EntryCategory.transport,
    EntryCategory.bill,
    EntryCategory.education,
    EntryCategory.bazar,
    EntryCategory.medicine,
  ];

  static EntryCategory? tryFromString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    for (final c in EntryCategory.values) {
      if (c.value == raw) return c;
    }
    return EntryCategory.other;
  }

  static EntryCategory fromString(String raw) {
    return tryFromString(raw) ?? EntryCategory.other;
  }

  String localizedLabel(AppLocalizations l10n) {
    return switch (this) {
      EntryCategory.food => l10n.catFood,
      EntryCategory.transport => l10n.catTransport,
      EntryCategory.bill => l10n.catBill,
      EntryCategory.education => l10n.catEducation,
      EntryCategory.bazar => l10n.catBazar,
      EntryCategory.medicine => l10n.catMedicine,
      EntryCategory.other => l10n.catOther,
    };
  }
}

@immutable
class LedgerEntry {
  const LedgerEntry({
    required this.id,
    required this.type,
    required this.amountPaisa,
    required this.description,
    this.category,
    required this.source,
    required this.date,
    required this.monthKey,
    required this.createdAt,
  });

  final String id;
  final EntryType type;
  final int amountPaisa;
  final String description;
  final EntryCategory? category;
  final PaymentSource source;
  final String date; // YYYY-MM-DD
  final String monthKey; // YYYY-MM
  final DateTime createdAt;

  /// Positive for জমা, negative for খরচ.
  int get signedPaisa =>
      type == EntryType.joma ? amountPaisa : -amountPaisa;

  static const Object _unsetCategory = Object();

  LedgerEntry copyWith({
    String? id,
    EntryType? type,
    int? amountPaisa,
    String? description,
    Object? category = _unsetCategory,
    PaymentSource? source,
    String? date,
    String? monthKey,
    DateTime? createdAt,
  }) {
    return LedgerEntry(
      id: id ?? this.id,
      type: type ?? this.type,
      amountPaisa: amountPaisa ?? this.amountPaisa,
      description: description ?? this.description,
      category: identical(category, _unsetCategory)
          ? this.category
          : category as EntryCategory?,
      source: source ?? this.source,
      date: date ?? this.date,
      monthKey: monthKey ?? this.monthKey,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toFirestore() {
    return {
      'type': type.value,
      'amountPaisa': amountPaisa,
      'description': description,
      'category': category?.value ?? '',
      'source': source.value,
      'date': date,
      'monthKey': monthKey,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  factory LedgerEntry.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? const <String, dynamic>{};
    final created = data['createdAt'];
    final createdAt = created is Timestamp
        ? created.toDate()
        : DateTime.fromMillisecondsSinceEpoch(0);
    return LedgerEntry(
      id: doc.id,
      type: EntryType.fromString(data['type'] as String? ?? 'khoroch'),
      amountPaisa: (data['amountPaisa'] as num?)?.toInt() ?? 0,
      description: data['description'] as String? ?? '',
      category: EntryCategory.tryFromString(data['category'] as String?),
      source: PaymentSource.fromString(data['source'] as String? ?? 'cash'),
      date: data['date'] as String? ?? '',
      monthKey: data['monthKey'] as String? ?? '',
      createdAt: createdAt,
    );
  }
}

/// Incremental delta applied to `monthSummaries/{monthKey}` via `FieldValue.increment`.
@immutable
class MonthSummaryDelta {
  const MonthSummaryDelta({
    required this.monthKey,
    this.totalJomaPaisa = 0,
    this.totalKhorochPaisa = 0,
    this.cashJomaPaisa = 0,
    this.cashKhorochPaisa = 0,
    this.bkashJomaPaisa = 0,
    this.bkashKhorochPaisa = 0,
    this.cardJomaPaisa = 0,
    this.cardKhorochPaisa = 0,
    this.entryCount = 0,
  });

  final String monthKey;
  final int totalJomaPaisa;
  final int totalKhorochPaisa;
  final int cashJomaPaisa;
  final int cashKhorochPaisa;
  final int bkashJomaPaisa;
  final int bkashKhorochPaisa;
  final int cardJomaPaisa;
  final int cardKhorochPaisa;
  final int entryCount;

  bool get isZero =>
      totalJomaPaisa == 0 &&
      totalKhorochPaisa == 0 &&
      cashJomaPaisa == 0 &&
      cashKhorochPaisa == 0 &&
      bkashJomaPaisa == 0 &&
      bkashKhorochPaisa == 0 &&
      cardJomaPaisa == 0 &&
      cardKhorochPaisa == 0 &&
      entryCount == 0;

  factory MonthSummaryDelta.forEntry(LedgerEntry entry, {required int sign}) {
    final delta = entry.amountPaisa * sign;
    final isJoma = entry.type == EntryType.joma;
    return MonthSummaryDelta(
      monthKey: entry.monthKey,
      totalJomaPaisa: isJoma ? delta : 0,
      totalKhorochPaisa: isJoma ? 0 : delta,
      cashJomaPaisa: isJoma && entry.source == PaymentSource.cash ? delta : 0,
      cashKhorochPaisa:
          !isJoma && entry.source == PaymentSource.cash ? delta : 0,
      bkashJomaPaisa: isJoma && entry.source == PaymentSource.bkash ? delta : 0,
      bkashKhorochPaisa:
          !isJoma && entry.source == PaymentSource.bkash ? delta : 0,
      cardJomaPaisa: isJoma && entry.source == PaymentSource.card ? delta : 0,
      cardKhorochPaisa:
          !isJoma && entry.source == PaymentSource.card ? delta : 0,
      entryCount: sign,
    );
  }

  MonthSummaryDelta operator +(MonthSummaryDelta other) {
    assert(monthKey == other.monthKey);
    return MonthSummaryDelta(
      monthKey: monthKey,
      totalJomaPaisa: totalJomaPaisa + other.totalJomaPaisa,
      totalKhorochPaisa: totalKhorochPaisa + other.totalKhorochPaisa,
      cashJomaPaisa: cashJomaPaisa + other.cashJomaPaisa,
      cashKhorochPaisa: cashKhorochPaisa + other.cashKhorochPaisa,
      bkashJomaPaisa: bkashJomaPaisa + other.bkashJomaPaisa,
      bkashKhorochPaisa: bkashKhorochPaisa + other.bkashKhorochPaisa,
      cardJomaPaisa: cardJomaPaisa + other.cardJomaPaisa,
      cardKhorochPaisa: cardKhorochPaisa + other.cardKhorochPaisa,
      entryCount: entryCount + other.entryCount,
    );
  }

  Map<String, Object?> toFirestoreIncrementPayload() {
    final map = <String, Object?>{
      'monthKey': monthKey,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (entryCount != 0) map['entryCount'] = FieldValue.increment(entryCount);
    if (totalJomaPaisa != 0) {
      map['totalJomaPaisa'] = FieldValue.increment(totalJomaPaisa);
    }
    if (totalKhorochPaisa != 0) {
      map['totalKhorochPaisa'] = FieldValue.increment(totalKhorochPaisa);
    }
    if (cashJomaPaisa != 0) {
      map['cashJomaPaisa'] = FieldValue.increment(cashJomaPaisa);
    }
    if (cashKhorochPaisa != 0) {
      map['cashKhorochPaisa'] = FieldValue.increment(cashKhorochPaisa);
    }
    if (bkashJomaPaisa != 0) {
      map['bkashJomaPaisa'] = FieldValue.increment(bkashJomaPaisa);
    }
    if (bkashKhorochPaisa != 0) {
      map['bkashKhorochPaisa'] = FieldValue.increment(bkashKhorochPaisa);
    }
    if (cardJomaPaisa != 0) {
      map['cardJomaPaisa'] = FieldValue.increment(cardJomaPaisa);
    }
    if (cardKhorochPaisa != 0) {
      map['cardKhorochPaisa'] = FieldValue.increment(cardKhorochPaisa);
    }
    return map;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is MonthSummaryDelta &&
            other.monthKey == monthKey &&
            other.totalJomaPaisa == totalJomaPaisa &&
            other.totalKhorochPaisa == totalKhorochPaisa &&
            other.cashJomaPaisa == cashJomaPaisa &&
            other.cashKhorochPaisa == cashKhorochPaisa &&
            other.bkashJomaPaisa == bkashJomaPaisa &&
            other.bkashKhorochPaisa == bkashKhorochPaisa &&
            other.cardJomaPaisa == cardJomaPaisa &&
            other.cardKhorochPaisa == cardKhorochPaisa &&
            other.entryCount == entryCount;
  }

  @override
  int get hashCode => Object.hash(
    monthKey,
    totalJomaPaisa,
    totalKhorochPaisa,
    cashJomaPaisa,
    cashKhorochPaisa,
    bkashJomaPaisa,
    bkashKhorochPaisa,
    cardJomaPaisa,
    cardKhorochPaisa,
    entryCount,
  );
}

@immutable
class MonthSummary {
  const MonthSummary({
    required this.monthKey,
    this.totalJomaPaisa = 0,
    this.totalKhorochPaisa = 0,
    this.cashJomaPaisa = 0,
    this.cashKhorochPaisa = 0,
    this.bkashJomaPaisa = 0,
    this.bkashKhorochPaisa = 0,
    this.cardJomaPaisa = 0,
    this.cardKhorochPaisa = 0,
    this.entryCount = 0,
  });

  final String monthKey;
  final int totalJomaPaisa;
  final int totalKhorochPaisa;
  final int cashJomaPaisa;
  final int cashKhorochPaisa;
  final int bkashJomaPaisa;
  final int bkashKhorochPaisa;
  final int cardJomaPaisa;
  final int cardKhorochPaisa;
  final int entryCount;

  int get netPaisa => totalJomaPaisa - totalKhorochPaisa;
  int get cashNetPaisa => cashJomaPaisa - cashKhorochPaisa;

  MonthSummary applyDelta(MonthSummaryDelta delta) {
    assert(delta.monthKey == monthKey);
    return MonthSummary(
      monthKey: monthKey,
      totalJomaPaisa: totalJomaPaisa + delta.totalJomaPaisa,
      totalKhorochPaisa: totalKhorochPaisa + delta.totalKhorochPaisa,
      cashJomaPaisa: cashJomaPaisa + delta.cashJomaPaisa,
      cashKhorochPaisa: cashKhorochPaisa + delta.cashKhorochPaisa,
      bkashJomaPaisa: bkashJomaPaisa + delta.bkashJomaPaisa,
      bkashKhorochPaisa: bkashKhorochPaisa + delta.bkashKhorochPaisa,
      cardJomaPaisa: cardJomaPaisa + delta.cardJomaPaisa,
      cardKhorochPaisa: cardKhorochPaisa + delta.cardKhorochPaisa,
      entryCount: entryCount + delta.entryCount,
    );
  }

  MonthSummary applyEntryDelta(LedgerEntry entry, {required int sign}) {
    return applyDelta(MonthSummaryDelta.forEntry(entry, sign: sign));
  }

  Map<String, Object?> toFirestore() {
    return {
      'monthKey': monthKey,
      'totalJomaPaisa': totalJomaPaisa,
      'totalKhorochPaisa': totalKhorochPaisa,
      'cashJomaPaisa': cashJomaPaisa,
      'cashKhorochPaisa': cashKhorochPaisa,
      'bkashJomaPaisa': bkashJomaPaisa,
      'bkashKhorochPaisa': bkashKhorochPaisa,
      'cardJomaPaisa': cardJomaPaisa,
      'cardKhorochPaisa': cardKhorochPaisa,
      'entryCount': entryCount,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  factory MonthSummary.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? const <String, dynamic>{};
    return MonthSummary(
      monthKey: data['monthKey'] as String? ?? doc.id,
      totalJomaPaisa: (data['totalJomaPaisa'] as num?)?.toInt() ?? 0,
      totalKhorochPaisa: (data['totalKhorochPaisa'] as num?)?.toInt() ?? 0,
      cashJomaPaisa: (data['cashJomaPaisa'] as num?)?.toInt() ?? 0,
      cashKhorochPaisa: (data['cashKhorochPaisa'] as num?)?.toInt() ?? 0,
      bkashJomaPaisa: (data['bkashJomaPaisa'] as num?)?.toInt() ?? 0,
      bkashKhorochPaisa: (data['bkashKhorochPaisa'] as num?)?.toInt() ?? 0,
      cardJomaPaisa: (data['cardJomaPaisa'] as num?)?.toInt() ?? 0,
      cardKhorochPaisa: (data['cardKhorochPaisa'] as num?)?.toInt() ?? 0,
      entryCount: (data['entryCount'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is MonthSummary &&
            other.monthKey == monthKey &&
            other.totalJomaPaisa == totalJomaPaisa &&
            other.totalKhorochPaisa == totalKhorochPaisa &&
            other.cashJomaPaisa == cashJomaPaisa &&
            other.cashKhorochPaisa == cashKhorochPaisa &&
            other.bkashJomaPaisa == bkashJomaPaisa &&
            other.bkashKhorochPaisa == bkashKhorochPaisa &&
            other.cardJomaPaisa == cardJomaPaisa &&
            other.cardKhorochPaisa == cardKhorochPaisa &&
            other.entryCount == entryCount;
  }

  @override
  int get hashCode => Object.hash(
    monthKey,
    totalJomaPaisa,
    totalKhorochPaisa,
    cashJomaPaisa,
    cashKhorochPaisa,
    bkashJomaPaisa,
    bkashKhorochPaisa,
    cardJomaPaisa,
    cardKhorochPaisa,
    entryCount,
  );
}

@immutable
class UserLedgerProfile {
  const UserLedgerProfile({
    this.displayName = '',
    this.openingCashPaisa = 0,
    this.openingBkashPaisa = 0,
    this.openingCardPaisa = 0,
    this.openingDate = '',
  });

  final String displayName;
  final int openingCashPaisa;
  final int openingBkashPaisa;
  final int openingCardPaisa;

  /// `YYYY-MM-DD` date when the khata was opened (empty if unset on older profiles).
  final String openingDate;

  int get openingTotalPaisa =>
      openingCashPaisa + openingBkashPaisa + openingCardPaisa;

  UserLedgerProfile copyWith({
    String? displayName,
    int? openingCashPaisa,
    int? openingBkashPaisa,
    int? openingCardPaisa,
    String? openingDate,
  }) {
    return UserLedgerProfile(
      displayName: displayName ?? this.displayName,
      openingCashPaisa: openingCashPaisa ?? this.openingCashPaisa,
      openingBkashPaisa: openingBkashPaisa ?? this.openingBkashPaisa,
      openingCardPaisa: openingCardPaisa ?? this.openingCardPaisa,
      openingDate: openingDate ?? this.openingDate,
    );
  }

  Map<String, Object?> toFirestore() {
    return {
      'displayName': displayName,
      'openingCashPaisa': openingCashPaisa,
      'openingBkashPaisa': openingBkashPaisa,
      'openingCardPaisa': openingCardPaisa,
      if (openingDate.isNotEmpty) 'openingDate': openingDate,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  factory UserLedgerProfile.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? const <String, dynamic>{};
    return UserLedgerProfile(
      displayName: data['displayName'] as String? ?? '',
      openingCashPaisa: (data['openingCashPaisa'] as num?)?.toInt() ?? 0,
      openingBkashPaisa: (data['openingBkashPaisa'] as num?)?.toInt() ?? 0,
      openingCardPaisa: (data['openingCardPaisa'] as num?)?.toInt() ?? 0,
      openingDate: data['openingDate'] as String? ?? '',
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is UserLedgerProfile &&
            other.displayName == displayName &&
            other.openingCashPaisa == openingCashPaisa &&
            other.openingBkashPaisa == openingBkashPaisa &&
            other.openingCardPaisa == openingCardPaisa &&
            other.openingDate == openingDate;
  }

  @override
  int get hashCode => Object.hash(
    displayName,
    openingCashPaisa,
    openingBkashPaisa,
    openingCardPaisa,
    openingDate,
  );
}

@immutable
class CategoryBreakdownRow {
  const CategoryBreakdownRow({
    required this.category,
    required this.count,
    required this.totalPaisa,
    required this.percent,
  });

  final EntryCategory category;
  final int count;
  final int totalPaisa;

  /// Rounded integer percentage of the month's total খরচ (`0..100`).
  final int percent;
}

@immutable
class MonthReport {
  const MonthReport({
    required this.monthKey,
    required this.openingCarryPaisa,
    required this.totalJomaPaisa,
    required this.totalKhorochPaisa,
    required this.closingCarryPaisa,
    required this.cashJomaPaisa,
    required this.cashKhorochPaisa,
    required this.bkashJomaPaisa,
    required this.bkashKhorochPaisa,
    required this.cardJomaPaisa,
    required this.cardKhorochPaisa,
    required this.entryCount,
    required this.expenseCategories,
  });

  final String monthKey;
  final int openingCarryPaisa;
  final int totalJomaPaisa;
  final int totalKhorochPaisa;
  final int closingCarryPaisa;
  final int cashJomaPaisa;
  final int cashKhorochPaisa;
  final int bkashJomaPaisa;
  final int bkashKhorochPaisa;
  final int cardJomaPaisa;
  final int cardKhorochPaisa;
  final int entryCount;
  final List<CategoryBreakdownRow> expenseCategories;

  bool get isEmpty => entryCount == 0 && expenseCategories.isEmpty;

  int get totalExpenseCount =>
      expenseCategories.fold<int>(0, (acc, row) => acc + row.count);
}
