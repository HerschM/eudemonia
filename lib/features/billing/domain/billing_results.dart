import 'store_product.dart';
import 'store_purchase.dart';

/// What Google Play can answer, and how it can fail to. Every question has a result type that keeps
/// "Play answered" apart from "Play could not be asked": an answer of "you own nothing" must never be
/// confused with a network error, because only the first may take a purchase away.

enum BillingFailureKind { unavailable, network, other }

class BillingFailure {
  const BillingFailure(this.kind, [this.message = '']);

  final BillingFailureKind kind;
  final String message;
}

sealed class ProductQueryResult {
  const ProductQueryResult();
}

class ProductQueryOk extends ProductQueryResult {
  const ProductQueryOk(this.products);

  /// The products Play knows; ids it does not know are missing, not errors.
  final List<StoreProduct> products;
}

class ProductQueryFailed extends ProductQueryResult {
  const ProductQueryFailed(this.failure);

  final BillingFailure failure;
}

sealed class OwnedPurchasesResult {
  const OwnedPurchasesResult();
}

/// Play answered. An empty list is the answer "nothing owned".
class OwnedPurchasesOk extends OwnedPurchasesResult {
  const OwnedPurchasesOk(this.purchases);

  final List<StorePurchase> purchases;
}

/// Play could not be asked (no connection, no Play services, service busy). Says nothing about what
/// the account owns.
class OwnedPurchasesUnavailable extends OwnedPurchasesResult {
  const OwnedPurchasesUnavailable(this.failure);

  final BillingFailure failure;
}

/// The outcome of asking Play to show its purchase sheet. How the purchase itself ends arrives as a
/// [PurchaseUpdate].
sealed class PurchaseLaunchResult {
  const PurchaseLaunchResult();
}

class PurchaseLaunched extends PurchaseLaunchResult {
  const PurchaseLaunched();
}

/// Play refused to start because the account already owns the product; ask for the owned purchases.
class PurchaseAlreadyOwned extends PurchaseLaunchResult {
  const PurchaseAlreadyOwned();
}

class PurchaseLaunchFailed extends PurchaseLaunchResult {
  const PurchaseLaunchFailed(this.failure);

  final BillingFailure failure;
}

sealed class AcknowledgeResult {
  const AcknowledgeResult();
}

class Acknowledged extends AcknowledgeResult {
  const Acknowledged();
}

class AcknowledgeFailed extends AcknowledgeResult {
  const AcknowledgeFailed(this.failure);

  final BillingFailure failure;
}

/// Something that happened to a purchase after it was started, or that Play reports on its own (a
/// pending purchase completing, a purchase made on another device).
sealed class PurchaseUpdate {
  const PurchaseUpdate();
}

class PurchasesUpdated extends PurchaseUpdate {
  const PurchasesUpdated(this.purchases);

  /// Purchased or pending; see [StorePurchase.state].
  final List<StorePurchase> purchases;
}

class PurchaseCancelled extends PurchaseUpdate {
  const PurchaseCancelled();
}

/// The payment did not go through (card refused, Play error), as opposed to the user backing out.
class PurchaseDeclined extends PurchaseUpdate {
  const PurchaseDeclined(this.failure);

  final BillingFailure failure;
}
