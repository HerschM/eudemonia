import 'dart:convert';
import 'dart:io';

import 'package:eudaemonia/features/ai_processing/llama_isolate_engine.dart';
import 'package:eudaemonia/features/ai_processing/llm_service.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_engine.dart' show SynthesisThought;
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/corpus_replay.dart';
import 'support/filing_lab.dart';

// The synthesis lab's filing lab (`tool/synthesis_lab/README.md`): tries new ways of deciding, for
// each spoken thought, which folder AND which note it belongs to, with the phone's own language
// model. Nothing here is used by the app. The variants:
//
//   target    one answer per thought names the note (a letter, "with <number>" or "new <folder>")
//   twostep   today's folder turn, then one grouping turn per folder
//   single    one small turn per thought names the note (a letter or "new"); today's folder turn
//             then chooses the folder of each note created in the run
//   label     one small turn per thought shows the thoughts of the open notes, each with the letter
//             of its note, and asks for the letter of the current thought; folders as in `single`
//   subject   one small turn per thought, also when no note is open: every note has a short name,
//             the answer is the name of a note or "New:" and a name of its own; folders as in
//             `single`, each note offered with its name
//   folders   how folder accuracy changes as one person's folder list grows (no notes)
//
// `target`, `twostep`, `single`, `label` and `subject` write the corpus runner's output files (no
// note text: every note's `text` is "", its style "organised"; `subject` adds the note's `name`),
// so `tool/synthesis_lab/check.py` scores them: folder accuracy and grouping are what count, facts
// and form are meaningless. `folders` writes `<out>/folders.json`.
//
//   EUDAEMONIA_LLAMA_LIB=<build>/bin/libllama.dylib EUDAEMONIA_LLAMA_MODEL=models/eval/<model>.gguf \
//   EUDAEMONIA_CORPUS=tool/synthesis_lab/corpus EUDAEMONIA_EVAL_OUT=<out folder> \
//   EUDAEMONIA_LAB_VARIANT=target \
//     flutter test test/native/synthesis_filing_lab_host_test.dart
//
// The variables of the corpus runner apply to `target`, `twostep`, `single`, `label` and `subject`:
// EUDAEMONIA_EVAL_PROFILE, EUDAEMONIA_EVAL_MODE (once | replay), EUDAEMONIA_EVAL_SPLIT,
// EUDAEMONIA_EVAL_IDS and EUDAEMONIA_EVAL_SHARD; a session whose result file exists is skipped.
// `single` also reads EUDAEMONIA_LAB_SEED_WORDS (words of a note's line in the notes block, default
// 30) and EUDAEMONIA_LAB_FOLDER_WORDS (words of a note in the folder turn, default 80); `label`
// reads EUDAEMONIA_LAB_LIST_WORDS (words of an earlier thought in the list, default 30),
// EUDAEMONIA_LAB_CURRENT_WORDS (words of the current thought, default 150),
// EUDAEMONIA_LAB_MAX_LISTED (earlier thoughts after which the list is cut, default 40) and
// EUDAEMONIA_LAB_FOLDER_WORDS; `subject` reads EUDAEMONIA_LAB_SEED_WORDS (default 20),
// EUDAEMONIA_LAB_CURRENT_WORDS, EUDAEMONIA_LAB_FOLDER_WORDS and EUDAEMONIA_LAB_HINT (`on` by
// default, `off` leaves out the line about the thought before). `folders` only uses the profile
// and skips the pass when `<out>/folders.json` exists.
final Map<String, String> _env = Platform.environment;
final String? _library = _env['EUDAEMONIA_LLAMA_LIB'];
final String? _model = _env['EUDAEMONIA_LLAMA_MODEL'];
final String? _corpus = _env['EUDAEMONIA_CORPUS'];
final String? _out = _env['EUDAEMONIA_EVAL_OUT'];
final String? _skip = [_library, _model, _corpus, _out].contains(null)
    ? 'Set EUDAEMONIA_LLAMA_LIB, EUDAEMONIA_LLAMA_MODEL, EUDAEMONIA_CORPUS and EUDAEMONIA_EVAL_OUT '
        'to run the synthesis filing lab.'
    : null;

/// A thought that this many runs have tried is not offered to a further run.
const int _maxTries = 3;

typedef _Json = Map<String, Object?>;

