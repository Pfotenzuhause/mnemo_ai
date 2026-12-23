import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/chat_message.dart';
import '../../domain/models/flashcard.dart';
import '../../domain/models/floating_window_state.dart';
import '../../domain/models/panel_id.dart';
import '../../domain/models/study_note.dart';
import '../../domain/models/whiteboard_element.dart';

/// Persists workspace lessons, canvas elements, notes, flashcards, and window geometry.
class LessonPersistenceRepository {
  static const _chatKey = 'mnemo_chat_history_v1';
  static const _boardKey = 'mnemo_whiteboard_v1';
  static const _notesKey = 'mnemo_notes_v1';
  static const _cardsKey = 'mnemo_flashcards_v1';
  static const _windowsKey = 'mnemo_windows_v1';
  static const _streakCountKey = 'mnemo_streak_count_v1';
  static const _streakDateKey = 'mnemo_streak_date_v1';

  SharedPreferences? _prefs;

  Future<SharedPreferences> _getPrefs() async =>
      _prefs ??= await SharedPreferences.getInstance();

  Future<List<ChatMessage>> loadMessages() async {
    final raw = (await _getPrefs()).getString(_chatKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(ChatMessage.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveMessages(List<ChatMessage> messages) async {
    final clean = messages.where((m) => !m.isStreaming).toList();
    await (await _getPrefs())
        .setString(_chatKey, jsonEncode(clean.map((m) => m.toJson()).toList()));
  }

  Future<List<WhiteboardElement>> loadWhiteboard() async {
    final raw = (await _getPrefs()).getString(_boardKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(WhiteboardElement.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveWhiteboard(List<WhiteboardElement> elements) async {
    await (await _getPrefs()).setString(
      _boardKey,
      jsonEncode(elements.map((e) => e.toJson()).toList()),
    );
  }

  Future<List<StudyNote>> loadNotes() async {
    final raw = (await _getPrefs()).getString(_notesKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(StudyNote.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveNotes(List<StudyNote> notes) async {
    await (await _getPrefs()).setString(
      _notesKey,
      jsonEncode(notes.map((n) => n.toJson()).toList()),
    );
  }

  Future<List<Flashcard>> loadFlashcards() async {
    final raw = (await _getPrefs()).getString(_cardsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(Flashcard.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveFlashcards(List<Flashcard> cards) async {
    await (await _getPrefs()).setString(
      _cardsKey,
      jsonEncode(cards.map((c) => c.toJson()).toList()),
    );
  }

  Future<Map<PanelId, FloatingWindowState>> loadWindowStates() async {
    final raw = (await _getPrefs()).getString(_windowsKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final map = <PanelId, FloatingWindowState>{};
      for (final item in list.whereType<Map<String, dynamic>>()) {
        final state = FloatingWindowState.fromJson(item);
        map[state.panelId] = state;
      }
      return map;
    } catch (_) {
      return {};
    }
  }

  Future<void> saveWindowStates(
    Map<PanelId, FloatingWindowState> states,
  ) async {
    await (await _getPrefs()).setString(
      _windowsKey,
      jsonEncode(states.values.map((s) => s.toJson()).toList()),
    );
  }

  Future<int> loadStudyStreak() async {
    final prefs = await _getPrefs();
    return prefs.getInt(_streakCountKey) ?? 1;
  }

  Future<int> recordStudyActivity() async {
    final prefs = await _getPrefs();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todayIso = today.toIso8601String();
    final lastIso = prefs.getString(_streakDateKey);
    var count = prefs.getInt(_streakCountKey) ?? 0;

    if (lastIso == null) {
      count = 1;
    } else {
      final lastDate = DateTime.tryParse(lastIso);
      if (lastDate == null) {
        count = 1;
      } else {
        final diff = today.difference(lastDate).inDays;
        if (diff == 1) {
          count += 1;
        } else if (diff > 1) {
          count = 1;
        } else if (count == 0) {
          count = 1;
        }
      }
    }

    await prefs.setInt(_streakCountKey, count);
    await prefs.setString(_streakDateKey, todayIso);
    return count;
  }
}
