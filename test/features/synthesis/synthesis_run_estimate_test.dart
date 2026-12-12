import 'package:eudaemonia/features/models/application/model_library_controller.dart';
import 'package:eudaemonia/features/synthesis/application/app_foreground.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_run_estimate.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_run_history.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _profile = SynthesisModelProfile.qwen3_4b;
final _start = DateTime(2026, 12, 12, 9);

SynthesisRunRecord _record(int seconds, {int words = 100, bool foreground = true, String? model}) => SynthesisRunRecord(
      modelFile: model ?? _profile.modelFileName,
      words: words,
      thoughts: 4,
      notes: 2,
      seconds: seconds,
      foreground: foreground,
      at: _start,
    );

/// An estimate that only says the typical time: fewer than ten runs back it.
SynthesisEstimate _typical(int seconds) => (typicalSeconds: seconds, lowSeconds: null, highSeconds: null);

SynthesisProgress _progress(
  SynthesisStep step, {
  int words = 100,
  int index = 0,
  int total = 0,
  String? modelFile,
}) =>
    SynthesisProgress(
      step: step,
      words: words,
      modelFile: modelFile ?? _profile.modelFileName,
      startedAt: _start,
      index: index,
      total: total,
    );

/// The app in the foreground until a test says otherwise, without a lifecycle binding.
class _Foreground extends AppForegroundNotifier {
  @override
  bool build() => true;

  void set(bool value) => state = value;
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  late InMemorySynthesisRunHistoryStore store;
  setUp(() {
    store = InMemorySynthesisRunHistoryStore();
  });

