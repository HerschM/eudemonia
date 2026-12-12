import 'package:eudaemonia/features/models/application/model_library_controller.dart';
import 'package:eudaemonia/features/models/application/model_settings.dart';
import 'package:eudaemonia/features/models/data/model_files_channel.dart';
import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'model_test_doubles.dart';

/// Round 8, answer r8-07 of the user (2026-12-12): the app reads its instruction texts once right after
/// the writing model is downloaded or chosen. The controller says when that moment comes, at exactly two
/// moments: the chosen writing model's download ended and was verified, or a writing model whose file is
/// ready was chosen. Never at start-up, on an app update or on a resume.
void main() {
  late FakeModelFilesChannel channel;
  late InMemoryModelSettingsStore store;
  late ProviderContainer container;
  late int ready;

  const speech = ModelCatalogue.parakeetV2;
  const big = ModelCatalogue.qwen3_4b;
  const small = ModelCatalogue.qwen3_1_7b;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump();
    }
  }

  /// Starts the app's controller with the callback set before the first reading, as the runner's provider
  /// sets it when the app starts.
  Future<void> start(WidgetTester tester) async {
    container = ProviderContainer(overrides: [
      modelFilesChannelProvider.overrideWithValue(channel),
      modelSettingsStoreProvider.overrideWithValue(store),
    ]);
    container.read(modelLibraryControllerProvider.notifier).onWritingModelReady = () => ready++;
    container.read(modelSettingsProvider);
    await settle(tester);
  }

  ModelLibraryController controller() => container.read(modelLibraryControllerProvider.notifier);
  ModelSettings settings() => container.read(modelSettingsProvider);

  Future<void> changed(WidgetTester tester) async {
    channel.emitChanged();
    await settle(tester);
  }

  setUp(() {
    channel = FakeModelFilesChannel();
    store = InMemoryModelSettingsStore();
    ready = 0;
  });

  group('onWritingModelReady', () {
    testWidgets('fires once when the download of the writing model finishes and it becomes the chosen one',
        (tester) async {
      await start(tester);
      expect(ready, 0);

      channel.setModel(big, ModelFileState.running);
      await changed(tester);
      channel.setModel(big, ModelFileState.verifying);
      await changed(tester);
      expect(ready, 0, reason: 'a download that is not finished and verified is not usable');
      expect(settings().selectedLanguageModelId, isNull);

      channel.setModel(big, ModelFileState.ready);
      await changed(tester);

      expect(ready, 1);
      expect(settings().selectedLanguageModelId, big.id, reason: 'the only usable model is chosen for the user');
      // Said when the choice is made: the profile a run resolves is already the model's.
      expect(container.read(activeSynthesisProfileProvider), isNotNull);

      await changed(tester);
      await controller().refresh();
      await settle(tester);
      expect(ready, 1, reason: 'already ready: no second call');
      container.dispose();
    });

    testWidgets('fires when the download of the model already chosen finishes', (tester) async {
      store.stored = const ModelSettings(selectedLanguageModelId: 'qwen3-4b');
      await start(tester);
      expect(ready, 0);

      channel.setModel(big, ModelFileState.running);
      await changed(tester);
      channel.setModel(big, ModelFileState.ready);
      await changed(tester);

      expect(ready, 1);
      container.dispose();
    });

    testWidgets('fires when the polling of a running download sees it finish, with no event from native', (tester) async {
      await start(tester);
      channel.setModel(big, ModelFileState.running);
      await changed(tester);
      expect(ready, 0);

      channel.setModel(big, ModelFileState.ready);
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);

      expect(ready, 1);
      container.dispose();
    });

    testWidgets('fires when a ready model is chosen with Use this model, once, and not for the one already in use',
        (tester) async {
      channel.setModel(big, ModelFileState.ready);
      channel.setModel(small, ModelFileState.ready);
      await start(tester);
      expect(settings().selectedLanguageModelId, isNull, reason: 'two usable models and no choice: the user picks');
      expect(ready, 0);

      expect(controller().select(small.id), isTrue);
      expect(ready, 1);
      expect(controller().select(small.id), isTrue);
      expect(ready, 1, reason: 'the model already in use is not chosen again');

      expect(controller().select(big.id), isTrue);
      expect(ready, 2);
      container.dispose();
    });

    testWidgets('does not fire when the download of a model that is not the chosen one finishes', (tester) async {
      channel.setModel(big, ModelFileState.ready);
      await start(tester);
      expect(settings().selectedLanguageModelId, big.id);

      channel.setModel(small, ModelFileState.running);
      await changed(tester);
      channel.setModel(small, ModelFileState.ready);
      await changed(tester);

      expect(settings().selectedLanguageModelId, big.id);
      expect(ready, 0);

      expect(controller().select(small.id), isTrue);
      expect(ready, 1, reason: 'it is said when the user chooses it');
      container.dispose();
    });

    testWidgets('does not fire at start-up with the model already there, chosen by the user or by the app', (tester) async {
      store.stored = const ModelSettings(selectedLanguageModelId: 'qwen3-1.7b');
      channel.setModel(small, ModelFileState.ready);
      channel.setModel(big, ModelFileState.ready);
      await start(tester);
      expect(settings().selectedLanguageModelId, small.id);
      expect(ready, 0);
      container.dispose();

      // A phone that has the file and no stored choice: the app chooses it, which is no news either.
      store = InMemoryModelSettingsStore();
      channel.files.clear();
      channel.setModel(big, ModelFileState.ready);
      await start(tester);
      expect(settings().selectedLanguageModelId, big.id);
      expect(ready, 0);
      container.dispose();
    });

    testWidgets('does not fire when the app is brought back (a refresh with nothing new), nor after an update',
        (tester) async {
      channel.setModel(big, ModelFileState.ready);
      await start(tester);

      await controller().refresh();
      await settle(tester);
      await changed(tester);
      await controller().refresh();
      await settle(tester);

      expect(ready, 0);
      container.dispose();
    });

    testWidgets('does not fire for a speech model: its download, its choice or its deletion', (tester) async {
      await start(tester);

      channel.setModel(speech, ModelFileState.running);
      await changed(tester);
      channel.setModel(speech, ModelFileState.ready);
      await changed(tester);
      expect(controller().selectSpeech(speech.id), isTrue);
      await controller().delete(speech.id);
      await settle(tester);

      expect(ready, 0);
      container.dispose();
    });

    testWidgets('does not fire when a download fails, is cancelled or is refused', (tester) async {
      await start(tester);

      channel.setModel(big, ModelFileState.running);
      await changed(tester);
      channel.setModel(big, ModelFileState.failed, reason: 'checksum');
      await changed(tester);
      expect(ready, 0);

      await controller().download(small.id);
      await controller().cancel(small.id);
      await settle(tester);
      expect(ready, 0);

      channel.refuseDownloads = true;
      await controller().download(big.id);
      await settle(tester);
      expect(ready, 0);
      expect(settings().selectedLanguageModelId, isNull);
      container.dispose();
    });

    testWidgets('does not fire when the choice is refused: not downloaded, does not fit, not a writing model',
        (tester) async {
      channel.device = const DeviceInfo(totalRamMb: 5600);
      channel.setModel(big, ModelFileState.ready);
      await start(tester);

      expect(controller().select(small.id), isFalse, reason: 'not downloaded');
      expect(controller().select(big.id), isFalse, reason: 'does not fit this phone');
      expect(controller().select(speech.id), isFalse, reason: 'not a writing model');
      expect(controller().select('no-such-model'), isFalse);

      expect(ready, 0);
      container.dispose();
    });

    testWidgets('does not fire when the writing model is deleted', (tester) async {
      channel.setModel(big, ModelFileState.ready);
      await start(tester);

      await controller().delete(big.id);
      await settle(tester);

      expect(ready, 0);
      expect(settings().selectedLanguageModelId, isNull);
      container.dispose();
    });

    testWidgets('fires again when the model is deleted and downloaded again: its readings went with it', (tester) async {
      await start(tester);
      channel.setModel(big, ModelFileState.ready);
      await changed(tester);
      expect(ready, 1);

      await controller().delete(big.id);
      await settle(tester);
      channel.setModel(big, ModelFileState.running);
      await changed(tester);
      channel.setModel(big, ModelFileState.ready);
      await changed(tester);

      expect(ready, 2);
      container.dispose();
    });

    testWidgets('a controller with no one to tell reads files and chooses as before', (tester) async {
      container = ProviderContainer(overrides: [
        modelFilesChannelProvider.overrideWithValue(channel),
        modelSettingsStoreProvider.overrideWithValue(store),
      ]);
      container.read(modelLibraryControllerProvider);
      container.read(modelSettingsProvider);
      await settle(tester);

      channel.setModel(big, ModelFileState.ready);
      await changed(tester);
      expect(controller().onWritingModelReady, isNull);
      expect(settings().selectedLanguageModelId, big.id);
      container.dispose();
    });
  });
}
