import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/app_clock.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../baki/data/baki_repository.dart';
import '../../baki/domain/baki_models.dart';
import '../../bazar_list/data/bazar_list_repository.dart';
import '../../bazar_list/domain/bazar_list_models.dart';
import '../../ledger/data/ledger_repository.dart';
import '../../ledger/domain/ledger_models.dart';
import '../../ledger/presentation/ledger_providers.dart';
import '../../milan/data/milan_repository.dart';
import '../../milan/domain/milan_models.dart';
import '../../baki/presentation/baki_providers.dart';
import '../../bazar_list/presentation/bazar_list_providers.dart';
import '../../milan/presentation/milan_providers.dart';
import 'backup_models.dart';
import 'encrypted_ledger_repository.dart';

class RestoreBlockedByOpeningDateException implements Exception {
  const RestoreBlockedByOpeningDateException(this.currentOpeningDate);
  final String currentOpeningDate;

  @override
  String toString() =>
      'RestoreBlockedByOpeningDateException($currentOpeningDate)';
}

/// Atomic restore unit kept inside one single `WriteBatch` (never split across
/// batch boundaries — crucial for linked Baki txn + ledger entry pairs).
class _AtomicRestoreUnit {
  const _AtomicRestoreUnit({
    this.people = const [],
    this.txns = const [],
    this.entries = const [],
    this.reconciliations = const [],
    this.listItems = const [],
  });

  final List<BackupPersonRecord> people;
  final List<({String personId, BakiTxn txn})> txns;
  final List<LedgerEntry> entries;
  final List<ReconciliationRecord> reconciliations;
  final List<BazarListItem> listItems;

  int get opCount =>
      people.length +
      txns.length +
      entries.length +
      reconciliations.length +
      listItems.length;
}

/// Handles plaintext JSON backup export and non-destructive, idempotent,
/// encrypted v2 restore across all user collections (`users`, `entries`,
/// `people`, `txns`, `reconciliations`, `listItems`), recomputing
/// `monthSummaries` strictly from entries + reconciliations.
class BackupRestoreService {
  BackupRestoreService({
    required this.ledgerRepository,
    required this.bakiRepository,
    required this.milanRepository,
    required this.bazarListRepository,
    required this.clock,
    this.batchLimit = 400,
  }) : assert(batchLimit > 0 && batchLimit <= 400);

  final LedgerRepository ledgerRepository;
  final BakiRepository bakiRepository;
  final MilanRepository milanRepository;
  final BazarListRepository bazarListRepository;
  final Clock clock;
  final int batchLimit;

  static String encodeBackupJson({
    required String uid,
    required DateTime exportedAt,
    required UserLedgerProfile? profile,
    required List<LedgerEntry> entries,
    required List<BackupPersonRecord> people,
    required List<ReconciliationRecord> reconciliations,
    required List<BazarListItem> listItems,
  }) {
    return const JsonEncoder.withIndent('  ').convert({
      'app': 'Lal Khata',
      'backupVersion': kCurrentBackupVersion,
      'accountUid': uid,
      'exportedAt': exportedAt.toIso8601String(),
      'profile': profile == null
          ? null
          : {
              'displayName': profile.displayName,
              'openingCashPaisa': profile.openingCashPaisa,
              'openingBkashPaisa': profile.openingBkashPaisa,
              'openingCardPaisa': profile.openingCardPaisa,
              'openingDate': profile.openingDate,
            },
      'entries': [
        for (final e in entries)
          {
            'id': e.id,
            'type': e.type.value,
            'amountPaisa': e.amountPaisa,
            'description': e.description,
            'category': e.category?.value ?? '',
            'source': e.source.value,
            'date': e.date,
            'monthKey': e.monthKey,
            'createdAt': e.createdAt.toIso8601String(),
          },
      ],
      'people': [
        for (final p in people)
          {
            'id': p.id,
            'name': p.name,
            'phone': p.phone,
            'note': p.note,
            'isOngoing': p.isOngoing,
            'archived': p.archived,
            'txns': [
              for (final t in p.txns)
                {
                  'id': t.id,
                  'amountPaisa': t.amountPaisa,
                  'deltaPaisa': t.deltaPaisa,
                  'kind': t.kind.value,
                  'description': t.description,
                  'date': t.date,
                  'createdAt': t.createdAt.toIso8601String(),
                  if (t.ledgerEntryId != null && t.ledgerEntryId!.isNotEmpty)
                    'ledgerEntryId': t.ledgerEntryId,
                },
            ],
          },
      ],
      'reconciliations': [
        for (final r in reconciliations)
          {
            'date': r.date,
            'monthKey': r.monthKey,
            'bookPaisa': r.bookPaisa,
            'countedPaisa': r.countedPaisa,
            'adjustmentPaisa': r.adjustmentPaisa,
            'sealed': r.sealed,
            'noteCounts': {
              for (final d in kMilanDenominationsTaka)
                '$d': r.noteCounts[d] ?? 0,
            },
            'createdAt': r.createdAt.toIso8601String(),
          },
      ],
      'listItems': [
        for (final item in listItems)
          {
            'id': item.id,
            'name': item.name,
            'estimatePaisa': item.estimatePaisa,
            'checked': item.checked,
            'createdAt': item.createdAt.toIso8601String(),
          },
      ],
    });
  }

