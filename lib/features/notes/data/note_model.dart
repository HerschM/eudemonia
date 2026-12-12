import 'package:isar_community/isar.dart';

part 'note_model.g.dart';

enum ThoughtState {
  enqueued,
  processed,
  failed,
  synthesized,
}

@collection
class Note {
  Id id = Isar.autoIncrement;

  String? originalAudioPath;
  
  late String rawText;
  
  late String correctedText;
  
  DateTime? createdAt;

  int? dailySequenceNumber;

  @Enumerated(EnumType.name)
  ThoughtState state = ThoughtState.processed;

  bool isRead = false;

  /// Why the thought failed: a failed transcription (state `failed`) says so in words; a processed
  /// thought Synthesis could not write holds one of the codes of `thought_synthesis_state.dart`.
  String? failureReason;

  /// Synthesis runs that took this thought: a run counts one when it starts, so a run that dies
  /// still counts, takes it back from a thought it never tried or that capture interrupted, and a
  /// written thought, a retry and a changed text reset it to 0.
  int synthesisAttempts = 0;

  /// Typed in the app instead of spoken: it has no recording (`originalAudioPath` is null) and is
  /// stored as processed. Additive field: thoughts stored before it existed load as false.
  bool isWritten = false;

  Note({
    this.originalAudioPath,
    this.rawText = '',
    this.correctedText = '',
    DateTime? createdAt,
    this.dailySequenceNumber,
    this.state = ThoughtState.processed,
    this.isRead = false,
    this.failureReason,
    this.isWritten = false,
  }) : createdAt = createdAt ?? DateTime.now();
}
