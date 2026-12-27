import 'dart:convert';

import 'package:flutter/foundation.dart' show immutable;

import '../../../core/utils/date_key.dart';
import '../../baki/domain/baki_models.dart';
import '../../bazar_list/domain/bazar_list_models.dart';
import '../../ledger/domain/ledger_models.dart';
import '../../milan/domain/milan_models.dart';

/// Current JSON backup schema version written by new exports.
/// Migration-era backups omit `backupVersion` and are treated as version 0/1.
const int kCurrentBackupVersion = 1;

/// Hard size limit (10 MiB UTF-8) checked BEFORE JSON decoding to guard memory.
const int kMaxBackupBytes = 10 * 1024 * 1024;

/// Maximum individual amount in poisha (matching Firestore rules: 100 billion poisha).
const int kMaxBackupAmountPaisa = 100000000000;

/// Maximum total records accepted in a single backup file.
const int kMaxBackupRecords = 50000;

enum BackupValidationErrorCode {
  emptyFile,
  fileTooLarge,
  invalidJson,
  unsupportedFormatOrVersion,
  invalidFieldType,
  invalidAmount,
  invalidDate,
  duplicateId,
  brokenReference,
  tooManyRecords,
}

class BackupValidationException implements Exception {
  const BackupValidationException(this.code, this.reason);

  final BackupValidationErrorCode code;

  /// Non-sensitive structural error description (never includes user data).
  final String reason;

  @override
  String toString() => 'BackupValidationException(${code.name}: $reason)';
}

@immutable
class BackupPersonRecord {
  const BackupPersonRecord({
    required this.id,
    required this.name,
    required this.phone,
    required this.note,
    required this.isOngoing,
    required this.archived,
    required this.txns,
  });

  final String id;
  final String name;
  final String phone;
  final String note;
  final bool isOngoing;
  final bool archived;
  final List<BakiTxn> txns;
}

@immutable
class ParsedBackup {
  const ParsedBackup({
    required this.backupVersion,
    required this.exportedAt,
    required this.accountUid,
    required this.profile,
    required this.entries,
    required this.people,
    required this.reconciliations,
    required this.listItems,
    required this.earliestDate,
    required this.latestDate,
  });

  /// `null` for migration-era backups, or `1` for current backups.
  final int? backupVersion;
  final DateTime? exportedAt;
  final String? accountUid;
  final UserLedgerProfile? profile;
  final List<LedgerEntry> entries;
  final List<BackupPersonRecord> people;
  final List<ReconciliationRecord> reconciliations;
  final List<BazarListItem> listItems;

  /// Earliest `YYYY-MM-DD` across entries, Baki txns, and reconciliations.
  final String? earliestDate;

  /// Latest `YYYY-MM-DD` across entries, Baki txns, and reconciliations.
  final String? latestDate;

  int get totalTxnCount => people.fold<int>(0, (sum, p) => sum + p.txns.length);

  int get totalRecordCount =>
      entries.length +
      people.length +
      totalTxnCount +
      reconciliations.length +
      listItems.length;
}

/// Validates and parses an entire Lal Khata JSON backup string BEFORE any
/// database write occurs. Supports both migration-era backups (no `backupVersion`
/// or `accountUid`) and current v1 backups.
abstract final class BackupValidator {
  static const Set<String> _validEntryTypes = {'joma', 'khoroch'};
  static const Set<String> _validSources = {'cash', 'bkash', 'card'};
  static const Set<String> _validCategories = {
    '',
    'food',
    'transport',
    'bill',
    'education',
    'bazar',
    'medicine',
    'other',
  };
  static const Set<String> _validTxnKinds = {
    'pabo',
    'debo',
    'received',
    'paid',
  };
  static final RegExp _datePattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static final RegExp _monthPattern = RegExp(r'^\d{4}-\d{2}$');

  /// Validates that [value] is an existing Gregorian calendar `YYYY-MM-DD` date.
  static bool isValidCalendarDate(String value) {
    if (!_datePattern.hasMatch(value)) return false;
    final y = int.parse(value.substring(0, 4));
    final m = int.parse(value.substring(5, 7));
    final d = int.parse(value.substring(8, 10));
    if (y < 1970 || y > 2200 || m < 1 || m > 12) return false;
    final maxDay = DateKey.daysInMonth(y, m);
    return d >= 1 && d <= maxDay;
  }

