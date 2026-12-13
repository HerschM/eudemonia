import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_item.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_service.dart';
import 'package:eudaemonia/features/capture/application/waited_without_app.dart';
import 'package:eudaemonia/features/capture/capture_status_request.dart';
import 'package:eudaemonia/features/capture/presentation/capture_view_bar.dart';
import 'package:eudaemonia/features/capture/presentation/capture_view_filter.dart';
import 'package:eudaemonia/features/capture/presentation/capture_view_panel.dart';
import 'package:eudaemonia/features/capture/presentation/thought_delete_wording.dart';
import 'package:eudaemonia/features/capture/thought_actions.dart';
import 'package:eudaemonia/features/capture/thought_recording_player.dart';
import 'package:eudaemonia/features/feedback/application/feedback_ask_facts.dart';
import 'package:eudaemonia/features/feedback/application/feedback_ask_store.dart';
import 'package:eudaemonia/features/feedback/domain/feedback_ask.dart';
import 'package:eudaemonia/features/feedback/presentation/feedback_card.dart';
import 'package:eudaemonia/features/hints/application/due_hints.dart';
import 'package:eudaemonia/features/hints/application/hint_store.dart';
import 'package:eudaemonia/features/hints/application/tips_tour.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/hints/presentation/connected_hint_bubble.dart';
import 'package:eudaemonia/features/hints/presentation/tour_hint_bubble.dart';
import 'package:eudaemonia/features/home/application/shell_state.dart';
import 'package:eudaemonia/features/home/presentation/shell_action_bar.dart';
import 'package:eudaemonia/features/models/application/model_library_controller.dart';
import 'package:eudaemonia/features/models/presentation/model_setup_screen.dart';
import 'package:eudaemonia/features/models/presentation/model_setup_texts.dart';
import 'package:eudaemonia/features/notes/audio_playback_controller.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/notes/presentation/thought_card.dart';
import 'package:eudaemonia/features/settings/background_permission_service.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_retry.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/domain/session_numbering.dart';
import 'package:eudaemonia/features/synthesis/presentation/folder_panel.dart';
import 'package:eudaemonia/features/synthesis/presentation/manual_synthesis.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'package:eudaemonia/features/theme/widgets/clipboard_copy.dart';
import 'package:eudaemonia/features/theme/widgets/confirm_delete_dialog.dart';
import 'package:eudaemonia/features/theme/widgets/day_header.dart';
import 'package:eudaemonia/features/theme/widgets/pulse_dots_loader.dart';
import 'package:eudaemonia/features/theme/widgets/read_on_dwell.dart';

/// Stage 1 — Capture: the unfiltered, state-coded stream of raw thoughts.
///
/// Thoughts carry no folder here (folders belong to Synthesis). Machine
/// pipeline status lives in the navigation shell's Pipeline HUD, not on this screen. The record
/// capsule belongs to the shell, so it is on every tab.
/// What a tap on the text of a synthesized thought says (Round 6, decision 14).
/// Round 8, answer r8-04 (2026-12-12): the message says that changes go into the note, and its `Open note`
/// opens the note with its text editor open. It was `This thought is part of a note. Edit the note in
/// Synthesis.`
const String synthesizedThoughtEditNotice = 'This thought is part of a note. Changes go into the note.';

class CaptureScreen extends ConsumerStatefulWidget {
  const CaptureScreen({super.key});

