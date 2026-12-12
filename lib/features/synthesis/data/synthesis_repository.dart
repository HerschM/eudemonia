import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'package:eudaemonia/features/synthesis/data/session_numbering_flag_store.dart';
import 'package:eudaemonia/features/synthesis/data/style_reset_flag_store.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_session_store.dart';
import 'package:eudaemonia/features/synthesis/domain/checklist_ticks.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/session_numbering.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/synthesis/presentation/note_markdown.dart' as markdown;

/// Synthesis sessions, held in memory for the UI and written through to
/// [SynthesisSessionStore] on every change so they survive app restarts.
class SynthesisRepository extends Notifier<List<SynthesisCluster>> {
  final List<SynthesisCluster>? _initialClusters;

  Future<void> _hydration = Future.value();
  Future<void> _writes = Future.value();
  bool _isHydrating = false;

  SynthesisRepository([this._initialClusters]);

  @override
  List<SynthesisCluster> build() {
    final initial = _initialClusters;
    if (initial != null) return initial;
    _hydration = _hydrateFromStore();
    return [];
  }

  /// Completes once stored sessions have been loaded into [state].
  Future<void> get hydrated => _hydration;

  /// Completes once every change made so far has reached the store.
  Future<void> get pendingWrites => _writes;

  Future<void> _hydrateFromStore() async {
    try {
      final store = ref.read(synthesisSessionStoreProvider);
      final stored = await _withStylesApplied(store, await _withDailyNumbers(store, await store.loadAll()));
      if (stored.isEmpty) return;
      final current = stateOrNull ?? const <SynthesisCluster>[];
      final currentIds = current.map((c) => c.clusterId).toSet();
      _isHydrating = true;
      state = [...current, ...stored.where((c) => !currentIds.contains(c.clusterId))];
    } catch (e, stack) {
      ref.read(appLoggerProvider).error('[Synthesis] Failed to load stored sessions', error: e, stackTrace: stack);
    } finally {
      _isHydrating = false;
    }
  }

  /// Once per database: sessions numbered globally before daily numbers are renumbered per day
  /// in order of their start and persisted. A fresh install has nothing to renumber and only
  /// sets the flag. If the flag cannot be read or written the sessions load unchanged.
  Future<List<SynthesisCluster>> _withDailyNumbers(SynthesisSessionStore store, List<SynthesisCluster> stored) async {
    try {
      final flag = ref.read(sessionNumberingFlagStoreProvider);
      if (await flag.isDailyNumbering()) return stored;
      final renumbered = renumberSessionsByDay(stored);
      for (var i = 0; i < stored.length; i++) {
        if (!identical(renumbered[i], stored[i])) await store.put(renumbered[i]);
      }
      await flag.markDailyNumbering();
      if (stored.isNotEmpty) {
        ref.read(appLoggerProvider).info('[Synthesis] Renumbered ${stored.length} stored session(s) per day.');
      }
      return renumbered;
    } catch (e) {
      ref.read(appLoggerProvider).warning('[Synthesis] Could not move sessions to daily numbers: $e');
      return stored;
    }
  }

  /// Once per database: every stored session's style is set to organised, the style its note is
  /// really written in (before styles were applied a chosen style was only stored). The
  /// reprocessing flag is left alone: a flag set by a deleted or edited thought cannot be told
  /// apart from one set by a style tap, and a flagged session is rewritten either way.
  Future<List<SynthesisCluster>> _withStylesApplied(SynthesisSessionStore store, List<SynthesisCluster> stored) async {
    try {
      final flag = ref.read(styleResetFlagStoreProvider);
      if (await flag.isStylesApplied()) return stored;
      final reset = [
        for (final s in stored) s.appliedStyleId == defaultNoteStyleId ? s : s.copyWith(appliedStyleId: defaultNoteStyleId),
      ];
      var changed = 0;
      for (var i = 0; i < stored.length; i++) {
        if (identical(reset[i], stored[i])) continue;
        await store.put(reset[i]);
        changed++;
      }
      await flag.markStylesApplied();
      if (changed > 0) {
        ref.read(appLoggerProvider).info('[Synthesis] Set the style of $changed stored session(s) to organised.');
      }
      return reset;
    } catch (e) {
      ref.read(appLoggerProvider).warning('[Synthesis] Could not reset the stored session styles: $e');
      return stored;
    }
  }

  @override
  set state(List<SynthesisCluster> next) {
    final previous = stateOrNull ?? const <SynthesisCluster>[];
    super.state = next;
    if (!_isHydrating) _writeThrough(previous, next);
  }

