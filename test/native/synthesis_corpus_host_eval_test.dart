import 'dart:convert';
import 'dart:io';

import 'package:eudaemonia/features/ai_processing/llama_isolate_engine.dart';
import 'package:eudaemonia/features/ai_processing/llm_service.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_engine.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/corpus_folders.dart';
import 'support/corpus_replay.dart';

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

/// A thought that this many runs have tried is not offered to a further run.
const int _maxTries = 3;

typedef _Json = Map<String, Object?>;

/// A note the session holds after the runs so far.
class _Note {
  final String key;
  final String folder;
  final String style;
  final int createdInRun;
  List<int> thoughts;
  String text;
  int lastWrittenInRun;

  _Note({
    required this.key,
    required this.folder,
    required this.style,
    required this.thoughts,
    required this.text,
    required this.createdInRun,
  }) : lastWrittenInRun = createdInRun;

  _Json toJson() => {
        'key': key,
        'folder': folder,
        'style': style,
        'thoughts': thoughts,
        'text': text,
        'createdInRun': createdInRun,
        'lastWrittenInRun': lastWrittenInRun,
      };
}

/// What one session produced: the result file's content and the counts for the summary.
class _SessionResult {
  final _Json json;
  final int thoughts;
  final int notes;
  final int unfiled;
  final int unwritten;
  final int rejections;
  final int turns;
  final int promptTokens;
  final int reusedPromptTokens;
  final int restoredPromptTokens;
  final int outputTokens;
  final double seconds;

  _SessionResult({
    required this.json,
    required this.thoughts,
    required this.notes,
    required this.unfiled,
    required this.unwritten,
    required this.rejections,
    required this.turns,
    required this.promptTokens,
    required this.reusedPromptTokens,
    required this.restoredPromptTokens,
    required this.outputTokens,
    required this.seconds,
  });
}

SynthesisModelProfile _profileNamed(String name) => switch (name) {
      'qwen3_4b' => SynthesisModelProfile.qwen3_4b,
      'qwen3_1_7b' => SynthesisModelProfile.qwen3_1_7b,
      _ => throw ArgumentError.value(name, 'EUDAEMONIA_EVAL_PROFILE', 'expected qwen3_4b or qwen3_1_7b'),
    };

double _seconds(Stopwatch watch) => (watch.elapsedMilliseconds / 100).round() / 10;

