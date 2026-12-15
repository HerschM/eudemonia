# Eudae 1.0.0 (Build 5) — Google Play Release Sheet: What to Upload and Paste Where

Written by the engineering orchestrator on 2026-12-15 with the skill `eudaemonia-store-release`. Everything here is prepared; **nothing has been uploaded or sent. You fill every page of Play Console and press every button.**

Track: open testing (the track of builds 3 and 4). The last Play build is 1.0.0 build 4, from the code of commit `238db6e`, uploaded on 2026-12-14 and approved within about an hour (the user, 2026-12-15). Build 5 carries one change of the app, the search fix of TASK-170, and the new framed store pictures.

---

## 1. What Blocks the Upload Today

**Nothing.** The upgrade check passed on the emulator on 2026-12-15 (20:16 to 20:37), on the code of this bundle (`c1c924b`), in two ways:
- **Build 3 to build 5** (the check of every earlier release): data made by build 3's own classes (10 thoughts, 8 notes written by a real Synthesis run, folders, 14 settings), build 5 installed over it: 155 checks passed, 0 failed, 1 skipped by design; first launch 13 of 13; version code 3 to 5.
- **Build 3 to build 4 to build 5** (the path of a phone that took build 4 yesterday): the same data, build 4 installed over it (155 passed, 0 failed, 1 skipped; launch 13 of 13; version code 4), then build 5 installed over build 4's data: launch 13 of 13, version code 5, the first install time unchanged.

The one standing gate is met: read on 2026-12-15 at 20:16, the public privacy policy page `https://hashilabs.org/eudae/privacy` says "Last updated: 14 December 2026" and names both download addresses, huggingface.co and `models.hashilabs.org`; the build contacts exactly those two (`lib/features/models/domain/model_catalogue.dart`, unchanged since build 4).

What has not been verified is in Section 8.

---

## 2. The App Bundle

| | |
| :-- | :-- |
| File | `build/app/outputs/bundle/release/app-release.aab` (a copy is at `/private/tmp/claude-501/-Users-harshmavani-Documents-Eudemonia/570405c2-99e2-4250-94f9-152431c24827/scratchpad/apk/eudae-1.0.0-5-play-upload.aab`; the scratch copy does not survive a restart of the Mac, the file under `build/` does until the next bundle is built) |
| Size | 42,247,786 bytes |
| SHA-256 | `9fd15c75f016266032002356fefe5aab6bfea8491fe178ce08c46443685469d9` |
| Version | 1.0.0, version code 5 |
| Built | 2026-12-15 20:12 from the code of commit `c1c924b`. Against build 4 (`238db6e`) the app differs in one file, `lib/features/search/domain/search_index.dart` (TASK-170), and in the version code; nothing in `android/` changed |
| Signed with | the upload key, `CN=Eudae upload key, O=hashilabs.org` (SHA-256 `84:46:59…70:54`, the same key as builds 1 to 4); `jarsigner -verify`: `jar verified` |
| Inside | 64-bit ARM only (13 libraries); no `debuggable`; the notification's symbol `ic_stat_eudae` is in it |
| Checks | `dart analyze`: no issues. `flutter test test/`: 3,608 passed, 19 skipped on the bundle's commit; 3,628 passed, 19 skipped on the final tree at 20:43 (the 20 more are tests of the picture tool, not of the app; the app's code is the bundle's). Android unit tests: exit 0 (2026-12-15, 20:11 to 20:12). Upgrade check on the emulator: passed (Section 1) |

