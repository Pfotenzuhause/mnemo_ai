import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../domain/models/flashcard.dart';
import '../../../core/theme/mnemo_theme.dart';
import '../view_models/flashcards_view_model.dart';

class FlashcardsPanelView extends StatelessWidget {
  const FlashcardsPanelView({super.key, required this.viewModel});

  final FlashcardsViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final cards = viewModel.visibleCards;
        final current = viewModel.currentCard;

        return Column(
          children: [
            _buildHeader(context),
            if (viewModel.topics.isNotEmpty) _buildTopicStrip(),
            Expanded(
              child: current == null
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'Active-recall flashcards generated during your lessons will appear here.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: MnemoColors.textMuted,
                          ),
                        ),
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                      child: Column(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: viewModel.toggleFlip,
                              child: _FlipCard(
                                card: current,
                                isFlipped: viewModel.isFlipped,
                                isHighlighted:
                                    current.id == viewModel.highlightedCardId,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          _buildControls(current, cards.length),
                        ],
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context) {
    final total = viewModel.allCards.length;
    final mastered = viewModel.masteredCount;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  total == 0
                      ? '0 cards'
                      : '$mastered / $total Mastered',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: MnemoColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: viewModel.masteryProgress,
                    minHeight: 5,
                    backgroundColor: Colors.white.withValues(alpha: 0.08),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      MnemoColors.purple,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Add flashcard',
            onPressed: () => _showAddCardDialog(context),
            icon: const Icon(
              Icons.add_card_rounded,
              size: 19,
              color: MnemoColors.cyan,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopicStrip() {
    return SizedBox(
      height: 32,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          _topicChip(null, 'All'),
          for (final topic in viewModel.topics) _topicChip(topic, topic),
        ],
      ),
    );
  }

  Widget _topicChip(String? topic, String label) {
    final selected = viewModel.selectedTopic == topic;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 11)),
        selected: selected,
        onSelected: (_) => viewModel.setTopicFilter(topic),
        visualDensity: VisualDensity.compact,
        selectedColor: MnemoColors.purple.withValues(alpha: 0.28),
        backgroundColor: Colors.white.withValues(alpha: 0.05),
      ),
    );
  }

  Widget _buildControls(Flashcard current, int totalVisible) {
    return Row(
      children: [
        IconButton(
          tooltip: 'Previous card',
          onPressed: totalVisible > 1 ? viewModel.previousCard : null,
          icon: const Icon(Icons.chevron_left_rounded),
          visualDensity: VisualDensity.compact,
        ),
        Text(
          '${viewModel.activeIndex + 1}/$totalVisible',
          style: const TextStyle(
            fontSize: 12,
            color: MnemoColors.textSecondary,
          ),
        ),
        IconButton(
          tooltip: 'Next card',
          onPressed: totalVisible > 1 ? viewModel.nextCard : null,
          icon: const Icon(Icons.chevron_right_rounded),
          visualDensity: VisualDensity.compact,
        ),
        const Spacer(),
        OutlinedButton(
          onPressed: () => viewModel.rateCurrentCard(mastered: false),
          style: OutlinedButton.styleFrom(
            foregroundColor: MnemoColors.amber,
            side: BorderSide(color: MnemoColors.amber.withValues(alpha: 0.5)),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: Size.zero,
          ),
          child: const Text('Review', style: TextStyle(fontSize: 12)),
        ),
        const SizedBox(width: 6),
        FilledButton(
          onPressed: () => viewModel.rateCurrentCard(mastered: true),
          style: FilledButton.styleFrom(
            backgroundColor: MnemoColors.emerald.withValues(alpha: 0.22),
            foregroundColor: MnemoColors.emerald,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: Size.zero,
          ),
          child: const Text('Got It', style: TextStyle(fontSize: 12)),
        ),
        const SizedBox(width: 4),
        IconButton(
          tooltip: 'Delete card',
          onPressed: () => viewModel.deleteCard(current.id),
          icon: const Icon(Icons.delete_outline_rounded, size: 17),
          color: MnemoColors.textMuted,
          visualDensity: VisualDensity.compact,
        ),
      ],
    );
  }

  Future<void> _showAddCardDialog(BuildContext context) async {
    final frontCtrl = TextEditingController();
    final backCtrl = TextEditingController();
    final topicCtrl = TextEditingController(text: 'Custom');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MnemoColors.midnightBlue,
        title: const Text('New Flashcard'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: topicCtrl,
              decoration: const InputDecoration(labelText: 'Topic'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: frontCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Question (Front)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: backCtrl,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Answer (Back)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (ok == true &&
        frontCtrl.text.trim().isNotEmpty &&
        backCtrl.text.trim().isNotEmpty) {
      viewModel.addCard(
        front: frontCtrl.text,
        back: backCtrl.text,
        topic: topicCtrl.text,
        createdByAi: false,
      );
    }
  }
}

class _FlipCard extends StatelessWidget {
  const _FlipCard({
    required this.card,
    required this.isFlipped,
    required this.isHighlighted,
  });

  final Flashcard card;
  final bool isFlipped;
  final bool isHighlighted;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: isFlipped ? math.pi : 0),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutBack,
      builder: (context, angle, _) {
        final showBack = angle > math.pi / 2;
        final displayAngle = showBack ? angle - math.pi : angle;

        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0014)
            ..rotateY(displayAngle),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: showBack
                  ? MnemoColors.chatReplyGradient
                  : MnemoColors.flashcardFrontGradient,
              border: Border.all(
                color: isHighlighted
                    ? MnemoColors.amber
                    : Colors.white.withValues(alpha: 0.22),
                width: isHighlighted ? 1.8 : 1.0,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        showBack ? 'ANTWORT' : 'FRAGE • ${card.topic}',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      card.masteryLabel,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      child: Text(
                        showBack ? card.back : card.front,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: showBack ? 14 : 15.5,
                          fontWeight:
                              showBack ? FontWeight.w500 : FontWeight.w700,
                          height: 1.45,
                          color: MnemoColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
                const Center(
                  child: Text(
                    'Tippen zum Umdrehen',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white70,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
