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
}
