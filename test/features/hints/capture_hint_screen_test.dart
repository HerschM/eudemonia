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
import 'package:eudaemonia/features/hints/application/tips_tour.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/hints/presentation/connected_hint_bubble.dart';
import 'package:eudaemonia/features/hints/presentation/hint_texts.dart';
import 'package:eudaemonia/features/hints/presentation/tour_hint_bubble.dart';
import 'package:eudaemonia/features/home/application/shell_state.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/notes/presentation/thought_card.dart';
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
    // What native code says had waited for the app when this start of it began (`waitedWithoutApp`).
    int waited = 0,
    double textScale = 1.0,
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
        nativeCaptureChannelProvider.overrideWithValue(FakeNativeCaptureChannel()..waited = waited),
        captureInboxIngestorProvider.overrideWithValue(FakeCaptureInboxIngestor()),
        modelLifecycleManagerProvider.overrideWithValue(RecordingModelLifecycleManager()),
        queueItemsProvider.overrideWith(() => FakeQueueItemsNotifier(queue)),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const CaptureScreen(),
      ),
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

  // Round 8, answers r8-06 and r8-03 (user, 2026-12-12): the hint about the app having been closed, offered
  // after the first thought, when this start of the app found thoughts that had waited for it.
  group('the hint about the app having been closed', () {
    Finder closedBubble() => find.byKey(ConnectedHintBubble.keyOf(Hint.appWasClosed));
    const words =
        'Eudae writes notes while it stays in your recent apps. If you swipe it away, or Android closes it, that pauses until you open it again.';

    testWidgets('is shown under the newest thought with its text, in the words of the user, with a Got it', (tester) async {
      await pump(
        tester,
        thoughts: [thought('An older thought.', 1), thought('The newest thought.', 20)],
        dismissed: {Hint.firstThought},
        waited: 2,
      );

      expect(closedBubble(), findsOneWidget);
      expect(find.text(words), findsOneWidget);
      expect(tester.getTopLeft(closedBubble()).dy, greaterThan(tester.getBottomLeft(find.text('The newest thought.')).dy));
      expect(find.descendant(of: closedBubble(), matching: find.text('Got it')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('is due only when thoughts had waited for the app', (tester) async {
      await pump(tester, thoughts: [thought('A thought.', 1)], dismissed: {Hint.firstThought}, waited: 0);
      expect(closedBubble(), findsNothing);
      await unmount(tester);

      await pump(tester, thoughts: [thought('A thought.', 1)], dismissed: {Hint.firstThought}, waited: 1);
      expect(closedBubble(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('Got it dismisses it for good, and it is stored', (tester) async {
      await pump(tester, thoughts: [thought('A thought.', 1)], dismissed: {Hint.firstThought}, waited: 2);
      await tester.tap(find.byKey(ConnectedHintBubble.gotItKeyOf(Hint.appWasClosed)));
      await tester.pumpAndSettle();
      expect(closedBubble(), findsNothing);
      expect(hints.stored, {Hint.firstThought, Hint.appWasClosed});
      await unmount(tester);

      await pump(tester, thoughts: [thought('A thought.', 1)], reuseStore: true, waited: 2);
      expect(closedBubble(), findsNothing);
      await unmount(tester);
    });

    testWidgets('is not shown once dismissed, whatever had waited', (tester) async {
      await pump(
        tester,
        thoughts: [thought('A thought.', 1)],
        dismissed: {Hint.firstThought, Hint.appWasClosed},
        waited: 5,
      );
      expect(closedBubble(), findsNothing);
      expect(bubble(), findsNothing);
      await unmount(tester);
    });

    testWidgets('the first thought goes first, the next after it, on the next visit of the screen', (tester) async {
      await pump(tester, thoughts: [thought('A thought.', 1)], waited: 2);
      expect(bubble(), findsOneWidget);
      expect(closedBubble(), findsNothing, reason: 'one hint at a time');

      await tester.tap(bubble());
      await tester.pumpAndSettle();
      expect(bubble(), findsNothing);
      expect(closedBubble(), findsNothing, reason: 'one hint per visit: the next waits for the screen to be shown again');

      // The user goes to Synthesis and comes back.
      final container = ProviderScope.containerOf(tester.element(find.byType(CaptureScreen)));
      container.read(selectedShellTabProvider.notifier).select(ShellTab.synthesis);
      await tester.pumpAndSettle();
      container.read(selectedShellTabProvider.notifier).select(ShellTab.capture);
      await tester.pumpAndSettle();
      expect(closedBubble(), findsOneWidget);
      expect(hints.stored, {Hint.firstThought});
      await unmount(tester);
    });

    testWidgets('the next start of the app, with the first thought dismissed, offers it at once', (tester) async {
      await pump(tester, thoughts: [thought('A thought.', 1)], waited: 2);
      await tester.tap(bubble());
      await tester.pumpAndSettle();
      await unmount(tester);

      await pump(tester, thoughts: [thought('A thought.', 1)], reuseStore: true, waited: 2);
      expect(closedBubble(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('is not shown while Capture holds no thought with its text to put it under', (tester) async {
      await pump(tester, dismissed: {Hint.firstThought}, waited: 3);
      expect(closedBubble(), findsNothing);
      await unmount(tester);
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('fits a 360 dp wide screen at $scale times the text size, Got it inside the bubble', (tester) async {
        await pump(
          tester,
          thoughts: [thought('A thought.', 1)],
          dismissed: {Hint.firstThought},
          waited: 2,
          textScale: scale,
        );
        final box = tester.getRect(closedBubble());
        expect(box.left, greaterThanOrEqualTo(0));
        expect(box.right, lessThanOrEqualTo(360));
        final gotIt = tester.getRect(find.byKey(ConnectedHintBubble.gotItKeyOf(Hint.appWasClosed)));
        expect(gotIt.right, lessThanOrEqualTo(box.right));
        expect(gotIt.bottom, lessThanOrEqualTo(box.bottom));
        expect(tester.takeException(), isNull);
        await unmount(tester);
      });
    }
  });

  // TASK-157 (user decision 2026-12-13): while the tour of the tips is on, the screen of the tip shows that
  // tip's bubble in its place whatever was dismissed, and no ordinary hint is shown or dismissed.
  group('while the tour of the tips is on', () {
    Finder tourBubble(Hint tip) => find.byKey(TourHintBubble.keyOf(tip));

    TipsTourNotifier tour(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(CaptureScreen))).read(tipsTourProvider.notifier);

    Hint? tourTip(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(CaptureScreen))).read(tipsTourProvider);

    Future<void> start(WidgetTester tester, Hint tip) async {
      tour(tester).start(tip);
      await tester.pumpAndSettle();
    }

    void expectNoOrdinaryHint() {
      for (final h in Hint.values) {
        expect(find.byKey(ConnectedHintBubble.keyOf(h)), findsNothing, reason: h.id);
      }
    }

    testWidgets('shows the tip of the first thought under the newest thought that has its text, though it was dismissed',
        (tester) async {
      await pump(
        tester,
        thoughts: [thought('An older thought.', 1), thought('The newest thought.', 20)],
        dismissed: {...Hint.values},
      );
      expect(bubble(), findsNothing);
      await start(tester, Hint.firstThought);

      expect(tourBubble(Hint.firstThought), findsOneWidget);
      expect(find.text(hintText(Hint.firstThought).plain), findsOneWidget);
      final newest = tester.getRect(find.text('The newest thought.'));
      final box = tester.getRect(tourBubble(Hint.firstThought));
      expect(box.top, greaterThan(newest.bottom));
      expect(tester.getTopLeft(find.text('An older thought.')).dy, greaterThan(box.bottom),
          reason: 'the older thought is below the tip');
      expect(find.text('Tip 1 of 10'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('shows the tip about the app having been closed though no thought had waited and it was dismissed',
        (tester) async {
      await pump(tester, thoughts: [thought('A thought.', 1)], dismissed: {...Hint.values}, waited: 0);
      await start(tester, Hint.appWasClosed);
      expect(tourBubble(Hint.appWasClosed), findsOneWidget);
      expect(find.text(hintText(Hint.appWasClosed).plain), findsOneWidget);
      expect(tester.getTopLeft(tourBubble(Hint.appWasClosed)).dy, greaterThan(tester.getBottomLeft(find.text('A thought.')).dy));
      await unmount(tester);
    });

    testWidgets('shows no ordinary hint: the hint that would be due is not shown, and is back when the tour ends',
        (tester) async {
      await pump(tester, thoughts: [thought('A thought.', 1)], waited: 2);
      expect(bubble(), findsOneWidget, reason: 'due before the tour');

      await start(tester, Hint.appWasClosed);
      expect(bubble(), findsNothing);
      expectNoOrdinaryHint();
      expect(tourBubble(Hint.appWasClosed), findsOneWidget);

      tour(tester).end();
      await tester.pumpAndSettle();
      expect(tourBubble(Hint.appWasClosed), findsNothing);
      expect(bubble(), findsOneWidget, reason: 'nothing was dismissed: the first thought is due again');
      expect(hints.stored, isEmpty);
      expect(hints.saves, 0);
      await unmount(tester);
    });

    testWidgets('a tip of Synthesis shows nothing on Capture, and no ordinary hint either', (tester) async {
      await pump(tester, thoughts: [thought('A thought.', 1)], waited: 2);
      await start(tester, Hint.firstNote);
      for (final h in Hint.values) {
        expect(tourBubble(h), findsNothing, reason: h.id);
      }
      expectNoOrdinaryHint();
      await unmount(tester);
    });

    testWidgets('a tap on the tour\'s bubble dismisses nothing, changes no flag and stores nothing', (tester) async {
      await pump(tester, thoughts: [thought('A thought.', 1)], waited: 2);
      await start(tester, Hint.firstThought);
      await tester.tap(find.text(hintText(Hint.firstThought).plain));
      await tester.pumpAndSettle();

      expect(tourBubble(Hint.firstThought), findsOneWidget);
      expect(tourTip(tester), Hint.firstThought);
      expect(hints.stored, isEmpty);
      expect(hints.saves, 0);
      tour(tester).end();
      await tester.pumpAndSettle();
      expect(bubble(), findsOneWidget, reason: 'the first thought is still due: the tour dismissed nothing');
      await unmount(tester);
    });

    testWidgets('Next goes from the tip of the first thought to the one about the app having been closed, in the same place',
        (tester) async {
      await pump(tester, thoughts: [thought('A thought.', 1)], dismissed: {...Hint.values});
      await start(tester, Hint.firstThought);
      expect(find.byKey(TourHintBubble.nextKey), findsOneWidget);
      await tester.tap(find.byKey(TourHintBubble.nextKey));
      await tester.pumpAndSettle();

      expect(tourBubble(Hint.firstThought), findsNothing);
      expect(tourBubble(Hint.appWasClosed), findsOneWidget);
      expect(find.text('Tip 2 of 10'), findsOneWidget);
      expect(tester.getTopLeft(tourBubble(Hint.appWasClosed)).dy, greaterThan(tester.getBottomLeft(find.text('A thought.')).dy));
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('End tour removes the bubble, and the ordinary hints come back as they were', (tester) async {
      await pump(tester, thoughts: [thought('A thought.', 1)]);
      await start(tester, Hint.firstThought);
      await tester.tap(find.byKey(TourHintBubble.endKey));
      await tester.pumpAndSettle();
      expect(tourTip(tester), isNull);
      expect(tourBubble(Hint.firstThought), findsNothing);
      expect(bubble(), findsOneWidget);
      expect(hints.stored, isEmpty);
      await unmount(tester);
    });

    testWidgets('with no thought listed, its tip is at the top of the list area, under the permission banners',
        (tester) async {
      await pump(tester, dismissed: {...Hint.values});
      await start(tester, Hint.firstThought);

      expect(tourBubble(Hint.firstThought), findsOneWidget);
      final box = tester.getRect(tourBubble(Hint.firstThought));
      expect(box.top, lessThan(300), reason: 'at the top');
      expect(find.text('Tip 1 of 10'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('with only a thought that has no text yet, its tip is at the top as well', (tester) async {
      await pump(tester, thoughts: [thought('It failed.', 1, state: ThoughtState.failed)], dismissed: {...Hint.values});
      await start(tester, Hint.appWasClosed);
      expect(tourBubble(Hint.appWasClosed), findsOneWidget);
      expect(find.byType(ThoughtCard), findsOneWidget, reason: 'the failed thought is listed');
      expect(tester.getBottomLeft(tourBubble(Hint.appWasClosed)).dy, lessThanOrEqualTo(tester.getTopLeft(find.byType(ThoughtCard)).dy),
          reason: 'above the thought, which has no text to carry it');
      await unmount(tester);
    });

    testWidgets('takes the list back to the top when a step starts, so the bubble is in view', (tester) async {
      await pump(
        tester,
        thoughts: [for (var i = 1; i <= 14; i++) thought('Thought number $i. ${'More words. ' * 12}', i)],
        dismissed: {...Hint.values},
      );
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(find.textContaining('Thought number 14.'), findsNothing, reason: 'the newest is scrolled out of view');

      await start(tester, Hint.firstThought);
      await tester.pumpAndSettle();

      final box = tester.getRect(tourBubble(Hint.firstThought));
      expect(box.top, greaterThanOrEqualTo(0));
      expect(box.bottom, lessThanOrEqualTo(800));
      expect(find.textContaining('Thought number 14.'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('ordinary hints have no Next, and no caption', (tester) async {
      await pump(tester, thoughts: [thought('A thought.', 1)]);
      expect(bubble(), findsOneWidget);
      expect(find.text('Next'), findsNothing);
      expect(find.text('End tour'), findsNothing);
      expect(find.textContaining('Tip 1'), findsNothing);
      expect(find.text('Got it'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('the tip fits a 360 dp wide screen at 1.3 times the text size', (tester) async {
      await pump(tester, thoughts: [thought('A thought.', 1)], dismissed: {...Hint.values}, textScale: 1.3);
      await start(tester, Hint.firstThought);
      final box = tester.getRect(tourBubble(Hint.firstThought));
      expect(box.left, greaterThanOrEqualTo(0));
      expect(box.right, lessThanOrEqualTo(360));
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });
  });
}