  static bool _isValidDocId(Object? raw) {
    return raw is String &&
        raw.isNotEmpty &&
        raw.length <= 128 &&
        !raw.contains('/') &&
        raw != '.' &&
        raw != '..';
  }

  static int _requireStrictInt(
    Object? raw,
    String field, {
    int? min,
    int? max,
  }) {
    // Reject doubles (e.g. 10.5 or 10.0), strings, bools, and nulls.
    if (raw is! int) {
      throw BackupValidationException(
        BackupValidationErrorCode.invalidAmount,
        '$field must be an integer',
      );
    }
    if (min != null && raw < min) {
      throw BackupValidationException(
        BackupValidationErrorCode.invalidAmount,
        '$field out of lower bound',
      );
    }
    if (max != null && raw > max) {
      throw BackupValidationException(
        BackupValidationErrorCode.invalidAmount,
        '$field out of upper bound',
      );
    }
    return raw;
  }

  static String _requireString(
    Object? raw,
    String field, {
    int minTrimmedLen = 0,
    int maxLen = 200,
  }) {
    if (raw is! String) {
      throw BackupValidationException(
        BackupValidationErrorCode.invalidFieldType,
        '$field must be a string',
      );
    }
    final trimmed = raw.trim();
    if (trimmed.length < minTrimmedLen) {
      throw BackupValidationException(
        BackupValidationErrorCode.invalidFieldType,
        '$field must not be empty',
      );
    }
    if (trimmed.length > maxLen) {
      throw BackupValidationException(
        BackupValidationErrorCode.invalidFieldType,
        '$field exceeds max length',
      );
    }
    return trimmed;
  }

