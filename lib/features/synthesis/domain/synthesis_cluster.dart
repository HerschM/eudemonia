import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/session_numbering.dart' show noteLabel;

/// Lightweight representation of an origin raw note within a synthesis cluster.
class SynthesisOriginNote {
  final int id;
  final String formattedSequence;
  final String cleanedText;
  final DateTime timestamp;
  final String? audioPath;

  const SynthesisOriginNote({
    required this.id,
    required this.formattedSequence,
    required this.cleanedText,
    required this.timestamp,
    this.audioPath,
  });

  factory SynthesisOriginNote.fromNote(Note note) {
    final seqNum = note.dailySequenceNumber ?? 1;
    final formattedSeq = '#${seqNum.toString().padLeft(2, '0')}';
    final text = note.correctedText.isNotEmpty ? note.correctedText : note.rawText;
    return SynthesisOriginNote(
      id: note.id,
      formattedSequence: formattedSeq,
      cleanedText: text,
      timestamp: note.createdAt ?? DateTime.now(),
      audioPath: note.originalAudioPath,
    );
  }
}

/// Clustered and synthesized thought session according to UX.md Section 6.
class SynthesisCluster {
  final String clusterId;
  /// The stored label, e.g. "#S-01", numbered per day of [sessionDay]. Never shown: what the user
  /// reads is [label]. The stored form stays `#S-NN` (TASK-163, the user, 2026-12-14).
  final String sequenceNumber;
  final String folder; // Predefined folder e.g. "Ideas", "Work", "Todos", "Journal", "Uncategorized"
  final String synthesizedContent;
  final DateTime sessionStart;
  final DateTime sessionEnd;
  final Duration sessionDuration;
  final List<SynthesisOriginNote> originNotes;
  final bool isExpanded;
  final bool isReprocessing; // True when marked yellow for re-synthesis
  final String appliedStyleId; // An id of [noteStyles], [manualStyleId], [originalWordsStyleId] or [ownWordsStyleId].
  final bool isUnread; // Toggles electric blue unread indicator dot
  final bool isActionExtracted; // True when action extraction pass completed (Green)

  const SynthesisCluster({
    required this.clusterId,
    required this.sequenceNumber,
    required this.folder,
    required this.synthesizedContent,
    required this.sessionStart,
    required this.sessionEnd,
    required this.sessionDuration,
    required this.originNotes,
    this.isExpanded = false,
    this.isReprocessing = false,
    this.appliedStyleId = defaultNoteStyleId,
    this.isUnread = false,
    this.isActionExtracted = true,
  });

  /// The label the user reads: `#N-01` for the stored `#S-01` (see `noteLabel`).
  String get label => noteLabel(sequenceNumber);

  /// The calendar day the session's `#S-NN` number belongs to: the day of [sessionStart].
  /// The number is assigned once; if [sessionStart] later moves to another day the label is kept.
  DateTime get sessionDay => DateTime(sessionStart.year, sessionStart.month, sessionStart.day);

  /// The user edited the note by hand ([manualStyleId]): it is never rewritten automatically.
  bool get isHandEdited => appliedStyleId == manualStyleId;

  /// The note is its thoughts exactly as captured ([originalWordsStyleId]): it never needs the model.
  bool get isOriginalWords => appliedStyleId == originalWordsStyleId;

  /// The model could not write the note, so it is its thoughts exactly as captured under the
  /// model's own title ([ownWordsStyleId], Round 8, answer r8-01). The user did not choose it: it
  /// offers `Write again`, and a thought that joins it is written by the model.
  bool get isOwnWords => appliedStyleId == ownWordsStyleId;

  /// The note is made from its thoughts without the language model, and rebuilt at once whenever
  /// they change ([isOriginalWords] or [isOwnWords], see [noteWithoutModel]).
  bool get needsNoModel => isOriginalWords || isOwnWords;

  SynthesisCluster copyWith({
    String? clusterId,
    String? sequenceNumber,
    String? folder,
    String? synthesizedContent,
    DateTime? sessionStart,
    DateTime? sessionEnd,
    Duration? sessionDuration,
    List<SynthesisOriginNote>? originNotes,
    bool? isExpanded,
    bool? isReprocessing,
    String? appliedStyleId,
    bool? isUnread,
    bool? isActionExtracted,
  }) {
    return SynthesisCluster(
      clusterId: clusterId ?? this.clusterId,
      sequenceNumber: sequenceNumber ?? this.sequenceNumber,
      folder: folder ?? this.folder,
      synthesizedContent: synthesizedContent ?? this.synthesizedContent,
      sessionStart: sessionStart ?? this.sessionStart,
      sessionEnd: sessionEnd ?? this.sessionEnd,
      sessionDuration: sessionDuration ?? this.sessionDuration,
      originNotes: originNotes ?? this.originNotes,
      isExpanded: isExpanded ?? this.isExpanded,
      isReprocessing: isReprocessing ?? this.isReprocessing,
      appliedStyleId: appliedStyleId ?? this.appliedStyleId,
      isUnread: isUnread ?? this.isUnread,
      isActionExtracted: isActionExtracted ?? this.isActionExtracted,
    );
  }
}

