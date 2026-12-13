import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/core/platform/mail_composer.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_item.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_service.dart';
import 'package:eudaemonia/features/ai_processing/model_lifecycle_manager.dart';
import 'package:eudaemonia/features/capture/capture_inbox_ingestor.dart';
import 'package:eudaemonia/features/capture/native_capture_channel.dart';
import 'package:eudaemonia/features/capture/presentation/capture_screen.dart';
import 'package:eudaemonia/features/feedback/application/feedback_ask_facts.dart';
import 'package:eudaemonia/features/feedback/application/feedback_ask_store.dart';
import 'package:eudaemonia/features/feedback/application/feedback_draft.dart';
import 'package:eudaemonia/features/feedback/presentation/feedback_card.dart';
import 'package:eudaemonia/features/hints/application/hint_store.dart';
import 'package:eudaemonia/features/hints/application/tips_tour.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/hints/presentation/connected_hint_bubble.dart';
import 'package:eudaemonia/features/hints/presentation/tips_screen.dart';
import 'package:eudaemonia/features/hints/presentation/tour_hint_bubble.dart';
import 'package:eudaemonia/features/home/application/shell_state.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/settings/background_permission_service.dart';
import 'package:eudaemonia/features/settings/presentation/send_feedback_link.dart';
import 'package:eudaemonia/features/theme/app_theme.dart';
import '../capture/capture_screen_test.dart' show FakeQueueItemsNotifier;
import '../capture/capture_test_doubles.dart';
import '../settings/fake_permission_gateway.dart';
import '../../previews/preview_test_harness.dart' show loadPhoneFonts;
import '../hints/hint_test_support.dart';
import 'feedback_test_support.dart';

/// Holds the stored hints back until told to, so a test can look at the screen while they are being read.
class _SlowHintsStore implements DismissedHintsStore {
  final completer = Completer<Set<Hint>?>();

  @override
  Future<Set<Hint>?> load() => completer.future;

  @override
  Future<void> save(Set<Hint> hints) async {}
}

/// Holds the stored answer back until told to, so a test can look at the screen while it is being read.
class _SlowFeedbackStore implements FeedbackAskStore {
  final completer = Completer<bool>();

  @override
  Future<bool> loadAnswered() => completer.future;

  @override
  Future<void> saveAnswered() async {}
}

class _BrokenFeedbackStore implements FeedbackAskStore {
  @override
  Future<bool> loadAnswered() async => throw StateError('storage unreadable');

  @override
  Future<void> saveAnswered() async => throw StateError('storage unwritable');
}

