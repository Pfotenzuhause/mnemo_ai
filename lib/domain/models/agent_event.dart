import 'dart:async';
import 'dart:ui';

import 'panel_id.dart';

/// High-level lifecycle stages for the visible AI activity system.
enum AgentStage {
  idle('Ready', 0.0),
  analyzing('Analyzing Request', 0.15),
  explaining('Streaming Explanation', 0.35),
  drawing('Drawing on Whiteboard', 0.58),
  takingNotes('Structuring Notes', 0.78),
  creatingFlashcards('Generating Flashcards', 0.92),
  completed('Lesson Complete', 1.0),
  error('Attention Needed', 0.0);

  const AgentStage(this.defaultTitle, this.defaultProgress);

  final String defaultTitle;
  final double defaultProgress;

  static AgentStage fromWire(String? raw) {
    return switch (raw?.trim().toLowerCase()) {
      'analyzing' || 'analyze' => AgentStage.analyzing,
      'explaining' || 'explain' || 'chat' => AgentStage.explaining,
      'drawing' || 'draw' || 'whiteboard' => AgentStage.drawing,
      'taking_notes' || 'notes' || 'noting' => AgentStage.takingNotes,
      'creating_flashcards' || 'flashcards' => AgentStage.creatingFlashcards,
      'completed' || 'done' => AgentStage.completed,
      'error' => AgentStage.error,
      _ => AgentStage.explaining,
    };
  }
}

/// Immutable snapshot of what Mnemo AI is actively doing right now.
class AgentActivityState {
  const AgentActivityState({
    this.stage = AgentStage.idle,
    this.actionTitle = 'Ready to teach',
    this.description = 'Ask any question to start an interactive lesson.',
    this.progress = 0.0,
    this.activePanel,
    this.highlightedElementId,
    this.canvasTarget,
    this.pointerLabel,
    this.isPointerVisible = false,
  });

  final AgentStage stage;
  final String actionTitle;
  final String description;
  final double progress;
  final PanelId? activePanel;
  final String? highlightedElementId;
  final Offset? canvasTarget;
  final String? pointerLabel;
  final bool isPointerVisible;

  bool get isBusy =>
      stage != AgentStage.idle &&
      stage != AgentStage.completed &&
      stage != AgentStage.error;

  AgentActivityState copyWith({
    AgentStage? stage,
    String? actionTitle,
    String? description,
    double? progress,
    PanelId? activePanel,
    bool clearPanel = false,
    String? highlightedElementId,
    bool clearHighlight = false,
    Offset? canvasTarget,
    bool clearCanvasTarget = false,
    String? pointerLabel,
    bool clearPointerLabel = false,
    bool? isPointerVisible,
  }) {
    return AgentActivityState(
      stage: stage ?? this.stage,
      actionTitle: actionTitle ?? this.actionTitle,
      description: description ?? this.description,
      progress: progress ?? this.progress,
      activePanel: clearPanel ? null : (activePanel ?? this.activePanel),
      highlightedElementId: clearHighlight
          ? null
          : (highlightedElementId ?? this.highlightedElementId),
      canvasTarget:
          clearCanvasTarget ? null : (canvasTarget ?? this.canvasTarget),
      pointerLabel:
          clearPointerLabel ? null : (pointerLabel ?? this.pointerLabel),
      isPointerVisible: isPointerVisible ?? this.isPointerVisible,
    );
  }
}

/// Structured real-time events emitted by actual AI tool executions.
sealed class AgentEvent {
  const AgentEvent({required this.timestamp});

  final DateTime timestamp;
}

class AgentActivityChangedEvent extends AgentEvent {
  const AgentActivityChangedEvent({
    required super.timestamp,
    required this.stage,
    required this.description,
    this.panel,
    this.progress,
  });

  final AgentStage stage;
  final String description;
  final PanelId? panel;
  final double? progress;
}

class AgentPointerMovedEvent extends AgentEvent {
  const AgentPointerMovedEvent({
    required super.timestamp,
    required this.panel,
    required this.label,
    this.canvasPoint,
    this.elementId,
  });

  final PanelId panel;
  final String label;
  final Offset? canvasPoint;
  final String? elementId;
}

class AgentElementHighlightedEvent extends AgentEvent {
  const AgentElementHighlightedEvent({
    required super.timestamp,
    required this.panel,
    required this.elementId,
  });

  final PanelId panel;
  final String elementId;
}

/// Broadcast bus connecting AI tool execution to UI pointer & highlights.
class AgentEventBus {
  final StreamController<AgentEvent> _controller =
      StreamController<AgentEvent>.broadcast();

  Stream<AgentEvent> get stream => _controller.stream;

  void emit(AgentEvent event) {
    if (!_controller.isClosed) {
      _controller.add(event);
    }
  }

  void dispose() {
    _controller.close();
  }
}
