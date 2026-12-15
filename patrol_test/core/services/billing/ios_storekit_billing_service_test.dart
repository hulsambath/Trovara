import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trovara/core/services/billing/i_billing_service.dart';
import 'package:trovara/core/services/billing/ios_storekit_billing_service.dart';
import '../../test_support.dart';

void main() {
  const channel = MethodChannel('trovara/billing');

  void setHandler(Future<dynamic>? Function(MethodCall call)? handler) {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, handler);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  patrolTest('isAvailable returns true when StoreKit reports available', ($) async {
    setHandler((call) async => call.method == 'isAvailable' ? true : null);

    final service = IosStorekitBillingService();
    expect(await service.isAvailable(), isTrue);
  });

  patrolTest('isAvailable returns false on PlatformException', ($) async {
    setHandler((_) async => throw PlatformException(code: 'STOREKIT_ERROR', message: 'unavailable'));

    final service = IosStorekitBillingService();
    expect(await service.isAvailable(), isFalse);
  });

  patrolTest('launchPurchaseFlow passes productId and maps success, cancelled, unavailable', ($) async {
    MethodCall? captured;
    setHandler((call) async {
      captured = call;
      return 'success';
    });

    final service = IosStorekitBillingService();
    expect(await service.launchPurchaseFlow('trovara_pro'), isA<BillingSuccess>());
    expect(captured?.method, 'launchPurchaseFlow');
    expect(captured?.arguments, {'productId': 'trovara_pro'});

    setHandler((_) async => 'cancelled');
    expect(await service.launchPurchaseFlow('trovara_pro'), isA<BillingCancelled>());

    setHandler((_) async => 'unavailable');
    expect(await service.launchPurchaseFlow('trovara_pro'), isA<BillingUnavailable>());
  });

  patrolTest('launchPurchaseFlow returns BillingError on PlatformException', ($) async {
    setHandler((_) async => throw PlatformException(code: 'UNVERIFIED', message: 'invalid receipt'));

    final service = IosStorekitBillingService();
    final result = await service.launchPurchaseFlow('trovara_pro');
    expect(result, isA<BillingError>());
    expect((result as BillingError).message, contains('invalid receipt'));
  });

  patrolTest('restorePurchases maps success and PlatformException', ($) async {
    setHandler((call) async => call.method == 'restorePurchases' ? 'success' : null);

    final service = IosStorekitBillingService();
    expect(await service.restorePurchases(), isA<BillingSuccess>());

    setHandler((_) async => throw PlatformException(code: 'NOT_FOUND', message: 'no purchase'));
    final err = await service.restorePurchases();
    expect(err, isA<BillingError>());
    expect((err as BillingError).message, contains('no purchase'));
  });

  patrolTest('degrades safely on MissingPluginException', ($) async {
    setHandler((call) async => throw MissingPluginException('No implementation found for method ${call.method}'));

    final service = IosStorekitBillingService();
    expect(await service.isAvailable(), isFalse);
    expect(await service.launchPurchaseFlow('trovara_pro'), isA<BillingUnavailable>());
    expect(await service.restorePurchases(), isA<BillingUnavailable>());
  });

  patrolTest('forwards onEntitlementUpdated channel calls to registered handler', ($) async {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final service = IosStorekitBillingService();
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
