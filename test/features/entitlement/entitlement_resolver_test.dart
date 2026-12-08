import 'package:eudaemonia/features/billing/domain/billing_products.dart';
import 'package:eudaemonia/features/billing/domain/store_purchase.dart';
import 'package:eudaemonia/features/entitlement/domain/entitlement.dart';
import 'package:eudaemonia/features/entitlement/domain/entitlement_resolver.dart';
import 'package:eudaemonia/features/entitlement/domain/grace_policy.dart';
import 'package:eudaemonia/features/entitlement/domain/play_answer.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2027, 3, 1, 12);
const _grace = GracePolicy.standard;

VerifiedPurchase _purchase(String productId, {StorePurchaseState state = StorePurchaseState.purchased, bool verified = true}) {
  return VerifiedPurchase(
    purchase: StorePurchase(
      productId: productId,
      state: state,
      purchasedAt: DateTime.utc(2027, 1, 1),
      acknowledged: true,
      purchaseToken: 'token-$productId',
      signedData: '{}',
      signature: 'sig',
    ),
    verified: verified,
  );
}

VerifiedPurchase get _lifetime => _purchase(BillingProducts.lifetimeId);
VerifiedPurchase get _subscription => _purchase(BillingProducts.subscriptionId);

EntitlementSnapshot _stored(EntitlementTier tier, DateTime confirmedAt) =>
    EntitlementSnapshot(tier: tier, confirmedAt: confirmedAt);

EntitlementResolution _resolve({
  EntitlementSnapshot? stored,
  required PlayAnswer answer,
  DateTime? now,
  bool earlyAccess = false,
}) =>
    resolveEntitlement(stored: stored, answer: answer, now: now ?? _now, grace: _grace, earlyAccess: earlyAccess);

