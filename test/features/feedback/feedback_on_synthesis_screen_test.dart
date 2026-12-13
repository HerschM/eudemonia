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
import 'package:eudaemonia/features/hints/presentation/tour_hint_bubble.dart';
import 'package:eudaemonia/features/home/application/shell_state.dart';
import 'package:eudaemonia/features/models/application/model_library_controller.dart';
import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/settings/background_permission_service.dart';
import 'package:eudaemonia/features/settings/presentation/send_feedback_link.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_settings.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/synthesis/presentation/notes_view_prefs.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_screen.dart';
import 'package:eudaemonia/features/theme/app_theme.dart';
import '../../previews/preview_test_harness.dart' show loadPhoneFonts;
import '../capture/capture_screen_test.dart' show FakeQueueItemsNotifier;
import '../capture/capture_test_doubles.dart';
import '../hints/hint_test_support.dart';
import '../settings/fake_permission_gateway.dart';
import '../synthesis/notes_view_test_support.dart';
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

/// The first and the second screen, both mounted as in the app once each has been visited, the one the shell
/// says is in front shown (as the shell's tabs do).
class _BothScreens extends ConsumerWidget {
  const _BothScreens();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(selectedShellTabProvider) ?? ShellTab.capture;
    return IndexedStack(index: tab.index, children: const [CaptureScreen(), SynthesisScreen()]);
  }
}

