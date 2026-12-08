import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/home/presentation/main_navigation_shell.dart';
import '../../previews/main_preview.dart';
import '../../previews/preview_entries.dart';
import '../../previews/preview_gallery.dart';
import 'preview_test_harness.dart';

/// The gallery of the previews. Owner, 2026-12-08, after opening the previews: "The UI is all mix and
/// match of old and new UI. Wouldn't it be just a copy paste from the production pages to the
/// preview pages to get the UX updated to the latest UX we already have? Do that so that it's easy
/// and better to view." The gallery therefore shows the app itself; this file is about the gallery
/// around it, the app's screens are in `preview_app_test.dart`.
void main() {
  Future<List<String>> menuLabels(WidgetTester tester) async {
    await openMenu(tester);
    return [
      for (final e in PreviewEntries.all)
        if (find.byKey(Key('preview_entry_${e.id}')).evaluate().isNotEmpty) e.label,
    ];
  }

  testWidgets('opens on the app and lists the screens of the app first, the design mocks apart after them', (tester) async {
    await pumpPreview(tester);

    expect(find.byType(MainNavigationShell), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('preview_gallery_entry_label'))).data, PreviewEntries.byId('app').label);

    final labels = await menuLabels(tester);
    expect(labels, [for (final e in PreviewEntries.all) e.label]);
    expect(labels.last, 'Design mocks (not built)');
    expect(labels.where((l) => l.contains('Design mocks')), hasLength(1));
    expect(find.text('IN THE APP'), findsOneWidget);
    expect(find.text('NOT IN THE APP YET'), findsOneWidget);
    // The heading of the design mocks sits between the screens of the app and its entry.
    expect(
      tester.getTopLeft(find.text('NOT IN THE APP YET')).dy,
      greaterThan(tester.getTopLeft(find.byKey(Key('preview_entry_${PreviewEntries.modelSetupId(4)}'))).dy),
    );
    expect(
      tester.getTopLeft(find.byKey(const Key('preview_entry_design_mocks'))).dy,
      greaterThan(tester.getTopLeft(find.text('NOT IN THE APP YET')).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the launcher shows the gallery, opened on the app', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const EudaemoniaPreviewApp());
    await settle(tester);

    expect(find.byType(PreviewGallery), findsOneWidget);
    expect(find.byType(MainNavigationShell), findsOneWidget);
    await leavePreview(tester);
  });

  testWidgets('every entry opens on a 360 dp phone without a framework error', (tester) async {
    await pumpPreview(tester);
    for (final entry in PreviewEntries.all) {
      await pickEntry(tester, entry.id);
      expect(tester.widget<Text>(find.byKey(const Key('preview_gallery_entry_label'))).data, entry.label);
      expect(tester.takeException(), isNull, reason: entry.label);
    }
    await leavePreview(tester);
  });

  testWidgets('a wide window shows the app in a phone-wide column, the way it is on a phone', (tester) async {
    await pumpPreview(tester, size: const Size(1400, 900));

    expect(tester.getSize(find.byType(MainNavigationShell)).width, 412);
    // What the app asks the screen for is the column, not the window.
    final context = tester.element(find.byType(MainNavigationShell));
    expect(MediaQuery.sizeOf(context).width, 412);
    expect(tester.takeException(), isNull);
  });

  testWidgets('leaving an entry and coming back starts it as new', (tester) async {
    await pumpPreview(tester);
    await tester.tap(find.byKey(const Key('settings_gear_button')));
    await settle(tester, const Duration(milliseconds: 600));
    expect(find.byKey(const Key('settings_folder_list')), findsOneWidget);

    await pickEntry(tester, PreviewEntries.designMocksId);
    await pickEntry(tester, PreviewEntries.appId);
    expect(find.byKey(const Key('settings_folder_list')), findsNothing);
    expect(find.byType(MainNavigationShell), findsOneWidget);
    await leavePreview(tester);
  });
}
