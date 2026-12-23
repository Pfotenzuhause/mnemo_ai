import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/models/api_key_entry.dart';

/// Error categories returned by Gemini API so the key pool can rotate accurately.
enum GeminiErrorKind {
  rateLimited,
  quotaExhausted,
  invalidKey,
  badRequest,
  network,
  unknown,
}

class GeminiApiException implements Exception {
  const GeminiApiException({
    required this.kind,
    required this.message,
    this.statusCode,
  });

  final GeminiErrorKind kind;
  final String message;
  final int? statusCode;

  ApiKeyStatus toKeyStatus() {
    return switch (kind) {
      GeminiErrorKind.rateLimited => ApiKeyStatus.rateLimited,
      GeminiErrorKind.quotaExhausted => ApiKeyStatus.quotaExhausted,
      GeminiErrorKind.invalidKey => ApiKeyStatus.invalid,
      _ => ApiKeyStatus.ready,
    };
  }

  @override
  String toString() => 'GeminiApiException($kind, $statusCode): $message';
}

/// Parsed function call emitted by Gemini in a streamed chunk.
class GeminiFunctionCall {
  const GeminiFunctionCall({
    required this.name,
    required this.args,
    this.rawPart,
  });

  final String name;
  final Map<String, dynamic> args;
  final Map<String, dynamic>? rawPart;
}

/// Incremental SSE event from `streamGenerateContent?alt=sse`.
class GeminiStreamDelta {
  const GeminiStreamDelta({
    this.textDelta = '',
    this.functionCalls = const [],
    this.promptTokens = 0,
    this.outputTokens = 0,
  });

  final String textDelta;
  final List<GeminiFunctionCall> functionCalls;
  final int promptTokens;
  final int outputTokens;
}

/// HTTP SSE streaming client for the Google Gemini REST API.
class GeminiClient {
  GeminiClient({http.Client? httpClient})
      : _client = httpClient ?? http.Client();

  static const String _baseUrl =
      'https://generativelanguage.googleapis.com/v1beta';

  final http.Client _client;

  Stream<GeminiStreamDelta> streamGenerateContent({
    required String apiKey,
    required String modelId,
    required String systemInstruction,
    required List<Map<String, dynamic>> contents,
    required List<Map<String, dynamic>> tools,
    required int maxOutputTokens,
    required int thinkingBudget,
  }) async* {
    final uri = Uri.parse(
      '$_baseUrl/models/$modelId:streamGenerateContent?alt=sse',
    );

    final generationConfig = <String, dynamic>{
      'temperature': 0.35,
      'maxOutputTokens': maxOutputTokens,
      if (modelId.contains('2.5'))
        'thinkingConfig': {'thinkingBudget': thinkingBudget},
    };

    final payload = <String, dynamic>{
      'system_instruction': {
        'parts': [
          {'text': systemInstruction}
        ],
      },
      'contents': contents,
      'tools': tools,
      'toolConfig': {
        'functionCallingConfig': {'mode': 'AUTO'},
      },
      'generationConfig': generationConfig,
    };

    final request = http.Request('POST', uri)
      ..headers['Content-Type'] = 'application/json; charset=utf-8'
      ..headers['x-goog-api-key'] = apiKey.trim()
      ..body = jsonEncode(payload);

    http.StreamedResponse response;
    try {
      response = await _client.send(request).timeout(
            const Duration(seconds: 45),
          );
    } on TimeoutException {
      throw const GeminiApiException(
        kind: GeminiErrorKind.network,
        message: 'Connection to Gemini timed out.',
      );
    } catch (e) {
      throw GeminiApiException(
        kind: GeminiErrorKind.network,
        message: 'Network error: $e',
      );
    }

    if (response.statusCode != 200) {
      final bodyText = await response.stream.bytesToString();
      throw _classifyHttpError(response.statusCode, bodyText);
    }

    final lineStream = response.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter());

