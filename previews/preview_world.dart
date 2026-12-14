import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:permission_handler/permission_handler.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/core/platform/external_link_opener.dart';
import 'package:eudaemonia/core/platform/mail_composer.dart';
import 'package:eudaemonia/core/platform/synthesis_wake_scheduler.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_service.dart';
import 'package:eudaemonia/features/ai_processing/llm_config.dart';
import 'package:eudaemonia/features/ai_processing/model_lifecycle_manager.dart';
import 'package:eudaemonia/features/ai_processing/prompt_readings_setup.dart';
import 'package:eudaemonia/features/capture/capture_inbox_ingestor.dart';
import 'package:eudaemonia/features/capture/native_capture_channel.dart';
import 'package:eudaemonia/features/capture/recording_retention.dart';
import 'package:eudaemonia/features/capture/recording_retention_settings.dart';
import 'package:eudaemonia/features/capture/thought_recording_player.dart';
import 'package:eudaemonia/features/capture/written_note_capture.dart';
import 'package:eudaemonia/features/feedback/application/feedback_ask_store.dart';
import 'package:eudaemonia/features/hints/application/hint_store.dart';
import 'package:eudaemonia/features/introduction/application/introduction_settings.dart';
import 'package:eudaemonia/features/models/application/model_settings.dart';
import 'package:eudaemonia/features/models/data/model_files_channel.dart';
import 'package:eudaemonia/features/models/domain/model_availability.dart';
import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import 'package:eudaemonia/features/notices/application/notice_log_store.dart';
import 'package:eudaemonia/features/notes/audio_playback_controller.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/settings/android_backup_settings.dart';
import 'package:eudaemonia/features/settings/background_permission_service.dart';
import 'package:eudaemonia/features/settings/system_telemetry_service.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_run_history.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_settings.dart';
import 'package:eudaemonia/features/synthesis/data/journal_default_flag_store.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/presentation/notes_view_prefs.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_run_line.dart' show synthesisRunClockProvider;
import 'preview_fakes.dart';
import 'preview_stores.dart';
import 'store_listing_data.dart';
import 'synthesis_preview_data.dart';

/// One state of the On-device models screen: the phone's memory and where each download stands.
class PreviewModelScenario {
  final String label;
  final int totalRamMb;
  final Map<String, ModelAvailability> availability;
  final String? selectedLanguageModelId;

  const PreviewModelScenario({
    required this.label,
    required this.totalRamMb,
    this.availability = const {},
    this.selectedLanguageModelId,
  });

  /// The five states the model setup screen must handle (FR16).
  static List<PreviewModelScenario> get all {
    final speech = ModelCatalogue.parakeetV2;
    final big = ModelCatalogue.qwen3_4b;
    ModelAvailability ready(ModelSpec m) =>
        ModelAvailability(ModelAvailabilityKind.ready, downloadedBytes: m.totalBytes, totalBytes: m.totalBytes);
    return [
      const PreviewModelScenario(label: 'Nothing downloaded', totalRamMb: 7600),
      PreviewModelScenario(
        label: 'Speech downloading',
        totalRamMb: 7600,
        availability: {
          speech.id: ModelAvailability(
            ModelAvailabilityKind.downloading,
            downloadedBytes: 312000000,
            totalBytes: speech.totalBytes,
          ),
        },
      ),
      PreviewModelScenario(
        label: '4B ready and in use',
        totalRamMb: 7600,
        availability: {speech.id: ready(speech), big.id: ready(big)},
        selectedLanguageModelId: big.id,
      ),
      PreviewModelScenario(
        label: 'Phone too small for 4B',
        totalRamMb: 5600,
        availability: {speech.id: ready(speech)},
      ),
      PreviewModelScenario(
        label: 'No model fits',
        totalRamMb: 3600,
        availability: {speech.id: ready(speech)},
      ),
    ];
  }
}

/// What a preview entry starts with: the phone the production app believes it runs on. Everything
/// else about the app is production code.
class PreviewWorldSpec {
  /// The thoughts, notes and recordings of `SynthesisPreviewData`; none when false (a fresh install).
  final bool withData;
  final bool introductionSeen;
  final bool setupShown;
  final int totalRamMb;

