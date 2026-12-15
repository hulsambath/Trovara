import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trovara/core/services/billing/i_billing_service.dart';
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

class _FakeBillingService implements IBillingService {
  bool available = true;
  BillingResult restoreResult = const BillingUnavailable();
  EntitlementUpdateCallback? entitlementHandler;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<BillingResult> launchPurchaseFlow(String productId) async => const BillingUnavailable();

  @override
  Future<BillingResult> restorePurchases() async => restoreResult;

  @override
  void setEntitlementUpdateHandler(EntitlementUpdateCallback? handler) {
    entitlementHandler = handler;
  }
}

void main() {
  patrolTest('defaults to locked when no saved state exists', ($) async {
    // ignore: invalid_use_of_visible_for_testing_member - intended test-only mock setup
    SharedPreferences.setMockInitialValues({});
    final service = ProAccessService(secureStore: _InMemorySecureStore(), billingService: _FakeBillingService());
    await service.initialize();

    expect(service.isProUnlocked, isFalse);
  });

  patrolTest('unlockPro persists in secure storage across a fresh instance restart', ($) async {
    // ignore: invalid_use_of_visible_for_testing_member - intended test-only mock setup
    SharedPreferences.setMockInitialValues({});
    final secureStore = _InMemorySecureStore();
    final service = ProAccessService(secureStore: secureStore, billingService: _FakeBillingService());
    await service.initialize();
    await service.unlockPro();
    expect(service.isProUnlocked, isTrue);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(ProAccessService.prefsKey), isFalse);

    final restarted = ProAccessService(secureStore: secureStore, billingService: _FakeBillingService());
    await restarted.initialize();

    expect(restarted.isProUnlocked, isTrue);
  });

  patrolTest('ignores unverified plaintext SharedPreferences flag without billing verification', ($) async {
    // ignore: invalid_use_of_visible_for_testing_member - intended test-only mock setup
    SharedPreferences.setMockInitialValues({ProAccessService.prefsKey: true});
    final secureStore = _InMemorySecureStore();
    final billing = _FakeBillingService()..restoreResult = const BillingError('no purchase');
    final service = ProAccessService(secureStore: secureStore, billingService: billing);
    await service.initialize();

    expect(service.isProUnlocked, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(ProAccessService.prefsKey), isFalse);
  });

  patrolTest('migrates legacy SharedPreferences flag when billing verifies ownership', ($) async {
    // ignore: invalid_use_of_visible_for_testing_member - intended test-only mock setup
    SharedPreferences.setMockInitialValues({ProAccessService.prefsKey: true});
    final secureStore = _InMemorySecureStore();
    final billing = _FakeBillingService()..restoreResult = const BillingSuccess();
    final service = ProAccessService(secureStore: secureStore, billingService: billing);
    await service.initialize();

    expect(service.isProUnlocked, isTrue);
    expect(await secureStore.read(ProAccessService.secureEntitlementKey), 'unlocked');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(ProAccessService.prefsKey), isFalse);
  });

  patrolTest('reconcileWithBilling unlocks when billing confirms purchase and preserves offline state', ($) async {
    // ignore: invalid_use_of_visible_for_testing_member - intended test-only mock setup
    SharedPreferences.setMockInitialValues({});
    final secureStore = _InMemorySecureStore();
    final billing = _FakeBillingService()..restoreResult = const BillingSuccess();
    final service = ProAccessService(secureStore: secureStore, billingService: billing);
    await service.initialize();

    expect(service.isProUnlocked, isFalse);
    expect(await service.reconcileWithBilling(), isTrue);
    expect(service.isProUnlocked, isTrue);

    billing.available = false;
    expect(await service.reconcileWithBilling(), isTrue);
  });

  patrolTest('reconcileWithBilling defers unlock on acknowledgement error and retries on next call', ($) async {
    // ignore: invalid_use_of_visible_for_testing_member - intended test-only mock setup
    SharedPreferences.setMockInitialValues({});
    final secureStore = _InMemorySecureStore();
    final billing = _FakeBillingService()..restoreResult = const BillingError('Failed to acknowledge purchase (6)');
    final service = ProAccessService(secureStore: secureStore, billingService: billing);
    await service.initialize();

    expect(await service.reconcileWithBilling(), isFalse);
    expect(service.isProUnlocked, isFalse);

    billing.restoreResult = const BillingSuccess();
    expect(await service.reconcileWithBilling(), isTrue);
    expect(service.isProUnlocked, isTrue);
    expect(await secureStore.read(ProAccessService.secureEntitlementKey), 'unlocked');
  });

  patrolTest('async entitlement update callback unlocks Pro immediately and ignores other products', ($) async {
    // ignore: invalid_use_of_visible_for_testing_member - intended test-only mock setup
    SharedPreferences.setMockInitialValues({});
    final secureStore = _InMemorySecureStore();
    final billing = _FakeBillingService();
    final service = ProAccessService(secureStore: secureStore, billingService: billing);
    await service.initialize();

    await billing.entitlementHandler?.call('unrelated_product', true);
    expect(service.isProUnlocked, isFalse);

    await billing.entitlementHandler?.call(ProAccessService.proProductId, true);
    expect(service.isProUnlocked, isTrue);
    expect(await secureStore.read(ProAccessService.secureEntitlementKey), 'unlocked');

    await billing.entitlementHandler?.call(ProAccessService.proProductId, false);
    expect(service.isProUnlocked, isFalse);
    expect(await secureStore.read(ProAccessService.secureEntitlementKey), isNull);
  });

  patrolTest('lockPro clears secure storage across a fresh instance', ($) async {
    // ignore: invalid_use_of_visible_for_testing_member - intended test-only mock setup
    SharedPreferences.setMockInitialValues({});
    final secureStore = _InMemorySecureStore();
    final service = ProAccessService(secureStore: secureStore, billingService: _FakeBillingService());
    await service.initialize();
    await service.unlockPro();
    await service.lockPro();

    final restarted = ProAccessService(secureStore: secureStore, billingService: _FakeBillingService());
    await restarted.initialize();

    expect(restarted.isProUnlocked, isFalse);
  });
}
