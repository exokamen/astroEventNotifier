import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

import '../../events/data/favorite_repository.dart';

// ---------------------------------------------------------------------------
// Favorite repository
// ---------------------------------------------------------------------------

final favoriteRepositoryProvider = Provider<FavoriteRepository>((ref) {
  final box = Hive.box(FavoriteRepository.boxName);
  return FavoriteRepository(box);
});

// ---------------------------------------------------------------------------
// Favorite event IDs state
// ---------------------------------------------------------------------------

final favoriteEventIdsProvider =
    NotifierProvider<FavoriteEventIdsNotifier, Set<String>>(
        FavoriteEventIdsNotifier.new);

class FavoriteEventIdsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    final repo = ref.watch(favoriteRepositoryProvider);
    return repo.loadAll();
  }

  /// Toggle the favorite flag on an event.
  Future<void> toggleFavorite(String eventId) async {
    final repo = ref.read(favoriteRepositoryProvider);
    await repo.toggle(eventId);
    // Update state immediately
    state = repo.loadAll();
  }
}
