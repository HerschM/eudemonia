/// The synthesis lab's session runner (`tool/synthesis_lab/README.md` Sections 2 to 4), shared by
/// the Mac runner (`test/native/synthesis_corpus_host_eval_test.dart`) and the on-phone timing test
/// (`integration_test/synthesis_run_timing_test.dart`): it plays one corpus session through the
/// real [SynthesisEngine] on a language model and returns the content of the result file that
/// `tool/synthesis_lab/check.py` scores.
///
/// It knows no host library, no environment variable and no path of a machine: the caller loads the
/// model and hands it over as a [CorpusModel], and decides where the result goes.
library;

import 'dart:convert';
import 'dart:io';

import 'package:eudaemonia/features/ai_processing/llm_service.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_engine.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';

import '../../test/native/support/corpus_replay.dart';

/// A thought that this many runs have tried is not offered to a further run.
const int _maxTries = 3;

typedef CorpusJson = Map<String, Object?>;

/// One finished model turn as the session runner records it.
typedef CorpusTurn = ({
  String text,
  bool hitOutputCap,
  int promptTokens,
  int reusedPromptTokens,
  int restoredPromptTokens,
  int outputTokens,
});

/// The language model as the session runner uses it: one reply at a time, and the declaration of
/// the fixed instruction texts that a kept reading may cover.
abstract interface class CorpusModel {
  /// Runs one prompt to its end and reports the reply and how it was produced.
  Future<CorpusTurn> complete(String prompt, int maxOutputTokens, {String? grammar});

  /// Declares the fixed starts of the prompts that follow (`LLMService.setFixedPromptStarts`).
  void setFixedPromptStarts(Set<String> starts);
}

/// A [CorpusModel] on an [LlmEngine] that is already loaded: the prompt is sent and its completion
/// awaited, as the Mac runner does.
class LlmEngineCorpusModel implements CorpusModel {
  final LlmEngine _engine;

  LlmEngineCorpusModel(this._engine);

  @override
  Future<CorpusTurn> complete(String prompt, int maxOutputTokens, {String? grammar}) async {
    final prompted = await _engine.sendPrompt(prompt, maxOutputTokens: maxOutputTokens, grammar: grammar);
    final done = await prompted.completion;
    return (
      text: done.text,
      hitOutputCap: done.hitOutputCap,
      promptTokens: done.promptTokens,
      reusedPromptTokens: done.reusedPromptTokens,
      restoredPromptTokens: done.restoredPromptTokens,
      outputTokens: done.outputTokens,
    );
  }

  @override
  void setFixedPromptStarts(Set<String> starts) => _engine.setFixedPromptStarts(starts);
}

/// A [CorpusModel] on an initialised [LLMService]: the path the app's synthesis run takes
/// (`LLMService.generate`, whose reply text is trimmed and which stops a turn after the
/// configured generation timeout).
class LlmServiceCorpusModel implements CorpusModel {
  final LLMService _service;

  LlmServiceCorpusModel(this._service);

  @override
  Future<CorpusTurn> complete(String prompt, int maxOutputTokens, {String? grammar}) async {
    final g = await _service.generate(prompt, maxOutputTokens: maxOutputTokens, grammar: grammar);
    return (
      text: g.text,
      hitOutputCap: g.hitOutputCap,
      promptTokens: g.promptTokens,
      reusedPromptTokens: g.reusedPromptTokens,
      restoredPromptTokens: g.restoredPromptTokens,
      outputTokens: g.outputTokens,
    );
  }

  @override
  void setFixedPromptStarts(Set<String> starts) => _service.setFixedPromptStarts(starts);
}

/// A note the session holds after the runs so far.
class CorpusNote {
  final String key;
  final String folder;
  final String style;
  final int createdInRun;
  List<int> thoughts;
  String text;
  int lastWrittenInRun;

  CorpusNote({
    required this.key,
    required this.folder,
    required this.style,
    required this.thoughts,
    required this.text,
    required this.createdInRun,
  }) : lastWrittenInRun = createdInRun;

