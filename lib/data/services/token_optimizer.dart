import '../../domain/models/chat_message.dart';
import '../../domain/models/flashcard.dart';
import '../../domain/models/study_note.dart';
import '../../domain/models/whiteboard_element.dart';

/// Builds compact prompts, compressed history, and concise Gemini tool schemas
/// to minimize token consumption on every turn.
class TokenOptimizer {
  const TokenOptimizer();

  /// Ultra-compact system prompt (~140 tokens instead of 700+).
  String buildSystemInstruction({
    required bool tokenSaver,
    required String workspaceDigest,
  }) {
    final modeLine = tokenSaver
        ? 'Be natural, clear, and concise (3-5 spoken-friendly sentences). Draw up to 5 clean diagram elements, 1 note, and 2 flashcards.'
        : 'Give a warm, clear explanation suitable for voice playback. Build a clean visual diagram (5-8 elements), 1 structured note, and 2-3 flashcards.';

    return '''You are Mnemo AI, a friendly, brilliant visual tutor. Reply in the exact language of the user (German if asked in German, English if asked in English).
Workflow per topic:
1) Call update_activity as you transition stages.
2) Explain clearly in chat in natural spoken-friendly prose (avoid heavy markdown tables).
3) Draw an illustrative neon diagram on the 700x450 whiteboard using draw_shape (supports rounded_rect, circle, sun, diamond, formula_box), draw_arrow (with optional line_only=true for rays/stems/axes), and add_text. Space items cleanly without overlaps.
4) Call create_note with crisp bullets and key exam terms.
5) Call create_flashcard for active recall.
6) Finish with update_activity(stage="completed").
$modeLine
Workspace state: $workspaceDigest''';
  }

  /// Summarizes current workspace state in ~30 tokens instead of full JSON dumps.
  String buildWorkspaceDigest({
    required List<WhiteboardElement> elements,
    required List<StudyNote> notes,
    required List<Flashcard> flashcards,
  }) {
    final recentLabels = elements
        .where((e) => e.label.trim().isNotEmpty)
        .take(5)
        .map((e) => e.label.trim())
        .join(', ');
    final noteTitles = notes.take(3).map((n) => n.title).join(', ');
    return 'Board:${elements.length} items${recentLabels.isNotEmpty ? " [$recentLabels]" : ""}; '
        'Notes:${notes.length}${noteTitles.isNotEmpty ? " [$noteTitles]" : ""}; '
        'Cards:${flashcards.length}.';
  }

  /// Compacts chat history to a sliding window of the last [maxRecentTurns] messages
  /// plus a short 1-line digest of older turns so token count stays bounded.
  List<Map<String, dynamic>> buildCompactContents({
    required List<ChatMessage> history,
    required String currentUserPrompt,
    required bool tokenSaver,
  }) {
    final cleanHistory = history
        .where((m) => !m.isError && !m.isStreaming && m.text.trim().isNotEmpty)
        .toList();

    final maxTurns = tokenSaver ? 4 : 6;
    final maxCharsPerMsg = tokenSaver ? 360 : 650;

    final contents = <Map<String, dynamic>>[];

    if (cleanHistory.length > maxTurns) {
      final older = cleanHistory.sublist(0, cleanHistory.length - maxTurns);
      final topics = older
          .where((m) => m.role == ChatRole.user)
          .map((m) => _truncate(m.text.replaceAll('\n', ' '), 60))
          .take(4)
          .join(' | ');
      if (topics.isNotEmpty) {
        contents.add({
          'role': 'user',
          'parts': [
            {'text': 'Prior lesson topics covered: $topics'}
          ],
        });
        contents.add({
          'role': 'model',
          'parts': [
            {'text': 'Understood, continuing the lesson.'}
          ],
        });
      }
    }

    final recent = cleanHistory.length > maxTurns
        ? cleanHistory.sublist(cleanHistory.length - maxTurns)
        : cleanHistory;

    for (final msg in recent) {
      final role = msg.role == ChatRole.user ? 'user' : 'model';
      final text = _truncate(msg.text, maxCharsPerMsg);
      // Merge consecutive turns of the same role to satisfy Gemini turn alternation.
      if (contents.isNotEmpty && contents.last['role'] == role) {
        final prevParts = contents.last['parts'] as List<dynamic>;
        prevParts.add({'text': text});
      } else {
        contents.add({
          'role': role,
          'parts': [
            {'text': text}
          ],
        });
      }
    }

    if (contents.isNotEmpty && contents.last['role'] == 'user') {
      final prevParts = contents.last['parts'] as List<dynamic>;
      prevParts.add({'text': currentUserPrompt});
    } else {
      contents.add({
        'role': 'user',
        'parts': [
          {'text': currentUserPrompt}
        ],
      });
    }

    return contents;
  }

