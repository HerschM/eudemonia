import 'package:eudaemonia/features/models/application/model_settings.dart';
import 'package:eudaemonia/features/models/data/model_files_channel.dart';
import 'package:eudaemonia/features/models/domain/model_availability.dart';
import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import 'package:eudaemonia/features/models/presentation/model_setup_screen.dart';
import 'package:eudaemonia/features/models/presentation/model_setup_texts.dart';
import 'package:eudaemonia/features/models/presentation/model_setup_view.dart';
import 'package:eudaemonia/features/models/presentation/model_setup_view_data.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'model_test_doubles.dart';

/// Round 8, answer r8-07 of the user (2026-12-12): "the app reads its instructions once right after the
/// writing model is downloaded or chosen, and the setup screen says so (about 2 minutes with the app
/// open)". The writing model's card says it under its state, while the reading works for that model.
const _speech = ModelCatalogue.parakeetV2;
const _big = ModelCatalogue.qwen3_4b;
const _small = ModelCatalogue.qwen3_1_7b;

ModelAvailability _ready(ModelSpec m) =>
    ModelAvailability(ModelAvailabilityKind.ready, downloadedBytes: m.totalBytes, totalBytes: m.totalBytes);

const String _line = 'Getting ready for your first notes. This takes about two minutes and happens once.';

