import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../../data/repositories/lesson_persistence_repository.dart';
import '../../../../domain/models/flashcard.dart';

/// Manages interactive flashcards, flip state, mastery progression, and topic filters.
class FlashcardsViewModel extends ChangeNotifier {
  FlashcardsViewModel({required LessonPersistenceRepository persistence})
      : _persistence = persistence;

  final LessonPersistenceRepository _persistence;
  final Uuid _uuid = const Uuid();

  final List<Flashcard> _cards = [];
  int _activeIndex = 0;
  bool _isFlipped = false;
  String? _selectedTopic;
  String? _highlightedCardId;
  Timer? _highlightTimer;

  List<Flashcard> get allCards => List.unmodifiable(_cards);
  bool get isFlipped => _isFlipped;
  String? get selectedTopic => _selectedTopic;
  String? get highlightedCardId => _highlightedCardId;

  List<String> get topics {
    final set = <String>{};
    for (final c in _cards) {
      if (c.topic.trim().isNotEmpty) set.add(c.topic.trim());
    }
    return set.toList()..sort();
  }

  List<Flashcard> get visibleCards {
    if (_selectedTopic == null || _selectedTopic!.isEmpty) {
      return List.unmodifiable(_cards);
    }
    return _cards.where((c) => c.topic == _selectedTopic).toList();
  }

  int get activeIndex {
    final visible = visibleCards;
    if (visible.isEmpty) return 0;
    return _activeIndex.clamp(0, visible.length - 1);
  }

  Flashcard? get currentCard {
    final visible = visibleCards;
    if (visible.isEmpty) return null;
    return visible[activeIndex];
  }

  double get masteryProgress {
    if (_cards.isEmpty) return 0;
    final totalPoints = _cards.fold<int>(0, (sum, c) => sum + c.masteryLevel);
    return (totalPoints / (_cards.length * 3)).clamp(0.0, 1.0);
  }

  int get masteredCount => _cards.where((c) => c.isMastered).length;

  Future<void> load() async {
    final loaded = await _persistence.loadFlashcards();
    _cards
      ..clear()
      ..addAll(loaded);
    notifyListeners();
  }

  void setTopicFilter(String? topic) {
    _selectedTopic = topic;
    _activeIndex = 0;
    _isFlipped = false;
    notifyListeners();
  }

  void toggleFlip() {
    _isFlipped = !_isFlipped;
    notifyListeners();
  }

  void nextCard() {
    final visible = visibleCards;
    if (visible.isEmpty) return;
    _activeIndex = (_activeIndex + 1) % visible.length;
    _isFlipped = false;
    notifyListeners();
  }

  void previousCard() {
    final visible = visibleCards;
    if (visible.isEmpty) return;
    _activeIndex = (_activeIndex - 1 + visible.length) % visible.length;
    _isFlipped = false;
    notifyListeners();
  }

  Future<void> rateCurrentCard({required bool mastered}) async {
    final card = currentCard;
    if (card == null) return;
    final idx = _cards.indexWhere((c) => c.id == card.id);
    if (idx == -1) return;

    final nextLevel = mastered
        ? (card.masteryLevel + 1).clamp(0, 3)
        : (card.masteryLevel - 1).clamp(0, 3);

    _cards[idx] = card.copyWith(
      masteryLevel: nextLevel,
      reviewCount: card.reviewCount + 1,
      lastReviewedAt: DateTime.now(),
    );
    _isFlipped = false;
    final visible = visibleCards;
    if (visible.length > 1) {
      _activeIndex = (_activeIndex + 1) % visible.length;
    }
    notifyListeners();
    await _persistence.saveFlashcards(_cards);
  }

  String addCard({
    required String front,
    required String back,
    required String topic,
    bool createdByAi = true,
  }) {
    final id = _uuid.v4();
    _cards.insert(
      0,
      Flashcard(
        id: id,
        front: front.trim(),
        back: back.trim(),
        topic: topic.trim().isEmpty ? 'Lesson' : topic.trim(),
        createdByAi: createdByAi,
      ),
    );
    _activeIndex = 0;
    _isFlipped = false;
    _highlightedCardId = id;
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(milliseconds: 1800), () {
      _highlightedCardId = null;
      notifyListeners();
    });
    _persistence.saveFlashcards(_cards);
    notifyListeners();
    return id;
  }

  Future<void> deleteCard(String id) async {
    _cards.removeWhere((c) => c.id == id);
    _activeIndex = 0;
    _isFlipped = false;
    notifyListeners();
    await _persistence.saveFlashcards(_cards);
  }

  Future<void> clearAll() async {
    _cards.clear();
    _activeIndex = 0;
    _isFlipped = false;
    notifyListeners();
    await _persistence.saveFlashcards(_cards);
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    super.dispose();
  }
}
