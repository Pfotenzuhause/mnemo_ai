import 'dart:collection';

import '../../domain/models/api_key_entry.dart';

/// Cached AI teaching response so repeated questions cost zero API tokens.
class CachedLessonReply {
  const CachedLessonReply({
    required this.text,
    required this.toolActions,
    required this.savedTokensEstimate,
    required this.createdAt,
  });

  final String text;
  final List<String> toolActions;
  final int savedTokensEstimate;
  final DateTime createdAt;
}

/// Lightweight in-memory LRU cache to avoid burning tokens on identical queries.
class ResponseCacheService {
  ResponseCacheService({this.maxEntries = 40});

  final int maxEntries;
  final LinkedHashMap<String, CachedLessonReply> _cache = LinkedHashMap();

  String buildKey({
    required String prompt,
    required GeminiModelTier tier,
    required bool tokenSaver,
  }) {
    final normalized =
        prompt.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    return '${tier.name}|$tokenSaver|$normalized';
  }

  CachedLessonReply? get(String key) {
    final entry = _cache.remove(key);
    if (entry == null) return null;
    if (DateTime.now().difference(entry.createdAt).inHours >= 6) {
      return null;
    }
    _cache[key] = entry;
    return entry;
  }

  void put(String key, CachedLessonReply value) {
    _cache.remove(key);
    _cache[key] = value;
    while (_cache.length > maxEntries) {
      _cache.remove(_cache.keys.first);
    }
  }

  void clear() => _cache.clear();
}
