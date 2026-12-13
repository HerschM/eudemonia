import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/notices/application/notice_log.dart';
import 'package:eudaemonia/features/notices/domain/app_notice.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';

/// A restyle that could not be written: the note of [clusterId] is unchanged.
class RestyleNotice {
  final String clusterId;
  final String message;

  const RestyleNotice({required this.clusterId, required this.message});
}

/// The latest restyle notice for the Synthesis screen to show; it clears it once shown.
class RestyleNoticeNotifier extends Notifier<RestyleNotice?> {
  @override
  RestyleNotice? build() => null;

  void publish(RestyleNotice notice) => state = notice;

  void clear() => state = null;
}

final restyleNoticeProvider = NotifierProvider<RestyleNoticeNotifier, RestyleNotice?>(RestyleNoticeNotifier.new);

/// How a hand edit of a note ended ([SessionActions.editNoteText]).
enum NoteTextEdit {
  saved,

  /// The text was empty or only whitespace: nothing changed.
  empty,

  /// The session no longer exists: nothing changed.
  notFound;

  bool get accepted => this == NoteTextEdit.saved;
}

/// What the user does to a whole session in Synthesis that decides how its note is written:
/// choosing its style (also writing it again in the same one, or Original words, which needs no
/// model; `Write again` of a note in its own words asks for its folder's default style the same way,
/// and a failure puts In your own words back), moving it to a folder (which writes it in the
/// folder's default style), moving one of its thoughts out into a note of its own (written in the
/// folder's default style), editing it by hand (after which it is never rewritten automatically) and
/// stopping its rewrite.
///
/// The previous style is remembered only in memory, so nothing new is persisted: after a restart
/// a pending restyle that fails falls back to organised.
///
/// Every rewrite that ends with the note unchanged is also told to the list of messages
/// ([rewriteFailed], Round 8, decision 5), also when it has no [RestyleNotice]; a note written, or
/// replaced by the user's own text, takes its message away ([rewritten]).
class SessionActions {
  final SynthesisRepository _sessions;

  /// Starts a synthesis run. Not awaited: a busy, preempted or model-less run leaves the flag,
  /// and `SynthesisTriggerController` starts the next run for it.
  final Future<SynthesisRunResult> Function() _startRun;
  final void Function(RestyleNotice notice) _notify;

  /// The user's folders, for their default styles.
  final Future<List<FolderDefinition>> Function() _folders;

  /// Tells the runner that the rewrite of a session was stopped (`SynthesisRunner.stopRewrite`).
  final Future<void> Function(String clusterId) _stopRun;

  /// A rewrite ended with the note unchanged: the message for the list of messages.
  final void Function(AppNotice failure) _rewriteFailed;

  /// The note of this session was written or replaced by the user's text: no message about it is true.
  final void Function(String clusterId) _rewritten;
  final DateTime Function() _now;

  /// Restyles not yet written: the style the note is still written in and the one asked for.
  final Map<String, ({String previous, String requested})> _pending = {};

  /// The style each session's note was last written in during this launch.
  final Map<String, String> _written = {};

  SessionActions({
    required this._sessions,
    required this._startRun,
    required this._notify,
    this._folders = _defaultFolderList,
    this._stopRun = _noRun,
    this._rewriteFailed = _ignoreFailure,
    this._rewritten = _ignoreWritten,
    this._now = DateTime.now,
  });

  static Future<List<FolderDefinition>> _defaultFolderList() async => defaultFolders;

  static Future<void> _noRun(String clusterId) async {}

  static void _ignoreFailure(AppNotice failure) {}

  static void _ignoreWritten(String clusterId) {}

  /// Flags the session to be rewritten in [styleId] and starts a run without waiting for it; the
  /// style already applied writes it again from its thoughts. A note edited by hand is
  /// regenerated from its thoughts like any other. Original words needs no model: the note is
  /// rebuilt at once, nothing is flagged or run, and a rewrite of it in progress is stopped.
  Future<void> applyStyle(String clusterId, String styleId) async {
    await _sessions.hydrated;
    final session = _sessions.sessionById(clusterId);
    if (session == null) return;
    _restyle(session.clusterId, session.appliedStyleId, styleId);
  }

  /// Files the session under [folderName]. Unless its note was edited by hand or is made without the
  /// model (Original words, In your own words), a note whose style differs from the folder's default
  /// style is then rewritten in it, as [applyStyle] does; a default of Original words is applied at
  /// once, without the model. A folder that is not in the list restyles nothing. A move never asks the
  /// model to write again a note it could not write (`Write again` does, when the user asks).
  Future<void> moveToFolder(String clusterId, String folderName) async {
    await _sessions.hydrated;
    final folders = await _folders();
    final session = _sessions.sessionById(clusterId);
    if (session == null) return;
    _sessions.reassignFolder(clusterId, folderName);
    // A note edited by hand or in Original words keeps the form the user chose for it; one in its own
    // words keeps the words that were all the model left (Round 8, answer r8-01).
    if (session.isHandEdited || session.needsNoModel || !folders.any((f) => f.name == folderName)) return;
    final styleId = folderDefaultStyle(folders, folderName);
    if (styleId != session.appliedStyleId) _restyle(clusterId, session.appliedStyleId, styleId);
  }

  /// Moves thought [noteId] out of the session into a note of its own, filed in the same folder
  /// and written in that folder's default style (organised for a folder that is not in the
  /// list). Both notes are flagged, except a new note in Original words, which is made at once,
  /// and a run is started without waiting for it.
  Future<void> moveThoughtOut(String clusterId, int noteId) async {
    await _sessions.hydrated;
    final folders = await _folders();
    final session = _sessions.sessionById(clusterId);
    if (session == null || !session.originNotes.any((o) => o.id == noteId)) return;
    _sessions.ejectRawNoteToIndependent(clusterId, noteId, styleId: folderDefaultStyle(folders, session.folder));
    unawaited(_startRun());
  }

