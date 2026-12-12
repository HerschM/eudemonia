/// The synthesis algorithm: files new thoughts into time sessions by folder (organise) and writes a
/// session's note (write). Pure Dart; the language model is injected as [SynthesisGenerate].
/// There is no fallback: a turn the model cannot answer validly is retried smaller or reported failed.
/// With `SynthesisModelProfile.subjectNotes` on, organising files by subject instead (see [SubjectFiler]).
library;

import 'dart:async';

import 'checklist_arrange.dart';
import 'checklist_join.dart';
import 'checklist_prompts.dart';
import 'folder_definition.dart';
import 'note_style.dart';
import 'session_clock.dart';
import 'spoken_slip.dart';
import 'subject_filing.dart';
import 'subject_prompts.dart';
import 'synthesis_model_profile.dart';
import 'synthesis_prompts.dart';

class SynthesisThought {
  final int id;
  final String text;
  final DateTime time;

  const SynthesisThought({required this.id, required this.text, required this.time});
}

class ExistingSession {
  final String id;
  final String folder;
  final String note;
  final List<SynthesisThought> thoughts;

  /// The style its note is written in (see [noteStyles]); new thoughts are written in it too, or
  /// appended to it for a note edited by hand ([manualStyleId]).
  final String styleId;

  const ExistingSession({
    required this.id,
    required this.folder,
    required this.note,
    required this.thoughts,
    this.styleId = defaultNoteStyleId,
  });
}

class SessionPlan {
  /// Null when the session does not exist yet.
  final String? existingSessionId;
  final String folder;

  /// The existing session's note; null for a new session.
  final String? currentNote;

  /// All thoughts of the session in time order (existing and new).
  final List<SynthesisThought> thoughts;

  /// The thoughts added by this run, in time order.
  final List<SynthesisThought> newThoughts;

  /// The style the note is written in (see [noteStyles]): the session's, its folder's default for a
  /// new one. [manualStyleId] for a note edited by hand: only the new thoughts are written.
  /// [originalWordsStyleId] (also a folder's default): the note is made from the thoughts without
  /// the model. A note in [ownWordsStyleId] is offered to the engine with its folder's default style
  /// instead (see `SynthesisRunner`), so a plan never has it.
  final String styleId;

  const SessionPlan({
    required this.existingSessionId,
    required this.folder,
    required this.currentNote,
    required this.thoughts,
    required this.newThoughts,
    this.styleId = defaultNoteStyleId,
  });
}

class OrganiseOutcome {
  final List<SessionPlan> plans;
  final List<int> failedThoughtIds;

  const OrganiseOutcome({required this.plans, required this.failedThoughtIds});
}

typedef SynthesisReply = ({String text, bool hitOutputCap});
/// Generates the reply to [prompt]; [grammar] (GBNF) constrains its form when given.
typedef SynthesisGenerate = Future<SynthesisReply> Function(String prompt, int maxOutputTokens, {String? grammar});

/// Reports a model reply the engine rejected: the turn kind, the thought ids of the turn and why.
typedef SynthesisRejection = void Function(String kind, List<int> thoughtIds, String reason);

