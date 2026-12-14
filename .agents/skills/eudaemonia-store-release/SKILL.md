---
name: eudaemonia-store-release
description: Standard Operating Procedure (SOP) for preparing a Google Play release of Eudae: the store listing's pictures taken from an Android emulator at Google Play's shape on the introduction's one example, the store text checked against the code, the release notes, the signed app bundle and its checks, and the release sheet that tells the user what to upload and paste where.
---

# Eudae Store Release (Store Pictures, Store Text, Release Notes, App Bundle & Release Sheet)

This skill produces everything the user needs to publish a new version on Google Play, in one folder: `business/launch/releases/<version>/` (for example `1.0.0+4`). It ends with files and a sheet. **Nothing is uploaded, sent or published by an agent: the user fills every page of Play Console and presses every button.**

Owner (user decision 2026-12-14): the engineering orchestrator, because the pictures need the app to be built and run. The business workstream reads the result and owns the marketing wording. The mechanical part (Sections 3 to 5, and Sections 3 to 5 and 8 of the sheet) may be delegated to the subagent `eudaemonia-release-preparer` (`.claude/agents/`); Section 6 (the signed bundle), the sheet's facts about the bundle and every word to the user stay with the orchestrator.

---

## 1. Rules That Are Never Relaxed

1. **Emulator only.** The pictures are taken from an Android emulator through `tool/store_release/capture_store_screenshots.py`, which refuses any device whose serial is not `emulator-NNNN`. The user's phone holds real notes: no command of this skill names it, and no picture is ever taken from it. Do not call `adb` directly; use the tool's steps (`labels`, `tap`, `shot`).
2. **One example, nothing else** (the user, 2026-12-14: "for the screenshots keep the example of mom's birthday itself. don't let any other information creep in."). The app in the pictures holds the introduction's example: `previews/store_listing_data.dart` builds it from `IntroductionExample` (`lib/features/introduction/domain/introduction_content.dart`), and `test/previews/preview_store_listing_test.dart` proves it. **Two additions exist, each on the user's own word of the same day, and no agent adds a third**: two folders inside `Work` (`Clients`, `Projects`; names and descriptions invented by the orchestrator) for the picture of the folders, and a second note (`Kitchen tap`, a real output of the same pipeline run as the example) in the one picture of a note's actions, because `Merge` shows only when there is another note. Never type another example, never use the populated mock world, never use anything from a person's notes or recordings. A step of the introduction that shows other words (its typed-thought step) is not taken.
3. **The picture is the app.** Each picture is the emulator's whole screen at 1080 x 1920 pixels (9:16), which the app itself draws at that shape. No margins, no resizing, no cropping, no added text, no device frame, no retouching. What is arranged is the emulator (Section 3), never the pixels. When a picture shows something the user calls wrong, the cause is looked for in the app and in Android first (the lock screen's symbol on 2026-12-14 was the app's own, `PRODUCT_SPEC.md` FR10.14): the app is corrected, not the picture.
4. **Every public sentence is true of the build that is uploaded.** The store text is checked against the code at every release (Section 4). A sentence that is no longer true is reported with its replacement; it is never left because "it was approved once".
5. **Release gates.** No bundle goes to Google Play while a gate recorded in `TASKS.md` is not met. The standing one: the public privacy policy page names every host the build contacts (Section 6, step 2).
6. **Secrets.** The upload key's password lives only in the git-ignored `android/key.properties`; never print that file. Nothing is pushed.

---

## 2. What Google Play Asks of Phone Screenshots (Read on Google's Help Page on 2026-12-14; Read It Again at Every Release)

Source: `https://support.google.com/googleplay/android-developer/answer/9866151` ("Add preview assets to showcase your app").

- 2 to 8 phone screenshots; PNG or JPEG, a PNG must be 24-bit with no transparency; up to 8 MB each; each side between 320 and 3,840 pixels; the long side at most 2.3 times the short side.
- To be eligible for recommendation: at least four screenshots of at least 1080 pixels, **9:16 for portrait (at least 1080 x 1920)**. This is why the pictures are 1080 x 1920 and not the phone's own 1080 x 2400.
- Content: "Screenshots must demonstrate the actual in-app or in-game experience"; taglines at most 20 % of the image; no rankings, awards, prices, testimonials or calls to action ("Download now").
- Tablets (the 7-inch and 10-inch slots): 9:16 for portrait, 1,080 to 7,680 pixels, so the phone pictures fit them; whether those slots must be filled was not checked.
- Margins are not asked for anywhere. A picture padded at the sides shows the app small on the store page (the first listing's pictures were the phone's captures padded to 1350 x 2400; the user, 2026-12-14: "the view on the playstore for our sample screens looks very small").

