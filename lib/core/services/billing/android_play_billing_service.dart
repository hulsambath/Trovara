import 'package:trovara/core/services/billing/method_channel_billing_base.dart';

/// Google Play Billing for Android via the shared `trovara/billing` channel.
class AndroidPlayBillingService extends MethodChannelBillingBase {
  AndroidPlayBillingService({super.channel, super.logger}) : super(platformLabel: 'Play Billing');
}