  /// Minimal-token Gemini function declarations.
  List<Map<String, dynamic>> buildToolDeclarations() {
    return [
      {
        'functionDeclarations': [
          {
            'name': 'update_activity',
            'description': 'Report current AI stage and active panel to the UI.',
            'parameters': {
              'type': 'OBJECT',
              'properties': {
                'stage': {
                  'type': 'STRING',
                  'description':
                      'analyzing|explaining|drawing|taking_notes|creating_flashcards|completed',
                },
                'message': {'type': 'STRING'},
                'target_panel': {
                  'type': 'STRING',
                  'description': 'chat|whiteboard|notes|flashcards',
                },
              },
              'required': ['stage', 'message'],
            },
          },
          {
            'name': 'draw_shape',
            'description': 'Draw a labeled node/box/formula on the whiteboard.',
            'parameters': {
              'type': 'OBJECT',
              'properties': {
                'shape': {
                  'type': 'STRING',
                  'description':
                      'rounded_rect|circle|sun|diamond|formula_box|callout',
                },
                'x': {'type': 'NUMBER'},
                'y': {'type': 'NUMBER'},
                'width': {'type': 'NUMBER'},
                'height': {'type': 'NUMBER'},
                'label': {'type': 'STRING'},
                'color': {
                  'type': 'STRING',
                  'description': 'cyan|turquoise|purple|blue|amber|emerald',
                },
              },
              'required': ['shape', 'x', 'y', 'label'],
            },
          },
          {
            'name': 'draw_arrow',
            'description': 'Draw a directional arrow between two canvas points.',
            'parameters': {
              'type': 'OBJECT',
              'properties': {
                'from_x': {'type': 'NUMBER'},
                'from_y': {'type': 'NUMBER'},
                'to_x': {'type': 'NUMBER'},
                'to_y': {'type': 'NUMBER'},
                'label': {'type': 'STRING'},
                'color': {'type': 'STRING'},
                'line_only': {
                  'type': 'BOOLEAN',
                  'description': 'True for clean line without arrowhead',
                },
              },
              'required': ['from_x', 'from_y', 'to_x', 'to_y'],
            },
          },
          {
            'name': 'add_text',
            'description': 'Place a heading or formula text on the whiteboard.',
            'parameters': {
              'type': 'OBJECT',
              'properties': {
                'x': {'type': 'NUMBER'},
                'y': {'type': 'NUMBER'},
                'text': {'type': 'STRING'},
                'color': {'type': 'STRING'},
              },
              'required': ['x', 'y', 'text'],
            },
          },
          {
            'name': 'create_note',
            'description': 'Create a structured study note from the lesson.',
            'parameters': {
              'type': 'OBJECT',
              'properties': {
                'title': {'type': 'STRING'},
                'summary': {'type': 'STRING'},
                'bullet_points': {
                  'type': 'ARRAY',
                  'items': {'type': 'STRING'},
                },
                'key_terms': {
                  'type': 'ARRAY',
                  'items': {'type': 'STRING'},
                },
              },
              'required': ['title', 'summary', 'bullet_points'],
            },
          },
          {
            'name': 'create_flashcard',
            'description': 'Create one Q&A flashcard for active recall.',
            'parameters': {
              'type': 'OBJECT',
              'properties': {
                'front': {'type': 'STRING'},
                'back': {'type': 'STRING'},
                'topic': {'type': 'STRING'},
              },
              'required': ['front', 'back'],
            },
          },
        ],
      }
    ];
  }

  /// Estimates tokens saved compared to uncompacted full-context history.
  int estimateSavedTokens({
    required int totalMessages,
    required int elementsCount,
    required int notesCount,
  }) {
    final omittedTurns = totalMessages > 4 ? (totalMessages - 4) : 0;
    return omittedTurns * 140 + elementsCount * 35 + notesCount * 60;
  }

  String _truncate(String input, int maxChars) {
    final trimmed = input.trim();
    if (trimmed.length <= maxChars) return trimmed;
    return '${trimmed.substring(0, maxChars - 1)}…';
  }
}