void main() {
  group('the text', () {
    test('says what the user was told: getting ready, about two minutes, once', () {
      expect(modelPreparingText, _line);
    });
  });

  group('ModelSetupData', () {
    ModelSetupData data({String? preparingModelFile, int? ram = 7600}) => ModelSetupData.build(
          loading: false,
          totalRamMb: ram,
          availabilityOf: (id) => _ready(ModelCatalogue.byId(id)!),
          selectedSpeechModelId: _speech.id,
          selectedLanguageModelId: _big.id,
          wifiOnly: true,
          preparingModelFile: preparingModelFile,
        );

    test('marks the card of the model whose file is being read, and no other', () {
      final d = data(preparingModelFile: _big.profile!.modelFileName);

      expect([for (final c in d.languageModels) (c.spec.id, c.preparing)], [(_big.id, true), (_small.id, false)]);
      expect(d.speechModels.any((c) => c.preparing), isFalse);
    });

    test('marks nothing while no reading works, or for a file no model of the list has', () {
      expect(data().languageModels.any((c) => c.preparing), isFalse);
      expect(data(preparingModelFile: 'another.gguf').languageModels.any((c) => c.preparing), isFalse);
    });
  });

  group('ModelSetupView', () {
    Future<void> pump(
      WidgetTester tester, {
      String? preparing,
      double textScale = 1.0,
      Map<String, ModelAvailability>? availability,
    }) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final models = availability ?? {_speech.id: _ready(_speech), _big.id: _ready(_big), _small.id: _ready(_small)};
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: ModelSetupView(
            data: ModelSetupData.build(
              loading: false,
              totalRamMb: 7600,
              availabilityOf: (id) => models[id] ?? ModelAvailability.absent,
              selectedSpeechModelId: _speech.id,
              selectedLanguageModelId: _big.id,
              wifiOnly: true,
              preparingModelFile: preparing,
            ),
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

    testWidgets('shows the line under the state of the card of the model being read, and under no other', (tester) async {
      await pump(tester, preparing: _big.profile!.modelFileName);
      await tester.scrollUntilVisible(find.byKey(Key('model_preparing_${_big.id}')), 100);
      await tester.pump();

      final line = find.byKey(Key('model_preparing_${_big.id}'));
      expect(line, findsOneWidget);
      expect(tester.widget<Text>(line).data, _line);
      expect(find.byKey(Key('model_preparing_${_small.id}')), findsNothing);
      expect(find.byKey(Key('model_preparing_${_speech.id}')), findsNothing);
      expect(find.text(_line), findsOneWidget);
      // Inside its own card and below the state it explains: under the `In use` row.
      expect(find.descendant(of: find.byKey(Key('model_card_${_big.id}')), matching: line), findsOneWidget);
      expect(tester.getTopLeft(line).dy, greaterThan(tester.getBottomLeft(find.byKey(Key('model_ready_${_big.id}'))).dy));
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows nothing while no reading works', (tester) async {
      await pump(tester);

      expect(find.textContaining('Getting ready for your first notes'), findsNothing);
      expect(find.byKey(Key('model_preparing_${_big.id}')), findsNothing);
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('fits a 360 dp wide screen with no overflow at text scale $scale', (tester) async {
        await pump(tester, preparing: _big.profile!.modelFileName, textScale: scale);
        await tester.scrollUntilVisible(find.byKey(Key('model_preparing_${_big.id}')), 100);
        await tester.pump();

        expect(tester.takeException(), isNull);
        final card = tester.getRect(find.byKey(Key('model_card_${_big.id}')));
        final line = tester.getRect(find.byKey(Key('model_preparing_${_big.id}')));
        expect(line.left, greaterThanOrEqualTo(card.left));
        expect(line.right, lessThanOrEqualTo(card.right));
        expect(line.right, lessThanOrEqualTo(360));
        // It wraps onto more lines rather than being cut.
        expect(tester.widget<Text>(find.byKey(Key('model_preparing_${_big.id}'))).overflow, isNot(TextOverflow.ellipsis));
        expect(tester.widget<Text>(find.byKey(Key('model_preparing_${_big.id}'))).maxLines, isNull);
      });
    }
  });

  group('ModelSetupScreen', () {
    late FakeModelFilesChannel channel;
    late InMemoryModelSettingsStore store;

    Future<ProviderContainer> pumpScreen(WidgetTester tester, {double textScale = 1.0, double height = 640}) async {
      tester.view.physicalSize = Size(360, height);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final container = ProviderContainer(overrides: [
        modelFilesChannelProvider.overrideWithValue(channel),
        modelSettingsStoreProvider.overrideWithValue(store),
      ]);
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const ModelSetupScreen(),
        ),
      ));
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      return container;
    }

    SynthesisProgress reading(String modelFile, {SynthesisStep step = SynthesisStep.readingInstructions, int index = 0}) =>
        SynthesisProgress(
          step: step,
          words: 0,
          modelFile: modelFile,
          startedAt: DateTime(2026, 12, 12, 9),
          index: index,
          total: index == 0 ? 0 : 9,
        );

    setUp(() {
      channel = FakeModelFilesChannel()
        ..setModel(_speech, ModelFileState.ready)
        ..setModel(_big, ModelFileState.ready)
        ..setModel(_small, ModelFileState.ready);
      store = InMemoryModelSettingsStore(stored: ModelSettings(selectedLanguageModelId: _big.id));
    });

    testWidgets('says it on the card of the model being read while the reading works, and drops it when it ends',
        (tester) async {
      final container = await pumpScreen(tester);
      expect(find.textContaining('Getting ready for your first notes'), findsNothing);

      container.read(synthesisProgressProvider.notifier).set(reading(_big.profile!.modelFileName));
      await tester.pump();
      await tester.scrollUntilVisible(find.byKey(Key('model_preparing_${_big.id}')), 100);
      expect(find.byKey(Key('model_preparing_${_big.id}')), findsOneWidget);
      expect(find.text(_line), findsOneWidget);

      // Counting the texts it reads changes nothing on the card.
      container.read(synthesisProgressProvider.notifier).set(reading(_big.profile!.modelFileName, index: 3));
      await tester.pump();
      expect(find.byKey(Key('model_preparing_${_big.id}')), findsOneWidget);

      container.read(synthesisProgressProvider.notifier).set(null);
      await tester.pump();
      expect(find.byKey(Key('model_preparing_${_big.id}')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('says it for the model being read only: the other writing model and the speech model have no line',
        (tester) async {
      // Tall, so that every card is built.
      final container = await pumpScreen(tester, height: 2400);

      container.read(synthesisProgressProvider.notifier).set(reading(_small.profile!.modelFileName));
      await tester.pump();

      expect(find.byKey(Key('model_preparing_${_small.id}')), findsOneWidget);
      expect(find.byKey(Key('model_preparing_${_big.id}')), findsNothing);
      expect(find.byKey(Key('model_preparing_${_speech.id}')), findsNothing);
      expect(find.text(_line), findsOneWidget);
    });

    testWidgets('says nothing of a Synthesis run that holds the same model: only the reading of the instructions does',
        (tester) async {
      final container = await pumpScreen(tester);

      for (final step in [SynthesisStep.preparing, SynthesisStep.sorting, SynthesisStep.writing, SynthesisStep.rewriting]) {
        container.read(synthesisProgressProvider.notifier).set(reading(_big.profile!.modelFileName, step: step, index: 1));
        await tester.pump();
        expect(find.textContaining('Getting ready for your first notes'), findsNothing, reason: step.name);
      }
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('shows the line on a 360 x 640 screen with no overflow at text scale $scale', (tester) async {
        final container = await pumpScreen(tester, textScale: scale);

        container.read(synthesisProgressProvider.notifier).set(reading(_big.profile!.modelFileName));
        await tester.pump();
        await tester.scrollUntilVisible(find.byKey(Key('model_preparing_${_big.id}')), 100);
        await tester.pump();

        expect(find.byKey(Key('model_preparing_${_big.id}')), findsOneWidget);
        final line = tester.getRect(find.byKey(Key('model_preparing_${_big.id}')));
        expect(line.right, lessThanOrEqualTo(360));
        expect(line.bottom, lessThanOrEqualTo(640));
        expect(tester.takeException(), isNull);
      });
    }
  });
}
