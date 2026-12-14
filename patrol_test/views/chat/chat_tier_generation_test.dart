import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trovara/core/di/service_locator.dart';
import 'package:trovara/core/services/ai/retrieval_depth.dart';
import 'package:trovara/core/storage/secure_key_value_store.dart';

import '../../core/test_support.dart';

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
  patrolTest('active depth follows pro entitlement', ($) async {
    // ignore: invalid_use_of_visible_for_testing_member - intended test-only mock setup
    SharedPreferences.setMockInitialValues({});
    final locator = ServiceLocator();
    locator.setSecureKeyValueStoreForTest(_InMemorySecureStore());
    await locator.byokKeyStore.load();

    await locator.proAccessService.lockPro();
    expect(locator.activeRetrievalDepth, same(RetrievalDepth.free));

    await locator.proAccessService.unlockPro();
    expect(locator.activeRetrievalDepth, same(RetrievalDepth.pro));
  });
}