/// Cuts [text] into consecutive parts of about equal size, none over [wordLimit] words, at
/// sentence ends (`.`, `?` or `!` followed by whitespace) where it can. A text of `words` words
/// is cut into `n = ceil(words / wordLimit)` parts: a part is closed at the first sentence end at
/// or after its share of `ceil(words / n)` words, so a text a little over the limit gives two
/// parts of about half each, not a full part and a sliver. A part is never over the limit: when
/// the next sentence would take it over, it is closed before that sentence (so a text of long
/// sentences can give more than `n` parts); a sentence longer than the limit is cut at the limit
/// and the rest of it runs on with the next sentence. The parts' words, in order, are exactly the
/// words of [text]; a text within the limit is one part.
List<String> splitAtSentenceEnds(String text, int wordLimit) {
  if (wordLimit < 1) throw ArgumentError.value(wordLimit, 'wordLimit', 'must be at least 1');
  final sentences = <List<String>>[
    for (final sentence in text.trim().split(RegExp(r'(?<=[.?!])\s+')))
      sentence.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList(),
  ].where((words) => words.isNotEmpty).toList();
  final total = sentences.fold<int>(0, (sum, words) => sum + words.length);
  final partCount = (total + wordLimit - 1) ~/ wordLimit;
  final share = partCount == 0 ? 0 : (total + partCount - 1) ~/ partCount;
  final parts = <String>[];
  var current = <String>[];
  for (final words in sentences) {
    if (current.isNotEmpty && current.length + words.length > wordLimit) {
      parts.add(current.join(' '));
      current = [];
    }
    if (words.length <= wordLimit) {
      current.addAll(words);
    } else {
      // Too long on its own: full parts of the limit, and the rest runs on with the next sentence.
      var i = 0;
      for (; i + wordLimit <= words.length; i += wordLimit) {
        parts.add(words.sublist(i, i + wordLimit).join(' '));
      }
      current = words.sublist(i);
    }
    if (current.length >= share) {
      parts.add(current.join(' '));
      current = [];
    }
  }
  if (current.isNotEmpty) parts.add(current.join(' '));
  return parts;
}

class _Session {
  final String? existingId;
  final String folder;
  final String? currentNote;
  final String styleId;
  final List<SynthesisThought> thoughts;
  final List<SynthesisThought> newThoughts = [];

  _Session(this.existingId, this.folder, this.currentNote, List<SynthesisThought> thoughts,
      {this.styleId = defaultNoteStyleId})
      : thoughts = List.of(thoughts)..sort((a, b) => a.time.compareTo(b.time));

  DateTime get start => thoughts.first.time;
  DateTime get last => thoughts.last.time;

  void add(SynthesisThought t) {
    var i = thoughts.length;
    while (i > 0 && thoughts[i - 1].time.isAfter(t.time)) {
      i--;
    }
    thoughts.insert(i, t);
    newThoughts.add(t);
  }
}

class SynthesisEngine {
  final SynthesisGenerate _generate;
  final SynthesisModelProfile profile;
  final List<FolderDefinition> folders;
  final Duration idleWindow;
  final Duration maxSpan;
  final SynthesisRejection? _onRejected;

  String? _rejectedTitle;

  /// The title line (`**…**`) of the most recent write reply the engine rejected in the current
  /// [write] call, or null: when that reply's first non-empty line is not a bold line of at most
  /// ten words, when no reply was rejected, and always after a [write] that returned a note. Reset at
  /// the start of every [write]. The run reads it right after a null [write], to give the thought's
  /// own-words note the model's title (Round 8, answer r8-01). Only the title: the rest of a
  /// rejected reply is never kept.
  String? get rejectedTitle => _rejectedTitle;

  SynthesisEngine({
    required SynthesisGenerate generate,
    this.profile = SynthesisModelProfile.qwen25_1_5b,
    this.folders = defaultFolders,
    this.idleWindow = const Duration(minutes: 45),
    this.maxSpan = const Duration(hours: 2),
    this._onRejected,
  }) : _generate = generate; // ignore: prefer_initializing_formals

  /// The start of a rejected reply on one line, for diagnostics.
  static String _excerpt(String text) {
    final line = text.trim().replaceAll(RegExp(r'\s+'), ' ');
    return line.length > 100 ? '${line.substring(0, 100)}…' : line;
  }

  static String _replyProblem(SynthesisReply? reply) => reply == null
      ? 'timed out'
      : '${reply.hitOutputCap ? 'reached the output limit' : 'not in the expected form'}: "${_excerpt(reply.text)}"';

  /// Calls the model; a timeout is reported as null (an invalid reply), other errors propagate.
  Future<SynthesisReply?> _call(String prompt, int maxTokens, {String? grammar}) async {
    try {
      return await _generate(prompt, maxTokens, grammar: grammar);
    } on TimeoutException {
      return null;
    }
  }