**Permissions** (read from the bundle's own manifest): the manifest is the same as build 4's but for the version code (compared byte by byte: the two bytes that differ are the version code, 4 to 5). So the same eight Android permissions as builds 3 and 4 (`RECORD_AUDIO`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MICROPHONE`, `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, `WAKE_LOCK`, `VIBRATE`, `INTERNET`) and the internal marker `org.hashilabs.eudaemonia.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`. No new permission, no new foreground service type, no advertising ID.

---

## 3. Release Notes ("What's new in this release", English, 137 of 500 Characters)

```
Search results for a note now show its words cleanly, without stray checklist marks.
Thank you for testing. Write to hello@hashilabs.org.
```

Seen working: on the emulator, a search for `cake` in the store example lists the note as `…she likes. Order a chocolate cake, no nuts.` (picture 5); with build 4 the same line read `…] Order a chocolate cake, no nuts.`

---

## 4. The Store Pictures (Eight Framed Pictures, 1080 x 1920, 9:16; Headlines Approved 2026-12-15)

**New with this release, on your word of 2026-12-15** ("let's modify our pictures also accordingly and make it catchy as per that post reference image changes ... I also want the image of search functionality"); headlines and the choice of eight approved the same day ("All the headings look good. and the selected 8 pictures are good and we'll keep them"). The rules the pictures follow, the reference pictures and the store-text sentence each headline rests on are in [`../STORE_PICTURE_PRINCIPLES.md`](../STORE_PICTURE_PRINCIPLES.md).

**To see how the listing will look**: [`preview/first_view.png`](preview/first_view.png) (the first pictures at a phone's width) and [`preview/carousel.png`](preview/carousel.png) (the eight side by side); an approximation of the store's layout, not to be uploaded.

Folder: [`screenshots/`](screenshots/). Upload the eight in this order to **Phone screenshots**, replacing the ones on the listing now. Google Play takes eight at most. Each picture is a coloured background, a headline of two to four words, the app's real screen in a plain phone outline, and one element of that same screen shown again larger over its own place; a thin thread runs from each picture into the next. The screens are the emulator's captures, only scaled and cropped, never retouched; the captures themselves are in [`screenshots/raw/`](screenshots/raw/). **Do not put the framed pictures in the 7-inch and 10-inch tablet slots**: Google asks tablet screenshots to "Exclude additional text that is not part of your core app experience". If you fill those slots, use plain captures from `screenshots/raw/` (9:16, 1080 x 1920, which tablets take). Filling them is optional as far as I know; I have not checked that in Play Console.

| # | File | Headline (*key word*) | Screen | Shown larger |
| :-- | :-- | :-- | :-- | :-- |
| 1 | `01_thoughts_to_notes.png` | Thoughts in. *Notes* out. | The introduction's Synthesis step | The three thoughts and the note written from them |
| 2 | `02_private_by_design.png` | *Private* by design. | The introduction's last step | `No account`, `On this phone`, `Works offline` |
| 3 | `03_one_tap_even_locked.png` | One tap. Even *locked*. | The lock screen, in a warm system colour | Eudae's notification: its mark, the microphone, the pen, the arrow |
| 4 | `04_sorted_into_folders.png` | Sorted into *folders*. | The folder panel of `Notes` | `Work`, `Clients`, `Projects` |
| 5 | `05_find_any_thought.png` | Find any *thought*. | Search for `cake` | The two results: the third thought and the note |
| 6 | `06_your_note_your_style.png` | Your note, your *style*. | `Change style` | Organised, Journal entry, Original words |
| 7 | `07_every_word_kept.png` | Every word, *kept*. | The note opened with its thoughts | The three thoughts it came from |
| 8 | `08_you_stay_in_control.png` | You stay in *control*. | `Edit` on a note | Folder, style, `Edit text`, `Merge`, `Delete`, copy |

**The order is yours of 2026-12-15** ("the second image should be the one mentioned last "private by design" since that is a key selling feature ... make the background cream in colour like other pictures. and make the last picture background as yellow"): the first three say what the app does, why it can be trusted, how fast it is, and in search they are one gold, one cream, one dark. Backgrounds: gold, cream, dark, cream, cream, dark, cream, gold.

**Picture 3 is the warm lock screen**, swapped in on your word of 2026-12-15 ("I like the alternative for "one tap even locked". we can swap the main one with that"): the emulator was given the app's accent gold `#E5C98A` as its Material You colour (as a phone with a warm wallpaper colour has it), so Android itself draws the clock and the padlock in cream gold and the notification's card in warm brown; the picture is not recoloured. The date and `Airplane mode` stay white, as Android draws them. The lock screen in the emulator's own colours is kept as [`screenshots/alternatives/03_one_tap_even_locked_alternative.png`](screenshots/alternatives/), not to be uploaded. **Picture 1** keeps its design, with the enlarged example lifted and a little smaller so that `SYNTHESIS` and `From scattered to sorted` below it have clear space (your word of the same day); the horizontal sticker row is not used.

The spare [`screenshots/extra/talk_or_type.png`](screenshots/extra/talk_or_type.png) (*Talk or type.*) stays out, as you decided.

What the pictures hold:
- The introduction's example (`Mom's birthday`: its three thoughts and its note), in every picture of the app.
- **Picture 4**: two folders inside `Work`, named `Clients` and `Projects` (they hold no note; `Mom's birthday` stays in `Personal`, as the introduction shows it).
- **Picture 8 only**: a second note, `Kitchen tap`, of the day before, because `Merge` shows only when there is another note. Only its header is seen. Like the example it was written by the app's own writing pipeline, in the same run of 2026-12-12, from three invented thoughts.
- **Not in any picture**: `Move Out` (a note with all its actions and its open thoughts is taller than the screen at this shape) and the lock screen while recording.

Things to know about the pictures:
- The screens are captures of an emulator, not drawings. The lock screen is the real app (release build with the test key, from `c1c924b`: the code of this bundle), captured with a warm system colour (above). The other screens are the app's own screens (the same code) in a build made for the pictures, which holds the example in memory in place of a database and starts no model; they were captured from commit `9e8e264`, whose app code equals this bundle's (only the version number differs, and no picture shows it). The frames (background, headline, outline, thread) are drawn by the project's own tool from those captures, with two open-licence fonts (Inter, Instrument Serif). For Play Console's question about AI-made assets: the pictures are not AI-made (the icon and the feature graphic still are, as before).
- The lock screen says `Airplane mode` where a phone shows its carrier (the emulator's carrier name is a real company's); its clock (8:13) and date show when the picture was taken; the app's screens show 9:30. The wallpaper is black and the padlock closed (the emulator had a PIN for the picture).
- **Inside picture 2's phone the introduction still says "One model download and you are ready."** The store text, correctly, names two downloads. It is corrected in build 6 (your word of 2026-12-15; TASK-173).
- **The mark at the left of the notification** is what phones on Android 16 show (seen on the Android 16 emulator); your Pixel shows the full launcher icon in that place.

Icon and feature graphic: unchanged, nothing to upload.

---

## 5. The Store Text: Nothing New Needed for Build 5

Build 5 changes only how a search result of a note is written; the store text says "Search finds any word across your thoughts and notes.", which stays true. Every other sentence was checked against the code of build 4 on 2026-12-14 ([`../1.0.0+4/PLAY_RELEASE_SHEET.md`](../1.0.0+4/PLAY_RELEASE_SHEET.md) Section 5), and the app code has not changed elsewhere since.

**If the corrected full description of build 4's sheet (Section 5 there, 2,447 characters) was not pasted yet, paste it now.** Its first correction matters: the text still on the store may promise writing styles the app does not have ("bullet points, concise, professional, casual and more"); the app offers three, `Organised`, `Journal entry`, `Original words`, and picture 6 shows them.

---

## 6. Declarations in Play Console

| Form | For build 5 |
| :-- | :-- |
| Foreground service (microphone) | Unchanged: one service, the same type, the same use. |
| Permissions | Unchanged (Section 2: the manifest equals build 4's but for the version code). |
| Advertising ID | Unchanged: "No". The bundle has no `AD_ID` permission. |
| Data safety | Unchanged: the app sends no recording, transcript, note, identifier or analytics anywhere; the two download addresses are those of build 4 (see build 4's sheet, Section 6, for the one point about the second address's request logs). |
| Privacy policy | Unchanged address and text (Section 1). |
| Target audience, content rating, category, contact details | Unchanged. |

---

## 7. The Steps in Play Console, in Order

Menu names are from memory and may read slightly differently.

1. **Testing > Open testing > Create new release**. Upload `app-release.aab` (check the SHA-256 of Section 2 if you copy it elsewhere first). Play shows version code 5 (1.0.0). Release name: leave what Play proposes (`5 (1.0.0)`).
2. Paste the release notes of Section 3 between the `<en-US>` tags.
3. **Next**, read Play's warnings if any, **Save**.
4. **Store presence > Store listings > Default store listing**: remove the phone screenshots there now and upload the eight of Section 4 in order (the eight files directly in `screenshots/`; not `extra/`, `alternatives/` or `raw/`). If not done with build 4, paste the corrected full description (Section 5). **Save**.
5. **Publishing overview**: send the changes for review. The release and the listing are reviewed together.

Build 4 was approved within about an hour; Google gives no promise for the next one.

---

## 8. What Has Not Been Verified

- **Your phone has not run build 5.** It holds the test build `eudae25` (the code of `542e5f6`), unless you installed build 4 from Play since. Build 5's only change was seen on the emulator (Section 3).
- **The upgrade from build 4 on a phone**: shown on the emulator only (Section 1), from data a build 3 seed made and build 4 then opened.
- **Automatic Synthesis on a phone asleep for a long time** (TASK-143): the alarm that wakes the app is built and tested on the emulator; a full night on the unplugged phone has not proven it.
- **On a phone, not yet seen**: a real mail app receiving the feedback card's words; a download falling back to the second address; the lock screen's line about waiting thoughts.
- **Google backup** on Android 9 to 11: not tried on such a phone or image.
- **The store page itself**: how Google shows the framed pictures can only be seen after the listing is saved.
- **Whether the framed pictures bring more installs**: the post's 700 → 5,200 is one designer's unverified claim about another app. Play Console's store listing experiments can compare the framed pictures with the plain ones on real visitors (Section 8 of the principles file); none has been run.
- **The title of the writing sheet** is `Write a thought`, directly above a field whose hint says the same; `New thought` was offered and is not decided. It ships as it is.
