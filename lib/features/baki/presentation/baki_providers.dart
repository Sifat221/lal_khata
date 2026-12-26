import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/auth_providers.dart';
import '../../encryption/data/encrypted_baki_repository.dart';
import '../../encryption/data/encrypted_ledger_repository.dart';
import '../../encryption/presentation/encryption_providers.dart';
import '../../ledger/presentation/ledger_providers.dart';
import '../data/baki_repository.dart';
import '../domain/baki_models.dart';

final bakiRepositoryProvider = Provider<BakiRepository>((ref) {
  final ready = ref.watch(firebaseReadyProvider);
  final injectedFs = ref.watch(firestoreInstanceProvider);
  final e2eeEnabled = ref.watch(e2eeEnabledProvider);
  final clock = ref.watch(clockProvider);
  if (e2eeEnabled && (ready || injectedFs != null)) {
    final dek = ref.watch(activeDekProvider);
    if (dek == null) {
      return const LockedBakiRepository();
    }
    final ledgerRepo = ref.watch(ledgerRepositoryProvider);
    return EncryptedFirestoreBakiRepository(
      firestore: injectedFs,
      crypto: ref.watch(khataCryptoServiceProvider),
      dek: dek,
      ledgerRepository: ledgerRepo is EncryptedFirestoreLedgerRepository
          ? ledgerRepo
          : null,
      clock: clock,
      onWriteError: ref.watch(writeErrorHandlerProvider),
    );
  }
  if (ready || injectedFs != null) {
    return FirestoreBakiRepository(
      firestore: injectedFs,
      onWriteError: ref.watch(writeErrorHandlerProvider),
      clock: clock,
    );
  }
  final repo = InMemoryBakiRepository(
    clock: clock,
    ledgerRepository: ref.watch(ledgerRepositoryProvider),
  );
  ref.onDispose(repo.dispose);
  return repo;
});

final bakiPeopleProvider = StreamProvider<List<BakiPerson>>((ref) {
  ref.watch(sessionEpochProvider);
  final user = ref.watch(currentUserProvider);
  if (user == null) {
    return const Stream.empty();
  }
  return ref.watch(bakiRepositoryProvider).watchPeople(user.uid);
});

final bakiPersonTxnsProvider = StreamProvider.family<List<BakiTxn>, String>((
  ref,
  personId,
) {
  ref.watch(sessionEpochProvider);
  final user = ref.watch(currentUserProvider);
  if (user == null) {
    return const Stream.empty();
  }
  return ref.watch(bakiRepositoryProvider).watchPersonTxns(user.uid, personId);
});

final bakiTotalsProvider = Provider<BakiTotals>((ref) {
  final people = ref.watch(bakiPeopleProvider).valueOrNull ?? const [];
  return BakiCalculator.computeTotals(people);
});
