import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:eudaemonia/features/ai_processing/llm_service.dart';
import 'package:eudaemonia/features/ai_processing/prompt_readings_setup.dart' show promptReadingsFolder;
import 'package:eudaemonia/features/models/data/model_storage_root.dart';
import 'package:eudaemonia/features/settings/system_telemetry_service.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

import '../test/native/support/corpus_folders.dart';
import 'support/corpus_session_runner.dart';

// The time of a synthesis run of the shipped pipeline on the phone, without and with kept readings
// of the fixed instruction texts (`IMPLEMENTATION.md` 4.D). It plays the same corpus sessions as the
// Mac runner (`test/native/synthesis_corpus_host_eval_test.dart`, through the same session runner,
// `integration_test/support/corpus_session_runner.dart`) in replay mode, on `LLMService` as the app's
// synthesis run uses it, in two passes: `off` keeps no reading, `on` keeps them in a directory of its
// own. The model is loaded once per pass, so the runs of a pass share one loaded model.
//
// Input, pushed to the app's external files directory (`getExternalStorageDirectory()`):
//   synthesis_eval/timing/speakers.json        the corpus's speakers.json
//   synthesis_eval/timing/sessions/*.json      sessions in the corpus's format (a list per file)
//   <model file>                               qwen3-4b.gguf, or the profile's model file
// Output, next to the input:
//   synthesis_eval/timing/out_off/<id>.json    result files of the Mac runner's format, scored by
//   synthesis_eval/timing/out_on/<id>.json       `tool/synthesis_lab/check.py --run <pulled dir>`
//   synthesis_eval/timing/timing_summary.json  the figures of every run, and per pass the load time,
//                                                memory and thermal state, and the kept readings' size
// and one `SYN_TIMING|...` line per run, session and pass in the drive log.
//
// Overridable with --dart-define:
//   TIMING_PROFILE=qwen3_1_7b   the shipped profile to run (default qwen3_4b), looked up as the Mac runner does
//   TIMING_MODEL=<file>         the model file in the external files directory, or an absolute path
//                               (default: the profile's own model file name, qwen3-4b.gguf for qwen3_4b)
//   TIMING_EXPORT_ONLY=true     runs nothing and deletes nothing: only opens the results of an earlier
//                               run to `adb pull` (see below)
//
// On an iPhone (there is no external files directory there) the work directory is
// `<getTemporaryDirectory()>/synthesis_eval/timing`, which is the app's `Library/Caches/synthesis_eval/timing`,
// and a model file name is looked up in the folder of the app's own downloads (`modelStorageRootPath()`,
// `Application Support/models`); an absolute TIMING_MODEL path works as on Android. The layout under the
// work directory is the one above. A Mac copies the input in and the results out (no `chmod` is done):
//   xcrun devicectl device copy to --device <id> --domain-type appDataContainer \
//     --domain-identifier org.hashilabs.eudaemonia --source <local folder> --destination Library/Caches/synthesis_eval
//   xcrun devicectl device copy from --device <id> --domain-type appDataContainer \
//     --domain-identifier org.hashilabs.eudaemonia --source Library/Caches/synthesis_eval/timing --destination <local folder>
// (`<local folder>` holds `timing/speakers.json` and `timing/sessions/`.) Run with
//   flutter drive --driver=test_driver/integration_test.dart --target=integration_test/synthesis_run_timing_test.dart \
//     -d <id> --profile --keep-app-running --dart-define=TIMING_PROFILE=qwen3_1_7b
// The app's `SystemTelemetryService` has no iOS side yet, so the summary's `appMemoryMb` and thermal fields
// stay null there; on iOS the test reads two figures itself (`rssMb` from `ProcessInfo.currentRss` and
// `availableMb`, the app's remaining allowance from `os_proc_available_memory`), puts them into the summary
// beside the snapshots and prints them in `SYN_TIMING_MEM|...` lines after the model is loaded and at the
// end of each pass.
//
// What the test writes belongs to the app's own user and group, which `adb` is not in, so the test
// opens its results to every user when it ends (`chmod`), and `adb pull` can then fetch them. Push the
// input with `adb push` and make its folders writable for the app first:
//   adb shell chmod -R 777 /sdcard/Android/data/org.hashilabs.eudaemonia/files/synthesis_eval
//
// The profile is the shipped one, as it is: its own `subjectNotes` and note form. Folders carry the
// journal style as the Mac runner's `checklist` form gives them. The test opens no database and
// touches only `synthesis_eval/timing/` and its own readings directory in the temporary directory,
// never the app's own `prompt_readings`.
const _modelOption = String.fromEnvironment('TIMING_MODEL');
const _profileOption = String.fromEnvironment('TIMING_PROFILE', defaultValue: 'qwen3_4b');
const _exportOnly = bool.fromEnvironment('TIMING_EXPORT_ONLY');

