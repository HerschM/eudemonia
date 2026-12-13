/// The one list of messages the app has for the user (Round 8, decision 5): what could not be done
/// and what waits to be looked at. Pure Dart; the texts live in `notice_texts.dart`.
library;

/// What a message is about. The first four are failures (a red dot, a dismiss button); the last is
/// information (the ordinary unread dot, no dismiss).
enum NoticeKind {
  /// Thoughts Synthesis could not write into notes. Derived from the stored thoughts.
  failedThoughts,

  /// Recordings that could not be transcribed. Derived from the transcription queue.
  failedRecordings,

  /// A rewrite of a note ended with the note unchanged. An event, stored.
  rewriteFailed,

  /// A Synthesis run ended as a whole failure. An event, stored (one at most).
  runFailed,

  /// Notes the user has not read yet. Derived from the notes.
  unreadNotes,
}

/// Why a rewrite ended with the note unchanged; the wording differs.
enum RewriteFailureKind {
  /// The user chose another style and it could not be written.
  styleChange,

  /// The note could not be written again in the style it already had (a thought edited, `Write
  /// again`, a folder's default style).
  again,

  /// The note is too long for a short summary.
  tooLong,
}

/// The id of the one stored message about a failed run.
const String runFailedNoticeId = 'run';

/// The id of the stored message about the failed rewrite of the note [clusterId]; one per note.
String rewriteFailedNoticeId(String clusterId) => 'rewrite:$clusterId';

/// One message in the list. Immutable. Which fields are filled depends on [kind]:
/// [thoughtIds] and [count] for the failed thoughts, [count] for failed recordings and unread
/// notes, and the [clusterId], [label], [styleId], [styleLabel] and [rewrite] of a failed rewrite.
class AppNotice {
  final String id;
  final NoticeKind kind;

  /// When the event happened; null for a message that stands for the state of the app (its
  /// thoughts, recordings or notes), which has no moment of its own.
  final DateTime? time;

  /// The user has opened the list since the message appeared. Only failures are ever unseen.
  final bool seen;

  final int count;
  final Set<int> thoughtIds;

  /// The note of a failed rewrite, its stored label (`#S-01`, which `describeNotice` shows as the rows
  /// do, `#N-01`), the style the rewrite was for and that style's label (kept, so a message outlives a
  /// change of the style list).
  final String? clusterId;
  final String? label;
  final String? styleId;
  final String? styleLabel;
  final RewriteFailureKind? rewrite;

  const AppNotice._({
    required this.id,
    required this.kind,
    this.time,
    this.seen = true,
    this.count = 0,
    this.thoughtIds = const {},
    this.clusterId,
    this.label,
    this.styleId,
    this.styleLabel,
    this.rewrite,
  });

  factory AppNotice.failedThoughts(Set<int> ids, {bool seen = false}) => AppNotice._(
        id: 'failedThoughts',
        kind: NoticeKind.failedThoughts,
        seen: seen,
        count: ids.length,
        thoughtIds: Set.unmodifiable(ids),
      );

  factory AppNotice.failedRecordings(int count, {bool seen = false}) =>
      AppNotice._(id: 'failedRecordings', kind: NoticeKind.failedRecordings, seen: seen, count: count);

  factory AppNotice.rewriteFailed({
    required String clusterId,
    required String label,
    required String styleId,
    required String styleLabel,
    required RewriteFailureKind rewrite,
    required DateTime time,
    bool seen = false,
  }) =>
      AppNotice._(
        id: rewriteFailedNoticeId(clusterId),
        kind: NoticeKind.rewriteFailed,
        time: time,
        seen: seen,
        clusterId: clusterId,
        label: label,
        styleId: styleId,
        styleLabel: styleLabel,
        rewrite: rewrite,
      );

  factory AppNotice.runFailed({required DateTime time, bool seen = false}) =>
      AppNotice._(id: runFailedNoticeId, kind: NoticeKind.runFailed, time: time, seen: seen);

  factory AppNotice.unreadNotes(int count) => AppNotice._(id: 'unreadNotes', kind: NoticeKind.unreadNotes, count: count);

  bool get isFailure => kind != NoticeKind.unreadNotes;

  /// An event the app stores, as against a message derived from the state of the app.
  bool get isStored => kind == NoticeKind.rewriteFailed || kind == NoticeKind.runFailed;

  /// Only a failure can be dismissed; information comes and goes with the state.
  bool get canDismiss => isFailure;

  AppNotice markSeen() => seen
      ? this
      : AppNotice._(
          id: id,
          kind: kind,
          time: time,
          seen: true,
          count: count,
          thoughtIds: thoughtIds,
          clusterId: clusterId,
          label: label,
          styleId: styleId,
          styleLabel: styleLabel,
          rewrite: rewrite,
        );

  @override
  bool operator ==(Object other) =>
      other is AppNotice &&
      other.id == id &&
      other.kind == kind &&
      other.time == time &&
      other.seen == seen &&
      other.count == count &&
      other.thoughtIds.length == thoughtIds.length &&
      other.thoughtIds.containsAll(thoughtIds) &&
      other.clusterId == clusterId &&
      other.label == label &&
      other.styleId == styleId &&
      other.styleLabel == styleLabel &&
      other.rewrite == rewrite;

  @override
  int get hashCode =>
      Object.hash(id, kind, time, seen, count, thoughtIds.length, clusterId, label, styleId, styleLabel, rewrite);

  @override
  String toString() => 'AppNotice($id, seen: $seen)';
}
