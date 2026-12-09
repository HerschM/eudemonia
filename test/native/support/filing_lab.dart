/// The synthesis lab's filing experiment (`tool/synthesis_lab/README.md`): can the phone's language
/// model decide, for each spoken thought, the folder AND the note it belongs to? Prompt builders,
/// grammar builders, reply parsers and the note-assignment logic of the variants `target`,
/// `twostep`, `single`, `label` and `subject`, and the helpers of the variant `folders`. Pure
/// Dart: no Flutter, no model (the model is injected as [FilingGenerate]).
///
/// Nothing here is used by the app: the production synthesis engine files a thought into a folder
/// and joins every thought of a folder inside the time window into one note.
library;

import 'dart:async';

import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/session_clock.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_engine.dart' show SynthesisThought;
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_prompts.dart';

// ---- time rule and open notes -----------------------------------------------------------------

/// Today's time rule (`SynthesisEngine`): a thought joins a note while it follows the note's latest
/// thought by at most [idleWindow] and starts less than [maxSpan] after the note's first thought.
const Duration idleWindow = Duration(minutes: 45);
const Duration maxSpan = Duration(hours: 2);

/// At most this many open notes are shown to the model (the letters A to T).
const int maxOpenNotes = 20;

/// The context text of an open note is cut to this many words.
const int contextWordLimit = 40;

/// Output budget of a filing turn.
int labOutputBudget(int thoughtCount) => 8 * thoughtCount + 8;

/// A note of the lab: its thoughts in time order. The lab writes no note text.
class LabNote {
  final String key;

  /// Set when the note is started; the variants `single`, `label` and `subject` set it once the
  /// folder turn has chosen.
  String folder;

  /// The short name of the note in the variant `subject` (unique within a session); empty in the
  /// others.
  String name = '';
  final List<SynthesisThought> thoughts;

  LabNote(this.key, this.folder, SynthesisThought first) : thoughts = [first];

  DateTime get start => thoughts.first.time;
  DateTime get last => thoughts.last.time;

  /// Whether a thought at [t] could join this note by today's time rule.
  bool canJoin(DateTime t) => !t.isBefore(start) && t.difference(start) < maxSpan && t.difference(last) <= idleWindow;

  void add(SynthesisThought t) {
    var i = thoughts.length;
    while (i > 0 && thoughts[i - 1].time.isAfter(t.time)) {
      i--;
    }
    thoughts.insert(i, t);
  }
}

/// The notes of one session, in the order they were started (keys `S1`, `S2` ...).
class LabNoteBook {
  final List<LabNote> notes = [];
  int _started = 0;

  /// Starts a note; its key is never used again, also after the note was removed.
  LabNote start(String folder, SynthesisThought first) {
    final note = LabNote('S${++_started}', folder, first);
    notes.add(note);
    return note;
  }

  void remove(LabNote note) => notes.remove(note);

  /// The notes a thought at [t] could join (optionally only those of [folder]), the one with the
  /// latest thought first (a tie: the note started later first), at most [limit] of them. The
  /// position in this list is the note's letter in the prompt.
  List<LabNote> openAt(DateTime t, {String? folder, int limit = maxOpenNotes}) {
    final open = <({int index, LabNote note})>[
      for (var i = 0; i < notes.length; i++)
        if ((folder == null || notes[i].folder == folder) && notes[i].canJoin(t)) (index: i, note: notes[i]),
    ]..sort((a, b) {
        final byLast = b.note.last.compareTo(a.note.last);
        return byLast != 0 ? byLast : b.index.compareTo(a.index);
      });
    return [for (final o in open.take(limit)) o.note];
  }
}

/// The letter of the open note at [index]: A, B, C ...
String letterOf(int index) => String.fromCharCode(0x41 + index);

/// [texts] joined by a space and split on white space, cut to [limit] words (followed by `…` when
/// cut).
String cutWords(Iterable<String> texts, int limit) {
  final words = texts.join(' ').split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  return words.length > limit ? '${words.take(limit).join(' ')}…' : words.join(' ');
}

/// The texts of [note]'s thoughts joined by a space, cut to [contextWordLimit] words (followed by
/// `…` when cut).
String contextText(LabNote note) => cutWords(note.thoughts.map((t) => t.text), contextWordLimit);

/// What the model sees of an open note.
class OpenNoteView {
  final String folder;
  final String context;

  const OpenNoteView({required this.folder, required this.context});

  @override
  bool operator ==(Object other) => other is OpenNoteView && other.folder == folder && other.context == context;

  @override
  int get hashCode => Object.hash(folder, context);

  @override
  String toString() => 'OpenNoteView($folder, $context)';
}

List<OpenNoteView> viewsOf(List<LabNote> open) => [
      for (final n in open) OpenNoteView(folder: n.folder, context: contextText(n)),
    ];

// ---- chat wrapping, numbering, GBNF -----------------------------------------------------------

/// Wraps [system] and [user] as ChatML ending at the assistant turn; [ChatFormat.chatmlNoThink]
/// adds the empty think block.
String wrapChat(ChatFormat format, String system, String user) {
  final chat = '<|im_start|>system\n$system<|im_end|>\n<|im_start|>user\n$user<|im_end|>\n<|im_start|>assistant\n';
  return switch (format) {
    ChatFormat.chatmlNoThink => '$chat<think>\n\n</think>\n\n',
    ChatFormat.chatml => chat,
    ChatFormat.llama3 => throw UnsupportedError('The filing lab wraps ChatML only.'),
  };
}

String _numbered(List<String> thoughts) => [
      for (var i = 0; i < thoughts.length; i++) '${i + 1}. ${thoughts[i]}',
    ].join('\n');

/// Escapes [text] for the inside of a GBNF string literal (the same as `synthesis_prompts.dart`).
String gbnfEscape(String text) {
  final out = StringBuffer();
  for (final rune in text.runes) {
    switch (rune) {
      case 0x5C:
        out.write(r'\\');
      case 0x22:
        out.write(r'\"');
      case 0x0A:
        out.write(r'\n');
      case 0x0D:
        out.write(r'\r');
      case 0x09:
        out.write(r'\t');
      case < 0x20:
        out.write('\\x${rune.toRadixString(16).padLeft(2, '0')}');
      default:
        out.writeCharCode(rune);
    }
  }
  return out.toString();
}

// ---- answers and their parser -----------------------------------------------------------------

enum FilingKind { openNote, withThought, newNote }

/// The model's answer for one thought: a letter (an open note), `with k` (the same note as the
/// k-th thought of the turn) or `new` (a new note, in a folder the answer names for `target`).
class FilingAnswer {
  final FilingKind kind;

  /// [FilingKind.openNote]: the 0-based place of the note in the shown list (A is 0).
  /// [FilingKind.withThought]: the 1-based number of the thought. Otherwise 0.
  final int index;

  /// [FilingKind.newNote] in `target`: the folder of the new note.
  final String? folder;

  const FilingAnswer.note(this.index)
      : kind = FilingKind.openNote,
        folder = null;

  const FilingAnswer.withThought(this.index)
      : kind = FilingKind.withThought,
        folder = null;

  const FilingAnswer.newNote([this.folder])
      : kind = FilingKind.newNote,
        index = 0;

  @override
  bool operator ==(Object other) =>
      other is FilingAnswer && other.kind == kind && other.index == index && other.folder == folder;

  @override
  int get hashCode => Object.hash(kind, index, folder);

  @override
  String toString() => switch (kind) {
        FilingKind.openNote => 'note ${letterOf(index)}',
        FilingKind.withThought => 'with $index',
        FilingKind.newNote => folder == null ? 'new' : 'new $folder',
      };
}