  /// Replaces the note with [text] the user wrote, kept exactly except for trailing whitespace.
  /// The note is then edited by hand ([manualStyleId]): never rewritten automatically, not marked
  /// unread, and no run is started. A text that is empty or only whitespace changes nothing.
  Future<NoteTextEdit> editNoteText(String clusterId, String text) async {
    await _sessions.hydrated;
    final kept = text.trimRight();
    if (kept.trim().isEmpty) return NoteTextEdit.empty;
    if (_sessions.sessionById(clusterId) == null) return NoteTextEdit.notFound;
    // A restyle not yet written is dropped: the user's text replaces it.
    _pending.remove(clusterId);
    _sessions.setHandEditedNote(clusterId, kept);
    _rewritten(clusterId);
    return NoteTextEdit.saved;
  }

  /// Stops the rewrite the session waits for or is in: its flag is cleared, the style its note is
  /// still written in is put back when a restyle was pending (as after a failed restyle, without
  /// a notice), and the runner drops the rewrite if it is writing it now. The note stays exactly
  /// as it was, and nothing resumes later. A session that is not flagged changes nothing.
  Future<void> stopRewrite(String clusterId) async {
    await _sessions.hydrated;
    final session = _sessions.sessionById(clusterId);
    if (session == null || !session.isReprocessing) return;
    _sessions.clearReprocessing(clusterId);
    _restorePrevious(clusterId, session.appliedStyleId);
    await _stopRun(clusterId);
  }

  void _restyle(String clusterId, String current, String styleId) {
    // A second choice before the first was written: the note is still in the earlier style.
    final previous = _pending[clusterId]?.previous ?? current;
    final wasFlagged = _sessions.sessionById(clusterId)?.isReprocessing ?? false;
    _sessions.applyStyle(clusterId, styleId);
    if (!(_sessions.sessionById(clusterId)?.isReprocessing ?? false)) {
      // Written at once without the model (Original words): there is nothing to wait for.
      _pending.remove(clusterId);
      _rewritten(clusterId);
      if (wasFlagged) unawaited(_stopRun(clusterId));
      return;
    }
    _pending[clusterId] = (previous: previous, requested: styleId);
    unawaited(_startRun());
  }

  /// Puts back the style the note of [clusterId] is still written in when [styleId] was a restyle
  /// not yet written. True when it did.
  bool _restorePrevious(String clusterId, String styleId) {
    final pending = _pending[clusterId];
    if (pending != null && pending.requested != styleId) return false;
    // A rewrite after a thought change of a note already written in this style: nothing to undo.
    if (pending == null && (_written[clusterId] == styleId || styleId == defaultNoteStyleId)) return false;
    _pending.remove(clusterId);
    _sessions.restoreStyle(clusterId, pending?.previous ?? defaultNoteStyleId);
    return true;
  }

  /// Called by the runner (see [RewriteFinished]). A failed restyle puts the previous style back
  /// and publishes a notice; the runner has already kept the note and cleared the flag. Whatever
  /// the notice, a rewrite that failed is a message in the list of messages, and one that was
  /// written takes the message about its note away.
  void rewriteFinished(String clusterId, String styleId, String? failure) {
    final pending = _pending[clusterId];
    if (failure == null) {
      _written[clusterId] = styleId;
      if (pending?.requested == styleId) _pending.remove(clusterId);
      _rewritten(clusterId);
      return;
    }
    // A style the user chose is told as such; a note written again in the style it had is not.
    final styleChange = pending != null && pending.requested == styleId && pending.previous != styleId;
    final restored = _restorePrevious(clusterId, styleId);
    final session = _sessions.sessionById(clusterId);
    if (session != null) {
      _rewriteFailed(AppNotice.rewriteFailed(
        clusterId: clusterId,
        // The stored form, like everything kept: `describeNotice` shows it as the user reads it.
        label: session.sequenceNumber,
        styleId: styleId,
        styleLabel: noteStyleLabel(styleId),
        rewrite: failure == tooLongForShortSummary
            ? RewriteFailureKind.tooLong
            : styleChange
                ? RewriteFailureKind.styleChange
                : RewriteFailureKind.again,
        time: _now(),
      ));
    }
    if (!restored) return;
    _notify(RestyleNotice(
      clusterId: clusterId,
      message: failure == tooLongForShortSummary
          ? 'This note is too long for a short summary. It is unchanged.'
          : 'Could not rewrite this note as "${noteStyleLabel(styleId)}". It is unchanged.',
    ));
  }
}

final Provider<SessionActions> sessionActionsProvider = Provider<SessionActions>((ref) {
  return SessionActions(
    sessions: ref.watch(synthesisRepositoryProvider.notifier),
    // Read only when a style is chosen, so Synthesis does not build the runner up front.
    startRun: () => ref.read(synthesisRunnerProvider).run(manual: true),
    notify: (notice) => ref.read(restyleNoticeProvider.notifier).publish(notice),
    stopRun: (clusterId) => ref.read(synthesisRunnerProvider).stopRewrite(clusterId),
    rewriteFailed: (failure) => ref.read(noticeLogProvider.notifier).add(failure),
    rewritten: (clusterId) => ref.read(noticeLogProvider.notifier).resolveRewrite(clusterId),
    folders: () async {
      await ref.read(foldersProvider.notifier).loaded;
      return ref.read(foldersProvider);
    },
  );
});