  static int _words(String text) => text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

  /// The words of [text] as the engine counts them: runs of characters between white space.
  static int wordCount(String text) => _words(text);

  /// The fixed start of every prompt this engine can send: for each instruction text of its
  /// profile, folders and note styles, what a prompt begins with before the thoughts (see
  /// [chatPromptStart]). The engine's owner declares them to the language model service, which
  /// may keep the model's reading of exactly these texts in files between runs.
  ///
  /// The texts are the app's own instructions and the user's folder names and descriptions
  /// (settings). A thought, a note or a reply is never in one: each depends on the profile and
  /// the folders alone, and a prompt's thoughts stand after it. A prompt kind added to the engine
  /// must be added here, or its instruction text is read again in every run.
  Set<String> fixedPromptStarts() {
    final organised = noteStyleById(defaultNoteStyleId);
    final systems = <String>{
      // Filing: by subject (the question and the folder of a new note) or the organise turn.
      if (profile.subjectNotes) ...[sameMatterSystem, buildNoteFolderSystem(folders)] else buildOrganiseSystem(folders),
      // Writing: the organised style in the form of the profile, every other style in its own.
      _organisedWriteSystem(longThought: false),
      _organisedWriteSystem(longThought: true),
      for (final style in noteStyles)
        if (style.id != organised.id) ...[
          style.systemPromptFor(longThought: false),
          style.systemPromptFor(longThought: true),
        ],
    };
    return {for (final system in systems) chatPromptStart(profile.chatFormat, system)};
  }

  /// The write text of the organised style in the form of the profile ([SynthesisModelProfile.noteStyle]),
  /// for an ordinary thought or a long one (the clean-up form has one text for both).
  String _organisedWriteSystem({required bool longThought}) => switch (profile.noteStyle) {
        NoteStyle.cleanUp => cleanUpWriteSystem,
        NoteStyle.checklist => longThought ? checklistLongWriteSystem : checklistWriteSystem,
        NoteStyle.structured => noteStyleById(defaultNoteStyleId).systemPromptFor(longThought: longThought),
      };

  /// The fixed starts (a subset of [fixedPromptStarts]) that the first runs of a new user meet, in the order
  /// the app reads them into the model once, right after a writing model is set up (Round 8, answer r8-07 of
  /// the user; `SynthesisRunner.prepareReadings`). An ordered list without repeats:
  ///
  /// 1. the write text of the default style of each folder, other than the organised style and than a style
  ///    that needs no model, in the order of the folders (with the starter folders: the Journal entry text);
  /// 2. the folder text: the question that files a new note when the profile files by subject, otherwise the
  ///    organise turn;
  /// 3. the same-matter text, only when the profile files by subject;
  /// 4. the write text of the organised style in the form of the profile, the ordinary one and not the
  ///    long-thought variant.
  ///
  /// Not every fixed start: the long variants and the styles no folder defaults to wait for the run that
  /// needs them, because the kept readings are limited (about 145 KB for each token the model read), and the
  /// store deletes the reading used longest ago when the limit is reached. So the least important text is read
  /// first and the organised text, which every run needs, last: if they do not all fit, the one made first
  /// goes and the organised text stays. Pure: it depends on the profile and the folders alone.
  List<String> promptStartsOfAnOrdinaryRun() {
    final systems = <String>{
      for (final folder in folders)
        if (isFolderDefaultStyle(folder.defaultStyleId) &&
            folder.defaultStyleId != defaultNoteStyleId &&
            !styleNeedsNoModel(folder.defaultStyleId))
          noteStyleById(folder.defaultStyleId).systemPromptFor(longThought: false),
      if (profile.subjectNotes) ...[buildNoteFolderSystem(folders), sameMatterSystem] else buildOrganiseSystem(folders),
      _organisedWriteSystem(longThought: false),
    };
    return [for (final system in systems) chatPromptStart(profile.chatFormat, system)];
  }

  bool _canJoin(_Session s, DateTime t) =>
      !t.isBefore(s.start) && t.difference(s.start) < maxSpan && t.difference(s.last) <= idleWindow;

