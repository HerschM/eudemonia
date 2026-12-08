import 'package:eudaemonia/core/time/high_water_clock.dart';
import 'package:eudaemonia/core/time/high_water_store.dart';
import 'package:eudaemonia/features/access/application/synthesis_access_policy.dart';
import 'package:eudaemonia/features/allowance/data/allowance_ledger_store.dart';
import 'package:eudaemonia/features/allowance/domain/allowance_ledger.dart';
import 'package:eudaemonia/features/allowance/domain/allowance_policy.dart';
import 'package:eudaemonia/features/billing/domain/billing_products.dart';
import 'package:eudaemonia/features/billing/domain/store_purchase.dart';
import 'package:eudaemonia/features/entitlement/domain/entitlement.dart';
import 'package:eudaemonia/features/entitlement/domain/entitlement_resolver.dart';
import 'package:eudaemonia/features/entitlement/domain/grace_policy.dart';
import 'package:eudaemonia/features/entitlement/domain/play_answer.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_admission.dart';
import 'package:flutter_test/flutter_test.dart';

const _free = Entitlement(tier: EntitlementTier.free, basis: EntitlementBasis.confirmed);
const _oneMs = Duration(milliseconds: 1);

class _FailingLedgerStore implements AllowanceLedgerStore {
  @override
  Future<AllowanceLedger> read() async => throw StateError('read failed');

  @override
  Future<void> write(AllowanceLedger ledger) async => throw StateError('write failed');
}

