// The model path of the iOS version, in the simulator or on an iPhone (IMPLEMENTATION.md Section 5): the real
// `model_files` channel downloads and verifies the speech model and the smaller writing model
// (about 1.8 GB over the network, once; a second run finds them ready), the speech model transcribes
// the synthetic samples of the repository, and the writing model is loaded from the embedded llama
// framework and writes a reply. In the simulator its speed says nothing about an iPhone.
//
// On an iPhone (profile build, the app and its files are kept): copy the samples into the app's
// caches folder with `xcrun devicectl device copy to --device <id> --domain-type appDataContainer
// --domain-identifier org.hashilabs.eudaemonia --source <folder with manifest.json and synthetic/>
// --destination Library/Caches/voice_samples`, then
//   ~/flutter/bin/flutter drive --driver=test_driver/integration_test.dart \
//     --target=integration_test/ios_model_path_test.dart -d <device id> --profile --keep-app-running \
//     --dart-define=SAMPLES_DIR=@caches/voice_samples --dart-define=WRITING_MODEL=1.7b   (or 4b)
// and reinstall the release app afterwards. It prints the speeds and, every half second, what iOS
// still allows the app in memory (`IOS_MEM`).
//
// In the simulator:
//   ~/flutter/bin/flutter test integration_test/ios_model_path_test.dart -d <simulator id> \
//     --dart-define=SAMPLES_DIR=$PWD/integration_test/voice_samples
//
// A simulated app can read the Mac's files, which is how the samples reach it.
import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:eudaemonia/features/ai_processing/llm_service.dart';
import 'package:eudaemonia/features/ai_processing/stt_service.dart';
import 'package:eudaemonia/features/models/data/model_files_channel.dart';
import 'package:eudaemonia/features/models/data/model_storage_root.dart';
import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

import 'support/text_eval.dart' show wordErrorRate;

const _samplesDirDefine = String.fromEnvironment('SAMPLES_DIR');

/// `4b` runs the larger writing model; anything else the 1.7B. The test calls the model files
/// channel and the writing service directly, so the screen's device-fit rule is not in its way:
/// that is how the 4B is measured on a phone the rule excludes.
const _writingModel = String.fromEnvironment('WRITING_MODEL', defaultValue: '1.7b');

/// A real iPhone cannot read the Mac's files: copy the samples into the app's caches folder
/// (`xcrun devicectl device copy to --domain-type appDataContainer ...`, destination
/// `Library/Caches/voice_samples`) and pass `SAMPLES_DIR=@caches/voice_samples`.
Future<String> _resolveSamplesDir() async => _samplesDirDefine.startsWith('@caches/')
    ? '${(await getTemporaryDirectory()).path}/${_samplesDirDefine.substring('@caches/'.length)}'
    : _samplesDirDefine;

int _rssMb() => ProcessInfo.currentRss ~/ (1024 * 1024);

/// What iOS still allows this app before it ends it for memory (`os_proc_available_memory`), in MB.
final int Function() _availableBytes = DynamicLibrary.process()
    .lookupFunction<Size Function(), int Function()>('os_proc_available_memory');
String _memory() => 'rss=${_rssMb()} MB available=${_availableBytes() ~/ (1024 * 1024)} MB';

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

    const writing = _writingModel == '4b' ? ModelCatalogue.qwen3_4b : ModelCatalogue.qwen3_1_7b;
    // ignore: avoid_print
    print('IOS_MODELS writing model ${writing.id} fitsDevice=${ModelCatalogue.fitsDevice(writing, device.totalRamMb)} '
        '${_memory()}');
    const specs = [ModelCatalogue.parakeetV2, writing];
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
    final samplesDir = await _resolveSamplesDir();
    expect(samplesDir, isNotEmpty, reason: 'pass --dart-define=SAMPLES_DIR=<repo>/integration_test/voice_samples');
    final manifest = (jsonDecode(File('$samplesDir/manifest.json').readAsStringSync()) as List)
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
      final wav = '$samplesDir/${entry['file']}';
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
    await tester.runAsync(() => llm.initialize('$root/${writing.files.single.relativePath}'));
    // ignore: avoid_print
    print('IOS_LLM loaded in ${llmLoad.elapsedMilliseconds} ms ${_memory()}');
    const prompt = '<|im_start|>user\nName three fruits, separated by commas. /no_think<|im_end|>\n'
        '<|im_start|>assistant\n<think>\n\n</think>\n\n';
    // The memory every half second while the model works, so a run iOS ends leaves its trail.
    final trail = Timer.periodic(const Duration(milliseconds: 500), (_) {
      // ignore: avoid_print
      print('IOS_MEM ${_memory()}');
    });
    final turn = Stopwatch()..start();
    final reply = (await tester.runAsync(() => llm.generate(prompt, maxOutputTokens: 40)))!;
    // ignore: avoid_print
    print('IOS_LLM ${turn.elapsedMilliseconds} ms promptTokens=${reply.promptTokens} text=${reply.text.trim()}');
    // A longer turn, for the speed and the memory of reading and writing on this device.
    final thoughts = List.generate(12, (i) => 'Thought ${i + 1}: I should remember to sort the garage shelves, '
        'call the plumber about the kitchen tap and plan the weekend trip with the family.').join('\n');
    final longPrompt = '<|im_start|>user\nRewrite these thoughts as one short organised note with headings.\n'
        '$thoughts /no_think<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n';
    final long = (await tester.runAsync(() => llm.generate(longPrompt, maxOutputTokens: 200)))!;
    double perSecond(int tokens, int ms) => ms <= 0 ? 0 : tokens * 1000 / ms;
    // ignore: avoid_print
    print('IOS_LLM long promptTokens=${long.promptTokens} readMs=${long.readMs} '
        '(${perSecond(long.promptTokens, long.readMs).toStringAsFixed(1)} tok/s) outputTokens=${long.outputTokens} '
        'writeMs=${long.writeMs} (${perSecond(long.outputTokens, long.writeMs).toStringAsFixed(1)} tok/s) '
        'threads=${long.readingThreads}/${long.writingThreads} ${_memory()}');
    // A turn that writes long enough to time the writing.
    const storyPrompt = '<|im_start|>user\nWrite a story of about two hundred words about a lighthouse keeper. '
        '/no_think<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n';
    final story = (await tester.runAsync(() => llm.generate(storyPrompt, maxOutputTokens: 150)))!;
    // ignore: avoid_print
    print('IOS_LLM story outputTokens=${story.outputTokens} writeMs=${story.writeMs} '
        '(${perSecond(story.outputTokens, story.writeMs).toStringAsFixed(1)} tok/s) ${_memory()}');
    trail.cancel();
    await tester.runAsync(llm.dispose);
    // ignore: avoid_print
    print('IOS_LLM disposed ${_memory()}');
    expect(reply.text.trim(), isNotEmpty);
    expect(reply.text.toLowerCase(), contains(','));
  });
}