  /// Persists the difference between two states, in order.
  void _writeThrough(List<SynthesisCluster> previous, List<SynthesisCluster> next) {
    final store = ref.read(synthesisSessionStoreProvider);
    final logger = ref.read(appLoggerProvider);
    final before = {for (final c in previous) c.clusterId: c};
    final after = {for (final c in next) c.clusterId: c};
    final removed = before.keys.where((id) => !after.containsKey(id)).toList();
    final changed = next.where((c) => !identical(before[c.clusterId], c)).toList();
    if (removed.isEmpty && changed.isEmpty) return;

    _writes = _writes.then((_) async {
      try {
        for (final id in removed) {
          await store.delete(id);
        }
        for (final cluster in changed) {
          await store.put(cluster);
        }
      } catch (e, stack) {
        logger.error('[Synthesis] Failed to persist sessions', error: e, stackTrace: stack);
      }
    });
  }

  int get unreadCount => state.where((c) => c.isUnread).length;

  /// The one place a session gets its identifier and `#S-NN` label: the next number of the
  /// day of [sessionStart] (see [nextSessionNumber]), assigned once and never changed after.
  ({String clusterId, String label}) _allocateSession(DateTime sessionStart) {
    final number = nextSessionNumber(state, sessionStart);
    final day = calendarDayOf(sessionStart);
    final dayKey = '${day.year}${day.month.toString().padLeft(2, '0')}${day.day.toString().padLeft(2, '0')}';
    // The day and number are unique among existing sessions, so the id stays unique even for
    // several sessions created within the same millisecond.
    return (
      clusterId: 'cluster_${DateTime.now().millisecondsSinceEpoch}_${dayKey}_$number',
      label: formatSessionLabel(number),
    );
  }

  SynthesisCluster? sessionById(String clusterId) => state.where((c) => c.clusterId == clusterId).firstOrNull;

  /// The session holding thought [noteId], or null when no session consumed it.
  SynthesisCluster? sessionOfThought(int noteId) {
    for (final cluster in state) {
      if (cluster.originNotes.any((o) => o.id == noteId)) return cluster;
    }
    return null;
  }

  /// Removes deleted thought [noteId] from the session holding it. A session left without
  /// thoughts is removed; otherwise its note is rewritten from the thoughts that remain (see
  /// [_rewrittenFromThoughts]), unless the note was edited by hand (it is never rewritten
  /// automatically). Returns true when a session now waits for a run to rewrite it.
  bool removeThought(int noteId) {
    final cluster = sessionOfThought(noteId);
    if (cluster == null) return false;
    final remaining = cluster.originNotes.where((o) => o.id != noteId).toList();
    if (remaining.isEmpty) {
      state = state.where((c) => c.clusterId != cluster.clusterId).toList();
      return false;
    }
    return _thoughtsChanged(cluster, _spanning(cluster, remaining));
  }

  /// Gives thought [noteId] its edited [text] in the session holding it; its note is then
  /// rewritten as for [removeThought]. Returns true when a session now waits for a run to rewrite it.
  bool updateThoughtText(int noteId, String text) {
    final cluster = sessionOfThought(noteId);
    if (cluster == null) return false;
    final origin = cluster.originNotes.firstWhere((o) => o.id == noteId);
    if (origin.cleanedText == text) return false;
    return _thoughtsChanged(cluster, cluster.copyWith(
      originNotes: [
        for (final o in cluster.originNotes)
          if (o.id == noteId)
            SynthesisOriginNote(
              id: o.id,
              formattedSequence: o.formattedSequence,
              cleanedText: text,
              timestamp: o.timestamp,
              audioPath: o.audioPath,
            )
          else
            o,
      ],
    ));
  }

  /// Stores [updated], the session [cluster] with changed thoughts: a note edited by hand keeps its
  /// text (and any flag it had), any other is rewritten from its thoughts. True when it now waits
  /// for a run.
  bool _thoughtsChanged(SynthesisCluster cluster, SynthesisCluster updated) {
    final next = cluster.isHandEdited ? updated : _rewrittenFromThoughts(updated);
    _replace(next);
    return !cluster.isHandEdited && next.isReprocessing;
  }

  /// The one place a session is flagged so that a run rewrites its note from its thoughts. A note
  /// whose style needs no model (Original words and In your own words, see [noteWithoutModel]) is
  /// rebuilt from them at once instead and not flagged. A session left without thoughts is still
  /// flagged, so the run removes it.
  static SynthesisCluster _rewrittenFromThoughts(SynthesisCluster c) {
    final text = c.originNotes.isEmpty ? null : _withoutModel(c, c.originNotes);
    return text == null ? c.copyWith(isReprocessing: true) : c.copyWith(synthesizedContent: text, isReprocessing: false);
  }

