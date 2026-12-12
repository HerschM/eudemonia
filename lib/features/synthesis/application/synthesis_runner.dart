import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_service.dart';
import 'package:eudaemonia/features/ai_processing/cpu_wake_lock.dart';
import 'package:eudaemonia/features/ai_processing/llm_service.dart';
import 'package:eudaemonia/features/ai_processing/model_lifecycle_manager.dart';
import 'package:eudaemonia/features/ai_processing/model_residency_arbiter.dart';
import 'package:eudaemonia/features/capture/capture_controller.dart';
import 'package:eudaemonia/features/models/application/model_library_controller.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/application/session_actions.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/domain/checklist_ticks.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_engine.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';

/// [noModel]: no language model is downloaded and chosen, so nothing was started.
enum SynthesisRunResult { completed, nothingToDo, busy, preempted, failed, noModel }

/// Reports how the rewrite of a flagged session ended: [failure] is null when its note was
/// written in [styleId], otherwise why it was not (the note was kept and the flag cleared).
typedef RewriteFinished = void Function(String clusterId, String styleId, String? failure);

/// The failure reported when the model gave no valid note.
const String noValidReply = 'no valid reply';

/// Automatic runs give up on a thought after this many runs failed to file or write it.
const int maxAutomaticSynthesisAttempts = 3;

/// True when [note] waits in Capture for synthesis (see [isWaitingForSynthesis]) and has been
/// taken by fewer than [maxAttempts] runs. A thought Synthesis could not write is marked failed
/// (see [isSynthesisFailed]) and is taken by no run, manual or automatic, until it is retried, so
/// [manual] no longer changes the answer (Round 8, decision 2; it was "a manual run retries thoughts
/// that failed [maxAttempts] times").
bool isSynthesisCandidate(Note note, {required bool manual, int maxAttempts = maxAutomaticSynthesisAttempts}) =>
    isWaitingForSynthesis(note) && note.synthesisAttempts < maxAttempts;

/// Runs one synthesis pass: organise new thoughts into the user's folders, write each touched
/// session and commit it (a new one in its folder's default style), then rewrite sessions flagged
/// for reprocessing (a rewrite without a valid reply keeps the note and clears the flag). A note
/// edited by hand is never rewritten: its new thoughts are appended to it, and a flag on it is
/// cleared. Capture always has priority: a run never starts while capture is active, and when the
/// speech model is asked for (a recording is never held up; only its transcription waits) the
/// run stops. A run still preparing, loading or organising stops at once. A run in a write or
/// rewrite turn lets that turn finish and commits its session, so the work is not thrown away,
/// then stops before the next turn; the turn's own generation limits bound the wait. Either way
/// the language model is unloaded and released before speech is acquired, so the two models
/// are never resident together (decision 2026-11-27).
///
/// Every thought of a run is counted as one attempt when the run starts, so a run that dies
/// mid-way (process killed) still counts; a thought that gets synthesized has its count reset,
/// and a run preempted by capture takes the count back from the thoughts it did not write.
///
/// A thought Synthesis could not write is a stored state (Round 8, decision 2): one the model's
/// reply could not file or write is marked [synthesisFailureReply] at the end of the run that
/// failed it, from its first failure; one that was taken by [maxAutomaticAttempts] runs that
/// died or failed is marked [synthesisFailureStopped]. A failed thought stays in Capture, is
/// taken by no later run and is no longer counted as waiting, until `SynthesisRetry` clears it or
/// its text changes.
///
/// The user may stop the rewrite of a flagged session ([stopRewrite]); only that interrupts a
/// write turn. The note stays as it was and the run goes on with its other work.
class SynthesisRunner {
  /// How long the CPU is kept awake per hold; renewed before the model load and every model
  /// call, so it only has to outlast one turn including its stop timeout.
  static const Duration wakeLockWindow = Duration(minutes: 10);

  final NotesRepository _notes;
  final SynthesisRepository _sessions;
  final List<SynthesisCluster> Function() _readSessions;
  final LLMService _llm;
  final ModelLifecycleManager _lifecycle;
  final ModelResidencyArbiter _arbiter;
  final bool Function() _isCaptureActive;
  final Future<String?> Function() _modelsDir;
  final SynthesisModelProfile? Function() _profile;
  final Future<List<FolderDefinition>> Function() _folders;
  final AppLogger? _logger;
  final CpuWakeLock? _wakeLock;
  final void Function(bool running)? _onRunningChanged;