  // ---- organise ----

  Future<OrganiseOutcome> organise(List<SynthesisThought> newThoughts, List<ExistingSession> existing) async {
    if (profile.subjectNotes) {
      return SubjectFiler(
        call: _call,
        profile: profile,
        folders: folders,
        idleWindow: idleWindow,
        maxSpan: maxSpan,
        onRejected: _onRejected,
      ).organise(newThoughts, existing);
    }
    final working = <_Session>[
      for (final e in existing)
        if (e.thoughts.isNotEmpty) _Session(e.id, e.folder, e.note, e.thoughts, styleId: e.styleId),
    ];
    final failed = <int>[];
    final groups = splitIntoSessions(newThoughts, timeOf: (t) => t.time, idleWindow: idleWindow, maxSpan: maxSpan);
    for (final group in groups) {
      for (var i = 0; i < group.length; i += profile.organiseBatchSize) {
        final end = i + profile.organiseBatchSize < group.length ? i + profile.organiseBatchSize : group.length;
        await _organiseBatch(group.sublist(i, end), working, failed);
      }
    }
    final touched = working.where((s) => s.newThoughts.isNotEmpty).toList()
      ..sort((a, b) => a.newThoughts.first.time.compareTo(b.newThoughts.first.time));
    return OrganiseOutcome(
      plans: [
        for (final s in touched)
          SessionPlan(
            existingSessionId: s.existingId,
            folder: s.folder,
            currentNote: s.currentNote,
            thoughts: List.unmodifiable(s.thoughts),
            newThoughts: List.unmodifiable(s.newThoughts),
            styleId: s.styleId,
          ),
      ],
      failedThoughtIds: failed,
    );
  }

  String _contextText(_Session s) {
    final note = s.currentNote;
    final text = note != null && note.trim().isNotEmpty ? note : s.thoughts.map((t) => t.text).join(' ');
    final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    return words.length > 60 ? '${words.take(60).join(' ')}…' : words.join(' ');
  }

  Future<void> _organiseBatch(List<SynthesisThought> batch, List<_Session> working, List<int> failed) async {
    final ctx = [
      for (final s in working)
        if (_canJoin(s, batch.first.time)) OpenSessionContext(folder: s.folder, note: _contextText(s)),
    ];
    final prompt = buildOrganisePrompt(
      [for (final t in batch) t.text],
      folders: folders,
      openSessions: ctx,
      format: profile.chatFormat,
    );
    final reply = await _call(prompt, organiseOutputBudget(batch.length, folders),
        grammar: buildOrganiseGrammar(batch.length, folders));
    final labels = reply == null || reply.hitOutputCap ? null : parseOrganiseReply(reply.text, batch.length, folders);
    if (labels == null) {
      _onRejected?.call('organise', [for (final t in batch) t.id], _replyProblem(reply));
      if (batch.length == 1) {
        failed.add(batch.first.id);
        return;
      }
      final mid = (batch.length + 1) ~/ 2;
      await _organiseBatch(batch.sublist(0, mid), working, failed);
      await _organiseBatch(batch.sublist(mid), working, failed);
      return;
    }
    for (var i = 0; i < batch.length; i++) {
      final t = batch[i];
      _Session? target;
      for (final s in working) {
        if (s.folder == labels[i] && _canJoin(s, t.time) && (target == null || s.last.isAfter(target.last))) {
          target = s;
        }
      }
      if (target == null) {
        target = _Session(null, labels[i], null, [t], styleId: folderDefaultStyle(folders, labels[i]));
        target.newThoughts.add(t);
        working.add(target);
      } else {
        target.add(t);
      }
    }
  }

  // ---- write ----

