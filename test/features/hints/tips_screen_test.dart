import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/hints/application/hint_store.dart';
import 'package:eudaemonia/features/hints/application/tips_tour.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/hints/presentation/hint_bubble.dart';
import 'package:eudaemonia/features/hints/presentation/hint_texts.dart';
import 'package:eudaemonia/features/hints/presentation/tips_screen.dart';
import 'package:eudaemonia/features/home/application/shell_state.dart';
import 'package:eudaemonia/features/settings/presentation/tips_link.dart';
import 'package:eudaemonia/features/settings/settings_screen.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_settings.dart';
import 'package:eudaemonia/features/theme/app_theme.dart';
import '../../previews/preview_test_harness.dart' show loadPhoneFonts;
import '../settings/settings_test_harness.dart';
import 'hint_test_support.dart';

/// Tips, a link in Settings under `Show introduction` that lists every hint again (Round 8, decision 10):
/// static, nothing to dismiss, and it does not bring a dismissed hint back.
void main() {
  setUpAll(loadPhoneFonts);

  group('the link in Settings', () {
    setUp(mockHardwareChannel);

    testWidgets('sits directly under Show introduction, above Send feedback, in the same look', (tester) async {
      await pumpSettingsScreen(tester, height: 4000);

      expect(find.byKey(const Key('settings_tips_link')), findsOneWidget);
      expect(find.text('Tips'), findsOneWidget);
      final intro = tester.getRect(find.byKey(const Key('settings_introduction_link')));
      final tips = tester.getRect(find.byKey(const Key('settings_tips_link')));
      final feedback = tester.getRect(find.byKey(const Key('settings_send_feedback_link')));
      expect(tips.top, greaterThanOrEqualTo(intro.bottom));
      expect(feedback.top, greaterThanOrEqualTo(tips.bottom));
      expect(tips.top - intro.bottom, lessThan(8), reason: 'directly under it');
      final style = (tester.widget<Text>(find.text('Tips')).style)!;
      final introStyle = tester.widget<Text>(find.text('Show introduction')).style!;
      expect(style.fontSize, introStyle.fontSize);
      await unmountScreen(tester);
    });

    testWidgets('opens the Tips screen, and back returns to Settings', (tester) async {
      await pumpSettingsScreen(tester, height: 4000);
      await tester.tap(find.byKey(const Key('settings_tips_link')));
      await tester.pumpAndSettle();

      expect(find.byType(TipsScreen), findsOneWidget);
      await tester.tap(find.byKey(const Key('tips_back_button')));
      await tester.pumpAndSettle();
      expect(find.byType(TipsScreen), findsNothing);
      expect(find.byType(SettingsScreen), findsOneWidget);
      await unmountScreen(tester);
    });
  });

  group('the Tips screen', () {
    late MemoryDismissedHintsStore store;

    Future<void> pump(
      WidgetTester tester, {
      Set<Hint> dismissed = const {},
      SynthesisSettings? settings,
      Size size = const Size(360, 640),
      double textScale = 1.0,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      store = MemoryDismissedHintsStore(dismissed);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          dismissedHintsStoreProvider.overrideWithValue(store),
          synthesisSettingsStoreProvider.overrideWithValue(MemorySynthesisSettingsStore(settings)),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const TipsScreen(),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('lists the words of every hint, each under its own short heading, in the order they are offered',
        (tester) async {
      await pump(tester, size: const Size(360, 5000));

      expect(find.text('Tips'), findsOneWidget, reason: 'the title');
      double? previous;
      for (final hint in Hint.values) {
        final heading = find.text(hintHeading(hint));
        expect(heading, findsOneWidget, reason: hint.id);
        final words = find.text(hintText(hint).plain);
        expect(words, findsOneWidget, reason: hint.id);
        final top = tester.getTopLeft(heading).dy;
        expect(tester.getTopLeft(words).dy, greaterThan(top), reason: 'the words are under their heading');
        if (previous != null) expect(top, greaterThan(previous), reason: 'in the order of the hints');
        previous = top;
      }
      expect(tester.takeException(), isNull);
    });

    // Round 8, answers r8-06 and r8-03 (user, 2026-12-12): the tenth hint is listed like every other one.
    testWidgets('lists the hint about the app having been closed, after the first thought, with no Got it', (tester) async {
      await pump(tester, size: const Size(360, 5000));

      final heading = find.text('When the app was closed');
      final words = find.text(
          'Eudae writes notes while it stays in your recent apps. If you swipe it away, or Android closes it, that pauses until you open it again.');
      expect(heading, findsOneWidget);
      expect(words, findsOneWidget);
      expect(tester.getTopLeft(heading).dy, greaterThan(tester.getTopLeft(find.text(hintHeading(Hint.firstThought))).dy));
      expect(tester.getTopLeft(heading).dy, lessThan(tester.getTopLeft(find.text(hintHeading(Hint.automaticSynthesis))).dy));
      expect(find.byKey(const Key('tip_appWasClosed')), findsOneWidget);
      expect(find.text('Got it'), findsNothing);
    });

    testWidgets('shows the longest variants of the hints that have two: two thoughts and the Merge chip', (tester) async {
      await pump(tester, size: const Size(360, 5000));
      expect(find.textContaining('From 2 thoughts shows what you said. If you want to shift a thought to a separate note, press Move Out on Edit screen for individual thoughts.'),
          findsOneWidget);
      expect(find.textContaining('Merge: Join it with another note.'), findsOneWidget);
    });

    testWidgets('tells the numbers of the settings in the hint about automatic synthesis', (tester) async {
      await pump(tester, size: const Size(360, 5000), settings: const SynthesisSettings(noteThreshold: 6, inactivityMinutes: 30));
      expect(find.textContaining('after 6 thoughts, or 30 minutes after the last one'), findsOneWidget);
    });

    testWidgets('dismisses nothing: a tap on a hint stores nothing, and it has no field and no button of an ordinary hint',
        (tester) async {
      await pump(tester, size: const Size(360, 5000));
      await tester.tap(find.text(hintText(Hint.unreadDot).plain));
      await tester.tap(find.text(hintText(Hint.workLine).plain));
      await tester.pump();
      expect(store.stored, isEmpty);
      expect(store.saves, 0);
      expect(find.byType(TextField), findsNothing);
      expect(find.text(editDescriptionLabel), findsNothing);
      expect(find.text(workLineSaveLabel), findsNothing);
      expect(find.text(workLineNotNowLabel), findsNothing);
      expect(find.text('Got it'), findsNothing, reason: 'nothing to dismiss here');
      expect(find.byType(HintBubble), findsNWidgets(Hint.values.length));
    });

    testWidgets('does not reset what was dismissed, and lists a dismissed hint all the same', (tester) async {
      await pump(tester, size: const Size(360, 5000), dismissed: {Hint.firstThought, Hint.workLine});
      expect(find.text(hintText(Hint.firstThought).plain), findsOneWidget);
      expect(find.text(hintText(Hint.workLine).plain), findsOneWidget);
      expect(store.stored, {Hint.firstThought, Hint.workLine});
      expect(store.saves, 0);
    });

    // TASK-157 (user decision 2026-12-13): the tips are a guided tour; this screen is where it begins.
    testWidgets('says at the top that a tap on a tip shows it in its place in the app', (tester) async {
      await pump(tester, size: const Size(360, 5000));
      expect(tipsIntroLine, 'Tap a tip to see it in its place in the app.');
      expect(find.text('Tap a tip to see it in its place in the app.'), findsOneWidget);
      expect(tester.getTopLeft(find.text(tipsIntroLine)).dy, lessThan(tester.getTopLeft(find.text(hintHeading(Hint.firstThought))).dy));
      expect(tester.getTopLeft(find.text(tipsIntroLine)).dy, lessThan(120), reason: 'directly under the title');
    });

    testWidgets('gives every bubble a Show me at its lower right, at least 40 dp high', (tester) async {
      await pump(tester, size: const Size(360, 5000));
      expect(showMeLabel, 'Show me');
      expect(find.text('Show me'), findsNWidgets(Hint.values.length));
      for (final hint in Hint.values) {
        final button = find.byKey(Key('tip_show_me_${hint.id}'));
        expect(button, findsOneWidget, reason: hint.id);
        expect(find.descendant(of: find.byKey(Key('tip_${hint.id}')), matching: button), findsOneWidget, reason: hint.id);
        final box = tester.getRect(find.byKey(Key('tip_${hint.id}')));
        final r = tester.getRect(button);
        expect(r.height, greaterThanOrEqualTo(40), reason: hint.id);
        expect(r.right, lessThanOrEqualTo(box.right), reason: hint.id);
        expect(r.right, greaterThan(box.right - 40), reason: hint.id);
        expect(r.bottom, greaterThan(box.bottom - 24), reason: hint.id);
      }
    });

    testWidgets('has no tour on until a tip is tapped, and the back arrow starts none', (tester) async {
      await pump(tester);
      final container = ProviderScope.containerOf(tester.element(find.byType(TipsScreen)));
      expect(container.read(tipsTourProvider), isNull);
      await tester.tap(find.byKey(const Key('tips_back_button')));
      await tester.pumpAndSettle();
      expect(container.read(tipsTourProvider), isNull);
    });

    testWidgets('fits the width of a 360 phone at twice the text size, with every Show me at least 40 dp high', (tester) async {
      await pump(tester, size: const Size(360, 9000), textScale: 2.0);
      expect(tester.takeException(), isNull);
      for (final hint in Hint.values) {
        final box = tester.getRect(find.byKey(Key('tip_${hint.id}')));
        final r = tester.getRect(find.byKey(Key('tip_show_me_${hint.id}')));
        expect(box.right, lessThanOrEqualTo(360), reason: hint.id);
        expect(r.height, greaterThanOrEqualTo(40), reason: hint.id);
        expect(r.right, lessThanOrEqualTo(box.right), reason: hint.id);
      }
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('fits the width of a 360 phone at $scale times the text size, every hint down to the last', (tester) async {
        await pump(tester, size: const Size(360, 6000), textScale: scale);
        expect(tester.takeException(), isNull);
        final bubbles = tester.widgetList<HintBubble>(find.byType(HintBubble)).toList();
        expect(bubbles, hasLength(Hint.values.length));
        for (final w in bubbles) {
          final r = tester.getRect(find.byWidget(w));
          expect(r.left, greaterThanOrEqualTo(0));
          expect(r.right, lessThanOrEqualTo(360));
        }
      });
    }
  });
  /// The tour begins here: a tap on a tip, or its `Show me`, starts the tour at that tip and brings the shell
  /// back (Tips and Settings closed). A stand-in for the shell is the first route, Settings is pushed over it
  /// and Tips over Settings, as the app does.
  group('starting the tour', () {
    late MemoryDismissedHintsStore store;
    late ProviderContainer container;

    Future<void> pumpFromShell(WidgetTester tester, {double textScale = 1.0}) async {
      tester.view.physicalSize = const Size(360, 5000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      store = MemoryDismissedHintsStore({Hint.firstThought});
      container = ProviderContainer(overrides: [
        dismissedHintsStoreProvider.overrideWithValue(store),
        synthesisSettingsStoreProvider.overrideWithValue(MemorySynthesisSettingsStore()),
      ]);
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('the shell'),
                    TextButton(
                      key: const Key('open_settings_stand_in'),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const Scaffold(body: Center(child: TipsLink())),
                        ),
                      ),
                      child: const Text('settings'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.byKey(const Key('open_settings_stand_in')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_tips_link')));
      await tester.pumpAndSettle();
      expect(find.byType(TipsScreen), findsOneWidget);
    }

    void expectBackOnTheShell(WidgetTester tester) {
      expect(find.byType(TipsScreen), findsNothing, reason: 'Tips is closed');
      expect(find.byKey(const Key('settings_tips_link')), findsNothing, reason: 'Settings is closed');
      expect(find.text('the shell'), findsOneWidget, reason: 'the shell is on screen');
    }

    testWidgets('Show me starts the tour at that tip, selects the tab of its screen and closes Tips and Settings',
        (tester) async {
      await pumpFromShell(tester);
      await tester.tap(find.byKey(const Key('tip_show_me_firstNote')));
      await tester.pumpAndSettle();

      expect(container.read(tipsTourProvider), Hint.firstNote);
      expect(container.read(selectedShellTabProvider), ShellTab.synthesis);
      expectBackOnTheShell(tester);
    });

    testWidgets('a tap on the bubble does the same, for a tip of Capture as well', (tester) async {
      await pumpFromShell(tester);
      await tester.tap(find.text(hintText(Hint.appWasClosed).plain));
      await tester.pumpAndSettle();

      expect(container.read(tipsTourProvider), Hint.appWasClosed);
      expect(container.read(selectedShellTabProvider), ShellTab.capture);
      expectBackOnTheShell(tester);
    });

    testWidgets('starts the tour once, and changes nothing the user dismissed or stored', (tester) async {
      await pumpFromShell(tester);
      final seen = <Hint?>[];
      container.listen(tipsTourProvider, (_, tip) => seen.add(tip));
      await tester.tap(find.byKey(const Key('tip_show_me_workLine')));
      await tester.pumpAndSettle();

      expect(seen, [Hint.workLine], reason: 'the Show me and the tap on the bubble are one start');
      expect(store.stored, {Hint.firstThought});
      expect(store.saves, 0);
    });

    testWidgets('a tip already dismissed is started all the same: nothing is brought back, nothing needed', (tester) async {
      await pumpFromShell(tester);
      await tester.tap(find.byKey(const Key('tip_show_me_firstThought')));
      await tester.pumpAndSettle();
      expect(container.read(tipsTourProvider), Hint.firstThought);
      expect(store.stored, {Hint.firstThought});
    });
  });
}
