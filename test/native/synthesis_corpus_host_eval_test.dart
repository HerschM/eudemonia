import 'dart:convert';
import 'dart:io';

import 'package:eudaemonia/features/ai_processing/llama_isolate_engine.dart';
import 'package:eudaemonia/features/ai_processing/llm_service.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/support/corpus_session_runner.dart';
import 'support/corpus_folders.dart';

// The synthesis lab's corpus runner (TASK-140; `tool/synthesis_lab/README.md` Sections 2 to 4):
// runs the real SynthesisEngine on the real llama.cpp library over every invented session of the
// corpus and writes one result file per session, for `tool/synthesis_lab/check.py` to score.
//
//   EUDAEMONIA_LLAMA_LIB=<build>/bin/libllama.dylib EUDAEMONIA_LLAMA_MODEL=models/eval/<model>.gguf \
//   EUDAEMONIA_CORPUS=tool/synthesis_lab/corpus EUDAEMONIA_EVAL_OUT=tool/synthesis_lab/out/<pass> \
//     flutter test test/native/synthesis_corpus_host_eval_test.dart
//
// Optional: EUDAEMONIA_EVAL_PROFILE (qwen3_4b | qwen3_1_7b), EUDAEMONIA_EVAL_MODE (once | replay),
// EUDAEMONIA_EVAL_SPLIT (all | tune | held), EUDAEMONIA_EVAL_IDS (ids or prefixes, comma
// separated), EUDAEMONIA_EVAL_SHARD (k/n), EUDAEMONIA_EVAL_SUBJECT (on | off, default off: on files
// by subject, one note per matter, see IMPLEMENTATION.md 4.E), EUDAEMONIA_EVAL_WRITE (checklist |
// default, default default: checklist writes the organised note as plain points that the code
// arranges into an opening line, points and a To do list and, for a long thought, as paragraphs,
// see IMPLEMENTATION.md 4.F; with it every folder whose last path segment is Journal is written
// as a journal entry, the corpus speakers' own folder lists carrying no styles, `b-journal`),
// EUDAEMONIA_EVAL_READINGS (a directory: the
// model's readings of the fixed instruction texts are kept there between sessions and between
// passes, as the app keeps them in its cache directory, see IMPLEMENTATION.md 4.D; every result
// file then says `readings: true` and every turn how many prompt tokens it restored from a file;
// use a fresh directory for a cold pass). A session whose result file exists is skipped.
// The session runner itself is `integration_test/support/corpus_session_runner.dart`, which the
// on-phone timing test (`integration_test/synthesis_run_timing_test.dart`) plays as well.
final Map<String, String> _env = Platform.environment;
final String? _library = _env['EUDAEMONIA_LLAMA_LIB'];
final String? _model = _env['EUDAEMONIA_LLAMA_MODEL'];
final String? _corpus = _env['EUDAEMONIA_CORPUS'];
final String? _out = _env['EUDAEMONIA_EVAL_OUT'];
final String? _readings = (_env['EUDAEMONIA_EVAL_READINGS'] ?? '').isEmpty ? null : _env['EUDAEMONIA_EVAL_READINGS'];
final String? _skip = [_library, _model, _corpus, _out].contains(null)
    ? 'Set EUDAEMONIA_LLAMA_LIB, EUDAEMONIA_LLAMA_MODEL, EUDAEMONIA_CORPUS and EUDAEMONIA_EVAL_OUT '
        'to run the synthesis corpus evaluation.'
    : null;

typedef _Json = CorpusJson;