/// What one session produced: the result file's content and the counts for the summary.
class _SessionResult {
  final _Json json;
  final int thoughts;
  final int notes;
  final int unfiled;
  final int rejections;
  final int turns;
  final int promptTokens;
  final int reusedPromptTokens;
  final int outputTokens;
  final double seconds;

  _SessionResult({
    required this.json,
    required this.thoughts,
    required this.notes,
    required this.unfiled,
    required this.rejections,
    required this.turns,
    required this.promptTokens,
    required this.reusedPromptTokens,
    required this.outputTokens,
    required this.seconds,
  });
}

List<FolderDefinition> _foldersOf(Object? folders) {
  if (folders == 'default') return defaultFolders;
  return [
    for (final f in (folders as List<Object?>).cast<_Json>())
      FolderDefinition(
        name: f['name'] as String,
        description: f['description'] as String,
        defaultStyleId: (f['style'] as String?) ?? defaultNoteStyleId,
      ),
  ];
}

SynthesisModelProfile _profileNamed(String name) => switch (name) {
      'qwen3_4b' => SynthesisModelProfile.qwen3_4b,
      'qwen3_1_7b' => SynthesisModelProfile.qwen3_1_7b,
      _ => throw ArgumentError.value(name, 'EUDAEMONIA_EVAL_PROFILE', 'expected qwen3_4b or qwen3_1_7b'),
    };

/// The positive whole number in the variable [name], or [fallback] when it is not set.
int _positiveInt(String name, int fallback) {
  final text = _env[name];
  if (text == null || text.trim().isEmpty) return fallback;
  final value = int.tryParse(text.trim());
  if (value == null || value < 1) throw ArgumentError.value(text, name, 'expected a positive whole number');
  return value;
}

double _seconds(Stopwatch watch) => (watch.elapsedMilliseconds / 100).round() / 10;

/// Writes [json] to [path] through a temporary file, so an interrupted pass never leaves a
/// half-written result that the next pass would take for a finished session.
void _writeJson(String path, Object? json) {
  final temporary = File('$path.tmp')..writeAsStringSync(const JsonEncoder.withIndent(' ').convert(json));
  temporary.renameSync(path);
}

/// The model of [engine] as a [FilingGenerate]; [onTurn] gets the numbers and the reply of every turn.
FilingGenerate _generator(LlamaIsolateEngine engine, void Function(_Json turn) onTurn) =>
    (prompt, maxTokens, {grammar}) async {
      final turn = Stopwatch()..start();
      final prompted = await engine.sendPrompt(prompt, maxOutputTokens: maxTokens, grammar: grammar);
      final done = await prompted.completion;
      turn.stop();
      onTurn({
        'kind': 'organise',
        'promptTokens': done.promptTokens,
        'reusedPromptTokens': done.reusedPromptTokens,
        'outputTokens': done.outputTokens,
        'ms': turn.elapsedMilliseconds,
        'hitOutputCap': done.hitOutputCap,
        'text': done.text,
      });
      return (text: done.text, hitOutputCap: done.hitOutputCap);
    };

