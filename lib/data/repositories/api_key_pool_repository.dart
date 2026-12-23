import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/api_key_entry.dart';
import '../services/key_vault_storage.dart';

/// Manages up to 10 Gemini API keys with automatic health tracking and rotation.
class ApiKeyPoolRepository extends ChangeNotifier {
  ApiKeyPoolRepository({
    required KeyVaultStorage vaultStorage,
    SharedPreferences? prefs,
    DateTime Function()? nowProvider,
  })  : _vault = vaultStorage,
        _prefs = prefs,
        _now = nowProvider ?? DateTime.now;

  static const int maxKeys = 10;
  static const String _vaultStorageKey = 'mnemo_gemini_api_keys_v1';
  static const String _statsPrefKey = 'mnemo_token_stats_v1';
  static const String _tierPrefKey = 'mnemo_model_tier_v1';
  static const String _tokenSaverPrefKey = 'mnemo_token_saver_v1';

  final KeyVaultStorage _vault;
  SharedPreferences? _prefs;
  final DateTime Function() _now;
  final Uuid _uuid = const Uuid();

  final List<ApiKeyEntry> _keys = [];
  int _roundRobinCursor = 0;
  TokenUsageStats _tokenStats = const TokenUsageStats();
  GeminiModelTier _modelTier = GeminiModelTier.balanced;
  bool _tokenSaverEnabled = true;
  bool _loaded = false;

  List<ApiKeyEntry> get keys => List.unmodifiable(_keys);
  TokenUsageStats get tokenStats => _tokenStats;
  GeminiModelTier get modelTier => _modelTier;
  bool get tokenSaverEnabled => _tokenSaverEnabled;
  bool get isLoaded => _loaded;
  bool get canAddMore => _keys.length < maxKeys;

  int get readyKeyCount {
    final now = _now();
    return _keys.where((k) => k.isAvailableAt(now)).length;
  }

  bool get hasUsableKey => readyKeyCount > 0;

