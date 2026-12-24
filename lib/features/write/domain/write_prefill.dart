import 'package:flutter/foundation.dart';

import '../../ledger/domain/ledger_models.dart';

/// Optional prefill payload passed via `GoRouter` `extra` into `/write`
/// (used by C3 `বাজারের ফর্দ` handoff).
@immutable
class WritePrefill {
  const WritePrefill({
    required this.type,
    this.category,
    this.source,
    this.amountPaisa,
    this.description,
    this.checkedListItemIds = const [],
  });

  final EntryType type;
  final EntryCategory? category;
  final PaymentSource? source;
  final int? amountPaisa;
  final String? description;
  final List<String> checkedListItemIds;
}
