import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trovara/core/services/ai/chat_tier.dart';
import 'package:trovara/core/services/ai/chat_tier_resolver.dart';
import 'package:trovara/core/services/pro/pro_access_service.dart';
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
  patrolTest('free + no BYOK key resolves to free/onDevice', ($) async {
    final pro = ProAccessService(secureStore: _InMemorySecureStore());
    final resolver = ChatTierResolver(proAccess: pro, hasByokKey: () => false);

    expect(resolver.resolveTier(), ChatTier.free);
    expect(resolver.resolveEngine(), ChatEngine.onDevice);
  });

  patrolTest('free + BYOK key resolves to free/byokCloud', ($) async {
    final pro = ProAccessService(secureStore: _InMemorySecureStore());
    final resolver = ChatTierResolver(proAccess: pro, hasByokKey: () => true);

    expect(resolver.resolveTier(), ChatTier.free);
    expect(resolver.resolveEngine(), ChatEngine.byokCloud);
  });

  patrolTest('pro resolves to pro/premiumCloud regardless of BYOK', ($) async {
    // ignore: invalid_use_of_visible_for_testing_member - intended test-only mock setup
    SharedPreferences.setMockInitialValues({});
    final pro = ProAccessService(secureStore: _InMemorySecureStore());
    await pro.unlockPro();
    final resolver = ChatTierResolver(proAccess: pro, hasByokKey: () => false);

    expect(resolver.resolveTier(), ChatTier.pro);
    expect(resolver.resolveEngine(), ChatEngine.premiumCloud);
  });
}
