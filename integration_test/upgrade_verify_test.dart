// Upgrade check, step 2 of 2 (TASK-148): the NEW build on the data of the build that is on Google Play.
// Run it after `integration_test/upgrade_seed_test.dart` (in the OLD checkout) has written the data and
// `upgrade_manifest.json`, with the NEW build installed over the OLD one (`flutter drive --keep-app-running`
// keeps the data; `flutter test -d` would uninstall it). Steps and commands: `integration_test/UPGRADE_CHECK.md`.
//
// It does not start the app. It builds its own `ProviderContainer` with the NEW app's real providers and
// stores, as NEW `lib/main.dart` does before `runApp`: the one database, the kept-readings configuration
// (`withPromptReadingsInCache`), the capture controller, the model library, the list of messages
// (`noticeSourcesProvider`), `migrateReadFollowsViewing` and `SynthesisFailureReset.start`. It leaves out the
// automatic trigger (`SynthesisTriggerController.start`): with the 2 waiting thoughts and the threshold of 2
// of the old data it would start a run of its own 20 seconds later and race the runs this test makes
// itself; `upgrade_launch_test.dart` is what runs the real `main()` and so the trigger. It also leaves out
// the audio queue, the inbox ingestors and the resume scanners: the data has no recording and no note typed
// in the compose window.
//
// What it checks, in groups (each check is in `upgrade_report.json` with both values on a failure; every
// mismatch is collected before the test fails):
//   thoughts   every thought of the manifest is there with the same texts, state, time, number, failure
//              reason, attempts and audio path; its read flag is the manifest's, except for the one-time
//              migration `migrateReadFollowsViewing` (lib/features/notes/application/read_state_migration.dart)
//              when the old build had not run it.
//   sessions   every note is there, field for field the same (nothing changes a note at start-up).
//   folders    every name and description is kept, no folder has a parent, the order is kept; the Journal
//              folder's style organised becomes journal entry once: `FolderSettingsNotifier._withJournalSwitched`
//              (lib/features/synthesis/application/folder_settings.dart, flag synthesis.journalDefaultSwitched).
//   settings   every key of the manifest has the same value, except `synthesis.folders` (the Journal switch);
//              the keys the new build adds on purpose are named (journalDefaultSwitched, failuresClearedForBuild,
//              and readFollowsViewing when the old build had not set it); any other change or new key fails.
//   startup    the new stores read the old keys to the same values; the introduction is not shown again
//              (`firstRunStepProvider` in lib/features/home/application/first_run_step.dart).
//   waiting    (a) the thoughts that wait are counted as waiting and none is failed.
//   run        (b) a new Synthesis run writes them into notes; no thought is failed afterwards; one run record.
//   restyle    (c) a note written by the old build is restyled through `SessionActions.applyStyle`.
//   survive    (d) ticks, hand edits and folders of the old notes survive (b) and (c) where the rules say so;
//              a note no run touched is unchanged.
//   failed     (f) a thought marked failed and retried through the new classes, without a run.
//   messages   (e) the list of messages holds no failure message at the end.
//
// Overridable with --dart-define: none. The model file is the one the new catalogue names for qwen3-4b
// (`qwen3-4b.gguf` in the external files directory, 2497281312 bytes); without it the run groups are
// reported as failed checks and everything else is still checked.
import 'dart:convert';
import 'dart:io';

import 'package:eudaemonia/core/database/app_database.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_service.dart';
import 'package:eudaemonia/features/ai_processing/llm_config.dart';
import 'package:eudaemonia/features/ai_processing/prompt_readings_setup.dart';
import 'package:eudaemonia/features/capture/capture_controller.dart';
import 'package:eudaemonia/features/capture/presentation/capture_view_filter.dart';
import 'package:eudaemonia/features/capture/recording_retention_settings.dart';
import 'package:eudaemonia/features/capture/written_note_capture.dart';
import 'package:eudaemonia/features/home/application/first_run_step.dart';
import 'package:eudaemonia/features/introduction/application/introduction_settings.dart';
import 'package:eudaemonia/features/models/application/model_library_controller.dart';
import 'package:eudaemonia/features/models/application/model_settings.dart';
import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import 'package:eudaemonia/features/notes/application/read_state_migration.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/notices/application/notice_log.dart';
import 'package:eudaemonia/features/notices/application/notice_sources.dart';
import 'package:eudaemonia/features/notices/application/notices.dart';
import 'package:eudaemonia/features/notices/domain/app_notice.dart';
import 'package:eudaemonia/features/settings/android_backup_settings.dart';
import 'package:eudaemonia/features/settings/background_permission_service.dart';
import 'package:eudaemonia/features/synthesis/application/failed_synthesis_thoughts.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/application/session_actions.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_failure_reset.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_retry.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_run_history.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_settings.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_session_store.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/presentation/notes_view_prefs.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_texts.dart';
import 'package:flutter/services.dart' show appBuildName, appBuildNumber;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:isar_community/isar.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/upgrade_support.dart';

const String _languageModelId = 'qwen3-4b';

/// The name of the folder whose style the new build switches once.
const String _journalFolder = 'Journal';

const List<String> _thoughtKeys = [
  'id',
  'rawText',
  'correctedText',
  'state',
  'isWritten',
  'createdAtUs',
  'dailySequenceNumber',
  'failureReason',
  'synthesisAttempts',
  'originalAudioPath',
];

