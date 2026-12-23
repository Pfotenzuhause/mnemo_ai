import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Windows desktop Speech-to-Text bridge backed by `System.Speech.Recognition`.
class WindowsSpeechBridge {
  Process? _winProcess;
  StreamSubscription<String>? _winStdoutSub;
  StreamSubscription<String>? _winStderrSub;

  Future<void> start({
    required ValueChanged<String> onTranscript,
    required ValueChanged<String> onError,
    required VoidCallback onStopped,
  }) async {
    const script = r'''
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -AssemblyName System.Speech
$cultures = @([System.Globalization.CultureInfo]::CurrentUICulture, [System.Globalization.CultureInfo]::new('de-DE'), [System.Globalization.CultureInfo]::new('en-US'))
$engine = $null
foreach ($c in $cultures) {
  try {
    $engine = New-Object System.Speech.Recognition.SpeechRecognitionEngine($c)
    break
  } catch {}
}
if ($null -eq $engine) {
  try {
    $engine = New-Object System.Speech.Recognition.SpeechRecognitionEngine
  } catch {
    Write-Output "ERR:No Windows speech recognition language pack installed."
    exit 1
  }
}
$engine.LoadGrammar((New-Object System.Speech.Recognition.DictationGrammar))
try {
  $engine.SetInputToDefaultAudioDevice()
} catch {
  Write-Output "ERR:No default microphone detected."
  exit 1
}
$engine.BabbleTimeout = [TimeSpan]::FromSeconds(4)
$engine.InitialSilenceTimeout = [TimeSpan]::FromSeconds(10)
Register-ObjectEvent -InputObject $engine -EventName SpeechHypothesized -Action {
  $t = $Event.SourceEventArgs.Result.Text
  if ($t) { Write-Output ("PARTIAL:" + $t) }
} | Out-Null
Register-ObjectEvent -InputObject $engine -EventName SpeechRecognized -Action {
  $t = $Event.SourceEventArgs.Result.Text
  if ($t) { Write-Output ("FINAL:" + $t) }
} | Out-Null
$engine.RecognizeAsync([System.Speech.Recognition.RecognizeMode]::Multiple)
Write-Output "READY"
while ($true) {
  $line = [Console]::In.ReadLine()
  if ($line -eq "STOP" -or $null -eq $line) { break }
}
$engine.RecognizeAsyncStop()
$engine.Dispose()
''';

    try {
      final encoded = base64Encode(_utf16leEncode(script));
      _winProcess = await Process.start(
        'powershell.exe',
        ['-NoProfile', '-NonInteractive', '-EncodedCommand', encoded],
      );

      final committedBuffer = StringBuffer();

      _winStdoutSub = _winProcess!.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        if (line.startsWith('ERR:')) {
          onError(line.substring(4).trim());
        } else if (line.startsWith('PARTIAL:')) {
          final partial = line.substring(8).trim();
          final combined = committedBuffer.isEmpty
              ? partial
              : '${committedBuffer.toString()} $partial';
          onTranscript(combined);
        } else if (line.startsWith('FINAL:')) {
          final finalPart = line.substring(6).trim();
          if (finalPart.isNotEmpty) {
            if (committedBuffer.isNotEmpty) committedBuffer.write(' ');
            committedBuffer.write(finalPart);
            onTranscript(committedBuffer.toString());
          }
        }
      });

      _winStderrSub = _winProcess!.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((errLine) {
        if (errLine.trim().isNotEmpty) {
          onError(errLine.trim());
        }
      });

      unawaited(_winProcess!.exitCode.then((_) => onStopped()));
    } catch (e) {
      onError('Could not start Windows voice recognition: $e');
    }
  }

  Future<void> stop() async {
    try {
      _winProcess?.stdin.writeln('STOP');
      await _winProcess?.stdin.flush();
    } catch (_) {}
    await _winStdoutSub?.cancel();
    await _winStderrSub?.cancel();
    _winProcess?.kill();
    _winProcess = null;
  }

  void dispose() {
    _winStdoutSub?.cancel();
    _winStderrSub?.cancel();
    _winProcess?.kill();
  }
}

List<int> _utf16leEncode(String input) {
  final units = input.codeUnits;
  final bytes = <int>[];
  for (final u in units) {
    bytes.add(u & 0xFF);
    bytes.add((u >> 8) & 0xFF);
  }
  return bytes;
}
