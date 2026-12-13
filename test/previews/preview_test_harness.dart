import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/theme/app_theme.dart';
import '../../previews/preview_entries.dart';
import '../../previews/preview_gallery.dart';

/// Pumps the preview gallery on a 360 dp phone (the narrowest the app supports) opened on [entry].
/// The mock world is built asynchronously, so this lets it fill before returning.
Future<void> pumpPreview(
  WidgetTester tester, {
  String entry = PreviewEntries.appId,
  Size size = const Size(360, 800),
  Duration settleTime = const Duration(milliseconds: 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(theme: AppTheme.darkTheme, home: PreviewGallery(initialEntryId: entry)));
  await settle(tester, settleTime);
}

/// Lets time pass in small steps. Not `pumpAndSettle`: the app has animations that never end (the
/// thinking indicator of a note being rewritten), and a thought is read after being on screen a while.
Future<void> settle(WidgetTester tester, [Duration time = const Duration(milliseconds: 900)]) async {
  for (var elapsed = 0; elapsed < time.inMilliseconds; elapsed += 100) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the gallery menu: one frame to start its transition, then long enough for it to finish.
Future<void> openMenu(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('preview_gallery_menu')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// Opens the gallery menu and picks the entry [id].
Future<void> pickEntry(WidgetTester tester, String id) async {
  await openMenu(tester);
  // With every entry the menu is taller than a phone-high window and scrolls: the entry is brought into view first.
  final item = find.byKey(Key('preview_entry_$id'));
  await tester.ensureVisible(item);
  await tester.pump();
  await tester.tap(item);
  await settle(tester, const Duration(milliseconds: 1200));
}

/// Ends the preview so no timer of the mock services outlives the test.
Future<void> leavePreview(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

/// Loads Roboto from the Flutter SDK (found through `FLUTTER_ROOT`, which `flutter test` sets) as the
/// app's font, so a test measures text as a phone draws it; the test font is about 1.7 times wider
/// and overflows rows that fit on a phone. Call from `setUpAll`. Leaves the test font when the SDK
/// files cannot be found.
Future<void> loadPhoneFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  final files = [for (final w in ['Regular', 'Medium', 'Bold']) File('$root/bin/cache/artifacts/material_fonts/Roboto-$w.ttf')];
  if (!files.every((f) => f.existsSync())) return;
  for (final family in ['Inter', 'Roboto']) {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await loader.load();
  }
}