  Future<void> load() async {
    _prefs ??= await SharedPreferences.getInstance();

    final rawKeys = await _vault.read(_vaultStorageKey);
    _keys.clear();
    if (rawKeys != null && rawKeys.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawKeys) as List<dynamic>;
        for (final item in decoded.whereType<Map<String, dynamic>>()) {
          if (_keys.length >= maxKeys) break;
          final entry = ApiKeyEntry.fromJson(item);
          if (entry.apiKey.trim().isNotEmpty) {
            _keys.add(entry);
          }
        }
      } catch (_) {
        // Ignore corrupted vault payload and start fresh.
      }
    }

    // Optional compile-time seed keys:
    // --dart-define=GEMINI_API_KEY=... or --dart-define=GEMINI_API_KEYS=k1,k2,...
    if (_keys.isEmpty) {
      const singleDefine = String.fromEnvironment('GEMINI_API_KEY');
      const multiDefine = String.fromEnvironment('GEMINI_API_KEYS');
      final seeds = <String>[
        if (singleDefine.trim().isNotEmpty) singleDefine.trim(),
        ...multiDefine
            .split(RegExp(r'[\s,;]+'))
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty),
      ];
      if (seeds.isNotEmpty) {
        await addKeysBulk(seeds);
      }
    }

    final rawStats = _prefs?.getString(_statsPrefKey);
    if (rawStats != null && rawStats.isNotEmpty) {
      try {
        _tokenStats = TokenUsageStats.fromJson(
          jsonDecode(rawStats) as Map<String, dynamic>,
        );
      } catch (_) {}
    }

    _modelTier = GeminiModelTier.fromName(_prefs?.getString(_tierPrefKey));
    _tokenSaverEnabled = _prefs?.getBool(_tokenSaverPrefKey) ?? true;
    _loaded = true;
    notifyListeners();
  }

  /// Adds one Gemini API key (up to 10 total). Returns error message or null.
  Future<String?> addKey(String rawKey, {String? label}) async {
    final trimmed = rawKey.trim();
    if (trimmed.isEmpty) {
      return 'API key cannot be empty.';
    }
    if (_keys.length >= maxKeys) {
      return 'Maximum of $maxKeys API keys reached.';
    }
    if (_keys.any((k) => k.apiKey == trimmed)) {
      return 'This API key is already in your pool.';
    }

    final index = _keys.length + 1;
    _keys.add(
      ApiKeyEntry(
        id: _uuid.v4(),
        label: (label != null && label.trim().isNotEmpty)
            ? label.trim()
            : 'Gemini Key $index',
        apiKey: trimmed,
      ),
    );
    await _persistKeys();
    notifyListeners();
    return null;
  }

  /// Imports multiple keys at once (newline, comma, or whitespace separated).
  Future<int> addKeysBulk(Iterable<String> rawKeys) async {
    var added = 0;
    for (final candidate in rawKeys) {
      if (_keys.length >= maxKeys) break;
      final trimmed = candidate.trim();
      if (trimmed.isEmpty || _keys.any((k) => k.apiKey == trimmed)) {
        continue;
      }
      final index = _keys.length + 1;
      _keys.add(
        ApiKeyEntry(
          id: _uuid.v4(),
          label: 'Gemini Key $index',
          apiKey: trimmed,
        ),
      );
      added++;
    }
    if (added > 0) {
      await _persistKeys();
      notifyListeners();
    }
    return added;
  }

  Future<void> removeKey(String id) async {
    _keys.removeWhere((k) => k.id == id);
    if (_roundRobinCursor >= _keys.length) {
      _roundRobinCursor = 0;
    }
    await _persistKeys();
    notifyListeners();
  }

  Future<void> toggleDisabled(String id) async {
    final idx = _keys.indexWhere((k) => k.id == id);
    if (idx == -1) return;
    final current = _keys[idx];
    final nextStatus = current.status == ApiKeyStatus.disabled
        ? ApiKeyStatus.ready
        : ApiKeyStatus.disabled;
    _keys[idx] = current.copyWith(
      status: nextStatus,
      clearCooldown: true,
      clearError: true,
    );
    await _persistKeys();
    notifyListeners();
  }

  Future<void> resetKeyHealth(String id) async {
    final idx = _keys.indexWhere((k) => k.id == id);
    if (idx == -1) return;
    _keys[idx] = _keys[idx].copyWith(
      status: ApiKeyStatus.ready,
      clearCooldown: true,
      clearError: true,
    );
    await _persistKeys();
    notifyListeners();
  }

  Future<void> resetAllHealth() async {
    for (var i = 0; i < _keys.length; i++) {
      if (_keys[i].status != ApiKeyStatus.disabled) {
        _keys[i] = _keys[i].copyWith(
          status: ApiKeyStatus.ready,
          clearCooldown: true,
          clearError: true,
        );
      }
    }
    await _persistKeys();
    notifyListeners();
  }

  Future<void> setModelTier(GeminiModelTier tier) async {
    _modelTier = tier;
    await (_prefs ??= await SharedPreferences.getInstance())
        .setString(_tierPrefKey, tier.name);
    notifyListeners();
  }

  Future<void> setTokenSaverEnabled(bool enabled) async {
    _tokenSaverEnabled = enabled;
    await (_prefs ??= await SharedPreferences.getInstance())
        .setBool(_tokenSaverPrefKey, enabled);
    notifyListeners();
  }

  /// Selects the next healthy key via round-robin, skipping exhausted/excluded keys.
  ApiKeyEntry? acquireNextKey({Set<String> excludeIds = const {}}) {
    if (_keys.isEmpty) return null;
    final now = _now();

    for (var offset = 0; offset < _keys.length; offset++) {
      final idx = (_roundRobinCursor + offset) % _keys.length;
      final candidate = _keys[idx];
      if (excludeIds.contains(candidate.id)) continue;

      if (candidate.isAvailableAt(now)) {
        if (candidate.status != ApiKeyStatus.ready) {
          _keys[idx] = candidate.copyWith(
            status: ApiKeyStatus.ready,
            clearCooldown: true,
            clearError: true,
          );
        }
        _roundRobinCursor = (idx + 1) % _keys.length;
        return _keys[idx];
      }
    }
    return null;
  }

  Future<void> recordSuccess({
    required String keyId,
    required int promptTokens,
    required int outputTokens,
    int estimatedSaved = 0,
  }) async {
    final idx = _keys.indexWhere((k) => k.id == keyId);
    if (idx != -1) {
      final current = _keys[idx];
      _keys[idx] = current.copyWith(
        status: ApiKeyStatus.ready,
        clearCooldown: true,
        clearError: true,
        requestsCount: current.requestsCount + 1,
        tokensUsed: current.tokensUsed + promptTokens + outputTokens,
        lastUsedAt: _now(),
      );
      await _persistKeys();
    }

    _tokenStats = _tokenStats.add(
      prompt: promptTokens,
      output: outputTokens,
      saved: estimatedSaved,
    );
    await _persistStats();
    notifyListeners();
  }

  Future<void> recordCacheHit({required int estimatedSaved}) async {
    _tokenStats = _tokenStats.add(
      cacheHits: 1,
      saved: estimatedSaved,
    );
    await _persistStats();
    notifyListeners();
  }

  Future<void> recordTokenSavings(int estimatedSaved) async {
    if (estimatedSaved <= 0) return;
    _tokenStats = _tokenStats.add(saved: estimatedSaved);
    await _persistStats();
    notifyListeners();
  }

  Future<void> recordFailure({
    required String keyId,
    required ApiKeyStatus status,
    required String errorMessage,
    Duration cooldown = const Duration(seconds: 65),
  }) async {
    final idx = _keys.indexWhere((k) => k.id == keyId);
    if (idx == -1) return;

    final now = _now();
    _keys[idx] = _keys[idx].copyWith(
      status: status,
      cooldownUntil: status == ApiKeyStatus.rateLimited ||
              status == ApiKeyStatus.quotaExhausted
          ? now.add(cooldown)
          : null,
      lastUsedAt: now,
      lastError: errorMessage,
    );
    await _persistKeys();
    notifyListeners();
  }

  Future<void> _persistKeys() async {
    final encoded = jsonEncode(_keys.map((k) => k.toJson()).toList());
    await _vault.write(_vaultStorageKey, encoded);
  }

  Future<void> _persistStats() async {
    final prefs = _prefs ??= await SharedPreferences.getInstance();
    await prefs.setString(_statsPrefKey, jsonEncode(_tokenStats.toJson()));
  }
}
