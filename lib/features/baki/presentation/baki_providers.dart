import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/auth_providers.dart';
import '../../ledger/presentation/ledger_providers.dart';
import '../data/baki_repository.dart';
import '../domain/baki_models.dart';

final bakiRepositoryProvider = Provider<BakiRepository>((ref) {
  final ready = ref.watch(firebaseReadyProvider);
  final clock = ref.watch(clockProvider);
  if (ready) {
    return FirestoreBakiRepository(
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