  /// The note of [c] made from [origins] without the model, or null when its style needs the model.
  static String? _withoutModel(SynthesisCluster c, List<SynthesisOriginNote> origins) => noteWithoutModel(
        c.appliedStyleId,
        currentNote: c.synthesizedContent,
        thoughtTexts: [for (final o in _timeSorted(origins)) o.cleanedText],
      );

  /// Replaces the session's note with [text] the user wrote by hand: its style becomes
  /// [manualStyleId], a pending rewrite is dropped and the note is not marked unread.
  void setHandEditedNote(String clusterId, String text) => _update(
      clusterId,
      (c) => c.copyWith(synthesizedContent: text, appliedStyleId: manualStyleId, isReprocessing: false));

  /// Flags a session so the next synthesis run rewrites its note from its thoughts (a note in
  /// Original words is rebuilt at once, see [_rewrittenFromThoughts]).
  void markForRewrite(String clusterId) => _update(clusterId, _rewrittenFromThoughts);

  /// Ends a rewrite that produced no valid note: the session keeps its note and is no longer flagged.
  void clearReprocessing(String clusterId) => _update(clusterId, (c) => c.copyWith(isReprocessing: false));

  /// Puts back the style the note is written in after a restyle failed, without flagging it.
  void restoreStyle(String clusterId, String styleId) =>
      _update(clusterId, (c) => c.appliedStyleId == styleId ? c : c.copyWith(appliedStyleId: styleId));

  /// Ticks or unticks task [taskIndex] of the session's note (see [markdown.setTaskChecked]).
  /// The user's own change: the note is not marked unread and not flagged for a rewrite.
  void setTaskChecked(String clusterId, int taskIndex, bool checked) {
    final cluster = sessionById(clusterId);
    if (cluster == null) return;
    final text = markdown.setTaskChecked(cluster.synthesizedContent, taskIndex, checked);
    if (text != cluster.synthesizedContent) _replace(cluster.copyWith(synthesizedContent: text));
  }

  /// Files every session of folder [from] under [to] (a folder was removed).
  void moveFolderSessions(String from, String to) {
    if (from == to || !state.any((c) => c.folder == from)) return;
    state = [
      for (final cluster in state)
        if (cluster.folder == from) cluster.copyWith(folder: to) else cluster,
    ];
  }

  /// A folder was renamed: its sessions follow it.
  void renameFolder(String from, String to) => moveFolderSessions(from, to);

  void _update(String clusterId, SynthesisCluster Function(SynthesisCluster) change) {
    final cluster = state.where((c) => c.clusterId == clusterId).firstOrNull;
    if (cluster != null) _replace(change(cluster));
  }

  void _replace(SynthesisCluster updated) {
    state = [
      for (final cluster in state)
        if (cluster.clusterId == updated.clusterId) updated else cluster,
    ];
  }

  /// [cluster] with [origins] (time-sorted) and the time span they cover.
  static SynthesisCluster _spanning(SynthesisCluster cluster, List<SynthesisOriginNote> origins) {
    final sorted = _timeSorted(origins);
    return cluster.copyWith(
      originNotes: sorted,
      sessionStart: sorted.first.timestamp,
      sessionEnd: sorted.last.timestamp,
      sessionDuration: sorted.last.timestamp.difference(sorted.first.timestamp),
    );
  }

  void markClusterAsRead(String clusterId) {
    state = [
      for (final cluster in state)
        if (cluster.clusterId == clusterId)
          cluster.copyWith(isUnread: false)
        else
          cluster,
    ];
  }

  void toggleExpand(String clusterId) {
    state = [
      for (final cluster in state)
        if (cluster.clusterId == clusterId)
          cluster.copyWith(
            isExpanded: !cluster.isExpanded,
            isUnread: false,
          )
        else
          cluster,
    ];
  }

  /// Files the session under [newFolder] and nothing else; restyling it to the folder's default
  /// is `SessionActions.moveToFolder`'s job.
  void reassignFolder(String clusterId, String newFolder) {
    state = [
      for (final cluster in state)
        if (cluster.clusterId == clusterId)
          cluster.copyWith(folder: newFolder)
        else
          cluster,
    ];
  }

