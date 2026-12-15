import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trovara/core/services/billing/android_play_billing_service.dart';
import 'package:trovara/core/services/billing/i_billing_service.dart';
import '../../test_support.dart';

void main() {
  patrolTest('isAvailable returns true when platform reports available', ($) async {
    const channel = MethodChannel('trovara/billing');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'isAvailable':
          return true;
        case 'launchPurchaseFlow':
          return 'success';
        case 'restorePurchases':
          return 'success';
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

    final service = AndroidPlayBillingService();
    expect(await service.isAvailable(), isTrue);
  });

  patrolTest('isAvailable returns false on platform exception', ($) async {
    const channel = MethodChannel('trovara/billing');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'E_BILLING', message: 'no service');
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

    final service = AndroidPlayBillingService();
    expect(await service.isAvailable(), isFalse);
  });

  patrolTest('launchPurchaseFlow returns BillingSuccess on success', ($) async {
    const channel = MethodChannel('trovara/billing');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'isAvailable':
          return true;
        case 'launchPurchaseFlow':
          return 'success';
        case 'restorePurchases':
          return 'success';
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

    final service = AndroidPlayBillingService();
    final result = await service.launchPurchaseFlow('trovara_pro');
    expect(result, isA<BillingSuccess>());
  });

  patrolTest('launchPurchaseFlow returns BillingCancelled on cancel', ($) async {
    const channel = MethodChannel('trovara/billing');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => 'cancelled');
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

    final service = AndroidPlayBillingService();
    final result = await service.launchPurchaseFlow('trovara_pro');
    expect(result, isA<BillingCancelled>());
  });

  patrolTest('launchPurchaseFlow returns BillingUnavailable on unavailable', ($) async {
    const channel = MethodChannel('trovara/billing');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => 'unavailable');
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

    final service = AndroidPlayBillingService();
    final result = await service.launchPurchaseFlow('trovara_pro');
    expect(result, isA<BillingUnavailable>());
  });

  patrolTest('launchPurchaseFlow returns BillingError on platform exception', ($) async {
    const channel = MethodChannel('trovara/billing');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'E_BILLING', message: 'boom');
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

    final service = AndroidPlayBillingService();
    final result = await service.launchPurchaseFlow('trovara_pro');
    expect(result, isA<BillingError>());
    expect((result as BillingError).message, contains('boom'));
  });

  patrolTest('restorePurchases returns BillingSuccess on success', ($) async {
    const channel = MethodChannel('trovara/billing');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'isAvailable':
          return true;
        case 'launchPurchaseFlow':
          return 'success';
        case 'restorePurchases':
          return 'success';
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

    final service = AndroidPlayBillingService();
    final result = await service.restorePurchases();
    expect(result, isA<BillingSuccess>());
  });

  patrolTest('degrades safely on MissingPluginException', ($) async {
    const channel = MethodChannel('trovara/billing');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw MissingPluginException('No implementation found for method ${call.method}');
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

    final service = AndroidPlayBillingService();
    expect(await service.isAvailable(), isFalse);
    expect(await service.launchPurchaseFlow('trovara_pro'), isA<BillingUnavailable>());
    expect(await service.restorePurchases(), isA<BillingUnavailable>());
  });

  patrolTest('launchPurchaseFlow maps ACKNOWLEDGE_FAILED PlatformException to BillingError', ($) async {
    const channel = MethodChannel('trovara/billing');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'ACKNOWLEDGE_FAILED_6', message: 'Failed to acknowledge purchase (6)');
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

    final service = AndroidPlayBillingService();
    final result = await service.launchPurchaseFlow('trovara_pro');
    expect(result, isA<BillingError>());
    expect((result as BillingError).message, contains('acknowledge'));
  });

  patrolTest('forwards onEntitlementUpdated channel calls to registered handler', ($) async {
    const channel = MethodChannel('trovara/billing');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final service = AndroidPlayBillingService();
    String? receivedProduct;
    bool? receivedUnlocked;
    service.setEntitlementUpdateHandler((productId, isUnlocked) async {
      receivedProduct = productId;
      receivedUnlocked = isUnlocked;
    });
    addTearDown(() => service.setEntitlementUpdateHandler(null));

    final callBytes = const StandardMethodCodec().encodeMethodCall(
      const MethodCall('onEntitlementUpdated', {'productId': 'trovara_pro', 'status': 'unlocked'}),
    );
    final replyBytes = await messenger.handlePlatformMessage(channel.name, callBytes, (_) {});
    final reply = const StandardMethodCodec().decodeEnvelope(replyBytes!);

    expect(reply, isTrue);
    expect(receivedProduct, 'trovara_pro');
    expect(receivedUnlocked, isTrue);
  });
}
