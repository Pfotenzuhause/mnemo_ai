/// Interactive learning flashcard with mastery tracking.
class Flashcard {
  const Flashcard({
    required this.id,
    required this.front,
    required this.back,
    this.topic = 'General',
    this.masteryLevel = 0,
    this.reviewCount = 0,
    this.lastReviewedAt,
    this.createdByAi = true,
  });

  final String id;
  final String front;
  final String back;
  final String topic;
  final int masteryLevel; // 0 = New, 1 = Learning, 2 = Familiar, 3 = Mastered
  final int reviewCount;
  final DateTime? lastReviewedAt;
  final bool createdByAi;

  bool get isMastered => masteryLevel >= 3;

  String get masteryLabel => switch (masteryLevel) {
        0 => 'New',
        1 => 'Learning',
        2 => 'Familiar',
        _ => 'Mastered',
      };

  Flashcard copyWith({
    String? id,
    String? front,
    String? back,
    String? topic,
    int? masteryLevel,
    int? reviewCount,
    DateTime? lastReviewedAt,
    bool? createdByAi,
  }) {
    return Flashcard(
      id: id ?? this.id,
      front: front ?? this.front,
      back: back ?? this.back,
      topic: topic ?? this.topic,
      masteryLevel: masteryLevel ?? this.masteryLevel,
      reviewCount: reviewCount ?? this.reviewCount,
      lastReviewedAt: lastReviewedAt ?? this.lastReviewedAt,
      createdByAi: createdByAi ?? this.createdByAi,
    );
  }

  factory Flashcard.fromJson(Map<String, dynamic> json) {
    return Flashcard(
      id: json['id'] as String? ?? '',
      front: json['front'] as String? ?? '',
      back: json['back'] as String? ?? '',
      topic: json['topic'] as String? ?? 'General',
      masteryLevel: (json['masteryLevel'] as num?)?.toInt() ?? 0,
      reviewCount: (json['reviewCount'] as num?)?.toInt() ?? 0,
      lastReviewedAt: json['lastReviewedAt'] != null
          ? DateTime.tryParse(json['lastReviewedAt'] as String)
          : null,
      createdByAi: json['createdByAi'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'front': front,
      'back': back,
      'topic': topic,
      'masteryLevel': masteryLevel,
      'reviewCount': reviewCount,
      'lastReviewedAt': lastReviewedAt?.toIso8601String(),
      'createdByAi': createdByAi,
    };
  }
}
