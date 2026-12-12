import 'dart:convert';
import 'dart:math';

import 'package:eudaemonia/features/synthesis/application/synthesis_run_history.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _model = 'qwen3-4b.gguf';
const _otherModel = 'qwen3-1.7b.gguf';

SynthesisRunRecord _record({
  String model = _model,
  int words = 100,
  int thoughts = 4,
  int notes = 2,
  int seconds = 60,
  bool foreground = true,
  DateTime? at,
}) =>
    SynthesisRunRecord(
      modelFile: model,
      words: words,
      thoughts: thoughts,
      notes: notes,
      seconds: seconds,
      foreground: foreground,
      at: at ?? DateTime(2026, 12, 12, 9),
    );

/// An estimate that only says the typical time: fewer than ten runs back it.
SynthesisEstimate _typical(int seconds) => (typicalSeconds: seconds, lowSeconds: null, highSeconds: null);

/// An estimate with its range.
SynthesisEstimate _usually(int typical, int low, int high) =>
    (typicalSeconds: typical, lowSeconds: low, highSeconds: high);

SynthesisEstimate? _estimate(
  List<SynthesisRunRecord> history, {
  String model = _model,
  int words = 100,
  bool foreground = true,
}) =>
    estimateRun(history: history, modelFile: model, words: words, foreground: foreground);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('SynthesisRunRecord', () {
    test('survives a JSON round trip, also through text', () {
      final record = _record(words: 312, thoughts: 7, notes: 3, seconds: 145, foreground: false);

      expect(SynthesisRunRecord.fromJson(record.toJson()), record);
      expect(
        SynthesisRunRecord.fromJson(jsonDecode(jsonEncode(record.toJson())) as Map<String, Object?>),
        record,
      );
    });

    test('has value equality', () {
      expect(_record(), _record());
      expect(_record().hashCode, _record().hashCode);
      expect(_record(seconds: 61), isNot(_record()));
      expect(_record(foreground: false), isNot(_record()));
      expect(_record(model: _otherModel), isNot(_record()));
    });

    test('ignores fields it does not know', () {
      final json = _record().toJson()..['addedByALaterVersion'] = {'x': 1};

      expect(SynthesisRunRecord.fromJson(json), _record());
    });

    test('refuses a field that is missing, of another type or not a count', () {
      for (final name in ['modelFile', 'words', 'thoughts', 'notes', 'seconds', 'foreground', 'at']) {
        expect(() => SynthesisRunRecord.fromJson(_record().toJson()..remove(name)), throwsFormatException,
            reason: 'missing $name');
      }
      expect(() => SynthesisRunRecord.fromJson(_record().toJson()..['seconds'] = '60'), throwsFormatException);
      expect(() => SynthesisRunRecord.fromJson(_record().toJson()..['seconds'] = 60.5), throwsFormatException);
      expect(() => SynthesisRunRecord.fromJson(_record().toJson()..['words'] = -1), throwsFormatException);
      expect(() => SynthesisRunRecord.fromJson(_record().toJson()..['modelFile'] = ''), throwsFormatException);
      expect(() => SynthesisRunRecord.fromJson(_record().toJson()..['foreground'] = 1), throwsFormatException);
    });
  });

  group('the history store', () {
    final stores = <String, SynthesisRunHistoryStore Function()>{
      'in memory': InMemorySynthesisRunHistoryStore.new,
      'in shared preferences': SharedPreferencesSynthesisRunHistoryStore.new,
    };

    for (final entry in stores.entries) {
      group(entry.key, () {
        test('is empty before the first run', () async {
          expect(await entry.value().read(), isEmpty);
        });

        test('reads what was appended, oldest first', () async {
          final store = entry.value();
          final a = _record(seconds: 10, at: DateTime(2026, 12, 1));
          final b = _record(seconds: 20, at: DateTime(2026, 12, 2));
          await store.append(a);
          await store.append(b);

          expect(await store.read(), [a, b]);
        });

        test('keeps the newest $maxSynthesisRunRecords records and drops the oldest', () async {
          final store = entry.value();
          for (var i = 1; i <= maxSynthesisRunRecords + 5; i++) {
            await store.append(_record(seconds: i));
          }

          final kept = await store.read();
          expect(kept, hasLength(30));
          expect(kept.first.seconds, 6);
          expect(kept.last.seconds, 35);
          expect([for (final r in kept) r.seconds], [for (var i = 6; i <= 35; i++) i]);
        });
      });
    }

    test('the shared preferences store keeps one JSON string under synthesis.runHistory, read again by a new store',
        () async {
      await SharedPreferencesSynthesisRunHistoryStore().append(_record(seconds: 77));

      final raw = (await SharedPreferences.getInstance()).getString('synthesis.runHistory');
      expect(raw, isNotNull);
      expect((jsonDecode(raw!) as List), hasLength(1));
      expect((await SharedPreferencesSynthesisRunHistoryStore().read()).single.seconds, 77);
    });

    test('content that is not JSON reads as empty and never throws; the next append starts again', () async {
      SharedPreferences.setMockInitialValues({'synthesis.runHistory': 'not json {{'});
      final store = SharedPreferencesSynthesisRunHistoryStore();

      expect(await store.read(), isEmpty);
      await store.append(_record(seconds: 5));
      expect((await store.read()).map((r) => r.seconds), [5]);
    });

    test('content of the wrong shape or type reads as empty and never throws', () async {
      for (final stored in <Object>['{"a": 1}', '"text"', '42', 'null', '', 7, true, ['x']]) {
        SharedPreferences.setMockInitialValues({'synthesis.runHistory': stored});
        expect(await SharedPreferencesSynthesisRunHistoryStore().read(), isEmpty, reason: '$stored');
      }
    });

    test('one entry that cannot be read is skipped; the others are kept', () async {
      final good = _record(seconds: 42);
      SharedPreferences.setMockInitialValues({
        'synthesis.runHistory': jsonEncode([
          good.toJson(),
          {'modelFile': _model, 'seconds': 'many'},
          'garbage',
          null,
          _record(seconds: 43).toJson(),
        ]),
      });

      expect((await SharedPreferencesSynthesisRunHistoryStore().read()).map((r) => r.seconds), [42, 43]);
    });

    test('records with fields a later version added are read and rewritten', () async {
      final json = _record(seconds: 88).toJson()..['addedByALaterVersion'] = [1, 2];
      SharedPreferences.setMockInitialValues({'synthesis.runHistory': jsonEncode([json])});
      final store = SharedPreferencesSynthesisRunHistoryStore();

      expect((await store.read()).single.seconds, 88);
      await store.append(_record(seconds: 99));
      expect((await store.read()).map((r) => r.seconds), [88, 99]);
    });

    test('more records than the cap in storage read as the newest ones', () async {
      SharedPreferences.setMockInitialValues({
        'synthesis.runHistory': jsonEncode([for (var i = 1; i <= 40; i++) _record(seconds: i).toJson()]),
      });

      final kept = await SharedPreferencesSynthesisRunHistoryStore().read();
      expect(kept, hasLength(30));
      expect(kept.first.seconds, 11);
    });
  });

  group('the history provider', () {
    test('reads the store once and shows a record as soon as it is recorded', () async {
      final store = InMemorySynthesisRunHistoryStore([_record(seconds: 1)]);
      final container = ProviderContainer(overrides: [synthesisRunHistoryStoreProvider.overrideWithValue(store)]);
      addTearDown(container.dispose);

      expect((await container.read(synthesisRunHistoryProvider.future)).map((r) => r.seconds), [1]);
      await container.read(synthesisRunHistoryProvider.notifier).record(_record(seconds: 2));

      expect((await container.read(synthesisRunHistoryProvider.future)).map((r) => r.seconds), [1, 2]);
      expect((await store.read()).map((r) => r.seconds), [1, 2]);
    });
  });

  group('estimateRun', () {
    test('says nothing with fewer than 3 runs of the model', () {
      expect(_estimate([]), isNull);
      expect(_estimate([_record(), _record()]), isNull);
    });

    test('ignores the runs of another model', () {
      final others = [for (var i = 0; i < 5; i++) _record(model: _otherModel, seconds: 30)];

      expect(_estimate([...others, _record(), _record()]), isNull);
      // 60, 70, 80: the median is 70.
      expect(_estimate([...others, _record(seconds: 60), _record(seconds: 70), _record(seconds: 80)]), _typical(70));
      expect(_estimate(others), isNull);
      expect(_estimate(others, model: _otherModel), _typical(30));
    });

    group('where the app was when the run started', () {
      final foreground = [for (final s in [60, 70, 80]) _record(seconds: s)];
      final background = [for (final s in [120, 140, 160]) _record(seconds: s, foreground: false)];

      test('only the runs of the same place count when there are at least 3 of them', () {
        expect(_estimate([...foreground, ...background]), _typical(70));
        expect(_estimate([...foreground, ...background], foreground: false), _typical(140));
        expect(_estimate([...background, ...foreground, _record(seconds: 5000, foreground: false)], foreground: true),
            _typical(70));
      });

      test('with fewer than 3 of the same place all the runs of the model count', () {
        final two = [_record(seconds: 60), _record(seconds: 80)];

        // 60, 80, 120, 140, 160: the median is the middle one.
        expect(_estimate([...two, ...background]), _typical(120));
      });

      test('with none of the same place and fewer than 3 of the model there is no estimate', () {
        expect(_estimate([_record(seconds: 60), _record(seconds: 70)], foreground: false), isNull);
        expect(_estimate([_record(seconds: 60, foreground: false), _record(seconds: 70)], foreground: false), isNull);
      });
    });

    group('runs of a similar size', () {
      // 60 words 50 s, 100 words 80 s, 150 words 110 s, and two that are far from 100 words.
      final history = [
        _record(words: 60, seconds: 50),
        _record(words: 100, seconds: 80),
        _record(words: 150, seconds: 110),
        _record(words: 400, seconds: 300),
        _record(words: 20, seconds: 20),
      ];

      test('give the median of their own seconds when there are at least 3', () {
        // Between 50 and 200 words: 50, 80, 110 seconds.
        expect(_estimate(history), _typical(80));
      });

      test('are those between half and twice the asked words, the bounds included', () {
        final edges = [
          _record(words: 50, seconds: 40),
          _record(words: 200, seconds: 160),
          _record(words: 100, seconds: 100),
          _record(words: 49, seconds: 5000),
          _record(words: 201, seconds: 5000),
        ];

        // 40, 100, 160.
        expect(_estimate(edges), _typical(100));
      });

      test('with an even number of them, the median is halfway between the two in the middle', () {
        final four = [for (final s in [50, 80, 90, 120]) _record(seconds: s)];

        expect(_estimate(four), _typical(85));
      });
    });

    group('runs of a size nobody has run', () {
      final history = [
        _record(words: 60, seconds: 50),
        _record(words: 100, seconds: 80),
        _record(words: 150, seconds: 110),
        _record(words: 400, seconds: 300),
        _record(words: 20, seconds: 20),
      ];

      test('scale the median rate of every run by the asked words', () {
        // 500 words: only the 400-word run is within 250 to 1000, so rates decide.
        // Rates: 0.8333, 0.8, 0.7333, 0.75, 1.0; sorted, the median is 0.8; times 500 words.
        expect(_estimate(history, words: 500), _typical(400));
      });

      test('two similar runs are not enough', () {
        final two = [
          _record(words: 100, seconds: 80),
          _record(words: 110, seconds: 90),
          _record(words: 1000, seconds: 900),
        ];

        // Rates 0.8, 0.8182, 0.9: the median is 0.8182; times 100 words.
        expect(_estimate(two, words: 100), _typical(82));
      });

      test('count a tiny run as 20 words, in the runs and in the asked size', () {
        // 5 words: only runs of 3 to 10 words are similar, here 2. Rates use at least 20 words:
        // 20/20 = 1.0, 30/20 = 1.5, 40/20 = 2.0, 90/30 = 3.0; the median is 1.75; times 20.
        final history = [
          _record(words: 4, seconds: 20),
          _record(words: 10, seconds: 30),
          _record(words: 15, seconds: 40),
          _record(words: 30, seconds: 90),
        ];

        expect(_estimate(history, words: 5), _typical(35));
        // 12 words: 2 similar runs (10 and 15 words) are not enough either; the floor is the same.
        expect(_estimate(history, words: 12), _typical(35));
      });

      test('asking for no words works and uses the floor of 20', () {
        final history = [for (final s in [20, 40, 60]) _record(words: 20, seconds: s)];

        // Rates 1, 2, 3: the median is 2; times 20.
        expect(_estimate(history, words: 0), _typical(40));
      });
    });

    group('one slow run among a few', () {
      test('the first run after an install (80, 85 and 432 s) cannot move the typical time', () {
        expect(_estimate([for (final s in [80, 85, 432]) _record(seconds: s)]), _typical(85));
        expect(_estimate([for (final s in [432, 80, 85]) _record(seconds: s)]), _typical(85));
      });

      test('among five it gives what a run as slow as its slowest neighbour would give', () {
        final neighbours = [60, 62, 64, 66];

        expect(_estimate([for (final s in [...neighbours, 6000]) _record(seconds: s)]), _typical(64));
        expect(_estimate([for (final s in [...neighbours, 66]) _record(seconds: s)]), _typical(64));
        // The same at the other end: a very quick run counts as no more than the quickest neighbour.
        expect(_estimate([for (final s in [...neighbours, 1]) _record(seconds: s)]), _typical(62));
        expect(_estimate([for (final s in [...neighbours, 60]) _record(seconds: s)]), _typical(62));
      });

      test('gives no range, so nothing leans towards it', () {
        final estimate = _estimate([for (final s in [60, 62, 64, 66, 6000]) _record(seconds: s)])!;

        expect(estimate.lowSeconds, isNull);
        expect(estimate.highSeconds, isNull);
      });
    });

    group('the range', () {
      List<SynthesisRunRecord> runs(int count, {int words = 100}) =>
          [for (var i = 1; i <= count; i++) _record(words: words, seconds: i * 10)];

      test('is absent below ten runs of the size and present from ten', () {
        for (final count in [3, 4, 5, 9]) {
          final estimate = _estimate(runs(count))!;
          expect(estimate.lowSeconds, isNull, reason: '$count runs');
          expect(estimate.highSeconds, isNull, reason: '$count runs');
        }

        // 10, 20, ..., 100: the median is 55, the 10th percentile 19 and the 90th 91.
        expect(_estimate(runs(10)), _usually(55, 19, 91));
        expect(_estimate(runs(11)), _usually(60, 20, 100));
      });

      test('holds four runs of five: the 10th to the 90th percentile of the earlier runs', () {
        final history = runs(11);

        // 11 runs of 10 to 110 seconds: the 10th percentile is the 2nd value (20), the 90th the 10th (100).
        final estimate = _estimate(history)!;
        expect((estimate.lowSeconds, estimate.highSeconds), (20, 100));
        final inside = history.where((r) => r.seconds >= estimate.lowSeconds! && r.seconds <= estimate.highSeconds!);
        expect(inside.length / history.length, greaterThanOrEqualTo(0.8), reason: 'at least four runs of five lie inside');
      });

      test('counts the runs of a similar size, not all the runs of the model', () {
        // 12 runs of the model, but only 5 within half to twice 100 words: the typical time is theirs, no range.
        final history = [...runs(5), for (var i = 0; i < 7; i++) _record(words: 5000, seconds: 900 + i)];

        expect(_estimate(history), _typical(30));
      });

      test('comes from the similar runs alone when there are ten of them', () {
        final history = [...runs(10), _record(words: 5000, seconds: 9999), _record(words: 5000, seconds: 9998)];

        expect(_estimate(history), _usually(55, 19, 91));
      });

      test('is made of the rates of all the runs of the model when none is of a similar size', () {
        // Ten runs of 100 words with 60 to 78 seconds; 1000 asked words are far from them.
        // Rates 0.60 to 0.78: the median is 0.69, the 10th percentile 0.618, the 90th 0.762; times 1000.
        final history = [for (var i = 0; i < 10; i++) _record(words: 100, seconds: 60 + 2 * i)];

        expect(_estimate(history, words: 1000), _usually(690, 618, 762));
        // With nine of them the range is gone and the typical time stays.
        expect(_estimate(history.take(9).toList(), words: 1000), _typical(680));
      });

      test('with one very slow run among ten, the range reaches towards it and the typical time does not', () {
        final history = [for (var i = 0; i < 9; i++) _record(seconds: 60 + i), _record(seconds: 6000)];

        // 60 to 68 and 6000: the median is halfway between 64 and 65 (65 rounded); the 10th percentile 60.9;
        // the 90th is a tenth of the way from 68 to 6000 (661).
        final estimate = _estimate(history)!;
        expect(estimate.typicalSeconds, 65);
        expect(estimate.lowSeconds, 61);
        expect(estimate.highSeconds, 661);
      });
    });

    test('the same runs give the same estimate whatever order they were recorded in', () {
      final history = [for (final s in [80, 60, 100, 70, 90]) _record(seconds: s)];

      expect(_estimate(history), _estimate(history.reversed.toList()));
      expect(_estimate(history), _typical(80));
    });

    test('rounds to whole seconds and never returns less than 1', () {
      expect(_estimate([for (final s in [0, 0, 0]) _record(seconds: s)]), _typical(1));
      // The median of 0, 1, 2 seconds is 1.
      expect(_estimate([for (final s in [0, 1, 2]) _record(seconds: s)]), _typical(1));
      // The median of 4 and 5 is 4.5, rounded to 5; the 10th percentile 0.9 to 1; the 90th 8.1 to 8.
      expect(_estimate([for (var s = 0; s < 10; s++) _record(seconds: s)]), _usually(5, 1, 8));
      expect(_estimate([for (var s = 0; s < 10; s++) _record(seconds: 0)]), _usually(1, 1, 1));
    });

    test('is ordered, whole and at least 1 for any history, any size asked and either place', () {
      final random = Random(2026);
      var withRange = 0;
      for (var round = 0; round < 600; round++) {
        // Half of the rounds have runs of one size (80 to 119 words, 100 asked), so that ten of them are
        // similar and a range appears; the others have runs of any size, tiny ones included.
        final clustered = random.nextBool();
        final count = random.nextInt(100);
        final history = [
          for (var i = 0; i < count; i++)
            _record(
              model: random.nextInt(4) == 0 ? _otherModel : _model,
              words: clustered
                  ? 80 + random.nextInt(40)
                  : random.nextInt(3) == 0
                      ? random.nextInt(25)
                      : random.nextInt(2000),
              seconds: random.nextInt(3) == 0 ? random.nextInt(5) : 1 + random.nextInt(900),
              foreground: random.nextBool(),
            ),
        ];
        final words = clustered ? 100 : random.nextInt(3000);
        final foreground = random.nextBool();

        final estimate = _estimate(history, words: words, foreground: foreground);

        final ofModel = history.where((r) => r.modelFile == _model).length;
        if (ofModel < 3) {
          expect(estimate, isNull, reason: 'round $round');
          continue;
        }
        expect(estimate, isNotNull, reason: 'round $round');
        expect(estimate!.typicalSeconds, greaterThanOrEqualTo(1), reason: 'round $round');
        expect(estimate.lowSeconds == null, estimate.highSeconds == null, reason: 'round $round: both or neither');
        if (estimate.lowSeconds != null) {
          withRange++;
          expect(estimate.lowSeconds, greaterThanOrEqualTo(1), reason: 'round $round');
          expect(estimate.lowSeconds, lessThanOrEqualTo(estimate.typicalSeconds), reason: 'round $round');
          expect(estimate.typicalSeconds, lessThanOrEqualTo(estimate.highSeconds!), reason: 'round $round');
          expect(ofModel, greaterThanOrEqualTo(10), reason: 'round $round: a range is backed by ten runs');
        }
      }
      expect(withRange, greaterThan(20), reason: 'the generated histories reach the range');
    });
  });
}