/// The card that asks for feedback on the second screen (TASK-164, the user, 2026-12-14: "yes show the feedback
/// card on Notes too"): at the top of the list, under the bar with `Read | Edit`, once 20 thoughts have their
/// text and when no tip, no hint of that screen and no recording asks for the person's attention.
void main() {
  const channel = MethodChannel('org.hashilabs.eudaemonia/hardware_buttons');
  late MemoryDismissedHintsStore hints;
  late MemoryFeedbackAskStore feedback;
  late RecordingMailComposer composer;
  late FakeNativeCaptureChannel nativeChannel;
  late ProviderContainer container;

  setUpAll(loadPhoneFonts);

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  SynthesisCluster note(String id, int n) => SynthesisCluster(
        clusterId: id,
        sequenceNumber: '#S-0$n',
        folder: 'Work',
        synthesizedContent: '# Note $n\n\nBody of note $n',
        sessionStart: DateTime(2026, 11, 20, 9, 0).add(Duration(hours: n)),
        sessionEnd: DateTime(2026, 11, 20, 9, 5).add(Duration(hours: n)),
        sessionDuration: const Duration(minutes: 5),
        originNotes: [
          for (var i = 0; i < 2; i++)
            SynthesisOriginNote(
              id: n * 10 + i,
              formattedSequence: '#0${i + 1}',
              cleanedText: 'Thought $i of note $n',
              timestamp: DateTime(2026, 11, 20, 9, i).add(Duration(hours: n)),
            ),
        ],
      );

  Finder card() => find.byKey(FeedbackCard.cardKey);
  Finder bubble(Hint hint) => find.byKey(ConnectedHintBubble.keyOf(hint));
  Finder toggle() => find.byKey(const Key('synthesis_mode_toggle'));
  Finder noteCard(String id) => find.byKey(Key('synthesis_cluster_card_$id'));

  /// The screen with [thoughtCount] stored thoughts that have their text, [notes] notes, every hint dismissed but
  /// [dismissed]'s complement, the card not answered. [both] mounts the first screen beside it.
  Future<void> pump(
    WidgetTester tester, {
    int thoughtCount = 20,
    List<SynthesisCluster>? notes,
    Set<Hint>? dismissed,
    DismissedHintsStore? hintsStore,
    FeedbackAskStore? feedbackStore,
    bool answered = false,
    bool reuseStores = false,
    bool both = false,
    bool settle = true,
    Hint? tour,
    List<AudioQueueItem> queue = const [],
  }) async {
    tester.view.physicalSize = const Size(360, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = NotesRepository();
    for (var i = 1; i <= thoughtCount; i++) {
      await repo.saveNote(Note(
        correctedText: 'Thought $i.',
        rawText: 'Thought $i.',
        isRead: true,
        createdAt: DateTime.now().subtract(Duration(minutes: 30 - i)),
      ));
    }
    if (!reuseStores) {
      hints = MemoryDismissedHintsStore(dismissed ?? {...Hint.values});
      feedback = MemoryFeedbackAskStore(answered: answered);
      composer = RecordingMailComposer();
    }
    nativeChannel = FakeNativeCaptureChannel();
    container = ProviderContainer(overrides: [
      dismissedHintsStoreProvider.overrideWithValue(hintsStore ?? hints),
      feedbackAskStoreProvider.overrideWithValue(feedbackStore ?? feedback),
      mailComposerProvider.overrideWithValue(composer),
      foldersProvider.overrideWith(() => SpyFolders()),
      notesRepositoryProvider.overrideWithValue(repo),
      notesViewPrefsStoreProvider.overrideWithValue(InMemoryNotesViewPrefsStore(openReadPrefs)),
      synthesisSettingsStoreProvider.overrideWithValue(MemorySynthesisSettingsStore()),
      synthesisRepositoryProvider.overrideWith(() => SynthesisRepository(notes ?? [note('a', 1), note('b', 2)])),
      activeSynthesisProfileProvider.overrideWithValue(ModelCatalogue.qwen3_4b.profile!),
      runtimePermissionGatewayProvider.overrideWithValue(FakePermissionGateway()),
      nativeCaptureChannelProvider.overrideWithValue(nativeChannel),
      captureInboxIngestorProvider.overrideWithValue(FakeCaptureInboxIngestor()),
      modelLifecycleManagerProvider.overrideWithValue(RecordingModelLifecycleManager()),
      queueItemsProvider.overrideWith(() => FakeQueueItemsNotifier(queue)),
    ]);
    addTearDown(container.dispose);
    if (both) container.read(selectedShellTabProvider.notifier).select(ShellTab.capture);
    if (tour != null) container.read(tipsTourProvider.notifier).start(tour);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(body: both ? const _BothScreens() : const SynthesisScreen()),
      ),
    ));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Not `pumpAndSettle`: a thought being transcribed shows dots that never stop moving.
  Future<void> step(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  /// The user goes to the first screen and comes back: the screen is shown again, as the shell's tab state says.
  Future<void> revisit(WidgetTester tester) async {
    container.read(selectedShellTabProvider.notifier).select(ShellTab.capture);
    await tester.pumpAndSettle();
    container.read(selectedShellTabProvider.notifier).select(ShellTab.synthesis);
    await tester.pumpAndSettle();
  }

  Future<void> showTab(WidgetTester tester, ShellTab tab) async {
    container.read(selectedShellTabProvider.notifier).select(tab);
    await tester.pumpAndSettle();
  }

  group('when it is shown', () {
    testWidgets('with twenty thoughts that have their text, hints dismissed, not answered: first of the list, above the notes',
        (tester) async {
      await pump(tester);
      expect(card(), findsOneWidget);
      expect(find.text('How is Eudae working for you? Tell us what to fix or add. Send opens your mail app with what you wrote.'),
          findsOneWidget);

      final box = tester.getRect(card());
      expect(box.top, greaterThanOrEqualTo(tester.getBottomLeft(toggle()).dy), reason: 'under the bar with Read | Edit');
      expect(box.top, lessThan(tester.getBottomLeft(toggle()).dy + 24), reason: 'directly under it');
      expect(tester.getTopLeft(noteCard('a')).dy, greaterThan(box.bottom));
      expect(tester.getTopLeft(noteCard('b')).dy, greaterThan(box.bottom));
      expect(box.left, greaterThanOrEqualTo(0));
      expect(box.right, lessThanOrEqualTo(360));
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('with more than twenty thoughts too', (tester) async {
      await pump(tester, thoughtCount: 24);
      expect(card(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('with nineteen it is not', (tester) async {
      await pump(tester, thoughtCount: 19);
      expect(card(), findsNothing);
      expect(noteCard('a'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('where no note is listed it is at the top, above what says there are none', (tester) async {
      await pump(tester, notes: const []);
      expect(card(), findsOneWidget);
      expect(find.text('No notes yet'), findsOneWidget);
      expect(tester.getRect(card()).bottom, lessThanOrEqualTo(tester.getTopLeft(find.text('No notes yet')).dy));
      await unmount(tester);
    });

    testWidgets('an answer already stored: it is never shown', (tester) async {
      await pump(tester, answered: true);
      expect(card(), findsNothing);
      await unmount(tester);
    });

    testWidgets('is not shown before it was read whether it was answered, and is shown when it was not', (tester) async {
      final slow = _SlowFeedbackStore();
      await pump(tester, feedbackStore: slow, settle: false);
      expect(noteCard('a'), findsOneWidget);
      expect(card(), findsNothing);

      slow.completer.complete(false);
      await tester.pumpAndSettle();
      expect(card(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('is not shown until the dismissed hints have been read: a hint may be due', (tester) async {
      final slow = _SlowHintsStore();
      await pump(tester, hintsStore: slow, settle: false);
      expect(noteCard('a'), findsOneWidget);
      expect(card(), findsNothing);

      slow.completer.complete({...Hint.values});
      await tester.pumpAndSettle();
      expect(card(), findsOneWidget);
      await unmount(tester);
    });
  });

  group('with a hint of this screen', () {
    testWidgets('while a hint is due the hint is shown and the card is not', (tester) async {
      await pump(tester, dismissed: allBut([Hint.firstNote]));
      expect(bubble(Hint.firstNote), findsOneWidget);
      expect(card(), findsNothing);
      await unmount(tester);
    });

    testWidgets('after a hint was dismissed the card is not shown in that visit, and is shown at the next',
        (tester) async {
      await pump(tester, dismissed: allBut([Hint.firstNote]));
      await tester.tap(bubble(Hint.firstNote));
      await tester.pumpAndSettle();
      expect(bubble(Hint.firstNote), findsNothing);
      expect(card(), findsNothing, reason: 'one bubble per visit');

      await revisit(tester);
      expect(card(), findsOneWidget);
      expect(hints.stored, {...Hint.values});
      await unmount(tester);
    });

    testWidgets('a hint due that sits at the top of the list is shown there, not the card', (tester) async {
      await pump(tester, dismissed: allBut([Hint.mergeNotes]));
      expect(bubble(Hint.mergeNotes), findsOneWidget);
      expect(card(), findsNothing);
      await unmount(tester);
    });
  });

  group('during the tour of the tips', () {
    testWidgets('it is not shown, and the tour\'s own bubble is; it is back when the tour ends', (tester) async {
      await pump(tester, tour: Hint.firstNote);
      expect(find.byKey(TourHintBubble.keyOf(Hint.firstNote)), findsOneWidget);
      expect(card(), findsNothing);

      container.read(tipsTourProvider.notifier).end();
      await tester.pumpAndSettle();
      expect(card(), findsOneWidget);
      expect(feedback.answered, isFalse, reason: 'the tour answered nothing');
      await unmount(tester);
    });

    testWidgets('a tip of the other screen shows nothing here, and the card is not shown either', (tester) async {
      await pump(tester, tour: Hint.firstThought);
      expect(card(), findsNothing);
      await unmount(tester);
    });
  });

  group('while a thought is being recorded or transcribed', () {
    AudioQueueItem inQueue(AudioQueueStatus status) => AudioQueueItem(
          id: '77',
          audioFilePath: '/rec/77.wav',
          recordedAt: DateTime.now(),
          status: status,
        );

    testWidgets('while a recording is on the card is not shown; after it, it is', (tester) async {
      await pump(tester);
      expect(card(), findsOneWidget);

      nativeChannel.emitState(NativeCaptureState(isRecording: true, startedAtMs: DateTime.now().millisecondsSinceEpoch));
      await step(tester);
      expect(card(), findsNothing);
      expect(noteCard('a'), findsOneWidget, reason: 'the notes stay');

      nativeChannel.emitState(NativeCaptureState.idle);
      await step(tester);
      expect(card(), findsNothing, reason: 'the recording that has just ended is not in the queue yet');
      await tester.pump(feedbackAskSettleTime);
      await step(tester);
      expect(card(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('while a recording waits for its text the card is not shown; after it, it is', (tester) async {
      await pump(tester);
      for (final status in [AudioQueueStatus.pending, AudioQueueStatus.transcribing]) {
        container.read(queueItemsProvider.notifier).setItems([inQueue(status)]);
        await step(tester);
        expect(card(), findsNothing, reason: status.name);
      }
      container.read(queueItemsProvider.notifier).setItems([inQueue(AudioQueueStatus.completed)]);
      await step(tester);
      expect(card(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('a recording that failed does not hold it back', (tester) async {
      await pump(tester, queue: [inQueue(AudioQueueStatus.failed)]);
      expect(card(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('words typed, then a recording starts and ends: the card is back with the words', (tester) async {
      await pump(tester);
      await tester.enterText(find.byKey(FeedbackCard.fieldKey), 'Make the notes shorter.');
      nativeChannel.emitState(NativeCaptureState(isRecording: true, startedAtMs: DateTime.now().millisecondsSinceEpoch));
      await step(tester);
      expect(card(), findsNothing);
      nativeChannel.emitState(NativeCaptureState.idle);
      await step(tester);
      await tester.pump(feedbackAskSettleTime);
      await step(tester);
      expect(find.text('Make the notes shorter.'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('on both screens', () {
    testWidgets('the screen in front shows the card: under the newest thought on the first, at the top of the second',
        (tester) async {
      await pump(tester, both: true);
      expect(card(), findsOneWidget);
      expect(tester.getTopLeft(card()).dy, greaterThan(tester.getRect(find.text('Thought 20.')).bottom));

      await showTab(tester, ShellTab.synthesis);
      expect(card(), findsOneWidget);
      expect(tester.getRect(card()).bottom, lessThan(tester.getTopLeft(noteCard('a')).dy));
      expect(find.text('Thought 20.'), findsNothing, reason: 'the first screen is not in front');
      await unmount(tester);
    });

    testWidgets('words typed on the first screen are in the card of the second, and the other way round', (tester) async {
      await pump(tester, both: true);
      await tester.enterText(find.byKey(FeedbackCard.fieldKey), 'Typed on Thoughts.');
      await tester.pump();

      await showTab(tester, ShellTab.synthesis);
      expect(tester.widget<TextField>(find.byKey(FeedbackCard.fieldKey)).controller!.text, 'Typed on Thoughts.');
      expect(find.text('Typed on Thoughts.'), findsOneWidget);

      await tester.enterText(find.byKey(FeedbackCard.fieldKey), 'Typed on Notes.');
      await tester.pump();
      await showTab(tester, ShellTab.capture);
      expect(find.text('Typed on Notes.'), findsOneWidget);
      expect(container.read(feedbackDraftProvider).text, 'Typed on Notes.');
      await unmount(tester);
    });

    testWidgets('Not now on the second screen removes it from the first too, for good', (tester) async {
      await pump(tester, both: true);
      await showTab(tester, ShellTab.synthesis);
      await tester.tap(find.byKey(FeedbackCard.notNowKey));
      await tester.pumpAndSettle();
      expect(card(), findsNothing);
      expect(feedback.answered, isTrue);
      expect(composer.calls, isEmpty);

      await showTab(tester, ShellTab.capture);
      expect(card(), findsNothing);
      expect(find.text('Thought 20.'), findsOneWidget);
      await unmount(tester);

      await pump(tester, both: true, reuseStores: true);
      expect(card(), findsNothing);
      await showTab(tester, ShellTab.synthesis);
      expect(card(), findsNothing);
      await unmount(tester);
    });

    testWidgets('Not now on the first screen removes it from the second too', (tester) async {
      await pump(tester, both: true);
      await tester.tap(find.byKey(FeedbackCard.notNowKey));
      await tester.pumpAndSettle();
      expect(card(), findsNothing);

      await showTab(tester, ShellTab.synthesis);
      expect(card(), findsNothing);
      await unmount(tester);
    });

    testWidgets('Send on the second screen hands the typed words to the composer, answers the card and clears the words',
        (tester) async {
      await pump(tester, both: true);
      await showTab(tester, ShellTab.synthesis);
      await tester.enterText(find.byKey(FeedbackCard.fieldKey), 'Make the notes shorter.');
      await tester.tap(find.byKey(FeedbackCard.sendKey));
      await tester.pumpAndSettle();

      expect(composer.calls, hasLength(1));
      expect(composer.calls.single.to, SendFeedbackLink.address);
      expect(composer.calls.single.subject, SendFeedbackLink.subject);
      expect(composer.calls.single.body, 'Make the notes shorter.');
      expect(card(), findsNothing);
      expect(feedback.answered, isTrue);
      expect(container.read(feedbackDraftProvider).text, isEmpty);

      await showTab(tester, ShellTab.capture);
      expect(card(), findsNothing);
      await unmount(tester);
    });

    testWidgets('when no mail app takes the draft the second screen says so and keeps the card with the words',
        (tester) async {
      await pump(tester, both: true);
      await showTab(tester, ShellTab.synthesis);
      composer.result = false;
      await tester.enterText(find.byKey(FeedbackCard.fieldKey), 'Words that stay.');
      await tester.tap(find.byKey(FeedbackCard.sendKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text(SendFeedbackLink.couldNotOpenText), findsOneWidget);
      expect(card(), findsOneWidget);
      expect(feedback.answered, isFalse);
      expect(find.text('Words that stay.'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('it is not a hint', () {
    testWidgets('on this screen it is no hint either: none of the hints is stored when it is shown or answered',
        (tester) async {
      await pump(tester);
      expect(card(), findsOneWidget);
      await tester.tap(find.byKey(FeedbackCard.notNowKey));
      await tester.pumpAndSettle();
      expect(hints.stored, {...Hint.values});
      expect(hints.saves, 0);
      await unmount(tester);
    });
  });
}
