import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstraction for secure persistence of sensitive user credentials (API keys).
abstract class KeyVaultStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Platform-backed encrypted storage (Windows DPAPI / Android EncryptedSharedPreferences).
class SecureKeyVaultStorage implements KeyVaultStorage {
  SecureKeyVaultStorage({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Ephemeral in-memory vault for isolated unit and widget tests.
class InMemoryKeyVaultStorage implements KeyVaultStorage {
  final Map<String, String> _data = {};

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async {
    _data[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _data.remove(key);
  }
}