const List<String> _sessionKeys = [
  'clusterId',
  'sequenceNumber',
  'folder',
  'appliedStyleId',
  'isHandEdited',
  'synthesizedContent',
  'sessionStartUs',
  'sessionEndUs',
  'sessionDurationSeconds',
  'thoughtIds',
  'origins',
  'isUnread',
  'isReprocessing',
  'isActionExtracted',
];

void _log(String line) {
  // ignore: avoid_print
  print('UPGRADE_VERIFY|$line');
}

/// The new app's world, built as NEW `main()` builds it (see the header for what is left out).
class _World {
  final Isar database;
  final ProviderContainer container;

  _World(this.database, this.container);

  static Future<_World> open() async {
    final database = await openAppDatabase();
    final llmConfig = await withPromptReadingsInCache(const LLMConfig());
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        llmConfigProvider.overrideWith(() => LLMConfigNotifier(llmConfig)),
      ],
    );
    return _World(database, container);
  }

  Future<void> close() async {
    container.dispose();
    await database.close();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Upgrade verify: the new build on the data of Google Play build 3',
      timeout: const Timeout(Duration(hours: 6)), (tester) async {
    final external = (await getExternalStorageDirectory())!;
    final manifestFile = File('${external.path}/$upgradeManifestName');
    final reportFile = File('${external.path}/$upgradeReportName');
    final report = UpgradeReport();
    report.facts['newBuild'] = {'buildName': appBuildName, 'buildNumber': appBuildNumber};

    if (!manifestFile.existsSync()) {
      report.fail('manifest', 'present',
          expected: manifestFile.path,
          actual: 'missing',
          reason: 'The seed test did not run on this emulator, or installing the new build removed the app data '
              '(an uninstall, a signature mismatch, a downgrade).');
      report.write(reportFile, {});
      fail('${manifestFile.path} is missing: run integration_test/upgrade_seed_test.dart of the OLD checkout first, '
          'and install the new build over it without uninstalling.');
    }
    final manifest = readManifest(manifestFile);
    report.facts['oldBuild'] = manifest['oldBuild'];

    _World? world;
    Json counts = {};
    try {
      world = await _World.open();
      counts = await _verify(report, manifest, world.container, external);
    } catch (e, stack) {
      report.fail('verify', 'aborted', actual: '$e\n$stack', reason: 'the test itself threw; later groups did not run');
    } finally {
      report.write(reportFile, counts);
      await world?.close();
    }
    _log('report|${reportFile.path}: ${report.summary()}');
    expect(report.failures, isEmpty, reason: report.summary());
  });
}