/// The card that asks for feedback on the first screen (TASK-161, user decision 2026-12-13): under the newest
/// thought that has its text, in the place of the screen's hint, once 20 thoughts have their text (TASK-164, the
/// user, 2026-12-14: it was 15) and when no hint is due, and not while a thought is being recorded or
/// transcribed: it comes back after that, with the words typed in it.
void main() {
  const channel = MethodChannel('org.hashilabs.eudaemonia/hardware_buttons');
  late MemoryDismissedHintsStore hints;
  late MemoryFeedbackAskStore feedback;
  late RecordingMailComposer composer;
  late FakeNativeCaptureChannel nativeChannel;
  late NotesRepository notes;

  setUpAll(loadPhoneFonts);

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  Finder card() => find.byKey(FeedbackCard.cardKey);
  Finder firstThoughtHint() => find.byKey(ConnectedHintBubble.keyOf(Hint.firstThought));

  /// Every hint but those named is dismissed.
  Set<Hint> allBut(Iterable<Hint> due) => {...Hint.values}..removeAll(due);

  Note thought(String text, int minute, {ThoughtState state = ThoughtState.processed}) => Note(
        correctedText: text,
        rawText: text,
        state: state,
        isRead: true,
        createdAt: DateTime.now().subtract(Duration(minutes: 30 - minute)),
      );

  Future<void> pump(
    WidgetTester tester, {
    int thoughtCount = 20,
    List<Note>? thoughts,
    Set<Hint>? dismissed,
    bool answered = false,
    // Keeps the stores of the earlier pump: the app started again.
    bool reuseStores = false,
    DismissedHintsStore? hintsStore,
    FeedbackAskStore? feedbackStore,
    bool settle = true,
    List<AudioQueueItem> queue = const [],
  }) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = notes = NotesRepository();
    for (final t in thoughts ?? [for (var i = 1; i <= thoughtCount; i++) thought('Thought $i.', i)]) {
      await repo.saveNote(t);
    }
    nativeChannel = FakeNativeCaptureChannel();
    if (!reuseStores) {
      hints = MemoryDismissedHintsStore(dismissed ?? {...Hint.values});
      feedback = MemoryFeedbackAskStore(answered: answered);
      composer = RecordingMailComposer();
    }
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dismissedHintsStoreProvider.overrideWithValue(hintsStore ?? hints),
        feedbackAskStoreProvider.overrideWithValue(feedbackStore ?? feedback),
        mailComposerProvider.overrideWithValue(composer),
        notesRepositoryProvider.overrideWithValue(repo),
        runtimePermissionGatewayProvider.overrideWithValue(FakePermissionGateway()),
        nativeCaptureChannelProvider.overrideWithValue(nativeChannel),
        captureInboxIngestorProvider.overrideWithValue(FakeCaptureInboxIngestor()),
        modelLifecycleManagerProvider.overrideWithValue(RecordingModelLifecycleManager()),
        queueItemsProvider.overrideWith(() => FakeQueueItemsNotifier(queue)),
      ],
      child: MaterialApp(theme: AppTheme.darkTheme, home: const CaptureScreen()),
    ));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  ProviderContainer container(WidgetTester tester) => ProviderScope.containerOf(tester.element(find.byType(CaptureScreen)));

  /// The user goes to Synthesis and comes back: the screen is shown again.
  Future<void> revisit(WidgetTester tester) async {
    container(tester).read(selectedShellTabProvider.notifier).select(ShellTab.synthesis);
    await tester.pumpAndSettle();
    container(tester).read(selectedShellTabProvider.notifier).select(ShellTab.capture);
    await tester.pumpAndSettle();
  }

  group('when it is shown', () {
    testWidgets('with twenty thoughts that have their text, hints dismissed, not answered: under the newest thought',
        (tester) async {
      await pump(tester);

      expect(card(), findsOneWidget);
      expect(find.text('How is Eudae working for you? Tell us what to fix or add. Send opens your mail app with what you wrote.'),
          findsOneWidget);
      final newest = tester.getRect(find.text('Thought 20.'));
      final box = tester.getRect(card());
      expect(box.top, greaterThan(newest.bottom));
      expect(tester.getTopLeft(find.text('Thought 19.')).dy, greaterThan(box.bottom),
          reason: 'the next thought is below the card');
      expect(box.left, greaterThanOrEqualTo(0));
      expect(box.right, lessThanOrEqualTo(360));
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('what was typed is still there after the card was scrolled out of sight and back', (tester) async {
      await pump(tester, thoughtCount: 22);
      await tester.enterText(find.byKey(FeedbackCard.fieldKey), 'The notes miss names.');
      // The keyboard is put away first: a field that has the focus is kept by Flutter itself.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();

      final list = find.byType(Scrollable).first;
      await tester.drag(list, const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(find.byKey(FeedbackCard.fieldKey).hitTestable(), findsNothing, reason: 'scrolled out of sight');
      await tester.drag(list, const Offset(0, 6000));
      await tester.pumpAndSettle();

      expect(tester.widget<TextField>(find.byKey(FeedbackCard.fieldKey)).controller!.text, 'The notes miss names.');
      await unmount(tester);
    });

    testWidgets('with more than twenty thoughts too', (tester) async {
      await pump(tester, thoughtCount: 22);
      expect(card(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('with nineteen thoughts it is not, and with fifteen, the number it came with before, neither',
        (tester) async {
      await pump(tester, thoughtCount: 19);
      expect(card(), findsNothing);
      expect(find.text('Thought 19.'), findsOneWidget);
      await unmount(tester);

      await pump(tester, thoughtCount: 15);
      expect(card(), findsNothing);
      await unmount(tester);
    });

    testWidgets('a thought that is a thought of a note counts, one still being transcribed or failed does not',
        (tester) async {
      // Fresh notes for every screen: a stored note keeps the id its repository gave it.
      List<Note> nineteen() => [for (var i = 1; i <= 19; i++) thought('Thought $i.', i, state: ThoughtState.synthesized)];
      await pump(tester, thoughts: [...nineteen(), thought('Failed.', 20, state: ThoughtState.failed)]);
      expect(card(), findsNothing);
      await unmount(tester);

      await pump(tester, thoughts: [...nineteen(), thought('Twentieth.', 20)]);
      expect(card(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('is not shown when no listed thought has its text, a filter hiding them all', (tester) async {
      await pump(tester);
      expect(card(), findsOneWidget);
      await tester.tap(find.byKey(const Key('capture_view_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('capture_view_status_failed')));
      await tester.pumpAndSettle();
      expect(card(), findsNothing);
      expect(find.text('Thought 20.'), findsNothing);
      await unmount(tester);
    });

    testWidgets('is not shown before it was read whether it was answered, and is shown when it was not', (tester) async {
      final slow = _SlowFeedbackStore();
      await pump(tester, feedbackStore: slow, settle: false);
      expect(find.text('Thought 20.'), findsOneWidget);
      expect(card(), findsNothing);

      slow.completer.complete(false);
      await tester.pumpAndSettle();
      expect(card(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('is not shown when the answer cannot be read: an error never shows the card', (tester) async {
      await pump(tester, feedbackStore: _BrokenFeedbackStore());
      expect(find.text('Thought 20.'), findsOneWidget);
      expect(card(), findsNothing);
      await unmount(tester);
    });
  });

  group('with a hint', () {
    testWidgets('while a hint is due the hint is shown and the card is not', (tester) async {
      await pump(tester, dismissed: allBut([Hint.firstThought]));
      expect(firstThoughtHint(), findsOneWidget);
      expect(card(), findsNothing);
      await unmount(tester);
    });

    testWidgets('the card takes the place of the hint under the newest thought, not another place', (tester) async {
      await pump(tester, dismissed: {...Hint.values});
      final newest = tester.getRect(find.text('Thought 20.'));
      expect(tester.getTopLeft(card()).dy, greaterThan(newest.bottom));
      expect(find.byType(ConnectedHintBubble), findsNothing);
      await unmount(tester);
    });

    testWidgets('after a hint was dismissed the card is not shown in that visit, and is shown at the next', (tester) async {
      await pump(tester, dismissed: allBut([Hint.firstThought]));
      await tester.tap(firstThoughtHint());
      await tester.pumpAndSettle();
      expect(firstThoughtHint(), findsNothing);
      expect(card(), findsNothing, reason: 'one bubble per visit');

      await revisit(tester);
      expect(card(), findsOneWidget);
      expect(hints.stored, {...Hint.values});
      await unmount(tester);
    });

    testWidgets('is not shown until the dismissed hints have been read: a hint may be due', (tester) async {
      final slow = _SlowHintsStore();
      await pump(tester, hintsStore: slow, settle: false);
      expect(find.text('Thought 20.'), findsOneWidget);
      expect(card(), findsNothing);

      slow.completer.complete({...Hint.values});
      await tester.pumpAndSettle();
      expect(card(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('a hint due once the dismissed hints are read takes the place, and the card never flashed',
        (tester) async {
      final slow = _SlowHintsStore();
      await pump(tester, hintsStore: slow, settle: false);
      slow.completer.complete(allBut([Hint.firstThought]));
      await tester.pumpAndSettle();
      expect(firstThoughtHint(), findsOneWidget);
      expect(card(), findsNothing);
      await unmount(tester);
    });
  });

  group('while a thought is being recorded or transcribed (TASK-164, the user, 2026-12-14)', () {
    AudioQueueItem inQueue(AudioQueueStatus status, {String id = '77'}) => AudioQueueItem(
          id: id,
          audioFilePath: '/rec/$id.wav',
          recordedAt: DateTime.now(),
          status: status,
        );

    /// Not `pumpAndSettle`: a thought being transcribed shows dots that never stop moving.
    Future<void> step(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    void setQueue(WidgetTester tester, List<AudioQueueItem> items) =>
        container(tester).read(queueItemsProvider.notifier).setItems(items);

    Future<void> startRecording(WidgetTester tester) async {
      nativeChannel.emitState(NativeCaptureState(isRecording: true, startedAtMs: DateTime.now().millisecondsSinceEpoch));
      await step(tester);
    }

    Future<void> stopRecording(WidgetTester tester) async {
      nativeChannel.emitState(NativeCaptureState.idle);
      await step(tester);
    }

    /// The time a recording that has just ended still counts as on its way is over.
    Future<void> settled(WidgetTester tester) async {
      await tester.pump(feedbackAskSettleTime);
      await step(tester);
    }

    testWidgets('while a recording is on the card is not shown, and no hint takes its place; after it, it is shown',
        (tester) async {
      await pump(tester);
      expect(card(), findsOneWidget);

      await startRecording(tester);
      expect(card(), findsNothing);
      expect(find.byType(ConnectedHintBubble), findsNothing);
      expect(find.text('Thought 20.'), findsOneWidget, reason: 'the thoughts stay');
      expect(feedback.answered, isFalse, reason: 'hiding the card answers nothing');

      await stopRecording(tester);
      expect(card(), findsNothing, reason: 'the recording that has just ended is not in the queue yet');
      await settled(tester);
      expect(card(), findsOneWidget);
      expect(tester.getTopLeft(card()).dy, greaterThan(tester.getRect(find.text('Thought 20.')).bottom));
      await unmount(tester);
    });

    testWidgets('a recording ends, reaches the queue and is transcribed: the card is away the whole time',
        (tester) async {
      await pump(tester);
      await startRecording(tester);
      await stopRecording(tester);
      expect(card(), findsNothing, reason: 'just ended, not in the queue yet');

      setQueue(tester, [inQueue(AudioQueueStatus.pending)]);
      await step(tester);
      expect(card(), findsNothing);
      await settled(tester);
      expect(card(), findsNothing, reason: 'still waiting for its text');
      setQueue(tester, [inQueue(AudioQueueStatus.transcribing)]);
      await step(tester);
      expect(card(), findsNothing);

      setQueue(tester, [inQueue(AudioQueueStatus.completed)]);
      await step(tester);
      expect(card(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('while a recording waits in the queue, or is being transcribed, it is not shown; when done, it is',
        (tester) async {
      await pump(tester);
      for (final status in [AudioQueueStatus.pending, AudioQueueStatus.transcribing]) {
        setQueue(tester, [inQueue(status)]);
        await step(tester);
        expect(card(), findsNothing, reason: status.name);
      }

      setQueue(tester, [inQueue(AudioQueueStatus.completed)]);
      await step(tester);
      expect(card(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('a recording that failed does not hold it back', (tester) async {
      await pump(tester, queue: [inQueue(AudioQueueStatus.failed)]);
      expect(card(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('a stored thought still waiting for its text holds it back, until it has it', (tester) async {
      final waiting = thought('Waiting.', 25, state: ThoughtState.enqueued);
      await pump(tester, thoughts: [for (var i = 1; i <= 20; i++) thought('Thought $i.', i), waiting], settle: false);
      await step(tester);
      expect(card(), findsNothing);

      waiting.state = ThoughtState.processed;
      await notes.saveNote(waiting);
      container(tester).read(notesRevisionProvider.notifier).bump();
      await step(tester);
      expect(card(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('words typed, then a recording starts and ends: the card is back with the words', (tester) async {
      await pump(tester);
      await tester.enterText(find.byKey(FeedbackCard.fieldKey), 'The widget is slow to start.');
      await tester.pump();

      await startRecording(tester);
      expect(card(), findsNothing);
      await stopRecording(tester);
      await settled(tester);

      expect(card(), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(FeedbackCard.fieldKey)).controller!.text, 'The widget is slow to start.');
      expect(find.text('The widget is slow to start.'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('words typed, then a thought is transcribed: the card is back with the words', (tester) async {
      await pump(tester);
      await tester.enterText(find.byKey(FeedbackCard.fieldKey), 'Words that wait.');
      setQueue(tester, [inQueue(AudioQueueStatus.transcribing)]);
      await step(tester);
      expect(card(), findsNothing);
      setQueue(tester, const []);
      await step(tester);
      expect(find.text('Words that wait.'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('the words typed in the card', () {
    testWidgets('a new thought with its text arrives while they are typed: the card is under it, with the words',
        (tester) async {
      await pump(tester);
      await tester.enterText(find.byKey(FeedbackCard.fieldKey), 'Words typed while it arrives.');
      await tester.pump();

      await notes.saveNote(Note(
        correctedText: 'The newest thought.',
        rawText: 'The newest thought.',
        isRead: true,
        createdAt: DateTime.now(),
      ));
      container(tester).read(notesRevisionProvider.notifier).bump();
      await tester.pumpAndSettle();

      expect(card(), findsOneWidget);
      final newest = tester.getRect(find.text('The newest thought.'));
      expect(tester.getTopLeft(card()).dy, greaterThan(newest.bottom));
      expect(tester.getTopLeft(find.text('Thought 20.')).dy, greaterThan(tester.getRect(card()).bottom),
          reason: 'the old newest is below the card now');
      expect(tester.widget<TextField>(find.byKey(FeedbackCard.fieldKey)).controller!.text, 'Words typed while it arrives.');
      expect(find.text('Words typed while it arrives.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('after a hint was dismissed in this visit the card is hidden and the words wait for the next visit',
        (tester) async {
      await pump(tester, dismissed: allBut([Hint.firstThought]));
      container(tester).read(feedbackDraftProvider).text = 'Words kept.';
      await tester.tap(firstThoughtHint());
      await tester.pumpAndSettle();
      expect(card(), findsNothing);

      await revisit(tester);
      expect(find.text('Words kept.'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('Send clears them: a card that comes after has an empty field', (tester) async {
      await pump(tester);
      await tester.enterText(find.byKey(FeedbackCard.fieldKey), 'Sent.');
      await tester.tap(find.byKey(FeedbackCard.sendKey));
      await tester.pumpAndSettle();
      expect(composer.calls.single.body, 'Sent.');
      expect(container(tester).read(feedbackDraftProvider).text, isEmpty);
      await unmount(tester);
    });
  });

  group('during the tour of the tips', () {
    TipsTourNotifier tour(WidgetTester tester) => container(tester).read(tipsTourProvider.notifier);

    testWidgets('it is not shown, and the tour\'s own bubble is; it is back when the tour ends', (tester) async {
      await pump(tester);
      expect(card(), findsOneWidget);

      tour(tester).start(Hint.firstThought);
      await tester.pumpAndSettle();
      expect(card(), findsNothing);
      expect(find.byKey(TourHintBubble.keyOf(Hint.firstThought)), findsOneWidget);
      expect(find.text('Tip 1 of 10'), findsOneWidget);

      tour(tester).end();
      await tester.pumpAndSettle();
      expect(card(), findsOneWidget);
      expect(feedback.answered, isFalse, reason: 'the tour answered nothing');
      await unmount(tester);
    });

    testWidgets('a tip of the other screen shows nothing here, and the card is not shown either', (tester) async {
      await pump(tester);
      tour(tester).start(Hint.firstNote);
      await tester.pumpAndSettle();
      expect(card(), findsNothing);
      await unmount(tester);
    });
  });

  group('once answered', () {
    testWidgets('Not now removes it, stores the answer, and it stays gone when the screen is built again', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('feedback_card_not_now')));
      await tester.pumpAndSettle();
      expect(card(), findsNothing);
      expect(feedback.answered, isTrue);
      expect(composer.calls, isEmpty);
      await unmount(tester);

      await pump(tester, reuseStores: true);
      expect(card(), findsNothing);
      expect(find.text('Thought 20.'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('Send hands the typed words to the mail app, removes the card, and it stays gone', (tester) async {
      await pump(tester);
      await tester.enterText(find.byKey(const Key('feedback_card_field')), 'Make the widget start faster.');
      await tester.tap(find.byKey(const Key('feedback_card_send')));
      await tester.pumpAndSettle();

      expect(composer.calls, hasLength(1));
      expect(composer.calls.single.to, SendFeedbackLink.address);
      expect(composer.calls.single.subject, SendFeedbackLink.subject);
      expect(composer.calls.single.body, 'Make the widget start faster.');
      expect(card(), findsNothing);
      expect(feedback.answered, isTrue);
      await unmount(tester);

      await pump(tester, reuseStores: true);
      expect(card(), findsNothing);
      await unmount(tester);
    });

    testWidgets('when no mail app takes the draft the screen says so and keeps the card with the words typed',
        (tester) async {
      await pump(tester);
      composer.result = false;
      await tester.enterText(find.byKey(const Key('feedback_card_field')), 'Words that stay.');
      await tester.tap(find.byKey(const Key('feedback_card_send')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text(SendFeedbackLink.couldNotOpenText), findsOneWidget);
      expect(card(), findsOneWidget);
      expect(feedback.answered, isFalse);
      expect(tester.widget<TextField>(find.byKey(const Key('feedback_card_field'))).controller!.text, 'Words that stay.');
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('an answer already stored, the card is never shown', (tester) async {
      await pump(tester, answered: true);
      expect(card(), findsNothing);
      await unmount(tester);
    });
  });

  group('it is not a hint', () {
    test('the hints are still ten, and none of them is the card', () {
      expect(Hint.values, hasLength(10));
      expect(tipCount, 10);
      expect([for (final h in Hint.values) h.id], isNot(contains(contains('eedback'))));
    });

    testWidgets('the Tips screen does not list it, though it is not answered', (tester) async {
      tester.view.physicalSize = const Size(360, 5000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          dismissedHintsStoreProvider.overrideWithValue(MemoryDismissedHintsStore()),
          feedbackAskStoreProvider.overrideWithValue(MemoryFeedbackAskStore()),
        ],
        child: MaterialApp(theme: AppTheme.darkTheme, home: const TipsScreen()),
      ));
      await tester.pumpAndSettle();
      expect(card(), findsNothing);
      expect(find.byType(FeedbackCard), findsNothing);
      expect(find.textContaining('How is Eudae working for you?'), findsNothing);
      expect(find.byKey(const Key('feedback_card_field')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}