/// Replays one corpus [session] on [engine]: the runs of [mode] one after the other, the notes of
/// earlier runs staying open for the later ones.
Future<_SessionResult> _runSession(
  _Json session, {
  required LlamaIsolateEngine engine,
  required SynthesisModelProfile profile,
  required String profileName,
  required String modelFile,
  required String mode,
  required FilingVariant variant,
  required List<FolderDefinition> folders,
  required int seedWords,
  required int folderWords,
  required int listWords,
  required int currentWords,
  required int maxListed,
  required bool hint,
}) async {
  final watch = Stopwatch()..start();
  // The corpus times are local clock times without a zone; the lab only compares them.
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
  var outputTokens = 0;
  var rejectionCount = 0;
  final lab = FilingLab(
    variant: variant,
    profile: profile,
    folders: folders,
    seedWords: seedWords,
    folderWords: folderWords,
    listWords: listWords,
    currentWords: currentWords,
    maxListed: maxListed,
    hint: hint,
    generate: _generator(engine, (turn) {
      turnCount++;
      promptTokens += turn['promptTokens'] as int;
      reusedPromptTokens += turn['reusedPromptTokens'] as int;
      outputTokens += turn['outputTokens'] as int;
      turns.add(turn);
    }),
    onRejected: (ids, reason) {
      rejectionCount++;
      rejections.add({'kind': 'organise', 'thoughts': ids, 'reason': reason});
    },
  );

  final createdInRun = <String, int>{};
  final lastWrittenInRun = <String, int>{};
  // Thoughts that are in no note yet.
  final waiting = <int>{};
  final tries = <int, int>{};
  final runs = <_Json>[];
  for (var r = 0; r < planned.length; r++) {
    final index = r + 1;
    final candidates = <int>{
      for (final n in waiting)
        if (tries[n]! < _maxTries) n,
      ...planned[r].arrivals,
    }.toList()
      ..sort();
    for (final n in candidates) {
      tries[n] = (tries[n] ?? 0) + 1;
    }
    turns = [];
    rejections = [];

    final before = {for (final note in lab.book.notes) note.key: note.thoughts.length};
    final unfiled = [...await lab.file([for (final n in candidates) byId[n]!])]..sort();
    for (final note in lab.book.notes) {
      final length = before[note.key];
      if (length == null) createdInRun[note.key] = index;
      if (length != note.thoughts.length) lastWrittenInRun[note.key] = index;
    }
    for (final n in candidates) {
      if (unfiled.contains(n)) {
        waiting.add(n);
      } else {
        waiting.remove(n);
      }
    }
    runs.add({
      'index': index,
      'at': planned[r].atSeconds,
      'thoughts': candidates,
      'turns': turns,
      'rejections': rejections,
      'unfiled': unfiled,
      'unwritten': <int>[],
    });
  }

  final unfiled = waiting.toList()..sort();
  watch.stop();
  final seconds = _seconds(watch);
  return _SessionResult(
    json: {
      'id': session['id'],
      'mode': mode,
      'profile': profileName,
      'model': modelFile,
      'runs': runs,
      'notes': [
        for (final note in lab.book.notes)
          {
            'key': note.key,
            if (variant == FilingVariant.subject) 'name': note.name,
            'folder': note.folder,
            'style': defaultNoteStyleId,
            'thoughts': [for (final t in note.thoughts) t.id],
            'text': '',
            'createdInRun': createdInRun[note.key],
            'lastWrittenInRun': lastWrittenInRun[note.key],
          },
      ],
      'unfiled': unfiled,
      'unwritten': <int>[],
      'seconds': seconds,
    },
    thoughts: byId.length,
    notes: lab.book.notes.length,
    unfiled: unfiled.length,
    rejections: rejectionCount,
    turns: turnCount,
    promptTokens: promptTokens,
    reusedPromptTokens: reusedPromptTokens,
    outputTokens: outputTokens,
    seconds: seconds,
  );
}

/// A share rounded to three decimals; null when there is nothing to divide.
double? _share(int part, int whole) => whole == 0 ? null : (part / whole * 1000).round() / 1000;