  /// Exports a plaintext JSON backup of the signed-in user's entire khata.
  Future<String> exportBackupJson(String uid) async {
    final repo = ledgerRepository;
    if (repo is EncryptedFirestoreLedgerRepository) {
      final data = await repo.exportAllDecryptedForBackup(uid);
      return encodeBackupJson(
        uid: uid,
        exportedAt: clock(),
        profile: data.profile,
        entries: data.entries,
        people: data.people,
        reconciliations: data.reconciliations,
        listItems: data.listItems,
      );
    }

    // In-memory / demo fallback
    final profile = await ledgerRepository.watchProfile(uid).first;
    final entries = await ledgerRepository
        .watchEntriesInRange(
          uid,
          startDateKey: '1970-01-01',
          endDateKey: '2200-12-31',
        )
        .first;
    final bakiPeople = await bakiRepository.watchPeople(uid).first;
    final peopleRecords = <BackupPersonRecord>[];
    for (final p in bakiPeople) {
      final txns = await bakiRepository.watchPersonTxns(uid, p.id).first;
      peopleRecords.add(
        BackupPersonRecord(
          id: p.id,
          name: p.name,
          phone: p.phone,
          note: p.note,
          isOngoing: p.isOngoing,
          archived: p.archived,
          txns: txns,
        ),
      );
    }
    final recs = await milanRepository
        .watchReconciliationsInRange(
          uid,
          startDateKey: '1970-01-01',
          endDateKey: '2200-12-31',
        )
        .first;
    final items = await bazarListRepository.watchItems(uid).first;

    return encodeBackupJson(
      uid: uid,
      exportedAt: clock(),
      profile: profile,
      entries: entries,
      people: peopleRecords,
      reconciliations: recs,
      listItems: items,
    );
  }