  @override
  ConsumerState<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends ConsumerState<CaptureScreen>
    with WidgetsBindingObserver, AutomaticKeepAliveClientMixin {
  CaptureTriageFilter _triageFilter = CaptureTriageFilter.all;
  CaptureStatusFilter _statusFilter = CaptureStatusFilter.all;

  /// Thoughts that have been listed while Unread or Read is showing. They stay listed after their
  /// read state changes (a thought read while the user looks at it must not vanish); the set is
  /// dropped when a triage filter is picked, and with the screen.
  final Set<int> _keptUnderTriage = {};

  /// The view panel (Show and Status) is laid over the list.
  bool _panelOpen = false;

  /// A hint was dismissed on this screen since it was shown (the tab selected, the app opened): no other
  /// follows until the screen is shown again.
  bool _hintDismissedThisVisit = false;

  /// One per card, for scrolling a thought into view.
  final Map<int, GlobalKey> _cardKeys = {};

  /// Every card is built (not only those near the viewport) while one is being scrolled to.
  bool _buildAllCards = false;
  int? _highlightedId;
  Timer? _highlightTimer;
  final ScrollController _scrollController = ScrollController();
  static const _highlightDuration = Duration(milliseconds: 1500);

  /// The shell swipes between tabs; this one keeps its scroll position and filters while away.
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // A request made before this screen existed (first visit through a Synthesis note's thought).
      if (!mounted) return;
      unawaited(_handleFocusRequest(ref.read(captureFocusRequestProvider)));
      _handleStatusRequest(ref.read(captureStatusRequestProvider));
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _highlightTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(backgroundPermissionStatusProvider);
    }
  }

  /// Merges persisted notes with in-flight and failed queue items into one feed, newest first.
  List<Note> _unifiedThoughts(List<Note> persistedNotes, List<AudioQueueItem> queueItems) {
    final persistedAudioPaths = {
      for (final n in persistedNotes)
        if (n.originalAudioPath != null) n.originalAudioPath!,
    };
    final queueNotes = <Note>[];
    for (final item in queueItems) {
      if (item.status == AudioQueueStatus.completed) continue;
      if (persistedAudioPaths.contains(item.audioFilePath)) continue;

      final isFailed = item.status == AudioQueueStatus.failed;
      queueNotes.add(
        Note(
          originalAudioPath: item.audioFilePath,
          rawText: item.rawTranscript ?? '',
          correctedText: item.correctedText ?? item.rawTranscript ?? '',
          createdAt: item.recordedAt,
          dailySequenceNumber: item.sequenceNumber,
          state: isFailed ? ThoughtState.failed : ThoughtState.enqueued,
          failureReason: isFailed ? (item.errorMessage ?? 'Error processing voice recording.') : null,
          isRead: isFailed,
        )..id = -(int.tryParse(item.id) ?? item.hashCode.abs()),
      );
    }

    return [...queueNotes, ...persistedNotes]
      ..sort((a, b) => (b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0))
          .compareTo(a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0)));
  }

  /// Picking a triage filter (the same one again too) starts a fresh listing.
  void _pickTriageFilter(CaptureTriageFilter filter) {
    setState(() {
      _triageFilter = filter;
      _keptUnderTriage.clear();
    });
  }

  bool _matchesFilters(Note n) =>
      (matchesCaptureTriage(n, _triageFilter) || _keptUnderTriage.contains(n.id)) &&
      matchesCaptureStatus(n, _statusFilter);

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.surfaceElevated,
        duration: const Duration(seconds: 2),
        content: Text(message, style: const TextStyle(color: AppColors.textPrimary)),
      ),
    );
  }

  /// Shows the thoughts of [status] and all of them whatever their seen state: the Show choice is
  /// reset. The request is consumed (Round 8, decision 2: the `View` of a finished run's message).
  void _handleStatusRequest(CaptureStatusFilter? status) {
    if (status == null) return;
    ref.read(captureStatusRequestProvider.notifier).clear();
    setState(() {
      _statusFilter = status;
      _triageFilter = CaptureTriageFilter.all;
      _keptUnderTriage.clear();
      _panelOpen = false;
    });
  }

  /// Brings thought [noteId] into view: it is looked for among all stored thoughts, any filter
  /// that would hide it is reset, its card is scrolled to and glows for a moment. The request is
  /// consumed either way.
  Future<void> _handleFocusRequest(int? noteId) async {
    if (noteId == null) return;
    ref.read(captureFocusRequestProvider.notifier).clear();
    final List<Note> stored;
    try {
      stored = await ref.read(recentNotesProvider.future);
    } catch (_) {
      return;
    }
    if (!mounted) return;
    final target = stored.where((n) => n.id == noteId).firstOrNull;
    if (target == null) {
      _showMessage('That thought no longer exists.');
      return;
    }
    setState(() {
      _panelOpen = false;
      if (!matchesCaptureTriage(target, _triageFilter)) _triageFilter = CaptureTriageFilter.all;
      if (!matchesCaptureStatus(target, _statusFilter)) _statusFilter = CaptureStatusFilter.all;
      _keptUnderTriage.clear();
      _buildAllCards = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_revealCard(noteId)));
  }

  Future<void> _revealCard(int noteId) async {
    final cardContext = _cardKeys[noteId]?.currentContext;
    if (!mounted) return;
    if (cardContext != null && cardContext.mounted) {
      await Scrollable.ensureVisible(
        cardContext,
        alignment: 0.1,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    }
    if (!mounted) return;
    _highlightTimer?.cancel();
    setState(() {
      _buildAllCards = false;
      _highlightedId = noteId;
    });
    _highlightTimer = Timer(_highlightDuration, () {
      if (mounted) setState(() => _highlightedId = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    ref.listen(captureFocusRequestProvider, (_, noteId) => unawaited(_handleFocusRequest(noteId)));
    ref.listen(captureStatusRequestProvider, (_, status) => _handleStatusRequest(status));
    // A step of the tour of the tips that is on this screen starts: the list goes to its top, where the tip's
    // place is (TASK-157). Nothing else of the user's changes.
    ref.listen(tipsTourProvider, (_, tip) {
      if (tip != null && tip.screen == HintScreen.capture) _scrollToTop();
    });
    // Shown again, the screen offers a hint again (one hint per visit, Round 8, decision 10).
    ref.listen(shellTabActiveProvider(ShellTab.capture), (_, active) {
      if (active) setState(() => _hintDismissedThisVisit = false);
    });
    final notesAsync = ref.watch(recentNotesProvider);
    final queueItems = ref.watch(queueItemsProvider);

    // Back closes the view panel before it leaves the screen.
    return PopScope(
      canPop: !_panelOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _panelOpen = false);
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: notesAsync.when(
            skipLoadingOnReload: true,
            data: (persistedNotes) => _buildFeed(_unifiedThoughts(persistedNotes, queueItems)),
            loading: () => const Center(child: PulseDotsLoader()),
            error: (err, stack) => Center(
              child: Text('Error: $err', style: const TextStyle(color: AppColors.textSecondary)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFeed(List<Note> allThoughts) {
    final displayed = allThoughts.where(_matchesFilters).toList();
    if (_triageFilter != CaptureTriageFilter.all) _keptUnderTriage.addAll(displayed.map((n) => n.id));

    // Flatten day headers and cards into one lazily built list.
    final rows = <Object>[];
    String? currentDay;
    for (final note in displayed) {
      final day = dayHeaderLabel(note.createdAt);
      if (day != currentDay) {
        currentDay = day;
        rows.add(day);
      }
      rows.add(note);
    }

    _cardKeys.removeWhere((id, _) => !allThoughts.any((n) => n.id == id));

    // The hint about a thought (Round 8, decision 10) sits under the newest listed thought that has
    // its text, and is due once Capture holds one. After it, the hint about the app having been closed
    // (answers r8-06 and r8-03), when this start of the app found thoughts that had waited for it.
    //
    // While the tour of the tips is on (TASK-157) no ordinary hint is shown or dismissed here: a tip of this
    // screen is shown at the same place whatever was dismissed, or at the top of the list when no listed
    // thought has its text; a tip of the other screen shows nothing here.
    final tour = ref.watch(tipsTourProvider);
    final tourBubble = tour != null && tour.screen == HintScreen.capture ? TourHintBubble(tip: tour) : null;
    final dismissedHints = ref.watch(dismissedHintsProvider);
    final waitedWithoutApp = ref.watch(waitedWithoutAppProvider).value ?? 0;
    final hint = tour != null
        ? null
        : dueCaptureHint(
            dismissed: dismissedHints,
            thoughtsWithText: allThoughts.where(_hasText).length,
            waitedWithoutApp: waitedWithoutApp,
            hintDismissedThisVisit: _hintDismissedThisVisit,
          );
    // The card that asks for feedback (TASK-161) takes the place of this screen's hint, and only when there is no
    // hint to show: not before the dismissed hints are read (a hint may be due), not in a visit in which a hint
    // was dismissed, not during the tour. What it counts, and whether a thought is being recorded or transcribed
    // (then it waits, TASK-164), both screens take from the same facts. The facts are only looked at while the
    // card can still be due: once it was answered nothing counts thoughts or waits after a recording for it.
    final feedbackAnswered = ref.watch(feedbackAskAnsweredProvider);
    final askFacts = feedbackAnswered == false ? ref.watch(feedbackAskFactsProvider) : null;
    final feedbackDue = askFacts != null &&
        feedbackAskDue(
          thoughtsWithText: askFacts.thoughtsWithText,
          captureBusy: askFacts.captureBusy,
          answered: feedbackAnswered,
          hintDue: hint != null || !dismissedHints.loaded,
          hintDismissedThisVisit: _hintDismissedThisVisit,
          tourRunning: tour != null,
        );
    final newestWithText = displayed.where(_hasText).firstOrNull?.id;
    final hintNoteId = hint == null && tourBubble == null && !feedbackDue ? null : newestWithText;
    final tourAtTop = tourBubble != null && newestWithText == null ? tourBubble : null;

    final list = ListView.builder(
      controller: _scrollController,
      // While a thought is scrolled to, all cards exist so it can be found wherever it is.
      scrollCacheExtent: _buildAllCards ? const ScrollCacheExtent.pixels(1e7) : null,
      // Bottom padding keeps the last card clear of the floating capsule.
      padding: EdgeInsets.fromLTRB(16, 12, 16, shellActionBarClearanceOf(context) + 20),
      itemCount: rows.length + 2,
      itemBuilder: (context, index) {
        if (index == 0) return _buildHeader(tourAtTop: tourAtTop);
        if (index == rows.length + 1) {
          return displayed.isEmpty ? _buildEmptyState(allThoughts.isEmpty) : const SizedBox.shrink();
        }
        final row = rows[index - 1];
        if (row is! Note) return DayHeader(label: row as String);
        return _buildCard(
          row,
          hint: row.id != hintNoteId
              ? null
              : tourBubble ??
                  (hint == null
                      ? const FeedbackCard()
                      : ConnectedHintBubble(
                          key: ValueKey(hint),
                          hint: hint,
                          onDismissed: () => setState(() => _hintDismissedThisVisit = true),
                        )),
        );
      },
    );

    final counts = CaptureViewCounts.of(allThoughts, triage: _triageFilter, statusFilter: _statusFilter);
    return Column(
      children: [
        CaptureViewBar(
          title: captureViewTitle(_triageFilter, _statusFilter),
          onTap: () => setState(() => _panelOpen = !_panelOpen),
        ),
        Expanded(
          child: FolderPanelOverlay(
            open: _panelOpen,
            onDismiss: () => setState(() => _panelOpen = false),
            panel: CaptureViewPanel(
              triage: _triageFilter,
              status: _statusFilter,
              counts: counts,
              onTriageChanged: _pickTriageFilter,
              onStatusChanged: (f) => setState(() => _statusFilter = f),
            ),
            child: list,
          ),
        ),
      ],
    );
  }

  /// The banners above the thoughts and, when [tourAtTop] is given (a tip of the tour, and no listed thought
  /// has its text to carry it), that tip's bubble.
  Widget _buildHeader({Widget? tourAtTop}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildPermissionBanner(),
        _buildSpeechModelBanner(),
        const SizedBox(height: 8),
        if (tourAtTop != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: tourAtTop),
      ],
    );
  }

  /// Takes the list to its top, where every tip of the tour has its place.
  void _scrollToTop() {
    if (!_scrollController.hasClients || _scrollController.offset <= 0) return;
    unawaited(_scrollController.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut));
  }

  /// Ambient warning shown while capture is not ready: the microphone first, then the
  /// notification permission that carries the lock-screen Record button.
  Widget _buildPermissionBanner() {
    final permAsync = ref.watch(backgroundPermissionStatusProvider);
    final permService = ref.watch(backgroundPermissionServiceProvider);
    return permAsync.maybeWhen(
      data: (status) {
        final String message;
        final String action;
        final Future<void> Function() onAction;
        if (!status.isMicrophoneGranted) {
          message = 'Microphone access is needed to capture thoughts.';
          action = 'Allow';
          onAction = permService.requestMicrophone;
        } else if (!status.needsNotificationAttention) {
          // Nothing is missing, or the user switched the Record button off in Settings (their choice).
          return const SizedBox.shrink();
        } else if (!status.areNotificationsEnabled) {
          message = 'Notifications are off, so the Record button on your lock screen is hidden.';
          action = 'Turn on';
          onAction = permService.requestNotifications;
        } else if (status.notificationBlock != CaptureNotificationBlock.none) {
          // Turned off from the notification itself: only Android's own page can turn it back on.
          message = 'Android is hiding the Record notification.';
          action = 'Open settings';
          onAction = permService.openCaptureNotificationSettings;
        } else {
          return const SizedBox.shrink();
        }
        return Container(
          key: const Key('capture_readiness_banner'),
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.accentWarning.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.accentWarning.withValues(alpha: 0.5)),
          ),
          child: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: AppColors.accentWarning),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: AppColors.accentWarning,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  backgroundColor: AppColors.accentWarning.withValues(alpha: 0.18),
                  foregroundColor: AppColors.accentWarning,
                ),
                child: Text(action, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                onPressed: () async {
                  await onAction();
                  ref.invalidate(backgroundPermissionStatusProvider);
                },
              ),
            ],
          ),
        );
      },
      orElse: () => const SizedBox.shrink(),
    );
  }

  /// Shown while the speech model is missing: recordings are kept and transcribed once it is
  /// downloaded (FR16.2), and the banner is the way to start that download.
  Widget _buildSpeechModelBanner() {
    final availability = ref.watch(speechModelAvailabilityProvider);
    if (availability.isReady) return const SizedBox.shrink();
    final downloading = availability.kind == ModelAvailabilityKind.downloading;
    final message = switch (availability.kind) {
      ModelAvailabilityKind.downloading =>
        'Downloading speech model… ${(availability.fraction * 100).floor()}%',
      ModelAvailabilityKind.paused => describeModelReason(availability.reason, failed: false),
      ModelAvailabilityKind.verifying => 'Checking speech model…',
      _ => 'Speech model needed to turn recordings into text.',
    };
    return Container(
      key: const Key('capture_speech_model_banner'),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.accentAI.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.accentAI.withValues(alpha: 0.3)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => openModelSetup(Navigator.of(context)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(Icons.download_for_offline_outlined, color: AppColors.accentAI),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    message,
                    style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ),
                if (!downloading) ...[
                  const SizedBox(width: 8),
                  const Text(
                    'Set up',
                    key: Key('capture_speech_model_setup'),
                    style: TextStyle(color: AppColors.accentAction, fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool hasNoThoughtsAtAll) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Text(
        hasNoThoughtsAtAll
            ? 'No thoughts yet.\nTap the mic below, the Record button in your notifications, or the home-screen widget.'
            : 'No thoughts matching active filters',
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.textTertiary, fontSize: 13),
      ),
    );
  }

  /// Plays or pauses a recording. A stored, transcribed thought whose file is no longer on the
  /// phone (e.g. after a restore from a backup) says so and shows the "no longer kept" marker from
  /// then on; a recording the queue still holds is played directly.
  Future<void> _playRecording(Note note, String audioPath, {required bool isPersisted}) async {
    final transcribed = note.state == ThoughtState.processed || note.state == ThoughtState.synthesized;
    if (!isPersisted || !transcribed) {
      await ref.read(audioPlaybackControllerProvider.notifier).togglePlayback(audioPath);
      return;
    }
    final played = await ref.read(thoughtRecordingPlayerProvider).toggle(note);
    if (played || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('This recording is no longer on this phone.'),
      ),
    );
  }

  /// A thought whose text is stored: transcribed (or written) and not a recording still being worked on.
  bool _hasText(Note n) => thoughtHasText(n);

  /// The card of [note], with [hint] (the bubble of the hint due on Capture) directly under it.
  Widget _buildCard(Note note, {Widget? hint}) {
    final playbackState = ref.watch(audioPlaybackControllerProvider);
    final audioPath = note.originalAudioPath;
    final hasAudio = audioPath != null && audioPath.isNotEmpty;
    final isPersisted = note.id > 0;

    String? sessionLabel;
    if (note.state == ThoughtState.synthesized) {
      ref.watch(synthesisRepositoryProvider);
      final session = ref.read(synthesisRepositoryProvider.notifier).sessionOfThought(note.id);
      if (session != null) {
        sessionLabel = sessionReferenceLabel(session, relativeTo: note.createdAt ?? session.sessionStart);
      }
    }

    Future<void> markRead() async {
      if (note.isRead || !isPersisted) return;
      await ref.read(notesRepositoryProvider).markAsRead(note.id);
    }

    final card = ThoughtCard(
      key: ValueKey(note.id),
      note: note,
      sequenceNumber: note.dailySequenceNumber,
      synthesizedSessionLabel: sessionLabel,
      onOpenSession: note.state == ThoughtState.synthesized ? () => _openSession(note) : null,
      onTapSynthesizedText: note.state == ThoughtState.synthesized ? () => _explainSynthesizedEdit(note) : null,
      isPlaying: playbackState.isPlaying && playbackState.currentlyPlayingPath == audioPath,
      onPlayAudio: hasAudio ? () => _playRecording(note, audioPath, isPersisted: isPersisted) : null,
      onEdit: (newText) async {
        if (!isPersisted) return;
        await ref.read(thoughtActionsProvider).editText(note, newText);
      },
      onCopy: (text) => copyToClipboard(context, text),
      onDelete: () async {
        // Tells the user what else goes with the thought: the note written from it.
        final session = isPersisted ? ref.read(synthesisRepositoryProvider.notifier).sessionOfThought(note.id) : null;
        final confirmed = await confirmDelete(
          context,
          question: deleteThoughtQuestion(note.dailySequenceNumber),
          consequence: describeThoughtDeleteConsequence(
            session: session,
            noteId: note.id,
            thoughtCreatedAt: note.createdAt,
          ),
        );
        if (!confirmed || !mounted) return;
        if (isPersisted) {
          await ref.read(thoughtActionsProvider).delete(note);
        } else if (hasAudio) {
          await ref.read(audioQueueServiceProvider).removeItemByAudioPath(audioPath);
        }
      },
      onRetry: () => ref.read(audioQueueServiceProvider).retryFailed(),
      onRetrySynthesis: isSynthesisFailed(note) && isPersisted ? () => unawaited(_retrySynthesis(note)) : null,
      onTap: markRead,
      highlighted: _highlightedId == note.id,
    );
    // A thought is also read once it has stayed on screen for a while (while this tab is in front).
    return KeyedSubtree(
      key: _cardKeys.putIfAbsent(note.id, () => GlobalKey(debugLabel: 'thought_${note.id}')),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReadOnDwell(
            key: ValueKey('dwell_${note.id}'),
            enabled: isPersisted && !note.isRead,
            active: ref.watch(shellTabActiveProvider(ShellTab.capture)),
            onRead: markRead,
            child: card,
          ),
          if (hint != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: hint),
        ],
      ),
    );
  }

  /// `Try again` on a thought Synthesis could not write (Round 8, decision 4): it waits again, then a
  /// manual run is asked for, as `Synthesize Now` does.
  Future<void> _retrySynthesis(Note note) async {
    await ref.read(synthesisRetryProvider).retryThought(note.id);
    if (!mounted) return;
    await startManualSynthesis(context);
  }

  /// A synthesized thought is edited in its note (Round 6, decision 14): a tap on its text says so,
  /// floating clear of the bottom bubbles, and offers to open the note.
  void _explainSynthesizedEdit(Note note) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        key: const Key('synthesized_edit_notice'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.surfaceElevated,
        duration: const Duration(seconds: 4),
        content: const Text(synthesizedThoughtEditNotice, style: TextStyle(color: AppColors.textPrimary)),
        action: SnackBarAction(
          key: const Key('synthesized_edit_open_note'),
          label: 'Open note',
          textColor: AppColors.accentAction,
          onPressed: () => _openSession(note, editText: true),
        ),
      ),
    );
  }

  /// The session number on a synthesized thought opens that note in the Synthesis tab; with [editText]
  /// (`Open note` of the message about a thought that is part of a note) its text editor opens too.
  void _openSession(Note note, {bool editText = false}) {
    final session = ref.read(synthesisRepositoryProvider.notifier).sessionOfThought(note.id);
    if (session == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: AppColors.surfaceElevated,
          duration: Duration(seconds: 2),
          content: Text('That note no longer exists.', style: TextStyle(color: AppColors.textPrimary)),
        ),
      );
      return;
    }
    ref.read(synthesisFocusRequestProvider.notifier).request(session.clusterId, editText: editText);
  }
}