  /// The words the model reads when [plan] is written (see [write]), added over its turns: the
  /// thoughts of the whole session when the note is written whole (also those already in it), and
  /// only the new thoughts when the engine writes only those (a session over the write limit that has
  /// a current note, or a note edited by hand). 0 when no model call is made: a style that needs no
  /// model, or a session refused before any call (see [unwritableReason]). Pure; it must follow the
  /// rule of [write], which `synthesis_write_words_test.dart` checks against what `write` sends.
  int wordsReadByWrite(SessionPlan plan) {
    int wordsOf(List<SynthesisThought> thoughts) => thoughts.fold<int>(0, (n, t) => n + _words(t.text));
    if (styleNeedsNoModel(plan.styleId)) return 0;
    if (plan.styleId == manualStyleId) return wordsOf(plan.newThoughts);
    if (unwritableReason(plan) != null) return 0;
    final total = wordsOf(plan.thoughts);
    final note = plan.currentNote;
    if (total > profile.writeWordLimit && note != null && note.trim().isNotEmpty) return wordsOf(plan.newThoughts);
    return total;
  }

  /// Why [plan] cannot be written in its style at all, before any model call; null when it can.
  /// A short summary is never written in pieces, so a session over one write turn cannot have one.
  /// A style that needs no model (Original words, In your own words) has no write limit.
  String? unwritableReason(SessionPlan plan) {
    if (styleNeedsNoModel(plan.styleId)) return null;
    final style = noteStyleById(plan.styleId);
    if (style.splittable) return null;
    final total = plan.thoughts.fold<int>(0, (n, t) => n + _words(t.text));
    return total > profile.writeWordLimit ? tooLongForShortSummary : null;
  }

  /// [first] and [second], two pieces of [style], as one note: the style's own join, except the
  /// organised style under the checklist form, whose pieces share one `**To do**` section (see
  /// [joinChecklistNotes]).
  String _join(NoteStyleSpec style, String first, String second) =>
      style.id == defaultNoteStyleId && profile.noteStyle == NoteStyle.checklist
          ? joinChecklistNotes(first, second)
          : style.join(first, second);

  /// The note of [plan] in its style, or null when the model gave no valid reply. A session over
  /// the write limit is written in pieces that are joined into one note of the style (see
  /// [NoteStyleSpec.join]); with an existing note only the new thoughts are written and appended.
  /// A note edited by hand is never rewritten: its new thoughts alone are written organised and
  /// appended to it (see [appendAddedLater]). A style that needs no model (Original words, see
  /// [noteWithoutModel]) is made from the thoughts at once, with no model call. When the result is
  /// null, [rejectedTitle] holds the title of the last reply the model gave.
  Future<String?> write(SessionPlan plan) async {
    _rejectedTitle = null;
    final note = await _write(plan);
    if (note != null) _rejectedTitle = null;
    return note;
  }

  Future<String?> _write(SessionPlan plan) async {
    final direct = noteWithoutModel(plan.styleId,
        currentNote: plan.currentNote ?? '', thoughtTexts: [for (final t in plan.thoughts) t.text]);
    if (direct != null) return direct;
    if (plan.styleId == manualStyleId) {
      final added = await _writePieces(plan.newThoughts, noteStyleById(defaultNoteStyleId));
      return added == null ? null : appendAddedLater(plan.currentNote ?? '', added);
    }
    final style = noteStyleById(plan.styleId);
    final problem = unwritableReason(plan);
    if (problem != null) {
      _onRejected?.call('write', [for (final t in plan.thoughts) t.id], problem);
      return null;
    }
    final total = plan.thoughts.fold<int>(0, (n, t) => n + _words(t.text));
    final note = plan.currentNote;
    if (total <= profile.writeWordLimit) return _writePieces(plan.thoughts, style);
    if (note != null && note.trim().isNotEmpty) {
      final added = await _writePieces(plan.newThoughts, style);
      return added == null ? null : _join(style, note, added);
    }
    return _writePieces(plan.thoughts, style);
  }