If the page says something else when it is read again, the page wins: change `WIDTH`, `HEIGHT` and `check_picture` in the tool, and this section.

---

## 3. The Store Pictures (Build, Capture, Look at Every One)

### A. Build the three apps

```bash
B="--release --target-platform android-arm64 --android-project-arg=localDebugSigning=true"

# 1. The store pictures build: the production screens on the introduction's one example, no gallery strip.
~/flutter/bin/flutter build apk $B -t previews/main_store_screenshots.dart
cp build/app/outputs/flutter-apk/app-release.apk <scratch>/store-pictures-preview.apk

# 2. The same with a second note, for the one picture of a note's actions.
~/flutter/bin/flutter build apk $B -t previews/main_store_screenshots.dart \
    --dart-define=STORE_PICTURES_ENTRY=store_listing_second_note
cp build/app/outputs/flutter-apk/app-release.apk <scratch>/store-pictures-second-note.apk

# 3. The real app (test key), for the lock screen.
~/flutter/bin/flutter build apk $B
cp build/app/outputs/flutter-apk/app-release.apk <scratch>/eudae-app-debugkey.apk
```

- Each build overwrites the one before: copy each at once, and check that the three copies have three different SHA-256 values (a build that failed leaves the earlier file in place).
- **One Flutter or Gradle command at a time.** A `flutter test` started while a build ran rewrote the generated plugin list and the build failed (`package dev.flutter.plugins.integration_test does not exist`, 2026-12-14). Run the test first, then the builds, one after the other.
- Before building, `~/flutter/bin/flutter test test/previews/preview_store_listing_test.dart` must pass: it is the proof that the app of the pictures holds only the example and the two additions.

### B. Start the emulator and capture

```bash
~/Library/Android/sdk/emulator/emulator -avd Medium_Phone -no-snapshot-save -no-boot-anim   # in the background
python3 tool/store_release/capture_store_screenshots.py --serial emulator-5554 ready   # waits until it has started
python3 tool/store_release/capture_store_screenshots.py --serial emulator-5554 run --out <scratch>/pictures \
    --preview-apk <scratch>/store-pictures-preview.apk \
    --second-note-apk <scratch>/store-pictures-second-note.apk \
    --app-apk <scratch>/eudae-app-debugkey.apk
```

The first emulator started on a machine is `emulator-5554`; `ready` and every other step refuse a serial that is not an emulator's. The run takes three to five minutes (3 min 23 s on 2026-12-14): give the command a time limit of ten minutes or run it in the background. The tool gives the emulator the shape of the pictures (`wm size 1080x1920`, 420 dpi, so the app is laid out at 411 x 731 dp as on a phone), dark mode and a status bar with a fixed time, Wi-Fi and a full battery; installs each build in turn and opens each screen by the labels a screen reader reads; for the lock screen installs the real app with empty data; then puts the emulator back (size, density, dark mode, screen timeout, PIN, wallpaper, airplane mode, status bar) and checks every picture's format, also when it stopped. The emulator may be the one the upgrade check uses: the tool clears the app's data there, which is fine on an emulator and would never be fine on a phone.

The set (the order is the order on the store page; Google Play takes eight at most):

| File | What it shows | Where it comes from |
| :-- | :-- | :-- |
| `01_from_scattered_to_sorted.png` | The introduction's Synthesis step: the three thoughts and the note written from them | Pictures build, `Settings` > `Show introduction`, step 4 |
| `02_thoughts.png` | The first screen with the three thoughts, two spoken and one typed | Pictures build |
| `03_note.png` | The second screen: the note, opened, with the thoughts it came from | Pictures build |
| `04_lock_screen.png` | The lock screen with the app's notification: its mark, the microphone and the pen | Real app |
| `05_edit_options.png` | Edit mode: folder, style, edit text, merge, delete, copy | Second-note build |
| `06_change_style.png` | The style chooser | Pictures build, `Edit` > `Style` |
| `07_folders.png` | The folder panel with two folders inside `Work` | Pictures build, `All notes` |
| `08_private.png` | The introduction's last step: no account, on this phone | Pictures build, introduction step 5 |
| `extra/*.png` | Spare pictures the user may swap in: `welcome`, `one_tap_just_talk` (introduction), `folders_settings` (the folders with their descriptions in Settings) | Pictures build |

Not in the set, by the user's decision of 2026-12-14: the lock screen while recording. Not possible in one picture at this shape: `Move Out` (it sits on each thought when a note's thoughts are open, and the note with its actions and its open thoughts is taller than the screen).

### C. Look at every picture

