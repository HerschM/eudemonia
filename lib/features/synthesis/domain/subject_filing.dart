/// Files the new thoughts of a synthesis run by subject: a note holds one matter, so a thought
/// joins the note it is about, whatever the folder, or starts a note of its own (see
/// `IMPLEMENTATION.md` 4.E). Pure Dart; the language model is injected as [SubjectModelCall].
/// Used by `SynthesisEngine.organise` when the profile asks for it (`SynthesisModelProfile.subjectNotes`).
library;

import 'folder_definition.dart';
import 'note_style.dart';
import 'subject_prompts.dart';
import 'synthesis_engine.dart';
import 'synthesis_model_profile.dart';
import 'synthesis_prompts.dart';

/// Calls the model with [prompt]; [grammar] (GBNF) constrains its form when given. Null means the
/// call timed out.
typedef SubjectModelCall = Future<SynthesisReply?> Function(String prompt, int maxOutputTokens, {String? grammar});

/// A note while a run is being filed: an existing session or one made in this run.
class _Note {
  /// The order the notes were put in: existing ones first, then those made in this run.
  final int order;
  final String? existingId;
  final String? currentNote;

  /// Null for a new note until the folder turn has chosen it.
  String? folder;
  String styleId;
  final List<SynthesisThought> thoughts;
  final List<SynthesisThought> newThoughts = [];

  _Note({
    required this.order,
    required this.existingId,
    required this.folder,
    required this.currentNote,
    required this.styleId,
    required List<SynthesisThought> thoughts,
  }) : thoughts = List.of(thoughts)..sort((a, b) => a.time.compareTo(b.time));

  DateTime get start => thoughts.first.time;
  DateTime get last => thoughts.last.time;

  List<String> get texts => [for (final t in thoughts) t.text];

  /// Puts [t] among the thoughts in time order and records it as new.
  void add(SynthesisThought t) {
    var i = thoughts.length;
    while (i > 0 && thoughts[i - 1].time.isAfter(t.time)) {
      i--;
    }
    thoughts.insert(i, t);
    newThoughts.add(t);
  }
}

/// Decides, for the new thoughts of a run, which note each belongs to and the folder of each note
/// made in the run. Failure isolation: a thought whose question cannot be answered is left out and
/// reported; a new note whose folder cannot be chosen is dropped with its thoughts.
class SubjectFiler {
  final SubjectModelCall _call;
  final SynthesisModelProfile profile;
  final List<FolderDefinition> folders;
  final Duration idleWindow;
  final Duration maxSpan;
  final SynthesisRejection? _onRejected;

  SubjectFiler({
    required SubjectModelCall call,
    required this.profile,
    required this.folders,
    required this.idleWindow,
    required this.maxSpan,
    this._onRejected,
  }) : _call = call; // ignore: prefer_initializing_formals

  /// The start of a rejected reply on one line, for diagnostics.
  static String _excerpt(String text) {
    final line = text.trim().replaceAll(RegExp(r'\s+'), ' ');
    return line.length > 100 ? '${line.substring(0, 100)}…' : line;
  }

  static String _replyProblem(SynthesisReply? reply) => reply == null
      ? 'timed out'
      : '${reply.hitOutputCap ? 'reached the output limit' : 'not in the expected form'}: "${_excerpt(reply.text)}"';

  /// Whether a thought at [time] may join [note] by the session clock.
  bool _canJoin(_Note note, DateTime time) =>
      !time.isBefore(note.start) && time.difference(note.start) < maxSpan && time.difference(note.last) <= idleWindow;

  /// The notes [thought] is judged against, in the order they are asked. Of the notes it may
  /// join, the [SynthesisModelProfile.recentSubjectCandidates] most recently touched (of two
  /// touched at the same time, the one made later), then up to
  /// [SynthesisModelProfile.sharedWordSubjectCandidates] of the others that share a distinctive
  /// word with it: the most shared words first, then the most recently touched.
  List<_Note> _candidates(List<_Note> notes, SynthesisThought thought) {
    final open = [
      for (final n in notes)
        if (_canJoin(n, thought.time)) n,
    ]..sort(_mostRecentFirst);
    final recent = open.take(profile.recentSubjectCandidates).toList();
    final own = contentStems(thought.text);
    final sharing = [
      for (final n in open.skip(recent.length))
        (note: n, share: _sharedWords(own, n)),
    ].where((c) => c.share > 0).toList()
      ..sort((a, b) => a.share != b.share ? b.share.compareTo(a.share) : _mostRecentFirst(a.note, b.note));
    return [...recent, for (final c in sharing.take(profile.sharedWordSubjectCandidates)) c.note];
  }

  static int _mostRecentFirst(_Note a, _Note b) {
    final byLast = b.last.compareTo(a.last);
    return byLast != 0 ? byLast : b.order.compareTo(a.order);
  }

  /// How many of the distinctive words [own] of a thought are in the thoughts of [note].
  static int _sharedWords(Set<String> own, _Note note) => own.intersection(contentStems(note.texts.join(' '))).length;