  /// Computes a read-only [RestorePlan] against the current account without
  /// writing anything.
  Future<RestorePlan> planRestore({
    required String uid,
    required ParsedBackup backup,
  }) async {
    final UserLedgerProfile? currentProfile;
    final Set<String> existingEntryIds;
    final Set<String> existingPersonIds;
    final Map<String, Set<String>> existingTxnIdsByPerson;
    final Set<String> existingRecDates;
    final Set<String> existingListItemIds;

    final repo = ledgerRepository;
    if (repo is EncryptedFirestoreLedgerRepository) {
      final snap = await repo.inspectExistingForRestore(uid);
      currentProfile = snap.profile;
      existingEntryIds = snap.entryIds;
      existingPersonIds = snap.personIds;
      existingTxnIdsByPerson = snap.txnIdsByPerson;
      existingRecDates = snap.reconciliationDates;
      existingListItemIds = snap.listItemIds;
    } else {
      currentProfile = await ledgerRepository.watchProfile(uid).first;
      final curEntries = await ledgerRepository
          .watchEntriesInRange(
            uid,
            startDateKey: '1970-01-01',
            endDateKey: '2200-12-31',
          )
          .first;
      existingEntryIds = curEntries.map((e) => e.id).toSet();
      final curPeople = await bakiRepository.watchPeople(uid).first;
      existingPersonIds = curPeople.map((p) => p.id).toSet();
      existingTxnIdsByPerson = <String, Set<String>>{};
      for (final p in curPeople) {
        final ts = await bakiRepository.watchPersonTxns(uid, p.id).first;
        existingTxnIdsByPerson[p.id] = ts.map((t) => t.id).toSet();
      }
      final curRecs = await milanRepository
          .watchReconciliationsInRange(
            uid,
            startDateKey: '1970-01-01',
            endDateKey: '2200-12-31',
          )
          .first;
      existingRecDates = curRecs.map((r) => r.date).toSet();
      final curItems = await bazarListRepository.watchItems(uid).first;
      existingListItemIds = curItems.map((i) => i.id).toSet();
    }

    final existingTxnTotal = existingTxnIdsByPerson.values.fold<int>(
      0,
      (sum, set) => sum + set.length,
    );
    final accountIsEmpty = existingEntryIds.isEmpty && existingTxnTotal == 0;

    final differentAccountWarning =
        backup.accountUid != null && backup.accountUid != uid;

    final currentOpeningDate = currentProfile?.openingDate ?? '';
    final blockedByOpeningDate =
        !accountIsEmpty &&
        currentOpeningDate.isNotEmpty &&
        backup.earliestDate != null &&
        backup.earliestDate!.compareTo(currentOpeningDate) < 0;

    final willImportOpeningBalances = accountIsEmpty && backup.profile != null;
    UserLedgerProfile? mergedProfile;
    if (willImportOpeningBalances) {
      final bp = backup.profile!;
      // Ensure openingDate never exceeds the earliest restored record date.
      var effectiveOpeningDate = bp.openingDate;
      if (effectiveOpeningDate.isNotEmpty &&
          backup.earliestDate != null &&
          backup.earliestDate!.compareTo(effectiveOpeningDate) < 0) {
        effectiveOpeningDate = backup.earliestDate!;
      }
      final keptName = (currentProfile?.displayName ?? '').trim();
      mergedProfile = UserLedgerProfile(
        displayName: keptName.isNotEmpty ? keptName : bp.displayName,
        openingCashPaisa: bp.openingCashPaisa,
        openingBkashPaisa: bp.openingBkashPaisa,
        openingCardPaisa: bp.openingCardPaisa,
        openingDate: effectiveOpeningDate,
      );
    }

    // Index entries by ID for linked Baki txn <-> ledgerEntry pairing.
    final backupEntryById = <String, LedgerEntry>{
      for (final e in backup.entries) e.id: e,
    };
    final linkedEntryIds = <String>{};

    final entriesToAdd = <LedgerEntry>[];
    final peopleToAdd = <BackupPersonRecord>[];
    final txnsToAdd = <({String personId, BakiTxn txn})>[];
    var skippedEntries = 0;
    var skippedPeople = 0;
    var skippedTxns = 0;

    for (final p in backup.people) {
      if (existingPersonIds.contains(p.id)) {
        skippedPeople++;
      } else {
        peopleToAdd.add(p);
      }

      final existingTxnsForPerson = existingTxnIdsByPerson[p.id] ?? const {};
      for (final txn in p.txns) {
        if (txn.hasLinkedLedgerEntry) {
          final linkedId = txn.ledgerEntryId!;
          linkedEntryIds.add(linkedId);
          final txnExists = existingTxnsForPerson.contains(txn.id);
          final entryExists = existingEntryIds.contains(linkedId);
          // Linked txn & ledger entry are ALWAYS added or skipped together!
          if (txnExists || entryExists) {
            skippedTxns++;
            skippedEntries++;
          } else {
            txnsToAdd.add((personId: p.id, txn: txn));
            entriesToAdd.add(backupEntryById[linkedId]!);
          }
        } else {
          if (existingTxnsForPerson.contains(txn.id)) {
            skippedTxns++;
          } else {
            txnsToAdd.add((personId: p.id, txn: txn));
          }
        }
      }
    }

    // Add unlinked entries that are missing.
    for (final e in backup.entries) {
      if (linkedEntryIds.contains(e.id)) continue;
      if (existingEntryIds.contains(e.id)) {
        skippedEntries++;
      } else {
        entriesToAdd.add(e);
      }
    }

    final recsToAdd = <ReconciliationRecord>[];
    var skippedRecs = 0;
    for (final r in backup.reconciliations) {
      if (existingRecDates.contains(r.date)) {
        skippedRecs++;
      } else {
        recsToAdd.add(r);
      }
    }

    final itemsToAdd = <BazarListItem>[];
    var skippedItems = 0;
    for (final item in backup.listItems) {
      if (existingListItemIds.contains(item.id)) {
        skippedItems++;
      } else {
        itemsToAdd.add(item);
      }
    }

    return RestorePlan(
      backup: backup,
      accountIsEmpty: accountIsEmpty,
      differentAccountWarning: differentAccountWarning,
      blockedByOpeningDate: blockedByOpeningDate,
      currentOpeningDate: currentOpeningDate,
      willImportOpeningBalances: willImportOpeningBalances,
      mergedProfile: mergedProfile,
      entriesToAdd: List.unmodifiable(entriesToAdd),
      peopleToAdd: List.unmodifiable(peopleToAdd),
      txnsToAdd: List.unmodifiable(txnsToAdd),
      reconciliationsToAdd: List.unmodifiable(recsToAdd),
      listItemsToAdd: List.unmodifiable(itemsToAdd),
      skippedEntries: skippedEntries,
      skippedPeople: skippedPeople,
      skippedTxns: skippedTxns,
      skippedReconciliations: skippedRecs,
      skippedListItems: skippedItems,
    );
  }