void main() {
  final t0 = DateTime.utc(2027, 5, 3, 9);
  late DateTime real;
  late Entitlement entitlement;
  late InMemoryAllowanceLedgerStore ledgerStore;
  late InMemoryHighWaterStore clockStore;
  late HighWaterClock clock;
  late SynthesisAccessPolicy policy;

  Future<SynthesisAccessPolicy> openPolicy({AllowanceLedgerStore? store}) async {
    clock = await HighWaterClock.open(clock: () => real, store: clockStore, persistGranularity: Duration.zero);
    return SynthesisAccessPolicy.open(clock: clock, ledgerStore: store ?? ledgerStore, entitlement: () => entitlement);
  }

  SynthesisGrant admit(SynthesisRunCause cause) => policy.admit(cause: cause, now: real);

  void advance(Duration by) => real = real.add(by);

  /// Moves to the first moment after the trial.
  void endTrial() => real = t0.add(AllowancePolicy.trial);

  setUp(() async {
    real = t0;
    entitlement = _free;
    ledgerStore = InMemoryAllowanceLedgerStore();
    clockStore = InMemoryHighWaterStore();
    policy = await openPolicy();
  });

  group('trial', () {
    test('everything for every cause, from the first use until exactly the trial length later', () {
      for (final cause in SynthesisRunCause.values) {
        expect(admit(cause), const GrantEverything(), reason: 'at first use, $cause');
      }
      real = t0.add(AllowancePolicy.trial - _oneMs);
      for (final cause in SynthesisRunCause.values) {
        expect(admit(cause), const GrantEverything(), reason: 'a millisecond before the end, $cause');
      }
      real = t0.add(AllowancePolicy.trial);
      expect(admit(SynthesisRunCause.automatic), isNot(const GrantEverything()));
    });

    test('first use is recorded when the policy opens, and survives a restart', () async {
      await policy.flush();
      expect((await ledgerStore.read()).firstUseAt, t0);

      advance(const Duration(days: 5));
      policy = await openPolicy();
      await policy.flush();
      expect((await ledgerStore.read()).firstUseAt, t0, reason: 'the trial does not restart');
    });

    test('committing new thoughts during the trial spends no free Synthesis', () async {
      policy.newThoughtsCommitted(now: real);
      await policy.flush();
      expect((await ledgerStore.read()).lastPassStartedAt, isNull);

      endTrial();
      expect(admit(SynthesisRunCause.automatic), GrantCoveredThoughts(real), reason: 'the free Synthesis is still whole');
    });
  });

  group('after the trial, unpaid', () {
    setUp(endTrial);

    test('with a free Synthesis available, automatic and user runs get the thoughts captured so far', () {
      expect(admit(SynthesisRunCause.automatic), GrantCoveredThoughts(real));
      expect(admit(SynthesisRunCause.userSynthesizeNow), GrantCoveredThoughts(real));
    });

    test('asking does not spend it: only committing new thoughts does', () async {
      admit(SynthesisRunCause.automatic);
      admit(SynthesisRunCause.userSynthesizeNow);
      advance(const Duration(hours: 3));
      await policy.flush();
      expect((await ledgerStore.read()).lastPassStartedAt, isNull);
      expect(admit(SynthesisRunCause.automatic), GrantCoveredThoughts(real), reason: 'still the thoughts up to now');
    });

    test('committing new thoughts starts the free Synthesis, which then covers up to that moment', () async {
      final committedAt = real;
      policy.newThoughtsCommitted(now: committedAt);
      await policy.flush();
      final ledger = await ledgerStore.read();
      expect(ledger.lastPassStartedAt, committedAt);
      expect(ledger.coveredUntil, committedAt);

      advance(const Duration(hours: 2)); // thoughts captured meanwhile are not covered
      expect(admit(SynthesisRunCause.automatic), GrantCoveredThoughts(committedAt));
      expect(admit(SynthesisRunCause.userSynthesizeNow), GrantCoveredThoughts(committedAt));
    });

    test('a run interrupted by a recording and started again still works on the same covered thoughts', () {
      final committedAt = real;
      policy.newThoughtsCommitted(now: committedAt);
      for (var run = 0; run < 4; run++) {
        advance(const Duration(hours: 20));
        expect(admit(SynthesisRunCause.automatic), GrantCoveredThoughts(committedAt), reason: 'run $run');
        policy.newThoughtsCommitted(now: real); // each run commits again; none spends another
      }
    });

    test('a free Synthesis is spent exactly once per window', () async {
      final committedAt = real;
      policy.newThoughtsCommitted(now: committedAt);
      policy.newThoughtsCommitted(now: committedAt.add(const Duration(days: 3)));
      policy.newThoughtsCommitted(now: committedAt.add(AllowancePolicy.window - _oneMs));
      await policy.flush();
      expect((await ledgerStore.read()).lastPassStartedAt, committedAt);
      expect((await ledgerStore.read()).coveredUntil, committedAt);
    });

    test('exactly one window after it started the next free Synthesis opens, with a fresh line', () async {
      final first = real;
      policy.newThoughtsCommitted(now: first);

      real = first.add(AllowancePolicy.window - _oneMs);
      expect(admit(SynthesisRunCause.automatic), GrantCoveredThoughts(first), reason: 'a millisecond early');

      real = first.add(AllowancePolicy.window);
      expect(admit(SynthesisRunCause.automatic), GrantCoveredThoughts(real), reason: 'the old line is not reused');
      policy.newThoughtsCommitted(now: real);
      await policy.flush();
      expect((await ledgerStore.read()).lastPassStartedAt, first.add(AllowancePolicy.window));

      advance(const Duration(days: 1));
      expect(admit(SynthesisRunCause.automatic), GrantCoveredThoughts(first.add(AllowancePolicy.window)));
    });

    test('the window counts from when the free Synthesis STARTED, not when it was asked for or finished', () async {
      advance(const Duration(days: 2));
      final started = real;
      policy.newThoughtsCommitted(now: started);
      real = started.add(const Duration(days: 6));
      policy.newThoughtsCommitted(now: real); // a late run in the same window changes nothing
      real = started.add(AllowancePolicy.window);
      policy.newThoughtsCommitted(now: real);
      await policy.flush();
      expect((await ledgerStore.read()).lastPassStartedAt, started.add(AllowancePolicy.window));
    });

    group('userEdit', () {
      test('is rewrites only while a free Synthesis is available, and offers it as available now', () {
        expect(admit(SynthesisRunCause.userEdit), GrantRewritesOnly(real));
      });

      test('never starts or spends a free Synthesis, however often it is asked', () async {
        for (var i = 0; i < 5; i++) {
          admit(SynthesisRunCause.userEdit);
          advance(const Duration(hours: 1));
        }
        await policy.flush();
        expect((await ledgerStore.read()).lastPassStartedAt, isNull);
        expect(admit(SynthesisRunCause.automatic), GrantCoveredThoughts(real));
      });

      test('while a free Synthesis is in progress it may finish its covered thoughts, and spends nothing', () async {
        final started = real;
        policy.newThoughtsCommitted(now: started);
        advance(const Duration(days: 2));
        expect(admit(SynthesisRunCause.userEdit), GrantCoveredThoughts(started));
        await policy.flush();
        expect((await ledgerStore.read()).lastPassStartedAt, started);
      });

      test('after the window it is rewrites only again, and still spends nothing', () async {
        final started = real;
        policy.newThoughtsCommitted(now: started);
        real = started.add(AllowancePolicy.window + const Duration(days: 1));
        expect(admit(SynthesisRunCause.userEdit), GrantRewritesOnly(real));
        await policy.flush();
        expect((await ledgerStore.read()).lastPassStartedAt, started);
      });
    });
  });

  group('paid', () {
    final paid = <String, Entitlement>{
      'subscribed, confirmed': Entitlement(tier: EntitlementTier.subscribed, basis: EntitlementBasis.confirmed, lastConfirmedAt: t0),
      'subscribed, unverified within grace':
          Entitlement(tier: EntitlementTier.subscribed, basis: EntitlementBasis.unverified, lastConfirmedAt: t0),
      'lifetime, confirmed': Entitlement(tier: EntitlementTier.lifetime, basis: EntitlementBasis.confirmed, lastConfirmedAt: t0),
      'lifetime, unverified': Entitlement(tier: EntitlementTier.lifetime, basis: EntitlementBasis.unverified, lastConfirmedAt: t0),
      'early access': const Entitlement(tier: EntitlementTier.earlyAccess, basis: EntitlementBasis.confirmed),
    };
    for (final entry in paid.entries) {
      test('${entry.key}: everything, after the trial, for every cause, and nothing is spent', () async {
        entitlement = entry.value;
        endTrial();
        advance(const Duration(days: 400));
        for (final cause in SynthesisRunCause.values) {
          expect(admit(cause), const GrantEverything(), reason: '$cause');
        }
        policy.newThoughtsCommitted(now: real);
        await policy.flush();
        expect((await ledgerStore.read()).lastPassStartedAt, isNull);
      });
    }

    test('free states are not paid: graceExpired and a pending purchase get the free Synthesis only', () {
      endTrial();
      entitlement = Entitlement(tier: EntitlementTier.free, basis: EntitlementBasis.graceExpired, lastConfirmedAt: t0);
      expect(admit(SynthesisRunCause.automatic), GrantCoveredThoughts(real));
      entitlement = const Entitlement(tier: EntitlementTier.free, basis: EntitlementBasis.confirmed, pendingPurchase: true);
      expect(admit(SynthesisRunCause.automatic), GrantCoveredThoughts(real));
    });

    test('the entitlement is read at every call, so an upgrade takes effect at once', () {
      endTrial();
      expect(admit(SynthesisRunCause.automatic), isA<GrantCoveredThoughts>());
      entitlement = const Entitlement(tier: EntitlementTier.lifetime, basis: EntitlementBasis.confirmed);
      expect(admit(SynthesisRunCause.automatic), const GrantEverything());
    });

    test('a free Synthesis in progress is not lost to a lapse: it carries on after the paid period ends', () {
      endTrial();
      final started = real;
      policy.newThoughtsCommitted(now: started);
      entitlement = const Entitlement(tier: EntitlementTier.lifetime, basis: EntitlementBasis.confirmed);
      advance(const Duration(days: 1));
      expect(admit(SynthesisRunCause.automatic), const GrantEverything());
      entitlement = _free;
      expect(admit(SynthesisRunCause.automatic), GrantCoveredThoughts(started));
    });
  });

  group('the clock never goes backwards', () {
    test('setting the date back after the trial does not bring the trial back', () {
      endTrial();
      final trueNow = real;
      expect(admit(SynthesisRunCause.automatic), GrantCoveredThoughts(trueNow), reason: 'the app sees the trial is over');
      real = t0.add(const Duration(days: 2)); // the user sets the date back
      expect(policy.admit(cause: SynthesisRunCause.automatic, now: real), GrantCoveredThoughts(trueNow));
    });

    test('setting the date back does not bring a spent free Synthesis back', () async {
      endTrial();
      final started = real;
      policy.newThoughtsCommitted(now: started);
      real = started.subtract(const Duration(days: 30));
      policy.newThoughtsCommitted(now: real);
      real = started.add(AllowancePolicy.window).subtract(const Duration(days: 3));
      expect(policy.admit(cause: SynthesisRunCause.automatic, now: real), GrantCoveredThoughts(started));
      policy.newThoughtsCommitted(now: real);
      await policy.flush();
      expect((await ledgerStore.read()).lastPassStartedAt, started);
    });

    test('the high-water mark outlives a restart, so setting the date back while closed does not help', () async {
      endTrial();
      final trueNow = real;
      admit(SynthesisRunCause.automatic);
      await clock.flush();

      real = t0.add(const Duration(days: 1));
      policy = await openPolicy();
      expect(policy.admit(cause: SynthesisRunCause.automatic, now: real), GrantCoveredThoughts(trueNow));
    });

    test('setting the date forward is followed: the window opens early, which only the clock can prevent', () {
      endTrial();
      policy.newThoughtsCommitted(now: real);
      real = real.add(AllowancePolicy.window);
      expect(policy.admit(cause: SynthesisRunCause.automatic, now: real), GrantCoveredThoughts(real));
    });
  });

  group('persistence', () {
    test('a spent free Synthesis is still spent after a restart', () async {
      endTrial();
      final started = real;
      policy.newThoughtsCommitted(now: started);
      await policy.flush();

      advance(const Duration(days: 2));
      policy = await openPolicy();
      expect(admit(SynthesisRunCause.automatic), GrantCoveredThoughts(started));
      policy.newThoughtsCommitted(now: real);
      await policy.flush();
      expect((await ledgerStore.read()).lastPassStartedAt, started);
    });

    test('a store that cannot be read or written does not stop the policy; it works in memory', () async {
      final failing = _FailingLedgerStore();
      policy = await openPolicy(store: failing);
      expect(admit(SynthesisRunCause.automatic), const GrantEverything(), reason: 'a fresh trial');

      endTrial();
      policy.newThoughtsCommitted(now: real);
      await policy.flush();
      final started = real;
      advance(const Duration(days: 1));
      expect(admit(SynthesisRunCause.automatic), GrantCoveredThoughts(started));
    });
  });

  group('whole life, with the real resolver', () {
    test('trial, then the free week, then paid, then a lapse beyond grace, then restored', () async {
      const grace = GracePolicy.standard;
      EntitlementSnapshot? stored;
      void check(PlayAnswer answer) {
        final result = resolveEntitlement(stored: stored, answer: answer, now: clock.now(), grace: grace, earlyAccess: false);
        entitlement = result.entitlement;
        stored = result.nextSnapshot;
      }

      PlayAnswer owns(String productId) => PlayAnswerOk([
            VerifiedPurchase(
              purchase: StorePurchase(
                productId: productId,
                state: StorePurchaseState.purchased,
                purchasedAt: t0,
                acknowledged: true,
                purchaseToken: 't',
                signedData: '{}',
                signature: 's',
              ),
              verified: true,
            ),
          ]);

      // Trial: everything, nothing spent.
      check(const PlayAnswerOk([]));
      expect(admit(SynthesisRunCause.automatic), const GrantEverything());
      policy.newThoughtsCommitted(now: real);

      // The trial ends: one free Synthesis, spent when new thoughts are committed.
      endTrial();
      final firstFree = real;
      expect(admit(SynthesisRunCause.automatic), GrantCoveredThoughts(firstFree));
      policy.newThoughtsCommitted(now: real);
      advance(const Duration(days: 2));
      expect(admit(SynthesisRunCause.userSynthesizeNow), GrantCoveredThoughts(firstFree));

      // Two days after the trial ended the user subscribes and Play confirms: everything.
      check(owns(BillingProducts.subscriptionId));
      expect(admit(SynthesisRunCause.userSynthesizeNow), const GrantEverything());

      // Play cannot be reached from then on. Inside the 7 days the subscription still works.
      final lastCheck = real;
      real = lastCheck.add(GracePolicy.standard.subscriptionGrace - _oneMs);
      check(const PlayAnswerUnavailable());
      expect(entitlement.basis, EntitlementBasis.unverified);
      expect(admit(SynthesisRunCause.automatic), const GrantEverything());

      // At exactly 7 days after the last check the user falls back to the free week, which is open
      // again by now (the last one started more than a window ago).
      real = lastCheck.add(GracePolicy.standard.subscriptionGrace);
      check(const PlayAnswerUnavailable());
      expect(entitlement.basis, EntitlementBasis.graceExpired);
      expect(admit(SynthesisRunCause.automatic), GrantCoveredThoughts(real));
      final secondFree = real;
      policy.newThoughtsCommitted(now: real);
      advance(const Duration(hours: 5));
      expect(admit(SynthesisRunCause.automatic), GrantCoveredThoughts(secondFree));

      // A later successful check restores the subscription silently.
      check(owns(BillingProducts.subscriptionId));
      expect(entitlement.tier, EntitlementTier.subscribed);
      expect(admit(SynthesisRunCause.automatic), const GrantEverything());

      // The subscription ends: Play answers "nothing owned" and the user is free at once.
      advance(const Duration(days: 40));
      check(const PlayAnswerOk([]));
      expect(entitlement.tier, EntitlementTier.free);
      expect(admit(SynthesisRunCause.automatic), GrantCoveredThoughts(real));
    });

    test('early access stays unlimited long after the trial and never touches the allowance', () async {
      entitlement = const Entitlement(tier: EntitlementTier.earlyAccess, basis: EntitlementBasis.confirmed);
      endTrial();
      advance(const Duration(days: 365));
      policy.newThoughtsCommitted(now: real);
      expect(admit(SynthesisRunCause.userSynthesizeNow), const GrantEverything());
      await policy.flush();
      expect((await ledgerStore.read()).lastPassStartedAt, isNull);
    });
  });
}
