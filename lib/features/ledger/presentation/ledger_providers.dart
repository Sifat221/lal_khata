import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/date_key.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../encryption/data/encrypted_ledger_repository.dart';
import '../../encryption/presentation/encryption_providers.dart';
import '../data/ledger_repository.dart';
import '../domain/ledger_calculator.dart';
import '../domain/ledger_models.dart';

/// Tracks the ID of the most recently created entry so Today's page fades it in
/// once over 250 ms when animations are enabled.
class LastCreatedEntryIdNotifier extends Notifier<String?> {
  @override
  String? build() {
    ref.watch(sessionEpochProvider);
    return null;
  }

  void markCreated(String entryId) {
    state = entryId;
  }

  void clear(String entryId) {
    if (state == entryId) {
      state = null;
    }
  }
}

final lastCreatedEntryIdProvider =
    NotifierProvider<LastCreatedEntryIdNotifier, String?>(
      LastCreatedEntryIdNotifier.new,
    );

final ledgerRepositoryProvider = Provider<LedgerRepository>((ref) {
  final ready = ref.watch(firebaseReadyProvider);
  final injectedFs = ref.watch(firestoreInstanceProvider);
  final e2eeEnabled = ref.watch(e2eeEnabledProvider);
  if (e2eeEnabled && (ready || injectedFs != null)) {
    final dek = ref.watch(activeDekProvider);
    if (dek == null) {
      return const LockedLedgerRepository();
    }
    final repo = EncryptedFirestoreLedgerRepository(
      firestore: injectedFs,
      crypto: ref.watch(khataCryptoServiceProvider),
      dek: dek,
      envelopeGetter: () => ref.read(encryptionVaultProvider).envelope,
      clock: ref.watch(clockProvider),
      onWriteError: ref.watch(writeErrorHandlerProvider),
      onDocsRead: ref.watch(ledgerReadCounterProvider),
    );
    ref.onDispose(repo.dispose);
    return repo;
  }
  if (ready || injectedFs != null) {
    return FirestoreLedgerRepository(
      firestore: injectedFs,
      onWriteError: ref.watch(writeErrorHandlerProvider),
    );
  }
  final repo = InMemoryLedgerRepository();
  ref.onDispose(repo.dispose);
  return repo;
});

/// Emits the signed-in user's `users/{uid}` profile, or `null` if the document
/// does not exist yet (triggers `/welcome`).
final userProfileProvider = StreamProvider<UserLedgerProfile?>((ref) {
  ref.watch(sessionEpochProvider);
  final user = ref.watch(currentUserProvider);
  if (user == null) {
    return const Stream.empty();
  }
  return ref.watch(ledgerRepositoryProvider).watchProfile(user.uid);
});

final monthSummariesProvider = StreamProvider<List<MonthSummary>>((ref) {
  ref.watch(sessionEpochProvider);
  final user = ref.watch(currentUserProvider);
  if (user == null) {
    return const Stream.empty();
  }
  return ref.watch(ledgerRepositoryProvider).watchMonthSummaries(user.uid);
});

final monthEntriesProvider = StreamProvider.family<List<LedgerEntry>, String>((
  ref,
  monthKey,
) {
  ref.watch(sessionEpochProvider);
  final user = ref.watch(currentUserProvider);
  if (user == null) {
    return const Stream.empty();
  }
  return ref
      .watch(ledgerRepositoryProvider)
      .watchMonthEntries(user.uid, monthKey);
});

/// Date-range entries query for B2 (12-month calendar markers & in-memory search).
final entriesRangeProvider = StreamProvider.autoDispose
    .family<List<LedgerEntry>, ({String startDateKey, String endDateKey})>((
      ref,
      range,
    ) {
      ref.watch(sessionEpochProvider);
      final user = ref.watch(currentUserProvider);
      if (user == null) {
        return const Stream.empty();
      }
      return ref
          .watch(ledgerRepositoryProvider)
          .watchEntriesInRange(
            user.uid,
            startDateKey: range.startDateKey,
            endDateKey: range.endDateKey,
          );
    });

