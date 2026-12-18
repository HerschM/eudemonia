// The iOS native layer in the simulator (IMPLEMENTATION.md Section 5): the Swift capture core records
// a thought into the capture inbox over the real `capture` channel, the recording plays back over the
// `audio_playback` channel, and the embedded llama framework opens. Simulator only; it starts no model.
//
//   xcrun simctl privacy booted grant microphone org.hashilabs.eudaemonia   (after the first install)
//   ~/flutter/bin/flutter test integration_test/ios_native_core_test.dart -d "iPhone 17"
//
// The simulator records through the Mac's microphone, so what is checked is the file (a whole WAV of
// about the recorded length), not what is heard in it.
import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:eudaemonia/features/ai_processing/native/llama_backend.dart';
import 'package:eudaemonia/features/capture/native_capture_channel.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('iOS: the embedded llama framework opens and exports the binding\'s entry points', (tester) async {
    if (!Platform.isIOS) return markTestSkipped('iOS only');
    final library = DynamicLibrary.open(NativeLlamaBackend.defaultLibraryPath);
    for (final symbol in const [
      'llama_backend_init',
      'llama_model_load_from_file',
      'llama_attach_threadpool',
      'ggml_threadpool_new',
    ]) {
      expect(library.providesSymbol(symbol), isTrue, reason: symbol);
    }
    final info = library
        .lookupFunction<Pointer<Uint8> Function(), Pointer<Uint8> Function()>('llama_print_system_info')();
    final bytes = <int>[];
    for (var i = 0; info[i] != 0; i++) {
      bytes.add(info[i]);
    }
    // ignore: avoid_print
    print('IOS_LLAMA_SYSTEM_INFO ${String.fromCharCodes(bytes)}');
    expect(bytes, isNotEmpty);
  });

  testWidgets('iOS: a recording is saved to the inbox as a whole WAV and plays back', (tester) async {
    if (!Platform.isIOS) return markTestSkipped('iOS only');
    final channel = NativeCaptureChannel();
    final states = <NativeCaptureState>[];
    final saved = Completer<PendingCapture>();
    channel.setListeners(
      onStateChanged: states.add,
      onCaptureSaved: (capture) {
        if (!saved.isCompleted) saved.complete(capture);
      },
    );
    addTearDown(channel.clearListeners);

    expect((await channel.getState()).isRecording, isFalse);
    final before = await channel.listPendingCaptures();

    final started = await channel.start();
    expect(started.isRecording, isTrue,
        reason: 'not recording: is the microphone permission granted to the app in the simulator?');
    expect(started.startedAtMs, isNotNull);
    expect(started.maxDurationMs, 5 * 60 * 1000);
    // A second start while recording changes nothing.
    expect((await channel.start()).startedAtMs, started.startedAtMs);

    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 3)));
    final stopped = await channel.stop();
    expect(stopped.isRecording, isFalse);

    final capture = await tester.runAsync(() => saved.future.timeout(const Duration(seconds: 5)));
    expect(capture, isNotNull);
    expect(capture!.startedAtMs, started.startedAtMs);
    final file = File(capture.path);
    expect(file.existsSync(), isTrue);
    expect(capture.path, endsWith('/capture_inbox/${started.startedAtMs}.wav'));

    final bytes = await tester.runAsync(file.readAsBytes) as Uint8List;
    final header = ByteData.sublistView(bytes, 0, 44);
    expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WAVE');
    expect(header.getUint16(22, Endian.little), 1, reason: 'channels');
    expect(header.getUint32(24, Endian.little), 16000, reason: 'sample rate');
    expect(header.getUint16(34, Endian.little), 16, reason: 'bits per sample');
    final dataBytes = header.getUint32(40, Endian.little);
    expect(dataBytes, bytes.length - 44, reason: 'the header states the data that is there');
    final seconds = dataBytes / 32000;
    // ignore: avoid_print
    print('IOS_CAPTURE path=${capture.path} seconds=${seconds.toStringAsFixed(2)} '
        'peak=${_peak(bytes)} states=${states.map((s) => s.isRecording).toList()}');
    expect(seconds, inInclusiveRange(2.0, 4.0));
    expect(states.map((s) => s.isRecording), containsAllInOrder([true, false]));

    final after = await channel.listPendingCaptures();
    expect(after.length, before.length + 1);
    expect(after.last.path, capture.path);

    // Playback of that recording: it starts, and the end of the file is reported.
    const playback = MethodChannel('org.hashilabs.eudaemonia/audio_playback');
    final finished = Completer<void>();
    playback.setMethodCallHandler((call) async {
      if (call.method == 'onAudioPlaybackComplete' && !finished.isCompleted) finished.complete();
    });
    addTearDown(() => playback.setMethodCallHandler(null));
    await playback.invokeMethod<Object?>('playAudio', {'path': capture.path});
    await tester.runAsync(() => finished.future.timeout(const Duration(seconds: 10)));
    expect(finished.isCompleted, isTrue);

    // Leave the simulator as it was found: the test's recording is not left for the app to ingest.
    file.deleteSync();
  });
}

/// The largest absolute 16-bit sample: 0 means the simulator recorded pure silence.
int _peak(Uint8List wav) {
  final samples = ByteData.sublistView(wav, 44);
  var peak = 0;
  for (var i = 0; i + 1 < samples.lengthInBytes; i += 2) {
    final value = samples.getInt16(i, Endian.little).abs();
    if (value > peak) peak = value;
  }
  return peak;
}
