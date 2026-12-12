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
import 'package:eudaemonia/features/synthesis/application/app_foreground.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/application/session_actions.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_run_history.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_trigger_controller.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/domain/checklist_ticks.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_engine.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_prompts.dart';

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
/// A thought whose note the model cannot write is not left without one (Round 8, answer r8-01 of the
/// user, 2026-12-12; it changes the rule of 21 November that nothing stands in for the model's text, in
/// this one case): when the write turn of a plan of new thoughts gives no valid note, they become a
/// note in their own words ([ownWordsStyleId]): the model's own title, when its last rejected reply
/// had one (see `SynthesisEngine.rejectedTitle`), and the thoughts exactly as they were captured. They
/// are added to the plan's session when that is a note in its own words; any other note stays as it
/// was and they become a note of their own in the plan's folder. A thought with no valid folder
/// reply still has no folder to put a note in, and is marked failed.
///
/// The user may stop the rewrite of a flagged session ([stopRewrite]); only that interrupts a
/// write turn. The note stays as it was and the run goes on with its other work.
class SynthesisRunner {
  /// How long the CPU is kept awake per hold; renewed before the model load and every model
  /// call, so it only has to outlast one turn including its stop timeout.
  static const Duration wakeLockWindow = Duration(minutes: 10);

  /// The user turn of the prompts that read the instruction texts (see [prepareReadings]): the smallest
  /// one the chat format needs after a start, in the form of a real turn. The reply to it is thrown away.
  static const String _readingTurn = 'Thoughts:\n1. Ready.';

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

  /// Told which step the run is in (Round 8, decision 12): [SynthesisStep.preparing] once the
  /// language model slot is held, [SynthesisStep.sorting] before the organise turns,
  /// [SynthesisStep.writing] before each note written from new thoughts, [SynthesisStep.rewriting]
  /// before each flagged note of a pass, and null when the run ends, whatever the result. Never
  /// told anywhere else; a callback that throws is logged and ignored.
  final void Function(SynthesisProgress? progress)? _onProgress;

  /// Told once about a run that ended [SynthesisRunResult.completed] and wrote or rewrote at least
  /// one note, after the model is freed (see [SynthesisRunRecord]): the only thing the phone learns
  /// its own speed from. Not waited for, and a callback that throws or fails is logged and ignored.
  final Future<void> Function(SynthesisRunRecord record)? _onRunRecorded;

  /// Whether the app is in the foreground now; read once, when the run starts. Unknown (not given,
  /// or throwing) counts as not in the foreground.
  final bool Function()? _isAppInForeground;

  /// The clock of [SynthesisProgress.startedAt] and of the seconds a [SynthesisRunRecord] holds.
  final DateTime Function() _now;

  /// Told every time a session's note is written in its style (also when new thoughts join it)
  /// and every time a flagged session's rewrite fails, so a restyle can be confirmed or undone.
  final RewriteFinished? _onRewriteFinished;

  /// Told how every run ended, once [isRunning] is false again; not told of a run refused as
  /// [SynthesisRunResult.busy] because another was in progress (that one reports its own end).
  final void Function(SynthesisRunResult result)? _onRunEnded;

  /// Told once when [prepareReadings] has ended for any reason after it took the language model slot (not when
  /// it was refused before: `busy`, `noModel`, `nothingToDo`), after the model is freed and [isRunning] is
  /// false. Never told by a run, and not [_onRunEnded]: a reading is no Synthesis run, but the trigger looks
  /// again at what a run's end would have started. A callback that throws is logged and ignored.
  final void Function()? _onPreparationEnded;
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
    this._onProgress,
    this._onRunRecorded,
    this._isAppInForeground,
    this._now = DateTime.now,
    this._onRewriteFinished,
    this._onRunEnded,
    this._onPreparationEnded,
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

    final released = await _takeLanguageSlot(reason: 'Synthesis run');
    if (released == null) return SynthesisRunResult.busy;

