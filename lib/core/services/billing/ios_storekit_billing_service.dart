import 'package:trovara/core/services/billing/method_channel_billing_base.dart';

/// StoreKit 2 billing for iOS via the shared `trovara/billing` channel.
/// The native Swift handler is wired in `AppDelegate.swift`.
class IosStorekitBillingService extends MethodChannelBillingBase {
  IosStorekitBillingService({super.channel, super.logger}) : super(platformLabel: 'StoreKit');
}
