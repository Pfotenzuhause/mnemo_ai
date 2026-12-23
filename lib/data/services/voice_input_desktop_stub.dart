import 'package:flutter/foundation.dart';

/// No-op stub for platforms without `dart:io` (e.g. Web).
class WindowsSpeechBridge {
  Future<void> start({
    required ValueChanged<String> onTranscript,
    required ValueChanged<String> onError,
    required VoidCallback onStopped,
  }) async {
    onError('Windows desktop speech bridge is not available on this platform.');
  }

  Future<void> stop() async {}

  void dispose() {}
}
