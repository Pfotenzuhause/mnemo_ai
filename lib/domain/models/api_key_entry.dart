/// Operational health state for a single Gemini API key in the rotation pool.
enum ApiKeyStatus {
  ready('Ready'),
  rateLimited('Cooldown'),
  quotaExhausted('Quota Maxed'),
  invalid('Invalid Key'),
  disabled('Disabled');

  const ApiKeyStatus(this.label);

  final String label;
}

/// Token-efficiency tiers mapped to Google Gemini models.
enum GeminiModelTier {
  eco(
    id: 'gemini-2.5-flash-lite',
    displayName: 'Eco Saver',
    subtitle: 'Lowest token burn & fastest responses',
    maxOutputTokens: 700,
    thinkingBudget: 0,
  ),
  balanced(
    id: 'gemini-2.5-flash',
    displayName: 'Balanced',
    subtitle: 'Best mix of visual diagrams & efficiency',
    maxOutputTokens: 1300,
    thinkingBudget: 0,
  ),
  deep(
    id: 'gemini-2.5-pro',
    displayName: 'Deep Tutor',
    subtitle: 'Complex math, proofs & multi-step lessons',
    maxOutputTokens: 2200,
    thinkingBudget: 512,
  );

  const GeminiModelTier({
    required this.id,
    required this.displayName,
    required this.subtitle,
    required this.maxOutputTokens,
    required this.thinkingBudget,
  });

  final String id;
  final String displayName;
  final String subtitle;
  final int maxOutputTokens;
  final int thinkingBudget;

  static GeminiModelTier fromName(String? value) {
    for (final tier in values) {
      if (tier.name == value || tier.id == value) {
        return tier;
      }
    }
    return GeminiModelTier.balanced;
  }
}

/// Represents one user-configured Gemini API key and its usage/health telemetry.
class ApiKeyEntry {
  const ApiKeyEntry({
    required this.id,
    required this.label,
    required this.apiKey,
    this.status = ApiKeyStatus.ready,
    this.cooldownUntil,
    this.requestsCount = 0,
    this.tokensUsed = 0,
    this.lastUsedAt,
    this.lastError,
  });

  final String id;
  final String label;
  final String apiKey;
  final ApiKeyStatus status;
  final DateTime? cooldownUntil;
  final int requestsCount;
  final int tokensUsed;
  final DateTime? lastUsedAt;
  final String? lastError;

  bool isAvailableAt(DateTime now) {
    if (status == ApiKeyStatus.disabled || status == ApiKeyStatus.invalid) {
      return false;
    }
    if (status == ApiKeyStatus.ready) {
      return true;
    }
    final cooldown = cooldownUntil;
    if (cooldown == null) {
      return false;
    }
    return now.isAfter(cooldown);
  }

  String get maskedKey {
    final trimmed = apiKey.trim();
    if (trimmed.length <= 10) {
      return '••••••';
    }
    return '${trimmed.substring(0, 6)}••••${trimmed.substring(trimmed.length - 4)}';
  }

  ApiKeyEntry copyWith({
    String? id,
    String? label,
    String? apiKey,
    ApiKeyStatus? status,
    DateTime? cooldownUntil,
    bool clearCooldown = false,
    int? requestsCount,
    int? tokensUsed,
    DateTime? lastUsedAt,
    String? lastError,
    bool clearError = false,
  }) {
    return ApiKeyEntry(
      id: id ?? this.id,
      label: label ?? this.label,
      apiKey: apiKey ?? this.apiKey,
      status: status ?? this.status,
      cooldownUntil: clearCooldown ? null : (cooldownUntil ?? this.cooldownUntil),
      requestsCount: requestsCount ?? this.requestsCount,
      tokensUsed: tokensUsed ?? this.tokensUsed,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }

  factory ApiKeyEntry.fromJson(Map<String, dynamic> json) {
    return ApiKeyEntry(
      id: json['id'] as String? ?? '',
      label: json['label'] as String? ?? 'Key',
      apiKey: json['apiKey'] as String? ?? '',
      status: ApiKeyStatus.values.firstWhere(
        (s) => s.name == json['status'],
        orElse: () => ApiKeyStatus.ready,
      ),
      cooldownUntil: json['cooldownUntil'] != null
          ? DateTime.tryParse(json['cooldownUntil'] as String)
          : null,
      requestsCount: (json['requestsCount'] as num?)?.toInt() ?? 0,
      tokensUsed: (json['tokensUsed'] as num?)?.toInt() ?? 0,
      lastUsedAt: json['lastUsedAt'] != null
          ? DateTime.tryParse(json['lastUsedAt'] as String)
          : null,
      lastError: json['lastError'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'label': label,
      'apiKey': apiKey,
      'status': status.name,
      'cooldownUntil': cooldownUntil?.toIso8601String(),
      'requestsCount': requestsCount,
      'tokensUsed': tokensUsed,
      'lastUsedAt': lastUsedAt?.toIso8601String(),
      'lastError': lastError,
    };
  }
}

/// Cumulative token usage & savings metrics across the workspace.
class TokenUsageStats {
  const TokenUsageStats({
    this.promptTokens = 0,
    this.outputTokens = 0,
    this.cachedHits = 0,
    this.estimatedSavedTokens = 0,
  });

  final int promptTokens;
  final int outputTokens;
  final int cachedHits;
  final int estimatedSavedTokens;

  int get totalTokens => promptTokens + outputTokens;

  TokenUsageStats add({
    int prompt = 0,
    int output = 0,
    int cacheHits = 0,
    int saved = 0,
  }) {
    return TokenUsageStats(
      promptTokens: promptTokens + prompt,
      outputTokens: outputTokens + output,
      cachedHits: cachedHits + cacheHits,
      estimatedSavedTokens: estimatedSavedTokens + saved,
    );
  }

  factory TokenUsageStats.fromJson(Map<String, dynamic> json) {
    return TokenUsageStats(
      promptTokens: (json['promptTokens'] as num?)?.toInt() ?? 0,
      outputTokens: (json['outputTokens'] as num?)?.toInt() ?? 0,
      cachedHits: (json['cachedHits'] as num?)?.toInt() ?? 0,
      estimatedSavedTokens: (json['estimatedSavedTokens'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'promptTokens': promptTokens,
      'outputTokens': outputTokens,
      'cachedHits': cachedHits,
      'estimatedSavedTokens': estimatedSavedTokens,
    };
  }
}
