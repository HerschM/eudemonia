# Eudae — Google Play Store Listing

Draft v0.1, 2026-11-25 — not published; founder approval required before any use.

Spelling: American. Character counts include spaces and were checked by script. Placeholders in square brackets must be filled before submission.

## Early-Access Listing Text for the Build Without a Paywall (v0.2, 2026-12-01; Supersedes the Sections Below Until the Paywall Build)

> **Engineering note, 2026-12-14 (release 1.0.0 build 4; the text below is left as it was submitted)**: checked sentence by sentence against the code of build 4, four sentences of the full description are no longer supported by the app, one of them plainly false (the list of writing styles: the app offers `Organised`, `Journal entry` and `Original words`). The four, with proposed replacements and the full corrected text ready to paste, are in [`releases/1.0.0+4/PLAY_RELEASE_SHEET.md`](releases/1.0.0+4/PLAY_RELEASE_SHEET.md) Section 5. The wording is the founder's to approve. The store pictures of that release are in the same folder; the six in `app screenshots/play_9x16/` are the first listing's.

Written for the Play Console "Default store listing" page. It differs from v0.1 below in these ways: no price, no trial and no "pay once" (the build has no purchases); folders are Work, Personal and Journal plus the user's own (`PRODUCT_SPEC.md`, folder names confirmed 2026-11-26); the transcript is shown as spoken, so no claim that filler words are removed (FR5.2); typed thoughts and search are included (FR9.16, FR9.17); "nothing leaves your phone" is replaced by wording that stays true with the optional Google backup switch; no memory figure is given, because the app itself shows which language models fit the phone (FR16.3).

**App name**: `Eudae: Voice Notes` (18 characters). The name alone is not something anyone searches for.

**Short description**: see the count line below the block.

<!-- BEGIN SHORT V2 -->
Speak your thoughts. Get clean, organized notes. All processed on your phone.
<!-- END SHORT V2 -->

**Full description**:

<!-- BEGIN FULL V2 -->
Speak your thoughts. Get clean, organized notes. All of it happens on your phone.

Eudae turns spoken thoughts into written notes. Say what is on your mind in whatever order it comes. The app writes down your words, then turns thoughts that belong together into one clear note, filed in the right folder. Speech recognition and note writing both run on your phone. There is no account and no cloud processing.

HOW IT WORKS

1. Capture. Start a recording from the notification (it works from the lock screen), from the home-screen widget, or inside the app. Say your thought and tap stop. You can also type a thought instead of speaking it.

2. Transcribe. Your speech is turned into text on your phone. You can play back the original recording at any time and correct the text.

3. Synthesize. Thoughts you capture close together are grouped and written as one organized note with a title. Each note is filed in one folder, such as Work, Personal or Journal, and you can add your own folders. Choose how a note is written: bullet points, concise, professional, casual and more, or keep your original words. You can edit any note by hand.

Search finds any word across your thoughts and notes.

PRIVATE BY DESIGN

Your recordings, transcripts and notes are stored on your phone. They are not sent to us or to any server for processing, and we cannot see them. There is no account, no analytics and no advertising. An optional Google backup of your notes is off unless you turn it on.

The app uses the internet only to download its speech and language models, and only when you start the download.

WHAT YOU NEED

- Android 7.0 or later.
- A one-time download of a speech model (about 640 MB) for transcription.
- For Synthesis, a one-time download of a language model (about 1 to 2.5 GB). The app shows which models fit your phone. A phone with little memory may not be able to run Synthesis; recording and transcription still work.
- Wi-Fi for the downloads. After that, the app works without a connection.
- English only for now.

EARLY ACCESS

Eudae is in early access, and everything in the app is free for now. Synthesis will become a paid feature later; recording and transcription will stay free. Expect rough edges, and please tell us about them.

CONTACT

Eudae is made by one person at Hashi Labs. Write to hello@hashilabs.org and you will get a reply from the person who built it.
<!-- END FULL V2 -->

Open points on this text: (1) "recording and transcription will stay free" is a public promise and needs the founder's decision; (2) "works from the lock screen" and "works without a connection" rest on the specification and on engineering's statement that the only host is huggingface.co (engineering, 2026-12-13: the coming build has a second host for the same downloads, models.hashilabs.org; [`PRIVACY_POLICY.md`](PRIVACY_POLICY.md) Section 1, row 8), and neither was tested by this workstream (the licence check Play may have added has not been tried in airplane mode); (3) the "EARLY ACCESS" block must be rewritten for the paywall build.

## App title options (max 30 characters)

| # | Title | Characters |
| :-- | :-- | :-- |
| 1 | Eudae: Voice Notes | 18 |
| 2 | Eudae: Ramble to Notes | 22 |
| 3 | Eudae: Private Voice Notes | 26 |

Note for reviewer: "Eudae" alone is hard to search for. A descriptive suffix helps a buyer who has never heard of the name.

## Short description options (max 80 characters)

| # | Text | Characters |
| :-- | :-- | :-- |
| 1 | Ramble out loud. Get clean, organized notes. Nothing leaves your phone. | 71 |
| 2 | Voice notes that organize themselves on your phone. Pay once. No account. | 73 |
| 3 | Speak your thoughts. Get tidy notes. Everything stays on your phone. | 68 |

## Full description (max 4,000 characters)

Character count of the text between the markers: see the line directly below the block.

<!-- BEGIN FULL DESCRIPTION -->
Ramble. Get clean, organized notes. Nothing leaves your phone.

