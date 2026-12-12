import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/ai_processing/llm_config.dart';

void main() {
  group('LLMConfig', () {
    test('default configuration has expected values', () {
      const config = LLMConfig();
      expect(config.kvCacheMaxSize, equals(4096));
      expect(config.modelInactivityTtl, equals(const Duration(minutes: 2)));
      expect(config.promptChunkTokens, equals(64));
      expect(config.reusePromptPrefix, isTrue);
    });

    test('copyWith updates individual fields while preserving others', () {
      const base = LLMConfig();
      final updated = base.copyWith(
        kvCacheMaxSize: 1024,
        modelInactivityTtl: const Duration(minutes: 10),
      );

      expect(updated.kvCacheMaxSize, equals(1024));
      expect(updated.modelInactivityTtl, equals(const Duration(minutes: 10)));
      expect(updated.promptChunkTokens, equals(64)); // Preserved
      expect(updated.reusePromptPrefix, isTrue); // Preserved
    });

    test('equality and hashCode work properly', () {
      const config1 = LLMConfig(kvCacheMaxSize: 1024);
      const config2 = LLMConfig(kvCacheMaxSize: 1024);
      const config3 = LLMConfig(kvCacheMaxSize: 2048);

      expect(config1, equals(config2));
      expect(config1.hashCode, equals(config2.hashCode));
      expect(config1, isNot(equals(config3)));
    });

    test('toString contains all major parameters', () {
      const config = LLMConfig();
      final str = config.toString();
      expect(str, contains('kvCacheMaxSize: 4096'));
      expect(str, contains('modelInactivityTtl: 2m'));
    });

    test('copyWith updates promptChunkTokens and reusePromptPrefix, preserving others', () {
      const base = LLMConfig();
      final changed = base.copyWith(promptChunkTokens: 128, reusePromptPrefix: false);
      expect(changed.promptChunkTokens, equals(128));
      expect(changed.reusePromptPrefix, isFalse);
      expect(changed.kvCacheMaxSize, equals(4096));
    });

    test('configs differing only in promptChunkTokens or reusePromptPrefix are not equal', () {
      const base = LLMConfig();
      expect(base, isNot(equals(base.copyWith(promptChunkTokens: 32))));
      expect(base, isNot(equals(base.copyWith(reusePromptPrefix: false))));
    });

    test('toString includes promptChunkTokens and reusePromptPrefix', () {
      final str = const LLMConfig().toString();
      expect(str, contains('promptChunkTokens: 64'));
      expect(str, contains('reusePromptPrefix: true'));
    });

    test('generationTimeout defaults to 8 minutes', () {
      expect(const LLMConfig().generationTimeout,
          equals(const Duration(minutes: 8)));
    });

    test('copyWith updates generationTimeout, preserving others', () {
      final updated = const LLMConfig()
          .copyWith(generationTimeout: const Duration(seconds: 240));
      expect(updated.generationTimeout, equals(const Duration(seconds: 240)));
      expect(updated.promptChunkTokens, equals(64));
    });

    test('configs differing only in generationTimeout are not equal', () {
      const base = LLMConfig();
      expect(base,
          isNot(equals(base.copyWith(generationTimeout: const Duration(seconds: 1)))));
    });

    test('toString includes generationTimeout in seconds', () {
      expect(const LLMConfig().toString(), contains('generationTimeout: 480s'));
    });

    test('modelLoadTimeout defaults to 180s and takes part in copyWith and equality', () {
      const base = LLMConfig();
      expect(base.modelLoadTimeout, equals(const Duration(seconds: 180)));

      final longer = base.copyWith(modelLoadTimeout: const Duration(seconds: 300));
      expect(longer.modelLoadTimeout, equals(const Duration(seconds: 300)));
      expect(longer.generationTimeout, equals(base.generationTimeout));
      expect(longer, isNot(equals(base)));
    });

    // The limit was 400 MiB until 2026-12-12; the user raised it that evening ("yes you can raise to 600").
    test('kept prompt readings are off by default, from 200 tokens and within 600 MiB when on', () {
      const base = LLMConfig();
      expect(base.promptReadingsDirectory, isNull);
      expect(base.promptReadingMinTokens, 200);
      expect(base.promptReadingsMaxBytes, 600 * 1024 * 1024);
      expect(base.promptReadingsBuildTag, '');
    });

    test('the prompt reading settings take part in copyWith, equality and toString', () {
      const base = LLMConfig();
      final on = base.copyWith(
        promptReadingsDirectory: '/cache/prompt_readings',
        promptReadingMinTokens: 100,
        promptReadingsMaxBytes: 1000,
        promptReadingsBuildTag: '7',
      );
      expect(on.promptReadingsDirectory, '/cache/prompt_readings');
      expect(on.promptReadingMinTokens, 100);
      expect(on.promptReadingsMaxBytes, 1000);
      expect(on.promptReadingsBuildTag, '7');
      expect(on.promptChunkTokens, base.promptChunkTokens);
      // Preserved by a copy that changes something else.
      expect(on.copyWith(kvCacheMaxSize: 1024).promptReadingsDirectory, '/cache/prompt_readings');
      expect(on.copyWith(kvCacheMaxSize: 1024).promptReadingsBuildTag, '7');

      expect(on, equals(base.copyWith(
        promptReadingsDirectory: '/cache/prompt_readings',
        promptReadingMinTokens: 100,
        promptReadingsMaxBytes: 1000,
        promptReadingsBuildTag: '7',
      )));
      expect(on.hashCode, equals(on.copyWith().hashCode));
      expect(base, isNot(equals(base.copyWith(promptReadingsDirectory: '/cache/prompt_readings'))));
      expect(base, isNot(equals(base.copyWith(promptReadingMinTokens: 100))));
      expect(base, isNot(equals(base.copyWith(promptReadingsMaxBytes: 1000))));
      expect(base, isNot(equals(base.copyWith(promptReadingsBuildTag: '7'))));

      expect(base.toString(), contains('promptReadingsDirectory: null'));
      expect(on.toString(), contains('promptReadingsDirectory: /cache/prompt_readings'));
    });

    test('the notifier starts from the configuration it is given', () {
      const given = LLMConfig(promptReadingsDirectory: '/cache/prompt_readings', promptReadingsBuildTag: '7');
      final container = ProviderContainer(
        overrides: [llmConfigProvider.overrideWith(() => LLMConfigNotifier(given))],
      );
      addTearDown(container.dispose);
      expect(container.read(llmConfigProvider), given);

      final plain = ProviderContainer();
      addTearDown(plain.dispose);
      expect(plain.read(llmConfigProvider), const LLMConfig());
    });
  });
}
