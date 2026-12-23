/// Identifies the four core workspace panels in Mnemo AI.
enum PanelId {
  chat('Mnemo Chat', 'Ctrl+1'),
  whiteboard('Live Whiteboard', 'Ctrl+2'),
  notes('Automatic Notes', 'Ctrl+3'),
  flashcards('Flashcards', 'Ctrl+4');

  const PanelId(this.title, this.shortcutHint);

  final String title;
  final String shortcutHint;

  static PanelId fromWireName(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'chat' || 'mnemo_chat' => PanelId.chat,
      'whiteboard' || 'canvas' || 'board' => PanelId.whiteboard,
      'notes' || 'automatic_notes' => PanelId.notes,
      'flashcards' || 'cards' => PanelId.flashcards,
      _ => PanelId.chat,
    };
  }
}