Eudae turns spoken thoughts into tidy written notes. Say what is on your mind in whatever order it comes. The app writes down your words, then turns the mess into a clear note, filed in the right folder. Everything happens on your phone. There is no account and no cloud processing.

HOW IT WORKS

1. Capture. Start a recording from the persistent notification (it works from the lock screen), from a home-screen widget, or inside the app. Say your thought. Tap stop. Nothing stands between you and the record button.

2. Transcribe. Your speech is turned into text on your phone. Filler words and false starts are cleaned up. You can play back the original audio at any time, and edit the text if you want to.

3. Synthesize. Thoughts you capture close together are grouped and rewritten as one organized note. Each note is filed in one folder: Work, Ideas, Todos or Journal. Pick a writing style, such as bullet points, concise or professional. Merge notes, or move a single thought to a different note.

WHAT IS FREE AND WHAT IS PAID

Free forever: recording, transcription, audio playback and editing, on any supported phone.

Synthesis, the step that turns rambling speech into clean, organized notes, is free during a trial: [TRIAL: to be decided — e.g. first N syntheses or N days]. After that it is a single purchase of [PRICE: $39.99, launch offer $29.99]. There is no subscription, ever, for what you buy. Pay once and keep it.

Why a one-time price? Many voice note apps charge $40 to $100 every year, often because every minute you speak costs them money on a server. Eudae has no servers, because the work happens on your phone.

PRIVATE BY DESIGN

Speech-to-text and the language model both run on your phone. Your recordings, transcripts and notes never leave your phone. There is no account to create and nothing to sign in to. Purchases go through Google Play.

WHAT YOU NEED

Recording and transcription: [MINIMUM ANDROID VERSION AND MEMORY: to be confirmed].

Synthesis needs a phone with about 8 GB of memory. It also needs a one-time download of about 2.5 GB, so use Wi-Fi and keep enough free storage. After the download, Synthesis works without a connection. If your phone has less memory, you can still record, transcribe, play back and edit for free.

Eudae works in English only for now.

CAPTURE FROM WHERE YOU ARE

The persistent notification has a Record button that works from the lock screen. The home-screen widget starts a recording with one tap. Inside the app, a large button sits at the bottom of the screen. Recording never waits for anything to load.

ONE PERSON, ONE APP

Eudae is made by one person. If something does not work on your phone, write to [SUPPORT EMAIL] and you will get a reply from the person who built it.
<!-- END FULL DESCRIPTION -->

Full description character count: **2,825** of 4,000 (recounted 2026-11-30 after the name became Eudae).

Orchestrator review, 2026-11-25:
- The price comparison is supported by the research on the date above ($39.99 to $99 a year for the nearest rivals; `COMPETITIVE_LANDSCAPE.md` Sections 3 and 14); re-check before any later reuse. The sentence was reworded so that it does not claim every such app is cloud-based.
- A dollar price in the description shows the same text in every country. Either leave the amount out ("a single one-time purchase") or accept the US figure worldwide. Recommendation: leave the amount out of the store text and let Google Play show the local price.
- "It works from the lock screen" must be true on the release build without unlocking; if the phone asks for unlock first, change the wording to "from the notification shade".
- Recommended picks: title option 3 or 1; short description option 1.
- The character count below was taken before the reworded sentence; recount before pasting (the limit is not at risk).

Reviewer flags on this text:
- "Filler words and false starts are cleaned up" assumes the transcript step does basic cleanup (spec FR5 and UX Capture screen). Confirm in the build.
- "Synthesis works without a connection after the download" assumes no network use after the model is on the device. Confirm.
- "$40 to $100 every year" is the founder's stated competitor range. Confirm the range is still true at release.
- "Move a single thought to a different note" refers to the Move Out action, which only appears when a note holds two or more thoughts.

## Screenshot captions (max about 40 characters each)

| # | Caption | Characters | What the screenshot should show |
| :-- | :-- | :-- | :-- |
| 1 | Tap. Say it. Done. | 18 | Capture screen with the large record button, mid-recording with the timer and waveform. |
| 2 | Start from the lock screen | 26 | Lock screen with the Eudae notification and its Record Thought button (the home-screen widget can sit beside it). |
| 3 | Every thought, written down | 27 | Capture feed with several transcribed note cards, each with the play button for the original audio. |
| 4 | Rambling in. Clean notes out. | 29 | Split view: one raw transcript next to the organized note made from it on the Synthesis screen. |
| 5 | Pick a style. Keep it organized. | 32 | Synthesis screen with the Style picker open (for example Bullet Points) and the folder filter showing Work, Ideas, Todos, Journal. |
| 6 | Pay once. Nothing leaves your phone. | 36 | Simple branded card with the price line and one privacy line. No fake UI, no stats. |

## Search phrases a buyer might type (for keyword thinking, not for stuffing)

1. voice notes that turn into organized notes
2. speech to text notes offline
3. private voice recorder no cloud
4. voice memo transcription on device
5. ramble to notes
6. dictation app no subscription
7. voice journal private
8. voice notes app one time purchase
9. transcribe voice memos offline
10. brain dump voice notes
11. record thoughts lock screen
12. voice to text notes no account
13. voice note organizer
14. offline speech to text android
15. voice notes summarize without cloud

Reviewer note: phrases 8 and 14 are the most specific to the real offer. Phrase 15 uses the word "summarize"; the product rewrites and organizes rather than summarizes, so avoid promising summaries in the description.
