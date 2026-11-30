import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/theme/app_icons.dart';

/// The app's own mark (user decision 2026-11-30): one glyph of the icon font
/// `assets/fonts/AppLogoIcon.ttf`, used wherever the stock hub icon was.
void main() {
  test('the mark is glyph U+E900 of the font the pubspec declares', () {
    expect(AppIcons.mark.codePoint, 0xe900);
    expect(AppIcons.mark.fontFamily, 'AppLogoIcon');
    expect(File('assets/fonts/AppLogoIcon.ttf').existsSync(), isTrue);
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('- family: AppLogoIcon'));
    expect(pubspec, contains('- asset: assets/fonts/AppLogoIcon.ttf'));
  });

  test('no screen draws the stock hub icon any more', () {
    for (final root in ['lib', 'previews']) {
      for (final file in Directory(root).listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        expect(file.readAsStringSync().contains('Icons.hub'), isFalse, reason: file.path);
      }
    }
  });

  testWidgets('the glyph is really in the font, fills most of its box and is centred, so it turns about its centre',
      (tester) async {
    final bytes = File('assets/fonts/AppLogoIcon.ttf').readAsBytesSync();
    await tester.runAsync(() async {
      final loader = FontLoader('AppLogoIcon')..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
    });

    const size = 200.0;
    final boundary = GlobalKey();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: boundary,
            child: const Icon(AppIcons.mark, size: size, color: Color(0xFFFFFFFF)),
          ),
        ),
      ),
    );

    late ByteData pixels;
    await tester.runAsync(() async {
      final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await render.toImage();
      expect(image.width, size.toInt());
      pixels = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    });

    var inked = 0;
    var left = size.toInt(), top = size.toInt(), right = -1, bottom = -1;
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        if (pixels.getUint8((y * size.toInt() + x) * 4 + 3) < 128) continue;
        inked++;
        if (x < left) left = x;
        if (x > right) right = x;
        if (y < top) top = y;
        if (y > bottom) bottom = y;
      }
    }
    final coverage = inked / (size * size);
    // A missing glyph is drawn as a full square by the test font (coverage 1.0) or as nothing.
    expect(coverage, inInclusiveRange(0.10, 0.60), reason: 'a drawing, not a filled box and not empty');
    final extent = [right - left + 1, bottom - top + 1].reduce((a, b) => a > b ? a : b) / size;
    expect(extent, inInclusiveRange(0.80, 0.97), reason: 'fills about 92% of its box');
    // The hub is at the centre of the box; the outline's own box is within a few percent of it.
    expect((left + right + 1) / 2, closeTo(size / 2, size * 0.06));
    expect((top + bottom + 1) / 2, closeTo(size / 2, size * 0.06));
  });

  test('the launcher icon is the mark: adaptive layers on the Honey background, with a themed layer', () {
    const res = 'android/app/src/main/res';
    final adaptive = File('$res/mipmap-anydpi-v26/ic_launcher.xml').readAsStringSync();
    expect(adaptive, contains('<background android:drawable="@color/capture_background"/>'));
    expect(adaptive, contains('<foreground android:drawable="@drawable/ic_launcher_foreground"/>'));
    expect(adaptive, contains('<monochrome android:drawable="@drawable/ic_launcher_monochrome"/>'));
    expect(File('$res/drawable/ic_launcher_foreground.xml').readAsStringSync(), contains('android:fillColor="#E5C98A"'));
    expect(File('$res/drawable/ic_launcher_monochrome.xml').readAsStringSync(), contains('android:fillColor="#FFFFFF"'));
    expect(File('$res/values/colors.xml').readAsStringSync(), contains('<color name="capture_background">#FF151310</color>'));
    expect(File('android/app/src/main/AndroidManifest.xml').readAsStringSync(), contains('android:icon="@mipmap/ic_launcher"'));
  });
}
