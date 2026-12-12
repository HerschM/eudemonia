import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_service.dart';
import 'package:eudaemonia/features/capture/application/waiting_for_app_reporter.dart';
import 'package:eudaemonia/features/capture/native_capture_channel.dart';
import 'package:eudaemonia/features/models/application/model_library_controller.dart';
import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'capture_test_doubles.dart';

// Round 8, answer r8-03 (user, 2026-12-12): notes are written only while the app's engine is alive, so
// the capture notification says when thoughts wait for the app. The number it adds to what sits in the
// native inboxes is what the open app will still process by itself; these tests pin that number.

class _Flag extends Notifier<bool> {
  @override
  bool build() => false;
  void set(bool value) => state = value;
}

final _speechReady = NotifierProvider<_Flag, bool>(_Flag.new);
final _writingReady = NotifierProvider<_Flag, bool>(_Flag.new);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('thoughtsAppWillProcess', () {
    test('adds the recordings to transcribe and the thoughts waiting for Synthesis', () {
      expect(
        thoughtsAppWillProcess(
          recordingsToTranscribe: 2,
          speechModelReady: true,
          thoughtsWaitingForSynthesis: 3,
          writingModelReady: true,
        ),
        5,
      );
    });

    test('counts no recording while no speech model is ready: the app cannot transcribe it', () {
      expect(
        thoughtsAppWillProcess(
          recordingsToTranscribe: 2,
          speechModelReady: false,
          thoughtsWaitingForSynthesis: 3,
          writingModelReady: true,
        ),
        3,
      );
    });

    test('counts no thought waiting for Synthesis while no writing model is ready', () {
      expect(
        thoughtsAppWillProcess(
          recordingsToTranscribe: 2,
          speechModelReady: true,
          thoughtsWaitingForSynthesis: 3,
          writingModelReady: false,
        ),
        2,
      );
    });

    test('is zero with neither model ready, and with nothing waiting', () {
      expect(
        thoughtsAppWillProcess(
          recordingsToTranscribe: 2,
          speechModelReady: false,
          thoughtsWaitingForSynthesis: 3,
          writingModelReady: false,
        ),
        0,
      );
      expect(
        thoughtsAppWillProcess(
          recordingsToTranscribe: 0,
          speechModelReady: true,
          thoughtsWaitingForSynthesis: 0,
          writingModelReady: true,
        ),
        0,
      );
    });
  });

  group('WaitingForAppReporter', () {
    late List<int> sent;
    late WaitingForAppReporter reporter;

    setUp(() {
      sent = [];
      reporter = WaitingForAppReporter((count) async => sent.add(count));
    });

    test('sends the first number, even zero: what native code stored from an earlier run may be false', () {
      reporter.report(0);
      expect(sent, [0]);
    });

    test('sends only a change', () {
      reporter
        ..report(2)
        ..report(2)
        ..report(3)
        ..report(3)
        ..report(0)
        ..report(0);
      expect(sent, [2, 3, 0]);
    });

    test('a number that went away and came back is sent again', () {
      reporter
        ..report(1)
        ..report(0)
        ..report(1);
      expect(sent, [1, 0, 1]);
    });

    test('a channel that throws does not throw, and the same number is tried again next time', () async {
      var failing = true;
      final calls = <int>[];
      reporter = WaitingForAppReporter((count) async {
        calls.add(count);
        if (failing) throw StateError('no native side');
      });

      expect(() => reporter.report(2), returnsNormally);
      await Future<void>.delayed(Duration.zero);
      failing = false;
      reporter.report(2);
      await Future<void>.delayed(Duration.zero);

      expect(calls, [2, 2]);
    });

    test('a call that throws at once, before it returns a future, does not throw either', () {
      reporter = WaitingForAppReporter((count) => throw StateError('no native side'));
      expect(() => reporter.report(1), returnsNormally);
    });
  });

  group('the channel call', () {
    test('a missing native side (tests, macOS) is ignored', () async {
      // No handler is registered on this channel: invokeMethod throws MissingPluginException.
      await expectLater(NativeCaptureChannel().setWaitingForAppCount(3), completes);
      expect(await NativeCaptureChannel().waitedWithoutApp(), 0);
    });
  });

  group('what the open app will still process, read from the app', () {
    late NotesRepository notes;
    late FakeNativeCaptureChannel channel;
    late ProviderContainer container;

    setUp(() {
      // The notes repository tells the app a thought was saved through the revision counter, as in the app.
      notes = NotesRepository(onChanged: () => container.read(notesRevisionProvider.notifier).bump());
      channel = FakeNativeCaptureChannel();
      container = ProviderContainer(overrides: [
        notesRepositoryProvider.overrideWithValue(notes),
        nativeCaptureChannelProvider.overrideWithValue(channel),
        speechModelReadyProvider.overrideWith((ref) => ref.watch(_speechReady)),
        activeSynthesisProfileProvider.overrideWith((ref) => ref.watch(_writingReady) ? ModelCatalogue.qwen3_4b.profile! : null),
      ]);
      addTearDown(container.dispose);
    });

    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    Future<void> save(ThoughtState state, {String? failureReason, String text = 'A thought.'}) =>
        notes.saveNote(Note(correctedText: text, rawText: text, state: state, failureReason: failureReason));

    /// The number is watched, as it is by the reporter; nobody else holds it.
    void watchNumber() => container.listen<int?>(thoughtsAppWillProcessProvider, (_, _) {});

    test('is not known until the thoughts waiting for Synthesis have been counted', () async {
      watchNumber();
      expect(container.read(thoughtsAppWillProcessProvider), isNull);
      await settle();
      expect(container.read(thoughtsAppWillProcessProvider), 0);
    });

    test('adds the queue of recordings and the thoughts waiting, each only while its model is ready', () async {
      watchNumber();
      await save(ThoughtState.processed);
      await save(ThoughtState.processed, text: 'Another.');
      container.read(pendingQueueCountProvider.notifier).setCount(3);
      await settle();
      expect(container.read(thoughtsAppWillProcessProvider), 0, reason: 'no model is ready');

      container.read(_speechReady.notifier).set(true);
      expect(container.read(thoughtsAppWillProcessProvider), 3);

      container.read(_writingReady.notifier).set(true);
      expect(container.read(thoughtsAppWillProcessProvider), 5);

      container.read(_speechReady.notifier).set(false);
      expect(container.read(thoughtsAppWillProcessProvider), 2);
    });

    test('never counts a failed recording or a failed thought', () async {
      watchNumber();
      await save(ThoughtState.processed);
      await save(ThoughtState.failed, failureReason: 'Error processing voice recording.', text: 'Failed to transcribe.');
      await save(ThoughtState.processed, failureReason: synthesisFailureReply, text: 'Could not be written.');
      await save(ThoughtState.processed, failureReason: synthesisFailureStopped, text: 'Stopped on.');
      container.read(failedQueueCountProvider.notifier).setCount(4);
      container.read(_speechReady.notifier).set(true);
      container.read(_writingReady.notifier).set(true);
      await settle();

      expect(container.read(thoughtsAppWillProcessProvider), 1, reason: 'only the thought that waits');
    });

    test('reads the numbers to native code once, and then only what changes', () async {
      container.read(waitingForAppReporterProvider);
      await settle();
      expect(channel.waitingCountsReported, [0], reason: 'what an earlier run stored is corrected at once');

      container.read(_speechReady.notifier).set(true);
      container.read(pendingQueueCountProvider.notifier).setCount(2);
      await settle();
      container.read(pendingQueueCountProvider.notifier).setCount(2);
      container.read(failedQueueCountProvider.notifier).setCount(1);
      await settle();
      expect(channel.waitingCountsReported, [0, 2]);

      container.read(pendingQueueCountProvider.notifier).setCount(1);
      await settle();
      expect(channel.waitingCountsReported, [0, 2, 1]);
    });

    test('counts a thought that arrives in the database', () async {
      container.read(_writingReady.notifier).set(true);
      container.read(waitingForAppReporterProvider);
      await settle();
      expect(channel.waitingCountsReported, [0]);

      await save(ThoughtState.processed);
      await settle();
      expect(channel.waitingCountsReported, [0, 1]);
    });

    test('a channel that throws does not stop the app', () async {
      final throwing = ProviderContainer(overrides: [
        notesRepositoryProvider.overrideWithValue(notes),
        nativeCaptureChannelProvider.overrideWithValue(_ThrowingChannel()),
        speechModelReadyProvider.overrideWithValue(true),
        activeSynthesisProfileProvider.overrideWithValue(null),
      ]);
      addTearDown(throwing.dispose);

      throwing.read(waitingForAppReporterProvider);
      await settle();
      throwing.read(pendingQueueCountProvider.notifier).setCount(1);
      await settle();
      // Reaching here without an unhandled error is the assertion; the test fails on an uncaught one.
      expect(throwing.read(thoughtsAppWillProcessProvider), 1);
    });
  });
}

class _ThrowingChannel extends FakeNativeCaptureChannel {
  @override
  Future<void> setWaitingForAppCount(int count) => throw StateError('no native side');
}
