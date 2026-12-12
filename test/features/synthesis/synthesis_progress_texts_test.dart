import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_run_history.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_progress_texts.dart';

SynthesisProgress _progress(SynthesisStep step, {int thoughts = 0, int index = 0, int total = 0}) => SynthesisProgress(
      step: step,
      words: 100,
      modelFile: 'model.gguf',
      startedAt: DateTime(2026, 12, 12, 9),
      thoughts: thoughts,
      index: index,
      total: total,
    );

SynthesisEstimate _typical(int seconds) => (typicalSeconds: seconds, lowSeconds: null, highSeconds: null);

SynthesisEstimate _range(int typical, int low, int high) => (typicalSeconds: typical, lowSeconds: low, highSeconds: high);

void main() {
  // Round 8, decision 12: "exact steps (Sorting 5 thoughts, Writing note 2 of 3) plus a rough range
  // learned from the phone's own earlier runs ("usually about 2 minutes")".
  group('describeSynthesisStep', () {
    test('preparing names the model getting ready', () {
      expect(describeSynthesisStep(_progress(SynthesisStep.preparing)), 'Getting the writing model ready');
    });

    test('sorting counts the thoughts, singular and plural', () {
      expect(describeSynthesisStep(_progress(SynthesisStep.sorting, thoughts: 1)), 'Sorting 1 thought');
      expect(describeSynthesisStep(_progress(SynthesisStep.sorting, thoughts: 5)), 'Sorting 5 thoughts');
      expect(describeSynthesisStep(_progress(SynthesisStep.sorting, thoughts: 12)), 'Sorting 12 thoughts');
    });

    test('writing says which note of how many; one note is just your note', () {
      expect(describeSynthesisStep(_progress(SynthesisStep.writing, index: 1, total: 1)), 'Writing your note');
      expect(describeSynthesisStep(_progress(SynthesisStep.writing, index: 2, total: 3)), 'Writing note 2 of 3');
      expect(describeSynthesisStep(_progress(SynthesisStep.writing, index: 1, total: 2)), 'Writing note 1 of 2');
      expect(describeSynthesisStep(_progress(SynthesisStep.writing, index: 10, total: 12)), 'Writing note 10 of 12');
    });

    test('rewriting says which note of how many; one note is just your note', () {
      expect(describeSynthesisStep(_progress(SynthesisStep.rewriting, index: 1, total: 1)), 'Rewriting your note');
      expect(describeSynthesisStep(_progress(SynthesisStep.rewriting, index: 1, total: 2)), 'Rewriting note 1 of 2');
      expect(describeSynthesisStep(_progress(SynthesisStep.rewriting, index: 3, total: 3)), 'Rewriting note 3 of 3');
    });

    // Round 8, answer r8-07 of the user (2026-12-12): the app reads its instruction texts once right
    // after the writing model is set up. One text for every start; the time so far is the run line's.
    test('reading the instructions says so, whichever of the texts it is on and while the model loads', () {
      const text = 'Reading the instructions for the first time';
      expect(describeSynthesisStep(_progress(SynthesisStep.readingInstructions)), text);
      expect(describeSynthesisStep(_progress(SynthesisStep.readingInstructions, index: 1, total: 9)), text);
      expect(describeSynthesisStep(_progress(SynthesisStep.readingInstructions, index: 9, total: 9)), text);
    });

    test('a count that is not set never reads as "note 0 of 0"', () {
      expect(describeSynthesisStep(_progress(SynthesisStep.writing)), 'Writing your note');
      expect(describeSynthesisStep(_progress(SynthesisStep.rewriting)), 'Rewriting your note');
    });
  });

  group('describeElapsed', () {
    test('minutes are not padded, seconds have two digits', () {
      expect(describeElapsed(Duration.zero), '0:00 so far');
      expect(describeElapsed(const Duration(seconds: 7)), '0:07 so far');
      expect(describeElapsed(const Duration(seconds: 59)), '0:59 so far');
      expect(describeElapsed(const Duration(seconds: 60)), '1:00 so far');
      expect(describeElapsed(const Duration(seconds: 70)), '1:10 so far');
      expect(describeElapsed(const Duration(minutes: 12, seconds: 3)), '12:03 so far');
    });

    test('an hour is counted in minutes, never wrapped', () {
      expect(describeElapsed(const Duration(minutes: 75, seconds: 9)), '75:09 so far');
    });

    test('a part of a second is dropped, not rounded up', () {
      expect(describeElapsed(const Duration(milliseconds: 6999)), '0:06 so far');
      expect(describeElapsed(const Duration(minutes: 1, milliseconds: 59999)), '1:59 so far');
    });

    test('a negative time (the clock was set back) counts as zero', () {
      expect(describeElapsed(const Duration(seconds: -5)), '0:00 so far');
      expect(describeElapsed(const Duration(minutes: -3)), '0:00 so far');
    });
  });

  group('describeUsualTime', () {
    test('without a range it says "about" and the nearest minute', () {
      expect(describeUsualTime(_typical(120)), 'usually about 2 min');
      expect(describeUsualTime(_typical(300)), 'usually about 5 min');
      expect(describeUsualTime(_typical(3600)), 'usually about 60 min');
    });

    test('the rounding edges of the typical time: 44 s, 45 s, 89 s, 90 s', () {
      expect(describeUsualTime(_typical(44)), 'usually under a minute');
      expect(describeUsualTime(_typical(45)), 'usually about 1 min');
      expect(describeUsualTime(_typical(89)), 'usually about 1 min');
      expect(describeUsualTime(_typical(90)), 'usually about 2 min');
    });

    test('a very short typical time is under a minute, also the shortest possible', () {
      expect(describeUsualTime(_typical(1)), 'usually under a minute');
      expect(describeUsualTime(_typical(30)), 'usually under a minute');
    });

    test('a range whose ends round to different minutes names both', () {
      expect(describeUsualTime(_range(180, 120, 240)), 'usually 2 to 4 min');
      expect(describeUsualTime(_range(90, 61, 119)), 'usually 1 to 2 min');
      expect(describeUsualTime(_range(100, 54, 432)), 'usually 1 to 7 min');
    });

    test('never "about" together with a range: 61 to 119 s is "1 to 2", not "about 1 to 2"', () {
      expect(describeUsualTime(_range(90, 61, 119)), isNot(contains('about')));
    });

    test('a range whose ends round to the same minute is said as one minute', () {
      expect(describeUsualTime(_range(115, 100, 130)), 'usually about 2 min');
      expect(describeUsualTime(_range(125, 91, 149)), 'usually about 2 min');
    });

    test('a typical time under 45 s is under a minute also when the range stays in one minute', () {
      expect(describeUsualTime(_range(40, 30, 50)), 'usually under a minute');
    });

    test('a range that reaches past a minute wins over a short typical time, so the line stays true', () {
      expect(describeUsualTime(_range(40, 30, 200)), 'usually 1 to 3 min');
    });

    test('a range with one end missing is read as no range', () {
      expect(describeUsualTime((typicalSeconds: 120, lowSeconds: 100, highSeconds: null)), 'usually about 2 min');
      expect(describeUsualTime((typicalSeconds: 120, lowSeconds: null, highSeconds: 300)), 'usually about 2 min');
    });

    test('never seconds, never a countdown', () {
      for (final seconds in [1, 44, 45, 89, 90, 200, 432, 3000]) {
        final text = describeUsualTime(_range(seconds, 1, seconds * 2));
        expect(text, isNot(contains(' s')));
        expect(text, isNot(contains('left')));
        expect(text, isNot(contains('remaining')));
        expect(text, matches(RegExp(r'^usually (under a minute|about \d+ min|\d+ to \d+ min)$')));
      }
    });
  });
}