  /// Where each model stands, by model id.
  final Map<String, ModelAvailability> models;
  final String? selectedSpeechModelId;
  final String? selectedLanguageModelId;
  final PermissionStatus microphone;
  final PermissionStatus notifications;

  /// A Synthesis run holds the model from the start, frozen at `Writing note 2 of 3` with the time
  /// so far at 1:10 (`PreviewFrozenRun`): to look at a run without waiting for one.
  final bool frozenRun;

  /// The app is reading its instruction texts into the writing model (Round 8, answer r8-07 of the
  /// user), frozen at the third of four texts with the time so far at 0:45 (`PreviewFrozenRun.reading`):
  /// to look at what the model setup screen says meanwhile without waiting two minutes.
  final bool frozenReading;
  /// A user who has just begun (`SynthesisPreviewData.freshUser`: two thoughts waiting, no note) and has
  /// dismissed no hint, so that each hint of Round 8, decision 10 shows at its moment. Otherwise
  /// every hint is dismissed: the app is the app of a user who has seen them all.
  final bool freshUser;

  /// How many thoughts had waited for the app when it started (what native code tells as `waitedWithoutApp`):
  /// above 0 shows the hint about the app having been closed (Round 8, answers r8-06 and r8-03).
  final int waitedWithoutApp;

  /// A user who has captured more than twenty thoughts, has seen every hint and has not answered the card that
  /// asks for feedback (TASK-161): `SynthesisPreviewData.feedbackAsk()`, no note yet, so the app opens on Thoughts
  /// and the card shows under the newest thought; with [feedbackAskOnNotes] the thoughts and notes of the
  /// populated app. Otherwise the card is answered: the app of a user who has seen it.
  final bool feedbackAskPending;

  /// The user of [feedbackAskPending] has notes (`SynthesisPreviewData.feedbackAskWithNotes()`), so the app opens
  /// on Notes and the card shows at the top of the list (TASK-164).
  final bool feedbackAskOnNotes;

  /// The app of the store listing's pictures (the user, 2026-12-14): it holds the introduction's example and
  /// nothing else (`StoreListingData`), with the folders of a new install, no message and no earlier run.
  final bool storeListing;

  /// The app of [storeListing] with a second note, of the day before, so that `Merge` shows among the actions of
  /// a note (the user, 2026-12-14: "add a small note so that we can see the merge option"). For that one picture.
  final bool storeListingSecondNote;

  const PreviewWorldSpec({
    this.withData = true,
    this.introductionSeen = true,
    this.setupShown = true,
    this.totalRamMb = 7600,
    this.models = const {},
    this.selectedSpeechModelId,
    this.selectedLanguageModelId,
    this.microphone = PermissionStatus.granted,
    this.notifications = PermissionStatus.granted,
    this.frozenRun = false,
    this.frozenReading = false,
    this.freshUser = false,
    this.waitedWithoutApp = 0,
    this.feedbackAskPending = false,
    this.feedbackAskOnNotes = false,
    this.storeListing = false,
    this.storeListingSecondNote = false,
  });

  /// The app as it is in use: thoughts and notes, the speech model and the 4B writing model ready.
  static PreviewWorldSpec populated({bool frozenRun = false}) {
    final speech = ModelCatalogue.parakeetV2;
    final writing = ModelCatalogue.qwen3_4b;
    ModelAvailability ready(ModelSpec m) =>
        ModelAvailability(ModelAvailabilityKind.ready, downloadedBytes: m.totalBytes, totalBytes: m.totalBytes);
    return PreviewWorldSpec(
      models: {speech.id: ready(speech), writing.id: ready(writing)},
      selectedSpeechModelId: speech.id,
      selectedLanguageModelId: writing.id,
      frozenRun: frozenRun,
    );
  }

