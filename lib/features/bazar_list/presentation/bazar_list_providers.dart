import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/auth_providers.dart';
import '../data/bazar_list_repository.dart';
import '../domain/bazar_list_models.dart';

final bazarListRepositoryProvider = Provider<BazarListRepository>((ref) {
  final ready = ref.watch(firebaseReadyProvider);
  final clock = ref.watch(clockProvider);
  if (ready) {
    return FirestoreBazarListRepository(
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