void main() {
  test('synthesis corpus evaluation on the host library', skip: _skip, timeout: const Timeout(Duration(hours: 24)),
      () async {
    final profileName = _env['EUDAEMONIA_EVAL_PROFILE'] ?? 'qwen3_4b';
    final subject = _env['EUDAEMONIA_EVAL_SUBJECT'] ?? 'off';
    if (subject != 'on' && subject != 'off') {
      throw ArgumentError.value(subject, 'EUDAEMONIA_EVAL_SUBJECT', 'expected on or off');
    }
    final subjectNotes = subject == 'on';
    final writeForm = _env['EUDAEMONIA_EVAL_WRITE'] ?? 'default';
    if (writeForm != 'checklist' && writeForm != 'default') {
      throw ArgumentError.value(writeForm, 'EUDAEMONIA_EVAL_WRITE', 'expected checklist or default');
    }
    final named = corpusProfileNamed(profileName, optionName: 'EUDAEMONIA_EVAL_PROFILE')
        .withSubjectNotes(subjectNotes);
    final profile = writeForm == 'checklist' ? named.withNoteStyle(NoteStyle.checklist) : named;
    final mode = _env['EUDAEMONIA_EVAL_MODE'] ?? 'once';
    if (mode != 'once' && mode != 'replay') {
      throw ArgumentError.value(mode, 'EUDAEMONIA_EVAL_MODE', 'expected once or replay');
    }
    final split = _env['EUDAEMONIA_EVAL_SPLIT'] ?? 'all';
    if (split != 'all' && split != 'tune' && split != 'held') {
      throw ArgumentError.value(split, 'EUDAEMONIA_EVAL_SPLIT', 'expected all, tune or held');
    }
    final idFilter = [
      for (final part in (_env['EUDAEMONIA_EVAL_IDS'] ?? '').split(','))
        if (part.trim().isNotEmpty) part.trim(),
    ];
    final shardText = _env['EUDAEMONIA_EVAL_SHARD'];
    int shardIndex = 0;
    int shardCount = 1;
    if (shardText != null && shardText.isNotEmpty) {
      final parts = shardText.split('/');
      final k = parts.length == 2 ? int.tryParse(parts[0]) : null;
      final n = parts.length == 2 ? int.tryParse(parts[1]) : null;
      if (k == null || n == null || n < 1 || k < 0 || k >= n) {
        throw ArgumentError.value(shardText, 'EUDAEMONIA_EVAL_SHARD', 'expected k/n with 0 <= k < n');
      }
      shardIndex = k;
      shardCount = n;
    }

    final corpus = _corpus!;
    final speakers = (jsonDecode(File('$corpus/speakers.json').readAsStringSync()) as Map<String, Object?>).cast<String, _Json>();
    final files = Directory('$corpus/sessions')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.json'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    final sessions = <_Json>[
      for (final f in files) ...(jsonDecode(f.readAsStringSync()) as List<Object?>).cast<_Json>(),
    ]..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));

    Set<String>? held;
    if (split != 'all') {
      final decoded = jsonDecode(File('$corpus/split.json').readAsStringSync()) as _Json;
      held = (decoded['held'] as List<Object?>).cast<String>().toSet();
    }
    var selected = [
      for (final s in sessions)
        if ((split == 'all' || held!.contains(s['id']) == (split == 'held')) &&
            (idFilter.isEmpty || idFilter.any((p) => (s['id'] as String).startsWith(p))))
          s,
    ];
    // The position in the sorted list of the sessions this pass is about, so shards are even.
    selected = [
      for (var i = 0; i < selected.length; i++)
        if (i % shardCount == shardIndex) selected[i],
    ];

    final out = Directory(_out!)..createSync(recursive: true);
    String resultPath(Object? id) => '${out.path}/$id.json';
    final todo = [
      for (final s in selected)
        if (!File(resultPath(s['id'])).existsSync()) s,
    ];
    final modelFile = _model!.split('/').last;

    var done = 0;
    var thoughts = 0;
    var notes = 0;
    var unfiled = 0;
    var unwritten = 0;
    var rejections = 0;
    var turns = 0;
    var promptTokens = 0;
    var reusedPromptTokens = 0;
    var restoredPromptTokens = 0;
    var outputTokens = 0;
    var seconds = 0.0;
    if (todo.isNotEmpty) {
      final engine = LlamaIsolateEngine(
        LLMConfig(promptReadingsDirectory: _readings, promptReadingsBuildTag: 'eval'),
        null,
        _library!,
      );
      try {
        await engine.load(_model!);
        final model = LlmEngineCorpusModel(engine);
        for (final session in todo) {
          final speaker = speakers[session['speaker']];
          if (speaker == null) throw StateError('Session ${session['id']}: unknown speaker ${session['speaker']}.');
          final result = await runCorpusSession(
            session,
            model: model,
            profile: profile,
            profileName: profileName,
            modelFile: modelFile,
            mode: mode,
            subjectNotes: subjectNotes,
            writeForm: writeForm,
            readings: _readings != null,
            folders: corpusFolders(speaker['folders'], journalStyle: writeForm == 'checklist'),
          );
          writeCorpusJson(resultPath(session['id']), result.json);
          done++;
          thoughts += result.thoughts;
          notes += result.notes;
          unfiled += result.unfiled;
          unwritten += result.unwritten;
          rejections += result.rejections;
          turns += result.turns;
          promptTokens += result.promptTokens;
          reusedPromptTokens += result.reusedPromptTokens;
          restoredPromptTokens += result.restoredPromptTokens;
          outputTokens += result.outputTokens;
          seconds += result.seconds;
          // ignore: avoid_print
          print('SYN_CORPUS|${session['id']}|notes=${result.notes}|unfiled=${result.unfiled}'
              '|unwritten=${result.unwritten}|rejected=${result.rejections}|${result.seconds}s');
        }
      } finally {
        await engine.dispose();
      }
    }

    writeCorpusJson('${out.path}/_summary.json', {
      'settings': {
        'profile': profileName,
        'mode': mode,
        'subjectNotes': subjectNotes,
        'writeForm': writeForm,
        'readings': _readings != null,
        'model': modelFile,
        'split': split,
        'ids': idFilter.isEmpty ? null : idFilter,
        'shard': shardText == null || shardText.isEmpty ? null : shardText,
      },
      'totals': {
        'sessionsDone': done,
        'sessionsSkipped': selected.length - todo.length,
        'thoughts': thoughts,
        'notes': notes,
        'unfiled': unfiled,
        'unwritten': unwritten,
        'rejections': rejections,
        'turns': turns,
        'promptTokens': promptTokens,
        'reusedPromptTokens': reusedPromptTokens,
        'restoredPromptTokens': restoredPromptTokens,
        'outputTokens': outputTokens,
        'seconds': double.parse(seconds.toStringAsFixed(1)),
      },
    });
  });
}
