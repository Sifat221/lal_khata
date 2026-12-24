import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

@immutable
class BazarListItem {
  const BazarListItem({
    required this.id,
    required this.name,
    this.estimatePaisa,
    this.checked = false,
    required this.createdAt,
  });

  final String id;
  final String name; // 1..80 chars
  final int? estimatePaisa; // null or int >= 0
  final bool checked;
  final DateTime createdAt;

  static const Object _unsetEstimate = Object();

  BazarListItem copyWith({
    String? id,
    String? name,
    Object? estimatePaisa = _unsetEstimate,
    bool? checked,
    DateTime? createdAt,
  }) {
    return BazarListItem(
      id: id ?? this.id,
      name: name ?? this.name,
      estimatePaisa: identical(estimatePaisa, _unsetEstimate)
          ? this.estimatePaisa
          : estimatePaisa as int?,
      checked: checked ?? this.checked,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toFirestore() {
    return {
      'name': name,
      'estimatePaisa': estimatePaisa,
      'checked': checked,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  factory BazarListItem.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? const <String, dynamic>{};
    final created = data['createdAt'];
    final rawEst = data['estimatePaisa'];
    return BazarListItem(
      id: doc.id,
      name: data['name'] as String? ?? '',
      estimatePaisa: rawEst is num ? rawEst.toInt() : null,
      checked: data['checked'] as bool? ?? false,
      createdAt: created is Timestamp
          ? created.toDate()
          : DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

abstract final class BazarListCalculator {
  static const int maxDescriptionLength = 200;

  /// Sum of `estimatePaisa` across ALL items that have an estimated price.
  static int estimatedTotalPaisa(List<BazarListItem> items) {
    var total = 0;
    for (final item in items) {
      final est = item.estimatePaisa;
      if (est != null && est > 0) {
        total += est;
      }
    }
    return total;
  }

  /// Sum of `estimatePaisa` across CHECKED items that have an estimated price.
  static int checkedTotalPaisa(List<BazarListItem> items) {
    var total = 0;
    for (final item in items) {
      if (!item.checked) continue;
      final est = item.estimatePaisa;
      if (est != null && est > 0) {
        total += est;
      }
    }
    return total;
  }

  /// Joins checked item names with `", "` and truncates cleanly to at most 200 chars.
  static String buildPrefilledDescription(List<BazarListItem> checkedItems) {
    final joined = checkedItems
        .map((item) => item.name.trim())
        .where((name) => name.isNotEmpty)
        .join(', ');
    if (joined.length <= maxDescriptionLength) return joined;
    return joined.substring(0, maxDescriptionLength);
  }
}
