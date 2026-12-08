import '../../../core/time/high_water_clock.dart';
import '../../allowance/data/allowance_ledger_store.dart';
import '../../allowance/domain/allowance_ledger.dart';
import '../../entitlement/domain/entitlement.dart';
import '../../synthesis/application/synthesis_admission.dart';

/// The real [SynthesisAdmission]: joins what the user has paid for (entitlement) with the free trial
/// and the free weekly Synthesis (allowance). Only runs on new thoughts are limited.
///
///  1. Entitled (subscribed, lifetime, early access, also unverified within grace) or in the trial:
///     everything.
///  2. A free Synthesis in progress (started, window not over): the thoughts it covers.
///  3. A free Synthesis available: the thoughts captured so far. It is spent only when
///     [newThoughtsCommitted] says new thoughts were first committed to, so a run that finds nothing
///     to do costs nothing; from then on step 2 applies.
///  4. Otherwise rewrites only, with the time of the next free Synthesis.
///
/// A [SynthesisRunCause.userEdit] run never starts a free Synthesis: while one is available it gets
/// rewrites only. All time goes through the [HighWaterClock], so the user setting the phone's date
/// back changes nothing. The ledger lives in memory and is saved best-effort after each change.
class SynthesisAccessPolicy implements SynthesisAdmission {
  SynthesisAccessPolicy._(this._clock, this._store, this._entitlement, this._ledger);

  /// Loads the ledger and records first use (the start of the trial) if this is the first run.
  /// [entitlement] is read at every call, so an upgrade or a lapse takes effect at once.
  static Future<SynthesisAccessPolicy> open({
    required HighWaterClock clock,
    required AllowanceLedgerStore ledgerStore,
    required Entitlement Function() entitlement,
  }) async {
    var ledger = AllowanceLedger.empty;
    try {
      ledger = await ledgerStore.read();
    } catch (_) {
      // An unreadable ledger starts over, rather than leaving Synthesis unusable.
    }
    final policy = SynthesisAccessPolicy._(clock, ledgerStore, entitlement, ledger);
    if (ledger.firstUseAt == null) policy._update(ledger.beginTrial(clock.now()));
    return policy;
  }

  final HighWaterClock _clock;
  final AllowanceLedgerStore _store;
  final Entitlement Function() _entitlement;
  AllowanceLedger _ledger;
  Future<void> _pendingWrite = Future<void>.value();

  @override
  SynthesisGrant admit({required SynthesisRunCause cause, required DateTime now}) {
    final at = _clock.observe(now);
    if (_entitlement().isEntitled || _ledger.inTrial(at)) return const GrantEverything();
    if (_ledger.passInProgress(at)) return GrantCoveredThoughts(_ledger.coveredUntil!);
    if (cause != SynthesisRunCause.userEdit && _ledger.passAvailable(at)) return GrantCoveredThoughts(at);
    final next = _ledger.nextPassAt;
    return GrantRewritesOnly(next != null && next.isAfter(at) ? next : at);
  }

  @override
  void newThoughtsCommitted({required DateTime now}) {
    final at = _clock.observe(now);
    if (_entitlement().isEntitled || _ledger.inTrial(at)) return;
    if (_ledger.passInProgress(at) || !_ledger.passAvailable(at)) return;
    _update(_ledger.startPass(at));
  }

  /// Completes when every save started so far has finished (for tests and orderly shutdown).
  Future<void> flush() => _pendingWrite;

  void _update(AllowanceLedger ledger) {
    _ledger = ledger;
    _pendingWrite = _pendingWrite.then((_) => _store.write(ledger)).catchError((Object _) {});
  }
}
