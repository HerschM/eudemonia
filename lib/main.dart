import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'features/ai_processing/audio_queue_service.dart';
import 'features/ai_processing/llm_config.dart';
import 'features/ai_processing/prompt_readings_setup.dart';
import 'features/capture/application/waiting_for_app_reporter.dart';
import 'features/capture/capture_controller.dart';
import 'features/capture/capture_inbox_ingestor.dart';
import 'features/capture/capture_resume_scanner.dart';
import 'features/capture/native_capture_channel.dart';
import 'features/capture/written_note_inbox_ingestor.dart';
import 'features/capture/recording_retention.dart';
import 'features/capture/recording_retention_settings.dart';
import 'features/home/presentation/first_run_gate.dart';
import 'features/models/application/model_library_controller.dart';
import 'features/notes/application/read_state_migration.dart';
import 'features/notes/data/notes_repository.dart';
import 'features/notices/application/notice_sources.dart';
import 'features/settings/background_permission_service.dart';
import 'features/settings/model_credits.dart';
import 'features/synthesis/application/synthesis_failure_reset.dart';
import 'features/synthesis/application/synthesis_trigger_controller.dart';
import 'features/theme/app_theme.dart';
import 'core/database/app_database.dart';
import 'core/logger/app_logger.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerModelCredits();

  // One database instance backs every repository.
  final database = await openAppDatabase();
  // The language model's readings of the fixed instruction texts are kept in the cache directory
  // between synthesis runs (user decision 2026-12-07). Resolved here, before any provider reads
  // the configuration, so that nothing that holds a model is ever rebuilt by it.
  final llmConfig = await withPromptReadingsInCache(const LLMConfig());
  final container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(database),
      llmConfigProvider.overrideWith(() => LLMConfigNotifier(llmConfig)),
    ],
  );
  if (llmConfig.promptReadingsDirectory == null) {
    container.read(appLoggerProvider).warning('[LLMService] No cache directory: prompt readings are not kept.');
  }

  // Native capture events must be handled even before any screen is mounted.
  container.read(captureControllerProvider);
  final captureSync = container.read(captureControllerProvider.notifier).startupSync;

  // Recordings saved while the app was in the background are ingested on return to the foreground.
  CaptureResumeScanner(
    onResumed: () => container.read(captureInboxIngestorProvider).ingestPending(),
  ).start();

  // Notes typed in the native compose window (the notification's and the widget's pen) wait in their
  // own inbox. They are saved after the capture sync (so the queue's numbering is loaded), at startup,
  // on every return to the foreground and when native says one was just saved; runs never overlap.
  final writtenNotes = container.read(writtenNoteInboxIngestorProvider);
  Future<void> ingestWrittenNotes() => captureSync.then((_) => writtenNotes.ingestPending());
  unawaited(ingestWrittenNotes());
  CaptureResumeScanner(onResumed: ingestWrittenNotes).start();
  container.read(nativeCaptureChannelProvider).setWrittenNoteListener(() => unawaited(ingestWrittenNotes()));

  // Model downloads go on while the app is away; read their state again on return (FR16.1).
  container.read(modelLibraryControllerProvider);
  CaptureResumeScanner(
    onResumed: () => container.read(modelLibraryControllerProvider.notifier).refresh(),
  ).start();

  // Hydrate the audio queue and finish whatever the previous session left behind. Runs after the
  // inbox scan so a recording whose file is still being moved into place is never transcribed early.
  unawaited(captureSync.then((_) => container.read(audioQueueServiceProvider).resumePendingWork()));

  // "Keep original recordings": audio older than the chosen period is removed, once after the
  // queue is loaded (so a recording it still holds is known) and then at most once a day when the
  // app returns to the foreground. All file work is awaited off the first frame; it never throws.
  Future<void> sweepOldRecordings() async {
    try {
      await container.read(recordingRetentionProvider.notifier).ready;
      await container
          .read(recordingRetentionServiceProvider)
          .sweepIfDue(container.read(recordingRetentionProvider));
    } catch (e) {
      container.read(appLoggerProvider).warning('[Recordings] Sweep of old recordings failed: $e');
    }
  }

  unawaited(
    captureSync
        .then((_) => container.read(audioQueueServiceProvider).loadFromStorage())
        .then((_) => sweepOldRecordings()),
  );
  CaptureResumeScanner(onResumed: sweepOldRecordings).start();

  // Coming back from Android's notification settings changes what Settings shows (user report 2026-12-04).
  CaptureResumeScanner(onResumed: () async => container.invalidate(backgroundPermissionStatusProvider)).start();

  // The list of messages (Round 8, decision 5) notes what goes wrong with no screen showing: an automatic
  // run that fails while the app is in the background, a note that goes. Before any run can start.
  container.read(noticeSourcesProvider);

  // The capture notification says when thoughts wait for the app (Round 8, answer r8-03): native code is told
  // how many thoughts this app will still process by itself, whenever that number changes.
  container.read(waitingForAppReporterProvider);

  // Automatic synthesis (FR11.8): thoughts left from the previous session may already meet a trigger.
  // It starts after the one-time read-state migration, so a thought it synthesizes is never taken
  // for an old one; the migration never blocks startup and never throws.
  unawaited(
    migrateReadFollowsViewing(
      container.read(notesRepositoryProvider),
      logger: container.read(appLoggerProvider),
    )
        // A thought Synthesis could not write gets one new try with a new build of the app (its
        // instruction texts changed) and whenever another writing model is chosen (Round 8, decision 2).
        // Before the trigger looks, so such a thought counts as waiting; it never throws.
        .then((_) => container.read(synthesisFailureResetProvider).start())
        .then((_) => container.read(synthesisTriggerControllerProvider).start()),
  );
  // The phone may have slept through the quiet period; every return to the foreground checks it
  // again (Round 8, decision 1).
  CaptureResumeScanner(
    onResumed: () async => container.read(synthesisTriggerControllerProvider).onAppResumed(),
  ).start();

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const EudaemoniaApp(),
    ),
  );
}

class EudaemoniaApp extends StatelessWidget {
  const EudaemoniaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Eudae',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      // The introduction comes first on a fresh install (user decision 2026-12-02, TASK-131).
      home: const FirstRunGate(),
      debugShowCheckedModeBanner: false,
    );
  }
}
