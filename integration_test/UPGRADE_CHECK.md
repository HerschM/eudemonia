# Upgrade check: the build on Google Play (build 3) to the current build, on an emulator (TASK-148)

Round 8, decision 11 of the user's review of 2026-12-12: "do the upgrade check from the Play build (build 3)
with existing notes and folders, on the emulator. Nobody has done this on a device."

Two checkouts take part, because the two builds are different code with the same package name, database and
settings:

| Role | Checkout | Test files |
| :--- | :--- | :--- |
| OLD, the code of Play build 3 (commit `e1e5e8b`; Play's build 3 is `131bf27`, which only bumps `pubspec.yaml` and `TASKS.md`) | `/private/tmp/claude-501/-Users-harshmavani-Documents-Eudemonia/570405c2-99e2-4250-94f9-152431c24827/scratchpad/wt-old` | `integration_test/upgrade_seed_test.dart`, `integration_test/support/upgrade_driver.dart` |
| NEW, today's `main` | `/Users/harshmavani/Documents/Eudemonia` | `integration_test/upgrade_verify_test.dart`, `integration_test/upgrade_launch_test.dart`, `integration_test/support/upgrade_support.dart`, `integration_test/support/upgrade_driver.dart` |

The OLD checkout says `version: 1.0.0+2`; the NEW one `1.0.0+3`. So the install of NEW over OLD is an ordinary upgrade
(code 2 to 3). Play's build 3 has code 3, so a Play upload of the NEW code needs code 4 or more (see the report).

Both tests that run on the data are built to be read afterwards: they collect every mismatch before they fail.

## What each test does

1. `upgrade_seed_test.dart` (OLD). Does not drive the UI. Builds its own `ProviderContainer` with the old app's real providers and
   stores (the same Isar file and `SharedPreferences` as the app) and makes: the settings of a used app, the old four folders (one
   with an edited description, `Personal` renamed to `Home`, `Garden` added), eight written thoughts through `WrittenNoteCapture`
   (one edited through `ThoughtActions.editText`, one marked read, all the others unread), one real Synthesis run with the 4B
   model (needs at least 3 notes), then on those notes through `SessionActions`/`SynthesisRepository`: one note edited by hand,
   one moved to `Garden`, one restyled to `actionable` (the rewrite is awaited) with one task ticked, one note opened; then two
   more written thoughts, left waiting. It writes `upgrade_manifest.json` to the app's external files directory. A second run on
   a phone that has the manifest, or a database that is not empty, stops at once with the way to clear it.
2. `upgrade_verify_test.dart` (NEW). Builds its own container the way NEW `main()` does before `runApp` (not the automatic trigger,
   see its header) and checks: nothing lost and nothing changed that should not change (thoughts, notes, folders, settings), every
   deliberate difference asserted exactly and named by its migration; the introduction is not shown again; (a) the two waiting
   thoughts count as waiting and none is failed; (b) a new `run(manual: true)` writes them into notes, no thought is failed,
   one run record is stored; (c) an old note is restyled through the new `SessionActions.applyStyle` and the rewrite succeeds;
   (d) ticks, hand edits and folders of old notes survive (b) and (c), and a note no run touched is unchanged; (e) the list of
   messages holds no failure message at the end; (f) a thought is marked failed and retried through the new classes without a run.
   It writes `upgrade_report.json` beside the manifest.
3. `upgrade_launch_test.dart` (NEW). Starts the real `main()`, pumps until the first screen is drawn, fails on any exception during
   start-up and the first 40 seconds (`--dart-define=UPGRADE_LAUNCH_HOLD_SECONDS=N` changes it), checks that the introduction is not
   shown and that the Synthesis tab lists the old notes' titles, then leaves the app running. It writes
   `upgrade_launch_report.json`.

## Before you start

* Emulator: an `arm64-v8a` image on this Mac (the debug build also carries x86_64 libraries, but only the arm64 ones are what Play
  ships), with **at least 8 GB of memory** (`hw.ramSize=8192` or more in the AVD's `config.ini`; the 4B model needs `minDeviceRamMb: 7000`
  and below that the app reports no writing model and every run answers `noModel`) and at least 10 GB of free data storage.
  The data must be a fresh install: `adb -s EMU uninstall org.hashilabs.eudaemonia` first (ignore "not installed").
* The model file, exactly as both catalogues name it: `qwen3-4b.gguf`, 2497281312 bytes, SHA-256
  `f6f851777709861056efcdad3af01da38b31223a3ba26e61a4f8bf3a2195813a` (`ModelCatalogue.qwen3_4b.files.single.relativePath` and `sizeBytes`
  in OLD and NEW alike). Push it to the directory the app loads it from, which is also where the manifest and reports are written:

  ```
  adb -s EMU shell mkdir -p /sdcard/Android/data/org.hashilabs.eudaemonia/files
  adb -s EMU push /PATH/TO/qwen3-4b.gguf /sdcard/Android/data/org.hashilabs.eudaemonia/files/qwen3-4b.gguf
  ```

  (A file of the expected length counts as ready whatever else is known: `ModelFileStateResolver`.) Uninstalling the app removes the
  directory with the file, so push it after each uninstall.
* Run `~/flutter/bin/flutter pub get` in the OLD checkout (done once; repeat if the checkout was recreated).
* Debug builds for both (the default of `flutter drive`): they are signed with the same `~/.android/debug.keystore`, which is what
  makes the second install an upgrade. A different signing key would make `flutter drive` uninstall the app first and wipe the data;
  the verify test then stops with "upgrade_manifest.json is missing".
* Do not use `flutter test ... -d`: it uninstalls the app and its data when it ends. `--keep-app-running` is required.
* The driver. `test_driver/integration_test.dart` (`integrationDriver()`) gives up waiting for the test after **20 minutes**, which a
  run of the 4B model on an emulator can exceed (the test goes on on the device, but nobody reads its end). Use the driver that waits
  8 hours: `integration_test/support/upgrade_driver.dart`, present in both checkouts. The commands below use it.

## Commands, in order

EMU is the emulator id from `adb devices`.

```
# 1. OLD: make the data (a model run or more: tens of minutes on an emulator; log lines start with UPGRADE_SEED|)
cd /private/tmp/claude-501/-Users-harshmavani-Documents-Eudemonia/570405c2-99e2-4250-94f9-152431c24827/scratchpad/wt-old
~/flutter/bin/flutter drive --driver=integration_test/support/upgrade_driver.dart \
  --target=integration_test/upgrade_seed_test.dart -d EMU --keep-app-running \
  --dart-define=UPGRADE_OLD_BUILD="1.0.0+3, Google Play build 3 (code of e1e5e8b)"

# 2. Save the manifest now (it is the record of what the old build stored)
adb -s EMU pull /sdcard/Android/data/org.hashilabs.eudaemonia/files/upgrade_manifest.json ./upgrade_manifest.json
adb -s EMU shell dumpsys package org.hashilabs.eudaemonia | grep -E "versionCode|versionName|firstInstallTime|lastUpdateTime"

# 3. NEW: install over OLD and verify (two model runs; log lines start with UPGRADE_VERIFY|). Do not uninstall in between.
cd /Users/harshmavani/Documents/Eudemonia
~/flutter/bin/flutter drive --driver=integration_test/support/upgrade_driver.dart \
  --target=integration_test/upgrade_verify_test.dart -d EMU --keep-app-running

# 4. Same install, the real app (log lines start with UPGRADE_LAUNCH|); last, because it starts the automatic trigger
adb -s EMU shell pm grant org.hashilabs.eudaemonia android.permission.RECORD_AUDIO
adb -s EMU shell pm grant org.hashilabs.eudaemonia android.permission.POST_NOTIFICATIONS
~/flutter/bin/flutter drive --driver=integration_test/support/upgrade_driver.dart \
  --target=integration_test/upgrade_launch_test.dart -d EMU --keep-app-running

# 5. Pull the results
for f in upgrade_manifest.json upgrade_report.json upgrade_launch_report.json; do
  adb -s EMU pull /sdcard/Android/data/org.hashilabs.eudaemonia/files/$f ./$f
done
```

Why the order: the verify test needs the two thoughts of the old data to be still waiting (a), and the real app of step 4 starts
the automatic trigger, which, with 2 thoughts waiting and the threshold of 2, starts a Synthesis run 20 seconds after the launch
and writes them. The verify test changes the data (it runs Synthesis twice and the new build writes its keys), so it cannot be run
twice on one seed: to repeat step 3 or 4, start again from step 1.

To start over: `adb -s EMU shell pm clear org.hashilabs.eudaemonia`, then look whether the external files directory is empty
(`adb -s EMU shell ls /sdcard/Android/data/org.hashilabs.eudaemonia/files`): clearing the data normally removes the model file and the
manifest with it, so push the model again; if a manifest is left, `adb -s EMU shell rm` it. Then reinstall OLD through step 1
(`flutter drive` installs the OLD build again over the NEW one only when the OLD version code is not lower: OLD is code 2 and NEW code 3,
so uninstall first with `adb -s EMU uninstall org.hashilabs.eudaemonia`, which removes the data as well).

## What to look at afterwards

* `upgrade_report.json`: `counts` (checks, passed, failed, skipped, thoughts, notes, folders, settings keys), `durationsSeconds` (`runB`:
  the new run on the old data, `runC`: the restyle), `facts` (build names and numbers, the settings after start-up and at the end, the run
  history) and `checks`: one entry per check with `group`, `id`, `status` (`passed`, `failed`, `skipped`, `info`) and, for a failure,
  `expected`, `actual` and, for a deliberate difference, `reason` naming the migration. List the failures with
  `jq '.checks[] | select(.status=="failed")' upgrade_report.json`. A failed `run` or `restyle` check is a finding about the new
  build on that data (or the model), not necessarily a loss of data: read `actual`.
* `upgrade_manifest.json`: what the old build stored: `thoughts`, `sessions` (notes, with their thoughts), `folders` (the stored JSON and
  parsed), `settings` (every `SharedPreferences` key with type and value), `actions` (which note got which action), `keepCaptureReady`
  (the native choice), `warnings` (what the seed could not make, for example a restyled note without a task).
* `upgrade_launch_report.json`: the first screen, the titles found and the exceptions.
* The drive's own output: `UPGRADE_SEED|`, `UPGRADE_VERIFY|` and `UPGRADE_LAUNCH|` lines; and, for the automatic run that step 4 starts,
  `adb -s EMU logcat -s flutter | grep -E "Synthesis|SynthesisTrigger"`.

The deliberate differences the verify test asserts (all by name in `reason`): the Journal folder's style organised to journal entry once
(`FolderSettingsNotifier._withJournalSwitched`, key `synthesis.journalDefaultSwitched`); the build number stored for the failure reset
(`SynthesisFailureReset.start`, key `synthesis.failuresClearedForBuild`); the read-state migration when the old build had not set its
flag (`migrateReadFollowsViewing`, key `capture.readFollowsViewing`); an old folder list read into the two-level list (every folder top
level); a note's style that the pickers no longer offer (`actionable`) kept. Anything else that differs is a failure.

## What this check does not cover

* The release build. Both tests run debug builds (JIT, no code shrinking, debug signing): R8/shrinking and obfuscation of the release build,
  its `arm64-v8a`-only libraries, and Google Play's own signing (the app signing key Play re-signs with, and the install over a build
  signed by it) are not exercised.
* Builds 1 and 2. The old data is that of build 3 only; the stores of earlier builds (sessions numbered globally, styles stored as `concise`,
  thoughts without `isWritten`) are read by the same code in both builds and are not made here.
* A user who never edited the folders. The seed edits them, so the key `synthesis.folders` exists. Without the key the new build starts from
  its own `defaultFolders` (neutral descriptions, Journal in journal entry) with no migration at all.
* Native data: the notes typed in the notification or the widget (`WrittenNoteInbox`), the capture inbox, the audio queue file
  (`queue/queue.json`), recordings and their retention sweep, the speech model and transcription, the notification, widgets and tile,
  Android backup and restore. Only `keep_ready` (`Keep capture ready in the background`) is read through the old channel and compared.
* A phone that is not an emulator: memory pressure, thermal limits, the 2-thread background speed, the wake lock and Android's alarm that wakes
  Synthesis (`SynthesisWakeScheduler`) are not judged; the times in the report are emulator times.
* Quality of the notes. The model is not deterministic across devices; the tests check that notes are written, valid and kept, not what they say.
* Volume. Ten thoughts and a few notes are not a year of use.
* The UI beyond the first screen: only the titles of the old notes on the Synthesis tab are looked for.
