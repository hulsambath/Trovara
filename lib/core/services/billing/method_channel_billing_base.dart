import 'package:flutter/services.dart';
import 'package:logger/logger.dart';
import 'package:trovara/core/services/billing/i_billing_service.dart';

/// Shared `MethodChannel('trovara/billing')` implementation for platform billing
/// services ([AndroidPlayBillingService] and [IosStorekitBillingService]).
abstract class MethodChannelBillingBase implements IBillingService {
  MethodChannelBillingBase({required String platformLabel, MethodChannel? channel, Logger? logger})
    : _platformLabel = platformLabel,
      _channel = channel ?? defaultChannel,
      _log = logger ?? Logger();

  static const MethodChannel defaultChannel = MethodChannel('trovara/billing');

  final String _platformLabel;
  final MethodChannel _channel;
  final Logger _log;
  EntitlementUpdateCallback? _entitlementHandler;

  @override
  void setEntitlementUpdateHandler(EntitlementUpdateCallback? handler) {
    _entitlementHandler = handler;
    _channel.setMethodCallHandler(handler == null ? null : _handleIncomingCall);
  }

  Future<dynamic> _handleIncomingCall(MethodCall call) async {
    if (call.method != 'onEntitlementUpdated') {
      throw MissingPluginException('No implementation found for method ${call.method}');
    }
    final args = call.arguments as Map<dynamic, dynamic>?;
    final productId = args?['productId'] as String?;
    final status = args?['status'] as String?;
    if (productId == null || (status != 'unlocked' && status != 'locked')) {
      return false;
    }
    await _entitlementHandler?.call(productId, status == 'unlocked');
    return true;
  }

  @override
  Future<bool> isAvailable() async {
    try {
      final result = await _channel.invokeMethod<bool>('isAvailable');
      return result ?? false;
    } on MissingPluginException catch (e) {
      _log.w('$_platformLabel billing plugin missing: ${e.message}');
      return false;
    } on PlatformException catch (e) {
      _log.w('$_platformLabel billing unavailable: ${e.message}');
      return false;
    }
  }

  @override
  Future<BillingResult> launchPurchaseFlow(String productId) async {
    try {
      final code = await _channel.invokeMethod<String>('launchPurchaseFlow', {'productId': productId});
      return _mapResult(code);
    } on MissingPluginException catch (e) {
      _log.w('$_platformLabel billing plugin missing: ${e.message}');
      return const BillingUnavailable();
    } on PlatformException catch (e) {
      return BillingError(e.message ?? 'Unknown $_platformLabel error');
    }
  }

  @override
  Future<BillingResult> restorePurchases() async {
    try {
      final code = await _channel.invokeMethod<String>('restorePurchases');
      return _mapResult(code);
    } on MissingPluginException catch (e) {
      _log.w('$_platformLabel billing plugin missing: ${e.message}');
      return const BillingUnavailable();
    } on PlatformException catch (e) {
      return BillingError(e.message ?? 'Unknown $_platformLabel restore error');
    }
  }

  BillingResult _mapResult(String? code) => switch (code) {
    'success' => const BillingSuccess(),
    'cancelled' => const BillingCancelled(),
    'unavailable' => const BillingUnavailable(),
    _ => BillingError('Unexpected $_platformLabel code: $code'),
  };
}
