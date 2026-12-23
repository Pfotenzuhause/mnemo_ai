import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'voice_input_desktop_stub.dart'
    if (dart.library.io) 'voice_input_desktop_io.dart';

/// Cross-platform Speech-to-Text service.
/// Uses `speech_to_text` on Android/iOS/macOS/Web and native Windows
/// `System.Speech.Recognition` on Windows desktop.
class VoiceInputService extends ChangeNotifier {
  final SpeechToText _speech = SpeechToText();
  final WindowsSpeechBridge _windowsBridge = WindowsSpeechBridge();

  bool _initialized = false;
  bool _isAvailable = false;
  bool _isListening = false;
  String _lastWords = '';
  String? _error;

  bool get isAvailable => _isAvailable;
  bool get isListening => _isListening;
  String get lastWords => _lastWords;
  String? get error => _error;

  bool get _isWindowsDesktop =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  Future<bool> ensureInitialized() async {
    if (_initialized) return _isAvailable;
    _initialized = true;

    if (_isWindowsDesktop) {
      _isAvailable = true;
      notifyListeners();
      return true;
    }

    try {
      _isAvailable = await _speech.initialize(
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') {
            _isListening = false;
            notifyListeners();
          }
        },
        onError: (err) {
          _error = err.errorMsg;
          _isListening = false;
          notifyListeners();
        },
      );
    } catch (e) {
      _isAvailable = false;
      _error = 'Voice input unavailable ($e).';
    }
    notifyListeners();
    return _isAvailable;
  }

  Future<void> toggleListening({
    required ValueChanged<String> onTranscript,
  }) async {
    if (_isListening) {
      await stop();
      return;
    }

    _error = null;
    if (_isWindowsDesktop) {
      _isListening = true;
      _lastWords = '';
      notifyListeners();
      await _windowsBridge.start(
        onTranscript: (words) {
          _lastWords = words;
          onTranscript(words);
        },
        onError: (err) {
          _error ??= err;
          _isListening = false;
          notifyListeners();
        },
        onStopped: () {
          if (_isListening) {
            _isListening = false;
            notifyListeners();
          }
        },
      );
      return;
    }

    final ok = await ensureInitialized();
    if (!ok) {
      _error ??= 'Microphone or speech service is unavailable.';
      notifyListeners();
      return;
    }

    _isListening = true;
    _lastWords = '';
    notifyListeners();

    await _speech.listen(
      onResult: (result) {
        _lastWords = result.recognizedWords;
        onTranscript(_lastWords);
        if (result.finalResult) {
          _isListening = false;
          notifyListeners();
        }
      },
      listenOptions: SpeechListenOptions(
        partialResults: true,
        cancelOnError: true,
      ),
    );
  }

  Future<void> stop() async {
    if (_isWindowsDesktop) {
      await _windowsBridge.stop();
      _isListening = false;
      notifyListeners();
      return;
    }

    if (_isListening) {
      await _speech.stop();
      _isListening = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _windowsBridge.dispose();
    super.dispose();
  }
}
