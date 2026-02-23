import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

import '../data/event_cache_repository.dart';

/// Provides the [EventCacheRepository] singleton backed by Hive.
final eventCacheProvider = Provider<EventCacheRepository>((ref) {
  final box = Hive.box(EventCacheRepository.boxName);
  return EventCacheRepository(box);
});