  /// Told every time a session's note is written in its style (also when new thoughts join it)
  /// and every time a flagged session's rewrite fails, so a restyle can be confirmed or undone.
  final RewriteFinished? _onRewriteFinished;

  /// Told how every run ended, once [isRunning] is false again; not told of a run refused as
  /// [SynthesisRunResult.busy] because another was in progress (that one reports its own end).
  final void Function(SynthesisRunResult result)? _onRunEnded;
  final int maxAutomaticAttempts;

  bool _running = false;
  bool _preempted = false;
  Future<void>? _loading;

  /// True while a write or rewrite turn is generating: a preemption then waits for the turn.
  bool _writing = false;

  /// The session whose rewrite is being written now, and whether the user stopped it.
  String? _rewritingId;
  bool _rewriteStopped = false;

  /// Completes once a run holding the language model has unloaded and released it.
  Completer<void>? _released;

  SynthesisRunner({
    required this._notes,
    required this._sessions,
    required this._readSessions,
    required this._llm,
    required this._lifecycle,
    required this._arbiter,
    required this._isCaptureActive,
    required this._modelsDir,
    required this._profile,
    this._folders = _defaultFolderList,
    this._logger,
    this._wakeLock,
    this._onRunningChanged,
    this._onRewriteFinished,
    this._onRunEnded,
    this.maxAutomaticAttempts = maxAutomaticSynthesisAttempts,
  });

  bool get isRunning => _running;

  static Future<List<FolderDefinition>> _defaultFolderList() async => defaultFolders;

  /// Never throws. A manual and an automatic run take the same thoughts (see [isSynthesisCandidate]).
  Future<SynthesisRunResult> run({required bool manual}) async {
    if (_running) return SynthesisRunResult.busy;
    _running = true;
    var result = SynthesisRunResult.failed;
    try {
      return result = await _run(manual);
    } catch (e, stack) {
      _logger?.error('[Synthesis] Run could not start', error: e, stackTrace: stack);
      return result = SynthesisRunResult.failed;
    } finally {
      _running = false;
      _onRunEnded?.call(result);
    }
  }

  Future<SynthesisRunResult> _run(bool manual) async {
    // Resolved once: a model chosen or deleted mid-run does not change the run in progress.
    final profile = _profile();
    // Checked before anything is evicted, loaded or counted as an attempt (FR16.5).
    if (profile == null) return SynthesisRunResult.noModel;
    await _sessions.hydrated;
    // Also resolved once: folders edited mid-run apply from the next run.
    final folders = await _folders();
    // Before deciding there is work: a flag on a note edited by hand never needs the model.
    _clearHandEditedFlags();
    final stored = await _notes.getAllNotes();
    // Left at the limit by runs that died or failed: marked now, before there is any work to look for.
    await _markStoppedAtLimit(stored);
    final candidates = stored
        .where((n) => isSynthesisCandidate(n, manual: manual, maxAttempts: maxAutomaticAttempts))
        .toList();
    final hasFlagged = _readSessions().any((s) => s.isReprocessing);
    if (candidates.isEmpty && !hasFlagged) return SynthesisRunResult.nothingToDo;

    if (_isCaptureActive() || _lifecycle.isBusy) return SynthesisRunResult.busy;
    if (!await _lifecycle.evictModels(reason: 'Synthesis run')) return SynthesisRunResult.busy;
    // Capture may have started while the speech model was being evicted.
    if (_isCaptureActive()) return SynthesisRunResult.busy;
    _preempted = false;
    if (!_arbiter.tryAcquireLanguage(onPreempt: _preempt)) return SynthesisRunResult.busy;
    final released = _released = Completer<void>();

    _onRunningChanged?.call(true);
    final watch = Stopwatch()..start();
    final flagged = [for (final s in _readSessions()) if (s.isReprocessing) s];
    _logger?.info('[Synthesis] Run started (${manual ? 'manual' : 'automatic'}): model ${profile.modelFileName}, '
        '${candidates.length} thought(s) waiting, ${flagged.length} session(s) to rewrite'
        '${flagged.isEmpty ? '' : ' (styles ${flagged.map((s) => '${s.sequenceNumber} ${s.appliedStyleId}').join(', ')})'}.');
    // Thoughts a model answer could not file or write; they are marked failed when the work ends.
    final failedIds = <int>{};
    // What each thought said when the run took it: a thought edited meanwhile was not judged.
    final startTexts = {for (final n in candidates) n.id: synthesisThoughtText(n)};
    var result = SynthesisRunResult.completed;
    try {
      await _wakeLock?.hold(wakeLockWindow);
      await _countAttempts(candidates);
      await _work(candidates, failedIds, profile, folders);
    } catch (e, stack) {
      if (_preempted || e is LlmCancelledException) {
        _logger?.info('[Synthesis] Run preempted by capture; uncommitted work is redone next run.');
        result = SynthesisRunResult.preempted;
      } else {
        _logger?.error('[Synthesis] Run failed', error: e, stackTrace: stack);
        result = SynthesisRunResult.failed;
      }
    } finally {
      // The speech model may load as soon as the slot is released, so free this one first.
      await _llm.dispose();
      _arbiter.releaseLanguage();
      _released = null;
      released.complete();
      await _settleThoughts(candidates, failedIds, startTexts, result);
      await _wakeLock?.release();
      _onRunningChanged?.call(false);
    }
    _logger?.info('[Synthesis] Run ended: ${result.name} after ${watch.elapsed.inSeconds}s; '
        '${failedIds.length} thought(s) not synthesized.');
    return result;
  }