    _onRunningChanged?.call(true);
    final watch = Stopwatch()..start();
    final startedAt = _now();
    final foreground = _readForeground();
    final flagged = [for (final s in _readSessions()) if (s.isReprocessing) s];
    // Everything the run sets out to write: the thoughts waiting and those of the notes flagged now.
    final plannedTexts = [
      for (final n in candidates) synthesisThoughtText(n),
      for (final s in flagged) for (final o in s.originNotes) o.cleanedText,
    ];
    final steps = _RunSteps(
      publish: _publish,
      modelFile: profile.modelFileName,
      startedAt: startedAt,
      words: plannedTexts.fold<int>(0, (sum, text) => sum + SynthesisEngine.wordCount(text)),
    );
    _logger?.info('[Synthesis] Run started (${manual ? 'manual' : 'automatic'}): model ${profile.modelFileName}, '
        '${candidates.length} thought(s) waiting, ${flagged.length} session(s) to rewrite'
        '${flagged.isEmpty ? '' : ' (styles ${flagged.map((s) => '${s.sequenceNumber} ${s.appliedStyleId}').join(', ')})'}.');
    // Thoughts a model answer could not file or write; they are marked failed when the work ends.
    final failedIds = <int>{};
    // What each thought said when the run took it: a thought edited meanwhile was not judged.
    final startTexts = {for (final n in candidates) n.id: synthesisThoughtText(n)};
    var result = SynthesisRunResult.completed;
    var notesWritten = 0;
    try {
      steps.report(SynthesisStep.preparing);
      await _wakeLock?.hold(wakeLockWindow);
      await _countAttempts(candidates);
      notesWritten = await _work(candidates, failedIds, profile, folders, steps);
    } catch (e, stack) {
      result = _endedBy(e, stack,
          preempted: 'Run preempted by capture; uncommitted work is redone next run.', failed: 'Run failed');
    } finally {
      // The speech model may load as soon as the slot is released, so free this one first.
      await _freeLanguageModel(released);
      await _settleThoughts(candidates, failedIds, startTexts, result);
      await _endHolding();
    }
    _logger?.info('[Synthesis] Run ended: ${result.name} after ${watch.elapsed.inSeconds}s; '
        '${failedIds.length} thought(s) not synthesized.');
    // A run in which no write turn read a word (every note made without the model) has a time that is
    // the sorting, not the words of a note: recorded, it would teach the phone a speed that is false.
    if (result == SynthesisRunResult.completed && notesWritten > 0 && steps.wordsRead > 0) {
      final endedAt = _now();
      final seconds = (endedAt.difference(startedAt).inMilliseconds / 1000).round();
      // A clock set back during the run measured nothing, and a run that began in the foreground and ended
      // in the background (or the other way round) ran partly at full speed and partly at about half:
      // it belongs to neither group of runs, so it teaches nothing; a wrong figure would only skew the range.
      if (seconds >= 0 && _readForeground() == foreground) {
        // Not waited for: a store that is slow or stuck must never hold up the end of the run.
        unawaited(_record(SynthesisRunRecord(
          modelFile: profile.modelFileName,
          words: steps.wordsRead,
          thoughts: candidates.length + flagged.fold<int>(0, (sum, s) => sum + s.originNotes.length),
          notes: notesWritten,
          seconds: seconds,
          foreground: foreground,
          at: endedAt,
        )));
      }
    }
    return result;
  }

  /// Reads the app's own instruction texts into the kept readings (`IMPLEMENTATION.md` 4.D), once, right
  /// after a writing model is downloaded or chosen (Round 8, answer r8-07 of the user, 2026-12-12), so
  /// that the first Synthesis does not spend minutes reading them. The user was told: "the app reads its
  /// instructions once right after the writing model is downloaded or chosen ... The writing model is in
  /// memory during that time, as it is during a Synthesis."
  ///
  /// A preparation is a kind of run: it refuses as a run does (`busy` while another run or preparation is
  /// going, while capture is active or the speech model is in use; `noModel` without a chosen writing
  /// model), takes the language model slot with the same preemption (a recording stops it at once, the
  /// model is unloaded and released), holds the wake lock, loads the model and frees everything at its end.
  /// What it does in between: declares the fixed starts of the profile and the folders as now, and asks the
  /// model one token for each start of `SynthesisEngine.promptStartsOfAnOrdinaryRun` in turn (the texts the
  /// first runs meet, the organised note's text last), after the start and the smallest user turn its chat
  /// format needs (the reply is thrown away). The model's reading of a start is kept by the loop that reads it;
  /// one that is kept already is restored, which takes no time to speak of.
  ///
  /// It counts no attempt, touches no thought and no note, records no run time and tells no run end
  /// ([_onRunEnded] feeds the messages and the trigger, which are about Synthesis runs): one that fails or
  /// is preempted is not repeated, and the first run reads what is missing, as it did before. Without
  /// a cache folder for the readings nothing would be kept, so it is [SynthesisRunResult.nothingToDo]
  /// and the model is not loaded. A preparation that took the slot, however it ended, tells
  /// [_onPreparationEnded] once at the end, so that the trigger looks again at what it held up. Never throws.
  Future<SynthesisRunResult> prepareReadings() async {
    if (_running) return SynthesisRunResult.busy;
    _running = true;
    var tookSlot = false;
    try {
      final done = await _prepareReadings();
      tookSlot = done.tookSlot;
      return done.result;
    } catch (e, stack) {
      _logger?.error('[Synthesis] Reading the instructions could not start', error: e, stackTrace: stack);
      return SynthesisRunResult.failed;
    } finally {
      _running = false;
      if (tookSlot) _tellPreparationEnded();
    }
  }

  /// Tells [_onPreparationEnded]. What it does or fails to do never changes the preparation's result.
  void _tellPreparationEnded() {
    try {
      _onPreparationEnded?.call();
    } catch (e, stack) {
      _logger?.error('[Synthesis] A listener of the end of the reading of the instructions failed',
          error: e, stackTrace: stack);
    }
  }

  /// [tookSlot] is false when it was refused before the language model slot was taken.
  Future<({SynthesisRunResult result, bool tookSlot})> _prepareReadings() async {
    final profile = _profile();
    if (profile == null) return (result: SynthesisRunResult.noModel, tookSlot: false);
    if (_llm.config.promptReadingsDirectory == null) return (result: SynthesisRunResult.nothingToDo, tookSlot: false);
    // Also resolved once: folders edited meanwhile apply to the readings a run makes.
    final folders = await _folders();
    final released = await _takeLanguageSlot(reason: 'Reading the instructions');
    if (released == null) return (result: SynthesisRunResult.busy, tookSlot: false);

    _onRunningChanged?.call(true);
    final watch = Stopwatch()..start();
    final steps = _RunSteps(publish: _publish, modelFile: profile.modelFileName, startedAt: _now(), words: 0);
    _logger?.info('[Synthesis] Reading the instructions started: model ${profile.modelFileName}.');
    var result = SynthesisRunResult.completed;
    var read = 0;
    try {
      steps.report(SynthesisStep.readingInstructions);
      final engine = await _loadEngine(profile, folders);
      // Not every fixed start: those the first runs meet, the organised note's text last (the store keeps a
      // limited number of readings and deletes the one used longest ago).
      final starts = engine.promptStartsOfAnOrdinaryRun();
      for (final (position, start) in starts.indexed) {
        _checkPreempted();
        steps.report(SynthesisStep.readingInstructions, index: position + 1, total: starts.length);
        await _generateTurn(start + chatPromptEnd(profile.chatFormat, _readingTurn), 1);
        read++;
      }
    } catch (e, stack) {
      result = _endedBy(e, stack,
          preempted: 'Reading the instructions preempted by capture; the first run reads what is missing.',
          failed: 'Reading the instructions failed');
    } finally {
      await _freeLanguageModel(released);
      await _endHolding();
    }
    _logger?.info('[Synthesis] Reading the instructions ended: ${result.name} after ${watch.elapsed.inSeconds}s; '
        '$read text(s) read.');
    return (result: result, tookSlot: true);
  }

  void _checkPreempted() {
    if (_preempted) throw const LlmCancelledException();
  }

  /// Takes the language model slot for a run or a preparation: null when capture is active, the speech
  /// model is in use or holds the slot, or another model could not be evicted. Otherwise the slot is
  /// held, [_preempt] is what the arbiter calls when a recording needs the speech model, and the
  /// completer returned completes once the language model has been unloaded and released
  /// ([_freeLanguageModel]).
  Future<Completer<void>?> _takeLanguageSlot({required String reason}) async {
    if (_isCaptureActive() || _lifecycle.isBusy) return null;
    if (!await _lifecycle.evictModels(reason: reason)) return null;
    // Capture may have started while the speech model was being evicted.
    if (_isCaptureActive()) return null;
    _preempted = false;
    if (!_arbiter.tryAcquireLanguage(onPreempt: _preempt)) return null;
    return _released = Completer<void>();
  }

  /// Unloads the language model and gives the slot back, in this order: the speech model may load as soon
  /// as the slot is released.
  Future<void> _freeLanguageModel(Completer<void> released) async {
    await _llm.dispose();
    _arbiter.releaseLanguage();
    _released = null;
    released.complete();
  }

  /// The end of what [_takeLanguageSlot] began, after the model is freed: the CPU may sleep, no step is
  /// told any more and the owner learns that nothing holds the model.
  Future<void> _endHolding() async {
    await _wakeLock?.release();
    _publish(null);
    _onRunningChanged?.call(false);
  }

  /// How a run or a preparation stopped by [error] ended: preempted when capture asked for the speech
  /// model (or the model call was cancelled), failed otherwise. [preempted] and [failed] are what the
  /// log says of each.
  SynthesisRunResult _endedBy(Object error, StackTrace stack, {required String preempted, required String failed}) {
    if (_preempted || error is LlmCancelledException) {
      _logger?.info('[Synthesis] $preempted');
      return SynthesisRunResult.preempted;
    }
    _logger?.error('[Synthesis] $failed', error: error, stackTrace: stack);
    return SynthesisRunResult.failed;
  }

  /// Tells [_onProgress] where the run is. A listener that throws never breaks the run.
  void _publish(SynthesisProgress? progress) {
    try {
      _onProgress?.call(progress);
    } catch (e, stack) {
      _logger?.error('[Synthesis] A progress listener failed', error: e, stackTrace: stack);
    }
  }

  /// Hands [record] to [_onRunRecorded]. What it does or fails to do never changes the run's result.
  Future<void> _record(SynthesisRunRecord record) async {
    try {
      await _onRunRecorded?.call(record);
    } catch (e, stack) {
      _logger?.error('[Synthesis] Could not record the run for the time estimate', error: e, stackTrace: stack);
    }
  }

  bool _readForeground() {
    try {
      return _isAppInForeground?.call() ?? false;
    } catch (_) {
      return false;
    }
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

  /// Does the run's work and returns how many notes it wrote or rewrote. [steps] tells the run's
  /// progress to [_onProgress] at the start of each step and counts the words its write turns read.
  Future<int> _work(
    List<Note> candidates,
    Set<int> failedIds,
    SynthesisModelProfile profile,
    List<FolderDefinition> folders,
    _RunSteps steps,
  ) async {
    final engine = await _loadEngine(profile, folders);

    // The style and thoughts each session's note was last written from in this run. The user may
    // delete or edit a thought, or choose another style, while a note is being written; such a
    // note is not committed as final.
    final writtenFrom = <String, String>{};
    var notesWritten = 0;
    // The sessions whose words are already in the figure the steps publish: each is added once, when its
    // first write turn is known, and again only by a further pass that reads it again.
    final counted = <String>{};
    // The words of the notes flagged for rewrite now that no earlier count holds, added to [steps].
    void countFlagged() {
      for (final s in _readSessions()) {
        if (s.isReprocessing && !s.isHandEdited && counted.add(s.clusterId)) {
          steps.words += engine.wordsReadByWrite(_rewritePlan(s));
        }
      }
    }

    if (candidates.isNotEmpty) {
      final now = DateTime.now();
      final thoughts = [
        for (final n in candidates) SynthesisThought(id: n.id, text: synthesisThoughtText(n), time: n.createdAt ?? now),
      ];
      final organisedFrom = {for (final s in _readSessions()) s.clusterId: _thoughtKey(s)};
      final organisedStyle = {for (final s in _readSessions()) s.clusterId: s.appliedStyleId};
      steps.report(SynthesisStep.sorting, thoughts: candidates.length);
      final outcome = await engine.organise(thoughts, [
        for (final s in _readSessions())
          ExistingSession(
            id: s.clusterId,
            folder: s.folder,
            // A note in its own words is offered as the model will write it: whole, from all its
            // thoughts (so with no text to join to), in its folder's default style.
            note: s.isOwnWords ? '' : s.synthesizedContent,
            thoughts: _thoughtsOf(s),
            styleId: s.isOwnWords ? folderDefaultStyle(folders, s.folder) : s.appliedStyleId,
          ),
      ]);
      failedIds.addAll(outcome.failedThoughtIds);
      // The notes to write are known: what their turns read replaces the figure of the start of the run.
      steps.words = outcome.plans.fold<int>(0, (n, plan) => n + engine.wordsReadByWrite(plan));
      counted.addAll([for (final plan in outcome.plans) if (plan.existingSessionId != null) plan.existingSessionId!]);
      countFlagged();
      _logger?.info('[Synthesis] Organised into ${outcome.plans.length} session(s)'
          '${outcome.failedThoughtIds.isEmpty ? '' : '; no valid folder reply for thought ids ${outcome.failedThoughtIds}'}.');

      for (final (position, plan) in outcome.plans.indexed) {
        _checkPreempted();
        steps.report(SynthesisStep.writing, index: position + 1, total: outcome.plans.length);
        steps.wordsRead += engine.wordsReadByWrite(plan);
        // Committed below even when a recording asked for the speech model meanwhile.
        final written = await _writeTurn(engine, plan);
        final title = written == null ? engine.rejectedTitle : null;
        final existingId = plan.existingSessionId;
        final existing = existingId == null ? null : _sessionById(existingId);
        // The user may have deleted the session during the run; its thoughts then stay in Capture.
        if (existingId != null && existing == null) continue;
        // The session the new thoughts are added to: the note the model wrote them into, or, when it
        // wrote nothing valid, a note already in its own words. Any other note stays as it is, and
        // they become a note of their own (Round 8, answer r8-01).
        final joined = written != null || (existing?.isOwnWords ?? false) ? existing : null;
        // Read again: a thought deleted meanwhile must not be saved back, an edit must not be undone,
        // and a style chosen meanwhile must still be applied.
        var stale = joined != null &&
            (_thoughtKey(joined) != organisedFrom[existingId] || joined.appliedStyleId != organisedStyle[existingId]);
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
        if (joined != null &&
            joined.isHandEdited &&
            (plan.styleId != manualStyleId || joined.synthesizedContent != plan.currentNote || newThoughtsChanged)) {
          _logger?.info('[Synthesis] Session ${joined.sequenceNumber} was edited by hand while its note was '
              'written; its new thoughts are filed next run.');
          continue;
        }
        final origins = [for (final n in added) SynthesisOriginNote.fromNote(n)];
        final String sessionId;
        if (joined == null) {
          // A new note: written by the model, or the thoughts in their own words under its title.
          sessionId = _sessions
              .createSession(
                folder: plan.folder,
                note: written ?? _ownWordsText(title ?? '', origins),
                origins: origins,
                styleId: written == null ? ownWordsStyleId : plan.styleId,
              )
              .clusterId;
        } else if (written == null) {
          // The new thoughts added to a note in its own words, whose title stays.
          sessionId = joined.clusterId;
          _sessions.updateSession(sessionId,
              note: _ownWordsText(joined.synthesizedContent, [...joined.originNotes, ...origins]), addedOrigins: origins);
        } else {
          // New thoughts joined and nothing was taken away: a ticked task the model no longer
          // lists is kept at the end of the list (see [TickCarry]). A note that was in its own words
          // is now the model's, in the folder's default style it was offered in.
          sessionId = joined.clusterId;
          _sessions.updateSession(sessionId,
              note: written,
              addedOrigins: origins,
              ticks: _tickCarry(plan.styleId, newThoughtsJoined: true),
              styleId: joined.isOwnWords ? plan.styleId : null);
        }
        // Written from thoughts that changed meanwhile: rewritten from the current ones below. A note
        // still edited by hand is not rewritten; only its earlier thoughts can have changed.
        final committed = _sessionById(sessionId)!;
        if (stale && !committed.isHandEdited) {
          _sessions.markForRewrite(sessionId);
        } else {
          writtenFrom[sessionId] = _writtenKey(committed.appliedStyleId, committed);
        }
        if (written == null) {
          _logger?.info('[Synthesis] Thought ids ${[for (final n in added) n.id]} kept in their own words: '
              'no valid note for the ${plan.folder} session.');
        } else {
          notesWritten++;
          _onRewriteFinished?.call(sessionId, plan.styleId, null);
        }
        for (final n in added) {
          n.state = ThoughtState.synthesized;
          n.synthesisAttempts = 0;
          n.failureReason = null;
          await _notes.saveNote(n);
        }
      }
    }

    // Without new thoughts there are no plans: the words are those of the flagged notes alone.
    if (candidates.isEmpty) {
      steps.words = 0;
      countFlagged();
    }

    // Flagged sessions are rewritten from their thoughts in their style, also those flagged while
    // this run was working. Every pass only takes sessions whose thoughts or style changed since
    // they were last written, so the loop ends once the user stops changing them.
    var pass = 0;
    while (true) {
      _clearHandEditedFlags();
      final due = [
        for (final s in _readSessions())
          if (s.isReprocessing && writtenFrom[s.clusterId] != _writtenKey(s.appliedStyleId, s)) s,
      ];
      if (due.isEmpty) break;
      pass++;
      for (final s in due) {
        // A note flagged since the notes to write were known is read for the first time now; in a
        // further pass every note is read again.
        if (counted.add(s.clusterId) || pass > 1) steps.words += engine.wordsReadByWrite(_rewritePlan(s));
      }
      for (final (position, s) in due.indexed) {
        final key = writtenFrom[s.clusterId] = _writtenKey(s.appliedStyleId, s);
        if (s.originNotes.isEmpty) {
          _sessions.removeEmptySession(s.clusterId);
          continue;
        }
        _checkPreempted();
        // Stopped by the user since this pass began: there is nothing to write.
        if (!(_sessionById(s.clusterId)?.isReprocessing ?? false)) continue;
        final plan = _rewritePlan(s);
        _logger?.info('[Synthesis] Rewriting session ${s.sequenceNumber} in the ${s.appliedStyleId} style.');
        steps.report(SynthesisStep.rewriting, index: position + 1, total: due.length);
        steps.wordsRead += engine.wordsReadByWrite(plan);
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
          notesWritten++;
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
    return notesWritten;
  }

  /// Loads the language model of [profile] and returns the engine that asks it its turns, with the fixed
  /// starts of [profile] and [folders] declared to it. A recording that preempted meanwhile is
  /// honoured as soon as nothing is half-way: before the load and once it has settled.
  Future<SynthesisEngine> _loadEngine(SynthesisModelProfile profile, List<FolderDefinition> folders) async {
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
      generate: _generateTurn,
      profile: profile,
      folders: folders,
      onRejected: (kind, ids, reason) =>
          _logger?.warning('[Synthesis] Rejected $kind reply for thought ids $ids: $reason'),
    );
    // The instruction texts of this run's prompts, declared to the model just loaded: only the
    // model's reading of these may be kept in a file between runs (user decision 2026-12-07).
    _llm.setFixedPromptStarts(engine.fixedPromptStarts());
    return engine;
  }

  /// One model call, for the engine's turns and for the reading of the instruction texts.
  Future<SynthesisReply> _generateTurn(String prompt, int maxTokens, {String? grammar}) async {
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
  }

  /// The plan that writes flagged session [s] again from all its thoughts, in its style.
  SessionPlan _rewritePlan(SynthesisCluster s) {
    final all = _thoughtsOf(s);
    return SessionPlan(
      existingSessionId: s.clusterId,
      folder: s.folder,
      currentNote: null,
      thoughts: all,
      newThoughts: all,
      styleId: s.appliedStyleId,
    );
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
  /// note that needs no model (Original words, In your own words) is rebuilt from its thoughts at
  /// once (see `SynthesisRepository.markForRewrite`). One without thoughts is still flagged, to be
  /// removed.
  void _clearHandEditedFlags() {
    for (final s in _readSessions()) {
      if (!s.isReprocessing || s.originNotes.isEmpty) continue;
      if (s.isHandEdited) _sessions.clearReprocessing(s.clusterId);
      if (s.needsNoModel) _sessions.markForRewrite(s.clusterId);
    }
  }

  /// The text of a note in its own words: the title line of [titleSource] when it has one, then the
  /// texts of [origins] exactly as captured, in time order (see [originalWordsNote]).
  static String _ownWordsText(String titleSource, List<SynthesisOriginNote> origins) => originalWordsNote(
      titleSource, [for (final o in [...origins]..sort((a, b) => a.timestamp.compareTo(b.timestamp))) o.cleanedText]);

  /// The thoughts of a session (ids and texts in order), to see whether they changed.
  static String _thoughtKey(SynthesisCluster s) =>
      [for (final o in s.originNotes) '${o.id}\u0000${o.cleanedText}'].join('\u0001');

  /// What a note written in [styleId] from the thoughts of [s] was written from.
  static String _writtenKey(String styleId, SynthesisCluster s) => '$styleId\u0002${_thoughtKey(s)}';

  /// How the ticks of the note a model-written note of [styleId] replaces carry over (FR11.17: ticks
  /// are stored in the note's text). A note edited by hand and a note that needs no model (Original
  /// words, In your own words) are not the model's text: their paths do not carry ticks. Otherwise a
  /// ticked task is kept when [newThoughtsJoined] (nothing was taken away) and dropped when it is not
  /// found in any other rewrite.
  static TickCarry _tickCarry(String styleId, {required bool newThoughtsJoined}) {
    if (styleId == manualStyleId || styleNeedsNoModel(styleId)) return TickCarry.none;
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

/// What one run tells about itself: the step it is in, published to the run's owner, and the words its
/// write turns read.
class _RunSteps {
  final void Function(SynthesisProgress progress) _publish;
  final String _modelFile;
  final DateTime _startedAt;

  /// The words published with every step (`SynthesisProgress.words`): the figure of the start of the run
  /// (the thoughts waiting and those of the notes flagged), until the notes to write are known, then the
  /// words the turns will read.
  int words;

  /// The words of the write and rewrite turns started so far: what a `SynthesisRunRecord` holds. A turn
  /// that is rejected still cost its time, so it counts; a note made without the model reads nothing.
  int wordsRead = 0;

  _RunSteps({required this._publish, required this._modelFile, required this._startedAt, required this.words});

  void report(SynthesisStep step, {int thoughts = 0, int index = 0, int total = 0}) => _publish(SynthesisProgress(
        step: step,
        words: words,
        modelFile: _modelFile,
        startedAt: _startedAt,
        thoughts: thoughts,
        index: index,
        total: total,
      ));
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
  final runner = SynthesisRunner(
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
    onProgress: (progress) => ref.read(synthesisProgressProvider.notifier).set(progress),
    onRunRecorded: (record) => ref.read(synthesisRunHistoryProvider.notifier).record(record),
    isAppInForeground: () => ref.read(appForegroundProvider),
    // Read when a rewrite ends, so the runner does not build the actions up front.
    onRewriteFinished: (id, style, failure) => ref.read(sessionActionsProvider).rewriteFinished(id, style, failure),
    onRunEnded: (result) => ref.read(synthesisRunEndProvider.notifier).ended(result),
    // Read when a reading of the instruction texts ends, not at build: the trigger holds this runner.
    onPreparationEnded: () => ref.read(synthesisTriggerControllerProvider).onPreparationEnded(),
  );
  // The app reads its instruction texts once right after a writing model is downloaded or chosen (Round 8,
  // answer r8-07 of the user). A direct callback, not ref.listen: the download may finish while no screen
  // is mounted, and Riverpod pauses the listeners of a provider nobody watches. The result is of no
  // interest: a preparation that is refused, preempted or failed is not repeated.
  final models = ref.read(modelLibraryControllerProvider.notifier);
  models.onWritingModelReady = () => unawaited(runner.prepareReadings());
  ref.onDispose(() => models.onWritingModelReady = null);
  return runner;
});