/// The test's own readings folder inside the temporary directory (the app's cache directory on
/// Android, where the app's real readings are in [promptReadingsFolder]: a different folder).
const _readingsFolder = 'synthesis_timing_readings';
const _readingsBuildTag = 'timing';

/// The app's own memory and thermal reading (the same service the settings screen uses).
const _telemetry = SystemTelemetryService();

double _megabytes(int bytes) => double.parse((bytes / (1024 * 1024)).toStringAsFixed(1));

/// App memory and thermal state of the phone now.
Future<Map<String, Object?>> _snapshot() async {
  final t = await _telemetry.read();
  final memory = t?.appMemoryBytes;
  return {
    'appMemoryMb': memory == null ? null : _megabytes(memory),
    'thermalStatus': t?.thermalStatus,
    'thermalLabel': t?.thermalStatusLabel,
    'thermalHeadroom': t?.thermalHeadroom,
    if (Platform.isIOS) ...?_iosMemory(),
  };
}

/// iOS only: the process's resident memory and what the system still lets the app allocate, in MB
/// (the app's telemetry service has no iOS side yet). Never called on Android.
Map<String, Object?>? _iosMemory() {
  if (!Platform.isIOS) return null;
  final available = DynamicLibrary.process().lookupFunction<Size Function(), int Function()>('os_proc_available_memory');
  return {'rssMb': _megabytes(ProcessInfo.currentRss), 'availableMb': _megabytes(available())};
}

void _printMemory(String pass, String when) {
  final memory = _iosMemory();
  if (memory == null) return;
  // ignore: avoid_print
  print('SYN_TIMING_MEM|pass=$pass|when=$when|rssMb=${memory['rssMb']}|availableMb=${memory['availableMb']}');
}

/// The work directory and the folder a relative model file name is looked up in, by platform.
Future<({Directory root, String modelFolder})> _folders() async {
  if (Platform.isIOS) {
    final modelFolder = await modelStorageRootPath();
    if (modelFolder == null) fail('The folder of the model files is not known.');
    return (
      root: Directory('${(await getTemporaryDirectory()).path}/synthesis_eval/timing'),
      modelFolder: modelFolder,
    );
  }
  final external = (await getExternalStorageDirectory())!;
  return (root: Directory('${external.path}/synthesis_eval/timing'), modelFolder: external.path);
}

/// The files of [directory] and their bytes together; zero when it does not exist.
({int files, int bytes}) _sizeOf(Directory directory) {
  if (!directory.existsSync()) return (files: 0, bytes: 0);
  var files = 0;
  var bytes = 0;
  for (final entry in directory.listSync(recursive: true, followLinks: false)) {
    if (entry is! File) continue;
    files++;
    bytes += entry.lengthSync();
  }
  return (files: files, bytes: bytes);
}

void _deleteDirectory(Directory directory) {
  if (directory.existsSync()) directory.deleteSync(recursive: true);
}

final int Function(Pointer<Utf8>, int) _chmod = DynamicLibrary.process()
    .lookupFunction<Int32 Function(Pointer<Utf8>, Uint32), int Function(Pointer<Utf8>, int)>('chmod');