  /// Packs [thoughts] into pieces of at most one write turn, in order. A thought longer than one
  /// turn is written as its own consecutive pieces, cut at sentence ends into parts of about equal
  /// size (see [splitAtSentenceEnds]); each part keeps the thought's id and time, and its turn is
  /// told it is a part of a long thought (see [buildStyleWritePrompt]).
  Future<String?> _writePieces(List<SynthesisThought> thoughts, NoteStyleSpec style) async {
    final limit = profile.writeWordLimit;
    final pieces = <({List<SynthesisThought> thoughts, bool isPart})>[];
    var current = <SynthesisThought>[];
    var words = 0;
    for (final t in thoughts) {
      final w = _words(t.text);
      if (current.isNotEmpty && words + w > limit) {
        pieces.add((thoughts: current, isPart: false));
        current = [];
        words = 0;
      }
      if (w > limit && style.splittable) {
        for (final part in splitAtSentenceEnds(t.text, limit)) {
          pieces.add((thoughts: [SynthesisThought(id: t.id, text: part, time: t.time)], isPart: true));
        }
        continue;
      }
      current.add(t);
      words += w;
    }
    if (current.isNotEmpty) pieces.add((thoughts: current, isPart: false));
    final notes = <String>[];
    for (final piece in pieces) {
      final n = await _writePiece(piece.thoughts, style, isPart: piece.isPart);
      if (n == null) return null;
      notes.add(n);
    }
    return notes.isEmpty ? null : notes.reduce((a, b) => _join(style, a, b));
  }

  Future<String?> _writePiece(List<SynthesisThought> thoughts, NoteStyleSpec style, {bool isPart = false}) async {
    final texts = [for (final t in thoughts) t.text];
    final ids = [for (final t in thoughts) t.id];
    // The organised style is written in the form of the profile (a small model uses the clean-up
    // prompt; the checklist form is TASK-140); every other style has its own prompt.
    final noteForm = style.id == defaultNoteStyleId ? profile.noteStyle : NoteStyle.structured;
    // The long-thought text is asked for a part of a split thought. The checklist form also asks
    // for it for any turn with a long thought, from the first try: it has no other text to retry with.
    final longText = isPart || (noteForm == NoteStyle.checklist && texts.any((t) => _words(t) >= longThoughtWords));
    var turn = await _writeTurn(texts, style, noteForm: noteForm, longThoughtText: longText);
    // A turn with a long thought whose plain reply left something out is retried once with the
    // long-thought rules (a long story can be read as its opening sentence alone). The retry meets
    // every check unchanged; on ordinary sessions the rules change the form, so they are never
    // the first try (TASK-104).
    final retry = turn.note == null &&
        turn.leftSomethingOut &&
        !isPart &&
        noteForm == NoteStyle.structured &&
        style.longThoughtSystemPrompt != null &&
        texts.any((t) => _words(t) >= longThoughtWords);
    // A piece that cannot be split any further and whose reply was too long has nothing smaller to
    // fall back to: a style with a strict request is asked once more with it (Round 8, decision 2:
    // a lone thought of a few words is padded by the model, and could never be written). A piece
    // that can be split is halved as before; a reply rejected for any other reason is not asked again.
    final canSplit = thoughts.length > 1 && style.splittable;
    final strictAgain = turn.note == null &&
        !retry &&
        !canSplit &&
        turn.tooLong &&
        noteForm == NoteStyle.structured &&
        style.strictRequest != null;
    if (turn.note == null) {
      _onRejected?.call(
          'write',
          ids,
          retry
              ? '${turn.reason}; retrying with the long-thought rules'
              : strictAgain
                  ? '${turn.reason}; asking again with the strict request'
                  : turn.reason);
    }
    if (retry) {
      turn = await _writeTurn(texts, style, noteForm: noteForm, longThoughtText: true);
      if (turn.note == null) _onRejected?.call('write', ids, turn.reason);
    } else if (strictAgain) {
      turn = await _askAndJudge(texts, style,
          noteForm: noteForm, longThoughtText: longText, request: _Request.strictLength);
      if (turn.note == null) _onRejected?.call('write', ids, turn.reason);
    }
    final note = turn.note;
    if (note != null) return note;
    if (!canSplit) return null;
    final mid = (thoughts.length + 1) ~/ 2;
    final a = await _writePiece(thoughts.sublist(0, mid), style);
    if (a == null) return null;
    final b = await _writePiece(thoughts.sublist(mid), style);
    return b == null ? null : _join(style, a, b);
  }