void main() {
  final earlier = _now.subtract(const Duration(days: 2));

  group('Play answered', () {
    // Each row: name, stored snapshot, Play's purchases, expected entitlement, expected snapshot afterwards.
    final rows = <({
      String name,
      EntitlementSnapshot? stored,
      List<VerifiedPurchase> purchases,
      Entitlement expected,
      EntitlementSnapshot? next,
    })>[
      (
        name: 'lifetime purchased -> lifetime confirmed',
        stored: null,
        purchases: [_lifetime],
        expected: Entitlement(tier: EntitlementTier.lifetime, basis: EntitlementBasis.confirmed, lastConfirmedAt: _now),
        next: _stored(EntitlementTier.lifetime, _now),
      ),
      (
        name: 'subscription purchased -> subscribed confirmed',
        stored: null,
        purchases: [_subscription],
        expected: Entitlement(tier: EntitlementTier.subscribed, basis: EntitlementBasis.confirmed, lastConfirmedAt: _now),
        next: _stored(EntitlementTier.subscribed, _now),
      ),
      (
        name: 'both purchased -> lifetime wins',
        stored: _stored(EntitlementTier.subscribed, earlier),
        purchases: [_subscription, _lifetime],
        expected: Entitlement(tier: EntitlementTier.lifetime, basis: EntitlementBasis.confirmed, lastConfirmedAt: _now),
        next: _stored(EntitlementTier.lifetime, _now),
      ),
      (
        name: 'stored lifetime, only the subscription is owned now -> subscribed, snapshot follows Play',
        stored: _stored(EntitlementTier.lifetime, earlier),
        purchases: [_subscription],
        expected: Entitlement(tier: EntitlementTier.subscribed, basis: EntitlementBasis.confirmed, lastConfirmedAt: _now),
        next: _stored(EntitlementTier.subscribed, _now),
      ),
      (
        name: 'only a pending purchase -> free with pendingPurchase',
        stored: null,
        purchases: [_purchase(BillingProducts.lifetimeId, state: StorePurchaseState.pending)],
        expected: Entitlement(
          tier: EntitlementTier.free,
          basis: EntitlementBasis.confirmed,
          pendingPurchase: true,
          lastConfirmedAt: _now,
        ),
        next: null,
      ),
      (
        name: 'a pending subscription next to nothing else -> free with pendingPurchase',
        stored: null,
        purchases: [_purchase(BillingProducts.subscriptionId, state: StorePurchaseState.pending)],
        expected: Entitlement(
          tier: EntitlementTier.free,
          basis: EntitlementBasis.confirmed,
          pendingPurchase: true,
          lastConfirmedAt: _now,
        ),
        next: null,
      ),
      (
        name: 'a purchased lifetime beats a pending subscription, and nothing is pending for the user',
        stored: null,
        purchases: [_lifetime, _purchase(BillingProducts.subscriptionId, state: StorePurchaseState.pending)],
        expected: Entitlement(tier: EntitlementTier.lifetime, basis: EntitlementBasis.confirmed, lastConfirmedAt: _now),
        next: _stored(EntitlementTier.lifetime, _now),
      ),
      (
        name: 'nothing owned, nothing stored -> free',
        stored: null,
        purchases: [],
        expected: Entitlement(tier: EntitlementTier.free, basis: EntitlementBasis.confirmed, lastConfirmedAt: _now),
        next: null,
      ),
      (
        name: 'stored lifetime, product absent -> free at once, snapshot cleared',
        stored: _stored(EntitlementTier.lifetime, earlier),
        purchases: [],
        expected: Entitlement(tier: EntitlementTier.free, basis: EntitlementBasis.confirmed, lastConfirmedAt: _now),
        next: null,
      ),
      (
        name: 'stored subscribed, product absent -> free at once, snapshot cleared',
        stored: _stored(EntitlementTier.subscribed, earlier),
        purchases: [],
        expected: Entitlement(tier: EntitlementTier.free, basis: EntitlementBasis.confirmed, lastConfirmedAt: _now),
        next: null,
      ),
      (
        name: 'stored subscribed, only a pending purchase -> free with pendingPurchase, snapshot cleared',
        stored: _stored(EntitlementTier.subscribed, earlier),
        purchases: [_purchase(BillingProducts.lifetimeId, state: StorePurchaseState.pending)],
        expected: Entitlement(
          tier: EntitlementTier.free,
          basis: EntitlementBasis.confirmed,
          pendingPurchase: true,
          lastConfirmedAt: _now,
        ),
        next: null,
      ),
      (
        name: 'a purchase whose signature did not check is treated as not owned',
        stored: null,
        purchases: [_purchase(BillingProducts.lifetimeId, verified: false)],
        expected: Entitlement(tier: EntitlementTier.free, basis: EntitlementBasis.confirmed, lastConfirmedAt: _now),
        next: null,
      ),
      (
        name: 'a verified lifetime next to an unverified subscription -> lifetime',
        stored: null,
        purchases: [_lifetime, _purchase(BillingProducts.subscriptionId, verified: false)],
        expected: Entitlement(tier: EntitlementTier.lifetime, basis: EntitlementBasis.confirmed, lastConfirmedAt: _now),
        next: _stored(EntitlementTier.lifetime, _now),
      ),
      (
        name: 'a stored paid tier is dropped when the only matching purchase did not verify',
        stored: _stored(EntitlementTier.lifetime, earlier),
        purchases: [_purchase(BillingProducts.lifetimeId, verified: false)],
        expected: Entitlement(tier: EntitlementTier.free, basis: EntitlementBasis.confirmed, lastConfirmedAt: _now),
        next: null,
      ),
      (
        name: 'a product the app does not sell is ignored',
        stored: null,
        purchases: [_purchase('something_else')],
        expected: Entitlement(tier: EntitlementTier.free, basis: EntitlementBasis.confirmed, lastConfirmedAt: _now),
        next: null,
      ),
    ];

    for (final row in rows) {
      test(row.name, () {
        final result = _resolve(stored: row.stored, answer: PlayAnswerOk(row.purchases));
        expect(result.entitlement, row.expected);
        expect(result.nextSnapshot, row.next);
      });
    }
  });

  group('Play could not be asked', () {
    test('stored lifetime stays lifetime, unverified, with no time limit', () {
      final stored = _stored(EntitlementTier.lifetime, _now.subtract(const Duration(days: 4000)));
      final result = _resolve(stored: stored, answer: const PlayAnswerUnavailable());
      expect(
        result.entitlement,
        Entitlement(tier: EntitlementTier.lifetime, basis: EntitlementBasis.unverified, lastConfirmedAt: stored.confirmedAt),
      );
      expect(result.nextSnapshot, stored);
    });

    test('nothing stored -> free, unverified, nothing to store', () {
      final result = _resolve(stored: null, answer: const PlayAnswerUnavailable());
      expect(result.entitlement, const Entitlement(tier: EntitlementTier.free, basis: EntitlementBasis.unverified));
      expect(result.nextSnapshot, isNull);
    });

    group('stored subscription, grace boundaries (grace is 7 days after the last successful check)', () {
      final confirmed = DateTime.utc(2027, 2, 1, 9);
      final grace = const Duration(days: 7);
      final rows = <({String name, Duration sinceCheck, bool inGrace})>[
        (name: 'just confirmed', sinceCheck: Duration.zero, inGrace: true),
        (name: 'one day later', sinceCheck: const Duration(days: 1), inGrace: true),
        (name: 'one millisecond before 7 days', sinceCheck: grace - const Duration(milliseconds: 1), inGrace: true),
        (name: 'exactly 7 days (the grace is over)', sinceCheck: grace, inGrace: false),
        (name: 'one millisecond past 7 days', sinceCheck: grace + const Duration(milliseconds: 1), inGrace: false),
        (name: 'a month later', sinceCheck: const Duration(days: 30), inGrace: false),
        (name: 'the stored check is in the future (clock oddity)', sinceCheck: const Duration(days: -3), inGrace: true),
      ];
      for (final row in rows) {
        test(row.name, () {
          final stored = _stored(EntitlementTier.subscribed, confirmed);
          final result = _resolve(stored: stored, answer: const PlayAnswerUnavailable(), now: confirmed.add(row.sinceCheck));
          if (row.inGrace) {
            expect(
              result.entitlement,
              Entitlement(tier: EntitlementTier.subscribed, basis: EntitlementBasis.unverified, lastConfirmedAt: confirmed),
            );
          } else {
            expect(
              result.entitlement,
              Entitlement(tier: EntitlementTier.free, basis: EntitlementBasis.graceExpired, lastConfirmedAt: confirmed),
            );
          }
          expect(result.nextSnapshot, stored, reason: 'the snapshot is kept either way');
        });
      }
    });

    test('beyond grace, a later successful answer restores the subscription silently', () {
      final confirmed = _now.subtract(const Duration(days: 20));
      final stored = _stored(EntitlementTier.subscribed, confirmed);
      final lapsed = _resolve(stored: stored, answer: const PlayAnswerUnavailable());
      expect(lapsed.entitlement.basis, EntitlementBasis.graceExpired);

      final restored = _resolve(stored: lapsed.nextSnapshot, answer: PlayAnswerOk([_subscription]));
      expect(
        restored.entitlement,
        Entitlement(tier: EntitlementTier.subscribed, basis: EntitlementBasis.confirmed, lastConfirmedAt: _now),
      );
      expect(restored.nextSnapshot, _stored(EntitlementTier.subscribed, _now));
    });

    test('a successful answer inside the grace period moves the grace start to now', () {
      final stored = _stored(EntitlementTier.subscribed, _now.subtract(const Duration(days: 6)));
      final result = _resolve(stored: stored, answer: PlayAnswerOk([_subscription]));
      expect(result.nextSnapshot, _stored(EntitlementTier.subscribed, _now));
    });
  });

  group('early access', () {
    final answers = <String, PlayAnswer>{
      'Play answered with nothing owned': const PlayAnswerOk([]),
      'Play answered with a lifetime purchase': PlayAnswerOk([_lifetime]),
      'Play could not be asked': const PlayAnswerUnavailable(),
    };
    final snapshots = <String, EntitlementSnapshot?>{
      'nothing stored': null,
      'stored lifetime': _stored(EntitlementTier.lifetime, DateTime.utc(2020)),
      'stored subscription beyond grace': _stored(EntitlementTier.subscribed, DateTime.utc(2020)),
    };
    for (final answer in answers.entries) {
      for (final snapshot in snapshots.entries) {
        test('is early access whatever else: ${answer.key}, ${snapshot.key}', () {
          final result = _resolve(stored: snapshot.value, answer: answer.value, earlyAccess: true);
          expect(result.entitlement.tier, EntitlementTier.earlyAccess);
          expect(result.entitlement.basis, EntitlementBasis.confirmed);
          expect(result.entitlement.isEntitled, isTrue);
        });
      }
    }

    test('does not disturb the stored snapshot, so a later flag-less state still resolves correctly', () {
      final stored = _stored(EntitlementTier.subscribed, DateTime.utc(2020));
      final result = _resolve(stored: stored, answer: const PlayAnswerUnavailable(), earlyAccess: true);
      expect(result.nextSnapshot, stored);
    });
  });

  group('Entitlement', () {
    test('only the free tier is not entitled', () {
      for (final tier in EntitlementTier.values) {
        expect(
          Entitlement(tier: tier, basis: EntitlementBasis.confirmed).isEntitled,
          tier != EntitlementTier.free,
          reason: '$tier',
        );
      }
    });

    test('graceExpired is a free state: the paid tier is gone until Play confirms it again', () {
      final lapsed = _resolve(
        stored: _stored(EntitlementTier.subscribed, DateTime.utc(2027, 1, 1)),
        answer: const PlayAnswerUnavailable(),
      ).entitlement;
      expect(lapsed.tier, EntitlementTier.free);
      expect(lapsed.isEntitled, isFalse);
    });
  });

  group('GracePolicy', () {
    test('subscription 7 days, lifetime and early access unlimited, free has none to keep', () {
      expect(_grace.graceFor(EntitlementTier.subscribed), const Duration(days: 7));
      expect(_grace.graceFor(EntitlementTier.lifetime), isNull);
      expect(_grace.graceFor(EntitlementTier.earlyAccess), isNull);
      expect(_grace.graceFor(EntitlementTier.free), Duration.zero);
    });
  });
}