/// Opens [root] and everything in it that the app owns to every user, so that `adb pull` can read
/// what the test wrote (the files pushed with `adb` belong to the shell and stay as they are).
void _openToAdb(Directory root) {
  if (Platform.isIOS || !root.existsSync()) return; // iOS: a Mac copies the files with `devicectl`
  for (final entry in [root, ...root.listSync(recursive: true, followLinks: false)]) {
    final path = entry.path.toNativeUtf8();
    try {
      _chmod(path, entry is Directory ? 0x1ff : 0x1b6); // 0777 and 0666
    } finally {
      malloc.free(path);
    }
  }
}

void _print(String line) {
  // ignore: avoid_print
  print('SYN_TIMING|$line');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Synthesis run timing on the phone (replay of the corpus without and with kept readings)',
      timeout: const Timeout(Duration(minutes: 180)), (tester) async {
    final profile = corpusProfileNamed(_profileOption, optionName: 'TIMING_PROFILE');
    final folders = await _folders();
    final root = folders.root;
    if (_exportOnly) {
      // Before anything is read or deleted: the results of the earlier run stay as they are.
      _openToAdb(root);
      _print('export|opened ${root.path}');
      return;
    }
    final speakersFile = File('${root.path}/speakers.json');
    final sessionsDirectory = Directory('${root.path}/sessions');
    if (!speakersFile.existsSync()) {
      fail('Speakers not found at ${speakersFile.path}. Push the corpus speakers.json there first.');
    }
    final sessionFiles = !sessionsDirectory.existsSync()
        ? <File>[]
        : (sessionsDirectory.listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()
          ..sort((a, b) => a.path.compareTo(b.path)));
    if (sessionFiles.isEmpty) {
      fail('No sessions found in ${sessionsDirectory.path}. Push corpus session files (*.json) there first.');
    }
    final modelPath = _modelOption.startsWith('/')
        ? _modelOption
        : '${folders.modelFolder}/${_modelOption.isEmpty ? profile.modelFileName : _modelOption}';
    if (!File(modelPath).existsSync()) fail('Model not found at $modelPath.');
    final modelFile = modelPath.split('/').last;

    final speakers = (jsonDecode(speakersFile.readAsStringSync()) as Map<String, Object?>).cast<String, CorpusJson>();
    final sessions = <CorpusJson>[
      for (final f in sessionFiles) ...(jsonDecode(f.readAsStringSync()) as List<Object?>).cast<CorpusJson>(),
    ]..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
    for (final session in sessions) {
      if (speakers[session['speaker']] == null) {
        fail('Session ${session['id']}: unknown speaker ${session['speaker']} (not in ${speakersFile.path}).');
      }
    }

    // The readings of the pass `on`: in a folder of this test, never the app's own.
    expect(_readingsFolder, isNot(promptReadingsFolder));
    final temporary = await getTemporaryDirectory();
    final readingsDirectory = Directory('${temporary.path}/$_readingsFolder');
    expect(readingsDirectory.path.endsWith('/$_readingsFolder'), isTrue);

    final summaryPath = '${root.path}/timing_summary.json';
    final passes = <Map<String, Object?>>[];
    void save() => writeCorpusJson(summaryPath, {
          'settings': {
            'profile': _profileOption,
            'mode': 'replay',
            'subjectNotes': profile.subjectNotes,
            'model': modelFile,
            'sessions': [for (final s in sessions) s['id']],
          },
          'passes': passes,
        });
    if (File(summaryPath).existsSync()) File(summaryPath).deleteSync();

    Future<void> runPass(String name, {required Directory? readings}) async {
      final out = Directory('${root.path}/out_$name');
      _deleteDirectory(out);
      out.createSync(recursive: true);
      if (readings != null) _deleteDirectory(readings);

      final service = LLMService(
        config: LLMConfig(
          promptReadingsDirectory: readings?.path,
          promptReadingsBuildTag: readings == null ? '' : _readingsBuildTag,
        ),
      );
      final pass = <String, Object?>{'name': name, 'readings': readings != null};
      final sessionRecords = <Map<String, Object?>>[];
      pass['sessions'] = sessionRecords;
      passes.add(pass);
      try {
        pass['before'] = await _snapshot();
        final watch = Stopwatch()..start();
        await service.initialize(modelPath);
        watch.stop();
        pass['loadMs'] = watch.elapsedMilliseconds;
        pass['loadSeconds'] = (watch.elapsedMilliseconds / 100).round() / 10;
        pass['afterLoad'] = await _snapshot();
        _printMemory(name, 'afterLoad');
        save();

        final model = LlmServiceCorpusModel(service);
        for (final session in sessions) {
          final id = session['id'] as String;
          final speaker = speakers[session['speaker']]!;
          final reports = <CorpusRunReport>[];
          final result = await runCorpusSession(
            session,
            model: model,
            profile: profile,
            profileName: _profileOption,
            modelFile: modelFile,
            mode: 'replay',
            subjectNotes: profile.subjectNotes,
            writeForm: 'checklist',
            readings: readings != null,
            folders: corpusFolders(speaker['folders'], journalStyle: true),
            onRunFinished: (report) {
              reports.add(report);
              _print('run|pass=$name|session=$id|run=${report.index}|thoughts=${report.thoughts}'
                  '|turns=${report.turns}|ms=${report.milliseconds}|promptTokens=${report.promptTokens}'
                  '|reusedPromptTokens=${report.reusedPromptTokens}'
                  '|restoredPromptTokens=${report.restoredPromptTokens}|outputTokens=${report.outputTokens}');
            },
          );
          writeCorpusJson('${out.path}/$id.json', result.json);
          final record = <String, Object?>{
            'id': id,
            'seconds': result.seconds,
            'thoughts': result.thoughts,
            'notes': result.notes,
            'unfiled': result.unfiled,
            'unwritten': result.unwritten,
            'rejections': result.rejections,
            'turns': result.turns,
            'promptTokens': result.promptTokens,
            'reusedPromptTokens': result.reusedPromptTokens,
            'restoredPromptTokens': result.restoredPromptTokens,
            'outputTokens': result.outputTokens,
            'runs': [
              for (final r in reports)
                {
                  'index': r.index,
                  'thoughts': r.thoughts,
                  'turns': r.turns,
                  'ms': r.milliseconds,
                  'promptTokens': r.promptTokens,
                  'reusedPromptTokens': r.reusedPromptTokens,
                  'restoredPromptTokens': r.restoredPromptTokens,
                  'outputTokens': r.outputTokens,
                },
            ],
          };
          var kept = '';
          if (readings != null) {
            final size = _sizeOf(readings);
            record['readingsFiles'] = size.files;
            record['readingsBytes'] = size.bytes;
            kept = '|readingsFiles=${size.files}|readingsBytes=${size.bytes}';
          }
          sessionRecords.add(record);
          save();
          _print('session|pass=$name|session=$id|runs=${reports.length}|turns=${result.turns}'
              '|seconds=${result.seconds}|promptTokens=${result.promptTokens}'
              '|reusedPromptTokens=${result.reusedPromptTokens}'
              '|restoredPromptTokens=${result.restoredPromptTokens}|outputTokens=${result.outputTokens}$kept');
        }
        pass['after'] = await _snapshot();
        _printMemory(name, 'end');
        save();
      } finally {
        // No model is left loaded between the passes or when the test ends.
        await service.dispose();
        await Future<void>.delayed(const Duration(seconds: 5));
        pass['afterDispose'] = await _snapshot();
        save();
      }
      final before = pass['before'] as Map<String, Object?>;
      final after = pass['after'] as Map<String, Object?>;
      _print('pass|pass=$name|loadSeconds=${pass['loadSeconds']}'
          '|memoryBeforeMb=${before['appMemoryMb']}|memoryAfterMb=${after['appMemoryMb']}'
          '|thermalBefore=${before['thermalLabel']}|thermalAfter=${after['thermalLabel']}'
          '|headroomBefore=${before['thermalHeadroom']}|headroomAfter=${after['thermalHeadroom']}');
    }

    try {
      await runPass('off', readings: null);
      await runPass('on', readings: readingsDirectory);
    } finally {
      _deleteDirectory(readingsDirectory);
      _openToAdb(root);
    }

    expect(passes.length, 2);
  });
}