  void _checkPreempted() {
    if (_preempted) throw const LlmCancelledException();
  }

  /// The user stopped the rewrite of [clusterId] (`SessionActions.stopRewrite` has already cleared
  /// its flag). When this run is writing that rewrite now, the model call in progress is cancelled
  /// and its result dropped, a later piece of it is not started, and the run goes on with its
  /// remaining work; a capture preemption that arrived meanwhile is still honoured after it.
  /// Otherwise nothing happens: the run skips a session that is no longer flagged.
  Future<void> stopRewrite(String clusterId) async {
    if (_rewritingId != clusterId) return;
    _rewriteStopped = true;
    await _llm.cancelActiveGeneration();
  }

  Future<void> _work(
    List<Note> candidates,
    Set<int> failedIds,
    SynthesisModelProfile profile,
    List<FolderDefinition> folders,
  ) async {
    final dir = await _modelsDir();
    if (dir == null) throw Exception('Could not resolve models directory path.');
    await _wakeLock?.hold(wakeLockWindow);
    // A recording may have preempted the run while it was still preparing; nothing is loaded yet.
    _checkPreempted();
    final loading = _loading = _llm.initialize('$dir/${profile.modelFileName}');
    try {
      await loading;
    } finally {
      _loading = null;
    }
    _checkPreempted();

    final engine = SynthesisEngine(
      generate: (prompt, maxTokens, {grammar}) async {
        await _wakeLock?.hold(wakeLockWindow);
        // A rewrite the user stopped between two of its model calls starts no further call.
        if (_rewriteStopped) throw const _RewriteStopped();
        // A write turn in progress is finished, also when it takes more than one model call.
        if (!_writing) _checkPreempted();
        final LlmGeneration g;
        try {
          g = await _llm.generate(prompt, maxOutputTokens: maxTokens, grammar: grammar);
        } on LlmCancelledException {
          if (_rewriteStopped) throw const _RewriteStopped();
          rethrow;
        }
        final restored =
            g.restoredPromptTokens > 0 ? ', ${g.restoredPromptTokens} of them restored from a kept reading' : '';
        _logger?.info('[Synthesis] Turn: ${g.promptTokens} prompt tokens (${g.reusedPromptTokens} reused$restored) read in '
            '${_seconds(g.readMs)}s; ${g.outputTokens} output tokens written in ${_seconds(g.writeMs)}s; '
            'threads ${g.readingThreads} reading / ${g.writingThreads} writing on cores ${g.allowedCores}.');
        return (text: g.text, hitOutputCap: g.hitOutputCap);
      },
      profile: profile,
      folders: folders,
      onRejected: (kind, ids, reason) =>
          _logger?.warning('[Synthesis] Rejected $kind reply for thought ids $ids: $reason'),
    );
    // The instruction texts of this run's prompts, declared to the model just loaded: only the
    // model's reading of these may be kept in a file between runs (user decision 2026-12-07).
    _llm.setFixedPromptStarts(engine.fixedPromptStarts());

    // The style and thoughts each session's note was last written from in this run. The user may
    // delete or edit a thought, or choose another style, while a note is being written; such a
    // note is not committed as final.
    final writtenFrom = <String, String>{};
    if (candidates.isNotEmpty) {
      final now = DateTime.now();
      final thoughts = [
        for (final n in candidates) SynthesisThought(id: n.id, text: synthesisThoughtText(n), time: n.createdAt ?? now),
      ];
      final organisedFrom = {for (final s in _readSessions()) s.clusterId: _thoughtKey(s)};
      final outcome = await engine.organise(thoughts, [
        for (final s in _readSessions())
          ExistingSession(
            id: s.clusterId,
            folder: s.folder,
            note: s.synthesizedContent,
            thoughts: _thoughtsOf(s),
            styleId: s.appliedStyleId,
          ),
      ]);
      failedIds.addAll(outcome.failedThoughtIds);
      _logger?.info('[Synthesis] Organised into ${outcome.plans.length} session(s)'
          '${outcome.failedThoughtIds.isEmpty ? '' : '; no valid folder reply for thought ids ${outcome.failedThoughtIds}'}.');

      for (final plan in outcome.plans) {
        _checkPreempted();
        // Committed below even when a recording asked for the speech model meanwhile.
        final note = await _writeTurn(engine, plan);
        if (note == null) {
          failedIds.addAll(plan.newThoughts.map((t) => t.id));
          _logger?.warning('[Synthesis] No valid note for the ${plan.folder} session with thought ids '
              '${plan.newThoughts.map((t) => t.id).toList()}.');
          continue;
        }
        final existingId = plan.existingSessionId;
        final existing = existingId == null ? null : _sessionById(existingId);
        // The user may have deleted the session during the run; its thoughts then stay in Capture.
        if (existingId != null && existing == null) continue;
        // Read again: a thought deleted meanwhile must not be saved back, an edit must not be undone,
        // and a style chosen meanwhile must still be applied.
        var stale = existing != null &&
            (_thoughtKey(existing) != organisedFrom[existingId] || existing.appliedStyleId != plan.styleId);
        final added = <Note>[];
        var newThoughtsChanged = false;
        for (final t in plan.newThoughts) {
          final current = await _notes.getNoteById(t.id);
          if (current == null || synthesisThoughtText(current) != t.text) newThoughtsChanged = true;
          if (current != null) added.add(current);
        }
        stale = stale || newThoughtsChanged;
        if (added.isEmpty) continue;
        // A note edited by hand is never overwritten and cannot be rewritten: when it was edited
        // while this note was written, or a thought appended to it changed meanwhile, nothing is
        // committed and its new thoughts stay in Capture for the next run.
        if (existing != null &&
            existing.isHandEdited &&
            (plan.styleId != manualStyleId || existing.synthesizedContent != plan.currentNote || newThoughtsChanged)) {
          _logger?.info('[Synthesis] Session ${existing.sequenceNumber} was edited by hand while its note was '
              'written; its new thoughts are filed next run.');
          continue;
        }
        final origins = [for (final n in added) SynthesisOriginNote.fromNote(n)];
        final String sessionId;
        if (existingId == null) {
          sessionId = _sessions
              .createSession(folder: plan.folder, note: note, origins: origins, styleId: plan.styleId)
              .clusterId;
        } else {
          // New thoughts joined and nothing was taken away: a ticked task the model no longer
          // lists is kept at the end of the list (see [TickCarry]).
          _sessions.updateSession(existingId,
              note: note, addedOrigins: origins, ticks: _tickCarry(plan.styleId, newThoughtsJoined: true));
          sessionId = existingId;
        }
        // Written from thoughts that changed meanwhile: rewritten from the current ones below. A note
        // still edited by hand is not rewritten; only its earlier thoughts can have changed.
        if (stale && !_sessionById(sessionId)!.isHandEdited) {
          _sessions.markForRewrite(sessionId);
        } else {
          writtenFrom[sessionId] = _writtenKey(plan.styleId, _sessionById(sessionId)!);
        }
        _onRewriteFinished?.call(sessionId, plan.styleId, null);
        for (final n in added) {
          n.state = ThoughtState.synthesized;
          n.synthesisAttempts = 0;
          n.failureReason = null;
          await _notes.saveNote(n);
        }
      }
    }

    // Flagged sessions are rewritten from their thoughts in their style, also those flagged while
    // this run was working. Every pass only takes sessions whose thoughts or style changed since
    // they were last written, so the loop ends once the user stops changing them.
    while (true) {
      _clearHandEditedFlags();
      final due = [
        for (final s in _readSessions())
          if (s.isReprocessing && writtenFrom[s.clusterId] != _writtenKey(s.appliedStyleId, s)) s,
      ];
      if (due.isEmpty) break;
      for (final s in due) {
        final key = writtenFrom[s.clusterId] = _writtenKey(s.appliedStyleId, s);
        if (s.originNotes.isEmpty) {
          _sessions.removeEmptySession(s.clusterId);
          continue;
        }
        _checkPreempted();
        // Stopped by the user since this pass began: there is nothing to write.
        if (!(_sessionById(s.clusterId)?.isReprocessing ?? false)) continue;
        final all = _thoughtsOf(s);
        final plan = SessionPlan(
          existingSessionId: s.clusterId,
          folder: s.folder,
          currentNote: null,
          thoughts: all,
          newThoughts: all,
          styleId: s.appliedStyleId,
        );
        _logger?.info('[Synthesis] Rewriting session ${s.sequenceNumber} in the ${s.appliedStyleId} style.');
        final turn = await _rewriteTurn(engine, plan, s.clusterId);
        if (turn.stopped) {
          // No fallback text (FR5.5): the note stays as it was. Written again only when flagged again.
          writtenFrom.remove(s.clusterId);
          _logger?.info('[Synthesis] Rewrite of session ${s.sequenceNumber} stopped by the user; its note is kept.');
          continue;
        }
        final note = turn.note;
        final current = _sessionById(s.clusterId);
        // Deleted, or its thoughts or style changed while the note was written: the next pass handles it.
        if (current == null || _writtenKey(current.appliedStyleId, current) != key) continue;
        if (note != null) {
          // Written again (a thought edited, deleted or moved, the style or the folder changed, or
          // Write again): a ticked task whose text no longer appears must not come back.
          _sessions.updateSession(s.clusterId,
              note: note, ticks: _tickCarry(s.appliedStyleId, newThoughtsJoined: false));
          _onRewriteFinished?.call(s.clusterId, s.appliedStyleId, null);
        } else {
          // No fallback text: the note stays as it was, and the session is not retried forever.
          _sessions.clearReprocessing(s.clusterId);
          _logger?.warning('[Synthesis] No valid rewrite for session ${s.sequenceNumber} in the '
              '${s.appliedStyleId} style; its note is kept.');
          _onRewriteFinished?.call(s.clusterId, s.appliedStyleId, engine.unwritableReason(plan) ?? noValidReply);
        }
      }
    }
  }

