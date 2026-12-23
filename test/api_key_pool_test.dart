import 'package:flutter_test/flutter_test.dart';
import 'package:mnemo_ai/data/repositories/api_key_pool_repository.dart';
import 'package:mnemo_ai/data/services/key_vault_storage.dart';
import 'package:mnemo_ai/data/services/token_optimizer.dart';
import 'package:mnemo_ai/domain/models/api_key_entry.dart';
import 'package:mnemo_ai/domain/models/chat_message.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ApiKeyPoolRepository (up to 10 rotating keys)', () {
    late DateTime fakeNow;
    late ApiKeyPoolRepository pool;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      fakeNow = DateTime(2026, 12, 16, 12, 0);
      pool = ApiKeyPoolRepository(
        vaultStorage: InMemoryKeyVaultStorage(),
        nowProvider: () => fakeNow,
      );
      await pool.load();
    });

    test('enforces maximum of 10 unique keys and supports bulk paste', () async {
      final candidates = List.generate(12, (i) => 'AIzaSyFakeKeyNumber$i');
      final added = await pool.addKeysBulk(candidates);

      expect(added, equals(10));
      expect(pool.keys.length, equals(10));
      expect(pool.canAddMore, isFalse);

      final extraErr = await pool.addKey('AIzaSyExtraKey11');
      expect(extraErr, isNotNull);
    });

    test('rotates across healthy keys and skips rate-limited keys until cooldown',
        () async {
      await pool.addKey('key-one-123456', label: 'Key 1');
      await pool.addKey('key-two-123456', label: 'Key 2');

      final first = pool.acquireNextKey()!;
      expect(first.label, equals('Key 1'));

      // Mark Key 1 as rate-limited for 60 seconds.
      await pool.recordFailure(
        keyId: first.id,
        status: ApiKeyStatus.rateLimited,
        errorMessage: '429 RESOURCE_EXHAUSTED',
        cooldown: const Duration(seconds: 60),
      );

      // Should consistently return Key 2 while Key 1 is cooling down.
      expect(pool.readyKeyCount, equals(1));
      expect(pool.acquireNextKey()?.label, equals('Key 2'));
      expect(pool.acquireNextKey()?.label, equals('Key 2'));

      // Advance clock past cooldown -> Key 1 recovers automatically.
      fakeNow = fakeNow.add(const Duration(seconds: 65));
      expect(pool.readyKeyCount, equals(2));
      expect(pool.acquireNextKey()?.label, equals('Key 1'));
    });
  });

  group('TokenOptimizer', () {
    test('compacts long chat history to bounded sliding window', () {
      const optimizer = TokenOptimizer();
      final history = List.generate(
        10,
        (i) => ChatMessage(
          id: '$i',
          role: i.isEven ? ChatRole.user : ChatRole.assistant,
          text: 'Turn $i ' * 20,
          timestamp: DateTime(2026, 12, 16),
        ),
      );

      final contents = optimizer.buildCompactContents(
        history: history,
        currentUserPrompt: 'Explain ATP synthesis',
        tokenSaver: true,
      );

      // Summary pair (2) + 4 recent turns + 1 current prompt = 7 entries max
      expect(contents.length, lessThanOrEqualTo(7));
      expect(contents.last['role'], equals('user'));
    });
  });
}
