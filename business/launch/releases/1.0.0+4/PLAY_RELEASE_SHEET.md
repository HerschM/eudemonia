# Eudae 1.0.0 (Build 4) — Google Play Release Sheet: What to Upload and Paste Where

Written by the engineering orchestrator on 2026-12-14 with the skill `eudaemonia-store-release`. Everything here is prepared; **nothing has been uploaded or sent. You fill every page of Play Console and press every button.**

Track: open testing (the track of build 3). The last Play build was 1.0.0 build 3, from commit `e1e5e8b` (2026-12-04).

---

## 1. What Blocks the Upload Today

**Nothing.** The one gate is met: read on 2026-12-14 at 18:25, the public privacy policy page `https://hashilabs.org/eudae/privacy` says "Last updated: 14 December 2026" and names both download addresses, huggingface.co and `models.hashilabs.org`, in the words of [`../../PRIVACY_POLICY.md`](../../PRIVACY_POLICY.md) (draft v0.4). At 16:44 the same day it still named only huggingface.co (the gate recorded in `TASKS.md`, TASK-150). The address of the page is unchanged, so nothing changes in Play Console for it.

**The pictures and the bundle (2026-12-15).** The new picture 4 shows search with the fix of 2026-12-15 (TASK-170, commit `9e8e264`): a note's result shows its words without `[ ]`. The bundle of Section 2 was built on 2026-12-14 from `238db6e` and does not have that fix: in it, the same search shows `…] Order a chocolate cake, no nuts.` So, before the upload: **if build 4 is not uploaded yet**, a new bundle is built from the code with the fix (the gate and the upgrade check run again; Section 2 is then rewritten); **if it is**, picture 4 waits for build 5, or goes up knowing that one line of it differs from the live app until then.

What has not been verified is in Section 8.

---

## 2. The App Bundle

| | |
| :-- | :-- |
| File | `build/app/outputs/bundle/release/app-release.aab` (a copy is at `/private/tmp/claude-501/-Users-harshmavani-Documents-Eudemonia/570405c2-99e2-4250-94f9-152431c24827/scratchpad/apk/eudae-1.0.0-4-play-upload.aab`; the scratch copy does not survive a restart of the Mac, the file under `build/` does until the next bundle is built) |
| Size | 42,246,815 bytes |
| SHA-256 | `2732f92a76f464bba4f285a0b97577526b3af879efb19a4636065676550bc4a8` |
| Version | 1.0.0, version code 4 |
| Built | 2026-12-14 18:48 from the code of commit `238db6e`: `lib/`, `android/` and `pubspec` were exactly that commit's when the bundle was built (what this release work added besides, the store pictures tooling, its tests and the documents, is not part of the app) |
| Signed with | the upload key, `CN=Eudae upload key, O=hashilabs.org` (SHA-256 `84:46:59…70:54`, the same key as builds 1 to 3); `jarsigner -verify`: `jar verified` |
| Inside | 64-bit ARM only (13 libraries); no `debuggable`; the debug symbols are in the bundle; the new notification symbol is in it |
| Checks | `dart analyze`: no issues. `flutter test test/`: 3,565 passed, 19 skipped. Android unit tests: exit 0 (17:58; no Android file has changed since). Upgrade check on the emulator from build 3 to this code (`238db6e`): 155 passed, 0 failed, 1 skipped by design; first launch 13 of 13 (2026-12-14, 18:47 to 18:54). |

**Two earlier bundles of the same day are replaced by this one. Upload only a file with the hash above.** The first (17:14, SHA-256 `10d9d42e…f9d5`) had the microphone as the notification's symbol; the second (18:14, `2a27f8c8…6f5a`) had the introduction's word standing against the example on short screens.

**What changed in the app after the first bundle, both on your word of 2026-12-14**:
- The symbol of the capture notification is the Eudae mark. Phones on Android 16 show it at the left of the notification and in the status bar, where they showed a microphone; newer phones, like your Pixel, show the launcher icon at the left as before, and the mark in the status bar. The Quick Settings tile `Record` keeps its microphone.
- In the introduction, a step's text now starts at least 24 dp under its drawing. It matters on short screens (up to about 730 dp tall), where the Synthesis example fills its area and the word `SYNTHESIS` began directly under the note. On a taller screen, yours among them, nothing moves.