/// The `folders` variant: for each speaker of `folder_lab.json` and each of the three lists,
/// today's folder turn over the speaker's thoughts in a fixed pseudo-random order, no notes.
Future<void> _runFolderLab({
  required LlamaIsolateEngine engine,
  required SynthesisModelProfile profile,
  required String profileName,
  required String modelFile,
  required Map<String, _Json> speakers,
  required Directory out,
}) async {
  final lab = (jsonDecode(File('$_corpus/folder_lab.json').readAsStringSync()) as List<Object?>).cast<_Json>();
  // The speakers in the order of their first thought.
  final speakerNames = <String>{
    for (final t in lab)
      if (t['speaker'] is String) t['speaker'] as String,
  }.toList();

  final results = <_Json>[];
  final turns = <_Json>[];
  final summary = <_Json>[];
  final unfiled = <_Json>[];
  for (final speaker in speakerNames) {
    final profileOfSpeaker = speakers[speaker];
    if (profileOfSpeaker == null) throw StateError('folder_lab.json: unknown speaker $speaker.');
    final own = _foldersOf(profileOfSpeaker['folders']);
    final thoughts = {
      for (final t in lab)
        if (t['speaker'] == speaker) t['id'] as String: t,
    };
    final order = labOrder(thoughts.keys);
    for (final kind in FolderListKind.values) {
      final list = folderListFor(kind, own);
      final seriesTurns = <_Json>[];
      final chosen = await chooseFolders(
        texts: [for (final id in order) thoughts[id]!['text'] as String],
        folders: list,
        profile: profile,
        generate: _generator(engine, (turn) {
          seriesTurns.add({
            'speaker': speaker,
            'list': kind.label,
            'promptTokens': turn['promptTokens'],
            'reusedPromptTokens': turn['reusedPromptTokens'],
            'outputTokens': turn['outputTokens'],
            'ms': turn['ms'],
          });
        }),
      );
      var right = 0;
      var topRight = 0;
      var hard = 0;
      var hardRight = 0;
      for (var i = 0; i < order.length; i++) {
        final t = thoughts[order[i]]!;
        final accepted = (
          defaultAccepted: (t['default'] as List<Object?>).cast<String>(),
          fullAccepted: (t['full'] as List<Object?>).cast<String>(),
        );
        final isRight = folderRight(kind, chosen[i],
            defaultAccepted: accepted.defaultAccepted, fullAccepted: accepted.fullAccepted);
        final isTopRight = folderTopRight(kind, chosen[i],
            defaultAccepted: accepted.defaultAccepted, fullAccepted: accepted.fullAccepted);
        final isHard = t['hard'] == true;
        if (isRight) right++;
        if (isTopRight) topRight++;
        if (isHard) hard++;
        if (isHard && isRight) hardRight++;
        if (chosen[i] == null) unfiled.add({'id': order[i], 'speaker': speaker, 'list': kind.label});
        results.add({
          'id': order[i],
          'speaker': speaker,
          'list': kind.label,
          'hard': isHard,
          'chosen': chosen[i],
          'right': isRight,
          'topRight': isTopRight,
        });
      }
      turns.addAll(seriesTurns);
      int sum(String key) => seriesTurns.fold<int>(0, (n, t) => n + (t[key] as int));
      final row = <String, Object?>{
        'speaker': speaker,
        'list': kind.label,
        'folders': list.length,
        'thoughts': order.length,
        'right': right,
        'rightShare': _share(right, order.length),
        'topRightShare': _share(topRight, order.length),
        'hardRightShare': _share(hardRight, hard),
        'easyRightShare': _share(right - hardRight, order.length - hard),
        'firstTurnPromptTokens': seriesTurns.isEmpty ? 0 : seriesTurns.first['promptTokens'],
        'promptTokens': sum('promptTokens'),
        'reusedPromptTokens': sum('reusedPromptTokens'),
        'outputTokens': sum('outputTokens'),
      };
      summary.add(row);
      // ignore: avoid_print
      print('FOLDER_LAB|$speaker|${kind.label}|${list.length}|$right/${order.length}|rightShare=${row['rightShare']}'
          '|topRightShare=${row['topRightShare']}|hardRightShare=${row['hardRightShare']}'
          '|easyRightShare=${row['easyRightShare']}|firstTurnPromptTokens=${row['firstTurnPromptTokens']}'
          '|promptTokens=${row['promptTokens']}|reusedPromptTokens=${row['reusedPromptTokens']}'
          '|outputTokens=${row['outputTokens']}');
    }
  }
  _writeJson('${out.path}/folders.json', {
    'profile': profileName,
    'model': modelFile,
    'results': results,
    'turns': turns,
    'summary': summary,
    'unfiled': unfiled,
  });
}