  /// One write or rewrite turn. A preemption that arrives during it waits for it (see [_preempt]).
  Future<String?> _writeTurn(SynthesisEngine engine, SessionPlan plan) async {
    _writing = true;
    try {
      return await engine.write(plan);
    } finally {
      _writing = false;
    }
  }

  /// A rewrite turn of flagged session [clusterId] that the user can stop ([stopRewrite]).
  Future<({String? note, bool stopped})> _rewriteTurn(SynthesisEngine engine, SessionPlan plan, String clusterId) async {
    _rewritingId = clusterId;
    _rewriteStopped = false;
    try {
      final note = await _writeTurn(engine, plan);
      return (note: note, stopped: _rewriteStopped);
    } on _RewriteStopped {
      return (note: null, stopped: true);
    } finally {
      _rewritingId = null;
      _rewriteStopped = false;
    }
  }

  SynthesisCluster? _sessionById(String id) => _readSessions().where((s) => s.clusterId == id).firstOrNull;

  /// Flags that never need the model are settled before any work. A note edited by hand is never
  /// rewritten automatically: a flag on it (an ejected thought) is cleared and its note kept. A
  /// note in Original words is rebuilt from its thoughts at once (see
  /// `SynthesisRepository.markForRewrite`). One without thoughts is still flagged, to be removed.
  void _clearHandEditedFlags() {
    for (final s in _readSessions()) {
      if (!s.isReprocessing || s.originNotes.isEmpty) continue;
      if (s.isHandEdited) _sessions.clearReprocessing(s.clusterId);
      if (s.isOriginalWords) _sessions.markForRewrite(s.clusterId);
    }
  }

