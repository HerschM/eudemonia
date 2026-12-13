import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/hints/application/hint_store.dart';
import 'package:eudaemonia/features/hints/application/tips_tour.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/hints/presentation/connected_hint_bubble.dart';
import 'package:eudaemonia/features/hints/presentation/hint_bubble.dart';
import 'package:eudaemonia/features/hints/presentation/hint_texts.dart';
import 'package:eudaemonia/features/hints/presentation/tour_hint_bubble.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_settings.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/theme/app_theme.dart';
import '../../previews/preview_test_harness.dart' show loadPhoneFonts;
import 'hint_test_support.dart';

/// The bubble of a tip on the tour (TASK-157): the tip's words, `Tip 3 of 10`, `End tour` and `Next`, or
/// `Done` on the last one; a tap on its body does nothing. Ordinary hints keep the buttons they have.
void main() {
  setUpAll(loadPhoneFonts);

  late ProviderContainer container;
  late MemoryDismissedHintsStore store;

  Future<void> pump(
    WidgetTester tester,
    Hint tip, {
    int thoughtsInNote = 2,
    bool mergeChipShown = true,
    double textScale = 1.0,
    SynthesisSettings? settings,
    bool startTour = true,
    List<FolderDefinition>? storedFolders,
    FolderSettingsNotifier Function()? folders,
  }) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    store = MemoryDismissedHintsStore();
    container = ProviderContainer(overrides: [
      dismissedHintsStoreProvider.overrideWithValue(store),
      synthesisSettingsStoreProvider.overrideWithValue(MemorySynthesisSettingsStore(settings)),
      folderStoreProvider.overrideWithValue(MemoryHintFolderStore(storedFolders)),
      if (folders != null) foldersProvider.overrideWith(folders),
    ]);
    addTearDown(container.dispose);
    await container.read(foldersProvider.notifier).loaded;
    if (startTour) container.read(tipsTourProvider.notifier).start(tip);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: SingleChildScrollView(
              child: TourHintBubble(tip: tip, thoughtsInNote: thoughtsInNote, mergeChipShown: mergeChipShown),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Finder bubble(Hint tip) => find.byKey(TourHintBubble.keyOf(tip));

  testWidgets('shows the words of the tip, as the Tips screen reads them', (tester) async {
    await pump(tester, Hint.mergeNotes);
    expect(bubble(Hint.mergeNotes), findsOneWidget);
    expect(find.text(hintText(Hint.mergeNotes).plain), findsOneWidget);
  });

  testWidgets('tells the numbers of the settings in the tip about automatic synthesis', (tester) async {
    await pump(tester, Hint.automaticSynthesis, settings: const SynthesisSettings(noteThreshold: 6, inactivityMinutes: 30));
    expect(find.textContaining('after 6 thoughts, or 30 minutes after the last one'), findsOneWidget);
  });

  testWidgets('tells the thoughts of the note it sits at in the tip about the first note', (tester) async {
    await pump(tester, Hint.firstNote, thoughtsInNote: 3);
    expect(find.textContaining('From 3 thoughts shows what you said.'), findsOneWidget);
    expect(find.textContaining('press Move Out'), findsOneWidget);
  });

  testWidgets('does not speak of Move Out for a note of one thought, nor of Merge when there is no such chip',
      (tester) async {
    await pump(tester, Hint.firstNote, thoughtsInNote: 1);
    expect(find.textContaining('From 1 thought shows what you said.'), findsOneWidget);
    expect(find.textContaining('Move Out'), findsNothing);

    await pump(tester, Hint.editOptions, mergeChipShown: false);
    expect(find.textContaining('Join it with another note.'), findsNothing);
    await pump(tester, Hint.editOptions);
    expect(find.textContaining('Join it with another note.'), findsOneWidget);
  });

  testWidgets('has a caption at the left of the button row, then End tour and Next at the right', (tester) async {
    await pump(tester, Hint.firstNote);
    expect(find.text('Tip 4 of 10'), findsOneWidget);
    expect(find.byKey(TourHintBubble.nextKey), findsOneWidget);
    expect(find.byKey(TourHintBubble.endKey), findsOneWidget);
    expect(find.byKey(TourHintBubble.doneKey), findsNothing);
    expect(find.text('Next'), findsOneWidget);
    expect(find.text('End tour'), findsOneWidget);

    final caption = tester.getRect(find.text('Tip 4 of 10'));
    final end = tester.getRect(find.byKey(TourHintBubble.endKey));
    final next = tester.getRect(find.byKey(TourHintBubble.nextKey));
    final box = tester.getRect(bubble(Hint.firstNote));
    expect(caption.right, lessThanOrEqualTo(end.left), reason: 'the caption is left of the buttons');
    expect(end.right, lessThanOrEqualTo(next.left), reason: 'End tour, then Next');
    expect(next.right, lessThanOrEqualTo(box.right));
    expect(next.right, greaterThan(box.right - 40), reason: 'Next is at the lower right');
    expect(next.bottom, greaterThan(box.bottom - 24));
    expect((caption.center.dy - next.center.dy).abs(), lessThan(8), reason: 'on the one row');
    // The number is the tip's own among the ten.
    expect(tipNumber(Hint.firstNote), 4);
  });

  testWidgets('the caption counts the tip among all of them: the first is 1, the last is 10', (tester) async {
    await pump(tester, Hint.firstThought);
    expect(find.text('Tip 1 of 10'), findsOneWidget);
    await pump(tester, Hint.workLine);
    expect(find.text('Tip 10 of 10'), findsOneWidget);
  });

  // `Done only` until 2026-12-13; since the user's "yes add the field and save option there" the last tip,
  // the one about work, may also carry `Save` (tested below).
  testWidgets('the last tip has Done, no Next and no End tour', (tester) async {
    await pump(tester, Hint.values.last);
    expect(find.byKey(TourHintBubble.doneKey), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    expect(find.byKey(TourHintBubble.nextKey), findsNothing);
    expect(find.byKey(TourHintBubble.endKey), findsNothing);
    expect(find.text('Next'), findsNothing);
    expect(find.text('End tour'), findsNothing);
    await tester.tap(find.byKey(TourHintBubble.doneKey));
    await tester.pump();
    expect(container.read(tipsTourProvider), isNull);
  });

  testWidgets('Next moves the tour to the next tip', (tester) async {
    await pump(tester, Hint.firstThought);
    await tester.tap(find.byKey(TourHintBubble.nextKey));
    await tester.pump();
    expect(container.read(tipsTourProvider), Hint.appWasClosed);
  });

  testWidgets('End tour ends the tour', (tester) async {
    await pump(tester, Hint.firstNote);
    await tester.tap(find.byKey(TourHintBubble.endKey));
    await tester.pump();
    expect(container.read(tipsTourProvider), isNull);
  });

  testWidgets('a tap on the body of the bubble does nothing: the tour stays, nothing is dismissed', (tester) async {
    await pump(tester, Hint.unreadDot);
    await tester.tap(find.text(hintText(Hint.unreadDot).plain));
    await tester.tap(find.byIcon(Icons.lightbulb_outline));
    await tester.pump();
    expect(container.read(tipsTourProvider), Hint.unreadDot);
    expect(store.stored, isEmpty);
    expect(store.saves, 0);
    expect(container.read(dismissedHintsProvider).dismissed, isEmpty);
  });

  // Until 2026-12-13 the tip about work showed only its words too. The user, asked whether it should carry
  // its field: "yes add the field and save option there."
  testWidgets('the tip about work has its field and Save, no Not now and no Got it; the tip about a folder shows only its words',
      (tester) async {
    await pump(tester, Hint.workLine);
    expect(find.byKey(TourHintBubble.workLineFieldKey), findsOneWidget);
    expect(find.text(workLineFieldHint), findsOneWidget);
    expect(find.byKey(TourHintBubble.workLineSaveKey), findsOneWidget);
    expect(find.text(workLineSaveLabel), findsOneWidget);
    expect(find.text(workLineNotNowLabel), findsNothing);
    expect(find.text(gotItLabel), findsNothing);
    expect(find.text('Tip 10 of 10'), findsOneWidget);
    expect(find.byKey(TourHintBubble.doneKey), findsOneWidget);
    final save = tester.getRect(find.byKey(TourHintBubble.workLineSaveKey));
    expect(save.height, greaterThanOrEqualTo(40));
    expect(save.right, lessThanOrEqualTo(tester.getRect(find.byKey(TourHintBubble.doneKey)).left),
        reason: 'Save, then Done');

    await pump(tester, Hint.folderDescription);
    expect(find.text(editDescriptionLabel), findsNothing);
    expect(find.text(gotItLabel), findsNothing);
    expect(find.text('Next'), findsOneWidget);
  });

  group('the line about work on the tour', () {
    late SpyFolders spy;

    Future<void> pumpWork(WidgetTester tester) async {
      spy = SpyFolders();
      await pump(tester, Hint.workLine, folders: () => spy);
    }

    testWidgets('Save keeps the cleaned line, dismisses the one-time hint that asks the same and ends the tour',
        (tester) async {
      await pumpWork(tester);
      await tester.enterText(find.byKey(TourHintBubble.workLineFieldKey), '  I run   a bakery. \n');
      await tester.tap(find.byKey(TourHintBubble.workLineSaveKey));
      await tester.pump();

      expect(spy.described, ['I run a bakery']);
      expect(container.read(dismissedHintsProvider).dismissed, {Hint.workLine});
      expect(container.read(tipsTourProvider), isNull);
    });

    testWidgets('Save with nothing typed keeps nothing, dismisses nothing and ends the tour', (tester) async {
      await pumpWork(tester);
      await tester.enterText(find.byKey(TourHintBubble.workLineFieldKey), '   ');
      await tester.tap(find.byKey(TourHintBubble.workLineSaveKey));
      await tester.pump();

      expect(spy.described, isEmpty);
      expect(container.read(dismissedHintsProvider).dismissed, isEmpty);
      expect(container.read(tipsTourProvider), isNull);
    });

    testWidgets('Done ends the tour and keeps nothing of what was typed', (tester) async {
      await pumpWork(tester);
      await tester.enterText(find.byKey(TourHintBubble.workLineFieldKey), 'I run a bakery');
      await tester.tap(find.byKey(TourHintBubble.doneKey));
      await tester.pump();

      expect(spy.described, isEmpty);
      expect(container.read(dismissedHintsProvider).dismissed, isEmpty);
      expect(container.read(tipsTourProvider), isNull);
    });

    testWidgets('a tap in the field, and typing, leave the tour where it is', (tester) async {
      await pumpWork(tester);
      await tester.tap(find.byKey(TourHintBubble.workLineFieldKey));
      await tester.enterText(find.byKey(TourHintBubble.workLineFieldKey), 'I run a bakery');
      await tester.pump();

      expect(container.read(tipsTourProvider), Hint.workLine);
      expect(spy.described, isEmpty);
    });

    testWidgets('really stored: the line becomes part of the description of Work', (tester) async {
      await pump(tester, Hint.workLine);
      await tester.enterText(find.byKey(TourHintBubble.workLineFieldKey), 'I run a bakery');
      await tester.tap(find.byKey(TourHintBubble.workLineSaveKey));
      await tester.pumpAndSettle();

      final work = container.read(foldersProvider).firstWhere((f) => f.name == workFolderName);
      expect(work.description, workDescriptionWith('I run a bakery'));
    });

    testWidgets('once Work has a description of the user\'s own there is no field and no Save: the words and Done',
        (tester) async {
      await pump(
        tester,
        Hint.workLine,
        storedFolders: [
          for (final f in defaultFolders)
            if (f.name == workFolderName) f.copyWith(description: 'My bakery, its orders and its staff.') else f,
        ],
      );

      expect(find.byType(TextField), findsNothing);
      expect(find.text(workLineSaveLabel), findsNothing);
      expect(find.text(hintText(Hint.workLine).plain), findsOneWidget);
      expect(find.byKey(TourHintBubble.doneKey), findsOneWidget);
    });
  });

  testWidgets('has the key of the tip, apart from the key of the ordinary hint, and is one HintBubble', (tester) async {
    await pump(tester, Hint.mergeNotes);
    expect(find.byType(HintBubble), findsOneWidget);
    expect(TourHintBubble.keyOf(Hint.mergeNotes), const Key('tour_hint_mergeNotes'));
    expect(TourHintBubble.nextKey, const Key('tour_next'));
    expect(TourHintBubble.endKey, const Key('tour_end'));
    expect(TourHintBubble.doneKey, const Key('tour_done'));
    expect(find.byKey(ConnectedHintBubble.keyOf(Hint.mergeNotes)), findsNothing);
  });

  group('an ordinary hint', () {
    testWidgets('keeps exactly the button it has: Got it, and no Next, no End tour, no caption', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(ProviderScope(
        overrides: [dismissedHintsStoreProvider.overrideWithValue(MemoryDismissedHintsStore())],
        child: const MaterialApp(home: Scaffold(body: ConnectedHintBubble(hint: Hint.mergeNotes))),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Got it'), findsOneWidget);
      expect(find.text('Next'), findsNothing);
      expect(find.text('End tour'), findsNothing);
      expect(find.textContaining('Tip '), findsNothing);
    });
  });

  group('at the narrowest phone, 360 dp, with text twice the size', () {
    for (final tip in [Hint.firstThought, Hint.editOptions, Hint.workLine, Hint.firstNote, Hint.folderDescription]) {
      testWidgets('${tip.id} has no overflow, every button is at least 40 dp high, and all of it is in the bubble',
          (tester) async {
        await pump(tester, tip, textScale: 2.0);
        expect(tester.takeException(), isNull);
        final box = tester.getRect(bubble(tip));
        expect(box.left, greaterThanOrEqualTo(0));
        expect(box.right, lessThanOrEqualTo(360));
        for (final key in [TourHintBubble.nextKey, TourHintBubble.endKey, TourHintBubble.doneKey]) {
          if (find.byKey(key).evaluate().isEmpty) continue;
          final r = tester.getRect(find.byKey(key));
          expect(r.height, greaterThanOrEqualTo(40), reason: '$key');
          expect(r.left, greaterThanOrEqualTo(box.left), reason: '$key');
          expect(r.right, lessThanOrEqualTo(box.right), reason: '$key');
          expect(r.bottom, lessThanOrEqualTo(box.bottom), reason: '$key');
        }
        final caption = tester.getRect(find.textContaining('Tip '));
        expect(caption.left, greaterThanOrEqualTo(box.left));
        expect(caption.right, lessThanOrEqualTo(box.right));
      });
    }

    testWidgets('the last tip fits as well', (tester) async {
      await pump(tester, Hint.values.last, textScale: 2.0);
      expect(tester.takeException(), isNull);
      final r = tester.getRect(find.byKey(TourHintBubble.doneKey));
      expect(r.height, greaterThanOrEqualTo(40));
      expect(r.right, lessThanOrEqualTo(tester.getRect(bubble(Hint.values.last)).right));
    });

    testWidgets('the buttons are at least 40 dp high at the ordinary text size too', (tester) async {
      await pump(tester, Hint.firstNote);
      expect(tester.getRect(find.byKey(TourHintBubble.nextKey)).height, greaterThanOrEqualTo(40));
      expect(tester.getRect(find.byKey(TourHintBubble.endKey)).height, greaterThanOrEqualTo(40));
    });
  });
}