    await for (final rawLine in lineStream) {
      final line = rawLine.trim();
      if (!line.startsWith('data:')) continue;
      final jsonStr = line.substring(5).trim();
      if (jsonStr.isEmpty || jsonStr == '[DONE]') continue;

      final Map<String, dynamic> chunk;
      try {
        chunk = jsonDecode(jsonStr) as Map<String, dynamic>;
      } catch (_) {
        continue;
      }

      if (chunk.containsKey('error')) {
        final err = chunk['error'] as Map<String, dynamic>;
        final code = (err['code'] as num?)?.toInt();
        final msg = err['message']?.toString() ?? 'Gemini stream error';
        throw _classifyHttpError(code ?? 500, msg);
      }

      final textBuffer = StringBuffer();
      final functionCalls = <GeminiFunctionCall>[];

      final candidates = chunk['candidates'] as List<dynamic>? ?? const [];
      if (candidates.isNotEmpty) {
        final first = candidates.first as Map<String, dynamic>;
        final content = first['content'] as Map<String, dynamic>?;
        final parts = content?['parts'] as List<dynamic>? ?? const [];

        for (final rawPart in parts) {
          if (rawPart is! Map<String, dynamic>) continue;
          final text = rawPart['text'] as String?;
          if (text != null && text.isNotEmpty) {
            textBuffer.write(text);
          }
          final fn = rawPart['functionCall'] as Map<String, dynamic>?;
          if (fn != null) {
            final name = fn['name']?.toString() ?? '';
            final args =
                (fn['args'] as Map<String, dynamic>?) ?? <String, dynamic>{};
            if (name.isNotEmpty) {
              functionCalls.add(
                GeminiFunctionCall(
                  name: name,
                  args: args,
                  rawPart: Map<String, dynamic>.from(rawPart),
                ),
              );
            }
          }
        }
      }

      final usage = chunk['usageMetadata'] as Map<String, dynamic>?;
      final promptTokens = (usage?['promptTokenCount'] as num?)?.toInt() ?? 0;
      final outputTokens =
          (usage?['candidatesTokenCount'] as num?)?.toInt() ?? 0;

      if (textBuffer.isNotEmpty ||
          functionCalls.isNotEmpty ||
          promptTokens > 0 ||
          outputTokens > 0) {
        yield GeminiStreamDelta(
          textDelta: textBuffer.toString(),
          functionCalls: functionCalls,
          promptTokens: promptTokens,
          outputTokens: outputTokens,
        );
      }
    }
  }

  /// Performs a zero-generation key check via models.list (costs 0 tokens).
  Future<void> verifyApiKey(String apiKey) async {
    final uri = Uri.parse('$_baseUrl/models?pageSize=1');
    try {
      final response = await _client.get(
        uri,
        headers: {'x-goog-api-key': apiKey.trim()},
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw _classifyHttpError(response.statusCode, response.body);
      }
    } on GeminiApiException {
      rethrow;
    } catch (e) {
      throw GeminiApiException(
        kind: GeminiErrorKind.network,
        message: 'Could not verify key: $e',
      );
    }
  }

  GeminiApiException _classifyHttpError(int statusCode, String body) {
    var message = 'Gemini request failed ($statusCode)';
    try {
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final err = decoded['error'] as Map<String, dynamic>?;
      if (err != null && err['message'] != null) {
        message = err['message'].toString();
      }
    } catch (_) {
      if (body.trim().isNotEmpty && body.length < 220) {
        message = body.trim();
      }
    }

    final lower = message.toLowerCase();
    if (statusCode == 429 ||
        lower.contains('resource_exhausted') ||
        lower.contains('rate limit')) {
      final isDailyQuota = lower.contains('quota') &&
          (lower.contains('day') ||
              lower.contains('exceeded your current quota') ||
              lower.contains('billing'));
      return GeminiApiException(
        kind: isDailyQuota
            ? GeminiErrorKind.quotaExhausted
            : GeminiErrorKind.rateLimited,
        message: message,
        statusCode: statusCode,
      );
    }

    if (statusCode == 401 ||
        statusCode == 403 ||
        lower.contains('api key not valid') ||
        lower.contains('api_key_invalid')) {
      return GeminiApiException(
        kind: GeminiErrorKind.invalidKey,
        message: message,
        statusCode: statusCode,
      );
    }

    if (statusCode == 400) {
      return GeminiApiException(
        kind: GeminiErrorKind.badRequest,
        message: message,
        statusCode: statusCode,
      );
    }

    return GeminiApiException(
      kind: GeminiErrorKind.unknown,
      message: message,
      statusCode: statusCode,
    );
  }
}
