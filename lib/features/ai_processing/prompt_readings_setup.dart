import 'dart:io';

import 'package:flutter/services.dart' show appBuildNumber;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';

import 'llm_config.dart';
import 'prompt_reading_store.dart';

/// The folder of the app's cache directory that holds the kept prompt readings.
const String promptReadingsFolder = 'prompt_readings';

/// [base] with the model's readings of the fixed instruction texts kept between runs (user
/// decision 2026-12-07): in [promptReadingsFolder] of the app's cache directory, which is not
/// backed up and which Android may clear (a reading is then made again), under the app's build
/// number, so every update of the app starts without readings.
///
/// Never throws: without a cache directory [base] is returned and nothing is kept.
Future<LLMConfig> withPromptReadingsInCache(
  LLMConfig base, {
  Future<Directory> Function() cacheDirectory = getApplicationCacheDirectory,
  String? buildNumber = appBuildNumber,
  AppLogger? logger,
}) async {
  try {
    final cache = await cacheDirectory();
    return base.copyWith(
      promptReadingsDirectory: '${cache.path}/$promptReadingsFolder',
      promptReadingsBuildTag: buildNumber ?? 'unnumbered',
    );
  } catch (e) {
    logger?.warning('[LLMService] No cache directory, so prompt readings are not kept: $e');
    return base;
  }
}

/// Deletes every kept prompt reading, of every model. Called when a language model is deleted
/// (its readings are of no use without it). Does nothing when none are kept; never throws.
final promptReadingsCleanerProvider = Provider<Future<void> Function()>((ref) {
  final directory = ref.watch(llmConfigProvider).promptReadingsDirectory;
  final logger = ref.watch(appLoggerProvider);
  return () async {
    if (directory == null) return;
    try {
      await PromptReadingStore.deleteAll(directory);
    } catch (e) {
      logger.warning('[LLMService] Could not delete the kept prompt readings: $e');
    }
  };
});
