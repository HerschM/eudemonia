import '../../billing/domain/billing_products.dart';
import '../../billing/domain/store_purchase.dart';
import 'entitlement.dart';
import 'grace_policy.dart';
import 'play_answer.dart';

/// The entitlement to act on and the snapshot to keep for next time (null means no snapshot).
class EntitlementResolution {
  const EntitlementResolution({required this.entitlement, required this.nextSnapshot});

  final Entitlement entitlement;
  final EntitlementSnapshot? nextSnapshot;
}

/// Decides what the user has paid for. A pure function: the caller reads the stored snapshot, asks
/// Play, passes both in with the current time and stores [EntitlementResolution.nextSnapshot].
///
///  - Play answered, a lifetime purchase is held: lifetime. Otherwise a held subscription: subscribed.
///    Both are confirmed and stored with [now].
///  - Play answered, no purchase is held: free at once, even if a paid tier was stored (refund,
///    cancellation, another account), and the snapshot is cleared. Only a pending purchase is
///    reported as such.
///  - Play could not be asked: a stored lifetime stays lifetime without limit; a stored subscription
///    stays subscribed while [grace] allows, then the user is free (basis graceExpired) with the
///    snapshot kept so that a later answer restores the subscription silently; nothing stored is free.
///  - The early-access flag wins over everything.
///
/// A purchase counts only when [VerifiedPurchase.verified] is true; an unverified one is treated as
/// not held. Purchases of products the app does not sell are ignored.
EntitlementResolution resolveEntitlement({
  required EntitlementSnapshot? stored,
  required PlayAnswer answer,
  required DateTime now,
  required GracePolicy grace,
  required bool earlyAccess,
}) {
  final resolved = switch (answer) {
    PlayAnswerOk(:final purchases) => _resolveAnswered(purchases, now),
    PlayAnswerUnavailable() => _resolveUnanswered(stored, now, grace),
  };
  if (!earlyAccess) return resolved;
  return EntitlementResolution(
    entitlement: Entitlement(
      tier: EntitlementTier.earlyAccess,
      basis: EntitlementBasis.confirmed,
      pendingPurchase: resolved.entitlement.pendingPurchase,
      lastConfirmedAt: resolved.entitlement.lastConfirmedAt,
    ),
    nextSnapshot: resolved.nextSnapshot,
  );
}

EntitlementResolution _resolveAnswered(List<VerifiedPurchase> purchases, DateTime now) {
  bool holds(String productId) => purchases.any(
        (p) => p.verified && p.purchase.productId == productId && p.purchase.state == StorePurchaseState.purchased,
      );
  final pending = purchases.any(
    (p) => BillingProducts.all.contains(p.purchase.productId) && p.purchase.state == StorePurchaseState.pending,
  );

  final tier = holds(BillingProducts.lifetimeId)
      ? EntitlementTier.lifetime
      : holds(BillingProducts.subscriptionId)
          ? EntitlementTier.subscribed
          : EntitlementTier.free;
  if (tier == EntitlementTier.free) {
    return EntitlementResolution(
      entitlement: Entitlement(
        tier: EntitlementTier.free,
        basis: EntitlementBasis.confirmed,
        pendingPurchase: pending,
        lastConfirmedAt: now,
      ),
      nextSnapshot: null,
    );
  }
  return EntitlementResolution(
    entitlement: Entitlement(tier: tier, basis: EntitlementBasis.confirmed, lastConfirmedAt: now),
    nextSnapshot: EntitlementSnapshot(tier: tier, confirmedAt: now),
  );
}

EntitlementResolution _resolveUnanswered(EntitlementSnapshot? stored, DateTime now, GracePolicy grace) {
  if (stored == null) {
    return const EntitlementResolution(
      entitlement: Entitlement(tier: EntitlementTier.free, basis: EntitlementBasis.unverified),
      nextSnapshot: null,
    );
  }
  final within = grace.isWithinGrace(tier: stored.tier, lastConfirmedAt: stored.confirmedAt, now: now);
  return EntitlementResolution(
    entitlement: Entitlement(
      tier: within ? stored.tier : EntitlementTier.free,
      basis: within ? EntitlementBasis.unverified : EntitlementBasis.graceExpired,
      lastConfirmedAt: stored.confirmedAt,
    ),
    nextSnapshot: stored,
  );
}
