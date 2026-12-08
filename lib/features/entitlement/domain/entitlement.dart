enum EntitlementTier { free, subscribed, lifetime, earlyAccess }

/// How sure the app is of the [Entitlement.tier].
enum EntitlementBasis {
  /// Google Play answered and the tier follows from its answer (or, for early access, from the flag).
  confirmed,

  /// Play could not be asked; the tier is the last confirmed one, still within what it is allowed to
  /// last without a new check.
  unverified,

  /// A subscription went beyond its offline grace without a successful check: the tier is free until
  /// a check succeeds again.
  graceExpired,
}

/// Whether, and on what footing, the user has paid for unlimited Synthesis. Says nothing about the
/// free trial or the free weekly Synthesis.
class Entitlement {
  const Entitlement({
    required this.tier,
    required this.basis,
    this.pendingPurchase = false,
    this.lastConfirmedAt,
  });

  final EntitlementTier tier;
  final EntitlementBasis basis;

  /// A purchase is waiting on its payment (a slow payment method); nothing is unlocked yet.
  final bool pendingPurchase;

  /// When Play last confirmed the state this value rests on; null when it never did.
  final DateTime? lastConfirmedAt;

  /// Whether Synthesis is unlocked. `graceExpired` is a free state, so it is not.
  bool get isEntitled => tier != EntitlementTier.free;

  @override
  bool operator ==(Object other) =>
      other is Entitlement &&
      other.tier == tier &&
      other.basis == basis &&
      other.pendingPurchase == pendingPurchase &&
      other.lastConfirmedAt == lastConfirmedAt;

  @override
  int get hashCode => Object.hash(tier, basis, pendingPurchase, lastConfirmedAt);

  @override
  String toString() => 'Entitlement($tier, $basis, pending: $pendingPurchase, confirmed: $lastConfirmedAt)';
}

/// The last paid tier Play confirmed and when, kept on the phone so that a paid user is not locked out
/// while Play cannot be reached. Only [EntitlementTier.subscribed] and [EntitlementTier.lifetime] are
/// ever stored.
class EntitlementSnapshot {
  const EntitlementSnapshot({required this.tier, required this.confirmedAt});

  final EntitlementTier tier;
  final DateTime confirmedAt;

  @override
  bool operator ==(Object other) => other is EntitlementSnapshot && other.tier == tier && other.confirmedAt == confirmedAt;

  @override
  int get hashCode => Object.hash(tier, confirmedAt);

  @override
  String toString() => 'EntitlementSnapshot($tier, $confirmedAt)';
}
