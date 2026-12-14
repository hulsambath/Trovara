import 'package:shared_preferences/shared_preferences.dart';
import 'package:trovara/core/storage/secure_key_value_store.dart';
import 'package:trovara/core/storage/storage_adapter/base_storage_adapter.dart';

/// [BaseStorageAdapter] backed by [SecureKeyValueStore].
///
/// Automatically migrates any legacy plaintext value from [SharedPreferences]
/// on first read and deletes the plaintext entry.
class SecureStorageAdapter<T> extends BaseStorageAdapter<T> {
  SecureStorageAdapter(this._secureStore);

  final SecureKeyValueStore _secureStore;

  @override
  Future<void> remove({required String key}) async {
    await _secureStore.delete(key);
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(key)) {
      await prefs.remove(key);
    }
  }

  @override
  Future<String?> readStr({required String key}) async {
    final secureValue = await _secureStore.read(key);
    if (secureValue != null) return secureValue;

    final prefs = await SharedPreferences.getInstance();
    final legacyValue = prefs.getString(key);
    if (legacyValue != null) {
      await _secureStore.write(key, legacyValue);
      await prefs.remove(key);
      return legacyValue;
    }

    return null;
  }

  @override
  Future<void> writeStr({required String key, required String value}) async {
    await _secureStore.write(key, value);
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(key)) {
      await prefs.remove(key);
    }
  }
}
