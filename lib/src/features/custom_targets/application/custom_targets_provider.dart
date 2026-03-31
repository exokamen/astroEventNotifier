import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

import '../../events/domain/astro_event.dart';
import '../data/custom_target_repository.dart';

/// Provides the [CustomTargetRepository] singleton.
final customTargetRepositoryProvider = Provider<CustomTargetRepository>((ref) {
  return CustomTargetRepository(Hive.box(CustomTargetRepository.boxName));
});

/// Provides the list of user-created custom targets, with add/remove support.
final customTargetsProvider =
    NotifierProvider<CustomTargetsNotifier, List<AstroEvent>>(
  CustomTargetsNotifier.new,
);

class CustomTargetsNotifier extends Notifier<List<AstroEvent>> {
  @override
  List<AstroEvent> build() {
    return ref.read(customTargetRepositoryProvider).loadAll();
  }

  Future<void> add(AstroEvent target) async {
    await ref.read(customTargetRepositoryProvider).add(target);
    state = ref.read(customTargetRepositoryProvider).loadAll();
  }

  Future<void> remove(String id) async {
    await ref.read(customTargetRepositoryProvider).remove(id);
    state = ref.read(customTargetRepositoryProvider).loadAll();
  }
}