void main() {
  test('synthesis filing lab on the host library', skip: _skip, timeout: const Timeout(Duration(hours: 24)), () async {
    final variantName = _env['EUDAEMONIA_LAB_VARIANT'];
    if (!const ['target', 'twostep', 'single', 'label', 'subject', 'folders'].contains(variantName)) {
      throw ArgumentError.value(
          variantName, 'EUDAEMONIA_LAB_VARIANT', 'expected target, twostep, single, label, subject or folders');
    }
    final seedWords = _positiveInt(
        'EUDAEMONIA_LAB_SEED_WORDS', variantName == 'subject' ? defaultSubjectSeedWords : defaultSeedWords);
    final hintText = _env['EUDAEMONIA_LAB_HINT'] ?? 'on';
    if (hintText != 'on' && hintText != 'off') {
      throw ArgumentError.value(hintText, 'EUDAEMONIA_LAB_HINT', 'expected on or off');
    }
    final hint = hintText == 'on';
    final folderWords = _positiveInt('EUDAEMONIA_LAB_FOLDER_WORDS', defaultFolderWords);
    final listWords = _positiveInt('EUDAEMONIA_LAB_LIST_WORDS', defaultListWords);
    final currentWords = _positiveInt('EUDAEMONIA_LAB_CURRENT_WORDS', defaultCurrentWords);
    final maxListed = _positiveInt('EUDAEMONIA_LAB_MAX_LISTED', defaultMaxListed);
    if (variantName == 'label') {
      checkLabelSettings(listWords: listWords, currentWords: currentWords, maxListed: maxListed);
    }
    final profileName = _env['EUDAEMONIA_EVAL_PROFILE'] ?? 'qwen3_4b';
    final profile = _profileNamed(profileName);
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
    final out = Directory(_out!)..createSync(recursive: true);
    final modelFile = _model!.split('/').last;

    if (variantName == 'folders') {
      if (File('${out.path}/folders.json').existsSync()) {
        // ignore: avoid_print
        print('FOLDER_LAB|skipped|${out.path}/folders.json exists');
        return;
      }
      final engine = LlamaIsolateEngine(const LLMConfig(), null, _library!);
      try {
        await engine.load(_model!);
        await _runFolderLab(
          engine: engine,
          profile: profile,
          profileName: profileName,
          modelFile: modelFile,
          speakers: speakers,
          out: out,
        );
      } finally {
        await engine.dispose();
      }
      return;
    }
    final variant = FilingVariant.values.byName(variantName!);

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

    String resultPath(Object? id) => '${out.path}/$id.json';
    final todo = [
      for (final s in selected)
        if (!File(resultPath(s['id'])).existsSync()) s,
    ];

    var done = 0;
    var thoughts = 0;
    var notes = 0;
    var unfiled = 0;
    var rejections = 0;
    var turns = 0;
    var promptTokens = 0;
    var reusedPromptTokens = 0;
    var outputTokens = 0;
    var seconds = 0.0;
    if (todo.isNotEmpty) {
      final engine = LlamaIsolateEngine(const LLMConfig(), null, _library!);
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
            variant: variant,
            folders: _foldersOf(speaker['folders']),
            seedWords: seedWords,
            folderWords: folderWords,
            listWords: listWords,
            currentWords: currentWords,
            maxListed: maxListed,
            hint: hint,
          );
          _writeJson(resultPath(session['id']), result.json);
          done++;
          thoughts += result.thoughts;
          notes += result.notes;
          unfiled += result.unfiled;
          rejections += result.rejections;
          turns += result.turns;
          promptTokens += result.promptTokens;
          reusedPromptTokens += result.reusedPromptTokens;
          outputTokens += result.outputTokens;
          seconds += result.seconds;
          // ignore: avoid_print
          print('SYN_CORPUS|${session['id']}|notes=${result.notes}|unfiled=${result.unfiled}'
              '|unwritten=0|rejected=${result.rejections}|${result.seconds}s');
        }
      } finally {
        await engine.dispose();
      }
    }

    _writeJson('${out.path}/_summary.json', {
      'settings': {
        'variant': variantName,
        'profile': profileName,
        'mode': mode,
        'model': modelFile,
        'split': split,
        'ids': idFilter.isEmpty ? null : idFilter,
        'shard': shardText == null || shardText.isEmpty ? null : shardText,
        if (variant == FilingVariant.single) ...{'seedWords': seedWords, 'folderWords': folderWords},
        if (variant == FilingVariant.label)
          ...{'listWords': listWords, 'currentWords': currentWords, 'maxListed': maxListed, 'folderWords': folderWords},
        if (variant == FilingVariant.subject)
          ...{'seedWords': seedWords, 'currentWords': currentWords, 'folderWords': folderWords, 'hint': hint},
      },
      'totals': {
        'sessionsDone': done,
        'sessionsSkipped': selected.length - todo.length,
        'thoughts': thoughts,
        'notes': notes,
        'unfiled': unfiled,
        'unwritten': 0,
        'rejections': rejections,
        'turns': turns,
        'promptTokens': promptTokens,
        'reusedPromptTokens': reusedPromptTokens,
        'outputTokens': outputTokens,
        'seconds': double.parse(seconds.toStringAsFixed(1)),
      },
    });
  });
}