/// Replays one corpus [session] on [engine]: the runs of [mode] one after the other, each run
/// passing the notes committed so far to the engine as existing sessions.
Future<_SessionResult> _runSession(
  _Json session, {
  required LlamaIsolateEngine engine,
  required SynthesisModelProfile profile,
  required String profileName,
  required String modelFile,
  required String mode,
  required bool subjectNotes,
  required String writeForm,
  required bool readings,
  required List<FolderDefinition> folders,
}) async {
  final watch = Stopwatch()..start();
  // The corpus times are local clock times without a zone; the engine only compares them.
  final start = DateTime.parse('${session['start']}Z');
  final byId = <int, SynthesisThought>{};
  final timeline = <({int n, int at})>[];
  for (final t in (session['thoughts'] as List<Object?>).cast<_Json>()) {
    final n = t['n'] as int;
    final at = t['at'] as int;
    byId[n] = SynthesisThought(id: n, text: t['text'] as String, time: start.add(Duration(seconds: at)));
    timeline.add((n: n, at: at));
  }
  final planned = mode == 'replay' ? planRuns(timeline) : planOnce(timeline);

  // The turns and rejections of the run being executed.
  var turns = <_Json>[];
  var rejections = <_Json>[];
  var turnCount = 0;
  var promptTokens = 0;
  var reusedPromptTokens = 0;
  var restoredPromptTokens = 0;
  var outputTokens = 0;
  var rejectionCount = 0;
  final synthesis = SynthesisEngine(
    profile: profile,
    folders: folders,
    generate: (prompt, maxTokens, {grammar}) async {
      final turn = Stopwatch()..start();
      final prompted = await engine.sendPrompt(prompt, maxOutputTokens: maxTokens, grammar: grammar);
      final done = await prompted.completion;
      turn.stop();
      turnCount++;
      promptTokens += done.promptTokens;
      reusedPromptTokens += done.reusedPromptTokens;
      restoredPromptTokens += done.restoredPromptTokens;
      outputTokens += done.outputTokens;
      turns.add({
        'kind': grammar != null ? 'organise' : 'write',
        'promptTokens': done.promptTokens,
        'reusedPromptTokens': done.reusedPromptTokens,
        'restoredPromptTokens': done.restoredPromptTokens,
        'outputTokens': done.outputTokens,
        'ms': turn.elapsedMilliseconds,
        'hitOutputCap': done.hitOutputCap,
        'text': done.text,
      });
      return (text: done.text, hitOutputCap: done.hitOutputCap);
    },
    onRejected: (kind, ids, reason) {
      rejectionCount++;
      rejections.add({'kind': kind, 'thoughts': ids, 'reason': reason});
    },
  );
  // As the app does when it starts a run: the instruction texts of this session's prompts. Only
  // when the engine was given a directory is a reading of them kept.
  engine.setFixedPromptStarts(synthesis.fixedPromptStarts());

  final notes = <_Note>[];
  // Thoughts that are in no note yet: why the last run left them out ('unfiled' or 'unwritten').
  final waiting = <int, String>{};
  final tries = <int, int>{};
  final runs = <_Json>[];
  for (var r = 0; r < planned.length; r++) {
    final index = r + 1;
    final candidates = <int>{
      for (final n in waiting.keys)
        if (tries[n]! < _maxTries) n,
      ...planned[r].arrivals,
    }.toList()
      ..sort();
    for (final n in candidates) {
      tries[n] = (tries[n] ?? 0) + 1;
    }
    turns = [];
    rejections = [];

    final outcome = await synthesis.organise([for (final n in candidates) byId[n]!], [
      for (final note in notes)
        ExistingSession(
          id: note.key,
          folder: note.folder,
          note: note.text,
          thoughts: [for (final n in note.thoughts) byId[n]!],
          styleId: note.style,
        ),
    ]);
    final committed = <int>{};
    final unwritten = <int>[];
    for (final plan in outcome.plans) {
      final text = await synthesis.write(plan);
      final newIds = [for (final t in plan.newThoughts) t.id];
      if (text == null) {
        unwritten.addAll(newIds);
        continue;
      }
      committed.addAll(newIds);
      final allIds = [for (final t in plan.thoughts) t.id];
      final existingId = plan.existingSessionId;
      if (existingId == null) {
        notes.add(_Note(
          key: 'S${notes.length + 1}',
          folder: plan.folder,
          style: plan.styleId,
          thoughts: allIds,
          text: text,
          createdInRun: index,
        ));
      } else {
        notes.firstWhere((note) => note.key == existingId)
          ..text = text
          ..thoughts = allIds
          ..lastWrittenInRun = index;
      }
    }
    final unfiled = [...outcome.failedThoughtIds]..sort();
    unwritten.sort();
    for (final n in candidates) {
      if (committed.contains(n)) {
        waiting.remove(n);
      } else {
        waiting[n] = unfiled.contains(n) ? 'unfiled' : 'unwritten';
      }
    }
    runs.add({
      'index': index,
      'at': planned[r].atSeconds,
      'thoughts': candidates,
      'turns': turns,
      'rejections': rejections,
      'unfiled': unfiled,
      'unwritten': unwritten,
    });
  }

  List<int> waitingBecause(String why) => [
        for (final e in waiting.entries)
          if (e.value == why) e.key,
      ]..sort();
  final unfiled = waitingBecause('unfiled');
  final unwritten = waitingBecause('unwritten');
  watch.stop();
  final seconds = _seconds(watch);
  return _SessionResult(
    json: {
      'id': session['id'],
      'mode': mode,
      'profile': profileName,
      'subjectNotes': subjectNotes,
      'writeForm': writeForm,
      'readings': readings,
      'model': modelFile,
      'runs': runs,
      'notes': [for (final note in notes) note.toJson()],
      'unfiled': unfiled,
      'unwritten': unwritten,
      'seconds': seconds,
    },
    thoughts: byId.length,
    notes: notes.length,
    unfiled: unfiled.length,
    unwritten: unwritten.length,
    rejections: rejectionCount,
    turns: turnCount,
    promptTokens: promptTokens,
    reusedPromptTokens: reusedPromptTokens,
    restoredPromptTokens: restoredPromptTokens,
    outputTokens: outputTokens,
    seconds: seconds,
  );
}

/// Writes [json] to [path] through a temporary file, so an interrupted pass never leaves a
/// half-written result that the next pass would take for a finished session.
void _writeJson(String path, Object? json) {
  final temporary = File('$path.tmp')..writeAsStringSync(const JsonEncoder.withIndent(' ').convert(json));
  temporary.renameSync(path);
}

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
    final named = _profileNamed(profileName).withSubjectNotes(subjectNotes);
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
        for (final session in todo) {
          final speaker = speakers[session['speaker']];
          if (speaker == null) throw StateError('Session ${session['id']}: unknown speaker ${session['speaker']}.');
          final result = await _runSession(
            session,
            engine: engine,
            profile: profile,
            profileName: profileName,
            modelFile: modelFile,
            mode: mode,
            subjectNotes: subjectNotes,
            writeForm: writeForm,
            readings: _readings != null,
            folders: corpusFolders(speaker['folders'], journalStyle: writeForm == 'checklist'),
          );
          _writeJson(resultPath(session['id']), result.json);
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

    _writeJson('${out.path}/_summary.json', {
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
