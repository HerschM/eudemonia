/// Run planning of the synthesis lab's corpus runner (`tool/synthesis_lab/README.md` Section 3).
/// Pure Dart: no Flutter, no model.
library;

/// One synthesis run: when it starts (seconds after the session's first thought) and the thoughts
/// that arrive for the first time in it, in order.
class PlannedRun {
  final int atSeconds;
  final List<int> arrivals;

  const PlannedRun({required this.atSeconds, required this.arrivals});

  @override
  String toString() => 'PlannedRun(atSeconds: $atSeconds, arrivals: $arrivals)';
}

/// The runs the app's default triggers would start over [thoughts] (`n` = thought number, `at` =
/// seconds after the first thought, in time order).
///
/// After a thought at time `a`, with `next` the time of the following thought (none: never):
/// when at least [countThreshold] thoughts have arrived since the last run and `next` is later
/// than `a + settleSeconds`, a run starts at `a + settleSeconds`; otherwise, when any thought is
/// waiting and `next` is later than `a + quietSeconds`, a run starts at `a + quietSeconds`. A
/// thought arriving exactly at the start time does not let the run fire. Every thought is in
/// exactly one run.
List<PlannedRun> planRuns(
  List<({int n, int at})> thoughts, {
  int countThreshold = 3,
  int settleSeconds = 20,
  int quietSeconds = 900,
}) {
  final sorted = List.of(thoughts)..sort((a, b) => a.at != b.at ? a.at.compareTo(b.at) : a.n.compareTo(b.n));
  final runs = <PlannedRun>[];
  var fresh = <int>[];
  for (var i = 0; i < sorted.length; i++) {
    final a = sorted[i].at;
    fresh.add(sorted[i].n);
    final noNext = i + 1 >= sorted.length;
    final next = noNext ? 0 : sorted[i + 1].at;
    if (fresh.length >= countThreshold && (noNext || next > a + settleSeconds)) {
      runs.add(PlannedRun(atSeconds: a + settleSeconds, arrivals: fresh));
      fresh = [];
    } else if (noNext || next > a + quietSeconds) {
      runs.add(PlannedRun(atSeconds: a + quietSeconds, arrivals: fresh));
      fresh = [];
    }
  }
  return runs;
}

/// One run at the time of the last thought with all [thoughts]: everything is handed over at once.
List<PlannedRun> planOnce(List<({int n, int at})> thoughts) {
  if (thoughts.isEmpty) return const [];
  final sorted = List.of(thoughts)..sort((a, b) => a.at != b.at ? a.at.compareTo(b.at) : a.n.compareTo(b.n));
  return [PlannedRun(atSeconds: sorted.last.at, arrivals: [for (final t in sorted) t.n])];
}
