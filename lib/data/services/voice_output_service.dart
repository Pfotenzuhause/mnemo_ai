import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Text-to-Speech service tuned to select a natural Google-style female voice
/// across Android (Google TTS), Web, and Windows (SAPI5 / Natural voices).
class VoiceOutputService extends ChangeNotifier {
  VoiceOutputService({this.enableTtsEngine = true});

  static const _autoSpeakPrefKey = 'mnemo_auto_speak_v1';

  final bool enableTtsEngine;
  final FlutterTts _tts = FlutterTts();
  bool _initialized = false;
  bool _autoSpeak = true;
  bool _isSpeaking = false;
  String? _speakingMessageId;
  List<Map<String, String>> _cachedVoices = const [];

  bool get autoSpeak => _autoSpeak;
  bool get isSpeaking => _isSpeaking;
  String? get speakingMessageId => _speakingMessageId;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    if (!enableTtsEngine) {
      notifyListeners();
      return;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      _autoSpeak = prefs.getBool(_autoSpeakPrefKey) ?? true;

      _tts.setStartHandler(() {
        _isSpeaking = true;
        notifyListeners();
      });
      _tts.setCompletionHandler(() {
        _isSpeaking = false;
        _speakingMessageId = null;
        notifyListeners();
      });
      _tts.setCancelHandler(() {
        _isSpeaking = false;
        _speakingMessageId = null;
        notifyListeners();
      });
      _tts.setErrorHandler((_) {
        _isSpeaking = false;
        _speakingMessageId = null;
        notifyListeners();
      });

      final isWindows =
          !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
      await _tts.setSpeechRate(isWindows ? 0.52 : 0.48);
      await _tts.setPitch(1.0);
      await _tts.setVolume(1.0);

      final rawVoices = await _tts.getVoices;
      if (rawVoices is List) {
        _cachedVoices = rawVoices
            .whereType<Map<dynamic, dynamic>>()
            .map((m) => m.map((k, v) => MapEntry(k.toString(), v.toString())))
            .toList();
      }
    } catch (_) {
      // Gracefully degrade in test environments or headless runners.
    }
    notifyListeners();
  }

  Future<void> setAutoSpeak(bool enabled) async {
    _autoSpeak = enabled;
    notifyListeners();
    if (!enabled) {
      await stop();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_autoSpeakPrefKey, enabled);
    } catch (_) {}
  }

  Future<void> toggleAutoSpeak() => setAutoSpeak(!_autoSpeak);

  Future<void> speak(String rawText, {String? messageId}) async {
    final clean = _sanitizeForSpeech(rawText);
    if (clean.isEmpty || !enableTtsEngine) return;

    await initialize();
    await stop();

    final isGerman = _looksGerman(clean);
    final lang = isGerman ? 'de-DE' : 'en-US';

    try {
      await _tts.setLanguage(lang);
      final bestVoice = _pickFemaleVoice(
        exactLocale: isGerman ? 'de-de' : 'en-us',
        langPrefix: isGerman ? 'de' : 'en',
      );
      if (bestVoice != null) {
        await _tts.setVoice(bestVoice);
      }
      _speakingMessageId = messageId;
      _isSpeaking = true;
      notifyListeners();
      await _tts.speak(clean);
    } catch (_) {
      _isSpeaking = false;
      _speakingMessageId = null;
      notifyListeners();
    }
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
    _isSpeaking = false;
    _speakingMessageId = null;
    notifyListeners();
  }

  Map<String, String>? _pickFemaleVoice({
    required String exactLocale,
    required String langPrefix,
  }) {
    if (_cachedVoices.isEmpty) return null;

    final exactVoices = _cachedVoices.where((v) {
      final loc = (v['locale'] ?? '').toLowerCase().replaceAll('_', '-');
      return loc == exactLocale;
    }).toList();

    final prefixVoices = _cachedVoices.where((v) {
      final loc = (v['locale'] ?? '').toLowerCase().replaceAll('_', '-');
      return loc.startsWith(langPrefix);
    }).toList();

    final pool = exactVoices.isNotEmpty
        ? exactVoices
        : (prefixVoices.isNotEmpty ? prefixVoices : _cachedVoices);

    // Classic Google TTS female voices & Windows/Web natural female voices
    const preferredTokens = [
      'de-de-x-deg-network',
      'de-de-x-deg-local',
      'de-de-x-deg',
      'de-de-x-nfh-network',
      'de-de-x-nfh-local',
      'de-de-x-nfh',
      'google deutsch',
      'amala',
      'katja',
      'hedda',
      'en-us-x-sfg-network',
      'en-us-x-sfg-local',
      'en-us-x-sfg',
      'en-us-x-tpf',
      'en-us-x-iob',
      'google us english',
      'aria',
      'jenny',
      'zira',
      'hazel',
      'female',
      'woman',
    ];

    for (final token in preferredTokens) {
      for (final voice in pool) {
        final name = (voice['name'] ?? '').toLowerCase();
        final gender = (voice['gender'] ?? '').toLowerCase();
        if (name.contains(token) || gender == 'female') {
          return voice;
        }
      }
    }
    return pool.first;
  }

  bool _looksGerman(String text) {
    final lower = ' ${text.toLowerCase()} ';
    const deMarkers = [
      ' und ',
      ' der ',
      ' die ',
      ' das ',
      ' ist ',
      ' sind ',
      ' wird ',
      ' werden ',
      ' mit ',
      ' für ',
      ' auf ',
      ' nicht ',
      ' wie ',
      ' was ',
      ' ein ',
      ' eine ',
      ' ich ',
      ' du ',
      ' zu ',
      ' von ',
      ' kann ',
      ' auch ',
      'ä',
      'ö',
      'ü',
      'ß',
    ];
    const enMarkers = [
      ' the ',
      ' and ',
      ' is ',
      ' are ',
      ' with ',
      ' for ',
      ' this ',
      ' that ',
      ' how ',
      ' what ',
      ' you ',
    ];

    var deHits = 0;
    for (final m in deMarkers) {
      if (lower.contains(m)) deHits++;
    }
    var enHits = 0;
    for (final m in enMarkers) {
      if (lower.contains(m)) enHits++;
    }
    return deHits >= 1 && deHits >= enHits;
  }

  String _sanitizeForSpeech(String text) {
    return text
        .replaceAll(RegExp(r'```[\s\S]*?```'), ' ')
        .replaceAll(RegExp(r'[*_`#>\[\]]'), ' ')
        .replaceAll('→', ' zu ')
        .replaceAll('->', ' zu ')
        .replaceAll('CO2', 'C O 2')
        .replaceAll('O2', 'O 2')
        .replaceAll('H2O', 'H 2 O')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
