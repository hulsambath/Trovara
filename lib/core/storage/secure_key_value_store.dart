/// Abstraction over encrypted key-value storage for sensitive credentials.
///
/// Backed by `flutter_secure_storage` in production and an in-memory fake in tests.
abstract class SecureKeyValueStore {
  Future<String?> read(String key);

  Future<void> write(String key, String value);

  Future<void> delete(String key);
}
