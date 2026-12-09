/// Per-model settings for the synthesis turns. Pure Dart.
library;

/// Chat template a model expects around the system and user text.
/// [chatmlNoThink] is ChatML with an empty think block opening the answer, which switches off
/// the reasoning phase of Qwen3 models.
enum ChatFormat { chatml, chatmlNoThink, llama3 }

/// How the write turn shapes a note.
enum NoteStyle {
  cleanUp,
  structured,

  /// The organised note as a checklist: the model writes a title and plain points, without
  /// headings, and the code arranges them into an opening line, points, and the things to do as
  /// boxes under `**To do**` (`checklist_arrange.dart`). A piece with a long thought (at least
  /// `longThoughtWords` words) or a part of a split thought is written as paragraphs instead and
  /// left as written. Chosen per profile; both Qwen3 profiles use it (TASK-140, user decisions
  /// 2026-12-07 `b-shape` and 2026-12-09).
  checklist,
}

class SynthesisModelProfile {
  final String modelFileName;
  final ChatFormat chatFormat;
  final NoteStyle noteStyle;

  /// Max thoughts per organise turn.
  final int organiseBatchSize;

  /// Max input words per write turn.
  final int writeWordLimit;

  /// A reply with fewer words than this fraction of the input is invalid.
  final double minOutputRatio;

  /// A reply with more words than this fraction of the input (+30 words) is invalid.
  final double maxOutputRatio;

  /// When on, a note holds one subject: each new thought is judged against every note it may
  /// join and joins the one that is about the same matter (see `IMPLEMENTATION.md` 4.E). Off, one
  /// note per folder and time window. For a large model only: the Qwen3 4B turns it on, the small
  /// model keeps the grouping by folder and time (user decisions 2026-12-04, 2026-12-07 `c-small`
  /// and 2026-12-09).
  final bool subjectNotes;

  /// With [subjectNotes]: the most recently touched notes a thought may join that it is always
  /// judged against.
  final int recentSubjectCandidates;

  /// With [subjectNotes]: at most this many further notes, older than those, are judged too when
  /// they share a distinctive word with the thought (the most shared words first).
  final int sharedWordSubjectCandidates;

  const SynthesisModelProfile({
    required this.modelFileName,
    required this.chatFormat,
    required this.noteStyle,
    required this.organiseBatchSize,
    required this.writeWordLimit,
    required this.minOutputRatio,
    required this.maxOutputRatio,
    this.subjectNotes = false,
    this.recentSubjectCandidates = 4,
    this.sharedWordSubjectCandidates = 3,
  });

  /// This profile with [subjectNotes] set to [on]; everything else is unchanged.
  SynthesisModelProfile withSubjectNotes(bool on) => SynthesisModelProfile(
        modelFileName: modelFileName,
        chatFormat: chatFormat,
        noteStyle: noteStyle,
        organiseBatchSize: organiseBatchSize,
        writeWordLimit: writeWordLimit,
        minOutputRatio: minOutputRatio,
        maxOutputRatio: maxOutputRatio,
        subjectNotes: on,
        recentSubjectCandidates: recentSubjectCandidates,
        sharedWordSubjectCandidates: sharedWordSubjectCandidates,
      );

  /// This profile with [noteStyle] set to [style]; everything else is unchanged.
  SynthesisModelProfile withNoteStyle(NoteStyle style) => SynthesisModelProfile(
        modelFileName: modelFileName,
        chatFormat: chatFormat,
        noteStyle: style,
        organiseBatchSize: organiseBatchSize,
        writeWordLimit: writeWordLimit,
        minOutputRatio: minOutputRatio,
        maxOutputRatio: maxOutputRatio,
        subjectNotes: subjectNotes,
        recentSubjectCandidates: recentSubjectCandidates,
        sharedWordSubjectCandidates: sharedWordSubjectCandidates,
      );

  static const qwen25_1_5b = SynthesisModelProfile(
    modelFileName: 'qwen2.5-1.5b.gguf',
    chatFormat: ChatFormat.chatml,
    noteStyle: NoteStyle.cleanUp,
    organiseBatchSize: 5,
    writeWordLimit: 700,
    minOutputRatio: 0.5,
    maxOutputRatio: 1.3,
  );

  /// Qwen3-4B Q4_K_M. With the structured prompt its notes are 0.7-1.6 of the spoken words
  /// (2026-11-22 lab run on the user's sessions); a telegraphic note that loses details is
  /// below 0.35. The write limit keeps one turn inside the generation timeout on a hot phone.
  /// It writes the checklist form and gives each subject its own note, even inside one folder and
  /// time window (user decisions 2026-12-04, 2026-12-07 `b-shape` and 2026-12-09, after the second
  /// review of 40 sessions).
  static const qwen3_4b = SynthesisModelProfile(
    modelFileName: 'qwen3-4b.gguf',
    chatFormat: ChatFormat.chatmlNoThink,
    noteStyle: NoteStyle.checklist,
    organiseBatchSize: 5,
    writeWordLimit: 500,
    minOutputRatio: 0.4,
    maxOutputRatio: 1.3,
    subjectNotes: true,
  );

  /// Qwen3-1.7B Q4_K_M: the smaller language model on offer. Same chat format as the 4B and the
  /// same checklist form; the write limit is lower because a smaller model loses track of a long
  /// input sooner. It keeps one note per folder and time window: the filing of each subject into
  /// its own note is left to the 4B (user decisions 2026-12-07 `c-small` and 2026-12-09; its model
  /// description says so). Not yet measured on the sessions the 4B was validated on (TASK-065).
  static const qwen3_1_7b = SynthesisModelProfile(
    modelFileName: 'qwen3-1.7b.gguf',
    chatFormat: ChatFormat.chatmlNoThink,
    noteStyle: NoteStyle.checklist,
    organiseBatchSize: 5,
    writeWordLimit: 400,
    minOutputRatio: 0.4,
    maxOutputRatio: 1.3,
    subjectNotes: false,
  );
}