Open each PNG and check all of this before anything is copied. A picture that fails is taken again, never repaired by hand.

- Only the example's words: `Mom's birthday`, its three thoughts, its note; in picture 5 also the header of the second note; in picture 7 the folders of a new install with `Clients` and `Projects` inside `Work`. No other thought, note, name, message, unread dot or failed item.
- Tab names, labels and the note's label (`#N-01`) are the ones of the code being released (`lib/core/screen_names.dart`).
- In the eight numbered pictures no line of text is cut by the bottom row or by the screen's edge, and there is no overflow stripe, debug banner, gallery strip or keyboard. A spare picture of a long page (`folders_settings`) ends where the screen ends.
- The app's screens: the status bar reads `9:30`, Wi-Fi, battery, nothing else.
- The lock screen: black, the app's notification only, **the Eudae mark at its left** (not a microphone), no carrier name (it reads `Airplane mode`), no other notification, no user icon, the closed padlock. Its large clock is the machine's own time, so this picture differs at every run.
- The format line of the tool says `ok` for every file (1080 x 1920, 24-bit PNG, under 8 MB).

Then replace the folder `business/launch/releases/<version>/screenshots/` with the new set and run `python3 tool/store_release/capture_store_screenshots.py verify business/launch/releases/<version>/screenshots`.

**Comparing with the last release's set**: by eye. Two runs of the same code are not byte-identical: a list may rest one pixel higher or lower after its slow swipe, and the lock screen's clock moves. Byte-identical files are a proof of sameness; different bytes are not a proof of a change.

### D. When a step stops, or a screen has changed since the last release

The scenes in the tool (`app_scenes`, `edit_scene`, `lock_scenes`) find everything by its label, never by a coordinate.

- **A stop by chance.** The lock screen depends on the system's timing; the tool tries it a second time by itself. A stop anywhere else, or a second stop there: run the same command again (pictures already taken are kept and overwritten), or only the part that stopped (each `--…-apk` argument is optional). After any stop run `restore` if the tool did not print `emulator restored`.
- **A label has changed** (`"..." did not come on screen`): run `prepare`, then `install <apk>`, `launch`, `labels` and `tap "<label>"` to walk to the screen by hand and find the new label; change the scene; run again; finish with `restore`. For the lock screen: `prepare-lock`, then `--awake labels`, `--awake tap`, `--awake shot` (the lock screen goes dark after a few seconds; `--awake` wakes it before every look).
- **A new screen worth showing** gets its own scene and its row in the table above; with more than eight, the user chooses which leaves.
- **New data never goes into a scene.** If the example must change, it changes in `IntroductionExample`, for the app and the pictures together, and that is the user's decision.

Facts the scenes rest on (measured on the Android 16 emulator, 2026-12-14):
- A list is moved by a slow swipe of exactly the missing distance plus 22 pixels (`fit_above`), so the last card is whole above the bottom row.
- Reading the labels fails on a screen that never rests (a running timer); the tool removes the old reading first, so a failed look gives nothing and never the labels of the screen before, and it looks again.
- The lock screen needs a real lock: with a temporary PIN (`1234`, removed by `restore`) the padlock is closed and Android does not post its "Set a screen lock" notice.
- The app's notification shows the pen beside the microphone only when its capture service knows the phone is locked; on a new install the service starts with the first recording, so the scene makes one short recording first.
- `cmd wallpaper set-dim-amount 1` makes the lock screen black; airplane mode replaces the emulator's carrier name (a real company's) with `Airplane mode`; the lock screen's user icon goes only after the system interface is restarted, and the clean status bar must be set twice after that.
- At the left of a notification, Android 16 shows the notification's own symbol (one colour, tinted by the system; seen on the emulator), as older versions do by Android's long-standing design (not looked at); the user's phone, on a newer version, shows the launcher icon there. The emulator image is Android 16.

---

## 4. The Store Text Is Checked Against the Code

The text on the store page is in `business/launch/STORE_LISTING.md` (the block in use is named in the last release sheet). At every release an agent that did not write the text reads **every factual sentence** against the code of the commit being released and answers TRUE (file and line), FALSE or STALE (what the code does instead), or CANNOT TELL FROM CODE. It must cover at least: how a capture starts; playback and correction; how thoughts become notes, **for each language model on offer** (`lib/features/synthesis/domain/synthesis_model_profile.dart`); folders; **the writing styles the app offers** (`lib/features/synthesis/domain/note_style.dart`); search; account, analytics, advertising, backup; **every host the code contacts**; the Android version (`minSdk`), **each model's size** (`lib/features/models/domain/model_catalogue.dart`), Wi-Fi, language; what is free. It also lists what the app does now that the text does not say.

