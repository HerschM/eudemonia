import 'package:eudaemonia/features/introduction/domain/introduction_content.dart';
import 'package:eudaemonia/features/introduction/presentation/introduction_view.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// FR11.41, user decision 2026-12-09 (`fold-start`): the Synthesis step of the first-run introduction
/// asks one optional line about what the person does, and every way out of the introduction hands the
/// cleaned line over once, before `onFinished`.
void main() {
  late List<String> events;

  const fieldKey = Key('introduction_work_field');
  final synthesisPage = IntroductionContent.steps.indexWhere((s) => s.kind == IntroductionStepKind.synthesis) + 1;

  Future<void> pump(
    WidgetTester tester, {
    bool withField = true,
    bool firstRun = true,
    Size size = const Size(360, 640),
  }) async {
    events = [];
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      MaterialApp(
        home: IntroductionView(
          firstRun: firstRun,
          onFinished: () => events.add('finished'),
          onAboutWork: withField ? (line) => events.add('work:$line') : null,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The keyboard of a small phone, 300 dp high: the view's bottom inset.
  Future<void> openKeyboard(WidgetTester tester) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
  }

  Future<void> begin(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('introduction_begin')));
    await tester.pumpAndSettle();
  }

  Future<void> next(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('introduction_next')));
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  /// Goes to page [page] (1 is the first step) with Next.
  Future<void> goToPage(WidgetTester tester, int page) async {
    await begin(tester);
    for (var i = 1; i < page; i++) {
      await next(tester);
    }
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.byKey(fieldKey));
    await tester.enterText(find.byKey(fieldKey), text);
    await tester.pump();
  }

  Future<void> finishWithButton(WidgetTester tester) async {
    for (var i = synthesisPage; i < IntroductionContent.steps.length; i++) {
      await next(tester);
    }
    await tester.tap(find.byKey(const Key('introduction_finish')));
    await tester.pump();
  }

  TextEditingController controllerOf(WidgetTester tester) =>
      tester.widget<TextField>(find.byKey(fieldKey)).controller!;

  group('the field', () {
    testWidgets('is on the Synthesis step only, under its text, with its caption, hint and note', (tester) async {
      await pump(tester);
      expect(find.byKey(fieldKey), findsNothing, reason: 'splash');
      await begin(tester);
      for (var page = 1; page <= IntroductionContent.steps.length; page++) {
        if (page == synthesisPage) {
          await tester.ensureVisible(find.byKey(fieldKey));
          expect(find.byKey(fieldKey), findsOneWidget);
          expect(find.text('What do you do? (optional)'), findsOneWidget);
          expect(find.text(IntroductionContent.workFieldCaption), findsOneWidget);
          expect(find.text('e.g. I run a small catering business'), findsOneWidget);
          expect(
            find.text('One line helps Eudae tell your work from the rest. You can change it later in Settings.'),
            findsOneWidget,
          );
          final field = tester.widget<TextField>(find.byKey(fieldKey));
          expect(field.maxLength, maxWorkLineLength);
          expect(field.maxLength, 80);
          expect(field.textInputAction, TextInputAction.done);
          expect(field.textCapitalization, TextCapitalization.sentences);
          expect(field.maxLines, 1);
          expect(field.decoration!.counterText, '', reason: 'the counter is hidden');
          // Under the step's body text.
          final body = tester.getRect(find.text(IntroductionContent.steps[synthesisPage - 1].body));
          expect(tester.getRect(find.text(IntroductionContent.workFieldCaption)).top, greaterThan(body.bottom));
          expect(tester.getRect(find.byKey(fieldKey)).top,
              greaterThan(tester.getRect(find.text(IntroductionContent.workFieldCaption)).bottom));
          expect(tester.getRect(find.text(IntroductionContent.workFieldNote)).top,
              greaterThan(tester.getRect(find.byKey(fieldKey)).bottom));
        } else {
          expect(find.byKey(fieldKey), findsNothing, reason: 'page $page');
        }
        if (page < IntroductionContent.steps.length) await next(tester);
      }
    });

    testWidgets('is not there without onAboutWork', (tester) async {
      await pump(tester, withField: false);
      await goToPage(tester, synthesisPage);
      expect(find.text(IntroductionContent.steps[synthesisPage - 1].title), findsOneWidget);
      expect(find.byKey(fieldKey), findsNothing);
      expect(find.text(IntroductionContent.workFieldCaption), findsNothing);
      expect(find.text(IntroductionContent.workFieldNote), findsNothing);
    });

    testWidgets('is not there in the replay, which hands nothing over', (tester) async {
      await pump(tester, withField: false, firstRun: false);
      await goToPage(tester, synthesisPage);
      expect(find.byKey(fieldKey), findsNothing);
      await finishWithButton(tester);
      expect(events, ['finished']);
    });

    testWidgets('keeps what was typed while paging back and forth', (tester) async {
      await pump(tester);
      await goToPage(tester, synthesisPage);
      await type(tester, 'I run a bakery');

      await next(tester);
      expect(find.byKey(fieldKey), findsNothing);
      await back(tester);
      expect(find.text(IntroductionContent.steps[synthesisPage - 1].title), findsOneWidget);
      expect(controllerOf(tester).text, 'I run a bakery');

      // And after going all the way back to the splash and forward again.
      for (var i = 0; i < synthesisPage; i++) {
        await back(tester);
      }
      expect(find.text(IntroductionContent.splashName), findsOneWidget);
      expect(events, isEmpty);
      await goToPage(tester, synthesisPage);
      await tester.ensureVisible(find.byKey(fieldKey));
      expect(controllerOf(tester).text, 'I run a bakery');
    });

    testWidgets('takes at most $maxWorkLineLength characters', (tester) async {
      await pump(tester);
      await goToPage(tester, synthesisPage);
      await type(tester, 'a' * 120);
      expect(controllerOf(tester).text.length, maxWorkLineLength);
    });
  });

  group('every way out hands the cleaned line over once, before onFinished', () {
    testWidgets('the finish button', (tester) async {
      await pump(tester);
      await goToPage(tester, synthesisPage);
      await type(tester, '  I run   a small catering business.  ');
      await finishWithButton(tester);
      expect(events, ['work:I run a small catering business', 'finished']);
    });

    testWidgets('Skip', (tester) async {
      await pump(tester);
      await goToPage(tester, synthesisPage);
      await type(tester, 'I teach piano!');
      await tester.tap(find.byKey(const Key('introduction_skip')));
      await tester.pump();
      expect(events, ['work:I teach piano', 'finished']);
    });

    testWidgets('Skip on a page before the field has the line typed earlier', (tester) async {
      await pump(tester);
      await goToPage(tester, synthesisPage);
      await type(tester, 'I teach piano');
      await back(tester);
      expect(find.byKey(fieldKey), findsNothing);
      await tester.tap(find.byKey(const Key('introduction_skip')));
      await tester.pump();
      expect(events, ['work:I teach piano', 'finished']);
    });

    testWidgets('back from the splash', (tester) async {
      await pump(tester);
      await goToPage(tester, synthesisPage);
      await type(tester, 'I repair bikes');
      for (var i = 0; i < synthesisPage; i++) {
        await back(tester);
      }
      expect(find.text(IntroductionContent.splashName), findsOneWidget);
      expect(events, isEmpty);
      await back(tester);
      expect(events, ['work:I repair bikes', 'finished']);
    });

    for (final text in ['', '   ', ' ... ?! ']) {
      testWidgets('nothing is handed over for the text "$text"', (tester) async {
        await pump(tester);
        await goToPage(tester, synthesisPage);
        await type(tester, text);
        await finishWithButton(tester);
        expect(events, ['finished']);
      });
    }

    testWidgets('nothing is handed over when the field was never reached', (tester) async {
      await pump(tester);
      await begin(tester);
      await tester.tap(find.byKey(const Key('introduction_skip')));
      await tester.pump();
      expect(events, ['finished']);
    });
  });

  group('with the keyboard open on a small phone', () {
    testWidgets('the splash does not overflow at 360x640 with a bottom view inset of 300', (tester) async {
      await pump(tester);
      await openKeyboard(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('no step overflows at 360x640 with a bottom view inset of 300, the field included', (tester) async {
      await pump(tester);
      await goToPage(tester, synthesisPage);
      await openKeyboard(tester);
      expect(tester.takeException(), isNull, reason: 'the Synthesis step');
      // The pages on both sides of it, with the keyboard still up.
      await next(tester);
      expect(tester.takeException(), isNull, reason: 'the step after');
      await back(tester);
      await back(tester);
      expect(tester.takeException(), isNull, reason: 'the step before');
    });

    testWidgets('focusing the field scrolls it into the part of the page the keyboard leaves', (tester) async {
      await pump(tester);
      await goToPage(tester, synthesisPage);
      await openKeyboard(tester);
      expect(tester.getRect(find.byKey(fieldKey)).bottom, greaterThan(640 - 300), reason: 'it starts under the keyboard');

      await tester.showKeyboard(find.byKey(fieldKey));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final rect = tester.getRect(find.byKey(fieldKey));
      final nextButton = tester.getRect(find.byKey(const Key('introduction_next')));
      expect(rect.top, greaterThanOrEqualTo(48), reason: 'below the Skip row');
      expect(rect.bottom, lessThanOrEqualTo(640 - 300), reason: 'above the keyboard');
      expect(rect.bottom, lessThanOrEqualTo(nextButton.top), reason: 'above the bar with the Next button');
      expect(rect.size.width, greaterThan(250));
    });

    testWidgets('typing a line and finishing with the keyboard open hands it over', (tester) async {
      await pump(tester);
      await goToPage(tester, synthesisPage);
      await openKeyboard(tester);
      await tester.showKeyboard(find.byKey(fieldKey));
      tester.testTextInput.enterText('I run a bakery');
      await tester.pumpAndSettle();
      await finishWithButton(tester);
      expect(events, ['work:I run a bakery', 'finished']);
    });
  });
}