  /// Stores the chosen style and flags the session so its note is rewritten in it; a style that
  /// needs no model (Original words) is applied at once and not flagged. Starting the rewrite is
  /// `SessionActions.applyStyle`'s job. The note is not marked unread.
  void applyStyle(String clusterId, String stylePresetId) =>
      _update(clusterId, (c) => _rewrittenFromThoughts(c.copyWith(appliedStyleId: stylePresetId)));

  /// Merges the source session into the target and removes the source. The merge is finished at
  /// once (Round 6, decision 10): the source's text goes under the target's, its title kept as a
  /// heading ([appendMergedNote]), and the target keeps its style, its read state and any flag it
  /// already had; no rewrite is flagged. A target whose style needs no model (Original words) is
  /// rebuilt from all its thoughts instead.
  void mergeClusters(String sourceClusterId, String targetClusterId) {
    final sourceCluster =
        state.where((c) => c.clusterId == sourceClusterId).firstOrNull;
    if (sourceCluster == null) return;

    final targetCluster =
        state.where((c) => c.clusterId == targetClusterId).firstOrNull;
    if (targetCluster == null) return;

    final mergedOriginNotes = [
      ...targetCluster.originNotes,
      ...sourceCluster.originNotes,
    ];

    final updatedTarget = _spanning(targetCluster, mergedOriginNotes).copyWith(
      synthesizedContent: _withoutModel(targetCluster, mergedOriginNotes) ??
          appendMergedNote(targetCluster.synthesizedContent, sourceCluster.synthesizedContent),
    );

    state = [
      for (final cluster in state)
        if (cluster.clusterId == targetClusterId)
          updatedTarget
        else if (cluster.clusterId != sourceClusterId)
          cluster,
    ];
  }

  void ejectRawNoteToTarget(
      String sourceClusterId, String targetClusterId, int rawNoteId) {
    final sourceCluster =
        state.where((c) => c.clusterId == sourceClusterId).firstOrNull;
    if (sourceCluster == null) return;

    final noteToMove =
        sourceCluster.originNotes.where((n) => n.id == rawNoteId).firstOrNull;
    if (noteToMove == null) return;

    final updatedSourceNotes =
        sourceCluster.originNotes.where((n) => n.id != rawNoteId).toList();
    final updatedSource = _rewrittenFromThoughts(sourceCluster.copyWith(originNotes: updatedSourceNotes));

    state = [
      for (final cluster in state)
        if (cluster.clusterId == sourceClusterId)
          updatedSource
        else if (cluster.clusterId == targetClusterId)
          _rewrittenFromThoughts(cluster.copyWith(originNotes: [...cluster.originNotes, noteToMove]))
        else
          cluster,
    ];
  }

  /// Moves thought [rawNoteId] out into a session of its own in the same folder. Its note is
  /// written by the next run in [styleId] (the folder's default style, chosen by
  /// `SessionActions.moveThoughtOut`); until then it shows the thought's text. A style that needs
  /// no model (Original words) makes it at once, without a title, and it is not flagged. The
  /// session it left is flagged so its note is rewritten without it.
  void ejectRawNoteToIndependent(String sourceClusterId, int rawNoteId, {String styleId = defaultNoteStyleId}) {
    final sourceCluster =
        state.where((c) => c.clusterId == sourceClusterId).firstOrNull;
    if (sourceCluster == null) return;

    final noteToMove =
        sourceCluster.originNotes.where((n) => n.id == rawNoteId).firstOrNull;
    if (noteToMove == null) return;

    final updatedSourceNotes =
        sourceCluster.originNotes.where((n) => n.id != rawNoteId).toList();
    final updatedSource = _rewrittenFromThoughts(sourceCluster.copyWith(originNotes: updatedSourceNotes));

    final direct = noteWithoutModel(styleId, currentNote: '', thoughtTexts: [noteToMove.cleanedText]);
    final allocated = _allocateSession(noteToMove.timestamp);
    final newCluster = SynthesisCluster(
      clusterId: allocated.clusterId,
      sequenceNumber: allocated.label,
      folder: sourceCluster.folder,
      synthesizedContent: direct ?? noteToMove.cleanedText,
      sessionStart: noteToMove.timestamp,
      sessionEnd: noteToMove.timestamp.add(const Duration(minutes: 5)),
      sessionDuration: const Duration(minutes: 5),
      originNotes: [noteToMove],
      isExpanded: false,
      isReprocessing: direct == null,
      appliedStyleId: styleId,
      isUnread: true,
      isActionExtracted: true,
    );

    state = [
      newCluster,
      for (final cluster in state)
        if (cluster.clusterId == sourceClusterId) updatedSource else cluster,
    ];
  }

