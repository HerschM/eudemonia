import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_item.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_service.dart';
import 'package:eudaemonia/features/ai_processing/model_lifecycle_manager.dart';
import 'package:eudaemonia/features/capture/capture_inbox_ingestor.dart';
import 'package:eudaemonia/features/capture/capture_status_request.dart';
import 'package:eudaemonia/features/capture/native_capture_channel.dart';
import 'package:eudaemonia/features/capture/presentation/capture_screen.dart';
import 'package:eudaemonia/features/capture/presentation/capture_view_filter.dart';
import 'package:eudaemonia/features/home/presentation/edit_commit_frame.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/settings/background_permission_service.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';

import '../settings/fake_permission_gateway.dart';
import 'capture_test_doubles.dart';
import 'capture_view_test_helpers.dart';

// Round 8, decisions 2 and 4 (the user's review of 2026-12-12: "show this thought from the first failure
// itself of synthesis in the failure folder on capture screen. right now it stays in processed screen";
// "there should not be a persistent error message always which cannot be dismissed"): a thought Synthesis
// could not write is under Failed in Capture, says what happened and can be tried again from its card.
class _NoQueueItems extends QueueItemsNotifier {
  @override
  List<AudioQueueItem> build() => const [];
}

/// Counts the manual runs it is asked for and ends them at once.
class _CountingRunner implements SynthesisRunner {
  final List<bool> runs = [];
  SynthesisRunResult answer = SynthesisRunResult.completed;

  /// What the thoughts looked like when the run was asked for: the retry comes first.
  Future<void> Function()? whenAsked;

  @override
  Future<SynthesisRunResult> run({required bool manual}) async {
    runs.add(manual);
    await whenAsked?.call();
    return answer;
  }