  /// One write turn of [texts] in [noteForm] (the form of the organised style, or [NoteStyle.structured]
  /// for the style's own prompt): the note, or why the reply was rejected and whether that was for
  /// leaving something out (the length, every-thought or stretch check).
  ///
  /// A valid reply gets at most one second try, which never rejects on its own and replaces the first
  /// reply only when it is valid too:
  /// - A style with a length guard (see [NoteStyleSpec.isTooLong]) whose reply is longer than the
  ///   thoughts allow is asked once more with its strict request; the second reply is taken when it
  ///   has fewer words. This goes first.
  /// - A reply that still holds a spoken correction ([hasSlip]) is asked once more with the strict
  ///   request for it: for the checklist form (either of its texts) and for a style with a
  ///   [NoteStyleSpec.slipStrictRequest]. The second reply is taken when it is clean and, for a style
  ///   with the length guard, not too long.
  Future<_WriteTurn> _writeTurn(List<String> texts, NoteStyleSpec style,
      {required NoteStyle noteForm, required bool longThoughtText}) async {
    final turn = await _askAndJudge(texts, style, noteForm: noteForm, longThoughtText: longThoughtText);
    final note = turn.note;
    if (note == null) return turn;
    final ownPrompt = noteForm == NoteStyle.structured;
    if (ownPrompt && style.strictRequest != null && style.isTooLong(note, texts)) {
      final strict =
          await _askAndJudge(texts, style, noteForm: noteForm, longThoughtText: longThoughtText, request: _Request.strictLength);
      final shorter = strict.note;
      return shorter != null && _words(shorter) < _words(note) ? strict : turn;
    }
    final slipTry = turn.slipped && (noteForm == NoteStyle.checklist || (ownPrompt && style.slipStrictRequest != null));
    if (!slipTry) return turn;
    final strict =
        await _askAndJudge(texts, style, noteForm: noteForm, longThoughtText: longThoughtText, request: _Request.strictSlip);
    final clean = strict.note;
    return clean != null && !strict.slipped && !style.isTooLong(clean, texts) ? strict : turn;
  }

  /// Asks the model for the note of [texts] once ([request]: with the plain request of the text or
  /// with a strict one) and judges the reply: it is the note only when it passes every check of the
  /// style. [_WriteTurn.slipped] tells whether the reply, as the model wrote it, still holds a spoken
  /// correction.
  Future<_WriteTurn> _askAndJudge(List<String> texts, NoteStyleSpec style,
      {required NoteStyle noteForm, required bool longThoughtText, _Request request = _Request.plain}) async {
    final inputWords = texts.fold<int>(0, (n, t) => n + _words(t));
    final prompt = switch (noteForm) {
      NoteStyle.cleanUp => buildWritePrompt(texts, format: profile.chatFormat),
      NoteStyle.checklist => buildChecklistWritePrompt(texts,
          format: profile.chatFormat, longThoughtText: longThoughtText, slipStrict: request == _Request.strictSlip),
      NoteStyle.structured => buildStyleWritePrompt(texts, style,
          format: profile.chatFormat,
          longThoughtText: longThoughtText,
          strict: request == _Request.strictLength,
          slipStrict: request == _Request.strictSlip),
    };
    final budget = noteForm == NoteStyle.cleanUp ? writeOutputBudget(inputWords) : structuredOutputBudget(inputWords);
    final reply = await _call(prompt, budget);
    if (reply == null) return (note: null, reason: 'timed out', leftSomethingOut: false, slipped: false, tooLong: false);
    final turn = _judge(reply, texts, style, noteForm: noteForm, longThoughtText: longThoughtText, inputWords: inputWords);
    if (turn.note == null) _rejectedTitle = _boldTitle(reply.text);
    return turn;
  }