  /// The thoughts of a session (ids and texts in order), to see whether they changed.
  static String _thoughtKey(SynthesisCluster s) =>
      [for (final o in s.originNotes) '${o.id}\u0000${o.cleanedText}'].join('\u0001');

  /// What a note written in [styleId] from the thoughts of [s] was written from.
  static String _writtenKey(String styleId, SynthesisCluster s) => '$styleId\u0002${_thoughtKey(s)}';

  /// How the ticks of the note a model-written note of [styleId] replaces carry over (FR11.17: ticks
  /// are stored in the note's text). A note edited by hand and a note in Original words are not the
  /// model's text: their paths do not carry ticks. Otherwise a ticked task is kept when
  /// [newThoughtsJoined] (nothing was taken away) and dropped when it is not found in any other
  /// rewrite.
  static TickCarry _tickCarry(String styleId, {required bool newThoughtsJoined}) {
    if (styleId == manualStyleId || styleId == originalWordsStyleId) return TickCarry.none;
    return newThoughtsJoined ? TickCarry.keepUnmatched : TickCarry.dropUnmatched;
  }

  static String _seconds(int ms) => (ms / 1000).toStringAsFixed(1);

  static List<SynthesisThought> _thoughtsOf(SynthesisCluster s) => [
        for (final o in s.originNotes) SynthesisThought(id: o.id, text: o.cleanedText, time: o.timestamp),
      ]..sort((a, b) => a.time.compareTo(b.time));

