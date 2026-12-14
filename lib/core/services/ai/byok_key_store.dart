import 'package:shared_preferences/shared_preferences.dart';
import 'package:trovara/core/storage/flutter_secure_key_value_store.dart';
import 'package:trovara/core/storage/secure_key_value_store.dart';

/// Persists the user's own ("bring your own key") AI API key for the free tier.
///
/// Backed by [SecureKeyValueStore] (encrypted via `flutter_secure_storage` in
/// production) with an in-memory cache so [hasKey] is sync (needed by
/// ChatTierResolver). Safely migrates any legacy plaintext value from
/// [SharedPreferences]. Never logged; never synced to Drive.
class ByokKeyStore {
  static const String prefsKey = 'byok_gemini_api_key';

  ByokKeyStore({SecureKeyValueStore? secureStore}) : _secureStore = secureStore ?? FlutterSecureKeyValueStore();

  final SecureKeyValueStore _secureStore;
  String? _cached;

  Future<void> load() async {
    final secureValue = (await _secureStore.read(prefsKey))?.trim();
    if (secureValue != null && secureValue.isNotEmpty) {
      _cached = secureValue;
      return;
    }

    // Migrate any legacy plaintext value from SharedPreferences if present.
    final prefs = await SharedPreferences.getInstance();
    final legacyValue = prefs.getString(prefsKey)?.trim();
    if (legacyValue != null && legacyValue.isNotEmpty) {
      await _secureStore.write(prefsKey, legacyValue);
      await prefs.remove(prefsKey);
      _cached = legacyValue;
      return;
    }

    _cached = null;
  }

  bool get hasKey => _cached != null && _cached!.isNotEmpty;

  String? get key => _cached;

  Future<void> setKey(String value) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      await clear();
      return;
    }
    _cached = trimmed;
    await _secureStore.write(prefsKey, trimmed);
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(prefsKey)) {
      await prefs.remove(prefsKey);
    }
  }

  Future<void> clear() async {
    _cached = null;
    await _secureStore.delete(prefsKey);
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(prefsKey)) {
      await prefs.remove(prefsKey);
    }
  }
}