**Permissions** (read from the bundle's own manifest): the same eight Android permissions as build 3 (`RECORD_AUDIO`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MICROPHONE`, `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, `WAKE_LOCK`, `VIBRATE`, `INTERNET`), and the marker `org.hashilabs.eudaemonia.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` that an Android library adds for the app's own internal messages (it grants nothing; it was in the first release too). No new permission, no new foreground service type, no advertising ID. The one addition to the manifest since build 3 is a receiver for an inexact alarm, which needs no permission and no declaration.

---

## 3. Release Notes ("What's new in this release", English, 478 of 500 Characters)

```
The two screens are now called Thoughts and Notes.
Notes can now carry a checklist of what is still to do. With the larger language model, each subject gets its own note.
Folders can now hold folders.
You can see what the app is doing: progress while notes are written, and a list of messages.
Short tips for new users, and a card that asks what we should improve.
Model downloads use a second address if the first one fails.
Thank you for testing. Write to hello@hashilabs.org.
```

---

## 4. The Store Pictures (Eight Framed Pictures, 1080 x 1920, 9:16; the Headlines Await Your Approval)

**Changed on 2026-12-15 on your word** ("let's modify our pictures also accordingly and make it catchy as per that post reference image changes ... I also want the image of search functionality"). The rules the pictures follow, the reference pictures, and the store-text sentence each headline rests on are in [`../STORE_PICTURE_PRINCIPLES.md`](../STORE_PICTURE_PRINCIPLES.md).

Folder: [`screenshots/`](screenshots/). Upload them in this order to **Phone screenshots**, replacing the six of the first listing. Google Play takes eight at most. Each picture is a coloured background, a headline of two to four words, the app's real screen in a plain phone outline, and one element of that same screen shown again larger over its own place; a thin thread runs from each picture into the next. The screens are the emulator's captures, only scaled and cropped, never retouched; the captures themselves are in [`screenshots/raw/`](screenshots/raw/) (and are valid store pictures as they are, in the plain style of the first listing, if you prefer that). The same eight fit the 7-inch and 10-inch tablet slots (9:16, 1,080 to 7,680 pixels); filling those slots is optional as far as I know, and I have not checked that in Play Console.

| # | File | Headline (*key word*) | Screen | Shown larger |
| :-- | :-- | :-- | :-- | :-- |
| 1 | `01_thoughts_to_notes.png` | Thoughts in. *Notes* out. | The introduction's Synthesis step | The three thoughts and the note written from them |
| 2 | `02_one_tap_even_locked.png` | One tap. Even *locked*. | The lock screen | Eudae's notification: its mark, the microphone, the pen |
| 3 | `03_sorted_into_folders.png` | Sorted into *folders*. | The folder panel of `Notes` | `Work`, `Clients`, `Projects` |
| 4 | `04_find_any_thought.png` | Find any *thought*. | Search for `cake` | The two results: the third thought and the note |
| 5 | `05_your_note_your_style.png` | Your note, your *style*. | `Change style` | Organised, Journal entry, Original words |
| 6 | `06_every_word_kept.png` | Every word, *kept*. | The note opened with its thoughts | The three thoughts it came from |
| 7 | `07_you_stay_in_control.png` | You stay in *control*. | `Edit` on a note | Folder, style, `Edit text`, `Merge`, `Delete`, copy |
| 8 | `08_private_by_design.png` | *Private* by design. | The introduction's last step | `No account`, `On this phone`, `Works offline` |

**The headlines are proposals: they are public words and wait for your approval.** Each is short on purpose (the post: "2–4 words with the key word in big italics"); none uses a word Google Play forbids ("Best", "#1", "Top", "New", "Free", "Sale" and the like).

**Nine pictures were made; Google Play takes eight.** The spare, [`screenshots/extra/talk_or_type.png`](screenshots/extra/talk_or_type.png) (*Talk or type.*: the `Thoughts` screen, the typed thought shown larger), is my proposal to leave out. Any of the eight can be swapped for it.

What the pictures hold, and what was added on your word of 2026-12-14:
- The introduction's example (`Mom's birthday`: its three thoughts and its note), in every picture of the app.
- **Picture 3**: two folders inside `Work`, named `Clients` and `Projects` (the names are my choice; they hold no note, and `Mom's birthday` stays in `Personal`, as the introduction shows it).
- **Picture 7 only**: a second note, `Kitchen tap`, of the day before, because `Merge` shows only when there is another note. Only its header is seen. Like the example it was written by the app's own writing pipeline, in the same run of 2026-12-12, from three invented thoughts.
- **Not in any picture**: `Move Out` (a note with all its actions and its open thoughts is taller than the screen at this shape) and, on your word, the lock screen while recording.

Things to know about the pictures:
- The screens are captures of an emulator, not drawings. Picture 2 is the real app with its real notification, built from commit `9e8e264`: the code of the bundle plus the search fix of 2026-12-15 (TASK-170), which changes nothing on the lock screen. The others are the app's own screens (the same code) in a build made for the pictures, which holds the example in memory in place of a database and starts no model. The frames (background, headline, outline, thread) are drawn by the project's own tool from those captures, with two open-licence fonts (Inter, Instrument Serif). For Play Console's question about AI-made assets: the pictures are not AI-made (the icon and the feature graphic still are, as before).
- **Picture 4 shows search as it is since 2026-12-15** (TASK-170: a note's result shows its words; before, it showed `[ ]` and a stray `]`). See Section 1: the bundle of Section 2 does not have that fix.
- The lock screen says `Airplane mode` where a phone shows its carrier (the emulator's carrier name is a real company's); its clock and date show when the picture was taken (1:49, Tue, Dec 15); the app's screens show 9:30. The wallpaper is black and the padlock closed (the emulator had a PIN for the picture).
- **Inside picture 8's phone the introduction still says "One model download and you are ready."** The store text, correctly, names two downloads. The sentence is smaller now but readable at full size; the app's sentence can be corrected in a later build.
- **The mark at the left of the notification** is what phones on Android 16 show from this build on (seen on the Android 16 emulator); your Pixel shows the full launcher icon in that place.

Icon and feature graphic: unchanged, nothing to upload.

---

## 5. The Store Text: Four Sentences the Code No Longer Supports

Checked sentence by sentence against the code of this build on 2026-12-14 by an agent that did not write the text (the listing in use is the v0.2 block of [`../../STORE_LISTING.md`](../../STORE_LISTING.md)). App name and short description (77 of 80 characters): no change needed. In the full description:

| # | Now on the store | The app today | Proposed |
| :-- | :-- | :-- | :-- |
| 1 | "Choose how a note is written: bullet points, concise, professional, casual and more, or keep your original words." | **Not true any more.** The app offers three styles: `Organised`, `Journal entry`, `Original words` (`lib/features/synthesis/domain/note_style.dart`). | "Choose how a note is written: organized, with points and a checklist of what is still to do; as a journal entry; or in your original words." |
| 2 | "Thoughts you capture close together are grouped and written as one organized note with a title." | Incomplete: thoughts captured close together go into one note only when they are about the same thing (the larger language model) or are filed in the same folder (the smaller one). | "Thoughts that belong together and are captured close together are written as one organized note with a title." |
| 3 | "A one-time download of a speech model (about 640 MB)" | The app shows `661 MB` (661,288,526 bytes). | "(about 660 MB)" |
| 4 | "Wi-Fi for the downloads." | Wi-Fi only is the default, and a switch allows mobile data. | "Wi-Fi is recommended for the downloads." |

Sentence 1 should be corrected with this release: it promises something the app does not have. The other three are refinements. The wording is yours to approve.

**The same "about 640 MB" stands in three other places**: the public privacy page, [`../../PRIVACY_POLICY.md`](../../PRIVACY_POLICY.md) and [`../../PLAY_SUBMISSION_TEXTS.md`](../../PLAY_SUBMISSION_TEXTS.md). The app shows 661 MB. "About 660 MB" would be right there too; it is small and can wait for the business agent's next edit of the page.

The full description with the four changes, ready to paste (2,447 of 4,000 characters):

```
Speak your thoughts. Get clean, organized notes. All of it happens on your phone.

Eudae turns spoken thoughts into written notes. Say what is on your mind in whatever order it comes. The app writes down your words, then turns thoughts that belong together into one clear note, filed in the right folder. Speech recognition and note writing both run on your phone. There is no account and no cloud processing.

HOW IT WORKS

1. Capture. Start a recording from the notification (it works from the lock screen), from the home-screen widget, or inside the app. Say your thought and tap stop. You can also type a thought instead of speaking it.

2. Transcribe. Your speech is turned into text on your phone. You can play back the original recording at any time and correct the text.

3. Synthesize. Thoughts that belong together and are captured close together are written as one organized note with a title. Each note is filed in one folder, such as Work, Personal or Journal, and you can add your own folders. Choose how a note is written: organized, with points and a checklist of what is still to do; as a journal entry; or in your original words. You can edit any note by hand.

Search finds any word across your thoughts and notes.

PRIVATE BY DESIGN

Your recordings, transcripts and notes are stored on your phone. They are not sent to us or to any server for processing, and we cannot see them. There is no account, no analytics and no advertising. An optional Google backup of your notes is off unless you turn it on.

The app uses the internet only to download its speech and language models, and only when you start the download.

WHAT YOU NEED

- Android 7.0 or later.
- A one-time download of a speech model (about 660 MB) for transcription.
- For Synthesis, a one-time download of a language model (about 1 to 2.5 GB). The app shows which models fit your phone. A phone with little memory may not be able to run Synthesis; recording and transcription still work.
- Wi-Fi is recommended for the downloads. After that, the app works without a connection.
- English only for now.

EARLY ACCESS

Eudae is in early access, and everything in the app is free for now. Synthesis will become a paid feature later; recording and transcription will stay free. Expect rough edges, and please tell us about them.

CONTACT

Eudae is made by one person at Hashi Labs. Write to hello@hashilabs.org and you will get a reply from the person who built it.
```

Everything else in the text was found true of this build, among it: capture from the notification, the lock screen, the widget and inside the app; typing a thought; playback of the recording (kept by default; Settings can delete recordings after 90, 30 or 7 days); folders and your own folders; editing a note by hand; search; no account, analytics or advertising; Google backup off unless turned on; Android 7.0; the language models of about 1.1 and 2.5 GB; English only; nothing to pay.

---

## 6. Declarations in Play Console

| Form | For build 4 |
| :-- | :-- |
| Foreground service (microphone) | Unchanged: one service, the same type, the same use. The video of build 3 stays valid. |
| Permissions | Unchanged (Section 2). |
| Advertising ID | Unchanged: "No". The bundle has no `AD_ID` permission. |
| Data safety | Unchanged in substance: the app sends no recording, transcript, note, identifier or analytics anywhere. **One thing for you to confirm**: the second download address is the company's own storage at Cloudflare. As with any download, the host sees the internet address of the phone that asks. The answer "No data collected" stands as long as Hashi Labs keeps no log of those requests beyond what Cloudflare shows as totals. If you ever turn on request logs for that storage, this form and the privacy policy must say so. |
| Privacy policy | The address is unchanged. The page's text was updated on 2026-12-14 and names both download addresses (Section 1). |
| Target audience, content rating, category, contact details | Unchanged. |

---

## 7. The Steps in Play Console, in Order

Menu names are from memory and may read slightly differently.

1. **The privacy page** is live with the new text (read at 18:25, Section 1). Nothing to do; if you wish, open `https://hashilabs.org/eudae/privacy` and look for `models.hashilabs.org`.
2. **Testing > Open testing > Create new release**. Upload `app-release.aab`. Play shows version code 4 (1.0.0). Release name: leave what Play proposes (`4 (1.0.0)`).
3. Paste the release notes of Section 3 between the `<en-US>` tags.
4. **Next**, read Play's warnings if any, **Save**.
5. **Store presence > Store listings > Default store listing**: remove the six phone screenshots, upload the eight of Section 4 in order. Paste the full description of Section 5 if you approve it. **Save**.
6. **Publishing overview**: send the changes for review. The release and the listing are reviewed together.

A review of an update usually takes from a few hours to a few days; Google gives no promise, so "today" is yours to send and Google's to approve.

---

## 8. What Has Not Been Verified

- **Your phone has not run this exact build.** Since 18:26 it holds the test build `eudae25` (the code of `542e5f6`: the reworded texts and the notification's new symbol). Build 4 adds one thing to it: the gap in the introduction (TASK-169), which changes nothing on a screen as tall as your phone's. A test build of exactly this code is ready (`eudae26`). The symbol was seen on the emulator (Android 16), on the lock screen and in the status bar; **your own look at the status bar is awaited**. **Not seen anywhere after the change**: the notification while a recording runs (it is built by the same code with the same symbol).
- **Automatic Synthesis on a phone asleep for a long time** (TASK-143): the alarm that wakes the app is built and tested on the emulator; a full night on the unplugged phone has not proven it.
- **On a phone, not yet seen**: a real mail app receiving the feedback card's words; a download falling back to the second address; the lock screen's line about waiting thoughts.
- **Google backup** on Android 9 to 11: not tried on such a phone or image.
- **The store page itself**: how Google shows the new pictures can only be seen after the listing is saved.
- **Whether the framed pictures bring more installs**: the post's 700 → 5,200 is one designer's unverified claim about another app. Play Console's store listing experiments can compare the framed pictures with the plain ones on real visitors (Section 8 of the principles file); none has been run.
- **The title of the writing sheet** is `Write a thought`, directly above a field whose hint says the same; `New thought` was offered and is not decided. It ships as it is.
