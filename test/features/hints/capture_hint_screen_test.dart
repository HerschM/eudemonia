import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_item.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_service.dart';
import 'package:eudaemonia/features/ai_processing/model_lifecycle_manager.dart';
import 'package:eudaemonia/features/capture/capture_inbox_ingestor.dart';
import 'package:eudaemonia/features/capture/native_capture_channel.dart';
import 'package:eudaemonia/features/capture/presentation/capture_screen.dart';
import 'package:eudaemonia/features/hints/application/hint_store.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/hints/presentation/connected_hint_bubble.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/settings/background_permission_service.dart';
import '../capture/capture_screen_test.dart' show FakeQueueItemsNotifier;
import '../capture/capture_test_doubles.dart';
import '../settings/fake_permission_gateway.dart';
import '../../previews/preview_test_harness.dart' show loadPhoneFonts;
import 'hint_test_support.dart';

/// The hint of the first thought on Capture (Round 8, decision 10 of the user, answer r8-06): under the
/// newest thought that has its text, shown once, gone after a tap.
void main() {
  const channel = MethodChannel('org.hashilabs.eudaemonia/hardware_buttons');
  late MemoryDismissedHintsStore hints;

  // The test font is about 1.7 times wider than a phone's and overflows the row of a recording being transcribed.
  setUpAll(loadPhoneFonts);

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  Finder bubble() => find.byKey(ConnectedHintBubble.keyOf(Hint.firstThought));

  Future<void> pump(
    WidgetTester tester, {
    List<Note> thoughts = const [],
    List<AudioQueueItem> queue = const [],
    Set<Hint> dismissed = const {},
    bool reuseStore = false,
    // A recording being transcribed animates forever, so a screen that holds one cannot settle.
    bool settle = true,
  }) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = NotesRepository();
    for (final t in thoughts) {
      await repo.saveNote(t);
    }
    if (!reuseStore) hints = MemoryDismissedHintsStore(dismissed);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dismissedHintsStoreProvider.overrideWithValue(hints),
        notesRepositoryProvider.overrideWithValue(repo),
        runtimePermissionGatewayProvider.overrideWithValue(FakePermissionGateway()),
        nativeCaptureChannelProvider.overrideWithValue(FakeNativeCaptureChannel()),
        captureInboxIngestorProvider.overrideWithValue(FakeCaptureInboxIngestor()),
        modelLifecycleManagerProvider.overrideWithValue(RecordingModelLifecycleManager()),
        queueItemsProvider.overrideWith(() => FakeQueueItemsNotifier(queue)),
      ],
      child: const MaterialApp(home: CaptureScreen()),
    ));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Note thought(String text, int minute, {ThoughtState state = ThoughtState.processed, bool read = true}) => Note(
        correctedText: text,
        rawText: text,
        state: state,
        isRead: read,
        createdAt: DateTime.now().subtract(Duration(minutes: 30 - minute)),
      );

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  testWidgets('is shown directly under the newest thought, in the words of the user, and nothing else is', (tester) async {
    await pump(tester, thoughts: [thought('An older thought.', 1), thought('The newest thought.', 20)]);

    expect(bubble(), findsOneWidget);
    expect(
      find.text('This is what you said, word for word. Tap the text to correct it. Long press to copy it to clipboard'),
      findsOneWidget,
    );
    final newest = tester.getRect(find.text('The newest thought.'));
    final hint = tester.getRect(bubble());
    expect(hint.top, greaterThan(newest.bottom));
    expect(tester.getTopLeft(find.text('An older thought.')).dy, greaterThan(hint.bottom),
        reason: 'the older thought is below the hint');
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('a tap on it dismisses it for good', (tester) async {
    await pump(tester, thoughts: [thought('A thought.', 1)]);
    await tester.tap(bubble());
    await tester.pumpAndSettle();
    expect(bubble(), findsNothing);
    expect(hints.stored, {Hint.firstThought});
    await unmount(tester);

    await pump(tester, thoughts: [thought('A thought.', 1)], reuseStore: true);
    expect(bubble(), findsNothing);
    await unmount(tester);
  });

  testWidgets('has a Got it at its lower right that dismisses it, as a tap does', (tester) async {
    await pump(tester, thoughts: [thought('A thought.', 1)]);
    final gotIt = find.byKey(ConnectedHintBubble.gotItKeyOf(Hint.firstThought));
    expect(find.descendant(of: bubble(), matching: find.text('Got it')), findsOneWidget);
    final box = tester.getRect(bubble());
    expect(tester.getRect(gotIt).right, lessThanOrEqualTo(box.right));
    expect(tester.getRect(gotIt).right, greaterThan(box.right - 40));
    expect(tester.getRect(gotIt).bottom, greaterThan(box.bottom - 24));
    await tester.tap(gotIt);
    await tester.pumpAndSettle();
    expect(bubble(), findsNothing);
    expect(hints.stored, {Hint.firstThought});
    await unmount(tester);
  });

  testWidgets('a hint due and not dismissed is shown again the next time the screen is opened', (tester) async {
    await pump(tester, thoughts: [thought('A thought.', 1)]);
    expect(bubble(), findsOneWidget);
    await unmount(tester);
    await pump(tester, thoughts: [thought('A thought.', 1)], reuseStore: true);
    expect(bubble(), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('correcting the text, as the hint says, does not dismiss it', (tester) async {
    await pump(tester, thoughts: [thought('A thought.', 1)]);
    await tester.tap(find.byKey(const Key('thought_text_tap_target')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('inline_edit_textfield')), findsOneWidget);
    expect(bubble(), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('is not shown when Capture holds no thought', (tester) async {
    await pump(tester);
    expect(bubble(), findsNothing);
    await unmount(tester);
  });

  testWidgets('is not shown while the only thing there is a recording still being transcribed, nor for one that failed',
      (tester) async {
    await pump(
      tester,
      settle: false,
      queue: [
        AudioQueueItem(
          id: '1',
          audioFilePath: '/inbox/1.wav',
          recordedAt: DateTime.now(),
          status: AudioQueueStatus.transcribing,
        ),
      ],
      thoughts: [thought('It failed.', 1, state: ThoughtState.failed)],
    );
    expect(bubble(), findsNothing);
    await unmount(tester);
  });

  testWidgets('sits under the newest thought that has its text when a newer recording is still being transcribed',
      (tester) async {
    await pump(
      tester,
      settle: false,
      queue: [
        AudioQueueItem(
          id: '2',
          audioFilePath: '/inbox/2.wav',
          recordedAt: DateTime.now(),
          status: AudioQueueStatus.transcribing,
        ),
      ],
      thoughts: [thought('With its text.', 1)],
    );
    expect(bubble(), findsOneWidget);
    final card = tester.getRect(find.text('With its text.'));
    expect(tester.getTopLeft(bubble()).dy, greaterThan(card.bottom));
    await unmount(tester);
  });

  testWidgets('counts a thought that is part of a note too', (tester) async {
    await pump(tester, thoughts: [thought('In a note.', 1, state: ThoughtState.synthesized)]);
    expect(bubble(), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('the hints of Synthesis dismissed or not make no difference, and a dismissed one is not shown',
      (tester) async {
    await pump(tester, thoughts: [thought('A thought.', 1)], dismissed: {Hint.firstNote, Hint.workLine});
    expect(bubble(), findsOneWidget);
    await unmount(tester);
    await pump(tester, thoughts: [thought('A thought.', 1)], dismissed: {Hint.firstThought});
    expect(bubble(), findsNothing);
    await unmount(tester);
  });
}
