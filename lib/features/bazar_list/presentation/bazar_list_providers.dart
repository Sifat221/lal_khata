import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/auth_providers.dart';
import '../../encryption/data/encrypted_bazar_list_repository.dart';
import '../../encryption/presentation/encryption_providers.dart';
import '../data/bazar_list_repository.dart';
import '../domain/bazar_list_models.dart';

final bazarListRepositoryProvider = Provider<BazarListRepository>((ref) {
  final ready = ref.watch(firebaseReadyProvider);
  final injectedFs = ref.watch(firestoreInstanceProvider);
  final e2eeEnabled = ref.watch(e2eeEnabledProvider);
  final clock = ref.watch(clockProvider);
  if (e2eeEnabled && (ready || injectedFs != null)) {
    final dek = ref.watch(activeDekProvider);
    if (dek == null) {
      return const LockedBazarListRepository();
    }
    return EncryptedFirestoreBazarListRepository(
      firestore: injectedFs,
      crypto: ref.watch(khataCryptoServiceProvider),
      dek: dek,
      clock: clock,
      onWriteError: ref.watch(writeErrorHandlerProvider),
    );
  }
  if (ready || injectedFs != null) {
    return FirestoreBazarListRepository(
      firestore: injectedFs,
      onWriteError: ref.watch(writeErrorHandlerProvider),
      clock: clock,
    );
  }
  final repo = InMemoryBazarListRepository(clock: clock);
  ref.onDispose(repo.dispose);
  return repo;
});

final bazarListItemsProvider = StreamProvider<List<BazarListItem>>((ref) {
  ref.watch(sessionEpochProvider);
  final user = ref.watch(currentUserProvider);
  if (user == null) {
    return const Stream.empty();
  }
  return ref.watch(bazarListRepositoryProvider).watchItems(user.uid);
});