  ProviderContainer app() {
    final container = ProviderContainer(overrides: [
      synthesisRunHistoryStoreProvider.overrideWithValue(store),
      // The estimate follows the model of the run: it never asks which model is chosen now.
      activeSynthesisProfileProvider.overrideWith((ref) => throw StateError('the active profile was asked')),
      appForegroundProvider.overrideWith(_Foreground.new),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  Future<SynthesisEstimate?> estimate(ProviderContainer c) => c.read(synthesisEstimateProvider.future);

  group('the estimate of the run in progress', () {
    test('is null when no run works, however much history there is', () async {
      for (final s in [60, 70, 80]) {
        await store.append(_record(s));
      }

      expect(await estimate(app()), isNull);
    });

    test('is the range of the earlier runs of the same size when a run works and the phone has enough of them',
        () async {
      for (final s in [60, 70, 80]) {
        await store.append(_record(s));
      }
      final c = app();

      c.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.preparing));

      expect(await estimate(c), _typical(70));
    });

    test('scales to the words of the run in progress when no earlier run was of that size', () async {
      for (final s in [60, 70, 80]) {
        await store.append(_record(s));
      }
      final c = app();

      // Rates 0.6, 0.7, 0.8 seconds a word: the median is 0.7; times 1000 words.
      c.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.preparing, words: 1000));

      expect(await estimate(c), _typical(700));
    });

    test('gives the range as well once ten earlier runs of the size back it', () async {
      for (var i = 1; i <= 10; i++) {
        await store.append(_record(i * 10));
      }
      final c = app();

      c.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.preparing));

      // 10 to 100 seconds: the median is 55, the 10th percentile 19, the 90th 91.
      expect(await estimate(c), (typicalSeconds: 55, lowSeconds: 19, highSeconds: 91));
    });

    test('is null with fewer than 3 earlier runs of the model: the app says nothing rather than guess', () async {
      await store.append(_record(60));
      await store.append(_record(70));
      await store.append(_record(500, model: 'another-model.gguf'));
      final c = app();

      c.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.preparing));

      expect(await estimate(c), isNull);
    });

    test('uses the model of the run: the model chosen now is never asked', () async {
      for (final s in [60, 70, 80]) {
        await store.append(_record(s));
      }
      for (final s in [300, 320, 340]) {
        await store.append(_record(s, model: 'qwen3-1.7b.gguf'));
      }
      final c = app();

      c.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.preparing));
      expect(await estimate(c), _typical(70));

      c.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.preparing, modelFile: 'qwen3-1.7b.gguf'));
      expect(await estimate(c), _typical(320));
    });

    test('is null when the run has no earlier run of its model', () async {
      for (final s in [60, 70, 80]) {
        await store.append(_record(s));
      }
      final c = app();

      c.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.preparing, modelFile: 'another.gguf'));

      expect(await estimate(c), isNull);
    });

    test('is null again when the run ends', () async {
      for (final s in [60, 70, 80]) {
        await store.append(_record(s));
      }
      final c = app();
      c.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.preparing));
      expect(await estimate(c), isNotNull);

      c.read(synthesisProgressProvider.notifier).set(null);

      expect(await estimate(c), isNull);
    });

    test('follows the app to and from the background, as the runs of each place differ', () async {
      for (final s in [60, 70, 80]) {
        await store.append(_record(s));
      }
      for (final s in [120, 140, 160]) {
        await store.append(_record(s, foreground: false));
      }
      final c = app();
      c.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.sorting));
      expect(await estimate(c), _typical(70));

      (c.read(appForegroundProvider.notifier) as _Foreground).set(false);
      expect(await estimate(c), _typical(140));

      (c.read(appForegroundProvider.notifier) as _Foreground).set(true);
      expect(await estimate(c), _typical(70));
    });

    test('is not worked out again at a step that changes nothing it depends on', () async {
      for (final s in [60, 70, 80]) {
        await store.append(_record(s));
      }
      final c = app();
      var changes = 0;
      c.listen(synthesisEstimateProvider, (_, _) => changes++);

      c.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.preparing));
      await estimate(c);
      final afterStart = changes;
      expect(afterStart, greaterThan(0));

      for (final step in [
        _progress(SynthesisStep.sorting),
        _progress(SynthesisStep.writing, index: 1, total: 2),
        _progress(SynthesisStep.writing, index: 2, total: 2),
      ]) {
        c.read(synthesisProgressProvider.notifier).set(step);
        await estimate(c);
      }

      expect(changes, afterStart);
    });

    test('is worked out again for the words the write turns will read, once the run knows them', () async {
      for (final s in [60, 70, 80]) {
        await store.append(_record(s));
      }
      final c = app();
      c.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.sorting, words: 100));
      expect(await estimate(c), _typical(70));

      // The notes turn out to read 1000 words: the same earlier runs, scaled by their rate.
      c.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.writing, words: 1000, index: 1, total: 1));

      expect(await estimate(c), _typical(700));
    });

    test('changes when a run is recorded: the next run is estimated from it too', () async {
      for (final s in [60, 70, 80]) {
        await store.append(_record(s));
      }
      final c = app();
      c.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.preparing));
      expect(await estimate(c), _typical(70));

      await c.read(synthesisRunHistoryProvider.notifier).record(_record(200));

      // 60, 70, 80, 200: the median is halfway between 70 and 80.
      expect(await estimate(c), _typical(75));
      expect((await store.read()), hasLength(4));
    });

    test('a listener is told when a run is recorded', () async {
      for (final s in [60, 70, 80]) {
        await store.append(_record(s));
      }
      final c = app();
      c.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.preparing));
      SynthesisEstimate? latest;
      c.listen(synthesisEstimateProvider, (_, next) => latest = next.value, fireImmediately: true);
      await estimate(c);
      expect(latest, _typical(70));

      await c.read(synthesisRunHistoryProvider.notifier).record(_record(200));
      await estimate(c);

      expect(latest, _typical(75));
    });

    test('first appears once the third run is recorded', () async {
      await store.append(_record(60));
      await store.append(_record(70));
      final c = app();
      c.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.preparing));
      expect(await estimate(c), isNull);

      await c.read(synthesisRunHistoryProvider.notifier).record(_record(80));

      expect(await estimate(c), _typical(70));
    });
  });

  group('the foreground of the app', () {
    test('is true only while the app is resumed, and follows every change of the lifecycle', () {
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(appForegroundProvider), isTrue);

      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(c.read(appForegroundProvider), isFalse);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(c.read(appForegroundProvider), isFalse);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(c.read(appForegroundProvider), isTrue);
    });

    test('starts false when the app is not resumed when it is first asked', () {
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      final c = ProviderContainer();
      addTearDown(c.dispose);

      expect(c.read(appForegroundProvider), isFalse);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });

    test('stops listening to the lifecycle once its container is disposed', () {
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final c = ProviderContainer();
      c.read(appForegroundProvider);
      c.dispose();

      expect(() => binding.handleAppLifecycleStateChanged(AppLifecycleState.paused), returnsNormally);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
  });
}