Future<Json> _verify(UpgradeReport report, Json manifest, ProviderContainer c, Directory external) async {
  final mThoughts = asJsonList(manifest['thoughts']);
  final mSessions = asJsonList(manifest['sessions']);
  final mSettings = asJson(manifest['settings']);
  final mActions = asJson(manifest['actions']);
  Object? mSetting(String key) => (mSettings[key] as Map?)?['value'];

  /// Runs one group; a group that throws is one failed check and the next group still runs.
  Future<void> group(String name, Future<void> Function() body) async {
    try {
      await body();
    } catch (e, stack) {
      report.fail(name, 'group threw', actual: '$e\n$stack');
    }
  }

  // ---- the start of the new app, as NEW main() does it ------------------------------------------------
  final notes = c.read(notesRepositoryProvider);
  final sessions = c.read(synthesisRepositoryProvider.notifier);
  await group('start', () async {
    c.read(captureControllerProvider);
    await c.read(captureControllerProvider.notifier).startupSync.timeout(const Duration(minutes: 2));
    c.read(modelLibraryControllerProvider);
    c.read(noticeSourcesProvider);
    // The one-time read-state migration, then the failure reset, as main() orders them.
    await migrateReadFollowsViewing(notes, logger: c.read(appLoggerProvider));
    await c.read(synthesisFailureResetProvider).start();
    await sessions.hydrated;
    await c.read(foldersProvider.notifier).loaded;
    await c.read(synthesisSettingsProvider.notifier).ready;
    await c.read(modelSettingsProvider.notifier).loadedFuture;
    await c.read(recordingRetentionProvider.notifier).ready;
    await c.read(androidBackupEnabledProvider.notifier).ready;
    await c.read(noticeLogProvider.notifier).ready;
    await c.read(modelLibraryControllerProvider.notifier).refresh();
  });

  // ---- thoughts ---------------------------------------------------------------------------------------
  await group('thoughts', () async {
    final stored = await notes.getAllNotes();
    final byId = {for (final n in stored) n.id: n};
    final migrationHadRun = mSetting(readFollowsViewingFlag) == true;
    report.expectEqual('thoughts', 'count', mThoughts.length, stored.length);
    for (final m in mThoughts) {
      final id = m['id'] as int;
      final id0 = 'thought #$id (${m['label']})';
      final n = byId[id];
      if (n == null) {
        report.fail('thoughts', id0, expected: 'present', actual: 'missing', reason: 'a thought of the old data was lost');
        continue;
      }
      final j = thoughtJson(n);
      final diff = differences(m, j, keys: _thoughtKeys);
      report.expectTrue('thoughts', '$id0: fields', diff.isEmpty, detail: diff.join('; '));
      // The read flag. The old build ran `migrateReadFollowsViewing` at its start and set the flag; when it had
      // not, the new build marks every synthesized thought read once (a thought consumed by Synthesis was
      // "read" before the flag existed).
      final wasRead = m['isRead'] as bool;
      final expectRead = wasRead || (!migrationHadRun && m['state'] == 'synthesized');
      report.expectEqual('thoughts', '$id0: read flag', expectRead, n.isRead,
          reason: migrationHadRun
              ? 'no migration: the old build had set capture.readFollowsViewing, so read_state_migration.dart does nothing'
              : 'migrateReadFollowsViewing (read_state_migration.dart) marks synthesized thoughts read once; the flag was not set');
    }
    final extra = [for (final id in byId.keys) if (!mThoughts.any((m) => m['id'] == id)) id];
    report.expectEqual('thoughts', 'no thought that the manifest does not know', <int>[], extra);
    // Whatever the migration did, a thought that is not synthesized and unread must stay unread.
    report.info('thoughts', 'read counts',
        'manifest: ${mThoughts.where((m) => m['isRead'] == true).length} read of ${mThoughts.length}; '
            'now: ${stored.where((n) => n.isRead).length} read of ${stored.length}');
  });

  // ---- sessions (notes) -------------------------------------------------------------------------------
  await group('sessions', () async {
    final now = c.read(synthesisRepositoryProvider);
    final byId = {for (final s in now) s.clusterId: s};
    report.expectEqual('sessions', 'count', mSessions.length, now.length);
    for (final m in mSessions) {
      final id = m['clusterId'] as String;
      final label = 'note ${m['sequenceNumber']} $id';
      final s = byId[id];
      if (s == null) {
        report.fail('sessions', label, expected: 'present', actual: 'missing', reason: 'a note of the old data was lost');
        continue;
      }
      final diff = differences(m, sessionJson(s), keys: _sessionKeys);
      report.expectTrue('sessions', '$label: fields', diff.isEmpty,
          detail: diff.join('; '), reason: 'nothing may change a note at start-up');
      // The style an old note carries must still be one the new build knows.
      final style = s.appliedStyleId;
      report.expectTrue('sessions', '$label: style "$style" is known', isKnownNoteStyle(style) || style == manualStyleId || style == originalWordsStyleId,
          detail: 'the new build does not know the style id $style (noteStyleById would read it as organised)');
      if (isKnownNoteStyle(style)) {
        report.expectTrue('sessions', '$label: picker lists its style', pickerNoteStyles(style).any((p) => p.id == style),
            detail: 'pickerNoteStyles("$style") does not list it: the user could not see what is set',
            reason: 'offeredNoteStyleIds hides styles but a note that uses one keeps it (note_style.dart)');
      }
    }
    final extra = [for (final id in byId.keys) if (!mSessions.any((m) => m['clusterId'] == id)) id];
    report.expectEqual('sessions', 'no note that the manifest does not know', <String>[], extra);
    // Every thought of a note exists, and every synthesized thought is in a note.
    final all = {for (final n in await notes.getAllNotes()) n.id: n};
    final dangling = [
      for (final s in now) for (final o in s.originNotes) if (!all.containsKey(o.id)) '${s.sequenceNumber}:#${o.id}',
    ];
    report.expectEqual('sessions', 'every thought of a note exists', <String>[], dangling);
    final orphans = [
      for (final n in all.values) if (n.state == ThoughtState.synthesized && sessions.sessionOfThought(n.id) == null) n.id,
    ];
    report.expectEqual('sessions', 'every synthesized thought is in a note', <int>[], orphans);
  });

  // ---- folders ----------------------------------------------------------------------------------------
  await group('folders', () async {
    final manifestFolders = asJson(manifest['folders']);
    final parsed = manifestFolders['parsed'];
    if (parsed == null) {
      report.fail('folders', 'manifest has the stored list', expected: 'a stored synthesis.folders', actual: 'none');
      return;
    }
    final old = asJsonList(parsed);
    final switchExpected = mSetting('synthesis.journalDefaultSwitched') != true;
    Json expected(Json f) {
      final isJournal = f['name'] == _journalFolder && f['parent'] == null && f['defaultStyleId'] == 'organised';
      return {
        'name': f['name'],
        'description': f['description'],
        'defaultStyleId': switchExpected && isJournal ? 'journal' : f['defaultStyleId'],
        'parent': f['parent'],
      };
    }

    final expectedList = [for (final f in old) expected(f)];
    final state = c.read(foldersProvider);
    final actual = [
      for (final f in state) {'name': f.name, 'description': f.description, 'defaultStyleId': f.defaultStyleId, 'parent': f.parent},
    ];
    report.expectEqual('folders', 'names and order', [for (final f in expectedList) f['name']], [for (final f in actual) f['name']]);
    for (final e in expectedList) {
      final a = actual.where((f) => f['name'] == e['name']).firstOrNull;
      final switched = switchExpected &&
          e['name'] == _journalFolder &&
          old.any((f) => f['name'] == e['name'] && f['defaultStyleId'] == 'organised');
      if (a == null) {
        report.fail('folders', 'folder "${e['name']}"', expected: show(e), actual: 'missing');
        continue;
      }
      report.expectEqual('folders', 'folder "${e['name']}" (name, description, style, parent)', e, a,
          reason: switched
              ? 'FolderSettingsNotifier._withJournalSwitched: the stored Journal folder in organised becomes journal entry once (user decision 2026-12-07)'
              : 'folders are kept as stored; a list stored before the second level has no parent, so every folder is top level');
    }
    // The stored list after the new build read it: the old list with the Journal switch, nothing else.
    final raw = (await SharedPreferences.getInstance()).getString('synthesis.folders');
    final storedNow = raw == null ? null : (jsonDecode(raw) as List).map((e) => (e as Map).cast<String, Object?>()).toList();
    final storedExpected = [
      for (final e in expectedList)
        {'name': e['name'], 'description': e['description'], 'defaultStyleId': e['defaultStyleId'], if (e['parent'] != null) 'parent': e['parent']},
    ];
    report.expectEqual('folders', 'stored list (synthesis.folders)', storedExpected, storedNow,
        reason: 'the old list with the Journal folder switched, written by _withJournalSwitched; no other change');
  });

  // ---- settings ---------------------------------------------------------------------------------------
  await group('settings', () async {
    final settingsAfterStartup = await dumpPreferences();
    report.facts['settingsAfterStartup'] = settingsAfterStartup;
    final buildTag = appBuildNumber ?? 'unnumbered';
    final switchExpected = mSetting('synthesis.journalDefaultSwitched') != true;
    final addedOnPurpose = <String, Object?>{
      if (mSetting('synthesis.journalDefaultSwitched') == null) 'synthesis.journalDefaultSwitched': true,
      if (mSetting('synthesis.failuresClearedForBuild') == null) 'synthesis.failuresClearedForBuild': buildTag,
      if (mSetting(readFollowsViewingFlag) == null) readFollowsViewingFlag: true,
    };
    const reasons = {
      'synthesis.journalDefaultSwitched': 'FolderSettingsNotifier._withJournalSwitched marks the one-time Journal switch',
      'synthesis.failuresClearedForBuild':
          'SynthesisFailureReset.start stores the build number; the first start clears no failure (waiting thoughts get a fresh count of attempts)',
      readFollowsViewingFlag: 'migrateReadFollowsViewing sets its one-time flag',
    };
    for (final entry in mSettings.entries) {
      final key = entry.key;
      if (key == 'synthesis.folders' && switchExpected) {
        report.skip('settings', key, 'compared in the folders group: the Journal switch rewrites this key');
        continue;
      }
      report.expectEqual('settings', key, entry.value, settingsAfterStartup[key]);
    }
    for (final entry in addedOnPurpose.entries) {
      final now = (settingsAfterStartup[entry.key] as Map?)?['value'];
      report.expectEqual('settings', '${entry.key} (new key)', entry.value, now, reason: reasons[entry.key]);
    }
    final unexpected = [
      for (final key in settingsAfterStartup.keys)
        if (!mSettings.containsKey(key) && !addedOnPurpose.containsKey(key)) key,
    ];
    report.expectEqual('settings', 'no other key appeared', <String>[], unexpected,
        reason: 'only the keys named above are written by the new build at start-up');
    report.info('settings', 'counts', '${mSettings.length} keys in the manifest, ${settingsAfterStartup.length} now');
  });

  // ---- start-up decisions and what the new stores read -------------------------------------------------
  await group('startup', () async {
    await waitFor(() => c.read(introductionSettingsProvider).loaded, timeout: const Duration(seconds: 20));
    final step = c.read(firstRunStepProvider);
    report.expectEqual('startup', 'first screen (first_run_step.dart)', FirstRunStep.app.name, step.name,
        reason: 'the introduction is for a fresh install only: introduction.seen and models.setupShown are stored');
    report.expectEqual('startup', 'introduction seen', mSetting('introduction.seen') ?? false, c.read(introductionSettingsProvider).seen);

    final models = c.read(modelSettingsProvider);
    report.expectEqual('startup', 'chosen writing model', mSetting('models.selectedLanguageModelId'), models.selectedLanguageModelId);
    report.expectEqual('startup', 'chosen speech model', mSetting('models.selectedSpeechModelId'), models.selectedSpeechModelId);
    report.expectEqual('startup', 'wifi only', mSetting('models.wifiOnly') ?? true, models.wifiOnly);
    report.expectEqual('startup', 'model setup shown', mSetting('models.setupShown') ?? false, models.setupShown);

    final trigger = c.read(synthesisSettingsProvider);
    report.expectEqual('startup', 'automatic synthesis thoughts', mSetting('synthesis.noteThreshold') ?? 3, trigger.noteThreshold);
    report.expectEqual('startup', 'automatic synthesis minutes', mSetting('synthesis.inactivityMinutes') ?? 15, trigger.inactivityMinutes);

    final wantReadMode = mSetting('notes.readMode') ?? true;
    final wantOpen = mSetting('notes.openByDefault') ?? false;
    await waitFor(() {
      final p = c.read(notesViewPrefsProvider);
      return p.readMode == wantReadMode && p.notesOpenByDefault == wantOpen;
    }, timeout: const Duration(seconds: 10));
    final prefs = c.read(notesViewPrefsProvider);
    report.expectEqual('startup', 'notes view', {'readMode': wantReadMode, 'openByDefault': wantOpen},
        {'readMode': prefs.readMode, 'openByDefault': prefs.notesOpenByDefault});
    report.expectEqual('startup', 'Google backup', mSetting('backup.androidBackupEnabled') ?? false, c.read(androidBackupEnabledProvider));
    final retention = mSetting('recordings.keepPeriod') ?? RecordingRetention.always.name;
    report.expectEqual('startup', 'keep recordings', retention, c.read(recordingRetentionProvider).name);

    final native = await const BackgroundPermissionService().checkStatus();
    report.expectEqual('startup', 'Keep capture ready in the background (native)', manifest['keepCaptureReady'], native.keepCaptureReady,
        reason: 'stored by native code (capture_service preferences), not by Flutter');
  });

  // ---- (a) the waiting thoughts ----------------------------------------------------------------------
  final waitingIds = <int>[
    for (final m in mThoughts)
      if (m['state'] == 'processed' && ((m['correctedText'] as String).isNotEmpty ? m['correctedText'] as String : m['rawText'] as String).trim().isNotEmpty)
        m['id'] as int,
  ];
  await group('waiting', () async {
    report.expectEqual('waiting', 'manifest and the old build agree on what waits', [...?(mActions['waitingNow'] as List?)], waitingIds);
    final count = await c.read(rawNotesReadyToClusterCountProvider.future);
    report.expectEqual('waiting', 'thoughts counted as waiting', waitingIds.length, count,
        reason: 'rawNotesReadyToClusterCountProvider (isWaitingForSynthesis): processed, with a text, not failed');
    report.expectEqual('waiting', 'thoughts marked failed', 0, await c.read(failedSynthesisThoughtsCountProvider.future),
        reason: 'the old build has no stored failed state; an old thought with attempts is waiting, not failed');
    report.expectEqual('waiting', 'ids of failed thoughts', <int>[], (await c.read(failedSynthesisThoughtIdsProvider.future)).toList());
    final stored = await notes.getAllNotes();
    final partition = [
      for (final n in stored)
        '#${n.id}:${[for (final s in CaptureStatusFilter.values) if (s != CaptureStatusFilter.all && matchesCaptureStatus(n, s)) s.name].join('+')}',
    ];
    report.expectTrue('waiting', 'every thought has exactly one Capture status', partition.every((p) => RegExp(r':[a-z]+$').hasMatch(p)),
        detail: partition.join(' '));
    report.expectEqual('waiting', 'thoughts listed as Captured', waitingIds.length,
        stored.where((n) => matchesCaptureStatus(n, CaptureStatusFilter.processed)).length);
    report.expectEqual('waiting', 'thoughts listed as Failed', 0, stored.where((n) => matchesCaptureStatus(n, CaptureStatusFilter.failed)).length);
    final worn = [for (final m in mThoughts) if (waitingIds.contains(m['id']) && (m['synthesisAttempts'] as int) >= maxAutomaticSynthesisAttempts) m['id']];
    if (worn.isNotEmpty) {
      report.info('waiting', 'thoughts at the attempt limit',
          'thoughts $worn were taken by $maxAutomaticSynthesisAttempts+ old runs: SynthesisRunner._markStoppedAtLimit marks them failed at the first new run.');
    }
  });

  // ---- the model --------------------------------------------------------------------------------------
  final spec = ModelCatalogue.byId(_languageModelId)!;
  final modelFile = File('${external.path}/${spec.files.single.relativePath}');
  var runnable = false;
  await group('model', () async {
    final present = modelFile.existsSync() && modelFile.lengthSync() == spec.files.single.sizeBytes;
    report.expectTrue('model', 'file ${modelFile.path}', present,
        detail: modelFile.existsSync()
            ? '${modelFile.lengthSync()} bytes, the catalogue expects ${spec.files.single.sizeBytes}'
            : 'missing: adb push the file there (see UPGRADE_CHECK.md)');
    if (!present) return;
    await c.read(modelLibraryControllerProvider.notifier).refresh();
    final library = c.read(modelLibraryControllerProvider);
    final profile = c.read(activeSynthesisProfileProvider);
    report.expectTrue('model', 'the new build sees a usable writing model', profile != null,
        detail: '${spec.id} is ${library.of(spec.id)} on a phone with ${library.device.totalRamMb} MB '
            '(needs ${spec.minDeviceRamMb}); chosen: ${c.read(modelSettingsProvider).selectedLanguageModelId}');
    runnable = profile != null;
  });
  if (!runnable) {
    report.skip('run', '(b) and (c)', 'no usable writing model: the two runs were not made (see the model group)');
  }

  final runner = c.read(synthesisRunnerProvider);
  final preRun = {for (final s in c.read(synthesisRepositoryProvider)) s.clusterId: sessionJson(s)};

  // ---- (b) a new run on the old data ------------------------------------------------------------------
  if (runnable) {
    await group('run', () async {
      final historyStore = c.read(synthesisRunHistoryStoreProvider);
      final historyBefore = (await historyStore.read()).length;
      final watch = Stopwatch()..start();
      final result = await runner.run(manual: true);
      watch.stop();
      await sessions.pendingWrites;
      report.durations['runB'] = watch.elapsed.inSeconds;
      report.expectEqual('run', '(b) result of the run', SynthesisRunResult.completed.name, result.name);
      for (final id in waitingIds) {
        final n = await notes.getNoteById(id);
        final label = 'thought #$id';
        if (n == null) {
          report.fail('run', '(b) $label written', expected: 'a synthesized thought', actual: 'missing');
          continue;
        }
        report.expectEqual('run', '(b) $label state', ThoughtState.synthesized.name, n.state.name,
            reason: 'the new run takes a waiting thought of the old build: filed into a note');
        report.expectTrue('run', '(b) $label is in a note', sessions.sessionOfThought(id) != null, detail: 'no note holds it');
      }
      final failed = [for (final n in await notes.getAllNotes()) if (isSynthesisFailed(n)) n];
      report.expectTrue('run', '(b) no thought is failed afterwards', failed.isEmpty, detail: [
        for (final n in failed)
          '#${n.id} ${n.failureReason} attempts ${n.synthesisAttempts}'
              '${n.failureReason == synthesisFailureStopped ? ' (SynthesisRunner._markStoppedAtLimit: the old attempts count)' : ''}',
      ].join('; '));
      // The record of the run is written without the run waiting for it.
      await waitForAsync(() async => (await historyStore.read()).length > historyBefore, timeout: const Duration(seconds: 60));
      final history = await historyStore.read();
      report.expectEqual('run', '(b) run records in the history', historyBefore + 1, history.length,
          reason: 'a completed run that wrote a note adds one record (SynthesisRunRecord) to synthesis.runHistory');
      if (history.isNotEmpty) report.info('run', '(b) the record', history.last.toString());
      final after = c.read(synthesisRepositoryProvider);
      report.info('run', '(b) notes', 'before ${preRun.length}, after ${after.length}; '
          'changed: ${[for (final s in after) if (preRun[s.clusterId] == null) '${s.sequenceNumber} (new, ${s.folder}/${s.appliedStyleId})' else if (!sameJson(preRun[s.clusterId], sessionJson(s))) '${s.sequenceNumber} (rewritten)'].join(', ')}');
      report.expectTrue('run', '(b) every note has a title and a known style',
          after.every((s) => noteListTitle(s.synthesizedContent) != 'Empty note' && (isKnownNoteStyle(s.appliedStyleId) || s.appliedStyleId == manualStyleId || s.appliedStyleId == originalWordsStyleId)),
          detail: [for (final s in after) '${s.sequenceNumber}: "${noteListTitle(s.synthesizedContent)}" ${s.appliedStyleId}'].join('; '));
    });
  }

  // ---- (c) restyle a note of the old build ---------------------------------------------------------------
  String? restyledId;
  String? restyledTo;
  if (runnable) {
    await group('restyle', () async {
      final current = c.read(synthesisRepositoryProvider);
      final special = {mActions['handEditedClusterId'], mActions['tickedClusterId'], mActions['movedToFolderClusterId']};
      final fromOld = [for (final s in current) if (mSessions.any((m) => m['clusterId'] == s.clusterId) && !s.isHandEdited) s];
      final target = fromOld.where((s) => !special.contains(s.clusterId) && s.appliedStyleId == 'organised').firstOrNull ??
          fromOld.where((s) => !special.contains(s.clusterId)).firstOrNull ??
          fromOld.where((s) => s.clusterId != mActions['tickedClusterId']).firstOrNull ??
          fromOld.firstOrNull;
      if (target == null) {
        report.skip('restyle', '(c)', 'the old data has no note that is not edited by hand');
        return;
      }
      final style = target.appliedStyleId == 'journal' ? 'organised' : 'journal';
      final before = target.synthesizedContent;
      restyledId = target.clusterId;
      restyledTo = style;
      final watch = Stopwatch()..start();
      await c.read(sessionActionsProvider).applyStyle(target.clusterId, style);
      final problem = await _awaitRewrites(c, runner, sessions);
      watch.stop();
      report.durations['runC'] = watch.elapsed.inSeconds;
      if (problem != null) report.fail('restyle', '(c) the rewrite ended', expected: 'no flagged note', actual: problem);
      final now = sessions.sessionById(target.clusterId);
      final label = 'note ${target.sequenceNumber} from ${target.appliedStyleId} to $style';
      if (now == null) {
        report.fail('restyle', '(c) $label', expected: 'the note', actual: 'gone');
        return;
      }
      report.expectEqual('restyle', '(c) $label: style', style, now.appliedStyleId,
          reason: 'SessionActions.applyStyle flags the note; the run writes it; a failed rewrite puts the old style back');
      report.expectTrue('restyle', '(c) $label: no longer flagged', !now.isReprocessing, detail: 'isReprocessing is still true');
      report.expectTrue('restyle', '(c) $label: the text was written again', now.synthesizedContent != before && now.synthesizedContent.trim().isNotEmpty,
          detail: 'text unchanged or empty: ${show(now.synthesizedContent)}');
      final failedRewrites = [
        for (final e in c.read(noticeLogProvider).events)
          if (e.kind == NoticeKind.rewriteFailed && e.clusterId == target.clusterId) '${e.styleLabel}: ${e.rewrite?.name}',
      ];
      report.expectEqual('restyle', '(c) $label: no failed-rewrite message', <String>[], failedRewrites);
    });
  }

  // ---- (f) a thought marked failed and retried, without a run -------------------------------------------
  await group('failed', () async {
    final queue = c.read(audioQueueServiceProvider);
    final capture = WrittenNoteCapture(notes: notes, nextSequenceNumber: queue.reserveSequenceNumber, onSaved: () {});
    final baseline = await c.read(rawNotesReadyToClusterCountProvider.future);
    final probe = await capture.save('Probe thought of the upgrade check: remind me to water the plants on Friday.');
    if (probe == null) {
      report.fail('failed', '(f) a thought can be written', expected: 'a stored thought', actual: 'nothing stored');
      return;
    }
    final id = probe.id;
    try {
      report.expectEqual('failed', '(f) a written thought waits', baseline + 1, await c.read(rawNotesReadyToClusterCountProvider.future));
      probe.failureReason = synthesisFailureReply;
      await notes.saveNote(probe);
      var back = (await notes.getNoteById(id))!;
      report.expectTrue('failed', '(f) marked failed is read back as failed', isSynthesisFailed(back), detail: 'failureReason ${back.failureReason}, state ${back.state}');
      report.expectTrue('failed', '(f) a failed thought is taken by no run', !isSynthesisCandidate(back, manual: true) && !isSynthesisCandidate(back, manual: false),
          detail: 'isSynthesisCandidate says yes');
      report.expectEqual('failed', '(f) waiting count without it', baseline, await c.read(rawNotesReadyToClusterCountProvider.future),
          reason: 'failed, the probe no longer counts as waiting (rawNotesReadyToClusterCountProvider)');
      report.expectEqual('failed', '(f) failed count', 1, await c.read(failedSynthesisThoughtsCountProvider.future));
      report.expectTrue('failed', '(f) listed under Failed in Capture',
          matchesCaptureStatus(back, CaptureStatusFilter.failed) && !matchesCaptureStatus(back, CaptureStatusFilter.processed), detail: 'matchesCaptureStatus');
      await c.read(failedSynthesisThoughtIdsProvider.future);
      final messages = c.read(noticesProvider);
      report.expectTrue('failed', '(f) the list of messages names it',
          messages.any((n) => n.kind == NoticeKind.failedThoughts && n.thoughtIds.contains(id)),
          detail: messages.map((n) => '${n.kind.name}:${n.id}').join(', '));

      final cleared = await c.read(synthesisRetryProvider).retryThought(id);
      back = (await notes.getNoteById(id))!;
      report.expectEqual('failed', '(f) retry clears one thought', 1, cleared);
      report.expectTrue('failed', '(f) a retried thought waits again', isWaitingForSynthesis(back) && back.failureReason == null && back.synthesisAttempts == 0,
          detail: 'failureReason ${back.failureReason}, attempts ${back.synthesisAttempts}, state ${back.state}');
      report.expectEqual('failed', '(f) waiting count after the retry', baseline + 1, await c.read(rawNotesReadyToClusterCountProvider.future));

      // A new text also brings a failed thought back (NotesRepository.updateNoteText).
      back.failureReason = synthesisFailureStopped;
      back.synthesisAttempts = 3;
      await notes.saveNote(back);
      await notes.updateNoteText(id, 'Probe thought of the upgrade check, changed: water the plants on Saturday.');
      back = (await notes.getNoteById(id))!;
      report.expectTrue('failed', '(f) a changed text clears the failure', back.failureReason == null && back.synthesisAttempts == 0 && isWaitingForSynthesis(back),
          detail: 'failureReason ${back.failureReason}, attempts ${back.synthesisAttempts}');
    } finally {
      await notes.deleteNote(id);
    }
    report.expectEqual('failed', '(f) the probe is gone again', baseline, await c.read(rawNotesReadyToClusterCountProvider.future));
  });

  // ---- (d) what survives the runs -----------------------------------------------------------------------
  await group('survive', () async {
    final now = {for (final s in c.read(synthesisRepositoryProvider)) s.clusterId: s};
    final handId = mActions['handEditedClusterId'] as String?;
    final tickedId = mActions['tickedClusterId'] as String?;
    final movedId = mActions['movedToFolderClusterId'] as String?;
    final openedId = mActions['openedClusterId'] as String?;
    for (final m in mSessions) {
      final id = m['clusterId'] as String;
      final s = now[id];
      final label = 'note ${m['sequenceNumber']}';
      if (s == null) {
        report.fail('survive', label, expected: 'present after both runs', actual: 'gone', reason: 'no run deletes a note');
        continue;
      }
      final oldIds = (m['thoughtIds'] as List).cast<int>();
      final newIds = s.originNotes.map((o) => o.id).toList();
      report.expectEqual('survive', '$label: identity and folder', {'clusterId': id, 'sequenceNumber': m['sequenceNumber'], 'folder': m['folder']},
          {'clusterId': s.clusterId, 'sequenceNumber': s.sequenceNumber, 'folder': s.folder},
          reason: 'a run files thoughts into a note; it never renumbers a note or moves it to another folder');
      report.expectTrue('survive', '$label: keeps its thoughts', oldIds.every(newIds.contains), detail: 'before $oldIds, now $newIds');
      final restyled = id == restyledId;
      if (!restyled) {
        report.expectEqual('survive', '$label: style', m['appliedStyleId'], s.appliedStyleId,
            reason: 'only the note restyled in (c) changes its style');
      }
      final untouched = oldIds.length == newIds.length && !restyled;
      if (untouched) {
        final diff = differences(m, sessionJson(s), keys: _sessionKeys);
        report.expectTrue('survive', '$label: no run touched it, so it is unchanged', diff.isEmpty, detail: diff.join('; '));
      }
      if (id == handId) {
        final oldText = (m['synthesizedContent'] as String).trimRight();
        report.expectEqual('survive', '$label: hand edit keeps style manual', manualStyleId, s.appliedStyleId,
            reason: 'a note edited by hand is never rewritten (new thoughts are appended under "Added later")');
        report.expectTrue('survive', '$label: hand-edited text kept', s.synthesizedContent.startsWith(oldText),
            detail: 'old ${show(oldText)}, now ${show(s.synthesizedContent)}');
      }
      if (id == movedId) {
        report.expectEqual('survive', '$label: still in ${mActions['movedToFolder']}', mActions['movedToFolder'], s.folder);
      }
      if (id == tickedId && !restyled) {
        final oldTicks = RegExp(r'^\s*[-*]\s+\[[xX]\]', multiLine: true).allMatches(m['synthesizedContent'] as String).length;
        final newTicks = RegExp(r'^\s*[-*]\s+\[[xX]\]', multiLine: true).allMatches(s.synthesizedContent).length;
        if (untouched) {
          report.expectEqual('survive', '$label: ticked tasks kept', m['synthesizedContent'], s.synthesizedContent);
        } else {
          report.expectTrue('survive', '$label: ticks kept when thoughts join', newTicks >= oldTicks,
              detail: 'ticked tasks before $oldTicks, now $newTicks',
              reason: 'SynthesisRepository.updateSession with TickCarry.keepUnmatched (checklist_ticks.dart): new thoughts take nothing away');
        }
        report.expectEqual('survive', '$label: the style the pickers no longer offer is kept', m['appliedStyleId'], s.appliedStyleId,
            reason: 'offeredNoteStyleIds hides actionable; a note that uses it keeps it');
      }
      if (id == openedId && untouched) {
        report.expectEqual('survive', '$label: stays read', m['isUnread'], s.isUnread);
      }
    }
    if (mActions['tickedClusterId'] == null) report.info('survive', 'ticks', 'the old data has no ticked task: ${manifest['warnings']}');
    if (restyledTo != null) report.info('survive', 'restyle', 'note $restyledId was restyled to $restyledTo in (c): its own checks are in the restyle group');
  });

  // ---- (e) the list of messages ------------------------------------------------------------------------
  await group('messages', () async {
    await c.read(failedSynthesisThoughtIdsProvider.future);
    await c.read(noticeLogProvider.notifier).written;
    final failures = [for (final n in c.read(noticesProvider)) if (n.isFailure) '${n.kind.name}:${n.id}'];
    report.expectEqual('messages', '(e) failure messages at the end', <String>[], failures);
    final events = [for (final e in c.read(noticeLogProvider).events) '${e.kind.name}:${e.id}'];
    report.expectEqual('messages', '(e) stored events at the end', <String>[], events);
  });

  // ---- what the new build wrote reached the stores -------------------------------------------------------
  await group('persistence', () async {
    await sessions.pendingWrites;
    final stored = await c.read(synthesisSessionStoreProvider).loadAll();
    final memory = {for (final s in c.read(synthesisRepositoryProvider)) s.clusterId: sessionJson(s)};
    final onDisk = {for (final s in stored) s.clusterId: sessionJson(s)};
    report.expectTrue('persistence', 'the stored notes equal the notes in memory', sameJson(memory, onDisk),
        detail: 'memory ${memory.length} notes, stored ${onDisk.length}; '
            '${[for (final id in memory.keys) if (!sameJson(memory[id], onDisk[id])) id].join(', ')}');
    final history = await c.read(synthesisRunHistoryStoreProvider).read();
    report.facts['runHistory'] = [for (final r in history) r.toJson()];
  });

  report.facts['settingsAtTheEnd'] = await dumpPreferences();
  return {
    'thoughts': (await notes.getAllNotes()).length,
    'notes': c.read(synthesisRepositoryProvider).length,
    'folders': c.read(foldersProvider).length,
    'settingsKeys': (await dumpPreferences()).length,
    'manifestThoughts': mThoughts.length,
    'manifestNotes': mSessions.length,
    'manifestSettingsKeys': mSettings.length,
  };
}

/// Waits for the rewrites an action started (it starts a run without waiting for it); when such a run
/// ended without writing the flagged notes (busy, preempted) it runs once more by hand. Returns what went
/// wrong, or null. The runner sets `isRunning` before it first yields, so after an action it is already
/// true when a run was started.
Future<String?> _awaitRewrites(ProviderContainer c, SynthesisRunner runner, SynthesisRepository sessions) async {
  final watch = Stopwatch()..start();
  var manualRuns = 0;
  while (true) {
    if (watch.elapsed > const Duration(hours: 3)) return 'gave up after ${watch.elapsed.inMinutes} min';
    if (runner.isRunning) {
      await Future<void>.delayed(const Duration(seconds: 2));
      continue;
    }
    final flagged = [for (final s in c.read(synthesisRepositoryProvider)) if (s.isReprocessing) s];
    if (flagged.isEmpty) break;
    if (manualRuns >= 3) return '${flagged.length} note(s) still flagged after $manualRuns more runs';
    manualRuns++;
    final result = await runner.run(manual: true);
    _log('rewrite|run ${result.name}');
  }
  await sessions.pendingWrites;
  return null;
}
