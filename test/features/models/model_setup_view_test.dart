import 'package:eudaemonia/features/models/domain/model_availability.dart';
import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import 'package:eudaemonia/features/models/presentation/model_setup_view.dart';
import 'package:eudaemonia/features/models/presentation/model_setup_view_data.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'package:eudaemonia/features/theme/app_theme.dart';
import 'package:eudaemonia/features/theme/widgets/pulse_dots_loader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// User decision 2026-11-28: "let's have parakeet v2 itself as default STT for now. and let's remove the option of
// parakeet v3 since we've not tested the european languages model writing cleanup." Parakeet v2 is the only speech model.
const _speech = ModelCatalogue.parakeetV2;
const _big = ModelCatalogue.qwen3_4b;
const _small = ModelCatalogue.qwen3_1_7b;

ModelAvailability _ready(ModelSpec m) =>
    ModelAvailability(ModelAvailabilityKind.ready, downloadedBytes: m.totalBytes, totalBytes: m.totalBytes);

ModelAvailability _downloading(ModelSpec m, int done) =>
    ModelAvailability(ModelAvailabilityKind.downloading, downloadedBytes: done, totalBytes: m.totalBytes);

void main() {
  late List<String> calls;
  late bool? wifiOnlyChange;

  setUp(() {
    calls = [];
    wifiOnlyChange = null;
  });

  Future<void> pump(
    WidgetTester tester, {
    Map<String, ModelAvailability> availability = const {},
    int? ram = 7600,
    String? selected,
    String? selectedSpeech,
    bool loading = false,
    bool wifiOnly = true,
    ThemeData? theme,
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = const Size(360 * 2, 1800 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final data = ModelSetupData.build(
      loading: loading,
      totalRamMb: ram,
      availabilityOf: (id) => availability[id] ?? ModelAvailability.absent,
      selectedSpeechModelId: selectedSpeech,
      selectedLanguageModelId: selected,
      wifiOnly: wifiOnly,
    );
    await tester.pumpWidget(MaterialApp(
      theme: theme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: ModelSetupView(
          data: data,
          onDownload: (id) => calls.add('download:$id'),
          onCancel: (id) => calls.add('cancel:$id'),
          onDelete: (id) => calls.add('delete:$id'),
          onSelect: (id) => calls.add('select:$id'),
          onWifiOnlyChanged: (v) => wifiOnlyChange = v,
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull, reason: 'no overflow at 360 dp');
  }

  testWidgets('nothing downloaded: every model offers Download with its size', (tester) async {
    await pump(tester);

    expect(find.text('Eudae runs on this phone. It needs two model files, downloaded once.'), findsOneWidget);
    expect(find.text('Speech model'), findsOneWidget);
    // User, 2026-11-28: "let's have parakeet v2 itself as default STT ... remove the option of parakeet
    // v3" — one speech model is offered, so the line no longer says `Choose one.`
    expect(find.text('Turns your recordings into text.'), findsOneWidget);
    // Was: a Parakeet v3 card ('25 European languages...', '671 MB download') above the v2 card; v3 is removed.
    expect(find.text('Parakeet v3 (25 languages)'), findsNothing);
    expect(find.text('Parakeet v2 (English)'), findsOneWidget);
    expect(find.text('English only. The most accurate for English.'), findsOneWidget);
    expect(find.text('661 MB download'), findsOneWidget);
    expect(find.text('Writing model'), findsOneWidget);
    expect(find.text('Used by Synthesis to turn your thoughts into notes. Choose one.'), findsOneWidget);
    expect(find.text('Qwen3 4B'), findsOneWidget);
    expect(find.text('Best notes. Well organised and keeps the details.'), findsOneWidget);
    expect(find.text('2.5 GB download · Uses about 3.7 GB of memory while writing'), findsOneWidget);
    expect(find.text('Qwen3 1.7B'), findsOneWidget);
    // User decisions 2026-12-07 `c-small` and 2026-12-09: the 1.7B's description says it groups
    // thoughts by folder and time; its first two sentences are unchanged.
    expect(
        find.text(
            'Smaller and faster, for phones with 6 GB of memory. Notes are less tidy and can miss a detail now and then. '
            'It groups thoughts by folder and time, while the larger model also gives each subject its own note.'),
        findsOneWidget);
    expect(find.text('Testing'), findsNothing);
    expect(find.text('Download'), findsNWidgets(3));

    await tester.tap(find.byKey(const Key('model_download_parakeet-tdt-0.6b-v2-int8')));
    await tester.tap(find.byKey(const Key('model_download_qwen3-4b')));
    expect(calls, ['download:parakeet-tdt-0.6b-v2-int8', 'download:qwen3-4b']);
  });

  testWidgets('downloading shows a thin bar, the bytes and Cancel', (tester) async {
    await pump(tester, availability: {_speech.id: _downloading(_speech, 312000000)});

    final bar = tester.widget<LinearProgressIndicator>(find.byKey(Key('model_progress_${_speech.id}')));
    expect(bar.value, closeTo(312000000 / _speech.totalBytes, 1e-9));
    expect(bar.minHeight, lessThanOrEqualTo(4));
    // User decision 2026-11-28 (v3 removed; v2 is 661 MB): was '312 MB of 671 MB'.
    expect(find.text('312 MB of 661 MB'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.tap(find.byKey(Key('model_cancel_${_speech.id}')));
    expect(calls, ['cancel:${_speech.id}']);
  });

  testWidgets('paused says why', (tester) async {
    await pump(tester, availability: {
      _speech.id: ModelAvailability(ModelAvailabilityKind.paused,
          downloadedBytes: 100000000, totalBytes: _speech.totalBytes, reason: 'waiting_for_wifi'),
    });
    // User decision 2026-11-28 (v3 removed; v2 is 661 MB): was '... 100 MB of 671 MB'.
    expect(find.text('Waiting for Wi-Fi · 100 MB of 661 MB'), findsOneWidget);
    expect(find.byKey(Key('model_cancel_${_speech.id}')), findsOneWidget);
  });

  testWidgets('verifying shows Checking file… with the dots loader', (tester) async {
    await pump(tester, availability: {
      _speech.id: ModelAvailability(ModelAvailabilityKind.verifying,
          downloadedBytes: _speech.totalBytes, totalBytes: _speech.totalBytes),
    });
    expect(find.text('Checking file…'), findsOneWidget);
    expect(find.byType(PulseDotsLoader), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('speech ready: Ready with Delete in the overflow menu', (tester) async {
    await pump(tester, availability: {_speech.id: _ready(_speech)});

    expect(find.byKey(Key('model_ready_${_speech.id}')), findsOneWidget);
    expect(find.text('Ready'), findsOneWidget);
    await tester.tap(find.byKey(Key('model_menu_${_speech.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('model_delete_${_speech.id}')));
    await tester.pumpAndSettle();
    expect(calls, ['delete:${_speech.id}']);
  });

  testWidgets('the overflow menu sits at the card\'s right edge, centred with the name', (tester) async {
    await pump(tester, availability: {
      _big.id: _ready(_big),
      _small.id: _ready(_small),
      _speech.id: _ready(_speech),
    });

    for (final spec in [_speech, _big, _small]) {
      final card = tester.getRect(find.byKey(Key('model_card_${spec.id}')));
      final menu = tester.getRect(find.byKey(Key('model_menu_${spec.id}')));
      expect(menu.right, closeTo(card.right - 14, 2), reason: '${spec.id}: menu at the right padding edge');

      final name = tester.getRect(find.text(spec.displayName));
      expect(menu.center.dy, closeTo(name.center.dy, 2), reason: '${spec.id}: centred with the name');
      expect(name.left, closeTo(card.left + 14, 2), reason: '${spec.id}: name at the left');
    }
  });

  testWidgets('failed shows the reason and Try again', (tester) async {
    await pump(tester, availability: {
      _speech.id: const ModelAvailability(ModelAvailabilityKind.failed, reason: 'checksum', totalBytes: 1),
      _big.id: const ModelAvailability(ModelAvailabilityKind.failed, reason: 'http_503', totalBytes: 1),
    });

    expect(find.text('The file was damaged in transfer. Try again.'), findsOneWidget);
    expect(find.text('The download server answered with an error (503). Try again later.'), findsOneWidget);
    await tester.tap(find.byKey(Key('model_retry_${_speech.id}')));
    expect(calls, ['download:${_speech.id}']);
  });

  testWidgets('a ready language model can be chosen; the chosen one reads In use', (tester) async {
    await pump(tester, availability: {_big.id: _ready(_big), _small.id: _ready(_small)});

    expect(find.text('Use this model'), findsNWidgets(2));
    await tester.tap(find.byKey(Key('model_use_${_small.id}')));
    expect(calls, ['select:${_small.id}']);

    await pump(tester,
        availability: {_big.id: _ready(_big), _small.id: _ready(_small)}, selected: _big.id);
    expect(find.text('In use'), findsOneWidget);
    expect(find.byKey(Key('model_use_${_big.id}')), findsNothing);
    expect(find.byKey(Key('model_use_${_small.id}')), findsOneWidget);
  });

  // User decision 2026-11-28: "let's have parakeet v2 itself as default STT for now. and let's remove the option of
  // parakeet v3 since we've not tested the european languages model writing cleanup."
  // Was: two tests with both speech models ready (choose either; one in use, the other offers Use this model),
  // and one with the other speech model still downloadable.
  testWidgets('the only speech model ready, none in use: it can be chosen and no other speech model is offered',
      (tester) async {
    await pump(tester, availability: {_speech.id: _ready(_speech)});

    expect(find.text('In use'), findsNothing);
    expect(find.byKey(Key('model_use_${_speech.id}')), findsOneWidget);
    expect(find.byKey(const Key('model_download_parakeet-tdt-0.6b-v3-int8')), findsNothing);
    expect(find.byKey(const Key('model_use_parakeet-tdt-0.6b-v3-int8')), findsNothing);
    await tester.tap(find.byKey(Key('model_use_${_speech.id}')));
    expect(calls, ['select:${_speech.id}']);
  });

  testWidgets('the speech model ready and in use: it reads In use and has its own Delete in its More menu',
      (tester) async {
    await pump(tester, availability: {_speech.id: _ready(_speech)}, selectedSpeech: _speech.id);

    expect(find.text('In use'), findsOneWidget);
    expect(find.byKey(Key('model_use_${_speech.id}')), findsNothing);
    await tester.tap(find.byKey(Key('model_menu_${_speech.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('model_delete_${_speech.id}')));
    await tester.pumpAndSettle();
    expect(calls, ['delete:${_speech.id}']);
  });

  testWidgets('a model too large for the phone is greyed, explained and not tappable', (tester) async {
    await pump(tester, ram: 5600);

    expect(find.byKey(Key('model_greyed_${_big.id}')), findsOneWidget);
    expect(tester.widget<Opacity>(find.byKey(Key('model_greyed_${_big.id}'))).opacity, lessThan(0.6));
    expect(find.text('Needs a phone with 8 GB of memory. This phone has 6 GB.'), findsOneWidget);
    expect(find.byKey(Key('model_download_${_big.id}')), findsNothing);
    expect(find.byKey(Key('model_download_${_small.id}')), findsOneWidget, reason: 'the smaller one fits');
    expect(find.byKey(const Key('model_no_fit_message')), findsNothing);
  });

  // Round 8, decision 18: "(Recommended)" next to Qwen3 4B for phones with 8 GB of memory or more.
  group('(Recommended) beside Qwen3 4B', () {
    final recommended = find.text('(Recommended)');
    Finder inCard(ModelSpec m, Finder f) => find.descendant(of: find.byKey(Key('model_card_${m.id}')), matching: f);

    testWidgets('is on the same line, right after the name, in the secondary text style', (tester) async {
      await pump(tester);

      expect(recommended, findsOneWidget);
      expect(inCard(_big, recommended), findsOneWidget);
      expect(find.text('Qwen3 4B'), findsOneWidget, reason: 'the name keeps its own text');
      final name = tester.getRect(inCard(_big, find.text('Qwen3 4B')));
      final words = tester.getRect(recommended);
      expect(words.left, greaterThanOrEqualTo(name.right));
      expect(words.left - name.right, lessThan(12), reason: 'right after the name');
      expect((words.center.dy - name.center.dy).abs(), lessThan(3), reason: 'one line');
      final style = tester.widget<Text>(recommended).style!;
      expect(style.color, AppColors.textSecondary);
      expect(style.fontSize, lessThan(15), reason: 'quieter than the name');
      expect(style.fontWeight, isNot(FontWeight.w700));
    });

    testWidgets('is not on Qwen3 1.7B, and not on the speech model', (tester) async {
      await pump(tester);
      expect(inCard(_small, recommended), findsNothing);
      expect(inCard(_speech, recommended), findsNothing);
    });

    for (final ram in [5600, 6999, 3600]) {
      testWidgets('is nowhere on a phone with $ram MB of memory', (tester) async {
        await pump(tester, ram: ram);
        expect(recommended, findsNothing);
      });
    }

    testWidgets('is also there when the 4B is downloaded and in use', (tester) async {
      await pump(tester, availability: {_big.id: _ready(_big)}, selected: _big.id);
      expect(inCard(_big, recommended), findsOneWidget);
      expect(find.text('In use'), findsOneWidget);
      expect(find.byKey(Key('model_menu_${_big.id}')), findsOneWidget);
    });

    // The test font is wider than the phone's, so this is the harder case.
    for (final scale in [1.0, 1.3]) {
      testWidgets('wraps without overflow at 360 dp and text scale $scale', (tester) async {
        await pump(tester, textScale: scale);
        expect(inCard(_big, recommended), findsOneWidget);
        await pump(tester, textScale: scale, availability: {_big.id: _ready(_big)}, selected: _big.id);
        expect(inCard(_big, recommended), findsOneWidget);
        final card = tester.getRect(find.byKey(Key('model_card_${_big.id}')));
        final words = tester.getRect(recommended);
        expect(words.right, lessThanOrEqualTo(card.right));
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('no model fits: the honest message replaces the list', (tester) async {
    await pump(tester, ram: 3600);

    expect(find.text('Synthesis needs a phone with at least 6 GB of memory. Capture and transcription work on this phone.'),
        findsOneWidget);
    expect(find.text('Qwen3 4B'), findsNothing);
    expect(find.text('Qwen3 1.7B'), findsNothing);
    expect(find.byKey(Key('model_download_${_speech.id}')), findsOneWidget, reason: 'the speech model is unaffected');
  });

  testWidgets('before the phone is read a loader stands in for the writing models', (tester) async {
    await pump(tester, loading: true, ram: null);
    expect(find.byType(PulseDotsLoader), findsOneWidget);
    expect(find.byKey(const Key('model_no_fit_message')), findsNothing);
  });

  testWidgets('the Wi-Fi switch reports its change and shows its helper text', (tester) async {
    await pump(tester);
    expect(find.text('Download on Wi-Fi only'), findsOneWidget);
    expect(find.text('Models are large. Turn this off to allow mobile data.'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(find.byKey(const Key('model_wifi_only_switch'))).value, isTrue);

    await tester.tap(find.byKey(const Key('model_wifi_only_switch')));
    expect(wifiOnlyChange, isFalse);
  });
  // Round 7, decision 1: "Download over wifi slider is not showing correctly. the button is not visible."
  // The switch had its own selected-thumb colour, equal to the theme's selected track.
  for (final on in [true, false]) {
    testWidgets('the Wi-Fi switch ${on ? 'on' : 'off'} draws its thumb in another colour than its track', (tester) async {
      await pump(tester, wifiOnly: on, theme: AppTheme.darkTheme);

      final tile = find.byKey(const Key('model_wifi_only_switch'));
      final sw = tester.widget<Switch>(find.descendant(of: tile, matching: find.byType(Switch)));
      expect(sw.activeThumbColor, isNull, reason: 'no thumb colour of its own: the theme draws it');
      expect(sw.inactiveThumbColor, isNull);
      expect(sw.thumbColor, isNull);
      expect(sw.activeTrackColor, isNull);
      expect(sw.inactiveTrackColor, isNull);
      expect(sw.trackColor, isNull);

      final states = {if (on) WidgetState.selected};
      final switchTheme = Theme.of(tester.element(tile)).switchTheme;
      final thumb = switchTheme.thumbColor!.resolve(states)!;
      final track = switchTheme.trackColor!.resolve(states)!;
      expect(thumb, isNot(track));
    });
  }
}
