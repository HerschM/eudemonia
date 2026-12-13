import 'package:eudaemonia/features/introduction/domain/introduction_content.dart';
import 'package:eudaemonia/features/introduction/presentation/introduction_illustrations.dart';
import 'package:eudaemonia/features/introduction/presentation/introduction_view.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_texts.dart' show describeNoteOrigin;
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'package:eudaemonia/features/theme/app_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Synthesis step shows a real example in words (user request 2026-12-12, TASK-156): three thoughts
/// and the note Eudae wrote from them, in one drawing that plays for about 3.2 seconds.
void main() {
  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(360, 640),
    double textScale = 1.0,
    bool disableAnimations = false,
  }) async {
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
        home: IntroductionView(firstRun: true, onFinished: () {}),
      ),
    );
    await tester.pumpAndSettle();
  }

  final synthesisIndex = IntroductionContent.steps.indexWhere((s) => s.kind == IntroductionStepKind.synthesis);

  Future<void> tapNext(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('introduction_next')));
  }

  /// The splash, then `steps` steps forward, each settled.
  Future<void> goToStep(WidgetTester tester, int stepIndex, {bool settleLast = true}) async {
    await tester.tap(find.byKey(const Key('introduction_begin')));
    await tester.pumpAndSettle();
    for (var i = 0; i < stepIndex; i++) {
      await tapNext(tester);
      if (i < stepIndex - 1 || settleLast) await tester.pumpAndSettle();
    }
  }

  final drawing = find.byType(IntroductionIllustration);

  /// The opacity a widget is drawn with by the drawing's own fades (the page's parallax and fade while
  /// swiping are left out).
  double opacityOf(WidgetTester tester, Finder finder) {
    final inside = find.descendant(of: drawing, matching: find.byType(Opacity)).evaluate().map((e) => e.widget).toSet();
    var result = 1.0;
    for (final ancestor in find.ancestor(of: finder, matching: find.byType(Opacity)).evaluate()) {
      if (inside.contains(ancestor.widget)) result *= (ancestor.widget as Opacity).opacity;
    }
    return result;
  }

  Finder textInDrawing(String text) => find.descendant(of: drawing, matching: find.text(text));

  final thoughtTexts = [for (final t in IntroductionExample.thoughts) t.text];
  final noteTexts = [
    IntroductionExample.folder,
    IntroductionExample.noteTitle,
    IntroductionExample.noteText,
    IntroductionExample.noteHeading,
    ...IntroductionExample.noteTasks,
    IntroductionExample.noteOrigin,
  ];

  /// Every part of the example is drawn, and what the eye should rest on is fully opaque.
  void expectWholeExample(WidgetTester tester) {
    for (final text in [...thoughtTexts, ...noteTexts]) {
      expect(textInDrawing(text), findsOneWidget, reason: text);
    }
    for (final text in thoughtTexts) {
      expect(opacityOf(tester, textInDrawing(text)), greaterThanOrEqualTo(0.7), reason: 'a thought stays readable: $text');
    }
    for (final text in noteTexts) {
      expect(opacityOf(tester, textInDrawing(text)), 1.0, reason: text);
    }
    final mark = find.descendant(of: drawing, matching: find.byIcon(AppIcons.mark));
    expect(mark, findsOneWidget, reason: 'the connector');
    expect(opacityOf(tester, mark), 1.0, reason: 'the connector');
    expect(find.descendant(of: drawing, matching: find.byIcon(Icons.mic_rounded)), findsNWidgets(2), reason: 'two spoken thoughts');
    expect(find.descendant(of: drawing, matching: find.byIcon(AppIcons.writtenNote)), findsOneWidget, reason: 'one written thought');
  }

  group('the example is the one the writing pipeline wrote on 2026-12-12', () {
    test('its words are exactly these', () {
      expect(
        [for (final t in IntroductionExample.thoughts) (t.written, t.text)],
        [
          (false, "Mom's birthday is on the fourteenth."),
          (true, 'Book a table at that Italian place she likes'),
          (false, 'And order a cake. Chocolate, no nuts.'),
        ],
      );
      expect(IntroductionExample.folder, 'Personal');
      expect(IntroductionExample.noteTitle, "Mom's birthday");
      expect(IntroductionExample.noteText, "Mom's birthday is on the 14th.");
      expect(IntroductionExample.noteHeading, 'To do');
      expect(IntroductionExample.noteTasks, ['Book a table at the Italian place she likes.', 'Order a chocolate cake, no nuts.']);
    });

    test('the origin line is what the app says for the same number of thoughts', () {
      expect(IntroductionExample.noteOrigin, describeNoteOrigin(IntroductionExample.thoughts.length));
      expect(IntroductionExample.noteOrigin, 'From 3 thoughts');
    });

    test('the label read aloud is the whole example in one sentence', () {
      expect(
        IntroductionExample.semanticsLabel,
        "Example. Three thoughts: Mom's birthday is on the fourteenth. Book a table at that Italian place she likes. "
        "And order a cake. Chocolate, no nuts. Eudae's note, in the folder Personal: Mom's birthday. "
        "Mom's birthday is on the 14th. To do: Book a table at the Italian place she likes. "
        'Order a chocolate cake, no nuts.',
      );
    });
  });

  group('the room and the time the page gives each drawing', () {
    test('only the Synthesis step gets more room; every other step keeps its numbers', () {
      for (final kind in IntroductionStepKind.values) {
        if (kind == IntroductionStepKind.synthesis) continue;
        expect(introductionDrawingMaxHeight(kind, 1000), 260, reason: '$kind');
        expect(introductionDrawingMaxHeight(kind, 504), closeTo(0.36 * 504, 1e-9), reason: '$kind');
      }
      expect(introductionDrawingMaxHeight(IntroductionStepKind.synthesis, 1000), 330);
      expect(introductionDrawingMaxHeight(IntroductionStepKind.synthesis, 504), closeTo(0.45 * 504, 1e-9));
    });

    test('only the Synthesis drawing plays for about 3.2 seconds; the others keep 1.2', () {
      for (final kind in IntroductionStepKind.values) {
        expect(
          introductionDrawingDuration(kind),
          kind == IntroductionStepKind.synthesis ? const Duration(milliseconds: 3200) : const Duration(milliseconds: 1200),
          reason: '$kind',
        );
      }
    });
  });

  group('on the Synthesis step', () {
    testWidgets('after the entrance every word of the example is on screen and the grey bars are gone', (tester) async {
      await pump(tester);
      await goToStep(tester, synthesisIndex);
      expect(tester.takeException(), isNull);
      expectWholeExample(tester);

      // The old drawing: cards and a note made of grey bars (6 or 8 px high, 100 px or wider).
      final bars = find.descendant(
        of: drawing,
        matching: find.byWidgetPredicate((w) {
          if (w is! Container) return false;
          final c = w.constraints;
          return c != null && c.hasTightHeight && (c.maxHeight == 6 || c.maxHeight == 8) && c.hasTightWidth && c.maxWidth >= 100;
        }),
      );
      expect(bars, findsNothing);
    });

    testWidgets('with animations disabled the same holds after one pump', (tester) async {
      await pump(tester, disableAnimations: true);
      await goToStep(tester, synthesisIndex);
      await tester.pump();
      expectWholeExample(tester);
    });

    testWidgets('the entrance ends and nothing in it loops', (tester) async {
      await pump(tester);
      await goToStep(tester, synthesisIndex, settleLast: false);
      // pumpAndSettle throws when frames are still scheduled after its limit.
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 6));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('the thoughts appear one after another, then the note\'s lines; the page text does not wait for them', (tester) async {
      await pump(tester);
      await goToStep(tester, synthesisIndex - 1);
      final order = <Finder>[
        for (final text in thoughtTexts) textInDrawing(text),
        find.descendant(of: drawing, matching: find.byIcon(AppIcons.mark)),
        textInDrawing(IntroductionExample.noteTitle),
        textInDrawing(IntroductionExample.noteText),
        textInDrawing(IntroductionExample.noteHeading),
        for (final task in IntroductionExample.noteTasks) textInDrawing(task),
        textInDrawing(IntroductionExample.noteOrigin),
      ];
      final firstSeen = List<int>.filled(order.length, -1);
      var titleDone = -1;

      await tapNext(tester);
      for (var frame = 0; frame < 90; frame++) {
        await tester.pump(const Duration(milliseconds: 50));
        for (var i = 0; i < order.length; i++) {
          if (firstSeen[i] == -1 && order[i].evaluate().isNotEmpty && opacityOf(tester, order[i]) > 0.01) firstSeen[i] = frame;
        }
        final title = find.text(IntroductionContent.steps[synthesisIndex].title);
        final titleOpacity = find.ancestor(of: title, matching: find.byType(Opacity)).evaluate().fold<double>(
          1,
          (product, e) => product * (e.widget as Opacity).opacity,
        );
        if (titleDone == -1 && titleOpacity > 0.999) titleDone = frame;
      }

      for (var i = 0; i < order.length; i++) {
        expect(firstSeen[i], isNot(-1), reason: 'part $i appears');
        if (i > 0) expect(firstSeen[i], greaterThan(firstSeen[i - 1]), reason: 'part $i comes after part ${i - 1}');
      }
      expect(titleDone, isNot(-1));
      expect(titleDone, lessThan(firstSeen.last), reason: 'the title is finished before the note\'s last line appears');
      expect(firstSeen.last * 50, greaterThan(2000), reason: 'the last line comes late: the whole takes about 3.2 s');
      expectWholeExample(tester);
    });

    testWidgets('one label reads the example and the drawing has no other semantics node', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      await goToStep(tester, synthesisIndex);
      final label = find.bySemanticsLabel(IntroductionExample.semanticsLabel);
      expect(label, findsOneWidget);
      expect(tester.getSemantics(label).childrenCount, 0);
      // None of the example's words is a node of its own: the only node that speaks of the table is the label.
      for (final text in [...thoughtTexts, ...noteTexts]) {
        expect(find.bySemanticsLabel(text), findsNothing, reason: text);
      }
      expect(find.bySemanticsLabel(RegExp('Italian')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the other drawings stay hidden from screen readers', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      await tester.tap(find.byKey(const Key('introduction_begin')));
      await tester.pumpAndSettle();
      for (var i = 0; i < IntroductionContent.steps.length; i++) {
        if (i != synthesisIndex) {
          expect(find.bySemanticsLabel(RegExp('^Example')), findsNothing, reason: 'step ${i + 1}');
          expect(find.bySemanticsLabel(RegExp('In the app|On this phone|Works offline|Call the dentist')), findsNothing, reason: 'step ${i + 1}');
        }
        if (i < IntroductionContent.steps.length - 1) {
          await tapNext(tester);
          await tester.pumpAndSettle();
        }
      }
      handle.dispose();
    });

    testWidgets('nothing in the drawing can be tapped', (tester) async {
      await pump(tester);
      await goToStep(tester, synthesisIndex);
      for (final type in [Checkbox, InkWell, InkResponse, GestureDetector, TextButton, IconButton]) {
        expect(find.descendant(of: drawing, matching: find.byType(type)), findsNothing, reason: '$type');
      }
    });

    testWidgets('its words ignore the system text size; the page text does not', (tester) async {
      await pump(tester, textScale: 1.3);
      await goToStep(tester, synthesisIndex);
      final inDrawing = MediaQuery.textScalerOf(tester.element(textInDrawing(IntroductionExample.noteHeading)));
      expect(inDrawing.scale(12), 12);
      final onPage = MediaQuery.textScalerOf(tester.element(find.text(IntroductionContent.steps[synthesisIndex].title)));
      expect(onPage.scale(12), closeTo(15.6, 1e-9));
    });

    testWidgets('it has the card colours of the app and no field to type in', (tester) async {
      await pump(tester);
      await goToStep(tester, synthesisIndex);
      expect(find.descendant(of: drawing, matching: find.byType(TextField)), findsNothing);
      expect(
        find.descendant(
          of: drawing,
          matching: find.byWidgetPredicate(
            (w) => w is DecoratedBox && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).color == AppColors.surface,
          ),
        ),
        findsOneWidget,
        reason: 'the note is a card of the app',
      );
    });

    // The test font is about 1.7 times as wide as a phone's: two lines of the example wrap here that take
    // one line on a phone, so the drawing is 27 px taller here than there (296 against 269). The floor of 0.8 holds in the
    // phone's font (`introduction_synthesis_example_phone_font_test.dart`); in this widest case it was 0.8
    // and is 0.75 since the note has more air (user decision 2026-12-13: "the spacing of the synthesised
    // note needs to be improved. it looks very cramped up").
    for (final scale in [1.0, 1.3]) {
      testWidgets('at 360x640, text scale $scale, the drawing is scaled by at least 0.75 in the widest font and nothing overflows', (tester) async {
        await pump(tester, textScale: scale);
        await goToStep(tester, synthesisIndex);
        final natural = tester.getSize(drawing);
        expect(natural.width, 300);
        expect(natural.height, lessThanOrEqualTo(300));
        final rendered = tester.getBottomRight(drawing).dy - tester.getTopLeft(drawing).dy;
        // ignore: avoid_print
        print('360x640, text scale $scale: natural ${natural.height.toStringAsFixed(1)}, rendered ${rendered.toStringAsFixed(1)}, '
            'scale ${(rendered / natural.height).toStringAsFixed(3)}');
        expect(rendered / natural.height, greaterThanOrEqualTo(0.75));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('at 412x915 the drawing is shown at its natural size', (tester) async {
      await pump(tester, size: const Size(412, 915));
      await goToStep(tester, synthesisIndex);
      final natural = tester.getSize(drawing);
      final rendered = tester.getBottomRight(drawing).dy - tester.getTopLeft(drawing).dy;
      // ignore: avoid_print
      print('412x915: natural ${natural.height.toStringAsFixed(1)}, rendered ${rendered.toStringAsFixed(1)}');
      expect(rendered / natural.height, closeTo(1.0, 0.005));
      expect(tester.getBottomRight(drawing).dx - tester.getTopLeft(drawing).dx, closeTo(300, 1.5));
    });
  });
}
