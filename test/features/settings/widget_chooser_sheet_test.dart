import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/capture/native_capture_channel.dart';
import 'package:eudaemonia/features/settings/presentation/tile_add_message.dart';
import 'package:eudaemonia/features/settings/presentation/widget_chooser_sheet.dart';

void main() {
  group('tileAddMessage', () {
    test('says something different for each answer, naming the tile', () {
      expect(tileAddMessage(TileAddResult.added, 'Record'), 'The Record tile is now in Quick Settings.');
      expect(tileAddMessage(TileAddResult.alreadyAdded, 'Write'), 'The Write tile is already in Quick Settings.');
      expect(
        tileAddMessage(TileAddResult.notAdded, 'Write'),
        'Not added. You can also open Quick Settings, tap the pencil and drag "Write" into your tiles.',
      );
      expect(
        tileAddMessage(TileAddResult.unavailable, 'Record'),
        'Open Quick Settings, tap the pencil, then drag "Record" into your tiles.',
      );
    });
  });

  group('WidgetChooserSheet', () {
    Future<void> pump(WidgetTester tester, {required double textScale, required ValueChanged<CaptureWidgetKind> onChosen}) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: const Size(360, 800), textScaler: TextScaler.linear(textScale)),
            child: Scaffold(body: WidgetChooserSheet(onChosen: onChosen)),
          ),
        ),
      );
    }

    testWidgets('reports the kind of the tapped option', (tester) async {
      final chosen = <CaptureWidgetKind>[];
      await pump(tester, textScale: 1.0, onChosen: chosen.add);

      await tester.tap(find.byKey(const Key('add_widget_record')));
      await tester.tap(find.byKey(const Key('add_widget_write')));
      await tester.tap(find.byKey(const Key('add_widget_both')));

      expect(chosen, [CaptureWidgetKind.record, CaptureWidgetKind.write, CaptureWidgetKind.both]);
    });

    testWidgets('draws one symbol for the single widgets and two for the pair', (tester) async {
      await pump(tester, textScale: 1.0, onChosen: (_) {});

      Finder iconsIn(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(Icon));
      expect(iconsIn('add_widget_record'), findsOneWidget);
      expect(iconsIn('add_widget_write'), findsOneWidget);
      expect(iconsIn('add_widget_both'), findsNWidgets(2));
    });

    testWidgets('does not overflow at 360 dp with text scale 1.3', (tester) async {
      await pump(tester, textScale: 1.3, onChosen: (_) {});

      expect(tester.takeException(), isNull);
      expect(find.text('Any of them can be widened on the home screen.'), findsOneWidget);
    });
  });
}