Every FALSE or STALE sentence goes into the release sheet with a replacement sentence that is true for every model on offer. A figure that is wrong in the store text is looked for in the other public texts too (the privacy page, `business/launch/PRIVACY_POLICY.md`, `PLAY_SUBMISSION_TEXTS.md`), and **the sentences inside the pictures are read against the store text as well** (on 2026-12-14 the introduction's "One model download" stood in picture 8 beside a store text that names two). The wording is the user's to approve (it is public); the facts are engineering's.

---

## 5. The Release Notes ("What's new")

- At most 500 characters, plain words, American spelling like the rest of the listing.
- Source: `git log <commit of the last Play build>..HEAD` and the entries of `TASKS.md` since then. The commit of each Play build is in the release sheets and in the `TASKS.md` handoff.
- Only what a user sees, and only what is **new since the last Play build**: for each line, find the feature in the code of HEAD and make sure it is absent from the last Play build's commit (`git show <commit>:<file>`). On 2026-12-14 a line named a feature build 3 already had.
- A line must be true for every model on offer, or say which.
- Nothing that has not been seen working (on the phone, or on the emulator where the phone is not needed): a line says no more than what was seen (on 2026-12-14 "a quick way to send us feedback" became "a card that asks what we should improve", because a real mail app receiving the words had not been seen). No promise about the future.
- Count the characters with a script and write the count into the sheet.

---

## 6. The App Bundle (Orchestrator Only)

1. **The tree**: everything committed; `version:` in `pubspec.yaml` is one build number above the last upload; the gate and the upgrade check ran on the commit that is built (`git diff --stat <that commit> HEAD -- lib android pubspec.yaml pubspec.lock` is empty).
2. **Gates**: read the gates in the `TASKS.md` handoff. The privacy page: `curl -sL https://hashilabs.org/eudae/privacy` must name every host of `lib/features/models/domain/model_catalogue.dart`. If it does not, the bundle may be built but **must not be uploaded**, and the sheet says so in its first lines.
3. **Checks before the build**: the quality gate (`eudaemonia-quality-gate`), and the upgrade check from the last Play build to this code on the emulator (`TASKS.md` TASK-148).
4. **Build**: `~/flutter/bin/flutter build appbundle --release --target-platform android-arm64`, with no other Flutter or Gradle command running. The command may end with "failed to strip debug symbols" although the bundle is complete (`IMPLEMENTATION.md`, Release packaging & signing).
5. **Checks on the bundle itself**: `jarsigner -verify` says `jar verified` and `keytool -printcert -jarfile` names `CN=Eudae upload key`; only `base/lib/arm64-v8a`; the version code, the permissions and the absence of `debuggable` read from the bundle's own manifest (`unzip -p <bundle> base/manifest/AndroidManifest.xml | strings`; the intermediate manifest under `build/` may be older than the bundle). The permissions are compared with the last release's: a new one may need a new declaration in Play Console, and the sheet says so.
6. Copy it to `<scratch>/apk/eudae-<name>-<code>-play-upload.aab` and write its size and SHA-256 into the sheet. The bundle is not committed.

---

## 7. The Release Sheet

`business/launch/releases/<version>/PLAY_RELEASE_SHEET.md`, written for the user to follow with Play Console open. In this order:

1. **What blocks the upload, if anything** (gates not met), first.
2. The bundle: file, size, SHA-256, version name and code, the commit, the checks that passed.
3. The release notes, in a block ready to paste, with the character count.
4. The pictures: the table of Section 3 with each file, where they are uploaded, and what a reader must know about how they were made (which come from the pictures build and which from the real app).
5. The store text: each sentence that must change, old and new, and the full corrected text ready to paste with its character count (short description at most 80, full description at most 4,000).
6. Declarations: for each Play Console form (Data safety, permissions and foreground service, advertising ID, target audience, content rating), "unchanged" with the reason, or what must be re-answered. Compare the manifest's permissions and the hosts with the last release.
7. The steps in Play Console, in order.
8. What was not verified, plainly.

---

## 8. Finishing

- An agent that wrote none of it checks the sheet against the code and the pictures (the store text check of Section 4 may be the same agent's first half). On 2026-12-14 such a check found a release note that was not new, two sentences true for one model only, and a picture that broke Section 3.C.
- `TASKS.md`: the handoff block, the release's task entry with what was measured; `IMPLEMENTATION.md` when the tool, the pictures build or the packaging changed.
- Commit the sheet and the pictures (never the bundle). Tell the user where the folder is, what blocks the upload, and what was not verified.
- The emulator: `restore` if the tool did not, then shut it down.
