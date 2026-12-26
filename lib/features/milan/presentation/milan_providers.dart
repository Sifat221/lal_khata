import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/demo_seed_data.dart';
import '../../../core/utils/date_key.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../encryption/data/encrypted_ledger_repository.dart';
import '../../encryption/data/encrypted_milan_repository.dart';
import '../../encryption/presentation/encryption_providers.dart';
import '../../ledger/presentation/ledger_providers.dart';
import '../data/milan_repository.dart';
import '../domain/milan_models.dart';

final milanRepositoryProvider = Provider<MilanRepository>((ref) {
  final ready = ref.watch(firebaseReadyProvider);
  final injectedFs = ref.watch(firestoreInstanceProvider);
  final e2eeEnabled = ref.watch(e2eeEnabledProvider);
  if (e2eeEnabled && (ready || injectedFs != null)) {
    final dek = ref.watch(activeDekProvider);
    if (dek == null) {
      return const LockedMilanRepository();
    }
    final ledgerRepo = ref.watch(ledgerRepositoryProvider);
    return EncryptedFirestoreMilanRepository(
      firestore: injectedFs,
      crypto: ref.watch(khataCryptoServiceProvider),
      dek: dek,
      ledgerRepository: ledgerRepo is EncryptedFirestoreLedgerRepository
          ? ledgerRepo
          : null,
      clock: ref.watch(clockProvider),
      onWriteError: ref.watch(writeErrorHandlerProvider),
    );
  }
  if (ready || injectedFs != null) {
    return FirestoreMilanRepository(
      firestore: injectedFs,
      onWriteError: ref.watch(writeErrorHandlerProvider),
    );
  }
  final repo = InMemoryMilanRepository();
  ref.onDispose(repo.dispose);
  return repo;
});

final todayReconciliationProvider = StreamProvider<ReconciliationRecord?>((
  ref,
) {
  ref.watch(sessionEpochProvider);
  final user = ref.watch(currentUserProvider);
  if (user == null) {
    return const Stream.empty();
  }
  final today = ref.watch(todayDateKeyProvider);
  return ref
      .watch(milanRepositoryProvider)
      .watchReconciliation(user.uid, today);
});

/// Reconciliations for a single month (`YYYY-MM`), used by `খণ্ডের যোগফল` (C2).
final monthReconciliationsProvider =
    StreamProvider.family<List<ReconciliationRecord>, String>((ref, monthKey) {
      ref.watch(sessionEpochProvider);
      final user = ref.watch(currentUserProvider);
      if (user == null) {
        return const Stream.empty();
      }
      return ref
          .watch(milanRepositoryProvider)
          .watchMonthReconciliations(user.uid, monthKey);
    });

/// Recent reconciliations over the last 365 days for consecutive streak calculation.
final recentReconciliationsProvider = StreamProvider<List<ReconciliationRecord>>(
  (ref) {
    ref.watch(sessionEpochProvider);
    final user = ref.watch(currentUserProvider);
    if (user == null) {
      return const Stream.empty();
    }
    final today = ref.watch(todayDateKeyProvider);
    final start = DateKey.shiftDays(today, -365);
    return ref
        .watch(milanRepositoryProvider)
        .watchReconciliationsInRange(
          user.uid,
          startDateKey: start,
          endDateKey: today,
        );
  },
);

/// Current consecutive stamped-day streak ending today or yesterday (C2).
final milanSealStreakProvider = Provider<int>((ref) {
  final today = ref.watch(todayDateKeyProvider);
  final openingDate = ref.watch(userProfileProvider).valueOrNull?.openingDate;
  final records = ref.watch(recentReconciliationsProvider).valueOrNull ?? const [];
  return MilanCalculator.computeSealStreak(
    todayKey: today,
    records: records,
    openingDate: openingDate,
  );
});

/// Computed [MonthSealSummary] for `খণ্ডের যোগফল` (C2).
final monthSealSummaryProvider = Provider.family<MonthSealSummary, String>((
  ref,
  monthKey,
) {
  final today = ref.watch(todayDateKeyProvider);
  final openingDate = ref.watch(userProfileProvider).valueOrNull?.openingDate;
  final records =
      ref.watch(monthReconciliationsProvider(monthKey)).valueOrNull ?? const [];
  return MilanCalculator.computeMonthSealSummary(
    monthKey: monthKey,
    todayKey: today,
    records: records,
    openingDate: openingDate,
  );
});

class MilanNoteCountsNotifier extends Notifier<Map<int, int>> {
  @override
  Map<int, int> build() {
    // Reset cleanly on day rollover, sign-out, or user switch.
    ref.watch(sessionEpochProvider);
    ref.watch(todayDateKeyProvider);
    final user = ref.watch(currentUserProvider);
    final ready = ref.watch(firebaseReadyProvider);
    if (!ready && user?.isDemo == true) {
      return Map<int, int>.from(DemoSeedData.initialMilanNoteCounts);
    }
    return MilanCalculator.emptyCounts();
  }

  void increment(int denomTaka) {
    final current = state[denomTaka] ?? 0;
    state = {...state, denomTaka: current + 1};
  }

  void decrement(int denomTaka) {
    final current = state[denomTaka] ?? 0;
    if (current <= 0) return;
    state = {...state, denomTaka: current - 1};
  }

  void loadCounts(Map<int, int> counts) {
    state = {
      for (final d in kMilanDenominationsTaka) d: (counts[d] ?? 0).clamp(0, 9999),
    };
  }
}

final milanNoteCountsProvider =
    NotifierProvider<MilanNoteCountsNotifier, Map<int, int>>(
      MilanNoteCountsNotifier.new,
    );
