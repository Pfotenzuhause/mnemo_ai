/// A structured study note generated automatically or edited by the learner.
class StudyNote {
  const StudyNote({
    required this.id,
    required this.title,
    required this.summary,
    this.bulletPoints = const [],
    this.keyTerms = const [],
    this.createdByAi = true,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String summary;
  final List<String> bulletPoints;
  final List<String> keyTerms;
  final bool createdByAi;
  final DateTime updatedAt;

  StudyNote copyWith({
    String? id,
    String? title,
    String? summary,
    List<String>? bulletPoints,
    List<String>? keyTerms,
    bool? createdByAi,
    DateTime? updatedAt,
  }) {
    return StudyNote(
      id: id ?? this.id,
      title: title ?? this.title,
      summary: summary ?? this.summary,
      bulletPoints: bulletPoints ?? this.bulletPoints,
      keyTerms: keyTerms ?? this.keyTerms,
      createdByAi: createdByAi ?? this.createdByAi,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  String toMarkdown() {
    final buffer = StringBuffer()
      ..writeln('## $title')
      ..writeln()
      ..writeln(summary)
      ..writeln();
    if (bulletPoints.isNotEmpty) {
      for (final point in bulletPoints) {
        buffer.writeln('- $point');
      }
      buffer.writeln();
    }
    if (keyTerms.isNotEmpty) {
      buffer.writeln('**Key Terms:** ${keyTerms.join(', ')}');
    }
    return buffer.toString().trim();
  }

  factory StudyNote.fromJson(Map<String, dynamic> json) {
    return StudyNote(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'Untitled Note',
      summary: json['summary'] as String? ?? '',
      bulletPoints: (json['bulletPoints'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      keyTerms: (json['keyTerms'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      createdByAi: json['createdByAi'] as bool? ?? true,
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'summary': summary,
      'bulletPoints': bulletPoints,
      'keyTerms': keyTerms,
      'createdByAi': createdByAi,
      'updatedAt': updatedAt.toIso8601String(),
    };
  }
}