  /// Removes a session and returns its thoughts to `processed` so they can be
  /// clustered again.
  Future<void> deleteCluster(String clusterId) async {
    final cluster = state.where((c) => c.clusterId == clusterId).firstOrNull;
    if (cluster == null) return;
    state = state.where((c) => c.clusterId != clusterId).toList();

    final notesRepo = ref.read(notesRepositoryProvider);
    for (final origin in cluster.originNotes) {
      final note = await notesRepo.getNoteById(origin.id);
      if (note == null || note.state != ThoughtState.synthesized) continue;
      note.state = ThoughtState.processed;
      await notesRepo.saveNote(note);
    }
  }

  /// Adds a session whose note the write turn produced in [styleId]. Called by the synthesis
  /// runner only after both the organise and the write turn succeeded.
  SynthesisCluster createSession({
    required String folder,
    required String note,
    required List<SynthesisOriginNote> origins,
    String styleId = defaultNoteStyleId,
  }) {
    final sorted = _timeSorted(origins);
    final allocated = _allocateSession(sorted.first.timestamp);
    final cluster = SynthesisCluster(
      clusterId: allocated.clusterId,
      sequenceNumber: allocated.label,
      folder: folder,
      synthesizedContent: note,
      sessionStart: sorted.first.timestamp,
      sessionEnd: sorted.last.timestamp,
      sessionDuration: sorted.last.timestamp.difference(sorted.first.timestamp),
      originNotes: sorted,
      isExpanded: false,
      isReprocessing: false,
      appliedStyleId: styleId,
      isUnread: true,
      isActionExtracted: true,
    );
    state = [cluster, ...state];
    return cluster;
  }

  /// Replaces a session's note with a newly written one, adding [addedOrigins], and clears
  /// the reprocessing flag. [styleId], when given, is the style the note is now written in (a note
  /// in [ownWordsStyleId] that the model has written takes its folder's default style).
  ///
  /// The boxes the user ticked are stored in the note's text (FR11.17), so a note the model wrote
  /// anew would lose them. With [ticks] other than [TickCarry.none] they are carried from the text
  /// the session has at this moment (a box ticked while the model was writing counts) to [note]
  /// (see [carryTicksOnRewrite]). A note without ticks is stored exactly as given.
  void updateSession(
    String clusterId, {
    required String note,
    List<SynthesisOriginNote> addedOrigins = const [],
    TickCarry ticks = TickCarry.none,
    String? styleId,
  }) {
    state = [
      for (final cluster in state)
        if (cluster.clusterId == clusterId) _rewritten(cluster, note, addedOrigins, ticks, styleId) else cluster,
    ];
  }

  SynthesisCluster _rewritten(
      SynthesisCluster cluster, String note, List<SynthesisOriginNote> added, TickCarry ticks, String? styleId) {
    final origins = [...cluster.originNotes, ...added];
    final text = ticks == TickCarry.none
        ? note
        : carryTicksOnRewrite(cluster.synthesizedContent, note, keepUnmatched: ticks == TickCarry.keepUnmatched);
    final updated = cluster.copyWith(synthesizedContent: text, isUnread: true, isReprocessing: false, appliedStyleId: styleId);
    return origins.isEmpty ? updated : _spanning(updated, origins);
  }

  /// Drops a session left without thoughts (e.g. after its last thought was ejected).
  void removeEmptySession(String clusterId) {
    state = [
      for (final cluster in state)
        if (cluster.clusterId != clusterId || cluster.originNotes.isNotEmpty) cluster,
    ];
  }

  static List<SynthesisOriginNote> _timeSorted(List<SynthesisOriginNote> origins) =>
      List.of(origins)..sort((a, b) => a.timestamp.compareTo(b.timestamp));
}

final synthesisRepositoryProvider =
    NotifierProvider<SynthesisRepository, List<SynthesisCluster>>(() {
  return SynthesisRepository();
});

/// How many thoughts wait for Synthesis (the chip, the status sheet, Settings and the Synthesis
/// banner). A thought Synthesis could not write is not waiting (Round 8, decision 2: "the failed
/// thoughts should not always keep showing '1 thought pending synthesis'"); see
/// `failedSynthesisThoughtsCountProvider` for those.
final rawNotesReadyToClusterCountProvider = FutureProvider<int>((ref) async {
  ref.watch(notesRevisionProvider);
  final notes = await ref.watch(notesRepositoryProvider).getAllNotes();
  return notes.where(isWaitingForSynthesis).length;
});
