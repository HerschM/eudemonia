import 'package:eudaemonia/features/models/domain/model_availability.dart';
import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import 'package:eudaemonia/features/models/presentation/model_setup_view.dart';
import 'package:eudaemonia/features/models/presentation/model_setup_view_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../previews/preview_test_harness.dart' show loadPhoneFonts;

/// Round 8, decision 18: `(Recommended)` stands right after `Qwen3 4B` on a phone that fits it. These
/// tests draw with the phone's font (the test font is about 1.7 times wider), so they show what a
/// phone shows; `model_setup_view_test.dart` covers the same words with the wider test font.
void main() {
  setUpAll(loadPhoneFonts);

  const big = ModelCatalogue.qwen3_4b;

  Future<void> pump(WidgetTester tester, {required double textScale, int? ram = 7600, bool ready = false}) async {
    tester.view.physicalSize = const Size(360 * 2, 1800 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final data = ModelSetupData.build(
      loading: false,
      totalRamMb: ram,
      availabilityOf: (id) => ready && id == big.id
          ? ModelAvailability(ModelAvailabilityKind.ready, downloadedBytes: big.totalBytes, totalBytes: big.totalBytes)
          : ModelAvailability.absent,
      selectedSpeechModelId: null,
      selectedLanguageModelId: ready ? big.id : null,
      wifiOnly: true,
    );
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: ModelSetupView(
          data: data,
          onDownload: (_) {},
          onCancel: (_) {},
          onDelete: (_) {},
          onSelect: (_) {},
          onWifiOnlyChanged: (_) {},
        ),
      ),
    ));
    await tester.pump();
  }

  final name = find.text('Qwen3 4B');
  final words = find.text('(Recommended)');

  for (final scale in [1.0, 1.3]) {
    for (final ready in [false, true]) {
      testWidgets('text scale $scale, ${ready ? 'downloaded and in use' : 'not downloaded'}: one line, name then words',
          (tester) async {
        await pump(tester, textScale: scale, ready: ready);
        expect(tester.takeException(), isNull, reason: 'no overflow at 360 dp');

        final nameRect = tester.getRect(name);
        final wordsRect = tester.getRect(words);
        expect(nameRect.height, lessThan(15 * scale * 1.5), reason: 'the name is on one line');
        expect(wordsRect.height, lessThan(12.5 * scale * 1.5), reason: 'the words are on one line');
        expect(wordsRect.left - nameRect.right, closeTo(6, 1));
        expect((wordsRect.center.dy - nameRect.center.dy).abs(), lessThan(3));
        final card = tester.getRect(find.byKey(Key('model_card_${big.id}')));
        expect(wordsRect.right, lessThanOrEqualTo(card.right - 14));
        if (ready) {
          final menu = tester.getRect(find.byKey(Key('model_menu_${big.id}')));
          expect(wordsRect.right, lessThanOrEqualTo(menu.left));
          expect(menu.center.dy, closeTo(nameRect.center.dy, 2), reason: 'the menu stays centred with the name');
        }
      });
    }
  }

  // Larger text than the 1.3 the screen is held to: the name may wrap beside the words, nothing is cut.
  for (final scale in [1.5, 2.0]) {
    for (final ready in [false, true]) {
      testWidgets('text scale $scale, ${ready ? 'downloaded and in use' : 'not downloaded'}: nothing overflows',
          (tester) async {
        await pump(tester, textScale: scale, ready: ready);
        expect(tester.takeException(), isNull);
        expect(words, findsOneWidget);
        expect(name, findsOneWidget);
        final card = tester.getRect(find.byKey(Key('model_card_${big.id}')));
        expect(tester.getRect(words).right, lessThanOrEqualTo(card.right - 14));
      });
    }
  }

  testWidgets('a 6 GB phone shows no words next to any name', (tester) async {
    await pump(tester, textScale: 1.0, ram: 5600);
    expect(words, findsNothing);
    expect(find.text('Qwen3 1.7B'), findsOneWidget);
  });
}
