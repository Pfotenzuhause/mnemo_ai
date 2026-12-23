# Mnemo AI — Futuristic Cross-Platform AI Learning Environment

**Mnemo AI** is a cross-platform Flutter & Dart educational workspace for **Windows** (`.exe` installer) and **Android** (`.apk` / `.aab`), featuring glassmorphism floating panels, an infinite interactive whiteboard, automatic structured notes, active-recall flashcards, and a live AI pointer synchronized with real Gemini tool calls.

## Key Features

- **10-Key Gemini API Rotation Pool (`ApiKeyPoolRepository`)**:
  - Securely store up to **10 Gemini API keys** (via Windows DPAPI / Android `EncryptedSharedPreferences`), including single-key entry and **Bulk Paste**.
  - Automatic round-robin rotation and seamless mid-request failover on HTTP `429` (`RESOURCE_EXHAUSTED`), daily quota exhaustion, or invalid keys.
  - Per-key live health telemetry (`Ready`, `Cooldown`, `Quota Maxed`, `Invalid Key`, `Disabled`), request counts, and zero-token key verification.
- **Token-Saving Architecture (`TokenOptimizer` + `ResponseCacheService`)**:
  - Defaults to efficient Gemini Flash models (`gemini-2.5-flash` Balanced / `gemini-2.5-flash-lite` Eco Saver) with `thinkingBudget: 0` in Eco/Balanced modes.
  - Compacts chat history into a bounded sliding window + workspace state digest instead of resending raw transcripts or full canvas coordinates.
  - LRU local response cache serves identical repeated queries at **0 API tokens**.
- **Real-Time AI Agent Visualization (`AgentEventBus` + `AgentPointerOverlay`)**:
  - Synchronized live cursor glides to the exact panel or whiteboard `(x, y)` coordinate currently being drawn or edited via Gemini function calling (`update_activity`, `draw_shape`, `draw_arrow`, `add_text`, `create_note`, `create_flashcard`).
- **Four Core Workspace Panels**:
  1. **Mnemo Chat**: Streaming explanations, tool-action badges, token telemetry, starter prompts, and voice input (`speech_to_text`).
  2. **Live Whiteboard**: Infinite pan/zoom vector canvas (`InteractiveViewer` + `CustomPainter`), real-time animated AI shapes/arrows/formulas, plus manual pen, box, arrow, and text tools.
  3. **Automatic Notes**: Auto-generated structured notes with summaries, bullet points, key term chips, search filtering, manual creation, and Markdown export.
  4. **Flashcards**: 3D flip animation, spaced-repetition mastery tracking (`Review` / `Got It`), topic filtering, and progress bar.
- **Adaptive Windows & Android Layouts**:
  - **Windows Desktop (`>= 900px`)**: Draggable, resizable, minimizable, maximizable glassmorphism floating windows with keyboard shortcuts (`Ctrl+1..4`, `Ctrl+K`, `Ctrl+R`, `Ctrl+,`).
  - **Android Mobile (`< 900px`)**: Mobile-first touch layout with full-screen whiteboard gestures and bottom navigation with unread AI update badges.

## Project Structure

```text
lib/
├── main.dart
├── domain/models/          # Immutable models & AgentEventBus
├── data/
│   ├── repositories/       # ApiKeyPoolRepository (10 keys), LessonPersistenceRepository
│   └── services/           # GeminiClient (SSE), AgentOrchestrator, TokenOptimizer, ResponseCacheService, VoiceInputService
└── ui/
    ├── core/               # MnemoTheme, AmbientBackground particles, GlassPanel, AiActivityBanner, AgentPointerOverlay
    ├── features/           # chat, whiteboard, notes, flashcards, settings (MVVM)
    └── workspace/          # WorkspaceCoordinator, DesktopWorkspaceView, MobileWorkspaceView, MnemoShell
```

## Setup & Build Instructions

> **Prerequisite:** Install [Flutter SDK](https://docs.flutter.dev/get-started/install) (`>= 3.24`), Dart (`>= 3.5`), Visual Studio (Desktop development with C++) for Windows, Android SDK + JDK 17 for Android, and [Inno Setup 6](https://jrsoftware.org/isinfo.php) for the Windows `.exe` installer.

```powershell
cd C:\Users\alaat\.gemini\antigravity\scratch\mnemo_ai

# Generate missing platform runner scaffolding if building from a fresh clone:
flutter create --platforms=windows,android . --project-name mnemo_ai --org com.mnemoai

# Fetch dependencies & run checks:
flutter pub get
flutter analyze
flutter test

# Build Windows release & EXE installer:
flutter build windows --release
& "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" installer\mnemo_ai.iss

# Build Android APK and App Bundle (AAB):
flutter build apk --release
flutter build appbundle --release
```

A ready-to-use CI pipeline is also included at `.github/workflows/build.yml`.