  /// Counts one attempt for every thought of this run, persisted before any model work.
  Future<void> _countAttempts(List<Note> candidates) async {
    for (final n in candidates) {
      n.synthesisAttempts++;
      await _notes.saveNote(n);
    }
  }

  /// Marks every thought still waiting that already has [maxAutomaticAttempts] attempts counted
  /// (left by runs that died or failed) as [synthesisFailureStopped], in [stored] and in the notes.
  Future<void> _markStoppedAtLimit(List<Note> stored) async {
    final worn = [
      for (final n in stored)
        if (isWaitingForSynthesis(n) && n.synthesisAttempts >= maxAutomaticAttempts) n,
    ];
    await _markFailed(worn, synthesisFailureStopped);
  }

  /// Marks [thoughts] failed for [reason] and saves them; they must be waiting thoughts.
  Future<void> _markFailed(List<Note> thoughts, String reason) async {
    if (thoughts.isEmpty) return;
    for (final n in thoughts) {
      n.failureReason = reason;
      await _notes.saveNote(n);
    }
    _logger?.info('[Synthesis] Marked thought ids [${thoughts.map((n) => n.id).join(', ')}] as failed ($reason).');
  }

  /// What a run's end leaves on its thoughts (Round 8, decision 2). Never throws: a step that cannot
  /// be saved is logged and the next one still runs.
  ///
  /// - Every thought a model reply could not file or write ([failedIds]) and that is still waiting
  ///   with the text the run read is marked [synthesisFailureReply], from its first failure.
  /// - A completed run gives the attempt back to a thought it never tried (its session was deleted
  ///   or edited by hand meanwhile, or its text changed).
  /// - A failed run (an error, not a reply) keeps the attempt of the thoughts it took; those at
  ///   [maxAutomaticAttempts] are marked [synthesisFailureStopped] at once.
  /// - A run preempted by capture takes its attempts back, except from the thoughts it failed.
  Future<void> _settleThoughts(
    List<Note> candidates,
    Set<int> failedIds,
    Map<int, String> startTexts,
    SynthesisRunResult result,
  ) async {
    Future<void> step(String what, Future<void> Function() body) async {
      try {
        await body();
      } catch (e, stack) {
        _logger?.error('[Synthesis] Could not $what', error: e, stackTrace: stack);
      }
    }

    await step('mark the thoughts a reply could not write as failed', () async {
      final unwritten = <Note>[];
      for (final id in failedIds) {
        final note = await _notes.getNoteById(id);
        if (note == null || !isWaitingForSynthesis(note)) continue;
        // A thought edited while the run worked was judged on its old text: it waits again.
        if (synthesisThoughtText(note) != startTexts[id]) continue;
        unwritten.add(note);
      }
      await _markFailed(unwritten, synthesisFailureReply);
    });
    switch (result) {
      case SynthesisRunResult.completed:
        await step('give the attempts back to the thoughts a completed run never tried', () async {
          await _takeAttemptsBack([for (final n in candidates) if (!failedIds.contains(n.id)) n]);
        });
      case SynthesisRunResult.failed:
        await step('mark the thoughts a failed run wore out as failed', () async {
          final worn = <Note>[];
          for (final n in candidates) {
            final note = await _notes.getNoteById(n.id);
            if (note != null && isWaitingForSynthesis(note) && note.synthesisAttempts >= maxAutomaticAttempts) {
              worn.add(note);
            }
          }
          await _markFailed(worn, synthesisFailureStopped);
        });
      case SynthesisRunResult.preempted:
        await step('undo the attempts of a preempted run', () => _takeAttemptsBack(candidates));
      case SynthesisRunResult.nothingToDo || SynthesisRunResult.busy || SynthesisRunResult.noModel:
        break;
    }
  }

