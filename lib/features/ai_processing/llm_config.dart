import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Configuration for on-device LLM inference.
@immutable
class LLMConfig {
  /// Maximum token capacity for the Key-Value (KV) cache / context window: prompt and output
  /// together. Maps to `llama_context_params.n_ctx`; selectable per load. Default is 4096 tokens.
  final int kvCacheMaxSize;

  /// Idle time after which `ModelLifecycleManager` unloads the speech model from RAM.
  /// The language model is not governed by this value: a synthesis run unloads it when the
  /// run ends. Default is 2 minutes.
  final Duration modelInactivityTtl;

  /// Maximum time to wait for a single completion before generation is stopped
  /// and the call fails with a `TimeoutException` (partial text is discarded).
  /// Default is 8 minutes: a 4B model needed up to 6.8 minutes for a 700-word session on the
  /// Pixel 7a. Must stay below the synthesis wake-lock window.
  final Duration generationTimeout;

  /// Longest time to wait for the model to finish loading (one native call on the worker);
  /// after it the worker is killed. Default is 180 seconds.
  final Duration modelLoadTimeout;

  /// The most prompt tokens decoded per native call (`n_batch` = `n_ubatch`). A stop waits for at
  /// most one chunk, and a shared prompt start is reused up to a chunk boundary. Default is 64.
  final int promptChunkTokens;

  /// Whether a prompt reuses the memory of the chunks it shares with the previous prompt
  /// (IMPLEMENTATION.md 4.D). The reply is the same either way. Default is `true`.
  final bool reusePromptPrefix;

  /// The directory where the model's readings of the fixed instruction texts are kept in files
  /// between runs, so that a run restores them instead of reading the texts again (user decision
  /// 2026-12-07, IMPLEMENTATION.md 4.D). Only text the synthesis layer declares as fixed is ever
  /// kept. Belongs in the app's cache directory. Default is `null`: nothing is kept or restored.
  final String? promptReadingsDirectory;

  /// The fewest tokens a fixed prompt start must have for its reading to be kept; a shorter one
  /// is read faster than its file is worth. Default is 200.
  final int promptReadingMinTokens;

  /// The most bytes the kept readings may take together (about 144 KB per token with Qwen3 4B);
  /// the ones used longest ago are deleted first. Default is 600 MiB (about 629 MB; user decision
  /// 2026-12-12, raised from 400 MiB: the four readings of an ordinary run took 402 MB of its 419 MB, so
  /// a longer folder list or one more folder style put one of them out at every run).
  final int promptReadingsMaxBytes;

  /// Names the build of the app in the key of the kept readings, so that every update starts
  /// without them (the engine may have changed). The app passes its build number. Default is ''.
  final String promptReadingsBuildTag;

  const LLMConfig({
    this.kvCacheMaxSize = 4096,
    this.modelInactivityTtl = const Duration(minutes: 2),
    this.generationTimeout = const Duration(minutes: 8),
    this.modelLoadTimeout = const Duration(seconds: 180),
    this.promptChunkTokens = 64,
    this.reusePromptPrefix = true,
    this.promptReadingsDirectory,
    this.promptReadingMinTokens = 200,
    this.promptReadingsMaxBytes = 600 * 1024 * 1024,
    this.promptReadingsBuildTag = '',
  })  : assert(kvCacheMaxSize > 0, 'kvCacheMaxSize must be positive'),
        assert(promptChunkTokens > 0, 'promptChunkTokens must be positive'),
        assert(promptReadingMinTokens > 0, 'promptReadingMinTokens must be positive'),
        assert(promptReadingsMaxBytes >= 0, 'promptReadingsMaxBytes must not be negative');

  LLMConfig copyWith({
    int? kvCacheMaxSize,
    Duration? modelInactivityTtl,
    Duration? generationTimeout,
    Duration? modelLoadTimeout,
    int? promptChunkTokens,
    bool? reusePromptPrefix,
    String? promptReadingsDirectory,
    int? promptReadingMinTokens,
    int? promptReadingsMaxBytes,
    String? promptReadingsBuildTag,
  }) {
    return LLMConfig(
      kvCacheMaxSize: kvCacheMaxSize ?? this.kvCacheMaxSize,
      modelInactivityTtl: modelInactivityTtl ?? this.modelInactivityTtl,
      generationTimeout: generationTimeout ?? this.generationTimeout,
      modelLoadTimeout: modelLoadTimeout ?? this.modelLoadTimeout,
      promptChunkTokens: promptChunkTokens ?? this.promptChunkTokens,
      reusePromptPrefix: reusePromptPrefix ?? this.reusePromptPrefix,
      promptReadingsDirectory: promptReadingsDirectory ?? this.promptReadingsDirectory,
      promptReadingMinTokens: promptReadingMinTokens ?? this.promptReadingMinTokens,
      promptReadingsMaxBytes: promptReadingsMaxBytes ?? this.promptReadingsMaxBytes,
      promptReadingsBuildTag: promptReadingsBuildTag ?? this.promptReadingsBuildTag,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LLMConfig &&
          runtimeType == other.runtimeType &&
          kvCacheMaxSize == other.kvCacheMaxSize &&
          modelInactivityTtl == other.modelInactivityTtl &&
          generationTimeout == other.generationTimeout &&
          modelLoadTimeout == other.modelLoadTimeout &&
          promptChunkTokens == other.promptChunkTokens &&
          reusePromptPrefix == other.reusePromptPrefix &&
          promptReadingsDirectory == other.promptReadingsDirectory &&
          promptReadingMinTokens == other.promptReadingMinTokens &&
          promptReadingsMaxBytes == other.promptReadingsMaxBytes &&
          promptReadingsBuildTag == other.promptReadingsBuildTag;

  @override
  int get hashCode => Object.hash(kvCacheMaxSize, modelInactivityTtl, generationTimeout, modelLoadTimeout,
      promptChunkTokens, reusePromptPrefix, promptReadingsDirectory, promptReadingMinTokens, promptReadingsMaxBytes,
      promptReadingsBuildTag);

  @override
  String toString() {
    return 'LLMConfig(kvCacheMaxSize: $kvCacheMaxSize, '
        'modelInactivityTtl: ${modelInactivityTtl.inMinutes}m, generationTimeout: ${generationTimeout.inSeconds}s, '
        'promptChunkTokens: $promptChunkTokens, reusePromptPrefix: $reusePromptPrefix, '
        'promptReadingsDirectory: $promptReadingsDirectory)';
  }
}

/// Riverpod Notifier for managing runtime LLMConfig. Starts from the configuration it is given:
/// the app overrides the provider with one that names its cache directory (see `main.dart`).
class LLMConfigNotifier extends Notifier<LLMConfig> {
  final LLMConfig _initial;

  LLMConfigNotifier([this._initial = const LLMConfig()]);

  @override
  LLMConfig build() => _initial;

  void updateConfig(LLMConfig config) {
    state = config;
  }
}

final llmConfigProvider = NotifierProvider<LLMConfigNotifier, LLMConfig>(() {
  return LLMConfigNotifier();
});