  /// Of [notes] the one whose thoughts share the most distinctive words with [thought]; of equal
  /// shares the one touched last, then the one made later. Does not depend on the order of [notes].
  _Note _closest(SynthesisThought thought, List<_Note> notes) {
    final own = contentStems(thought.text);
    final shares = {for (final n in notes) n: _sharedWords(own, n)};
    int betterFirst(_Note a, _Note b) {
      final byShare = shares[b]!.compareTo(shares[a]!);
      return byShare != 0 ? byShare : _mostRecentFirst(a, b);
    }

    return ([...notes]..sort(betterFirst)).first;
  }

  Future<OrganiseOutcome> organise(List<SynthesisThought> newThoughts, List<ExistingSession> existing) async {
    final notes = <_Note>[];
    for (final e in existing) {
      if (e.thoughts.isEmpty) continue;
      notes.add(_Note(
        order: notes.length,
        existingId: e.id,
        folder: e.folder,
        currentNote: e.note,
        styleId: e.styleId,
        thoughts: e.thoughts,
      ));
    }
    final created = <_Note>[];
    final failed = <int>[];

    // Time order; thoughts of the same time keep the order they were given in.
    final indexed = [for (var i = 0; i < newThoughts.length; i++) (index: i, thought: newThoughts[i])]
      ..sort((a, b) {
        final byTime = a.thought.time.compareTo(b.thought.time);
        return byTime != 0 ? byTime : a.index.compareTo(b.index);
      });

    for (final entry in indexed) {
      final t = entry.thought;
      final accepted = <_Note>[];
      var answered = true;
      // Every candidate is asked, also after one has answered "same": a thought that begins
      // "And" or "Also" is accepted by whichever note is asked first.
      for (final note in _candidates(notes, t)) {
        final reply = await _call(
          buildSameMatterPrompt(note.texts, t.text, format: profile.chatFormat),
          sameMatterOutputBudget,
          grammar: sameMatterGrammar,
        );
        final verdict = reply == null || reply.hitOutputCap ? null : parseSameMatterReply(reply.text);
        if (verdict == null) {
          _onRejected?.call('group', [t.id], _replyProblem(reply));
          failed.add(t.id);
          answered = false;
          break;
        }
        if (verdict) accepted.add(note);
      }
      if (!answered) continue;

      if (accepted.isEmpty) {
        final note = _Note(order: notes.length, existingId: null, folder: null, currentNote: null, styleId: defaultNoteStyleId, thoughts: [t]);
        note.newThoughts.add(t);
        notes.add(note);
        created.add(note);
      } else {
        (accepted.length == 1 ? accepted.single : _closest(t, accepted)).add(t);
      }
    }

    // The folder of each new note, once all thoughts are placed.
    final dropped = <_Note>{};
    for (var i = 0; i < created.length; i += profile.organiseBatchSize) {
      final end = i + profile.organiseBatchSize < created.length ? i + profile.organiseBatchSize : created.length;
      await _fileBatch(created.sublist(i, end), failed, dropped);
    }

    final touched = [
      for (final n in notes)
        if (n.newThoughts.isNotEmpty && !dropped.contains(n)) n,
    ]..sort((a, b) {
        final byTime = a.newThoughts.first.time.compareTo(b.newThoughts.first.time);
        return byTime != 0 ? byTime : a.order.compareTo(b.order);
      });
    return OrganiseOutcome(
      plans: [
        for (final n in touched)
          SessionPlan(
            existingSessionId: n.existingId,
            folder: n.folder!,
            currentNote: n.currentNote,
            thoughts: List.unmodifiable(n.thoughts),
            newThoughts: List.unmodifiable(n.newThoughts),
            styleId: n.styleId,
          ),
      ],
      failedThoughtIds: failed,
    );
  }

  /// Chooses the folder of the new notes in [batch] with one turn. An invalid reply is retried on
  /// each half; a single note that gets none is dropped and its thoughts fail.
  Future<void> _fileBatch(List<_Note> batch, List<int> failed, Set<_Note> dropped) async {
    final prompt = buildNoteFolderPrompt(
      [for (final n in batch) noteFolderItemText(n.texts)],
      folders: folders,
      format: profile.chatFormat,
    );
    final reply = await _call(prompt, organiseOutputBudget(batch.length, folders),
        grammar: buildOrganiseGrammar(batch.length, folders));
    // The folder NAME of each note (a reply `Work / Atlas` names the folder Atlas).
    final names = reply == null || reply.hitOutputCap ? null : parseOrganiseReply(reply.text, batch.length, folders);
    if (names == null) {
      final ids = [
        for (final n in batch)
          for (final t in n.thoughts) t.id,
      ];
      _onRejected?.call('folder', ids, _replyProblem(reply));
      if (batch.length == 1) {
        failed.addAll(ids);
        dropped.add(batch.single);
        return;
      }
      final mid = (batch.length + 1) ~/ 2;
      await _fileBatch(batch.sublist(0, mid), failed, dropped);
      await _fileBatch(batch.sublist(mid), failed, dropped);
      return;
    }
    for (var i = 0; i < batch.length; i++) {
      batch[i]
        ..folder = names[i]
        ..styleId = folderDefaultStyle(folders, names[i]);
    }
  }
}
