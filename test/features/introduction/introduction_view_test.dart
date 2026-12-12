import 'package:eudaemonia/features/introduction/domain/introduction_content.dart';
import 'package:eudaemonia/features/introduction/presentation/introduction_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late int finished;

  Future<void> pump(
    WidgetTester tester, {
    bool firstRun = true,
    Size size = const Size(360, 640),
    double textScale = 1.0,
    bool disableAnimations = false,
  }) async {
    finished = 0;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: disableAnimations,
          ),
          child: child!,
        ),
        home: IntroductionView(firstRun: firstRun, onFinished: () => finished++),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> next(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('introduction_next')));
    await tester.pumpAndSettle();
  }

  Future<void> begin(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('introduction_begin')));
    await tester.pumpAndSettle();
  }

  double skipOpacity(WidgetTester tester) => tester
      .widget<AnimatedOpacity>(find.ancestor(of: find.byKey(const Key('introduction_skip')), matching: find.byType(AnimatedOpacity)))
      .opacity;

  testWidgets('the splash shows the name, the tagline and Begin', (tester) async {
    await pump(tester);
    expect(find.text(IntroductionContent.splashName), findsOneWidget);
    expect(find.text(IntroductionContent.splashTagline), findsOneWidget);
    expect(find.text('Begin'), findsOneWidget);
    expect(find.byKey(const Key('introduction_next')), findsNothing);
  });

  testWidgets('Begin goes to step 1, then Next walks all five steps', (tester) async {
    await pump(tester);
    await begin(tester);
    for (var i = 0; i < IntroductionContent.steps.length; i++) {
      final step = IntroductionContent.steps[i];
      // The first step has no label (user decision 2026-12-03).
      if (step.eyebrow case final eyebrow?) {
        expect(find.text(eyebrow.toUpperCase()), findsOneWidget, reason: 'step ${i + 1}');
      }
      expect(find.text(step.title), findsOneWidget, reason: 'step ${i + 1}');
      expect(find.text(step.body), findsOneWidget, reason: 'step ${i + 1}');
      if (i < IntroductionContent.steps.length - 1) await next(tester);
    }
    expect(find.byKey(const Key('introduction_next')), findsNothing);
    expect(find.byKey(const Key('introduction_finish')), findsOneWidget);
  });

  testWidgets('the indicator says which step it is on', (tester) async {
    await pump(tester);
    await begin(tester);
    expect(find.bySemanticsLabel('Step 1 of 5'), findsOneWidget);
    await next(tester);
    expect(find.bySemanticsLabel('Step 2 of 5'), findsOneWidget);
  });

  testWidgets('Skip is shown on the splash and steps 1 to 4, and is gone on the last', (tester) async {
    await pump(tester);
    expect(skipOpacity(tester), 1);
    await begin(tester);
    for (var i = 0; i < 4; i++) {
      expect(skipOpacity(tester), 1, reason: 'step ${i + 1}');
      if (i < 3) await next(tester);
    }
    await next(tester);
    expect(skipOpacity(tester), 0);
    await tester.tap(find.byKey(const Key('introduction_skip')), warnIfMissed: false);
    await tester.pump();
    expect(finished, 0, reason: 'Skip cannot be tapped on the last step');
  });

  testWidgets('Skip calls onFinished once', (tester) async {
    await pump(tester);
    await begin(tester);
    await tester.tap(find.byKey(const Key('introduction_skip')));
    await tester.pump();
    expect(finished, 1);
  });

  testWidgets('the finish button calls onFinished once; first run offers Set up Eudae and the Android note', (tester) async {
    await pump(tester);
    await begin(tester);
    for (var i = 0; i < 4; i++) {
      await next(tester);
    }
    expect(find.text('Set up Eudae'), findsOneWidget);
    expect(find.text(IntroductionContent.androidNote), findsOneWidget);
    await tester.tap(find.byKey(const Key('introduction_finish')));
    await tester.pump();
    expect(finished, 1);
  });

  testWidgets('replay says Done and has no Android note', (tester) async {
    await pump(tester, firstRun: false);
    await begin(tester);
    for (var i = 0; i < 4; i++) {
      await next(tester);
    }
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Set up Eudae'), findsNothing);
    expect(find.text(IntroductionContent.androidNote), findsNothing);
  });

  testWidgets('system back goes one page back, and on the splash finishes', (tester) async {
    await pump(tester);
    await begin(tester);
    await next(tester);
    expect(find.text(IntroductionContent.steps[1].title), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(IntroductionContent.steps[0].title), findsOneWidget);
    expect(finished, 0);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(IntroductionContent.splashName), findsOneWidget);
    expect(finished, 0);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(finished, 1);
  });

  testWidgets('swiping changes the page', (tester) async {
    await pump(tester);
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text(IntroductionContent.steps[0].title), findsOneWidget);
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('nothing overflows at 360x640 with text scale $scale on any page', (tester) async {
      await pump(tester, textScale: scale);
      expect(tester.takeException(), isNull, reason: 'splash');
      await begin(tester);
      for (var i = 0; i < IntroductionContent.steps.length; i++) {
        expect(tester.takeException(), isNull, reason: 'step ${i + 1}');
        if (i < IntroductionContent.steps.length - 1) await next(tester);
      }
    });
  }

  // Round 8, decision 9: the question about what the person does is not asked in the introduction.
  for (final scale in [1.0, 1.3]) {
    testWidgets('no step shows a text field, the last one included, and none overflows at 360x640, text scale $scale',
        (tester) async {
      await pump(tester, textScale: scale);
      expect(find.byType(TextField), findsNothing, reason: 'splash');
      await begin(tester);
      for (var i = 0; i < IntroductionContent.steps.length; i++) {
        expect(find.byType(TextField), findsNothing, reason: 'step ${i + 1}');
        expect(find.byType(EditableText), findsNothing, reason: 'step ${i + 1}');
        expect(find.textContaining('What do you do'), findsNothing, reason: 'step ${i + 1}');
        expect(tester.takeException(), isNull, reason: 'step ${i + 1}');
        if (i < IntroductionContent.steps.length - 1) await next(tester);
      }
      expect(find.byKey(const Key('introduction_finish')), findsOneWidget, reason: 'the last step');
    });
  }

  testWidgets('with animations disabled the splash is fully visible after one pump', (tester) async {
    finished = 0;
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: IntroductionView(firstRun: true, onFinished: () {}),
      ),
    );
    await tester.pump();
    for (final text in [IntroductionContent.splashName, IntroductionContent.splashTagline, 'Begin']) {
      final opacities = tester.widgetList<Opacity>(find.ancestor(of: find.text(text), matching: find.byType(Opacity)));
      expect(opacities, isNotEmpty);
      expect(opacities.every((o) => o.opacity == 1), isTrue, reason: text);
    }
  });
}