  /// Executes [plan] through the encrypted repository layer in atomic batches
  /// of at most [batchLimit] (<= 400) operations, keeping linked txn + ledger
  /// entry pairs in the same batch, then recomputes all `monthSummaries`.
  Future<RestoreResult> executeRestore({
    required String uid,
    required RestorePlan plan,
    void Function(int done, int total)? onProgress,
    Future<void> Function(int chunkIndex)? onAfterChunk,
  }) async {
    if (plan.blockedByOpeningDate) {
      throw RestoreBlockedByOpeningDateException(plan.currentOpeningDate);
    }

    final repo = ledgerRepository;
    if (repo is! EncryptedFirestoreLedgerRepository) {
      return _executeInMemoryRestore(uid: uid, plan: plan);
    }

    // 1. Update opening balances/date ONLY if account was empty and backup has profile.
    if (plan.willImportOpeningBalances && plan.mergedProfile != null) {
      await repo.saveProfileEncryptedForRestore(uid, plan.mergedProfile!);
    }

    // 2. Build atomic units so linked (person? + txn + entry) NEVER split across batches!
    final missingPeopleById = <String, BackupPersonRecord>{
      for (final p in plan.peopleToAdd) p.id: p,
    };
    final emittedPeopleIds = <String>{};
    final entriesById = <String, LedgerEntry>{
      for (final e in plan.entriesToAdd) e.id: e,
    };
    final emittedEntryIds = <String>{};
    final units = <_AtomicRestoreUnit>[];

    // Linked txn + entry (+ missing parent person if not emitted yet)
    for (final t in plan.txnsToAdd) {
      if (!t.txn.hasLinkedLedgerEntry) continue;
      final linkedEntry = entriesById[t.txn.ledgerEntryId!];
      final personList = <BackupPersonRecord>[];
      final missingPerson = missingPeopleById[t.personId];
      if (missingPerson != null && emittedPeopleIds.add(t.personId)) {
        personList.add(missingPerson);
      }
      final entryList = <LedgerEntry>[];
      if (linkedEntry != null && emittedEntryIds.add(linkedEntry.id)) {
        entryList.add(linkedEntry);
      }
      units.add(
        _AtomicRestoreUnit(
          people: personList,
          txns: [t],
          entries: entryList,
        ),
      );
    }

    // Remaining missing people (before their unlinked txns)
    for (final p in plan.peopleToAdd) {
      if (emittedPeopleIds.add(p.id)) {
        units.add(_AtomicRestoreUnit(people: [p]));
      }
    }

    // Unlinked txns
    for (final t in plan.txnsToAdd) {
      if (t.txn.hasLinkedLedgerEntry) continue;
      units.add(_AtomicRestoreUnit(txns: [t]));
    }

    // Unlinked entries
    for (final e in plan.entriesToAdd) {
      if (emittedEntryIds.add(e.id)) {
        units.add(_AtomicRestoreUnit(entries: [e]));
      }
    }

    // Reconciliations
    for (final r in plan.reconciliationsToAdd) {
      units.add(_AtomicRestoreUnit(reconciliations: [r]));
    }

    // Bazar list items
    for (final item in plan.listItemsToAdd) {
      units.add(_AtomicRestoreUnit(listItems: [item]));
    }

    // 3. Pack units into batches strictly <= batchLimit (<= 400)
    final totalOps = units.fold<int>(0, (sum, u) => sum + u.opCount);
    var completedOps = 0;
    var chunkIndex = 0;

    var curPeople = <BackupPersonRecord>[];
    var curTxns = <({String personId, BakiTxn txn})>[];
    var curEntries = <LedgerEntry>[];
    var curRecs = <ReconciliationRecord>[];
    var curItems = <BazarListItem>[];
    var curCount = 0;

    Future<void> flushChunk() async {
      if (curCount == 0) return;
      await repo.commitEncryptedRestoreBatch(
        uid,
        people: curPeople,
        txns: curTxns,
        entries: curEntries,
        reconciliations: curRecs,
        listItems: curItems,
      );
      completedOps += curCount;
      onProgress?.call(completedOps, totalOps);
      curPeople = [];
      curTxns = [];
      curEntries = [];
      curRecs = [];
      curItems = [];
      curCount = 0;
      await onAfterChunk?.call(chunkIndex++);
    }

    for (final u in units) {
      if (curCount + u.opCount > batchLimit) {
        await flushChunk();
      }
      curPeople.addAll(u.people);
      curTxns.addAll(u.txns);
      curEntries.addAll(u.entries);
      curRecs.addAll(u.reconciliations);
      curItems.addAll(u.listItems);
      curCount += u.opCount;
    }
    await flushChunk();

    // 4. Recompute encrypted monthSummaries strictly from entries + reconciliations
    final summaries = await repo.rebuildMonthSummaries(uid);

    return RestoreResult(
      addedEntries: plan.entriesToAdd.length,
      addedPeople: plan.peopleToAdd.length,
      addedTxns: plan.txnsToAdd.length,
      addedReconciliations: plan.reconciliationsToAdd.length,
      addedListItems: plan.listItemsToAdd.length,
      importedProfile:
          plan.willImportOpeningBalances && plan.mergedProfile != null,
      rebuiltMonthSummaries: summaries.length,
    );
  }

