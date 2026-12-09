import 'dart:io';
import 'dart:typed_data';

import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/ai_processing/llm_config.dart';
import 'package:eudaemonia/features/ai_processing/prompt_reading_store.dart';
import 'package:eudaemonia/features/ai_processing/prompt_readings_setup.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingLogger extends AppLogger {
  final List<String> warnings = [];

  @override
  Future<void> info(String message) async {}

  @override
  Future<void> warning(String message) async => warnings.add(message);

  @override
  Future<void> error(String message, {dynamic error, StackTrace? stackTrace}) async {}
}

void main() {
  late Directory cache;

  setUp(() => cache = Directory.systemTemp.createTempSync('prompt_readings_setup_test'));
  tearDown(() {
    if (cache.existsSync()) cache.deleteSync(recursive: true);
  });

  group('withPromptReadingsInCache', () {
    test('keeps the readings in their own folder of the cache directory, keyed by the build number', () async {
      const base = LLMConfig(kvCacheMaxSize: 2048, promptReadingMinTokens: 150);
      final config = await withPromptReadingsInCache(base, cacheDirectory: () async => cache, buildNumber: '42');
      expect(config.promptReadingsDirectory, '${cache.path}/prompt_readings');
      expect(config.promptReadingsBuildTag, '42');
      // Everything else is as it was given.
      expect(config, base.copyWith(promptReadingsDirectory: '${cache.path}/prompt_readings', promptReadingsBuildTag: '42'));
      // Nothing is created before a reading is saved.
      expect(Directory('${cache.path}/prompt_readings').existsSync(), isFalse);
    });

    test('a build without a number still gets a tag of its own', () async {
      final config = await withPromptReadingsInCache(const LLMConfig(), cacheDirectory: () async => cache, buildNumber: null);
      expect(config.promptReadingsDirectory, isNotNull);
      expect(config.promptReadingsBuildTag, 'unnumbered');
    });

    test('without a cache directory nothing is kept, and nothing is thrown', () async {
      const base = LLMConfig(kvCacheMaxSize: 2048);
      final logger = _RecordingLogger();
      final config = await withPromptReadingsInCache(base,
          cacheDirectory: () async => throw const FileSystemException('no cache directory'), buildNumber: '42', logger: logger);
      expect(config, base);
      expect(config.promptReadingsDirectory, isNull);
      expect(logger.warnings.single, contains('not kept'));
    });
  });

  group('promptReadingsCleanerProvider', () {
    ProviderContainer containerWith(LLMConfig config, _RecordingLogger logger) {
      final container = ProviderContainer(overrides: [
        llmConfigProvider.overrideWith(() => LLMConfigNotifier(config)),
        appLoggerProvider.overrideWithValue(logger),
      ]);
      addTearDown(container.dispose);
      return container;
    }

    test('deletes the readings of every model under the configured directory', () async {
      final root = '${cache.path}/prompt_readings';
      for (final key in ['model-a', 'model-b']) {
        PromptReadingStore(root: root, modelKey: key, maxBytes: 100000)
            .save([1, 2, 3], (path) => File(path).writeAsBytesSync(Uint8List(10)));
      }
      File('${cache.path}/other-cache-file').writeAsBytesSync(Uint8List(3));
      final logger = _RecordingLogger();

      await containerWith(LLMConfig(promptReadingsDirectory: root), logger).read(promptReadingsCleanerProvider)();

      expect(Directory(root).existsSync(), isFalse);
      // Nothing else in the cache directory is touched.
      expect(File('${cache.path}/other-cache-file').existsSync(), isTrue);
      expect(logger.warnings, isEmpty);
    });

    test('does nothing when no readings are kept', () async {
      final logger = _RecordingLogger();
      await containerWith(const LLMConfig(), logger).read(promptReadingsCleanerProvider)();
      await containerWith(LLMConfig(promptReadingsDirectory: '${cache.path}/never-made'), logger)
          .read(promptReadingsCleanerProvider)();
      expect(logger.warnings, isEmpty);
      expect(cache.listSync(), isEmpty);
    });

    test('a directory that cannot be deleted is logged, not thrown', () async {
      // A directory that may not be read: its files cannot be listed, so it cannot be emptied.
      final root = '${cache.path}/prompt_readings';
      Directory(root).createSync();
      final blocked = Directory('$root/model-a')..createSync();
      File('${blocked.path}/x.reading').writeAsBytesSync(Uint8List(1));
      Process.runSync('chmod', ['000', blocked.path]);
      addTearDown(() => Process.runSync('chmod', ['700', blocked.path]));
      var enforced = false;
      try {
        blocked.listSync();
      } on FileSystemException {
        enforced = true;
      }
      if (!enforced) {
        markTestSkipped('This user may read any directory, so a failing delete cannot be staged.');
        return;
      }
      final logger = _RecordingLogger();

      await containerWith(LLMConfig(promptReadingsDirectory: root), logger).read(promptReadingsCleanerProvider)();

      expect(logger.warnings.single, contains('prompt readings'));
    });
  });
}