  @override
  bool get isRunning => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

Note _thought(String text, {String? reason, int minutesAgo = 1, bool read = true}) => Note(
      correctedText: text,
      rawText: text,
      createdAt: DateTime.now().subtract(Duration(minutes: minutesAgo)),
      failureReason: reason,
      isRead: read,
    );

void main() {
  const channel = MethodChannel('org.hashilabs.eudaemonia/hardware_buttons');
  late ProviderContainer container;
  late _CountingRunner runner;

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  Future<List<Note>> store(WidgetTester tester, List<Note> notes) async {
    final repo = container.read(notesRepositoryProvider);
    await tester.runAsync(() async {
      for (final n in notes) {
        await repo.saveNote(n);
      }
    });
    return (await tester.runAsync(repo.getAllNotes))!;
  }

  Future<void> pumpCapture(
    WidgetTester tester,
    List<Note> notes, {
    CaptureStatusFilter? requestBefore,
    double width = 360,
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    runner = _CountingRunner();
    container = ProviderContainer(overrides: [
      notesRepositoryProvider.overrideWith(
        (ref) => NotesRepository(onChanged: () => ref.read(notesRevisionProvider.notifier).bump()),
      ),
      runtimePermissionGatewayProvider.overrideWithValue(FakePermissionGateway()),
      nativeCaptureChannelProvider.overrideWithValue(FakeNativeCaptureChannel()),
      captureInboxIngestorProvider.overrideWithValue(FakeCaptureInboxIngestor()),
      modelLifecycleManagerProvider.overrideWithValue(RecordingModelLifecycleManager()),
      queueItemsProvider.overrideWith(_NoQueueItems.new),
      synthesisRepositoryProvider.overrideWith(() => SynthesisRepository(const [])),
      synthesisRunnerProvider.overrideWithValue(runner),
    ]);
    addTearDown(container.dispose);
    await store(tester, notes);
    if (requestBefore != null) container.read(captureStatusRequestProvider.notifier).request(requestBefore);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      // Save / Cancel of an edit are the shell's bar; the screen is hosted with it.
      child: const MaterialApp(home: EditCommitFrame(child: CaptureScreen())),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  String title(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('capture_view_title'))).data!;

  String count(WidgetTester tester, String row) => tester.widget<Text>(find.byKey(Key('${row}_count'))).data!;

  Future<Note> byText(WidgetTester tester, String text) async =>
      (await tester.runAsync(() async => (await container.read(notesRepositoryProvider).getAllNotes()).firstWhere((n) => n.rawText == text)))!;

  group('where a thought Synthesis could not write is listed', () {
    testWidgets('under Failed from its first failure, with what happened and Try again; not under Captured', (tester) async {
      await pumpCapture(tester, [
        _thought('Waiting thought.', minutesAgo: 1),
        _thought('Reply thought.', reason: synthesisFailureReply, minutesAgo: 2),
        _thought('Stopped thought.', reason: synthesisFailureStopped, minutesAgo: 3),
      ]);
      final reply = await byText(tester, 'Reply thought.');
      final stopped = await byText(tester, 'Stopped thought.');

      // Any status: all three are listed, the failed ones as failed.
      expect(find.text('Waiting thought.'), findsOneWidget);
      expect(find.text('Reply thought.'), findsOneWidget);
      expect(find.text('⚠️ Failed'), findsNWidgets(2));
      expect(find.byKey(Key('thought_synthesis_failure_${reply.id}')), findsOneWidget);
      expect(find.byKey(Key('thought_synthesis_failure_${stopped.id}')), findsOneWidget);
      expect(find.byKey(Key('thought_synthesis_retry_${reply.id}')), findsOneWidget);

      await pickCaptureView(tester, status: 'failed');
      expect(title(tester), 'Failed');
      expect(find.text('Reply thought.'), findsOneWidget);
      expect(find.text('Stopped thought.'), findsOneWidget);
      expect(find.text('Waiting thought.'), findsNothing);

      await pickCaptureView(tester, status: 'processed');
      expect(title(tester), 'Captured');
      expect(find.text('Waiting thought.'), findsOneWidget);
      expect(find.text('Reply thought.'), findsNothing);
      expect(find.text('Stopped thought.'), findsNothing);
      expect(find.byKey(Key('thought_synthesis_retry_${reply.id}')), findsNothing);
      await unmount(tester);
    });

    testWidgets('the counts in the view panel add up: Failed has them, Captured has not', (tester) async {
      await pumpCapture(tester, [
        _thought('Waiting thought.', minutesAgo: 1),
        _thought('Reply thought.', reason: synthesisFailureReply, minutesAgo: 2),
        _thought('Stopped thought.', reason: synthesisFailureStopped, minutesAgo: 3),
      ]);

      await tester.tap(find.byKey(const Key('capture_view_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(count(tester, 'capture_view_status_failed'), '2');
      expect(count(tester, 'capture_view_status_processed'), '1');
      expect(count(tester, 'capture_view_status_all'), '3');
      await unmount(tester);
    });

    testWidgets('a failed recording keeps its Retry beside it', (tester) async {
      await pumpCapture(tester, [
        _thought('Reply thought.', reason: synthesisFailureReply, minutesAgo: 2),
        Note(
          correctedText: '',
          state: ThoughtState.failed,
          failureReason: 'Model crashed.',
          isRead: true,
          createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
        ),
      ]);

      await pickCaptureView(tester, status: 'failed');
      expect(find.byKey(const Key('retry_button')), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('Try again on the card', () {
    testWidgets('makes the thought wait again, then asks for a manual run', (tester) async {
      await pumpCapture(tester, [_thought('Reply thought.', reason: synthesisFailureReply)]);
      final thought = await byText(tester, 'Reply thought.');
      Note? asked;
      // The run is asked for after the failure is cleared, so that it can take the thought.
      runner.whenAsked = () async => asked = await container.read(notesRepositoryProvider).getNoteById(thought.id);

      await tester.tap(find.byKey(Key('thought_synthesis_retry_${thought.id}')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(runner.runs, [true], reason: 'one manual run');
      expect(asked, isNotNull);
      expect(isWaitingForSynthesis(asked!), isTrue, reason: 'cleared before the run was asked for');
      final stored = (await tester.runAsync(() => container.read(notesRepositoryProvider).getNoteById(thought.id)))!;
      expect(stored.failureReason, isNull);
      expect(stored.synthesisAttempts, 0);
      // It is under Captured now, no longer under Failed.
      expect(find.text('⚠️ Failed'), findsNothing);
      expect(find.byKey(Key('thought_synthesis_failure_${thought.id}')), findsNothing);
      await unmount(tester);
    });

    testWidgets('a thought that fails again comes back under Failed (the card follows the stored thought)', (tester) async {
      await pumpCapture(tester, [_thought('Reply thought.', reason: synthesisFailureReply)]);
      final thought = await byText(tester, 'Reply thought.');
      runner.whenAsked = () async {
        final n = (await container.read(notesRepositoryProvider).getNoteById(thought.id))!;
        n.failureReason = synthesisFailureReply;
        await container.read(notesRepositoryProvider).saveNote(n);
      };

      await tester.tap(find.byKey(Key('thought_synthesis_retry_${thought.id}')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('⚠️ Failed'), findsOneWidget);
      expect(find.byKey(Key('thought_synthesis_failure_${thought.id}')), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('retries only that thought, and leaves the other failed ones as they are', (tester) async {
      await pumpCapture(tester, [
        _thought('One.', reason: synthesisFailureReply, minutesAgo: 1),
        _thought('Two.', reason: synthesisFailureStopped, minutesAgo: 2),
      ]);
      final one = await byText(tester, 'One.');
      final two = await byText(tester, 'Two.');

      await tester.tap(find.byKey(Key('thought_synthesis_retry_${one.id}')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final repo = container.read(notesRepositoryProvider);
      expect((await tester.runAsync(() => repo.getNoteById(one.id)))!.failureReason, isNull);
      expect((await tester.runAsync(() => repo.getNoteById(two.id)))!.failureReason, synthesisFailureStopped);
      expect(find.byKey(Key('thought_synthesis_retry_${two.id}')), findsOneWidget);
      await unmount(tester);
    });
  });

  group('editing a thought that could not be written', () {
    testWidgets('a new text makes it wait again: it leaves Failed for Captured', (tester) async {
      await pumpCapture(tester, [_thought('Reply thought.', reason: synthesisFailureReply)]);
      final thought = await byText(tester, 'Reply thought.');

      await tester.tap(find.text('Reply thought.'));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('inline_edit_textfield')), 'Reply thought, said clearly.');
      await tester.tap(find.byKey(const Key('edit_commit_save')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final stored = (await tester.runAsync(() => container.read(notesRepositoryProvider).getNoteById(thought.id)))!;
      expect(stored.failureReason, isNull);
      expect(find.text('⚠️ Failed'), findsNothing);
      expect(find.text('Reply thought, said clearly.'), findsOneWidget);
      expect(runner.runs, isEmpty, reason: 'editing starts no run');
      await unmount(tester);
    });
  });

  group('a request to show the Failed status (the View of a finished run)', () {
    testWidgets('opens Failed with every thought of it, whatever the Show choice was', (tester) async {
      await pumpCapture(tester, [
        _thought('Waiting thought.', minutesAgo: 1, read: false),
        _thought('Reply thought.', reason: synthesisFailureReply, minutesAgo: 2),
      ]);
      await pickCaptureView(tester, show: 'unread');
      expect(title(tester), 'Unread');
      expect(find.text('Reply thought.'), findsNothing);

      container.read(captureStatusRequestProvider.notifier).request(CaptureStatusFilter.failed);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(title(tester), 'Failed');
      expect(find.text('Reply thought.'), findsOneWidget);
      expect(find.text('Waiting thought.'), findsNothing);
      expect(container.read(captureStatusRequestProvider), isNull, reason: 'consumed');
      await unmount(tester);
    });

    testWidgets('one made before the screen existed is applied when it appears', (tester) async {
      await pumpCapture(
        tester,
        [
          _thought('Waiting thought.', minutesAgo: 1),
          _thought('Reply thought.', reason: synthesisFailureReply, minutesAgo: 2),
        ],
        requestBefore: CaptureStatusFilter.failed,
      );

      expect(title(tester), 'Failed');
      expect(find.text('Reply thought.'), findsOneWidget);
      expect(find.text('Waiting thought.'), findsNothing);
      expect(container.read(captureStatusRequestProvider), isNull);
      await unmount(tester);
    });

    testWidgets('closes the view panel if it was open', (tester) async {
      await pumpCapture(tester, [_thought('Reply thought.', reason: synthesisFailureReply)]);
      await tester.tap(find.byKey(const Key('capture_view_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(const Key('capture_view_panel')), findsOneWidget);

      container.read(captureStatusRequestProvider.notifier).request(CaptureStatusFilter.failed);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(title(tester), 'Failed');
      expect(find.byKey(const Key('capture_view_panel')), findsNothing);
      await unmount(tester);
    });
  });
}