  /// The app of a user with more than twenty thoughts, the models ready and every hint seen, whose card that asks
  /// for feedback has not been answered (the `feedback card` entries, TASK-161): with no note, or with
  /// [onNotes] the notes of the populated app (TASK-164).
  static PreviewWorldSpec feedbackCard({bool onNotes = false}) {
    final speech = ModelCatalogue.parakeetV2;
    final writing = ModelCatalogue.qwen3_4b;
    ModelAvailability ready(ModelSpec m) =>
        ModelAvailability(ModelAvailabilityKind.ready, downloadedBytes: m.totalBytes, totalBytes: m.totalBytes);
    return PreviewWorldSpec(
      models: {speech.id: ready(speech), writing.id: ready(writing)},
      selectedSpeechModelId: speech.id,
      selectedLanguageModelId: writing.id,
      feedbackAskPending: true,
      feedbackAskOnNotes: onNotes,
    );
  }

  /// The app the store listing's pictures are taken from (the `store listing` entries): the models ready, every
  /// hint seen, the card that asks for feedback answered, and the one example of the introduction as its data;
  /// with [secondNote], a second note beside it.
  static PreviewWorldSpec storeListingPictures({bool secondNote = false}) {
    final speech = ModelCatalogue.parakeetV2;
    final writing = ModelCatalogue.qwen3_4b;
    ModelAvailability ready(ModelSpec m) =>
        ModelAvailability(ModelAvailabilityKind.ready, downloadedBytes: m.totalBytes, totalBytes: m.totalBytes);
    return PreviewWorldSpec(
      models: {speech.id: ready(speech), writing.id: ready(writing)},
      selectedSpeechModelId: speech.id,
      selectedLanguageModelId: writing.id,
      storeListing: true,
      storeListingSecondNote: secondNote,
    );
  }

  /// The app of a user who has just begun, with the writing model ready and no hint dismissed (the
  /// `hints` entry): two thoughts wait and no note exists, `Synthesize Now` writes the first.
  static PreviewWorldSpec hints() {
    final speech = ModelCatalogue.parakeetV2;
    final writing = ModelCatalogue.qwen3_4b;
    ModelAvailability ready(ModelSpec m) =>
        ModelAvailability(ModelAvailabilityKind.ready, downloadedBytes: m.totalBytes, totalBytes: m.totalBytes);
    return PreviewWorldSpec(
      models: {speech.id: ready(speech), writing.id: ready(writing)},
      selectedSpeechModelId: speech.id,
      selectedLanguageModelId: writing.id,
      freshUser: true,
      // The app was swiped away with two thoughts waiting: the hint about it comes after the first thought's.
      waitedWithoutApp: 2,
    );
  }

  /// The app as it is in use, with a Synthesis run held at `Writing note 2 of 3`.
  static PreviewWorldSpec synthesisRun() => populated(frozenRun: true);

  /// A fresh install: the introduction first, then an empty app with no model and no permission.
  static const PreviewWorldSpec firstLaunch = PreviewWorldSpec(
    withData: false,
    introductionSeen: false,
    setupShown: false,
    microphone: PermissionStatus.denied,
    notifications: PermissionStatus.denied,
  );

  /// The model setup screen on a phone with the speech model and the 4B ready and in use, while the app
  /// reads its instruction texts into the 4B.
  static PreviewWorldSpec modelSetupReading() {
    final speech = ModelCatalogue.parakeetV2;
    final writing = ModelCatalogue.qwen3_4b;
    ModelAvailability ready(ModelSpec m) =>
        ModelAvailability(ModelAvailabilityKind.ready, downloadedBytes: m.totalBytes, totalBytes: m.totalBytes);
    return PreviewWorldSpec(
      withData: false,
      models: {speech.id: ready(speech), writing.id: ready(writing)},
      selectedSpeechModelId: speech.id,
      selectedLanguageModelId: writing.id,
      frozenReading: true,
    );
  }

  /// The model setup screen on a phone in [scenario].
  static PreviewWorldSpec modelSetup(PreviewModelScenario scenario) => PreviewWorldSpec(
        withData: false,
        totalRamMb: scenario.totalRamMb,
        models: scenario.availability,
        selectedLanguageModelId: scenario.selectedLanguageModelId,
      );
}