/// Computes the live [DayLedgerSnapshot] for a specific `YYYY-MM-DD` page.
final dayLedgerProvider = Provider.family<AsyncValue<DayLedgerSnapshot>, String>(
  (ref, dateKey) {
    final monthKey = DateKey.monthOf(dateKey);
    final profileAsync = ref.watch(userProfileProvider);
    final summariesAsync = ref.watch(monthSummariesProvider);
    final entriesAsync = ref.watch(monthEntriesProvider(monthKey));

    if (profileAsync.hasError) {
      return AsyncError(profileAsync.error!, profileAsync.stackTrace!);
    }
    if (summariesAsync.hasError) {
      return AsyncError(summariesAsync.error!, summariesAsync.stackTrace!);
    }
    if (entriesAsync.hasError) {
      return AsyncError(entriesAsync.error!, entriesAsync.stackTrace!);
    }
    if (!summariesAsync.hasValue || !entriesAsync.hasValue) {
      return const AsyncLoading();
    }

    final profile = profileAsync.valueOrNull ?? const UserLedgerProfile();
    final snapshot = LedgerCalculator.computeDaySnapshot(
      dateKey: dateKey,
      profile: profile,
      allMonthSummaries: summariesAsync.requireValue,
      currentMonthEntries: entriesAsync.requireValue,
    );
    return AsyncData(snapshot);
  },
);

/// Computes the monthly summary report (`খণ্ডের যোগফল`) for [monthKey] from
/// `monthSummaries` and a single month date-range entries query.
final monthReportProvider = Provider.family<AsyncValue<MonthReport>, String>((
  ref,
  monthKey,
) {
  final profileAsync = ref.watch(userProfileProvider);
  final summariesAsync = ref.watch(monthSummariesProvider);
  final entriesAsync = ref.watch(monthEntriesProvider(monthKey));

  if (profileAsync.hasError) {
    return AsyncError(profileAsync.error!, profileAsync.stackTrace!);
  }
  if (summariesAsync.hasError) {
    return AsyncError(summariesAsync.error!, summariesAsync.stackTrace!);
  }
  if (entriesAsync.hasError) {
    return AsyncError(entriesAsync.error!, entriesAsync.stackTrace!);
  }
  if (!summariesAsync.hasValue || !entriesAsync.hasValue) {
    return const AsyncLoading();
  }

  final profile = profileAsync.valueOrNull ?? const UserLedgerProfile();
  return AsyncData(
    LedgerCalculator.computeMonthReport(
      monthKey: monthKey,
      profile: profile,
      allMonthSummaries: summariesAsync.requireValue,
      monthEntries: entriesAsync.requireValue,
    ),
  );
});

/// Computes the book cash (`হাতে নগদ`) balance up to today.
final bookCashPaisaProvider = Provider<AsyncValue<int>>((ref) {
  final today = ref.watch(todayDateKeyProvider);
  final monthKey = DateKey.monthOf(today);
  final profileAsync = ref.watch(userProfileProvider);
  final summariesAsync = ref.watch(monthSummariesProvider);
  final entriesAsync = ref.watch(monthEntriesProvider(monthKey));

  if (profileAsync.hasError) {
    return AsyncError(profileAsync.error!, profileAsync.stackTrace!);
  }
  if (summariesAsync.hasError) {
    return AsyncError(summariesAsync.error!, summariesAsync.stackTrace!);
  }
  if (entriesAsync.hasError) {
    return AsyncError(entriesAsync.error!, entriesAsync.stackTrace!);
  }
  if (!summariesAsync.hasValue || !entriesAsync.hasValue) {
    return const AsyncLoading();
  }

  final profile = profileAsync.valueOrNull ?? const UserLedgerProfile();
  final cash = LedgerCalculator.computeBookCashPaisa(
    upToDateKey: today,
    profile: profile,
    allMonthSummaries: summariesAsync.requireValue,
    currentMonthEntries: entriesAsync.requireValue,
  );
  return AsyncData(cash);
});
