import 'package:eudaemonia/features/ai_processing/llm_service.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/support/corpus_session_runner.dart';

// The session runner that the Mac runner and the on-phone timing test share
// (`integration_test/support/corpus_session_runner.dart`): what it records, and that the models it
// can run on hand it the figures of a turn unchanged.

/// A model that answers every turn in a valid form from the prompt alone, and counts its calls.
/// Like the engine it stands for, it may not be asked for a reply before the fixed prompt starts
/// were declared.
class _ScriptedModel implements CorpusModel {
  final List<FolderDefinition> folders;
  final List<String> events = [];
  bool _declared = false;

  _ScriptedModel(this.folders);

  @override
  void setFixedPromptStarts(Set<String> starts) {
    _declared = true;
    events.add('declare');
  }

  @override
  Future<CorpusTurn> complete(String prompt, int maxOutputTokens, {String? grammar}) async {
    if (!_declared) throw StateError('complete called before setFixedPromptStarts.');
    events.add(grammar != null ? 'organise' : 'write');
    final numbered = RegExp(r'^(\d+)\. (.*)$', multiLine: true);
    final String text;
    if (grammar != null) {
      final items = numbered.allMatches(prompt.split(RegExp(r'(Thoughts|Notes):\n')).last);
      text = [for (final m in items) '${m[1]}: ${folders[int.parse(m[1]!) % folders.length].name}'].join('\n');
    } else {
      final thoughts = [for (final m in numbered.allMatches(prompt.split('Thoughts:\n').last)) m[2]!];
      text = '**Title**\n\n${thoughts.join('\n\n')}';
    }
    final turn = events.length;
    return (
      text: text,
      hitOutputCap: false,
      promptTokens: 100 + turn,
      reusedPromptTokens: 10 + turn,
      restoredPromptTokens: turn.isEven ? 5 : 0,
      outputTokens: 20 + turn,
    );
  }
}

const _folders = [
  FolderDefinition(name: 'Allotment', description: 'the vegetable plot, seeds and the shed.'),
  FolderDefinition(name: 'Choir', description: 'rehearsals and concerts.'),
];

/// Three thoughts seconds apart (one run 20 seconds after the third), then one an hour later (a
/// second run, 15 minutes after it).
Map<String, Object?> _session() => {
      'id': 'tst-001',
      'speaker': 'speaker-a',
      'start': '2026-12-07T09:00:00',
      'thoughts': [
        {'n': 1, 'at': 0, 'text': 'The runner beans need new canes before the wind comes.'},
        {'n': 2, 'at': 6, 'text': 'Choir rehearsal moved to Thursday evening in the church hall.'},
        {'n': 3, 'at': 13, 'text': 'Order the seed potatoes from the allotment society this week.'},
        {'n': 4, 'at': 3600, 'text': 'Ask the choir leader about the spring concert programme.'},
      ],
    };

Future<CorpusSessionResult> _run(
  _ScriptedModel model, {
  void Function(CorpusRunReport report)? onRunFinished,
}) =>
    runCorpusSession(
      _session(),
      model: model,
      profile: SynthesisModelProfile.qwen25_1_5b,
      profileName: 'qwen3_4b',
      modelFile: 'qwen3-4b.gguf',
      mode: 'replay',
      subjectNotes: false,
      writeForm: 'default',
      readings: false,
      folders: _folders,
      onRunFinished: onRunFinished,
    );

/// [json] without the wall-clock fields, which differ from run to run.
Object? _withoutClock(Object? json) => switch (json) {
      Map<String, Object?>() => {
          for (final e in json.entries)
            if (e.key != 'ms' && e.key != 'seconds') e.key: _withoutClock(e.value),
        },
      List<Object?>() => [for (final e in json) _withoutClock(e)],
      _ => json,
    };

int _sum(List<Map<String, Object?>> turns, String field) => turns.fold(0, (sum, t) => sum + (t[field]! as int));

