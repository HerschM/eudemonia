/// What can be bought through Google Play. The ids are provisional: they will be fixed when the
/// products are created in Play Console, and this is the only place in the app that names them.
abstract final class BillingProducts {
  /// One-time purchase that unlocks Synthesis for good.
  static const String lifetimeId = 'synthesis_unlimited_lifetime';

  /// Subscription that unlocks Synthesis while it runs.
  static const String subscriptionId = 'synthesis_unlimited';

  /// The subscription's one base plan: monthly, auto-renewing, no free trial, no family sharing.
  static const String monthlyBasePlanId = 'monthly';

  /// Every product id the app asks Play about.
  static const Set<String> all = {lifetimeId, subscriptionId};
}
