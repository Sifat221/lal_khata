import 'package:flutter/foundation.dart';

import '../../../core/utils/bangla_formatters.dart';
import '../../ledger/domain/ledger_models.dart';

@immutable
class ParsedMobileMoneySms {
  const ParsedMobileMoneySms({
    required this.type,
    required this.amountPaisa,
    this.counterpartyNumber,
  });

  final EntryType type;
  final int amountPaisa;
  final String? counterpartyNumber;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ParsedMobileMoneySms &&
            other.type == type &&
            other.amountPaisa == amountPaisa &&
            other.counterpartyNumber == counterpartyNumber;
  }

  @override
  int get hashCode => Object.hash(type, amountPaisa, counterpartyNumber);
}

final RegExp _whitespaceRegex = RegExp(r'\s+');

final RegExp _feeSegmentRegex = RegExp(
  r'(?:\b(?:fee|charge|vat|comm(?:ission)?)\b|ফি|চার্জ|ভ্যাট)\s*[:\-]?\s*(?:tk\.?|bdt|৳)?\s*[0-9০-৯][0-9০-৯,]*(?:\.[0-9০-৯]{1,2})?\s*(?:tk\.?|bdt|taka|টাকা|৳)?',
  caseSensitive: false,
);

final RegExp _balanceSegmentRegex = RegExp(
  r'(?:\b(?:(?:new|current|available|ac|a/c)\s+)?bal(?:ance)?\b|ব্যালেন্স)\s*[:\-]?\s*(?:tk\.?|bdt|৳)?\s*[0-9০-৯][0-9০-৯,]*(?:\.[0-9০-৯]{1,2})?\s*(?:tk\.?|bdt|taka|টাকা|৳)?',
  caseSensitive: false,
);

final RegExp _currencyAmountRegex = RegExp(
  r'(?:(?:tk\.?|bdt)\s*|৳\s*)([0-9০-৯][0-9০-৯,]*(?:\.[0-9০-৯]{1,2})?)|([0-9০-৯][0-9০-৯,]*(?:\.[0-9০-৯]{1,2})?)\s*(?:tk\.?|bdt|taka|টাকা|৳)',
  caseSensitive: false,
);

final RegExp _counterpartyWithContextRegex = RegExp(
  r'(?:\b(?:from|to|a/c|account|sender|receiver|uddokta|agent|no\.?|number)\b|নম্বর)\s*[:\-]?\s*(?:\+?88)?[\s\-]?(01[3-9]\d[\s\-]?\d{3}[\s\-]?\d{4,5})(?!\d)',
  caseSensitive: false,
);

final RegExp _anyBdMobileRegex = RegExp(
  r'(?<!\d)(?:\+?88)?(01[3-9]\d[\s\-]?\d{3}[\s\-]?\d{4,5})(?!\d)',
);

/// Pure parser for pasted mobile-money SMS text (bKash, Nagad, Rocket).
///
/// - Money in (`received`, `Cash In`, `Refund`, `Add Money`, `Deposit`) -> [EntryType.joma]
/// - Money out (`Send Money`, `Cash Out`, `Payment`, `Mobile Recharge`, `Bill`, `Withdraw`) -> [EntryType.khoroch]
/// - Ignores Fee/Charge/Commission and Balance figures so they are never taken as the amount.
/// - Returns `null` when unsure (no recognized transaction keyword, 0 amounts, or 2+ ambiguous amounts).
ParsedMobileMoneySms? parseMobileMoneySms(String raw) {
  final normalized = raw.replaceAll(_whitespaceRegex, ' ').trim();
  if (normalized.isEmpty) return null;

  final type = _detectType(normalized);
  if (type == null) return null;

  final counterparty = _extractCounterpartyNumber(normalized);

  // Mask fee/charge, balance, and account/phone number clauses before scanning
  // for the primary transaction amount (prevents e.g. "A/C:017... BDT 1,500"
  // from pairing the account number with the following currency token).
  final scrubbed = normalized
      .replaceAll(_feeSegmentRegex, ' ')
      .replaceAll(_balanceSegmentRegex, ' ')
      .replaceAll(_counterpartyWithContextRegex, ' ')
      .replaceAll(_anyBdMobileRegex, ' ');

  final matches = _currencyAmountRegex.allMatches(scrubbed).toList();
  // Never guess if zero or multiple ambiguous transaction amounts remain.
  if (matches.length != 1) return null;

  final match = matches.single;
  final rawNumber = match.group(1) ?? match.group(2) ?? '';
  final amountPaisa = BanglaFormatters.parseTakaToPaisa(rawNumber);
  if (amountPaisa <= 0) return null;

  return ParsedMobileMoneySms(
    type: type,
    amountPaisa: amountPaisa,
    counterpartyNumber: counterparty,
  );
}

EntryType? _detectType(String text) {
  final lower = text.toLowerCase();

  // Check multi-word phrases first so e.g. "Cash In" or "Mobile Recharge" win cleanly.
  if (RegExp(r'\bcash\s*-?\s*in\b').hasMatch(lower) ||
      text.contains('ক্যাশ ইন')) {
    return EntryType.joma;
  }
  if (RegExp(r'\bcash\s*-?\s*out\b').hasMatch(lower) ||
      text.contains('ক্যাশ আউট')) {
    return EntryType.khoroch;
  }
  if (RegExp(r'\bsend\s+money\b').hasMatch(lower) ||
      text.contains('পাঠালেন')) {
    return EntryType.khoroch;
  }
  if (RegExp(r'\bmobile\s+recharge\b').hasMatch(lower) ||
      RegExp(r'\brecharge\b').hasMatch(lower)) {
    return EntryType.khoroch;
  }
  if (RegExp(r'\badd\s+money\b').hasMatch(lower) ||
      RegExp(r'\bdeposit\b').hasMatch(lower)) {
    return EntryType.joma;
  }
  if (RegExp(r'\brefund\b').hasMatch(lower)) {
    return EntryType.joma;
  }
  if (RegExp(r'\bpayment\b').hasMatch(lower) ||
      RegExp(r'\bwithdraw\b').hasMatch(lower)) {
    return EntryType.khoroch;
  }
  if (RegExp(r'\bbill\b').hasMatch(lower)) {
    return EntryType.khoroch;
  }
  if (RegExp(r'\breceived\b').hasMatch(lower) || text.contains('পেলেন')) {
    return EntryType.joma;
  }

  return null;
}

String? _extractCounterpartyNumber(String text) {
  final ctxMatch = _counterpartyWithContextRegex.firstMatch(text);
  final raw = ctxMatch?.group(1) ?? _anyBdMobileRegex.firstMatch(text)?.group(1);
  if (raw == null) return null;
  final digitsOnly = raw.replaceAll(RegExp(r'[^0-9]'), '');
  // Standard BD mobile (11 digits) or Rocket A/C with check digit (12 digits).
  return (digitsOnly.length == 11 || digitsOnly.length == 12)
      ? digitsOnly
      : null;
}