  /// The title of [reply]'s text for [rejectedTitle]: its first non-empty line when that is a bold
  /// line (`**…**`) of one to ten words, as `**title**`; otherwise null.
  static String? _boldTitle(String reply) {
    final first = reply.split(RegExp(r'\r\n|\r|\n')).map((l) => l.trim()).where((l) => l.isNotEmpty).firstOrNull;
    final inner = first == null ? null : RegExp(r'^\*\*([^*]+)\*\*$').firstMatch(first)?.group(1)?.trim();
    if (inner == null || inner.isEmpty || _words(inner) > 10) return null;
    return '**$inner**';
  }

  /// Whether [reply] is the note of [texts] in [style] (see [_askAndJudge]); pure, it asks nothing.
  _WriteTurn _judge(SynthesisReply reply, List<String> texts, NoteStyleSpec style,
      {required NoteStyle noteForm, required bool longThoughtText, required int inputWords}) {
    if (reply.hitOutputCap) {
      return (note: null, reason: 'reached the output limit', leftSomethingOut: false, slipped: false, tooLong: true);
    }
    final text = reply.text.trim();
    final out = _words(text);
    final minRatio = style.minOutputRatio ?? profile.minOutputRatio;
    final maxRatio = style.maxOutputRatio ?? profile.maxOutputRatio;
    final overCeiling = text.isNotEmpty && out > maxRatio * inputWords + 30;
    final ok = text.isNotEmpty && !overCeiling && (inputWords < 30 || out >= minRatio * inputWords);
    if (!ok) {
      return (
        note: null,
        reason: '$out words written from $inputWords',
        leftSomethingOut: true,
        slipped: false,
        tooLong: overCeiling
      );
    }
    if (style.requiresEveryThought) {
      final missing = thoughtsMissingFrom(text, texts);
      if (missing.isNotEmpty) {
        return (note: null, reason: 'the note leaves out thought(s) $missing', leftSomethingOut: true, slipped: false, tooLong: false);
      }
      // A long thought is also judged stretch by stretch: a note can keep half of it and still
      // pass as a whole.
      final stretch = longThoughtsWithMissingStretch(text, texts);
      if (stretch.isNotEmpty) {
        return (
          note: null,
          reason: 'the note leaves out a stretch of thought(s) $stretch',
          leftSomethingOut: true,
          slipped: false,
          tooLong: false
        );
      }
    }
    final form = style.formProblem(text);
    if (form != null) {
      return (note: null, reason: 'not in the ${style.label} form: $form', leftSomethingOut: false, slipped: false, tooLong: false);
    }
    if (noteForm == NoteStyle.checklist) {
      // The text for points says "No headings"; the long-thought text is written as paragraphs.
      final problem = longThoughtText ? null : checklistReplyProblem(text);
      if (problem != null) return (note: null, reason: problem, leftSomethingOut: false, slipped: false, tooLong: false);
      // The slip is looked for in the reply as the model wrote it, not in the arranged note.
      return (note: arrangeChecklistNote(text, texts), reason: '', leftSomethingOut: false, slipped: hasSlip(text), tooLong: false);
    }
    return (note: text, reason: '', leftSomethingOut: false, slipped: hasSlip(text), tooLong: false);
  }
}

/// What the user turn of a write turn ends with: the plain request of the text, the strict request
/// for an entry longer than the thoughts allow (also asked once for a piece that cannot be split
/// whose plain reply was rejected for being too long, see `_writePiece`), or the strict request for
/// a spoken correction left in the reply.
enum _Request { plain, strictLength, strictSlip }

/// One write turn: the note, or why the reply was rejected and whether that was for leaving
/// something out (the length, every-thought or stretch check); and, for a note, whether the reply
/// still holds a spoken correction ([hasSlip]). [tooLong]: the reply was rejected for being too
/// long, an over-long reply or one that reached the output limit.
typedef _WriteTurn = ({String? note, String reason, bool leftSomethingOut, bool slipped, bool tooLong});
