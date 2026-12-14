import 'package:eudaemonia/features/introduction/domain/introduction_content.dart';
import 'package:eudaemonia/features/introduction/presentation/introduction_illustrations.dart';
import 'package:eudaemonia/features/introduction/presentation/introduction_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../home/shell_test_harness.dart' show loadRealFonts;

/// The size of the Synthesis step's example as a phone draws it (Roboto, not the test font, which is
/// about 1.7 times as wide and wraps two of its lines). In its own file: a loaded font stays loaded for
/// every test of a file.
void main() {
  late bool phoneFont;

  setUpAll(() async => phoneFont = await loadRealFonts());

  final drawing = find.byType(IntroductionIllustration);
  final synthesisIndex = IntroductionContent.steps.indexWhere((s) => s.kind == IntroductionStepKind.synthesis);

  Future<void> showSynthesisStep(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: IntroductionView(firstRun: true, onFinished: () {})));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('introduction_begin')));
    await tester.pumpAndSettle();
    for (var i = 0; i < synthesisIndex; i++) {
      await tester.tap(find.byKey(const Key('introduction_next')));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('at 360x640 in the phone\'s font the drawing is scaled by at least 0.8', (tester) async {
    if (!phoneFont) return markTestSkipped('the Flutter SDK\'s Roboto files were not found');
    await showSynthesisStep(tester, const Size(360, 640));

    final natural = tester.getSize(drawing);
    final rendered = tester.getBottomRight(drawing).dy - tester.getTopLeft(drawing).dy;
    // ignore: avoid_print
    print('360x640, phone font: natural ${natural.height.toStringAsFixed(1)}, rendered ${rendered.toStringAsFixed(1)}, '
        'scale ${(rendered / natural.height).toStringAsFixed(3)}');
    expect(natural.width, 300);
    expect(rendered / natural.height, greaterThanOrEqualTo(0.8));
    expect(tester.takeException(), isNull);
  });

  testWidgets('at 360x800 and at 412x915 in the phone\'s font it is shown at its natural size', (tester) async {
    if (!phoneFont) return markTestSkipped('the Flutter SDK\'s Roboto files were not found');
    for (final size in const [Size(360, 800), Size(412, 915)]) {
      await showSynthesisStep(tester, size);
      final natural = tester.getSize(drawing);
      final rendered = tester.getBottomRight(drawing).dy - tester.getTopLeft(drawing).dy;
      // ignore: avoid_print
      print('${size.width.toInt()}x${size.height.toInt()}, phone font: natural ${natural.height.toStringAsFixed(1)}, '
          'rendered ${rendered.toStringAsFixed(1)}');
      expect(rendered / natural.height, closeTo(1.0, 0.005), reason: '$size');
      await tester.pumpWidget(const SizedBox());
    }
  });
  // The user, 2026-12-14, on the store picture taken at 411 x 731: "The spacing between the word synthesis
  // and the note generated ... is very less. however on my phone it looks fine." On a short screen the
  // example fills its room, and the word under it stood right against the note.
  group('the room between the example and the text under it', () {
    final body = find.text(IntroductionContent.steps[synthesisIndex].body);
    final eyebrow = find.text(IntroductionContent.steps[synthesisIndex].eyebrow!.toUpperCase());
    final page = find.byType(SingleChildScrollView);

    testWidgets('on a short screen the word starts at least the gap under the note, and the example keeps its size',
        (tester) async {
      if (!phoneFont) return markTestSkipped('the Flutter SDK\'s Roboto files were not found');
      for (final size in const [Size(360, 640), Size(411, 731)]) {
        await showSynthesisStep(tester, size);
        final example = tester.getRect(drawing);
        expect(introductionDrawingGap, 24);
        expect(tester.getRect(eyebrow).top - example.bottom, closeTo(introductionDrawingGap, 0.5), reason: '$size');
        // The same gap above it: the example is still in the middle of its room.
        expect(example.top - tester.getRect(page.last).top, closeTo(introductionDrawingGap, 0.5), reason: '$size');
        // The gap is not taken from the example: it is as tall as the page allowed before.
        final pageHeight = tester.getSize(page.last).height;
        expect(example.height, closeTo(introductionDrawingMaxHeight(IntroductionStepKind.synthesis, pageHeight), 1.5),
            reason: '$size');
        // And the text still ends on the page: nothing has to be scrolled to.
        expect(tester.getRect(body).bottom, lessThanOrEqualTo(tester.getRect(page.last).bottom), reason: '$size');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('on a tall screen nothing moves: the example is in the middle of its room and the word starts where the room ends',
        (tester) async {
      if (!phoneFont) return markTestSkipped('the Flutter SDK\'s Roboto files were not found');
      for (final size in const [Size(411, 869), Size(412, 915)]) {
        await showSynthesisStep(tester, size);
        final pageRect = tester.getRect(page.last);
        final room = 0.45 * pageRect.height;
        final example = tester.getRect(drawing);
        expect(tester.getRect(eyebrow).top, closeTo(pageRect.top + room, 0.5), reason: '$size');
        expect(example.center.dy, closeTo(pageRect.top + room / 2, 0.5), reason: '$size');
        expect(tester.getRect(eyebrow).top - example.bottom, greaterThan(introductionDrawingGap), reason: '$size');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('every other step keeps at least the gap too, on the smallest screen', (tester) async {
      if (!phoneFont) return markTestSkipped('the Flutter SDK\'s Roboto files were not found');
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(home: IntroductionView(firstRun: true, onFinished: () {})));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('introduction_begin')));
      await tester.pumpAndSettle();
      for (var i = 0; i < IntroductionContent.steps.length; i++) {
        final step = IntroductionContent.steps[i];
        final title = tester.getRect(find.text(step.title));
        final example = tester.getRect(drawing.hitTestable().first);
        expect(title.top - example.bottom, greaterThanOrEqualTo(introductionDrawingGap - 0.5), reason: step.title);
        expect(tester.takeException(), isNull);
        if (i < IntroductionContent.steps.length - 1) {
          await tester.tap(find.byKey(const Key('introduction_next')));
          await tester.pumpAndSettle();
        }
      }
    });
  });
}