  Future<RestoreResult> _executeInMemoryRestore({
    required String uid,
    required RestorePlan plan,
  }) async {
    if (plan.willImportOpeningBalances && plan.mergedProfile != null) {
      ledgerRepository.saveProfile(uid, plan.mergedProfile!);
    }
    for (final e in plan.entriesToAdd) {
      ledgerRepository.addEntry(uid, e);
    }
    for (final r in plan.reconciliationsToAdd) {
      milanRepository.saveReconciliation(uid, r);
    }
    for (final item in plan.listItemsToAdd) {
      bazarListRepository.addItem(
        uid,
        name: item.name,
        estimatePaisa: item.estimatePaisa,
        now: item.createdAt,
      );
    }
    final summaries = await ledgerRepository.rebuildMonthSummaries(uid);
    return RestoreResult(
      addedEntries: plan.entriesToAdd.length,
      addedPeople: plan.peopleToAdd.length,
      addedTxns: plan.txnsToAdd.length,
      addedReconciliations: plan.reconciliationsToAdd.length,
      addedListItems: plan.listItemsToAdd.length,
      importedProfile:
          plan.willImportOpeningBalances && plan.mergedProfile != null,
      rebuiltMonthSummaries: summaries.length,
    );
  }
}

final backupRestoreServiceProvider = Provider<BackupRestoreService>((ref) {
  return BackupRestoreService(
    ledgerRepository: ref.watch(ledgerRepositoryProvider),
    bakiRepository: ref.watch(bakiRepositoryProvider),
    milanRepository: ref.watch(milanRepositoryProvider),
    bazarListRepository: ref.watch(bazarListRepositoryProvider),
    clock: ref.watch(clockProvider),
  );
});