final RegExp _entry = RegExp(r'^(\d+)\s*[.:)]\s*(.+)$');
final RegExp _letterAnswer = RegExp(r'^[A-Z]$');
final RegExp _withAnswer = RegExp(r'^with ([1-9]\d*)$');

/// Reads exactly [thoughtCount] lines `i: <answer>`; null for anything else. Lenient only as
/// `parseOrganiseReply` is: blank lines are skipped and the number may be followed by `:`, `.` or
/// `)`. With [folders], `new` must be followed by one of their names; without, `new` stands alone.
List<FilingAnswer>? _parseAnswers(String reply, int thoughtCount, int letterCount, List<FolderDefinition>? folders) {
  if (thoughtCount <= 0) return null;
  final lines = [
    for (final line in reply.split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
  ];
  if (lines.length != thoughtCount) return null;
  final names = folders == null ? null : {for (final f in folders) f.name};
  final answers = <FilingAnswer>[];
  for (var i = 0; i < lines.length; i++) {
    final entry = _entry.firstMatch(lines[i]);
    if (entry == null || entry[1] != '${i + 1}') return null;
    final text = entry[2]!.trim();
    if (_letterAnswer.hasMatch(text)) {
      final index = text.codeUnitAt(0) - 0x41;
      if (index >= letterCount) return null;
      answers.add(FilingAnswer.note(index));
      continue;
    }
    final withMatch = _withAnswer.firstMatch(text);
    if (withMatch != null) {
      final k = int.parse(withMatch[1]!);
      if (k >= i + 1) return null; // itself or a later thought
      answers.add(FilingAnswer.withThought(k));
      continue;
    }
    if (names == null) {
      if (text != 'new') return null;
      answers.add(const FilingAnswer.newNote());
      continue;
    }
    if (!text.startsWith('new ')) return null;
    final folder = text.substring(4).trim();
    if (!names.contains(folder)) return null;
    answers.add(FilingAnswer.newNote(folder));
  }
  return answers;
}

/// GBNF for [thoughtCount] lines `i: <answer>`: a letter of [letterCount] open notes (none when 0),
/// `with ` and a number below i (none for i = 1), and `new` followed by [folders] (alone when null).
String _grammar(int thoughtCount, int letterCount, List<FolderDefinition>? folders) {
  if (thoughtCount <= 0) throw ArgumentError.value(thoughtCount, 'thoughtCount', 'must be positive');
  if (letterCount < 0 || letterCount > maxOpenNotes) {
    throw ArgumentError.value(letterCount, 'letterCount', 'must be between 0 and $maxOpenNotes');
  }
  if (folders != null && folders.isEmpty) throw ArgumentError.value(folders, 'folders', 'must not be empty');
  final root = [for (var i = 1; i <= thoughtCount; i++) '"${i == 1 ? '' : r'\n'}$i: " t$i'];
  final rules = StringBuffer('root ::= ${root.join(' ')}\n');
  for (var i = 1; i <= thoughtCount; i++) {
    final choices = [
      if (letterCount > 0) 'letter',
      for (var k = 1; k < i; k++) '"with $k"',
      folders == null ? '"new"' : '"new " folder',
    ];
    rules.write('t$i ::= ${choices.join(' | ')}\n');
  }
  if (letterCount > 0) {
    rules.write('letter ::= ${[for (var i = 0; i < letterCount; i++) '"${letterOf(i)}"'].join(' | ')}\n');
  }
  if (folders != null) {
    rules.write('folder ::= ${folders.map((f) => '"${gbnfEscape(f.name)}"').join(' | ')}\n');
  }
  return rules.toString();
}

// ---- variant target: one answer per thought names the note -------------------------------------

const String _targetExample = 'Example (another person, with the folders Garden, Band and Diary):\n'
    'Notes in progress:\n'
    'A [Band] The gig on the 14th: the set list is nearly done and the van is booked.\n'
    'Thoughts:\n'
    '1. The tomatoes need staking before the weekend.\n'
    '2. Also ask Rhys if he can drive the van.\n'
    '3. I keep wondering whether I am any good at my job.\n'
    '4. And water the beans while I am out there.\n'
    '5. Mum sounded tired on the phone, I should visit more often.\n'
    '6. Honestly the job thing has been on my mind all month.\n'
    'Answer:\n'
    '1: new Garden\n'
    '2: A\n'
    '3: new Diary\n'
    '4: with 1\n'
    '5: new Diary\n'
    '6: with 3';

String buildTargetSystem(List<FolderDefinition> folders) {
  final folderLines = [for (final f in folders) '- ${f.name}: ${f.description}'].join('\n');
  return 'You file the spoken thoughts of one person onto notes. The thoughts were transcribed by speech '
      'recognition, so some words may be wrong.\n\n'
      'A note is about one matter: one project, event, person, problem, plan or list. Thoughts about the same '
      'matter go onto the same note. Thoughts about different matters go onto different notes, also when they '
      'belong in the same folder.\n\n'
      "Folders (each is a subject area of the speaker's life):\n"
      '$folderLines\n\n'
      'Choose a folder by what the thought is about, not by whether it is a task, a reminder or an idea.\n\n'
      'Give one answer for each thought:\n'
      '- a letter, when the thought is about the same matter as that note in progress;\n'
      '- "with" and a number, when it is about the same matter as the thought with that number above it;\n'
      '- "new" and a folder, when it starts a different matter.\n'
      'A short or unclear thought usually continues the matter of the thought just before it.\n\n'
      '$_targetExample';
}

String buildTargetUser(List<OpenNoteView> open, List<String> thoughts) {
  final user = StringBuffer();
  if (open.isNotEmpty) {
    user.write('Notes in progress:\n'
        '${[for (var i = 0; i < open.length; i++) '${letterOf(i)} [${open[i].folder}] ${open[i].context}'].join('\n')}\n\n');
  }
  user.write('Thoughts:\n${_numbered(thoughts)}\nAnswer:');
  return user.toString();
}

String buildTargetPrompt(
  List<String> thoughts, {
  required List<FolderDefinition> folders,
  List<OpenNoteView> open = const [],
  ChatFormat format = ChatFormat.chatmlNoThink,
}) =>
    wrapChat(format, buildTargetSystem(folders), buildTargetUser(open, thoughts));

String buildTargetGrammar(int thoughtCount, int letterCount, List<FolderDefinition> folders) =>
    _grammar(thoughtCount, letterCount, folders);

List<FilingAnswer>? parseTargetReply(String reply, int thoughtCount, int letterCount, List<FolderDefinition> folders) =>
    _parseAnswers(reply, thoughtCount, letterCount, folders);

// ---- variant twostep: today's folder turn, then a grouping turn per folder ---------------------

const String _groupExample = 'Example (another person, folder Diary):\n'
    'Notes in progress:\n'
    'A Doubts about the job: I keep wondering whether I am any good at it.\n'
    'Thoughts:\n'
    '1. Mum sounded tired on the phone, I should visit more often.\n'
    '2. Honestly the job thing has been on my mind all month.\n'
    '3. She said the stairs are getting hard for her.\n'
    '4. Slept badly again, three nights in a row now.\n'
    'Answer:\n'
    '1: new\n'
    '2: A\n'
    '3: with 1\n'
    '4: new';

const String groupSystem = 'You sort the spoken thoughts of one person onto notes. All of these thoughts belong in the '
    'same folder. The thoughts were transcribed by speech recognition, so some words may be wrong.\n\n'
    'A note is about one matter: one project, event, person, problem, plan or list. Thoughts about the same '
    'matter go onto the same note. Thoughts about different matters go onto different notes.\n\n'
    'Give one answer for each thought:\n'
    '- a letter, when the thought is about the same matter as that note in progress;\n'
    '- "with" and a number, when it is about the same matter as the thought with that number above it;\n'
    '- "new", when it starts a different matter.\n'
    'A short or unclear thought usually continues the matter of the thought just before it.\n\n'
    '$_groupExample';

String buildGroupUser(FolderDefinition folder, List<OpenNoteView> open, List<String> thoughts) {
  final user = StringBuffer('Folder: ${folder.name}: ${folder.description}\n\n');
  if (open.isNotEmpty) {
    user.write('Notes in progress:\n'
        '${[for (var i = 0; i < open.length; i++) '${letterOf(i)} ${open[i].context}'].join('\n')}\n\n');
  }
  user.write('Thoughts:\n${_numbered(thoughts)}\nAnswer:');
  return user.toString();
}

String buildGroupPrompt(
  List<String> thoughts, {
  required FolderDefinition folder,
  List<OpenNoteView> open = const [],
  ChatFormat format = ChatFormat.chatmlNoThink,
}) =>
    wrapChat(format, groupSystem, buildGroupUser(folder, open, thoughts));

String buildGroupGrammar(int thoughtCount, int letterCount) => _grammar(thoughtCount, letterCount, null);

List<FilingAnswer>? parseGroupReply(String reply, int thoughtCount, int letterCount) =>
    _parseAnswers(reply, thoughtCount, letterCount, null);

// ---- assignment and the two filers -------------------------------------------------------------

/// Files [batch] onto notes by [answers] (one per thought, in order) and returns the note each
/// thought is on. [shown] are the open notes the model saw, by letter. A letter whose note the
/// thought cannot join by the time rule starts a new note in that note's folder; `new` starts a
/// note in the answer's folder, or in [folder] when the answer names none (`twostep`); `with k`
/// joins the note thought k of this turn is on.
List<LabNote> applyAnswers({
  required List<SynthesisThought> batch,
  required List<FilingAnswer> answers,
  required List<LabNote> shown,
  required LabNoteBook book,
  String? folder,
}) {
  if (answers.length != batch.length) throw ArgumentError('${answers.length} answers for ${batch.length} thoughts');
  final placed = <LabNote>[];
  for (var i = 0; i < batch.length; i++) {
    final t = batch[i];
    final answer = answers[i];
    final LabNote note;
    switch (answer.kind) {
      case FilingKind.openNote:
        final open = shown[answer.index];
        if (open.canJoin(t.time)) {
          open.add(t);
          note = open;
        } else {
          note = book.start(open.folder, t);
        }
      case FilingKind.newNote:
        final target = answer.folder ?? folder;
        if (target == null) throw StateError('A new note needs a folder.');
        note = book.start(target, t);
      case FilingKind.withThought:
        note = placed[answer.index - 1];
        note.add(t);
    }
    placed.add(note);
  }
  return placed;
}

/// Generates the reply to [prompt]; [grammar] (GBNF) constrains its form.
typedef FilingGenerate = Future<({String text, bool hitOutputCap})> Function(String prompt, int maxOutputTokens,
    {String? grammar});

/// Reports a rejected reply: the thought ids of the turn and why.
typedef FilingRejection = void Function(List<int> thoughtIds, String reason);

/// A reply the lab could not use, on one line, for the rejection record.
String replyProblem(({String text, bool hitOutputCap})? reply) {
  if (reply == null) return 'timed out';
  final line = reply.text.trim().replaceAll(RegExp(r'\s+'), ' ');
  final excerpt = line.length > 100 ? '${line.substring(0, 100)}…' : line;
  return '${reply.hitOutputCap ? 'reached the output limit' : 'not in the expected form'}: "$excerpt"';
}

/// Calls the model; a timeout is reported as null (an invalid reply), other errors propagate.
Future<({String text, bool hitOutputCap})?> _call(FilingGenerate generate, String prompt, int maxTokens,
    {String? grammar}) async {
  try {
    return await generate(prompt, maxTokens, grammar: grammar);
  } on TimeoutException {
    return null;
  }
}

enum FilingVariant { target, twostep, single, label, subject }

/// Files thoughts onto notes by one of the note-naming variants. The notes persist across
/// calls of [file], as the notes of a session do across the runs of the app.
class FilingLab {
  final FilingVariant variant;
  final SynthesisModelProfile profile;
  final List<FolderDefinition> folders;
  final FilingGenerate _generate;
  final FilingRejection? _onRejected;
  final LabNoteBook book = LabNoteBook();

  /// `single` and `subject`: the words of a note's line in the notes block ([defaultSeedWords] for
  /// `single`, [defaultSubjectSeedWords] for `subject` when not given).
  final int seedWords;

  /// `single`, `label` and `subject`: the words of a note's item in the folder turn.
  final int folderWords;

  /// `subject` only: whether the user text says which note the thought before went to.
  final bool hint;

  /// `label` only: the words of an earlier thought in the list, and the number of earlier thoughts
  /// after which the list is cut.
  final int listWords;
  final int maxListed;

  /// `label` and `subject`: the words of the current thought.
  final int currentWords;

  FilingLab({
    required this.variant,
    required this.profile,
    required this.folders,
    required this._generate,
    this._onRejected,
    int? seedWords,
    this.folderWords = defaultFolderWords,
    this.listWords = defaultListWords,
    this.currentWords = defaultCurrentWords,
    this.maxListed = defaultMaxListed,
    this.hint = true,
  }) : seedWords = seedWords ?? (variant == FilingVariant.subject ? defaultSubjectSeedWords : defaultSeedWords) {
    if (variant == FilingVariant.label) {
      checkLabelSettings(listWords: listWords, currentWords: currentWords, maxListed: maxListed);
    }
  }

  /// Files [newThoughts] (one run): `target` and `twostep` cut them into time groups and batches as
  /// today's engine does; `single`, `label` and `subject` take them one by one in time order. Returns the ids
  /// of the thoughts that could not be filed, in the order they failed.
  Future<List<int>> file(List<SynthesisThought> newThoughts) async {
    if (variant == FilingVariant.single) return _fileSingle(newThoughts);
    if (variant == FilingVariant.label) return _fileLabel(newThoughts);
    if (variant == FilingVariant.subject) return _fileSubject(newThoughts);
    final failed = <int>[];
    final groups = splitIntoSessions(newThoughts, timeOf: (t) => t.time, idleWindow: idleWindow, maxSpan: maxSpan);
    for (final group in groups) {
      for (var i = 0; i < group.length; i += profile.organiseBatchSize) {
        final end = i + profile.organiseBatchSize < group.length ? i + profile.organiseBatchSize : group.length;
        final batch = group.sublist(i, end);
        switch (variant) {
          case FilingVariant.target:
            await _targetBatch(batch, failed);
          case FilingVariant.twostep:
            await _twoStepBatch(batch, failed);
          case FilingVariant.single || FilingVariant.label || FilingVariant.subject:
            throw StateError('The variant ${variant.name} does not file in batches.');
        }
      }
    }
    return failed;
  }

  static List<String> _texts(List<SynthesisThought> thoughts) => [for (final t in thoughts) t.text];
  static List<int> _ids(List<SynthesisThought> thoughts) => [for (final t in thoughts) t.id];

  Future<void> _targetBatch(List<SynthesisThought> batch, List<int> failed) async {
    final open = book.openAt(batch.first.time);
    final reply = await _call(
      _generate,
      buildTargetPrompt(_texts(batch), folders: folders, open: viewsOf(open), format: profile.chatFormat),
      labOutputBudget(batch.length),
      grammar: buildTargetGrammar(batch.length, open.length, folders),
    );
    final answers = reply == null || reply.hitOutputCap
        ? null
        : parseTargetReply(reply.text, batch.length, open.length, folders);
    if (answers == null) {
      _onRejected?.call(_ids(batch), replyProblem(reply));
      if (batch.length == 1) {
        failed.add(batch.single.id);
        return;
      }
      final mid = (batch.length + 1) ~/ 2;
      await _targetBatch(batch.sublist(0, mid), failed);
      await _targetBatch(batch.sublist(mid), failed);
      return;
    }
    applyAnswers(batch: batch, answers: answers, shown: open, book: book);
  }

  Future<void> _twoStepBatch(List<SynthesisThought> batch, List<int> failed) async {
    final open = book.openAt(batch.first.time);
    final reply = await _call(
      _generate,
      buildOrganisePrompt(
        _texts(batch),
        folders: folders,
        openSessions: [for (final n in open) OpenSessionContext(folder: n.folder, note: contextText(n))],
        format: profile.chatFormat,
      ),
      labOutputBudget(batch.length),
      grammar: buildOrganiseGrammar(batch.length, folders),
    );
    final labels = reply == null || reply.hitOutputCap ? null : parseOrganiseReply(reply.text, batch.length, folders);
    if (labels == null) {
      _onRejected?.call(_ids(batch), replyProblem(reply));
      if (batch.length == 1) {
        failed.add(batch.single.id);
        return;
      }
      final mid = (batch.length + 1) ~/ 2;
      await _twoStepBatch(batch.sublist(0, mid), failed);
      await _twoStepBatch(batch.sublist(mid), failed);
      return;
    }
    // One grouping turn per folder, in the order of the folder's first thought.
    final byFolder = <String, List<SynthesisThought>>{};
    for (var i = 0; i < batch.length; i++) {
      byFolder.putIfAbsent(labels[i], () => []).add(batch[i]);
    }
    for (final entry in byFolder.entries) {
      await _groupFolder(entry.value, entry.key, batch.first.time);
    }
  }

  /// Groups [group] (thoughts of [folderName], in time order) onto the notes of that folder that
  /// are open at [openAt]. A lone thought with no open note starts a note without a model call; a
  /// thought whose grouping turn fails starts a note too (it is filed, never `unfiled`).
  Future<void> _groupFolder(List<SynthesisThought> group, String folderName, DateTime openAt) async {
    final open = book.openAt(openAt, folder: folderName);
    if (group.length == 1 && open.isEmpty) {
      book.start(folderName, group.single);
      return;
    }
    final folder = folders.firstWhere((f) => f.name == folderName);
    final reply = await _call(
      _generate,
      buildGroupPrompt(_texts(group), folder: folder, open: viewsOf(open), format: profile.chatFormat),
      labOutputBudget(group.length),
      grammar: buildGroupGrammar(group.length, open.length),
    );
    final answers = reply == null || reply.hitOutputCap ? null : parseGroupReply(reply.text, group.length, open.length);
    if (answers == null) {
      _onRejected?.call(_ids(group), replyProblem(reply));
      if (group.length == 1) {
        book.start(folderName, group.single);
        return;
      }
      final mid = (group.length + 1) ~/ 2;
      final first = group.sublist(0, mid);
      final second = group.sublist(mid);
      await _groupFolder(first, folderName, first.first.time);
      await _groupFolder(second, folderName, second.first.time);
      return;
    }
    applyAnswers(batch: group, answers: answers, shown: open, book: book, folder: folderName);
  }

  /// One run of the variant `single`. Phase 1: one small turn per thought, in time order, names the
  /// note (a letter or `new`) among the notes it could join; a new note has no folder yet. Phase 2:
  /// today's folder turn chooses the folder of each note created in this run. A note whose folder
  /// turn fails is removed and its thoughts are returned as unfiled.
  Future<List<int>> _fileSingle(List<SynthesisThought> newThoughts) async {
    final ordered = inTimeOrder(newThoughts);
    final letters = SingleRunLetters(seedWords: seedWords);
    final created = <LabNote>[];
    LabNote? previous;
    for (final thought in ordered) {
      final shown = letters.shownFor(thought.time, book);
      LabNote? joined;
      if (shown.isNotEmpty) {
        String? previousLetter;
        for (final s in shown) {
          if (identical(s.note, previous)) previousLetter = s.letter;
        }
        final reply = await _call(
          _generate,
          buildSinglePrompt(
            [for (final s in shown) s.line],
            thought.text,
            previousLetter: previousLetter,
            format: profile.chatFormat,
          ),
          singleOutputBudget,
          grammar: buildSingleGrammar([for (final s in shown) s.letter]),
        );
        final answer = reply == null || reply.hitOutputCap
            ? null
            : parseSingleReply(reply.text, [for (final s in shown) s.letter]);
        if (answer == null) {
          _onRejected?.call([thought.id], replyProblem(reply));
        } else if (answer != newNoteAnswer) {
          joined = shown.firstWhere((s) => s.letter == answer).note..add(thought);
        }
      }
      if (joined == null) {
        joined = book.start('', thought);
        created.add(joined);
      }
      previous = joined;
    }
    return _fileFolders(created);
  }

  /// One run of the variant `label`. Phase 1: one small turn per thought, in time order: the model
  /// is shown the thoughts of the notes the thought could join, each with the letter of its note,
  /// and the thought itself, and answers the next letter. Phase 2 is the same as in `single`.
  Future<List<int>> _fileLabel(List<SynthesisThought> newThoughts) async {
    final ordered = inTimeOrder(newThoughts);
    final run = LabelRun(listWords: listWords, currentWords: currentWords, maxListed: maxListed);
    final created = <LabNote>[];
    for (final thought in ordered) {
      final turn = run.turnFor(thought, book);
      final next = turn.nextUnused;
      LabNote? joined;
      if (turn.used.isNotEmpty && next != null) {
        final reply = await _call(
          _generate,
          buildLabelPrompt(turn.user, format: profile.chatFormat),
          labelAnswerBudget,
          grammar: buildLabelGrammar(turn.used, next),
        );
        final answer = reply == null || reply.hitOutputCap ? null : parseLabelReply(reply.text, turn.used, next);
        if (answer == null) {
          _onRejected?.call([thought.id], replyProblem(reply));
        } else if (answer != next) {
          joined = turn.noteOf(answer)..add(thought);
        }
      }
      if (joined == null) {
        joined = book.start('', thought);
        run.letterForNewNote(joined);
        created.add(joined);
      }
    }
    return _fileFolders(created);
  }

  /// One run of the variant `subject`. Phase 1: one small turn per thought, in time order and also
  /// when no note is open: the model is shown the notes it could join, each by its name and the
  /// first words of its first thought, and answers the name of a note or `New:` and a name of its
  /// own. A reply that is not valid starts a note named `Note <key>`. Phase 2 is the folder turn of
  /// `single`, each note offered as `<name>: <its thoughts>`.
  Future<List<int>> _fileSubject(List<SynthesisThought> newThoughts) async {
    final ordered = inTimeOrder(newThoughts);
    final run = SubjectRun(seedWords: seedWords, currentWords: currentWords, hint: hint);
    final created = <LabNote>[];
    LabNote? previous;
    for (final thought in ordered) {
      final turn = run.turnFor(thought, previous, book);
      final reply = await _call(
        _generate,
        buildSubjectPrompt(turn.user, format: profile.chatFormat),
        subjectAnswerBudget,
        grammar: buildSubjectGrammar(turn.names),
      );
      final answer = reply == null || reply.hitOutputCap
          ? null
          : parseSubjectReply(reply.text, turn.names, [for (final n in book.notes) n.name]);
      final LabNote note;
      if (answer != null && answer.existing != null) {
        note = turn.noteNamed(answer.existing!)..add(thought);
      } else {
        if (answer == null) _onRejected?.call([thought.id], replyProblem(reply));
        note = book.start('', thought);
        note.name = answer?.fresh ?? uniqueSubjectName('Note ${note.key}', [for (final n in book.notes) n.name]);
        created.add(note);
      }
      previous = note;
    }
    return _fileFolders(created, named: true);
  }

  /// Phase 2 of `single`, `label` and `subject`: today's folder turn chooses the folder of each
  /// note in [created] (the notes made in this run, in the order they were made); with [named] each
  /// note is offered as `<name>: <thoughts>`. A note whose folder turn fails is removed and its
  /// thoughts are returned as unfiled.
  Future<List<int>> _fileFolders(List<LabNote> created, {bool named = false}) async {
    final failed = <int>[];
    if (created.isEmpty) return failed;
    List<int> idsOf(LabNote note) => [for (final t in note.thoughts) t.id];
    final chosen = await chooseFolders(
      texts: [
        for (final note in created)
          named ? subjectFolderItemText(note, wordLimit: folderWords) : folderItemText(note, wordLimit: folderWords),
      ],
      folders: folders,
      profile: profile,
      generate: _generate,
      onRejected: (positions, reason) =>
          _onRejected?.call([for (final p in positions) ...idsOf(created[p])], reason),
    );
    for (var i = 0; i < created.length; i++) {
      final folder = chosen[i];
      if (folder == null) {
        failed.addAll(idsOf(created[i]));
        book.remove(created[i]);
      } else {
        created[i].folder = folder;
      }
    }
    return failed;
  }
}

// ---- variant single: one small question per thought, the folders afterwards --------------------

/// The words of a note's line in the notes block of the variant `single`.
const int defaultSeedWords = 30;

/// The words of a note's item in the folder turn of the variant `single`.
const int defaultFolderWords = 80;

/// Output budget of a `single` turn: a letter or `new`.
const int singleOutputBudget = 4;

/// The answer that starts a new note.
const String newNoteAnswer = 'new';

const String _singleAlphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';

const String _singleExampleNotes = 'Example:\nNotes so far:\n'
    'A. The gig on the 14th, the set list is nearly done and the van is booked.\n'
    'B. The tomatoes need staking before the weekend.\n'
    'C. I keep wondering whether I am any good at my job.\n';

const String singleSystem =
    "You keep the notes of one person in order. Each note is about one matter: one project, event, person, problem, plan or list. The person's thoughts were spoken and transcribed by speech recognition, so some words may be wrong.\n\n"
    'You are shown the notes so far, each by its first words, and one new thought. Say where the new thought goes:\n'
    '- the letter of a note, when the thought is about the same matter as that note: it continues it, adds a detail to it or corrects something in it;\n'
    '- "new", when it is about a different matter from all of them.\n'
    'Different matters stay on different notes, also when they are of the same kind: two different worries are two notes, two different clients are two notes. A short thought that would mean nothing on its own ("also the blue one") continues the note of the thought before it.\n\n'
    '${_singleExampleNotes}The thought before this one went to: C\n'
    'New thought: Also ask Rhys if he can drive the van.\n'
    'Answer: A\n\n'
    '${_singleExampleNotes}The thought before this one went to: A\n'
    'New thought: Mum sounded tired on the phone, I should visit more often.\n'
    'Answer: new\n\n'
    '${_singleExampleNotes}The thought before this one went to: B\n'
    'New thought: And the beans.\n'
    'Answer: B';

/// `Notes so far:` and the note lines, one per line: the part of the user text that stays the same
/// from one turn to the next while no note is created.
String buildSingleNotesBlock(List<String> noteLines) => 'Notes so far:\n${noteLines.join('\n')}\n';

/// The user text of a `single` turn: the notes block, the line about the thought before (only when
/// [previousLetter] is given: that thought went to a note that is shown now), the new thought on
/// one line.
String buildSingleUser(List<String> noteLines, String thought, {String? previousLetter}) =>
    '${buildSingleNotesBlock(noteLines)}'
    '${previousLetter == null ? '' : 'The thought before this one went to: $previousLetter\n'}'
    'New thought: ${thought.replaceAll(RegExp(r'\r\n|\r|\n'), ' ')}\nAnswer:';

String buildSinglePrompt(
  List<String> noteLines,
  String thought, {
  String? previousLetter,
  ChatFormat format = ChatFormat.chatmlNoThink,
}) =>
    wrapChat(format, singleSystem, buildSingleUser(noteLines, thought, previousLetter: previousLetter));

/// GBNF for the reply of a `single` turn: one of the shown [letters] or `new`, nothing else.
String buildSingleGrammar(List<String> letters) {
  if (letters.isEmpty) throw ArgumentError.value(letters, 'letters', 'must not be empty');
  return 'root ::= ${[for (final l in letters) '"$l"', '"$newNoteAnswer"'].join(' | ')}\n';
}

/// The shown letter or [newNoteAnswer] when the trimmed [reply] is exactly one of them; null for
/// anything else (another letter, lower case, extra text).
String? parseSingleReply(String reply, List<String> letters) {
  final text = reply.trim();
  return text == newNoteAnswer || letters.contains(text) ? text : null;
}

/// A note as the model sees it in a `single` run: its letter and its line, both fixed for the run.
class ShownNote {
  final LabNote note;
  final String letter;

  /// `<letter>. <seed>`.
  final String line;

  const ShownNote(this.note, this.letter, this.line);
}

/// The letters and lines of the notes shown in one run of the variant `single`. A note gets the next
/// free letter the first time it is shown and a line made of its thoughts at that moment; both stay
/// as they are for the rest of the run, so the notes block of one turn is a prefix of the next
/// while no note is created.
///
/// Past the 26th letter a new note takes the letter of the earliest shown note that is no longer
/// open (that note is not shown again in the run); when every letter belongs to an open note, the
/// new note is not shown.
class SingleRunLetters {
  final int seedWords;
  final Map<String, ShownNote> _byKey = {};
  final List<String> _shownOrder = [];
  final Set<String> _retired = {};
  int _fresh = 0;

  SingleRunLetters({this.seedWords = defaultSeedWords}) {
    if (seedWords < 1) throw ArgumentError.value(seedWords, 'seedWords', 'must be positive');
  }

  /// The notes a thought at [t] could join, in the order they were created, at most [maxOpenNotes]
  /// (when more are open, those whose latest thought is the most recent).
  List<ShownNote> shownFor(DateTime t, LabNoteBook book) {
    final open = book.openAt(t, limit: book.notes.length);
    final openKeys = {for (final n in open) n.key};
    final position = {for (var i = 0; i < book.notes.length; i++) book.notes[i].key: i};
    final candidates = open.take(maxOpenNotes).toList()..sort((a, b) => position[a.key]!.compareTo(position[b.key]!));
    final shown = <ShownNote>[];
    for (final note in candidates) {
      if (_retired.contains(note.key)) continue;
      var entry = _byKey[note.key];
      if (entry == null) {
        final letter = _freeLetter(openKeys);
        if (letter == null) continue;
        entry = ShownNote(note, letter, '$letter. ${cutWords(note.thoughts.map((x) => x.text), seedWords)}');
        _byKey[note.key] = entry;
        _shownOrder.add(note.key);
      }
      shown.add(entry);
    }
    return shown;
  }

  String? _freeLetter(Set<String> openKeys) {
    if (_fresh < _singleAlphabet.length) return _singleAlphabet[_fresh++];
    for (final key in _shownOrder) {
      if (_retired.contains(key) || openKeys.contains(key)) continue;
      _retired.add(key);
      return _byKey[key]!.letter;
    }
    return null;
  }
}

/// The text of [note] as an item of the folder turn: its thoughts joined by a space, cut to
/// [wordLimit] words.
String folderItemText(LabNote note, {int wordLimit = defaultFolderWords}) =>
    cutWords(note.thoughts.map((t) => t.text), wordLimit);

/// [thoughts] by time, then id.
List<SynthesisThought> inTimeOrder(List<SynthesisThought> thoughts) => [...thoughts]..sort(_byTimeThenId);

int _byTimeThenId(SynthesisThought a, SynthesisThought b) {
  final byTime = a.time.compareTo(b.time);
  return byTime != 0 ? byTime : a.id.compareTo(b.id);
}

// ---- variant label: the session as one running list, one letter per thought --------------------

/// The words of an earlier thought (and of a note's first thought in the `Earlier notes:` block).
const int defaultListWords = 30;

/// The words of the current thought.
const int defaultCurrentWords = 150;

/// A list that would hold more earlier thoughts than this is cut (see [capLabelListing]).
const int defaultMaxListed = 40;

/// How many of the earlier thoughts a cut drops beyond the limit: it keeps `maxListed - 10`.
const int _labelCutMargin = 10;

/// Output budget of a `label` turn: one letter.
const int labelAnswerBudget = 4;

const String labelSystem =
    'You sort the spoken thoughts of one person onto notes. A note is about one matter: one project, event, person, problem, plan or list. Every thought gets the letter of its note.\n'
    "- A thought about the same matter as an earlier thought gets that thought's letter: it continues it, adds a detail to it or corrects something in it.\n"
    '- A thought about a different matter gets the next unused letter, also when it is of the same kind as an earlier one: two different worries are two notes, two different clients are two notes, two different errands are two notes.\n'
    '- A short thought that means nothing on its own ("also the blue one") gets the letter of the thought just before it.\n'
    'The thoughts were transcribed by speech recognition, so some words may be wrong.\n\n'
    'Example:\n'
    'Thought 1: The gig is on the 14th, the set list is nearly done and the van is booked.\n'
    'Note: A\n'
    'Thought 2: The tomatoes need staking before the weekend.\n'
    'Note: B\n'
    'Thought 3: Also ask Rhys if he can drive the van.\n'
    'Note: A\n'
    'Thought 4: I keep wondering whether I am any good at my job.\n'
    'Note: C\n'
    'Thought 5: And water the beans while I am out there.\n'
    'Note: B\n'
    'Thought 6: Mum sounded tired on the phone, I should visit more often.\n'
    'Note: D\n'
    'Thought 7: Honestly the job thing has been on my mind all month.\n'
    'Note: C';

/// Throws unless the settings of the variant `label` make sense: a cut keeps `maxListed - 10`
/// thoughts, so [maxListed] must be above 10.
void checkLabelSettings({required int listWords, required int currentWords, required int maxListed}) {
  if (listWords < 1) throw ArgumentError.value(listWords, 'listWords', 'must be positive');
  if (currentWords < 1) throw ArgumentError.value(currentWords, 'currentWords', 'must be positive');
  if (maxListed <= _labelCutMargin) {
    throw ArgumentError.value(maxListed, 'maxListed', 'must be above $_labelCutMargin');
  }
}

/// An earlier thought of the list and the letter of its note.
class LabelEntry {
  final SynthesisThought thought;
  final String letter;

  const LabelEntry(this.thought, this.letter);
}

/// An open note for the `Earlier notes:` block: its letter and the text of its first thought.
class LabelOpenNote {
  final String letter;
  final String firstText;

  const LabelOpenNote(this.letter, this.firstText);
}

/// What the list shows: the [thoughts] kept (in time order), the open notes among [earlierNotes]
/// that have none of them (in letter order), and whether the list was [capped] by this call.
class LabelListing {
  final List<LabelEntry> thoughts;
  final List<LabelOpenNote> earlierNotes;
  final bool capped;

  const LabelListing(this.thoughts, this.earlierNotes, {required this.capped});
}

/// Cuts [entries] (the earlier thoughts, in time order): when there are more than [maxListed], only
/// the most recent `maxListed - 10` are kept. [LabelListing.earlierNotes] holds, in letter order,
/// every one of [openNotes] with no thought among the kept ones (always empty when nothing was cut
/// and every open note has a thought in [entries]).
LabelListing capLabelListing(List<LabelEntry> entries, List<LabelOpenNote> openNotes, {int maxListed = defaultMaxListed}) {
  if (maxListed <= _labelCutMargin) {
    throw ArgumentError.value(maxListed, 'maxListed', 'must be above $_labelCutMargin');
  }
  final capped = entries.length > maxListed;
  final kept = capped ? entries.sublist(entries.length - (maxListed - _labelCutMargin)) : entries;
  final keptLetters = {for (final e in kept) e.letter};
  final missing = [
    for (final n in openNotes)
      if (!keptLetters.contains(n.letter)) n,
  ]..sort((a, b) => a.letter.compareTo(b.letter));
  return LabelListing(kept, missing, capped: capped);
}

/// The user text of a `label` turn: the `Earlier notes:` block (when [earlierNotes] is not empty),
/// every earlier thought as `Thought <k>: <text>` and `Note: <letter>`, then the current thought
/// and a last line `Note:`. An earlier thought is cut to [listWords] words, the current one to
/// [currentWords] (`…` when cut); line breaks become spaces.
String buildLabelUser(
  List<LabelEntry> thoughts,
  String current, {
  List<LabelOpenNote> earlierNotes = const [],
  int listWords = defaultListWords,
  int currentWords = defaultCurrentWords,
}) {
  final user = StringBuffer();
  if (earlierNotes.isNotEmpty) {
    user.write('Earlier notes:\n');
    for (final n in earlierNotes) {
      user.write('${n.letter}: ${cutWords([n.firstText], listWords)}\n');
    }
    user.write('\n');
  }
  for (var i = 0; i < thoughts.length; i++) {
    user.write('Thought ${i + 1}: ${cutWords([thoughts[i].thought.text], listWords)}\nNote: ${thoughts[i].letter}\n');
  }
  user.write('Thought ${thoughts.length + 1}: ${cutWords([current], currentWords)}\nNote:');
  return user.toString();
}

String buildLabelPrompt(String user, {ChatFormat format = ChatFormat.chatmlNoThink}) =>
    wrapChat(format, labelSystem, user);

/// GBNF for the reply of a `label` turn: one of the [used] letters or [nextUnused], nothing else.
String buildLabelGrammar(List<String> used, String nextUnused) {
  if (used.isEmpty) throw ArgumentError.value(used, 'used', 'must not be empty');
  return 'root ::= ${[for (final l in [...used, nextUnused]) '"$l"'].join(' | ')}\n';
}

/// The letter when the trimmed [reply] is exactly one of the [used] letters or [nextUnused]; null
/// for anything else (a later letter, lower case, extra text).
String? parseLabelReply(String reply, List<String> used, String nextUnused) {
  final text = reply.trim();
  return text == nextUnused || used.contains(text) ? text : null;
}

/// One turn of the variant `label`: its user text, the letters of the notes the thought can join
/// ([used], in letter order), the next unused letter (null when all 26 are taken) and those notes.
class LabelTurn {
  final String user;
  final List<String> used;
  final String? nextUnused;
  final Map<String, LabNote> _notes;

  const LabelTurn(this.user, this.used, this.nextUnused, this._notes);

  /// The open note of [letter].
  LabNote noteOf(String letter) => _notes[letter]!;
}

/// The letters and the list of one run of the variant `label`. A note takes the next unused letter
/// when its thoughts are first listed in the run (a note of an earlier run) or when the model
/// starts it, and keeps it for the run; a letter is never given twice. Once a note is listed past
/// the 26th letter it has none and is not listed; a thought that needs a letter then starts such a
/// note without a turn.
///
/// The list is cut by [capLabelListing]; after a cut it starts at the first kept thought and only
/// grows (the `Earlier notes:` block stays in front) until it holds more than [maxListed] earlier
/// thoughts again, so the prompt of a turn is a prefix of the next between two cuts.
class LabelRun {
  final int listWords;
  final int currentWords;
  final int maxListed;
  final Map<String, String> _letters = {};
  int _fresh = 0;
  SynthesisThought? _windowStart;

  LabelRun({
    this.listWords = defaultListWords,
    this.currentWords = defaultCurrentWords,
    this.maxListed = defaultMaxListed,
  }) {
    checkLabelSettings(listWords: listWords, currentWords: currentWords, maxListed: maxListed);
  }

  /// The turn of [current]: the list of the thoughts of the notes it could join in [book].
  LabelTurn turnFor(SynthesisThought current, LabNoteBook book) {
    final position = {for (var i = 0; i < book.notes.length; i++) book.notes[i].key: i};
    final open = book.openAt(current.time, limit: book.notes.length)
      ..sort((a, b) => position[a.key]!.compareTo(position[b.key]!));
    for (final note in open) {
      if (!_letters.containsKey(note.key)) _giveLetter(note);
    }
    final listed = [
      for (final note in open)
        if (_letters.containsKey(note.key)) note,
    ];
    final start = _windowStart;
    final entries = [
      for (final note in listed)
        for (final t in note.thoughts)
          if (start == null || _byTimeThenId(t, start) >= 0) LabelEntry(t, _letters[note.key]!),
    ]..sort((a, b) => _byTimeThenId(a.thought, b.thought));
    final listing = capLabelListing(
      entries,
      [for (final note in listed) LabelOpenNote(_letters[note.key]!, note.thoughts.first.text)],
      maxListed: maxListed,
    );
    if (listing.capped) _windowStart = listing.thoughts.first.thought;
    return LabelTurn(
      buildLabelUser(
        listing.thoughts,
        current.text,
        earlierNotes: listing.earlierNotes,
        listWords: listWords,
        currentWords: currentWords,
      ),
      [for (final note in listed) _letters[note.key]!]..sort(),
      _fresh < _singleAlphabet.length ? _singleAlphabet[_fresh] : null,
      {for (final note in listed) _letters[note.key]!: note},
    );
  }

  /// Gives the note the model just started (or a thought started without a turn) the next unused
  /// letter, or null when all 26 are taken.
  String? letterForNewNote(LabNote note) => _giveLetter(note);

  String? _giveLetter(LabNote note) {
    if (_fresh >= _singleAlphabet.length) return null;
    return _letters[note.key] = _singleAlphabet[_fresh++];
  }
}

// ---- variant folders: how folder accuracy changes as the list grows ----------------------------

/// The three folder lists of the `folders` variant.
enum FolderListKind {
  defaultList('default'),
  top('top'),
  full('full');

  final String label;
  const FolderListKind(this.label);
}

/// The part of [folder] before ` / `: the folder itself for a top-level folder.
String topPartOf(String folder) => folder.split(' / ').first;

/// The folders offered to the model for [kind], given the speaker's own list [own].
List<FolderDefinition> folderListFor(FolderListKind kind, List<FolderDefinition> own) => switch (kind) {
      FolderListKind.defaultList => defaultFolders,
      FolderListKind.top => [for (final f in own) if (!f.name.contains(' / ')) f],
      FolderListKind.full => own,
    };

/// Whether [chosen] is right for a thought whose accepted folders are [defaultAccepted] (with the
/// default list) and [fullAccepted] (with the speaker's whole list): `default`: in the `default`
/// list; `top`: equal to the part before ` / ` of one of the `full` folders; `full`: in the `full`
/// list. A thought that could not be filed ([chosen] null) is wrong.
bool folderRight(
  FolderListKind kind,
  String? chosen, {
  required List<String> defaultAccepted,
  required List<String> fullAccepted,
}) {
  if (chosen == null) return false;
  return switch (kind) {
    FolderListKind.defaultList => defaultAccepted.contains(chosen),
    FolderListKind.top => fullAccepted.any((f) => topPartOf(f) == chosen),
    FolderListKind.full => fullAccepted.contains(chosen),
  };
}

/// Whether the top level of [chosen] is right: with the `full` list, the part before ` / ` of
/// [chosen] equals that part of one of the `full` folders; the other two lists have no second
/// level, so it is [folderRight].
bool folderTopRight(
  FolderListKind kind,
  String? chosen, {
  required List<String> defaultAccepted,
  required List<String> fullAccepted,
}) {
  if (chosen == null) return false;
  if (kind != FolderListKind.full) {
    return folderRight(kind, chosen, defaultAccepted: defaultAccepted, fullAccepted: fullAccepted);
  }
  return fullAccepted.any((f) => topPartOf(f) == topPartOf(chosen));
}

/// FNV-1a (32 bit) of [text]'s UTF-16 code units: a small deterministic hash (`package:crypto` is
/// not a dependency of the app).
int fnv1a32(String text) {
  var hash = 0x811C9DC5;
  for (final unit in text.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xFFFFFFFF;
  }
  return hash;
}

/// [ids] in the lab's fixed pseudo-random order: by the hash of `"lab:" + id`, then by id.
List<String> labOrder(Iterable<String> ids) => ids.toList()
  ..sort((a, b) {
    final byHash = fnv1a32('lab:$a').compareTo(fnv1a32('lab:$b'));
    return byHash != 0 ? byHash : a.compareTo(b);
  });

/// Asks today's folder turn for the folder of every text of [texts], in batches of the profile's
/// size, with no open notes. An invalid reply is split in halves as today; a text that still fails
/// has no folder (null). [onRejected] gets the positions in [texts] of a rejected turn.
Future<List<String?>> chooseFolders({
  required List<String> texts,
  required List<FolderDefinition> folders,
  required SynthesisModelProfile profile,
  required FilingGenerate generate,
  void Function(List<int> positions, String reason)? onRejected,
}) async {
  final chosen = List<String?>.filled(texts.length, null);
  Future<void> ask(List<int> positions) async {
    final reply = await _call(
      generate,
      buildOrganisePrompt([for (final p in positions) texts[p]], folders: folders, format: profile.chatFormat),
      labOutputBudget(positions.length),
      grammar: buildOrganiseGrammar(positions.length, folders),
    );
    final labels = reply == null || reply.hitOutputCap ? null : parseOrganiseReply(reply.text, positions.length, folders);
    if (labels == null) {
      onRejected?.call(positions, replyProblem(reply));
      if (positions.length == 1) return;
      final mid = (positions.length + 1) ~/ 2;
      await ask(positions.sublist(0, mid));
      await ask(positions.sublist(mid));
      return;
    }
    for (var i = 0; i < positions.length; i++) {
      chosen[positions[i]] = labels[i];
    }
  }

  for (var i = 0; i < texts.length; i += profile.organiseBatchSize) {
    final end = i + profile.organiseBatchSize < texts.length ? i + profile.organiseBatchSize : texts.length;
    await ask([for (var p = i; p < end; p++) p]);
  }
  return chosen;
}

// ---- variant subject: every note has a short name, the answer is the name ----------------------

/// The words of a note's line in the notes block of the variant `subject`.
const int defaultSubjectSeedWords = 20;

/// Output budget of a `subject` turn: a name, or `New:` and a name of up to six words.
const int subjectAnswerBudget = 20;

const String _subjectGig = '- Gig on the 14th: The gig is on the 14th, the set list is nearly done and the van is booked.\n';
const String _subjectTomato = '- Tomato plants: The tomatoes need staking before the weekend.\n';
const String _subjectDoubts = '- Doubts about my job: I keep wondering whether I am any good at my job.\n';

const String subjectSystem =
    "You keep the notes of one person in order. Each note is about one matter: one project, event, person, problem, plan or list, and has a short name. The person's thoughts were spoken and transcribed by speech recognition, so some words may be wrong.\n\n"
    'You are shown the notes so far and one new thought. Answer with one line:\n'
    '- the name of a note, exactly as written, when the thought is about the same matter as that note: it continues it, adds a detail to it or corrects something in it;\n'
    '- "New:" and a name of two to five words for the matter, when the thought is about a different matter from all the notes.\n'
    'Different matters get different notes, also when they are of the same kind: two different worries are two notes, two different clients are two notes, two different errands are two notes. A short thought that means nothing on its own ("also the blue one") continues the note that the thought before it went to.\n\n'
    'Example:\nNotes so far:\n$_subjectGig$_subjectTomato'
    'The thought before this one went to: Tomato plants\n'
    'New thought: Also ask Rhys if he can drive the van.\n'
    'Answer: Gig on the 14th\n\n'
    'Example:\nNotes so far:\n$_subjectGig$_subjectTomato'
    'The thought before this one went to: Gig on the 14th\n'
    'New thought: I keep wondering whether I am any good at my job.\n'
    'Answer: New: Doubts about my job\n\n'
    'Example:\nNotes so far:\n$_subjectGig$_subjectTomato$_subjectDoubts'
    'The thought before this one went to: Tomato plants\n'
    'New thought: And the beans.\n'
    'Answer: Tomato plants\n\n'
    'Example:\nNotes so far:\n$_subjectGig$_subjectTomato$_subjectDoubts'
    'The thought before this one went to: Doubts about my job\n'
    'New thought: Mum sounded tired on the phone, I should visit more often.\n'
    'Answer: New: Visiting Mum\n\n'
    'Example:\nNotes so far: none\n'
    'New thought: Renew the car insurance, it runs out on the 30th.\n'
    'Answer: New: Car insurance renewal';

/// The line of a note in the notes block: `- <name>: <seed>`, the seed being the first [seedWords]
/// words of [firstThought] (`…` when cut), white space collapsed.
String buildSubjectLine(String name, String firstThought, int seedWords) =>
    '- $name: ${cutWords([firstThought], seedWords)}';

/// The user text of a `subject` turn: the lines of the shown notes (`Notes so far: none` when there
/// are none), the line about the thought before (only when [previousName] is given: that thought
/// went to a note that is shown now) and the new thought cut to [currentWords] words.
String buildSubjectUser(
  List<String> noteLines,
  String thought, {
  String? previousName,
  int currentWords = defaultCurrentWords,
}) =>
    '${noteLines.isEmpty ? 'Notes so far: none\n' : 'Notes so far:\n${noteLines.join('\n')}\n'}'
    '${previousName == null ? '' : 'The thought before this one went to: $previousName\n'}'
    'New thought: ${cutWords([thought], currentWords)}\nAnswer:';

String buildSubjectPrompt(String user, {ChatFormat format = ChatFormat.chatmlNoThink}) =>
    wrapChat(format, subjectSystem, user);

/// GBNF for the reply of a `subject` turn: the name of a shown note exactly, or `New: ` and one
/// line of 2 to 48 characters. With no shown note only the second is possible.
String buildSubjectGrammar(List<String> shownNames) {
  const fresh = r'fresh ::= [A-Za-z0-9] [^\n]{1,47}';
  if (shownNames.isEmpty) return 'root ::= "New: " fresh\n$fresh\n';
  return 'root ::= existing | "New: " fresh\n'
      'existing ::= ${[for (final n in shownNames) '"${gbnfEscape(n)}"'].join(' | ')}\n'
      '$fresh\n';
}

/// A reply of a `subject` turn that the parser accepted: the name of a shown note the thought
/// joins ([existing]), or the name of a new note ([fresh], already unique in the session).
class SubjectAnswer {
  final String? existing;
  final String? fresh;

  const SubjectAnswer.join(String this.existing) : fresh = null;
  const SubjectAnswer.fresh(String this.fresh) : existing = null;

  @override
  String toString() => existing != null ? 'join $existing' : 'new $fresh';
}

/// [base] unless a name of [taken] equals it ignoring case; then `<base> (2)`, `<base> (3)` ...
String uniqueSubjectName(String base, Iterable<String> taken) {
  final lower = {for (final t in taken) t.toLowerCase()};
  if (!lower.contains(base.toLowerCase())) return base;
  for (var n = 2;; n++) {
    final candidate = '$base ($n)';
    if (!lower.contains(candidate.toLowerCase())) return candidate;
  }
}

/// Reads the trimmed first line of [reply]: the exact name of one of [shownNames] joins that note.
/// `New:` and a name (a trailing full stop removed, white space collapsed, cut to its first six
/// words) starts a note; the name of a shown note in another case joins it, and a name that
/// another note of the session ([sessionNames], shown or not) has gets a number
/// ([uniqueSubjectName]). Null for an empty name and for anything else.
SubjectAnswer? parseSubjectReply(String reply, List<String> shownNames, List<String> sessionNames) {
  final line = reply.trim().split('\n').first.trim();
  if (shownNames.contains(line)) return SubjectAnswer.join(line);
  if (!line.startsWith('New:')) return null;
  var rest = line.substring('New:'.length).trim();
  if (rest.endsWith('.')) rest = rest.substring(0, rest.length - 1);
  final words = rest.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(6).toList();
  if (words.isEmpty) return null;
  final name = words.join(' ');
  for (final shown in shownNames) {
    if (shown.toLowerCase() == name.toLowerCase()) return SubjectAnswer.join(shown);
  }
  return SubjectAnswer.fresh(uniqueSubjectName(name, sessionNames));
}

/// The text of [note] as an item of the folder turn of `subject`: its name, a colon and its
/// thoughts joined by a space, cut to [wordLimit] words.
String subjectFolderItemText(LabNote note, {int wordLimit = defaultFolderWords}) =>
    '${note.name}: ${folderItemText(note, wordLimit: wordLimit)}';

/// One turn of the variant `subject`: its user text, the names of the shown notes in creation order
/// and those notes.
class SubjectTurn {
  final String user;
  final List<String> names;
  final Map<String, LabNote> _notes;

  const SubjectTurn(this.user, this.names, this._notes);

  /// The shown note called [name].
  LabNote noteNamed(String name) => _notes[name]!;
}

/// The lines of one run of the variant `subject`. A note's line is made when it is first shown in
/// the run and never changes in it, so the notes block of one turn is a prefix of the next while no
/// note is created.
class SubjectRun {
  final int seedWords;
  final int currentWords;
  final bool hint;
  final Map<String, String> _lines = {};

  SubjectRun({this.seedWords = defaultSubjectSeedWords, this.currentWords = defaultCurrentWords, this.hint = true}) {
    if (seedWords < 1) throw ArgumentError.value(seedWords, 'seedWords', 'must be positive');
    if (currentWords < 1) throw ArgumentError.value(currentWords, 'currentWords', 'must be positive');
  }

  /// The turn of [current]: the notes it could join in [book] (at most [maxOpenNotes], the most
  /// recently active, in creation order); [previous] is the note the thought before went to.
  SubjectTurn turnFor(SynthesisThought current, LabNote? previous, LabNoteBook book) {
    final position = {for (var i = 0; i < book.notes.length; i++) book.notes[i].key: i};
    final shown = book.openAt(current.time)..sort((a, b) => position[a.key]!.compareTo(position[b.key]!));
    final lines = [
      for (final note in shown)
        _lines.putIfAbsent(note.key, () => buildSubjectLine(note.name, note.thoughts.first.text, seedWords)),
    ];
    final previousShown = previous != null && shown.any((n) => identical(n, previous));
    return SubjectTurn(
      buildSubjectUser(
        lines,
        current.text,
        previousName: hint && previousShown ? previous.name : null,
        currentWords: currentWords,
      ),
      [for (final note in shown) note.name],
      {for (final note in shown) note.name: note},
    );
  }
}