void main() {
  group('runCorpusSession', () {
    test('declares the fixed prompt starts before the first turn, as the app does when a run starts', () async {
      // The scripted model throws when it is asked for a reply before that.
      final model = _ScriptedModel(_folders);
      await _run(model);
      expect(model.events.first, 'declare');
      expect(model.events.where((e) => e == 'declare'), hasLength(1));
    });

    test('the result file has the keys of the Mac runner, in its order', () async {
      final result = await _run(_ScriptedModel(_folders));
      expect(result.json.keys.toList(), [
        'id',
        'mode',
        'profile',
        'subjectNotes',
        'writeForm',
        'readings',
        'model',
        'runs',
        'notes',
        'unfiled',
        'unwritten',
        'seconds',
      ]);
      expect(result.json['id'], 'tst-001');
      expect(result.json['mode'], 'replay');
      expect(result.json['profile'], 'qwen3_4b');
      expect(result.json['model'], 'qwen3-4b.gguf');
      final runs = (result.json['runs']! as List<Object?>).cast<Map<String, Object?>>();
      expect(runs.map((r) => r['thoughts']), [
        [1, 2, 3],
        [4],
      ]);
      expect(runs.first.keys.toList(), ['index', 'at', 'thoughts', 'turns', 'rejections', 'unfiled', 'unwritten']);
      final turns = (runs.first['turns']! as List<Object?>).cast<Map<String, Object?>>();
      expect(turns.first.keys.toList(), [
        'kind',
        'promptTokens',
        'reusedPromptTokens',
        'restoredPromptTokens',
        'outputTokens',
        'ms',
        'hitOutputCap',
        'text',
      ]);
      expect(turns.first['kind'], 'organise');
      expect(result.thoughts, 4);
    });

    test('the report of each run adds up to the turns the result file holds for it', () async {
      final reports = <CorpusRunReport>[];
      final result = await _run(_ScriptedModel(_folders), onRunFinished: reports.add);
      final runs = (result.json['runs']! as List<Object?>).cast<Map<String, Object?>>();
      expect(reports, hasLength(runs.length));
      for (var i = 0; i < runs.length; i++) {
        final turns = (runs[i]['turns']! as List<Object?>).cast<Map<String, Object?>>();
        expect(reports[i].index, runs[i]['index']);
        expect(reports[i].thoughts, (runs[i]['thoughts']! as List<Object?>).length);
        expect(reports[i].turns, turns.length);
        expect(reports[i].promptTokens, _sum(turns, 'promptTokens'));
        expect(reports[i].reusedPromptTokens, _sum(turns, 'reusedPromptTokens'));
        expect(reports[i].restoredPromptTokens, _sum(turns, 'restoredPromptTokens'));
        expect(reports[i].outputTokens, _sum(turns, 'outputTokens'));
        expect(reports[i].milliseconds, greaterThanOrEqualTo(0));
      }
      expect(reports.fold(0, (sum, r) => sum + r.turns), result.turns);
      expect(reports.fold(0, (sum, r) => sum + r.promptTokens), result.promptTokens);
      expect(reports.fold(0, (sum, r) => sum + r.restoredPromptTokens), result.restoredPromptTokens);
    });

    test('asking for the reports changes nothing in the result file', () async {
      final plain = await _run(_ScriptedModel(_folders));
      final reported = await _run(_ScriptedModel(_folders), onRunFinished: (_) {});
      expect(_withoutClock(reported.json), _withoutClock(plain.json));
    });
  });

  group('the models the runner runs on', () {
    test('LlmEngineCorpusModel hands over the reply as the engine gave it and the figures of the turn', () async {
      final engine = _FakeEngine(text: '  Reply  ');
      final model = LlmEngineCorpusModel(engine);
      // The Mac runner loads the engine before it hands it over; before that the engine refuses.
      expect(() => model.setFixedPromptStarts({'start'}), throwsStateError);
      await engine.load('model.gguf');
      model.setFixedPromptStarts({'start'});
      final turn = await model.complete('prompt', 50, grammar: 'root ::= "a"');
      expect(turn.text, '  Reply  ');
      expect(turn.promptTokens, 300);
      expect(turn.reusedPromptTokens, 200);
      expect(turn.restoredPromptTokens, 128);
      expect(turn.outputTokens, 7);
      expect(turn.hitOutputCap, isTrue);
      expect(engine.prompts, ['prompt']);
      expect(engine.maxOutputTokens, [50]);
      expect(engine.grammars, ['root ::= "a"']);
      expect(engine.declared, [
        {'start'},
      ]);
    });

    test('LlmServiceCorpusModel goes through LLMService.generate, which trims the reply', () async {
      final engine = _FakeEngine(text: '  Reply  ');
      final service = LLMService(engineFactory: () => engine);
      final model = LlmServiceCorpusModel(service);
      // A service whose model is not loaded refuses, as the app's does.
      await expectLater(model.complete('prompt', 50), throwsStateError);
      expect(() => model.setFixedPromptStarts({'start'}), throwsStateError);

      await service.initialize('model.gguf');
      model.setFixedPromptStarts({'start'});
      final turn = await model.complete('prompt', 50);
      expect(turn.text, 'Reply');
      expect(turn.promptTokens, 300);
      expect(turn.reusedPromptTokens, 200);
      expect(turn.restoredPromptTokens, 128);
      expect(turn.outputTokens, 7);
      expect(turn.hitOutputCap, isTrue);
      expect(engine.declared, [
        {'start'},
      ]);

      await service.dispose();
      expect(engine.disposed, isTrue);
    });
  });
}

/// An engine that answers every prompt with the same figures, and refuses everything before its
/// model is loaded and after it is disposed.
class _FakeEngine implements LlmEngine {
  final String text;
  final List<String> prompts = [];
  final List<int> maxOutputTokens = [];
  final List<String?> grammars = [];
  final List<Set<String>> declared = [];
  bool _loaded = false;
  bool disposed = false;

  _FakeEngine({required this.text});

  void _requireLoaded(String what) {
    if (!_loaded) throw StateError('$what called while the model is not loaded.');
  }

  @override
  Future<void> load(String modelPath) async {
    _loaded = true;
  }

  @override
  Future<LlmPromptSession> sendPrompt(String prompt, {required int maxOutputTokens, String? grammar}) async {
    _requireLoaded('sendPrompt');
    prompts.add(prompt);
    this.maxOutputTokens.add(maxOutputTokens);
    grammars.add(grammar);
    return _Session(text);
  }

  @override
  void setFixedPromptStarts(Set<String> starts) {
    _requireLoaded('setFixedPromptStarts');
    declared.add(starts);
  }

  @override
  Future<void> dispose() async {
    _requireLoaded('dispose');
    _loaded = false;
    disposed = true;
  }
}

class _Session implements LlmPromptSession {
  final String text;

  _Session(this.text);

  @override
  Future<LlmPromptCompletion> get completion async => LlmPromptCompletion(
        text: text,
        hitOutputCap: true,
        stopped: false,
        promptTokens: 300,
        reusedPromptTokens: 200,
        restoredPromptTokens: 128,
        outputTokens: 7,
      );

  @override
  Future<void> stop() async {}
}
