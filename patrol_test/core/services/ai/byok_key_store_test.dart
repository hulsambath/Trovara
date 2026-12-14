import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trovara/core/services/ai/byok_key_store.dart';
import 'package:trovara/core/storage/secure_key_value_store.dart';

import '../../test_support.dart';

class _InMemorySecureStore implements SecureKeyValueStore {
  final Map<String, String> _data = {};

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;

  @override
  Future<void> delete(String key) async => _data.remove(key);
}

void main() {
  patrolTest('starts empty, stores in secure store, and reports a key', ($) async {
    // ignore: invalid_use_of_visible_for_testing_member - intended test-only mock setup
    SharedPreferences.setMockInitialValues({});
    final secureStore = _InMemorySecureStore();
    final store = ByokKeyStore(secureStore: secureStore);
    await store.load();
    expect(store.hasKey, isFalse);

    await store.setKey('  my-key  ');
    expect(store.hasKey, isTrue);
    expect(store.key, 'my-key');
    expect(await secureStore.read(ByokKeyStore.prefsKey), 'my-key');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(ByokKeyStore.prefsKey), isNull);
  });

  patrolTest('migrates legacy SharedPreferences key to secure store and removes plaintext', ($) async {
    // ignore: invalid_use_of_visible_for_testing_member - intended test-only mock setup
    SharedPreferences.setMockInitialValues({ByokKeyStore.prefsKey: '  legacy-secret  '});
    final secureStore = _InMemorySecureStore();
    final store = ByokKeyStore(secureStore: secureStore);
    await store.load();

    expect(store.hasKey, isTrue);
    expect(store.key, 'legacy-secret');
    expect(await secureStore.read(ByokKeyStore.prefsKey), 'legacy-secret');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(ByokKeyStore.prefsKey), isNull);
  });

  patrolTest('clear removes the key from secure store and legacy prefs', ($) async {
    // ignore: invalid_use_of_visible_for_testing_member - intended test-only mock setup
    SharedPreferences.setMockInitialValues({ByokKeyStore.prefsKey: 'k'});
    final secureStore = _InMemorySecureStore();
    final store = ByokKeyStore(secureStore: secureStore);
    await store.load();
    expect(store.hasKey, isTrue);

    await store.clear();
    expect(store.hasKey, isFalse);
    expect(store.key, isNull);
    expect(await secureStore.read(ByokKeyStore.prefsKey), isNull);
  });

  patrolTest('setting an empty value clears the key', ($) async {
    // ignore: invalid_use_of_visible_for_testing_member - intended test-only mock setup
    SharedPreferences.setMockInitialValues({});
    final secureStore = _InMemorySecureStore();
    final store = ByokKeyStore(secureStore: secureStore);
    await store.load();
    await store.setKey('k');
    await store.setKey('   ');
    expect(store.hasKey, isFalse);
    expect(await secureStore.read(ByokKeyStore.prefsKey), isNull);
  });
}
