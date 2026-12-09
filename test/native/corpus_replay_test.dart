import 'package:flutter_test/flutter_test.dart';

import 'support/corpus_replay.dart';

List<({int n, int at})> _thoughts(List<int> times) => [for (var i = 0; i < times.length; i++) (n: i + 1, at: times[i])];

void main() {
  group('planRuns (the runs the app would start)', () {
    test('three thoughts seconds apart then nothing: one run 20 seconds after the third', () {
      final runs = planRuns(_thoughts([0, 5, 12]));
      expect(runs, hasLength(1));
      expect(runs.single.arrivals, [1, 2, 3]);
      expect(runs.single.atSeconds, 12 + 20);
    });

    test('two thoughts then nothing: one run 900 seconds after the second', () {
      final runs = planRuns(_thoughts([0, 40]));
      expect(runs, hasLength(1));
      expect(runs.single.arrivals, [1, 2]);
      expect(runs.single.atSeconds, 40 + 900);
    });

    test('one thought then nothing: one run 900 seconds after it', () {
      final runs = planRuns(_thoughts([30]));
      expect(runs.single.arrivals, [1]);
      expect(runs.single.atSeconds, 930);
    });

    test('three quick thoughts and a fourth 30 seconds after the third: a run of three, then a run of one', () {
      final runs = planRuns(_thoughts([0, 5, 10, 40]));
      expect(runs, hasLength(2));
      expect(runs[0].arrivals, [1, 2, 3]);
      expect(runs[0].atSeconds, 10 + 20);
      expect(runs[1].arrivals, [4]);
      expect(runs[1].atSeconds, 40 + 900);
    });

    test('five thoughts 15 seconds apart: one run 20 seconds after the last', () {
      final runs = planRuns(_thoughts([0, 15, 30, 45, 60]));
      expect(runs, hasLength(1));
      expect(runs.single.arrivals, [1, 2, 3, 4, 5]);
      expect(runs.single.atSeconds, 60 + 20);
    });

    test('one thought, a 16-minute gap, three quick thoughts: a run of one, then a run of three', () {
      final runs = planRuns(_thoughts([0, 960, 965, 970]));
      expect(runs, hasLength(2));
      expect(runs[0].arrivals, [1]);
      expect(runs[0].atSeconds, 900);
      expect(runs[1].arrivals, [2, 3, 4]);
      expect(runs[1].atSeconds, 970 + 20);
    });

    test('a thought arriving exactly 20 seconds after the third does not let the run fire', () {
      final runs = planRuns(_thoughts([0, 5, 10, 30]));
      expect(runs, hasLength(1));
      expect(runs.single.arrivals, [1, 2, 3, 4]);
      expect(runs.single.atSeconds, 30 + 20);
    });

    test('a thought arriving one second after the settle time does not wait for it', () {
      final runs = planRuns(_thoughts([0, 5, 10, 31]));
      expect(runs.map((r) => r.arrivals), [
        [1, 2, 3],
        [4],
      ]);
      expect(runs.first.atSeconds, 30);
    });

    test('a thought arriving exactly 900 seconds after the second does not let the quiet run fire', () {
      final runs = planRuns(_thoughts([0, 10, 910]));
      expect(runs, hasLength(1));
      expect(runs.single.arrivals, [1, 2, 3]);
      expect(runs.single.atSeconds, 910 + 20);
    });

    test('a pause shorter than the quiet time keeps two thoughts waiting for the next one', () {
      final runs = planRuns(_thoughts([0, 10, 400, 405]));
      expect(runs, hasLength(1));
      expect(runs.single.arrivals, [1, 2, 3, 4]);
      expect(runs.single.atSeconds, 405 + 20);
    });

    test('every thought appears in exactly one run, in order, and runs never start before their last arrival', () {
      final thoughts = _thoughts([0, 4, 9, 40, 44, 600, 1700, 1702, 1703, 1704, 1730, 1800, 4000]);
      final runs = planRuns(thoughts);
      final seen = [for (final r in runs) ...r.arrivals];
      expect(seen, [for (final t in thoughts) t.n]);
      final at = {for (final t in thoughts) t.n: t.at};
      for (final r in runs) {
        expect(r.arrivals, isNotEmpty);
        expect(r.atSeconds, greaterThan(at[r.arrivals.last]!));
      }
      for (var i = 1; i < runs.length; i++) {
        expect(runs[i].atSeconds, greaterThan(runs[i - 1].atSeconds));
      }
    });

    test('empty input gives no runs', () {
      expect(planRuns(const []), isEmpty);
    });

    test('the thresholds can be changed', () {
      final runs = planRuns(_thoughts([0, 5]), countThreshold: 2, settleSeconds: 10, quietSeconds: 60);
      expect(runs.single.arrivals, [1, 2]);
      expect(runs.single.atSeconds, 15);
      final quiet = planRuns(_thoughts([0]), countThreshold: 2, quietSeconds: 60);
      expect(quiet.single.atSeconds, 60);
    });
  });

  group('planOnce (all thoughts in one run)', () {
    test('one run at the time of the last thought with every thought', () {
      final runs = planOnce(_thoughts([0, 5, 700, 3000]));
      expect(runs, hasLength(1));
      expect(runs.single.arrivals, [1, 2, 3, 4]);
      expect(runs.single.atSeconds, 3000);
    });

    test('empty input gives no runs', () {
      expect(planOnce(const []), isEmpty);
    });
  });
}