  CorpusJson toJson() => {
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
class CorpusSessionResult {
  final CorpusJson json;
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

  CorpusSessionResult({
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

/// What one synthesis run of a session cost, for a caller that times it (the result file does not
/// carry it): the thoughts it was offered, its model turns and their token counts, and its
/// wall-clock time from the start of its organise turn to the end of its last write turn.
class CorpusRunReport {
  final int index;
  final int thoughts;
  final int turns;
  final int milliseconds;
  final int promptTokens;
  final int reusedPromptTokens;
  final int restoredPromptTokens;
  final int outputTokens;

  const CorpusRunReport({
    required this.index,
    required this.thoughts,
    required this.turns,
    required this.milliseconds,
    required this.promptTokens,
    required this.reusedPromptTokens,
    required this.restoredPromptTokens,
    required this.outputTokens,
  });
}

/// The app's [SynthesisModelProfile] called [name]; [optionName] is what the caller calls the
/// setting, for the error.
SynthesisModelProfile corpusProfileNamed(String name, {required String optionName}) => switch (name) {
      'qwen3_4b' => SynthesisModelProfile.qwen3_4b,
      'qwen3_1_7b' => SynthesisModelProfile.qwen3_1_7b,
      _ => throw ArgumentError.value(name, optionName, 'expected qwen3_4b or qwen3_1_7b'),
    };

double _seconds(Stopwatch watch) => (watch.elapsedMilliseconds / 100).round() / 10;

/// Replays one corpus [session] on [model]: the runs of [mode] one after the other, each run
/// passing the notes committed so far to the engine as existing sessions. [onRunFinished], when
/// given, is told what each run cost as it ends; it changes nothing in the result.
Future<CorpusSessionResult> runCorpusSession(
  CorpusJson session, {
  required CorpusModel model,
  required SynthesisModelProfile profile,
  required String profileName,
  required String modelFile,
  required String mode,
  required bool subjectNotes,
  required String writeForm,
  required bool readings,
  required List<FolderDefinition> folders,
  void Function(CorpusRunReport report)? onRunFinished,
}) async {
  final watch = Stopwatch()..start();
  // The corpus times are local clock times without a zone; the engine only compares them.
  final start = DateTime.parse('${session['start']}Z');
  final byId = <int, SynthesisThought>{};
  final timeline = <({int n, int at})>[];
  for (final t in (session['thoughts'] as List<Object?>).cast<CorpusJson>()) {
    final n = t['n'] as int;
    final at = t['at'] as int;
    byId[n] = SynthesisThought(id: n, text: t['text'] as String, time: start.add(Duration(seconds: at)));
    timeline.add((n: n, at: at));
  }
  final planned = mode == 'replay' ? planRuns(timeline) : planOnce(timeline);

  // The turns and rejections of the run being executed.
  var turns = <CorpusJson>[];
  var rejections = <CorpusJson>[];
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
      final done = await model.complete(prompt, maxTokens, grammar: grammar);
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
  // when the model was given a directory is a reading of them kept.
  model.setFixedPromptStarts(synthesis.fixedPromptStarts());

  final notes = <CorpusNote>[];
  // Thoughts that are in no note yet: why the last run left them out ('unfiled' or 'unwritten').
  final waiting = <int, String>{};
  final tries = <int, int>{};
  final runs = <CorpusJson>[];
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

    final runWatch = Stopwatch()..start();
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
        notes.add(CorpusNote(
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
    runWatch.stop();
    if (onRunFinished != null) {
      int total(String field) => turns.fold(0, (sum, turn) => sum + (turn[field]! as int));
      onRunFinished(CorpusRunReport(
        index: index,
        thoughts: candidates.length,
        turns: turns.length,
        milliseconds: runWatch.elapsedMilliseconds,
        promptTokens: total('promptTokens'),
        reusedPromptTokens: total('reusedPromptTokens'),
        restoredPromptTokens: total('restoredPromptTokens'),
        outputTokens: total('outputTokens'),
      ));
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
  return CorpusSessionResult(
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
void writeCorpusJson(String path, Object? json) {
  final temporary = File('$path.tmp')..writeAsStringSync(const JsonEncoder.withIndent(' ').convert(json));
  temporary.renameSync(path);
}