/// The container the production app runs in inside the preview: every service that would reach
/// the phone (microphone, models, database, native channels, shared preferences, the network) is
/// replaced by a stand-in from `preview_fakes.dart` and `preview_stores.dart`, and the stores of
/// notes and notes' sessions are filled with the mock data. The first launch is real: the
/// introduction decides, from the in-memory settings, whether it comes first.
class PreviewWorld {
  PreviewWorld._();

  static Future<ProviderContainer> create(PreviewWorldSpec spec) async {
    final data = !spec.withData
        ? null
        : spec.storeListing
            ? StoreListingData.build(secondNote: spec.storeListingSecondNote)
            : spec.freshUser
            ? SynthesisPreviewData.freshUser()
            : spec.feedbackAskPending
                ? (spec.feedbackAskOnNotes ? SynthesisPreviewData.feedbackAskWithNotes() : SynthesisPreviewData.feedbackAsk())
                : SynthesisPreviewData.build();
    final frozenRun = spec.frozenRun || spec.frozenReading ? PreviewFrozenRun() : null;
    final container = ProviderContainer(overrides: overrides(spec, data, frozenRun));
    if (data != null) {
      final notes = container.read(notesRepositoryProvider);
      for (final thought in data.thoughts) {
        await notes.saveNote(thought);
      }
      publishQueue(
        data.queue,
        queue: container.read(queueItemsProvider.notifier),
        pending: container.read(pendingQueueCountProvider.notifier),
        failed: container.read(failedQueueCountProvider.notifier),
      );
    }
    if (frozenRun != null) {
      container.read(synthesisRunningProvider.notifier).setRunning(true);
      container.read(synthesisProgressProvider.notifier).set(spec.frozenReading ? frozenRun.reading : frozenRun.progress);
    }
    return container;
  }

