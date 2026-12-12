import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import 'package:eudaemonia/features/models/presentation/model_setup_screen.dart';
import 'package:eudaemonia/features/models/presentation/model_setup_texts.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import '../../previews/preview_entries.dart';
import '../../previews/preview_world.dart';
import 'preview_test_harness.dart';

/// The model setup screen while the app reads its instruction texts into the writing model (Round 8,
/// answer r8-07 of the user): the production screen on a phone with the 4B in use, the reading held at
/// one moment so that the card's line can be looked at without waiting two minutes.
void main() {
  setUpAll(loadPhoneFonts);

  const big = ModelCatalogue.qwen3_4b;

  testWidgets('the entry follows the entries of the other states of the model setup screen', (tester) async {
    final ids = PreviewEntries.production.map((e) => e.id).toList();

    expect(ids.indexOf(PreviewEntries.modelReadingId), ids.indexOf(PreviewEntries.modelSetupId(4)) + 1);
    expect(PreviewEntries.byId(PreviewEntries.modelReadingId).label, contains('instructions'));
  });

  testWidgets('shows the line on the card of the 4B in use, and on no other', (tester) async {
    await pumpPreview(tester, entry: PreviewEntries.modelReadingId, size: const Size(360, 1800));

    expect(find.byType(ModelSetupScreen), findsOneWidget);
    expect(find.byKey(Key('model_preparing_${big.id}')), findsOneWidget);
    expect(find.text(modelPreparingText), findsOneWidget);
    expect(find.byKey(Key('model_preparing_${ModelCatalogue.qwen3_1_7b.id}')), findsNothing);
    expect(find.byKey(Key('model_ready_${big.id}')), findsOneWidget);
    expect(find.text('In use'), findsNWidgets(2), reason: 'the speech model and the 4B');
    expect(tester.takeException(), isNull);
    await leavePreview(tester);
  });

  testWidgets('holds the reading at one moment as a Synthesis run does: it holds the model and tells its step',
      (tester) async {
    await pumpPreview(tester, entry: PreviewEntries.modelReadingId, size: const Size(360, 1800));

    final container = ProviderScope.containerOf(tester.element(find.byType(ModelSetupScreen)));
    expect(container.read(synthesisRunningProvider), isTrue);
    final progress = container.read(synthesisProgressProvider)!;
    expect(progress.step, SynthesisStep.readingInstructions);
    expect(progress.modelFile, big.profile!.modelFileName);
    expect(progress.words, 0);
    await leavePreview(tester);
  });

  testWidgets('every other entry of the gallery holds no reading', (tester) async {
    await pumpPreview(tester, entry: PreviewEntries.modelSetupId(2), size: const Size(360, 1800));

    expect(find.textContaining('Getting ready for your first notes'), findsNothing);
    final container = ProviderScope.containerOf(tester.element(find.byType(ModelSetupScreen)));
    expect(container.read(synthesisProgressProvider), isNull);
    await leavePreview(tester);
  });

  testWidgets('the world of the entry is the 4B ready and chosen, with the reading held', (tester) async {
    final spec = PreviewWorldSpec.modelSetupReading();

    expect(spec.selectedLanguageModelId, big.id);
    expect(spec.models[big.id]!.isReady, isTrue);
    expect(spec.frozenReading, isTrue);
    expect(spec.frozenRun, isFalse);
  });
}
