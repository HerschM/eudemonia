import 'package:eudaemonia/features/billing/domain/billing_products.dart';
import 'package:eudaemonia/features/billing/domain/billing_results.dart';
import 'package:eudaemonia/features/billing/domain/store_product.dart';
import 'package:eudaemonia/features/billing/domain/store_purchase.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_play_billing_port.dart';

void main() {
  late FakePlayBillingPort port;
  late List<PurchaseUpdate> updates;

  const lifetime = StoreProduct(
    id: BillingProducts.lifetimeId,
    kind: StoreProductKind.oneTime,
    title: 'Unlimited, once',
    formattedPrice: '12.00',
  );

  setUp(() {
    port = FakePlayBillingPort(products: const [lifetime]);
    updates = [];
  });

  group('lifecycle contract', () {
    test('every call except registering a listener throws StateError before connect', () async {
      final calls = <String, Future<void> Function()>{
        'queryProducts': () => port.queryProducts({BillingProducts.lifetimeId}),
        'queryOwnedPurchases': () => port.queryOwnedPurchases(),
        'startPurchase': () => port.startPurchase(lifetime),
        'acknowledge': () => port.acknowledge(_purchase()),
      };
      for (final entry in calls.entries) {
        expect(entry.value, throwsStateError, reason: entry.key);
      }
    });

    test('a listener may be registered before connect, because Play recommends it', () {
      expect(() => port.addPurchaseListener(updates.add), returnsNormally);
    });

    test('every call throws StateError after dispose', () async {
      await port.connect();
      await port.dispose();
      expect(() => port.connect(), throwsStateError);
      expect(() => port.queryProducts({BillingProducts.lifetimeId}), throwsStateError);
      expect(() => port.queryOwnedPurchases(), throwsStateError);
      expect(() => port.startPurchase(lifetime), throwsStateError);
      expect(() => port.acknowledge(_purchase()), throwsStateError);
      expect(() => port.addPurchaseListener(updates.add), throwsStateError);
    });

    test('dispose is idempotent and drops the listeners', () async {
      await port.connect();
      port.addPurchaseListener(updates.add);
      await port.dispose();
      await port.dispose();
      expect(port.listenerCount, 0);
    });

    test('a failed connect leaves calls answering "could not ask" instead of throwing', () async {
      port.connectSucceeds = false;
      expect(await port.connect(), isFalse);
      expect(await port.queryOwnedPurchases(), isA<OwnedPurchasesUnavailable>());
      expect(await port.queryProducts({BillingProducts.lifetimeId}), isA<ProductQueryFailed>());
      expect(await port.startPurchase(lifetime), isA<PurchaseLaunchFailed>());
      expect(await port.acknowledge(_purchase()), isA<AcknowledgeFailed>());
    });
  });

  group('queries', () {
    setUp(() async => port.connect());

    test('products come back as asked, unknown ids are left out', () async {
      final result = await port.queryProducts({BillingProducts.lifetimeId, 'nope'});
      expect(result, isA<ProductQueryOk>().having((r) => r.products, 'products', [lifetime]));
    });

    test('a scripted product failure is reported', () async {
      port.productsFailure = const BillingFailure(BillingFailureKind.network, 'offline');
      expect(await port.queryProducts({BillingProducts.lifetimeId}), isA<ProductQueryFailed>());
    });

    test('nothing owned is an empty OK answer, which is not the same as being unable to ask', () async {
      expect(await port.queryOwnedPurchases(), isA<OwnedPurchasesOk>().having((r) => r.purchases, 'purchases', isEmpty));

      port.ownedFailure = const BillingFailure(BillingFailureKind.unavailable, 'no Play');
      expect(await port.queryOwnedPurchases(), isA<OwnedPurchasesUnavailable>());
    });
  });

  group('purchase flows', () {
    setUp(() async {
      await port.connect();
      port.addPurchaseListener(updates.add);
    });

    test('success: launches, delivers one purchased update and the purchase is then owned', () async {
      port.scenario = FakePurchaseScenario.success;
      expect(await port.startPurchase(lifetime), isA<PurchaseLaunched>());

      expect(updates, hasLength(1));
      final purchases = (updates.single as PurchasesUpdated).purchases;
      expect(purchases.single.productId, BillingProducts.lifetimeId);
      expect(purchases.single.state, StorePurchaseState.purchased);
      expect(purchases.single.acknowledged, isFalse);
      expect(purchases.single.signedData, isNotEmpty);
      expect(purchases.single.signature, isNotEmpty);

      final owned = await port.queryOwnedPurchases() as OwnedPurchasesOk;
      expect(owned.purchases, purchases);
    });

    test('pending then purchased: pending first, the purchase completes only when told to', () async {
      port.scenario = FakePurchaseScenario.pendingThenPurchased;
      await port.startPurchase(lifetime);
      expect((updates.single as PurchasesUpdated).purchases.single.state, StorePurchaseState.pending);
      expect(((await port.queryOwnedPurchases()) as OwnedPurchasesOk).purchases.single.state, StorePurchaseState.pending);

      port.completePending();
      expect(updates, hasLength(2));
      expect((updates.last as PurchasesUpdated).purchases.single.state, StorePurchaseState.purchased);
      expect(((await port.queryOwnedPurchases()) as OwnedPurchasesOk).purchases.single.state, StorePurchaseState.purchased);
    });

    test('completePending with nothing pending is a mistake in the test and throws', () {
      expect(() => port.completePending(), throwsStateError);
    });

    test('decline: launches, delivers a declined update and owns nothing', () async {
      port.scenario = FakePurchaseScenario.declined;
      expect(await port.startPurchase(lifetime), isA<PurchaseLaunched>());
      expect(updates.single, isA<PurchaseDeclined>());
      expect((await port.queryOwnedPurchases() as OwnedPurchasesOk).purchases, isEmpty);
    });

    test('cancel: launches, delivers a cancelled update and owns nothing', () async {
      port.scenario = FakePurchaseScenario.cancelled;
      expect(await port.startPurchase(lifetime), isA<PurchaseLaunched>());
      expect(updates.single, isA<PurchaseCancelled>());
      expect((await port.queryOwnedPurchases() as OwnedPurchasesOk).purchases, isEmpty);
    });

    test('already owned: the launch itself says so, no update is delivered and the purchase is owned', () async {
      port.scenario = FakePurchaseScenario.alreadyOwned;
      expect(await port.startPurchase(lifetime), isA<PurchaseAlreadyOwned>());
      expect(updates, isEmpty);
      expect((await port.queryOwnedPurchases() as OwnedPurchasesOk).purchases.single.productId, BillingProducts.lifetimeId);
    });

    test('a removed listener hears nothing more', () async {
      final late = <PurchaseUpdate>[];
      final remove = port.addPurchaseListener(late.add);
      remove();
      await port.startPurchase(lifetime);
      expect(late, isEmpty);
      expect(updates, hasLength(1));
    });

    test('every started purchase is recorded for assertions', () async {
      await port.startPurchase(lifetime);
      expect(port.startedPurchases, [lifetime]);
    });
  });

  group('acknowledging', () {
    setUp(() async => port.connect());

    test('marks the owned purchase acknowledged', () async {
      await port.startPurchase(lifetime);
      final purchase = ((await port.queryOwnedPurchases()) as OwnedPurchasesOk).purchases.single;

      expect(await port.acknowledge(purchase), isA<Acknowledged>());
      final after = ((await port.queryOwnedPurchases()) as OwnedPurchasesOk).purchases.single;
      expect(after.acknowledged, isTrue);
      expect(port.acknowledgedTokens, [purchase.purchaseToken]);
    });

    test('a scripted failure is reported and leaves the purchase unacknowledged', () async {
      await port.startPurchase(lifetime);
      final purchase = ((await port.queryOwnedPurchases()) as OwnedPurchasesOk).purchases.single;

      port.acknowledgeFailure = const BillingFailure(BillingFailureKind.network, 'timeout');
      expect(await port.acknowledge(purchase), isA<AcknowledgeFailed>());
      expect(((await port.queryOwnedPurchases()) as OwnedPurchasesOk).purchases.single.acknowledged, isFalse);
      expect(port.acknowledgedTokens, isEmpty);
    });

    test('a pending purchase cannot be acknowledged', () async {
      port.scenario = FakePurchaseScenario.pendingThenPurchased;
      await port.startPurchase(lifetime);
      final pending = ((await port.queryOwnedPurchases()) as OwnedPurchasesOk).purchases.single;
      expect(await port.acknowledge(pending), isA<AcknowledgeFailed>());
    });

    test('a purchase the account does not own cannot be acknowledged', () async {
      expect(await port.acknowledge(_purchase()), isA<AcknowledgeFailed>());
    });
  });
}

StorePurchase _purchase() => StorePurchase(
      productId: BillingProducts.lifetimeId,
      state: StorePurchaseState.purchased,
      purchasedAt: DateTime.utc(2027, 1, 1),
      acknowledged: false,
      purchaseToken: 'unknown-token',
      signedData: '{}',
      signature: 'sig',
    );
