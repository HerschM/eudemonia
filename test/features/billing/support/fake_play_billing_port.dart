import 'package:eudaemonia/features/billing/data/play_billing_port.dart';
import 'package:eudaemonia/features/billing/domain/billing_results.dart';
import 'package:eudaemonia/features/billing/domain/store_product.dart';
import 'package:eudaemonia/features/billing/domain/store_purchase.dart';

/// How the next [FakePlayBillingPort.startPurchase] ends.
enum FakePurchaseScenario {
  /// A purchased, unacknowledged purchase is delivered.
  success,

  /// A pending purchase is delivered; [FakePlayBillingPort.completePending] turns it into a purchase.
  pendingThenPurchased,

  /// The payment fails: a [PurchaseDeclined] update, nothing owned.
  declined,

  /// The user backs out: a [PurchaseCancelled] update, nothing owned.
  cancelled,

  /// Play refuses to launch because the account already owns the product.
  alreadyOwned,
}

/// A scripted [PlayBillingPort] that enforces the lifecycle the real one has: any call before
/// [connect] or after [dispose] throws [StateError] (registering a listener before connect is allowed,
/// as Play recommends). After a [connect] that returned false, calls answer with their failure result.
/// Purchase updates are delivered synchronously, in order.
class FakePlayBillingPort implements PlayBillingPort {
  FakePlayBillingPort({List<StoreProduct> products = const []}) : _products = List.of(products);

  final List<StoreProduct> _products;
  final List<StorePurchase> _owned = [];
  final List<void Function(PurchaseUpdate)> _listeners = [];
  int _tokenCounter = 0;
  bool _connectCalled = false;
  bool _connected = false;
  bool _disposed = false;

  // Script.
  bool connectSucceeds = true;
  FakePurchaseScenario scenario = FakePurchaseScenario.success;
  BillingFailure? productsFailure;
  BillingFailure? ownedFailure;
  BillingFailure? acknowledgeFailure;
  DateTime purchaseTime = DateTime.utc(2027, 1, 1);

  // Record.
  final List<StoreProduct> startedPurchases = [];
  final List<String> acknowledgedTokens = [];

  int get listenerCount => _listeners.length;

  void _requireOpen() {
    if (_disposed) throw StateError('FakePlayBillingPort used after dispose()');
  }

  void _requireConnectCalled() {
    _requireOpen();
    if (!_connectCalled) throw StateError('FakePlayBillingPort used before connect()');
  }

  @override
  Future<bool> connect() async {
    _requireOpen();
    _connectCalled = true;
    _connected = connectSucceeds;
    return _connected;
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _connected = false;
    _listeners.clear();
  }

  @override
  Future<ProductQueryResult> queryProducts(Set<String> productIds) async {
    _requireConnectCalled();
    if (!_connected) return const ProductQueryFailed(BillingFailure(BillingFailureKind.unavailable, 'not connected'));
    final failure = productsFailure;
    if (failure != null) return ProductQueryFailed(failure);
    return ProductQueryOk([for (final product in _products) if (productIds.contains(product.id)) product]);
  }

  @override
  Future<OwnedPurchasesResult> queryOwnedPurchases() async {
    _requireConnectCalled();
    if (!_connected) return const OwnedPurchasesUnavailable(BillingFailure(BillingFailureKind.unavailable, 'not connected'));
    final failure = ownedFailure;
    if (failure != null) return OwnedPurchasesUnavailable(failure);
    return OwnedPurchasesOk(List.unmodifiable(_owned));
  }

  @override
  Future<PurchaseLaunchResult> startPurchase(StoreProduct product) async {
    _requireConnectCalled();
    if (!_connected) return const PurchaseLaunchFailed(BillingFailure(BillingFailureKind.unavailable, 'not connected'));
    startedPurchases.add(product);
    switch (scenario) {
      case FakePurchaseScenario.success:
        final purchase = _newPurchase(product.id, StorePurchaseState.purchased);
        _owned.add(purchase);
        _deliver(PurchasesUpdated([purchase]));
      case FakePurchaseScenario.pendingThenPurchased:
        final purchase = _newPurchase(product.id, StorePurchaseState.pending);
        _owned.add(purchase);
        _deliver(PurchasesUpdated([purchase]));
      case FakePurchaseScenario.declined:
        _deliver(const PurchaseDeclined(BillingFailure(BillingFailureKind.other, 'payment declined')));
      case FakePurchaseScenario.cancelled:
        _deliver(const PurchaseCancelled());
      case FakePurchaseScenario.alreadyOwned:
        if (!_owned.any((purchase) => purchase.productId == product.id)) {
          _owned.add(_newPurchase(product.id, StorePurchaseState.purchased));
        }
        return const PurchaseAlreadyOwned();
    }
    return const PurchaseLaunched();
  }

  /// Completes the oldest pending purchase, as Play does once a slow payment clears.
  void completePending() {
    final index = _owned.indexWhere((purchase) => purchase.state == StorePurchaseState.pending);
    if (index < 0) throw StateError('no pending purchase to complete');
    final purchased = _owned[index].copyWith(state: StorePurchaseState.purchased);
    _owned[index] = purchased;
    _deliver(PurchasesUpdated([purchased]));
  }

  @override
  Future<AcknowledgeResult> acknowledge(StorePurchase purchase) async {
    _requireConnectCalled();
    if (!_connected) return const AcknowledgeFailed(BillingFailure(BillingFailureKind.unavailable, 'not connected'));
    final failure = acknowledgeFailure;
    if (failure != null) return AcknowledgeFailed(failure);
    final index = _owned.indexWhere((owned) => owned.purchaseToken == purchase.purchaseToken);
    if (index < 0) return const AcknowledgeFailed(BillingFailure(BillingFailureKind.other, 'purchase not owned'));
    if (_owned[index].state != StorePurchaseState.purchased) {
      return const AcknowledgeFailed(BillingFailure(BillingFailureKind.other, 'purchase is still pending'));
    }
    _owned[index] = _owned[index].copyWith(acknowledged: true);
    acknowledgedTokens.add(purchase.purchaseToken);
    return const Acknowledged();
  }

  @override
  void Function() addPurchaseListener(void Function(PurchaseUpdate update) listener) {
    _requireOpen();
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }

  StorePurchase _newPurchase(String productId, StorePurchaseState state) {
    final token = 'token-${++_tokenCounter}';
    return StorePurchase(
      productId: productId,
      state: state,
      purchasedAt: purchaseTime,
      acknowledged: false,
      purchaseToken: token,
      signedData: '{"productId":"$productId","purchaseToken":"$token"}',
      signature: 'signature-$_tokenCounter',
    );
  }

  void _deliver(PurchaseUpdate update) {
    for (final listener in List.of(_listeners)) {
      listener(update);
    }
  }
}