  /// Takes the start-of-run attempt back from those of [thoughts] that are still waiting in Capture
  /// (not written, not failed, not deleted).
  Future<void> _takeAttemptsBack(List<Note> thoughts) async {
    for (final n in thoughts) {
      final note = await _notes.getNoteById(n.id);
      if (note == null || !isWaitingForSynthesis(note) || note.synthesisAttempts <= 0) continue;
      note.synthesisAttempts--;
      await _notes.saveNote(note);
    }
  }

  /// Called by the arbiter when a recording needs the speech model. During a write turn the turn
  /// goes on: the run commits it, stops at its next check, unloads the model and releases it,
  /// and this completes then. Otherwise the generation is stopped and the model unloaded now.
  Future<void> _preempt() async {
    _preempted = true;
    final released = _released;
    if (_writing && released != null) {
      _logger?.info('[Synthesis] Speech model needed; finishing the note being written first.');
      await released.future;
      return;
    }
    final loading = _loading;
    if (loading != null) {
      try {
        await loading;
      } catch (_) {}
    }
    await _llm.cancelActiveGeneration();
    await _llm.dispose();
    _arbiter.releaseLanguage();
  }
}

/// Thrown inside a rewrite turn the user stopped; caught by `_rewriteTurn`, never leaves the run.
class _RewriteStopped implements Exception {
  const _RewriteStopped();
}

/// True while a synthesis run holds the language model, for the UI.
class SynthesisRunningNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setRunning(bool value) => state = value;
}

final synthesisRunningProvider = NotifierProvider<SynthesisRunningNotifier, bool>(SynthesisRunningNotifier.new);

/// How the last run ended, with a count so that every end is a change, also the same result
/// twice. Lets the trigger see the end of runs it did not start (see [SynthesisRunner]).
class SynthesisRunEndNotifier extends Notifier<({int count, SynthesisRunResult? result})> {
  @override
  ({int count, SynthesisRunResult? result}) build() => (count: 0, result: null);

  void ended(SynthesisRunResult result) => state = (count: state.count + 1, result: result);
}

final synthesisRunEndProvider =
    NotifierProvider<SynthesisRunEndNotifier, ({int count, SynthesisRunResult? result})>(SynthesisRunEndNotifier.new);

final Provider<SynthesisRunner> synthesisRunnerProvider = Provider<SynthesisRunner>((ref) {
  return SynthesisRunner(
    notes: ref.watch(notesRepositoryProvider),
    sessions: ref.watch(synthesisRepositoryProvider.notifier),
    readSessions: () => ref.read(synthesisRepositoryProvider),
    llm: ref.watch(llmServiceProvider),
    lifecycle: ref.watch(modelLifecycleManagerProvider),
    arbiter: ref.watch(modelResidencyArbiterProvider),
    profile: () => ref.read(activeSynthesisProfileProvider),
    folders: () async {
      await ref.read(foldersProvider.notifier).loaded;
      return ref.read(foldersProvider);
    },
    isCaptureActive: () => ref.read(captureControllerProvider) || ref.read(pendingQueueCountProvider) > 0,
    // Same directory the speech model is loaded from.
    modelsDir: () async => (await getExternalStorageDirectory())?.path,
    logger: ref.watch(appLoggerProvider),
    wakeLock: ref.watch(synthesisWakeLockProvider),
    onRunningChanged: (running) => ref.read(synthesisRunningProvider.notifier).setRunning(running),
    // Read when a rewrite ends, so the runner does not build the actions up front.
    onRewriteFinished: (id, style, failure) => ref.read(sessionActionsProvider).rewriteFinished(id, style, failure),
    onRunEnded: (result) => ref.read(synthesisRunEndProvider.notifier).ended(result),
  );
});