  static DateTime _requireIsoDateTime(Object? raw, String field) {
    if (raw is! String || raw.isEmpty) {
      throw BackupValidationException(
        BackupValidationErrorCode.invalidDate,
        '$field must be an ISO-8601 timestamp',
      );
    }
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) {
      throw BackupValidationException(
        BackupValidationErrorCode.invalidDate,
        '$field is not a valid timestamp',
      );
    }
    return parsed;
  }

  static ParsedBackup parseAndValidate(String rawJson) {
    if (rawJson.length > kMaxBackupBytes ||
        utf8.encode(rawJson).length > kMaxBackupBytes) {
      throw const BackupValidationException(
        BackupValidationErrorCode.fileTooLarge,
        'Backup exceeds 10 MiB limit',
      );
    }
    if (rawJson.trim().isEmpty) {
      throw const BackupValidationException(
        BackupValidationErrorCode.emptyFile,
        'Backup content is empty',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } catch (_) {
      throw const BackupValidationException(
        BackupValidationErrorCode.invalidJson,
        'Backup is not valid JSON',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const BackupValidationException(
        BackupValidationErrorCode.unsupportedFormatOrVersion,
        'Root JSON must be an object',
      );
    }

    if (decoded['app'] != 'Lal Khata') {
      throw const BackupValidationException(
        BackupValidationErrorCode.unsupportedFormatOrVersion,
        'Unrecognized backup app header',
      );
    }

    final rawVersion = decoded['backupVersion'];
    int? backupVersion;
    if (rawVersion != null) {
      if (rawVersion is! int || rawVersion != kCurrentBackupVersion) {
        throw const BackupValidationException(
          BackupValidationErrorCode.unsupportedFormatOrVersion,
          'Unsupported backupVersion',
        );
      }
      backupVersion = rawVersion;
    }

    DateTime? exportedAt;
    if (decoded['exportedAt'] != null) {
      exportedAt = _requireIsoDateTime(decoded['exportedAt'], 'exportedAt');
    }

    String? accountUid;
    final rawUid = decoded['accountUid'];
    if (rawUid != null) {
      if (rawUid is! String || rawUid.trim().isEmpty || rawUid.length > 128) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidFieldType,
          'accountUid must be a non-empty string',
        );
      }
      accountUid = rawUid.trim();
    }

    // Required top-level arrays (note: monthSummaries is intentionally ignored).
    for (final key in const [
      'entries',
      'people',
      'reconciliations',
      'listItems',
    ]) {
      if (decoded[key] is! List) {
        throw BackupValidationException(
          BackupValidationErrorCode.invalidFieldType,
          '$key must be a list',
        );
      }
    }

    // 1. Profile (nullable)
    UserLedgerProfile? profile;
    final rawProfile = decoded['profile'];
    if (rawProfile != null) {
      if (rawProfile is! Map<String, dynamic>) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidFieldType,
          'profile must be an object or null',
        );
      }
      final displayName = _requireString(
        rawProfile['displayName'] ?? '',
        'profile.displayName',
        maxLen: 120,
      );
      final openingCash = _requireStrictInt(
        rawProfile['openingCashPaisa'],
        'profile.openingCashPaisa',
        min: -kMaxBackupAmountPaisa,
        max: kMaxBackupAmountPaisa,
      );
      final openingBkash = _requireStrictInt(
        rawProfile['openingBkashPaisa'],
        'profile.openingBkashPaisa',
        min: -kMaxBackupAmountPaisa,
        max: kMaxBackupAmountPaisa,
      );
      final openingCard = _requireStrictInt(
        rawProfile['openingCardPaisa'],
        'profile.openingCardPaisa',
        min: -kMaxBackupAmountPaisa,
        max: kMaxBackupAmountPaisa,
      );
      final rawOpeningDate = rawProfile['openingDate'] ?? '';
      if (rawOpeningDate is! String) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidDate,
          'profile.openingDate must be a string',
        );
      }
      if (rawOpeningDate.isNotEmpty && !isValidCalendarDate(rawOpeningDate)) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidDate,
          'profile.openingDate is invalid',
        );
      }
      profile = UserLedgerProfile(
        displayName: displayName,
        openingCashPaisa: openingCash,
        openingBkashPaisa: openingBkash,
        openingCardPaisa: openingCard,
        openingDate: rawOpeningDate,
      );
    }

    String? earliestDate;
    String? latestDate;
    void trackDate(String dateKey) {
      if (earliestDate == null || dateKey.compareTo(earliestDate!) < 0) {
        earliestDate = dateKey;
      }
      if (latestDate == null || dateKey.compareTo(latestDate!) > 0) {
        latestDate = dateKey;
      }
    }

    var recordCounter = 0;
    void countRecord() {
      recordCounter++;
      if (recordCounter > kMaxBackupRecords) {
        throw const BackupValidationException(
          BackupValidationErrorCode.tooManyRecords,
          'Backup exceeds maximum record count',
        );
      }
    }

    // 2. Entries
    final entries = <LedgerEntry>[];
    final entryIds = <String>{};
    for (final raw in decoded['entries'] as List) {
      countRecord();
      if (raw is! Map<String, dynamic>) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidFieldType,
          'entry must be an object',
        );
      }
      if (!_isValidDocId(raw['id'])) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidFieldType,
          'entry.id is invalid',
        );
      }
      final id = raw['id'] as String;
      if (!entryIds.add(id)) {
        throw const BackupValidationException(
          BackupValidationErrorCode.duplicateId,
          'duplicate entry.id',
        );
      }
      final typeStr = raw['type'];
      if (typeStr is! String || !_validEntryTypes.contains(typeStr)) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidFieldType,
          'entry.type is invalid',
        );
      }
      final amountPaisa = _requireStrictInt(
        raw['amountPaisa'],
        'entry.amountPaisa',
        min: 1,
        max: kMaxBackupAmountPaisa,
      );
      final description = _requireString(
        raw['description'],
        'entry.description',
        minTrimmedLen: 1,
        maxLen: 200,
      );
      final catRaw = raw['category'] ?? '';
      if (catRaw is! String || !_validCategories.contains(catRaw)) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidFieldType,
          'entry.category is invalid',
        );
      }
      final sourceStr = raw['source'];
      if (sourceStr is! String || !_validSources.contains(sourceStr)) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidFieldType,
          'entry.source is invalid',
        );
      }
      final dateStr = raw['date'];
      final monthStr = raw['monthKey'];
      if (dateStr is! String ||
          !isValidCalendarDate(dateStr) ||
          monthStr is! String ||
          !_monthPattern.hasMatch(monthStr) ||
          !dateStr.startsWith('$monthStr-')) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidDate,
          'entry date/monthKey mismatch or invalid',
        );
      }
      final createdAt = _requireIsoDateTime(raw['createdAt'], 'entry.createdAt');
      trackDate(dateStr);
      entries.add(
        LedgerEntry(
          id: id,
          type: EntryType.fromString(typeStr),
          amountPaisa: amountPaisa,
          description: description,
          category: EntryCategory.tryFromString(catRaw),
          source: PaymentSource.fromString(sourceStr),
          date: dateStr,
          monthKey: monthStr,
          createdAt: createdAt,
        ),
      );
    }

    // 3. People & Txns (with cross-reference verification to entries)
    final people = <BackupPersonRecord>[];
    final personIds = <String>{};
    final claimedLedgerEntryIds = <String>{};
    for (final rawP in decoded['people'] as List) {
      countRecord();
      if (rawP is! Map<String, dynamic>) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidFieldType,
          'person must be an object',
        );
      }
      if (!_isValidDocId(rawP['id'])) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidFieldType,
          'person.id is invalid',
        );
      }
      final personId = rawP['id'] as String;
      if (!personIds.add(personId)) {
        throw const BackupValidationException(
          BackupValidationErrorCode.duplicateId,
          'duplicate person.id',
        );
      }
      final name = _requireString(
        rawP['name'],
        'person.name',
        minTrimmedLen: 1,
        maxLen: 120,
      );
      final phone = _requireString(
        rawP['phone'] ?? '',
        'person.phone',
        maxLen: 40,
      );
      final note = _requireString(
        rawP['note'] ?? '',
        'person.note',
        maxLen: 200,
      );
      final isOngoingRaw = rawP['isOngoing'] ?? false;
      final archivedRaw = rawP['archived'] ?? false;
      if (isOngoingRaw is! bool || archivedRaw is! bool) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidFieldType,
          'person boolean flags invalid',
        );
      }
      final rawTxns = rawP['txns'];
      if (rawTxns is! List) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidFieldType,
          'person.txns must be a list',
        );
      }

      final txns = <BakiTxn>[];
      final txnIds = <String>{};
      for (final rawT in rawTxns) {
        countRecord();
        if (rawT is! Map<String, dynamic>) {
          throw const BackupValidationException(
            BackupValidationErrorCode.invalidFieldType,
            'txn must be an object',
          );
        }
        if (!_isValidDocId(rawT['id'])) {
          throw const BackupValidationException(
            BackupValidationErrorCode.invalidFieldType,
            'txn.id is invalid',
          );
        }
        final txnId = rawT['id'] as String;
        if (!txnIds.add(txnId)) {
          throw const BackupValidationException(
            BackupValidationErrorCode.duplicateId,
            'duplicate txn.id under person',
          );
        }
        final amountPaisa = _requireStrictInt(
          rawT['amountPaisa'],
          'txn.amountPaisa',
          min: 1,
          max: kMaxBackupAmountPaisa,
        );
        final kindStr = rawT['kind'];
        if (kindStr is! String || !_validTxnKinds.contains(kindStr)) {
          throw const BackupValidationException(
            BackupValidationErrorCode.invalidFieldType,
            'txn.kind is invalid',
          );
        }
        final kind = BakiTxnKind.fromString(kindStr);
        final deltaPaisa = _requireStrictInt(
          rawT['deltaPaisa'],
          'txn.deltaPaisa',
          min: -kMaxBackupAmountPaisa,
          max: kMaxBackupAmountPaisa,
        );
        final expectedDelta = BakiCalculator.signedDeltaForKind(
          kind,
          amountPaisa,
        );
        if (deltaPaisa != expectedDelta) {
          throw const BackupValidationException(
            BackupValidationErrorCode.invalidAmount,
            'txn.deltaPaisa inconsistent with kind and amountPaisa',
          );
        }
        final desc = _requireString(
          rawT['description'],
          'txn.description',
          minTrimmedLen: 1,
          maxLen: 200,
        );
        final dateStr = rawT['date'];
        if (dateStr is! String || !isValidCalendarDate(dateStr)) {
          throw const BackupValidationException(
            BackupValidationErrorCode.invalidDate,
            'txn.date is invalid',
          );
        }
        final createdAt = _requireIsoDateTime(rawT['createdAt'], 'txn.createdAt');

        String? linkedEntryId;
        if (rawT['ledgerEntryId'] != null) {
          final rawLinked = rawT['ledgerEntryId'];
          if (rawLinked is! String) {
            throw const BackupValidationException(
              BackupValidationErrorCode.invalidFieldType,
              'txn.ledgerEntryId must be a string',
            );
          }
          if (rawLinked.isNotEmpty) {
            if (!entryIds.contains(rawLinked)) {
              throw const BackupValidationException(
                BackupValidationErrorCode.brokenReference,
                'txn.ledgerEntryId references missing entry',
              );
            }
            if (!claimedLedgerEntryIds.add(rawLinked)) {
              throw const BackupValidationException(
                BackupValidationErrorCode.brokenReference,
                'duplicate txn.ledgerEntryId reference',
              );
            }
            linkedEntryId = rawLinked;
          }
        }

        trackDate(dateStr);
        txns.add(
          BakiTxn(
            id: txnId,
            amountPaisa: amountPaisa,
            deltaPaisa: deltaPaisa,
            kind: kind,
            description: desc,
            date: dateStr,
            createdAt: createdAt,
            ledgerEntryId: linkedEntryId,
          ),
        );
      }

      people.add(
        BackupPersonRecord(
          id: personId,
          name: name,
          phone: phone,
          note: note,
          isOngoing: isOngoingRaw,
          archived: archivedRaw,
          txns: List.unmodifiable(txns),
        ),
      );
    }

    // 4. Reconciliations
    final reconciliations = <ReconciliationRecord>[];
    final recDates = <String>{};
    for (final rawR in decoded['reconciliations'] as List) {
      countRecord();
      if (rawR is! Map<String, dynamic>) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidFieldType,
          'reconciliation must be an object',
        );
      }
      final dateStr = rawR['date'];
      final monthStr = rawR['monthKey'];
      if (dateStr is! String ||
          !isValidCalendarDate(dateStr) ||
          monthStr is! String ||
          !_monthPattern.hasMatch(monthStr) ||
          !dateStr.startsWith('$monthStr-')) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidDate,
          'reconciliation date/monthKey invalid',
        );
      }
      if (!recDates.add(dateStr)) {
        throw const BackupValidationException(
          BackupValidationErrorCode.duplicateId,
          'duplicate reconciliation date',
        );
      }
      final bookPaisa = _requireStrictInt(
        rawR['bookPaisa'],
        'reconciliation.bookPaisa',
        min: -kMaxBackupAmountPaisa,
        max: kMaxBackupAmountPaisa,
      );
      final countedPaisa = _requireStrictInt(
        rawR['countedPaisa'],
        'reconciliation.countedPaisa',
        min: 0,
        max: kMaxBackupAmountPaisa,
      );
      final adjustmentPaisa = _requireStrictInt(
        rawR['adjustmentPaisa'] ?? 0,
        'reconciliation.adjustmentPaisa',
        min: -kMaxBackupAmountPaisa,
        max: kMaxBackupAmountPaisa,
      );
      final sealedRaw = rawR['sealed'];
      if (sealedRaw is! bool) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidFieldType,
          'reconciliation.sealed must be bool',
        );
      }
      final rawNotes = rawR['noteCounts'];
      if (rawNotes is! Map) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidFieldType,
          'reconciliation.noteCounts must be a map',
        );
      }
      final parsedNotes = <int, int>{
        for (final d in kMilanDenominationsTaka) d: 0,
      };
      for (final entry in rawNotes.entries) {
        final denom = int.tryParse(entry.key.toString());
        if (denom == null || !parsedNotes.containsKey(denom)) {
          throw const BackupValidationException(
            BackupValidationErrorCode.invalidFieldType,
            'reconciliation.noteCounts contains unknown denomination',
          );
        }
        parsedNotes[denom] = _requireStrictInt(
          entry.value,
          'reconciliation.noteCounts[$denom]',
          min: 0,
          max: 999999,
        );
      }
      var computedCounted = 0;
      for (final d in kMilanDenominationsTaka) {
        computedCounted += d * 100 * (parsedNotes[d] ?? 0);
      }
      if (computedCounted != countedPaisa) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidAmount,
          'reconciliation.countedPaisa does not match noteCounts sum',
        );
      }
      final createdAt = _requireIsoDateTime(
        rawR['createdAt'],
        'reconciliation.createdAt',
      );
      trackDate(dateStr);
      reconciliations.add(
        ReconciliationRecord(
          date: dateStr,
          monthKey: monthStr,
          bookPaisa: bookPaisa,
          countedPaisa: countedPaisa,
          noteCounts: Map.unmodifiable(parsedNotes),
          sealed: sealedRaw,
          adjustmentPaisa: adjustmentPaisa,
          createdAt: createdAt,
        ),
      );
    }

    // 5. Bazar list items
    final listItems = <BazarListItem>[];
    final itemIds = <String>{};
    for (final rawL in decoded['listItems'] as List) {
      countRecord();
      if (rawL is! Map<String, dynamic>) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidFieldType,
          'listItem must be an object',
        );
      }
      if (!_isValidDocId(rawL['id'])) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidFieldType,
          'listItem.id is invalid',
        );
      }
      final itemId = rawL['id'] as String;
      if (!itemIds.add(itemId)) {
        throw const BackupValidationException(
          BackupValidationErrorCode.duplicateId,
          'duplicate listItem.id',
        );
      }
      final name = _requireString(
        rawL['name'],
        'listItem.name',
        minTrimmedLen: 1,
        maxLen: 80,
      );
      int? estimatePaisa;
      if (rawL['estimatePaisa'] != null) {
        estimatePaisa = _requireStrictInt(
          rawL['estimatePaisa'],
          'listItem.estimatePaisa',
          min: 0,
          max: kMaxBackupAmountPaisa,
        );
      }
      final checkedRaw = rawL['checked'];
      if (checkedRaw is! bool) {
        throw const BackupValidationException(
          BackupValidationErrorCode.invalidFieldType,
          'listItem.checked must be bool',
        );
      }
      final createdAt = _requireIsoDateTime(
        rawL['createdAt'],
        'listItem.createdAt',
      );
      listItems.add(
        BazarListItem(
          id: itemId,
          name: name,
          estimatePaisa: estimatePaisa,
          checked: checkedRaw,
          createdAt: createdAt,
        ),
      );
    }

    return ParsedBackup(
      backupVersion: backupVersion,
      exportedAt: exportedAt,
      accountUid: accountUid,
      profile: profile,
      entries: List.unmodifiable(entries),
      people: List.unmodifiable(people),
      reconciliations: List.unmodifiable(reconciliations),
      listItems: List.unmodifiable(listItems),
      earliestDate: earliestDate,
      latestDate: latestDate,
    );
  }
}

