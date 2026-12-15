import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trovara/core/di/service_locator.dart';
import 'package:trovara/core/services/ai/chat_tier.dart';
import 'package:trovara/core/services/ai/embedding_service.dart';
import 'package:trovara/core/services/ai/llm_client.dart';
import 'package:trovara/core/services/ai/retrieval_depth.dart';
import 'package:trovara/core/storage/secure_key_value_store.dart';

import '../test_support.dart';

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
  patrolTest('free + no key → onDevice engine, free depth', ($) async {
    SharedPreferences.setMockInitialValues({});
    final locator = ServiceLocator();
    locator.setSecureKeyValueStoreForTest(_InMemorySecureStore());
    await locator.byokKeyStore.load();
    await locator.proAccessService.lockPro();
    await locator.chatTierResolver.setPreferredEngine(null);

    final engine = locator.chatTierResolver.resolveEngine();
    expect(engine, ChatEngine.onDevice);
    expect(locator.chatLlmClientForEngine(engine).provider, LlmProvider.onDevice);
    expect(locator.activeRetrievalDepth, same(RetrievalDepth.free));
  });

  patrolTest('pro → premiumCloud engine, pro depth', ($) async {
    SharedPreferences.setMockInitialValues({});
    final locator = ServiceLocator();
    locator.setSecureKeyValueStoreForTest(_InMemorySecureStore());
    await locator.byokKeyStore.load();
    await locator.proAccessService.unlockPro();
    await locator.chatTierResolver.setPreferredEngine(null);

    expect(locator.chatTierResolver.resolveEngine(), ChatEngine.premiumCloud);
    expect(locator.activeRetrievalDepth, same(RetrievalDepth.pro));
  });

  patrolTest('preferredEngine overrides to onDevice even when BYOK key is set', ($) async {
    SharedPreferences.setMockInitialValues({});
    final locator = ServiceLocator();
    locator.setSecureKeyValueStoreForTest(_InMemorySecureStore());
    await locator.byokKeyStore.setKey('test-byok-key-123456');
    await locator.proAccessService.lockPro();

    expect(locator.chatTierResolver.resolveEngine(), ChatEngine.byokCloud);
    expect(locator.chatLlmClientForEngine(ChatEngine.byokCloud).provider, LlmProvider.gemini);

    await locator.chatTierResolver.setPreferredEngine(ChatEngine.onDevice);
    expect(locator.chatTierResolver.resolveEngine(), ChatEngine.onDevice);
    expect(locator.activeRetrievalDepth, same(RetrievalDepth.free));
  });

  patrolTest('embeddingService defaults to onnx when no build-time cloud keys are present', ($) async {
    final locator = ServiceLocator();
    expect(locator.embeddingService.provider, EmbeddingProvider.onnx);
  });
}