  static List<Override> overrides(PreviewWorldSpec spec, PreviewDataSet? data, [PreviewFrozenRun? frozenRun]) {
    final permissions = PreviewPermissionGateway(microphone: spec.microphone, notification: spec.notifications);
    final clock = PreviewClock(newest: data?.newest);
    // A user who has just begun, or who has thoughts and no note yet, has no messages and no runs behind them.
    // The store listing's pictures hold the one example: no message and no earlier run either.
    final nothingYet = data == null || spec.freshUser || data.notes.isEmpty || spec.storeListing;
    return [
      appLoggerProvider.overrideWithValue(PreviewLogger()),

      // Settings stores, in memory.
      folderStoreProvider.overrideWithValue(
        PreviewFolderStore(spec.storeListing ? StoreListingData.folders : SynthesisPreviewData.folders),
      ),
      modelSettingsStoreProvider.overrideWithValue(PreviewModelSettingsStore(ModelSettings(
        selectedSpeechModelId: spec.selectedSpeechModelId,
        selectedLanguageModelId: spec.selectedLanguageModelId,
        setupShown: spec.setupShown,
      ))),
      introductionSettingsStoreProvider.overrideWithValue(PreviewIntroductionSettingsStore(seen: spec.introductionSeen)),
      synthesisSettingsStoreProvider.overrideWithValue(PreviewSynthesisSettingsStore()),
      notesViewPrefsStoreProvider.overrideWithValue(PreviewNotesViewPrefsStore()),
      // The hints dismissed: all of them, but for the entry that shows them one after the other.
      dismissedHintsStoreProvider.overrideWithValue(PreviewDismissedHintsStore(dismissedAll: !spec.freshUser)),
      // The card that asks for feedback: answered, but for the entry that shows it.
      feedbackAskStoreProvider.overrideWithValue(PreviewFeedbackAskStore(answered: !spec.feedbackAskPending)),
      androidBackupStoreProvider.overrideWithValue(PreviewAndroidBackupStore()),
      recordingRetentionStoreProvider.overrideWithValue(PreviewRecordingRetentionStore()),
      // The list of messages: a rewrite and a run that failed, in memory (never shared preferences); none
      // for a user who has just begun.
      noticeLogStoreProvider.overrideWithValue(
        PreviewNoticeLogStore(nothingYet ? const [] : SynthesisPreviewData.messages(data)),
      ),
      // The one-time switch of the Journal folder to its default style has nothing to do on the
      // mock folders and must not read shared preferences: the flag is in memory and already set.
      journalDefaultFlagStoreProvider.overrideWithValue(InMemoryJournalDefaultFlagStore(done: true)),

      // The kept readings of the language model's prompts: `main()` names a cache directory for
      // them, the preview names none, so nothing is kept, and the cleaner that deletes them when a
      // model is deleted in the model setup screen deletes nothing, whatever the configuration.
      llmConfigProvider.overrideWith(() => LLMConfigNotifier(const LLMConfig())),
      promptReadingsCleanerProvider.overrideWithValue(() async {}),

      // The notes of Synthesis. The thoughts of Capture are stored in the in-memory repository by [create].
      synthesisRepositoryProvider.overrideWith(() => SynthesisRepository(data?.notes ?? const [])),
      synthesisRunnerProvider.overrideWith((ref) => PreviewSynthesisRunner(ref)),
      // What the phone has learned of how long its runs take (Round 8, decision 12): a dozen invented
      // runs in memory, none on a fresh install (never shared preferences). A frozen run's clock
      // stands still, so the time so far of the picture is the same whenever it is looked at.
      synthesisRunHistoryStoreProvider.overrideWithValue(
        InMemorySynthesisRunHistoryStore(nothingYet ? const [] : SynthesisPreviewData.runHistory()),
      ),
      if (frozenRun != null) synthesisRunClockProvider.overrideWithValue(() => frozenRun.now),

      // Capture: the recorder, what becomes of a recording, the permissions it needs.
      nativeCaptureChannelProvider.overrideWithValue(PreviewNativeCaptureChannel(waited: spec.waitedWithoutApp)),
      captureInboxIngestorProvider.overrideWith((ref) => PreviewCaptureInboxIngestor(ref, clock)),
      audioQueueServiceProvider.overrideWith((ref) => PreviewAudioQueueService(ref)),
      modelLifecycleManagerProvider.overrideWithValue(PreviewModelLifecycleManager()),
      runtimePermissionGatewayProvider.overrideWithValue(permissions),
      backgroundPermissionServiceProvider.overrideWithValue(PreviewBackgroundPermissionService(permissions)),
      writtenNoteCaptureProvider.overrideWith((ref) {
        final notes = ref.watch(notesRepositoryProvider);
        return WrittenNoteCapture(
          notes: notes,
          nextSequenceNumber: (day) => nextDailyNumber(ref, day),
          onSaved: () {},
          now: clock.now,
        );
      }),
      thoughtRecordingPlayerProvider.overrideWith(
        (ref) => ThoughtRecordingPlayer(
          notes: ref.watch(notesRepositoryProvider),
          togglePlayback: (path) => ref.read(audioPlaybackControllerProvider.notifier).togglePlayback(path),
          // The mock recordings have no file: they are taken to be on the phone.
          exists: (_) async => true,
        ),
      ),
      recordingRetentionServiceProvider.overrideWith(
        (ref) => RecordingRetentionService(
          notes: ref.watch(notesRepositoryProvider),
          busyAudioPaths: () => const {},
          playingAudioPath: () => null,
          now: DateTime.now,
          fileSize: (_) async => 1920000,
          deleteFile: (_) async {},
        ),
      ),

      // The models: files, downloads and the phone's memory.
      modelFilesChannelProvider.overrideWithValue(
        PreviewModelFilesChannel(totalRamMb: spec.totalRamMb, availability: spec.models),
      ),

      // Settings and the pipeline sheet.
      systemTelemetryServiceProvider.overrideWithValue(const PreviewSystemTelemetryService()),
      externalLinkOpenerProvider.overrideWithValue(const PreviewExternalLinkOpener()),
      mailComposerProvider.overrideWithValue(const PreviewMailComposer()),
      // Automatic synthesis asks Android to wake the app for its next check; the sandbox has no Android.
      synthesisWakeSchedulerProvider.overrideWithValue(const PreviewSynthesisWakeScheduler()),
    ];
  }
}
