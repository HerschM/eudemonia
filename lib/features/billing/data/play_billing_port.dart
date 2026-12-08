import '../domain/billing_results.dart';
import '../domain/store_product.dart';
import '../domain/store_purchase.dart';

/// Everything the app needs from Google Play Billing, and nothing else. The implementation (a Play
/// plugin) comes later; this boundary is what the rest of the app and the tests are written against.
///
/// Lifecycle: [connect] first, [dispose] last. Every other call before [connect] or after [dispose]
/// is a programming error. If [connect] reported false, the other calls answer with their failure
/// result instead of throwing.
abstract class PlayBillingPort {
  /// Opens the connection to Play. False when billing is not available on this device or right now
  /// (no Play services, offline); it may be called again to retry.
  Future<bool> connect();

  Future<void> dispose();

  Future<ProductQueryResult> queryProducts(Set<String> productIds);

  /// What the signed-in Google account owns, kept apart from "could not ask" (see
  /// [OwnedPurchasesResult]).
  Future<OwnedPurchasesResult> queryOwnedPurchases();

  /// Shows Play's purchase sheet for [product]. How the purchase ends is delivered to the listeners.
  Future<PurchaseLaunchResult> startPurchase(StoreProduct product);

  /// Tells Play the purchase was granted. Required within three days of a purchase or Play refunds it.
  Future<AcknowledgeResult> acknowledge(StorePurchase purchase);

  /// Registers [listener] for purchase updates and returns the function that removes it. A callback
  /// registration rather than a stream: nothing is replayed to a listener added later, so the owner
  /// asks for [queryOwnedPurchases] after registering. May be called before [connect], which is when
  /// Play recommends registering so that no update is missed.
  void Function() addPurchaseListener(void Function(PurchaseUpdate update) listener);
}
