import 'high_water_store.dart';

/// A "now" that never goes backwards. Anything that gates on elapsed time (a trial, a weekly
/// allowance, an offline grace period) must not be reset by the user setting the phone's date back,
/// so the highest time ever seen is kept (in memory and, by the store, between runs) and returned
/// whenever the real clock reads less. Every time handed out is UTC.
///
/// Open it once with [open]; the stored high-water mark is read there, so [now] and [observe]
/// stay synchronous. Saving is best-effort: a store that fails never stops the clock.
class HighWaterClock {
  HighWaterClock._(this._real, this._store, this._persistGranularity, DateTime? highest)
      : _highest = highest,
        _persisted = highest;

  /// [persistGranularity] spares the store a write on every call while the real clock runs:
  /// the mark is written only once it is that far past the last written one. A user who sets the
  /// clock back within that span right after a restart gains at most that span.
  static Future<HighWaterClock> open({
    required DateTime Function() clock,
    required HighWaterStore store,
    Duration persistGranularity = const Duration(minutes: 1),
  }) async {
    DateTime? stored;
    try {
      stored = (await store.read())?.toUtc();
    } catch (_) {
      stored = null;
    }
    return HighWaterClock._(clock, store, persistGranularity, stored);
  }

  final DateTime Function() _real;
  final HighWaterStore _store;
  final Duration _persistGranularity;
  DateTime? _highest;
  DateTime? _persisted;
  Future<void> _pendingWrite = Future<void>.value();

  /// The later of the real clock and the highest time seen so far.
  DateTime now() => _advanceTo(_real().toUtc());

  /// Takes a reading the caller already made and returns the later of it, the real clock and the
  /// highest time seen, so a caller that passes its own "now" still cannot step backwards.
  DateTime observe(DateTime reading) {
    final utc = reading.toUtc();
    final real = _real().toUtc();
    return _advanceTo(utc.isAfter(real) ? utc : real);
  }

  /// Completes when every write started so far has finished (for tests and orderly shutdown).
  Future<void> flush() => _pendingWrite;

  DateTime _advanceTo(DateTime candidate) {
    final highest = _highest;
    if (highest != null && !candidate.isAfter(highest)) return highest;
    _highest = candidate;
    final persisted = _persisted;
    if (persisted == null || !candidate.isBefore(persisted.add(_persistGranularity))) {
      _persisted = candidate;
      _pendingWrite = _pendingWrite.then((_) => _store.write(candidate)).catchError((Object _) {});
    }
    return candidate;
  }
}
