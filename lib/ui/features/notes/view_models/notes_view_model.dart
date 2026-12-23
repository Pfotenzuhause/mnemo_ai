import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../../data/repositories/lesson_persistence_repository.dart';
import '../../../../domain/models/study_note.dart';

/// Manages structured automatic study notes with search, editing, and AI highlight.
class NotesViewModel extends ChangeNotifier {
  NotesViewModel({required LessonPersistenceRepository persistence})
      : _persistence = persistence;

  final LessonPersistenceRepository _persistence;
  final Uuid _uuid = const Uuid();

  final List<StudyNote> _notes = [];
  String _searchQuery = '';
  String? _highlightedNoteId;
  Timer? _highlightTimer;

  List<StudyNote> get allNotes => List.unmodifiable(_notes);
  String get searchQuery => _searchQuery;
  String? get highlightedNoteId => _highlightedNoteId;

  List<StudyNote> get filteredNotes {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return List.unmodifiable(_notes);
    return _notes.where((n) {
      return n.title.toLowerCase().contains(q) ||
          n.summary.toLowerCase().contains(q) ||
          n.bulletPoints.any((b) => b.toLowerCase().contains(q)) ||
          n.keyTerms.any((t) => t.toLowerCase().contains(q));
    }).toList();
  }

  Future<void> load() async {
    final loaded = await _persistence.loadNotes();
    _notes
      ..clear()
      ..addAll(loaded);
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  String upsertNote({
    required String title,
    required String summary,
    required List<String> bulletPoints,
    required List<String> keyTerms,
    bool createdByAi = true,
  }) {
    final normalized = title.trim().toLowerCase();
    final existingIdx =
        _notes.indexWhere((n) => n.title.trim().toLowerCase() == normalized);

    late final String id;
    if (existingIdx != -1) {
      final existing = _notes[existingIdx];
      id = existing.id;
      final mergedBullets = <String>{
        ...existing.bulletPoints,
        ...bulletPoints,
      }.toList();
      final mergedTerms = <String>{
        ...existing.keyTerms,
        ...keyTerms,
      }.toList();
      _notes[existingIdx] = existing.copyWith(
        summary: summary.trim().isNotEmpty ? summary.trim() : existing.summary,
        bulletPoints: mergedBullets,
        keyTerms: mergedTerms,
        updatedAt: DateTime.now(),
      );
    } else {
      id = _uuid.v4();
      _notes.insert(
        0,
        StudyNote(
          id: id,
          title: title.trim(),
          summary: summary.trim(),
          bulletPoints: bulletPoints,
          keyTerms: keyTerms,
          createdByAi: createdByAi,
          updatedAt: DateTime.now(),
        ),
      );
    }

    _triggerHighlight(id);
    _persistence.saveNotes(_notes);
    notifyListeners();
    return id;
  }

  Future<void> deleteNote(String id) async {
    _notes.removeWhere((n) => n.id == id);
    notifyListeners();
    await _persistence.saveNotes(_notes);
  }

  Future<void> clearNotes() async {
    _notes.clear();
    notifyListeners();
    await _persistence.saveNotes(_notes);
  }

  String exportAllAsMarkdown() {
    if (_notes.isEmpty) return '';
    return _notes.map((n) => n.toMarkdown()).join('\n\n---\n\n');
  }

  void _triggerHighlight(String id) {
    _highlightedNoteId = id;
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(milliseconds: 1800), () {
      _highlightedNoteId = null;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    super.dispose();
  }
}
