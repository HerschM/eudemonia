// The model path of the iOS version in the simulator (IMPLEMENTATION.md Section 5): the real
// `model_files` channel downloads and verifies the speech model and the smaller writing model
// (about 1.8 GB over the network, once; a second run finds them ready), the speech model transcribes
// the synthetic samples of the repository, and the writing model is loaded from the embedded llama
// framework and writes a reply. Simulator only: its speed says nothing about an iPhone.
//
//   ~/flutter/bin/flutter test integration_test/ios_model_path_test.dart -d <simulator id> \
//     --dart-define=SAMPLES_DIR=$PWD/integration_test/voice_samples
//
// A simulated app can read the Mac's files, which is how the samples reach it.
import 'dart:convert';
import 'dart:io';

import 'package:eudaemonia/features/ai_processing/llm_service.dart';
import 'package:eudaemonia/features/ai_processing/stt_service.dart';
import 'package:eudaemonia/features/models/data/model_files_channel.dart';
import 'package:eudaemonia/features/models/data/model_storage_root.dart';
import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/text_eval.dart' show wordErrorRate;

const _samplesDir = String.fromEnvironment('SAMPLES_DIR');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('iOS: models download and verify, speech is transcribed, the writing model replies',
      timeout: const Timeout(Duration(minutes: 60)), (tester) async {
    if (!Platform.isIOS) return markTestSkipped('iOS only');
    final channel = ModelFilesChannel();
    final root = (await modelStorageRootPath())!;

    final device = await channel.getDeviceInfo();
    // ignore: avoid_print
    print('IOS_MODELS device totalRamMb=${device.totalRamMb} freeStorageBytes=${device.freeStorageBytes} root=$root');
    expect(device.totalRamMb, isNotNull);
    expect(device.freeStorageBytes, isNotNull);

    const specs = [ModelCatalogue.parakeetV2, ModelCatalogue.qwen3_1_7b];
    final files = [for (final spec in specs) ...spec.files];
    final queries = [for (final f in files) ModelFileQuery(relativePath: f.relativePath, sizeBytes: f.sizeBytes)];

    Future<List<ModelFileStatus>> status() async => (await tester.runAsync(() => channel.status(queries)))!;

    final watch = Stopwatch()..start();
    final first = await status();
    for (final spec in specs) {
      for (final file in spec.files) {
        final now = first.firstWhere((s) => s.relativePath == file.relativePath,
            orElse: () => ModelFileStatus.absent(file.relativePath));
        if (now.state == ModelFileState.ready) continue;
        final accepted = await channel.download(
          relativePath: file.relativePath,
          urls: file.urls,
          sha256: file.sha256,
          sizeBytes: file.sizeBytes,
          title: spec.displayName,
          wifiOnly: false,
        );
        expect(accepted, isTrue, reason: file.relativePath);
      }
    }

    var lastLine = '';
    while (true) {
      final now = await status();
      final line = now.map((s) => '${s.relativePath.split('/').last}:${s.state.name}'
          '${s.totalBytes > 0 ? ' ${(100 * s.downloadedBytes / s.totalBytes).floor()}%' : ''}'
          '${s.reason == null ? '' : ' (${s.reason})'}').join(' | ');
      if (line != lastLine) {
        // ignore: avoid_print
        print('IOS_MODELS ${watch.elapsed.inSeconds}s $line');
        lastLine = line;
      }
      final failed = now.where((s) => s.state == ModelFileState.failed).toList();
      expect(failed, isEmpty, reason: 'a download failed: $failed');
      if (now.length == files.length && now.every((s) => s.state == ModelFileState.ready)) break;
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 5)));
    }
    // ignore: avoid_print
    print('IOS_MODELS all ready after ${watch.elapsed.inSeconds}s');
    for (final file in files) {
      expect(File('$root/${file.relativePath}').lengthSync(), file.sizeBytes, reason: file.relativePath);
    }

    // Speech: the synthetic samples, as the Android evaluation reads them.
    expect(_samplesDir, isNotEmpty, reason: 'pass --dart-define=SAMPLES_DIR=<repo>/integration_test/voice_samples');
    final manifest = (jsonDecode(File('$_samplesDir/manifest.json').readAsStringSync()) as List)
        .cast<Map<String, dynamic>>()
        .where((e) => (e['file'] as String).startsWith('synthetic/') && e['reference'] != null)
        .take(5)
        .toList();
    final stt = STTService();
    final sttLoad = Stopwatch()..start();
    await tester.runAsync(() => stt.initialize('$root/${ModelCatalogue.parakeetV2.directory}'));
    // ignore: avoid_print
    print('IOS_STT loaded in ${sttLoad.elapsedMilliseconds} ms');
    final errors = <double>[];
    for (final entry in manifest) {
      final wav = '$_samplesDir/${entry['file']}';
      final one = Stopwatch()..start();
      final text = ((await tester.runAsync(() => stt.transcribe(wav))) ?? '').trim();
      final wer = wordErrorRate(entry['reference'] as String, text);
      errors.add(wer);
      // ignore: avoid_print
      print('IOS_STT ${entry['id']} ${one.elapsedMilliseconds} ms wer=${wer.toStringAsFixed(3)} text=$text');
      expect(text, isNotEmpty, reason: entry['id'] as String);
    }
    stt.dispose();
    final meanWer = errors.reduce((a, b) => a + b) / errors.length;
    // ignore: avoid_print
    print('IOS_STT mean wer=${meanWer.toStringAsFixed(3)} over ${errors.length} samples');
    expect(meanWer, lessThan(0.25));

    // Writing: the embedded llama framework loads the model and generates.
    final llm = LLMService(config: const LLMConfig());
    final llmLoad = Stopwatch()..start();
    await tester.runAsync(() => llm.initialize('$root/${ModelCatalogue.qwen3_1_7b.files.single.relativePath}'));
    // ignore: avoid_print
    print('IOS_LLM loaded in ${llmLoad.elapsedMilliseconds} ms');
    const prompt = '<|im_start|>user\nName three fruits, separated by commas. /no_think<|im_end|>\n'
        '<|im_start|>assistant\n<think>\n\n</think>\n\n';
    final turn = Stopwatch()..start();
    final reply = (await tester.runAsync(() => llm.generate(prompt, maxOutputTokens: 40)))!;
    // ignore: avoid_print
    print('IOS_LLM ${turn.elapsedMilliseconds} ms promptTokens=${reply.promptTokens} text=${reply.text.trim()}');
    await tester.runAsync(llm.dispose);
    expect(reply.text.trim(), isNotEmpty);
    expect(reply.text.toLowerCase(), contains(','));
  });
}