@immutable
class RestorePlan {
  const RestorePlan({
    required this.backup,
    required this.accountIsEmpty,
    required this.differentAccountWarning,
    required this.blockedByOpeningDate,
    required this.currentOpeningDate,
    required this.willImportOpeningBalances,
    required this.mergedProfile,
    required this.entriesToAdd,
    required this.peopleToAdd,
    required this.txnsToAdd,
    required this.reconciliationsToAdd,
    required this.listItemsToAdd,
    required this.skippedEntries,
    required this.skippedPeople,
    required this.skippedTxns,
    required this.skippedReconciliations,
    required this.skippedListItems,
  });

  final ParsedBackup backup;
  final bool accountIsEmpty;
  final bool differentAccountWarning;
  final bool blockedByOpeningDate;
  final String currentOpeningDate;
  final bool willImportOpeningBalances;
  final UserLedgerProfile? mergedProfile;

  final List<LedgerEntry> entriesToAdd;
  final List<BackupPersonRecord> peopleToAdd;

  /// Missing txns paired with their owning personId.
  final List<({String personId, BakiTxn txn})> txnsToAdd;
  final List<ReconciliationRecord> reconciliationsToAdd;
  final List<BazarListItem> listItemsToAdd;

  final int skippedEntries;
  final int skippedPeople;
  final int skippedTxns;
  final int skippedReconciliations;
  final int skippedListItems;

  int get totalToAdd =>
      entriesToAdd.length +
      peopleToAdd.length +
      txnsToAdd.length +
      reconciliationsToAdd.length +
      listItemsToAdd.length;

  int get totalSkipped =>
      skippedEntries +
      skippedPeople +
      skippedTxns +
      skippedReconciliations +
      skippedListItems;
}

@immutable
class RestoreResult {
  const RestoreResult({
    required this.addedEntries,
    required this.addedPeople,
    required this.addedTxns,
    required this.addedReconciliations,
    required this.addedListItems,
    required this.importedProfile,
    required this.rebuiltMonthSummaries,
  });

  final int addedEntries;
  final int addedPeople;
  final int addedTxns;
  final int addedReconciliations;
  final int addedListItems;
  final bool importedProfile;
  final int rebuiltMonthSummaries;

  int get totalAdded =>
      addedEntries +
      addedPeople +
      addedTxns +
      addedReconciliations +
      addedListItems;
}
