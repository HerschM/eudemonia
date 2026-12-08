import 'allowance_policy.dart';

/// The state of the free trial and the free weekly Synthesis ("pass"). Immutable and pure: every
/// function takes the time it should judge by, from a clock that never goes backwards. It knows
/// nothing of payment; whether the user has paid is decided elsewhere.
///
/// Every interval is half-open: it holds at its start and is over exactly one length later.
class AllowanceLedger {
  AllowanceLedger({DateTime? firstUseAt, DateTime? lastPassStartedAt, DateTime? coveredUntil})
      : firstUseAt = firstUseAt?.toUtc(),
        lastPassStartedAt = lastPassStartedAt?.toUtc(),
        coveredUntil = coveredUntil?.toUtc();

  static final AllowanceLedger empty = AllowanceLedger();

  /// When the app was first used; the trial runs from here. Null until recorded.
  final DateTime? firstUseAt;

  /// When the latest free Synthesis started.
  final DateTime? lastPassStartedAt;

  /// Every thought captured up to this moment belongs to the latest free Synthesis.
  final DateTime? coveredUntil;

  /// Records first use, once.
  AllowanceLedger beginTrial(DateTime now) => firstUseAt != null
      ? this
      : AllowanceLedger(firstUseAt: now, lastPassStartedAt: lastPassStartedAt, coveredUntil: coveredUntil);

  /// Whether Synthesis is unlimited because of the trial. A ledger that has not recorded first use is
  /// in its trial: the trial starts at first use.
  bool inTrial(DateTime now) {
    final start = firstUseAt;
    return start == null || now.isBefore(start.add(AllowancePolicy.trial));
  }

  /// A free Synthesis was started and its window is not over: its covered thoughts may still be
  /// worked on, across several runs.
  bool passInProgress(DateTime now) {
    final start = lastPassStartedAt;
    return coveredUntil != null && start != null && now.isBefore(start.add(AllowancePolicy.window));
  }

  /// A free Synthesis may start now: none ever did, or the last one started a whole window ago.
  bool passAvailable(DateTime now) {
    final next = nextPassAt;
    return next == null || !now.isBefore(next);
  }

  /// When the next free Synthesis becomes available; null when none was ever started.
  DateTime? get nextPassAt => lastPassStartedAt?.add(AllowancePolicy.window);

  /// Starts a free Synthesis: everything captured up to [now] is covered by it.
  AllowanceLedger startPass(DateTime now) =>
      AllowanceLedger(firstUseAt: firstUseAt, lastPassStartedAt: now, coveredUntil: now);

  /// Whether a thought captured at [capturedAt] belongs to the latest free Synthesis. Says nothing
  /// of the window; see [passInProgress].
  bool covers(DateTime capturedAt) {
    final until = coveredUntil;
    return until != null && !capturedAt.isAfter(until);
  }

  @override
  bool operator ==(Object other) =>
      other is AllowanceLedger &&
      other.firstUseAt == firstUseAt &&
      other.lastPassStartedAt == lastPassStartedAt &&
      other.coveredUntil == coveredUntil;

  @override
  int get hashCode => Object.hash(firstUseAt, lastPassStartedAt, coveredUntil);

  @override
  String toString() => 'AllowanceLedger(firstUse: $firstUseAt, lastPass: $lastPassStartedAt, covered: $coveredUntil)';
}
