# UX.md — Eudae User Experience & Design Specification

> **Eudae Design System & Interaction Blueprint**  
> This document defines the visual design standards, design tokens, agent instructions, ASCII wireframes, and component contracts for all application screens.  
> **Rule**: Code implementation belongs in `.dart` files under [`lib/features/`](file:///Users/harshmavani/Documents/Eudemonia/lib/features); [`previews/`](file:///Users/harshmavani/Documents/Eudemonia/previews) runs those production screens on mock data and holds only the design mocks of stages that are not built, under [`previews/screens/`](file:///Users/harshmavani/Documents/Eudemonia/previews/screens). This file serves as the canonical design contract.

---

## 1. Design Philosophy & Agent Operating Rules

When designing, modifying, or refactoring any screen in Eudae, AI agents and developers **must adhere to these core principles**:

1. **OLED-First Minimalist Aesthetic**:
   - Use true pure black (`#0A0A0C` / `#000000`) for dark backgrounds to maximize battery efficiency on OLED displays.
   - Use high-contrast, subtle borders (`rgba(255, 255, 255, 0.08)`) instead of heavy dropshadows.
2. **Glanceability Under Zero Latency (<5ms)**:
   - Voice thoughts are captured instantaneously on physical button triggers. Recording indicators and queue states must be legible at an immediate glance without visual clutter.
3. **Four-Stage Cognitive Flow (Progressive Refinement)**:
   - The user interface is strictly structured around a 4-phase transformation pipeline: **Capture** → **Synthesis** → **Insights** → **Action**.
   - Category folder pills are removed from top-level navigation; navigation switches seamlessly across the 4 stages.
4. **Strict Cross-Page Visual Consistency**:
   - All screens must use the standardized spacing grid, corner radii, and color tokens defined in [Section 2](#2-design-system-tokens--style-consistency).
   - Never introduce ad-hoc colors, custom paddings, or one-off fonts outside the design system.
5. **Pure Presentational Widget Contract**:
   - UI widgets must accept primitive values and callback closures. Never embed direct calls to native platform channels (`MethodChannel`), databases (`Isar`), or on-device AI inference runtimes (`sherpa_onnx`, `llama_cpp_dart`) inside presentational widgets.
6. **Component Sandbox Prototyping (`previews/`)**:
   - All exploratory UI/UX design changes requested by the user are seen and tested in the isolated [`previews/`](file:///Users/harshmavani/Documents/Eudemonia/previews) sandbox, using typed mock data. The sandbox runs the **production screens of [`lib/`](file:///Users/harshmavani/Documents/Eudemonia/lib)** under provider overrides; there are no hand-made copies of them. A screen that is not built exists there only as a design mock and is promoted to `lib/` once the user approves it (Section 4).

---

## 2. Design System Tokens & Style Consistency

### A. Color Palette Tokens

| Token Name | Dark Value (Hex / RGBA) | Light Value (Hex / RGBA) | Usage / Intent |
| :--- | :--- | :--- | :--- |
| `background` | `#0A0A0C` | `#F5F5F7` | Screen background |
| `surface` | `#16161A` | `#FFFFFF` | Cards, list items, dialog containers |
| `surfaceElevated` | `#202026` | `#FFFFFF` | Elevated bottom sheets, dropdowns, popovers |
| `borderSubtle` | `rgba(255, 255, 255, 0.08)` | `rgba(0, 0, 0, 0.08)` | Standard card and container borders |
| `borderFocus` | `rgba(255, 255, 255, 0.16)` | `rgba(0, 0, 0, 0.16)` | Active or focused borders, active tab indicator |
| `accentCapture` | `#10B981` (Emerald) | `#059669` | Active recording, haptic confirmation, queue health |
| `accentAction` | `#3B82F6` (Electric Blue) | `#2563EB` | Primary buttons, active screen tab, calendar sync |
| `accentAI` | `#8B5CF6` (Violet) | `#7C3AED` | AI style re-writer, LLM synthesis indicators |
| `accentWarning` | `#F59E0B` (Amber) | `#D97706` | Missing permissions, pending background warnings |
| `accentError` | `#EF4444` (Rose Red) | `#DC2626` | Failed queue items, retry triggers, delete destructive actions |
| `captureCardBg` | `#16161A` (Neutral Dark) | `#FFFFFF` (Pure White) | Default Capture card background |
| `stateEnqueuedBg` | `#26200A` (Amber / Yellow) | `#FEF3C7` (Pastel Yellow) | Pending processing capture card background (Yellow) |
| `stateProcessedBg` | `#111827` (Electric Blue Tint) | `#DBEAFE` (Soft Blue) | STT & language corrected capture card background (Blue) |
| `stateSynthesizedBg` | `#0B231A` (Emerald / Mint Tint) | `#DCFCE7` (Soft Green) | Synthesis completed capture card background (Green) |
| `stateFailedBg` | `#271111` (Deep Red) | `#FEE2E2` (Soft Red) | Failed processing thought card background (Red) |
| `numberBadgeBg` | `rgba(255, 255, 255, 0.06)` | `rgba(0, 0, 0, 0.06)` | Daily sequence counter badge background (`#01`, `#02`) |
| `numberBadgeText` | `#9CA3AF` (Muted Mono) | `#4B5563` | Daily sequence counter text |
| `unreadDot` | `#60A5FA` (Electric Blue) | `#3B82F6` | Unread/unreviewed thought indicator dot |
| `textPrimary` | `#F9FAFB` | `#111827` | Headings, primary thought body text |
| `textSecondary` | `#9CA3AF` | `#6B7280` | Timestamps, session lengths, metadata chips |
| `textTertiary` | `#6B7280` | `#9CA3AF` | Inactive hints, micro-copy, drag handles |

### B. Typography Scale (Inter / System Sans)

| Style Name | Size | Weight | Tracking | Line Height | Usage |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `Display Title` | 24sp | SemiBold (600) | -0.5px | 1.2 | App logo, hero headers |
| `Screen Title` | 20sp | SemiBold (600) | -0.3px | 1.3 | Top AppBar title |
| `Navigation Tab` | 13sp | Medium (500) | +0.2px | 1.2 | Top primary stage tab switcher (`Capture`, `Synthesis`...) |
| `Section Title` | 11sp | Bold (700) | +1.0px | 1.4 | Section headers (`TODAY (#01 - #14)`, `SESSION STATS`) |
| `Thought Body` | 15sp | Regular (400) | 0.0px | 1.5 | Cleaned speech text content |
| `Sequence Badge` | 12sp | Bold (700) | +0.5px | 1.0 | Monospace daily sequence number (`#01`, `#02`, `#S-01`) |
| `Badge / Pill` | 11sp | SemiBold (600) | +0.2px | 1.2 | Raw count pill, urgency chips, status badges |
| `Metadata` | 11sp | Medium (500) | +0.4px | 1.3 | Timestamps (`DD/MM  HH:MM AM/PM`), session durations |
| `Timer / Mono` | 24sp | Bold (700) | +1.0px | 1.0 | Audio recording elapsed timer (`RobotoMono`) |

### C. Spacing, Corner Radii & Elevation Rules

- **Base Spacing Grid**: 4dp / 8dp system.
  - Screen Horizontal Padding: `20dp`
  - Screen Top/Bottom Padding: `12dp`
  - Vertical Gap between Cards: `12dp` to `16dp`
  - Card Inner Padding: `16dp` to `18dp`
- **Corner Radii (`BorderRadius`)**:
  - Cards & Feed Items: `18dp`
  - Bottom Sheets & Modals: `28dp` (top corners)
  - Navigation Switcher Container: `14dp`
  - Sequence Badges & Status Chips: `8dp`
  - Audio Playback Pills: `20dp` (full capsule)
  - Action & Style Preset Buttons: `10dp` to `12dp`
- **Glassmorphism Blur Tokens**:
  - Backdrop Filter: `sigmaX: 16`, `sigmaY: 16` (Overlays: `sigmaX: 24`, `sigmaY: 24`)
  - Border Stroke: `1px solid rgba(255, 255, 255, 0.08)`
- **Accessibility & Touch Target Standards**:
  - Minimum interactive touch target: `48 x 48 dp`.
  - Always provide a `Material` ancestor for ink ripple splashes.
  - Verify layout adaptability down to narrow `360dp` viewport width without `RenderFlex` overflows.

---

## 3. Four-Stage Navigation Architecture & Screen Naming

### A. The Paradigm Shift: From Category Folders to Thought Maturation
In the previous UX design, category folder pills (`Work`, `Personal`, `Journal`, `Uncategorized`) occupied the global top bar of the home screen. In the revised architecture:
- **Global top folders are relocated**: The app-level header now hosts the persistent 4-stage segmented bar (**`Capture`**, **`Synthesis`**, **`Insights`**, **`Action`**).
- **Predefined Folder Taxonomy is preserved inside `Synthesis`**: The structured folder system (`Work`, `Personal`, `Journal`, `Uncategorized`) lives directly within the **Synthesis** screen via the **Folder Panel** (opened by the folder button of the Synthesis bar, e.g. `[ All notes ▾ ]`) and each note's `Move to folder` sheet; a folder may hold folders, never deeper (Section 6). This eliminates heavy horizontal carousels while preserving strict Single-Folder Discipline and preventing uncontrolled, chaotic auto-tag explosion.
- The 4 stages of thought maturation:
  1. **Capture**: Immediate, unfiltered voice captures. Speech-to-Text + grammar/filler cleanup only. Zero classification or color coding.
  2. **Synthesis**: Clustered and classified thoughts. Disjointed thoughts recorded in a single session or semantically related are synthesized into unified notes and assigned to one of the defined folders, with the folder panel (two folder levels).
  3. **Insights**: High-level macro views, emotion climate heatmaps, project density heatmaps, and recurring pattern dashboards.
  4. **Action**: Execution engine extracting todos, commitments, calendar time-blocks, and calendar synchronizations.

### B. Adopted Screen Naming Architecture

The canonical naming contract for Eudae:

$$\mathbf{Capture} \longrightarrow \mathbf{Synthesis} \longrightarrow \mathbf{Insights} \longrightarrow \mathbf{Action}$$

| Stage | Canonical Screen Name | Rationale & User Mental Model |
| :--- | :--- | :--- |
| **Stage 1** | **Capture** | Emphasizes instant, zero-latency physical hardware key capture and immediate playback of unfiltered, cleaned speech. |
| **Stage 2** | **Synthesis** | Communicates that on-device AI has clustered fragmented session captures (e.g. morning walk thoughts) and synthesized them into cohesive notes. |
| **Stage 3** | **Insights** | Reflects macro-level intelligence: emotional climate heatmaps, cognitive energy distribution, topic load, and recurrent habit loops. |
| **Stage 4** | **Action** | Conveys clear execution momentum: extracting commitments into actionable todos, calendar time-blocking, and external calendar synchronization. |

### C. Top Persistent Navigation Bar & Mind Pipeline Architecture

> **The name (user, 2026-11-30)**: the app is called **Eudae** wherever a person reads its name: launcher label, notification title, the widget picker hint (`Long-press your home screen, choose Widgets, then Eudae.`), the model-setup text (`Eudae runs on this phone. …`) and the licence page. The screens themselves still show no app name.
>
> **The mark (user, 2026-11-30)**: the app's logo — a hub, an open ring and six linked dots, gold `#E5C98A` on `#151310` — is the launcher icon and the symbol of the pipeline in the app (top-row circle, the turning indicator, the pipeline sheet, everything synthesized). Where earlier text says "spark", it is this mark.
>
> **The older words are gone, and a note's label reads `#N-03` (user, 2026-12-14, about 00:00) — supersedes every block, wireframe and example below that shows one of the old texts or a label `#S-NN`**: the orchestrator put a table of older texts to the user on 2026-12-13; the user answered "For "Merge note #S-03" make it to "Merge note #N-03". make the S to N. Make sure there is not DB regression.", "Make "There is no other note to merge into." to "No other note to merge into."" and "make "There is no other note to move it to." to "No other note to move it to."", and nothing against the rest, which the orchestrator reads as the table approved with these three changes. **The label**: wherever the user reads the label of a note it is `#N-NN` (the row's badge, the sheets, the delete question, the style and merge messages, `Synthesized in #N-06` on a thought, the search page, the list of messages); the letter on the merge sheet's title alone would have contradicted every other place, so the orchestrator applied the user's "make the S to N" to all of them and told the user. What is stored does not change: a note keeps `#S-NN` in the database, for old and new notes alike, so older builds, backups and phone-to-phone copies read the same data; the app converts when it shows (`IMPLEMENTATION.md` 1.J, Daily Session Numbers). **The words** (old → new): the empty second screen `No synthesis sessions yet` → `No notes yet`, and `Thoughts captured in close proximity or sharing similar context will be automatically clustered here.` → `Eudae writes your thoughts into notes and lists them here.`; the merge sheet `Merge Session #S-03` → `Merge note #N-03`, `No other synthesis sessions available to merge into.` → `No other note to merge into.`, a target's `• 3 notes` → `• 3 thoughts` (`• 1 thought`); the sheet of `Move Out` `Reassign Raw Note [#01]` → `Move thought #01`, `Select Target Clubbed Note` → `Choose a note`, `No other clubbed sessions available to merge into.` → `No other note to move it to.`, `Move to another clubbed note` / `Select an existing synthesis session to append this note.` → `Move to another note` / `Add this thought to a note you already have.`, `Make it an independent note` / `Detach this note into its own standalone synthesized session.` → `Make it its own note` / `This thought becomes a new note.`; under a note `ORIGIN RAW NOTES (3)` → `THOUGHTS (3)`; the status sheet `All sessions consolidated` → `All thoughts are in notes`; the tooltips of a note's actions `Merge Session`, `Delete Cluster`, `AI Style Re-Writer` → `Merge with another note`, `Delete note`, `Change style`; after a recording `Captured a new note [#17]` → `Thought #17 captured`. Only words changed: no behaviour, layout or key. **Nine more, the same afternoon** (the user, 2026-12-14, about 16:00: "yes, change all nine leftovers", on the list the orchestrator had sent with the sweep of every text): a note's last line `⏱️ 8m session` → `⏱️ 8 min of thoughts` (`1 h 5 min of thoughts` from an hour on); after `Make it its own note` `Promoted [#01] to independent synthesized note.` → `Thought #01 is now its own note.`; the style sheet's title `AI Style Re-Writer` → `Change style` and its first line `Select an on-device prompt preset to rewrite this synthesized note:` → `Choose how this note is written:`; stage 1 of the status sheet `1 audio recording transcribing` / `All raw voice recordings transcribed` → `1 recording being transcribed` (`2 recordings being transcribed`) / `All recordings transcribed`; on a typed thought's card `Written note` → `Written thought`; the tooltip of a thought's bin `Delete note` → `Delete thought`; in the native compose window `Discard this note?` → `Discard this thought?` and `The note could not be saved. Try again.` → `The thought could not be saved. Try again.` *Seen in the sandbox on the emulator: the note's last line and the style sheet's title and first line; the others are asserted by tests; the native window was not opened.* **Four more, found while doing this and approved the same day** (the user, 2026-12-14, about 16:15: "yes change the proposed names."): the in-app writing sheet's title `Written note` → `Write a thought`, its question `Discard this note?` → `Discard this thought?`, its message `Saved a written note [#05]` → `Thought #05 saved` (`Thought saved` without a number), and the choice of `Start after this many thoughts` in Settings `1 note`, `2 notes`, `3 notes` … → `1 thought`, `2 thoughts`, `3 thoughts` …. *Seen in the sandbox on the emulator: the sheet with its new title, `Thought #17 saved`, and the Settings row reading `3 thoughts`.* *Known*: the sheet's title now says the same as the hint in its field directly under it (`Write a thought` twice); told to the user with `New thought` as another title.
>
> **The names of the two screens (user, 2026-12-13, about 22:30) — supersedes every block, wireframe and example below that shows the first two tabs as `Capture` and `Synthesis`**: the user reads **`Thoughts`** for the first screen and **`Notes`** for the second. The user's words: "Screen names "Thoughts" and "Notes" look fine. Let's make the changes this time itself. I want my first users also to see a good finished product. do a good thorough check and ensure no flow is breaking due to renaming and there are no regressions." *What changes*: the two tab titles (`Thoughts`, `Thoughts (2)`, `Notes`, `Notes (1)`; the counts and their rule are as before); the label on each row of the search page (`Thoughts` or `Notes`); the tooltip of the small arrow on a thought listed under a note (`Open in Thoughts`); the second sentence of the question asked before a note is deleted (`Its 3 thoughts stay in Thoughts and become ready for Synthesis again.`); the heading of the first tip on the Tips screen (`Thoughts`). *What does not change (the orchestrator's reading of "screen names", told to the user, who may widen it)*: wherever the word names the step or the act it stays: `Synthesize Now`, `N thoughts ready for Synthesis`, the Synthesis section of Settings, the status words `Capturing`, `Captured` and `Synthesized`, the two stage rows `Capture` and `Synthesis` of the status sheet, the introduction's step `Synthesis`, `The Capture notification…`, `Capture and transcription work on this phone.`, `Capture is busy.`, `Keep capture ready in the background`, the widget's `Capture a thought`, the tip heading `Synthesis`. **In this document, in `PRODUCT_SPEC.md` and in code the two stages keep the names Capture and Synthesis**; a sentence here that says "the Capture screen" or "the Synthesis tab" means the screen whose tab the user reads as `Thoughts` or `Notes`. One file holds the two names (`lib/core/screen_names.dart`). *Seen on the Android 16 emulator in the sandbox on 2026-12-13 (tabs, search and a result opened, the delete question, a thought opened from a note, the Tips heading); not seen on the user's phone.* *Found while checking*: older texts that still called a note a "synthesis session", a "clubbed note" or a "cluster" and a thought a "raw note"; the user changed them the next day (the block below).
>
> **Round 8 (user, 2026-12-12, from a day of real use on two phones) — supersedes the blocks and sections below where they differ; each change is described in full where it belongs.** (1) **Status words** (decision 4): the Capture view panel and its bar title say `Capturing` and `Captured` where they said `Processing` and `Processed`; the words `Synthesized`, `Failed` and `Empty` and the card's `Enqueued` chip are unchanged (Section 5). (2) **A thought Synthesis could not write** (decisions 2 and 4) is a failed thought in Capture from its first failure: the failed chip, its text, one red line saying what happened and `Try again` (Section 5); the Synthesis screen's banner no longer carries a second, permanent line about it (Section 6). (3) **Messages** (decision 5): the status chip is the app's notification icon, with a red dot at its top-left corner while a failure message has not been seen, and, since 2026-12-13 (TASK-158), the dot of an unread note in the same place while no failure is unseen and a note is not read; its sheet opens with a `Messages` section (Section 3.D). The user decided on 2026-12-13 that the chip stays the one place: "existing button of top left icon works. we don't need a separate notification bell." (4) **A to-do box sits on the first line of its point** (decision 3, Section 6). (5) **`Send feedback`**, a small link in Settings between `Show introduction` and `Privacy policy` (decision 15, Section 10) *(since TASK-132 `Tips` stands between `Show introduction` and `Send feedback`, item 11)*. (6) **`(Recommended)`** after `Qwen3 4B` on phones that fit it (decision 18, Section 13). (7) **The introduction asks nothing**: the optional question about what the user does is removed (decision 9; the paragraph on it below is the build until 2026-12-12). (8) **A run's steps and its usual time** (decision 12; built 2026-12-12: two lines of text under the first line of the Synthesis banner and in the status sheet's Stage 2 tile, Section 3.E; this item first said "screens in progress"). (9) **A note in the user's own words** (answer r8-01, 2026-12-12, built as TASK-153): when the model cannot write a thought (exactly when: `PRODUCT_SPEC.md` FR5.5), its note is the thought exactly as said under the model's title, with one small line under its text and `Write again` (Section 6). (10) **The message for a thought that is part of a note** (answer r8-04): `This thought is part of a note. Changes go into the note.` and `Open note`, which opens the note with its text editor open; the old text is marked in Section 5. (11) **One-time hints and `Tips`** (decision 10, answers r8-06 and r8-04; built 2026-12-12 as TASK-132): nine small bubbles shown once each *(ten since the evening of 2026-12-12, commit 3447916, TASK-154: the tenth, `appWasClosed`, is about the app having been closed: (13) below)*, and a `Tips` link in Settings under `Show introduction` that lists them (Section 14, Section 10) *(since 2026-12-13, TASK-157, a tap on a tip, or its `Show me`, starts a tour that shows the tip in its place on Capture or Synthesis, with `Next`, `End tour` and `Done`: Section 14, `The Tour of the Tips`)*. (12) **The writing model is prepared once after it is set up** (answer r8-07, built 2026-12-12 as TASK-151): the chip reads `Getting ready`, the writing model's card says what is happening, and `Synthesize Now` answers in other words meanwhile (Section 3.F, Section 13). (13) **Thoughts that wait for the app are named in three places** (answer r8-03, 2026-12-12, 22:10: the user left the architecture as it is for this release and asked that it be said "at necessary places"; the three places and every wording are the orchestrator's design; built as TASK-154): (a) the idle capture notification's header reads `1 thought waits: open the app` or `N thoughts wait: open the app` while no app engine is attached and thoughts wait; its body stays symbols only (Section 12); (b) the text of the Settings switch `Keep capture ready in the background` while it is on reads `Instant capture from your notifications and lock screen. Your notes are finished in the background while Eudae stays in your recent apps. Uses very little battery while idle, under 1% a day. Android lists Eudae as an active app while this is on.` (Section 10; until the evening of 2026-12-12 (commit 3447916) it read `Instant capture from your notifications and lock screen, and your notes are finished in the background. …`); (c) a tenth one-time hint on Capture, after the first thought's: `Eudae writes notes while it stays in your recent apps. If you swipe it away, or Android closes it, that pauses until you open it again.` (Sections 5 and 14). (14) **The introduction's Synthesis step shows a real example** (the user's request of 2026-12-12 about 22:40: "one more point I had was to make the introduction synthesis page more descriptive. the current animation is only showing few notes merging into one. however i want the animation to show a real life example to give the user a better feel. make those changes as well."; the design and the choice of the example are the orchestrator's; built as TASK-156; `PRODUCT_SPEC.md` FR18.6): the earlier drawing (until the evening of 2026-12-12, commit 7e5428b), three card shapes each holding one grey bar that gathered into a stack and faded out while a separate note card of grey bars (the app's mark with a heading bar, and three bulleted bars) came in, is now three thoughts in readable words and, under them, the note Eudae wrote from them, drawn as a small note card. *Layout* (the drawing is 300 px wide at its natural size and is laid out in its own fixed text sizes, so the person's text size does not change it; the page scales the whole drawing; every line has its own room, so the height depends on the font only where a font is wide enough to wrap a line beyond it: 296 px in the test font, which is about 1.7 times as wide as a phone's, and 269 px in a phone's font (Roboto), measured 2026-12-13): three thought cards (`surfaceElevated`, a `borderSubtle` border, radius 12, 276 px wide, 10 px at the sides and 5 px above and below, 5 px between them, set 2, 22 and 8 px in from the left edge so that they look scattered), each with the icon of how it was captured (a microphone for a spoken thought, the written-note icon for a typed one; 14 px, `accentCapture`) and its words in 12 sp, `textPrimary` (the second thought has room for two lines); then the app's mark (16 px, `accentCapture`) between two short stems; then the note's card (288 px wide, 12 px of padding, radius 14, a border of `accentCapture` at 40 %, a soft shadow): the title in 13.5 sp bold with the folder chip at its right (`Personal`; pill radius, 11.5 sp semibold, `textSecondary` on `surfaceElevated`), the opening text, `To do` in bold, two points each with an empty box before its words (13 px, radius 4, 1.4 px `accentAI` border; the first point has room for two lines), and `From 3 thoughts` in 12 sp semibold in `accentAction`. **The air in the note (changed 2026-12-13, user, about 09:40, point 5, TASK-158)**: the user said "for the new addition of synthesis introduction example, the spacing of the synthesised note needs to be improved. it looks very cramped up." and that the spacing raised with the to-do checkbox fix was good. The user asked for the spacing to be improved; the figures are the orchestrator's: the note has 12 px of padding (it was 10), 6 px under its title (3), 10 px between its paragraphs (6) and 6 px above each point (3); the drawing is 21 px taller than before. *Motion*: one entrance of about 3.2 seconds, played once when the step becomes current (the step's eyebrow, title and body keep their 1.2 seconds): the thoughts one after another, then the connector, the note's card, its title, text and `To do`, the two points one after another and last `From 3 thoughts`; once the note is there the thoughts settle to 80 % opacity so that the note is what the eye rests on; it ends with everything visible. With the system's "remove animations" setting the final state appears at once. *Room*: the drawing of this step may be as tall as `min(330, 0.45 × the height of the step's page)`; the drawings of the other steps keep `min(260, 0.36 × height)`; at 360 × 640 the drawing is scaled by 0.84 in a phone's font and 0.765 in the test font (it was 0.82 in the test font before 2026-12-13; the tests check at least 0.8 in a phone's font, at the default text size only, and at least 0.75 in the test font, at the system's text size 1.0 and 1.3, which wraps two lines that take one line on a phone, the latter floor lowered from 0.8 by the decision above), at 360 × 800 and at 412 × 915 it is shown at its natural size. *Reading aloud*: the drawing is one element with one label that reads the example (`Example. Three thoughts: …`, then `Eudae's note, in the folder Personal: …` with its title, text and the `To do` points); the drawings of the other steps stay hidden from screen readers. Nothing in it can be tapped or typed in. *The words*, copied from `introduction_content.dart` and a real output of the app's writing pipeline (Qwen3 4B, the shipped profile; `PRODUCT_SPEC.md` FR18.6): the thoughts `Mom's birthday is on the fourteenth.` (spoken), `Book a table at that Italian place she likes` (written) and `And order a cake. Chocolate, no nuts.` (spoken); the note, in the folder `Personal`, titled `Mom's birthday`, text `Mom's birthday is on the 14th.`, `To do`: `Book a table at the Italian place she likes.` and `Order a chocolate cake, no nuts.`, `From 3 thoughts`. The step's eyebrow `Synthesis`, title `From scattered to sorted` and body are unchanged. *Seen* on the Android 16 emulator through `Show introduction` on 2026-12-12 and a screenshot sent to the user; their reaction is point 5 of their message of 2026-12-13 (above). The new spacing was seen on the emulator the same morning (10:04 to 10:07) in a debug build of the tree that was committed as `71e22ff` a minute later; a screenshot of it was sent to the user on 2026-12-13 and no reaction to it is recorded yet; not seen on the user's phone.
>
> **Notes, styles and two folder levels (user, 2026-12-07 to 2026-12-10) — supersedes Section 6's wireframe, folder dropdowns and style table where they differ; the contracts are in Section 6, Section 10 and Section 13.** (1) **The note a user sees**: the default style `Organised` writes a title (on the note's row), an opening line, the details as points and, only when something is still to be done, a `To do` section whose lines are boxes the user can tick; `Journal entry` writes a title and paragraphs, and the `Journal` folder defaults to it (`PRODUCT_SPEC.md` FR11.35, FR11.37). A tick is stored in the note's text, is not an edit, and survives a rewrite. (2) **Style pickers** (a note's style sheet and a folder's `Default style` sheet): `Write again` (first, notes only), `Organised`, `Journal entry` and `Original words` (last); `Short summary`, `Key points`, `Professional` and `Casual note` (user, 2026-12-07) and `Actionable next steps` (user, 2026-12-09) are hidden until verified; a note or folder already on a hidden style shows it as an extra, active row (FR11.39). (3) **Two folder levels** (user, 2026-12-07, FR11.40; the user's review answer of 2026-12-09: "looks right"): a folder may hold folders, never deeper, 24 folders at most; the folder panel, the move sheet and the Settings list show a folder inside another indented under it; a parent shows totals and lists its children's notes with its own; a note's folder reads `Parent › Child`; the folder editor has an `Inside` field; deleting a parent keeps its folders as top-level folders; the search also finds a note by the name of the folder it is inside. (4) **Previews (owner, 2026-12-08)**: the sandbox runs the production screens on mock data; there are no hand-made copies of them (Section 4). **The line about what the user does (FR11.41, user 2026-12-09 `fold-start`; built 2026-12-10)**: on the first run only, the introduction's Synthesis step shows, under its text, the caption `What do you do? (optional)`, one single-line field (hint `e.g. I run a small catering business`, at most 80 characters, drawn as the folder editor draws its fields) and the note `One line helps Eudae tell your work from the rest. You can change it later in Settings.` A line given there goes into the Work folder's description; `Skip` and finishing both keep it. The replay from Settings shows no field. The starter folders Work, Personal and Journal are described in neutral words that name no trade. **Removed 2026-12-12 (Round 8, decision 9)**: the introduction shows no field, caption or note about what the user does any more, on the first run or on the replay; the user removed the question from the introduction completely, because "by that point user does not even know that the app is fully private and will hesitate to share the information". The paragraph above describes the build until then. The question returns as a hint (TASK-132); **the user approved the hints with three wording changes on 2026-12-12 (Round 8, answer r8-06); the work question is a hint shown after the first note is written, with a field, `Save` and `Not now`; its text is in `TASKS.md` and is not copied here; not built yet.**
>
> **Writing outside the app (user, 2026-12-02 and twice on 2026-12-04) — supersedes the round-7 and round-6 rules for the notification, the widget and the compose window where they differ**: (1) **Notification, unlocked**: the microphone alone; expanded, the `✎` inline action beneath; a tap on the notification opens the app; no window is opened from it. (2) **Notification, lock screen**: `mic | pen`, no `✎` action; a tap on the pen or anywhere but the microphone opens the compose card over the lock screen with no unlock. (3) **Compose card**: neutral colours that follow the phone's light or dark mode (the phone's own neutral tones and accent from Android 12 on; plain greys before), 24 dp card, 16 dp field, pill buttons; the screen dims at once and the card rises together with the keyboard as one piece, then stays on it. (4) **Widgets**: `Record` (1 cell, microphone), `Write` (1 cell, pen), `Record & write` (2 cells, both); no text below three cells; two cells always show both symbols; three cells and wider keep the round-6 card with its text. (5) **Quick Settings**: one tile, `Record` (a `Write` tile was removed the day it was built, user decision 2026-12-04). Details: `PRODUCT_SPEC.md` FR9.28 and FR10.10.
>
> **Round 7 (user, 2026-11-29) — supersedes the round-6 block where they differ**: (1) **Bubbles**: light glass — a vertical wash of the text colour (`#F0EBE0` at 24 % → 12 %) over a 16 px blur, a 1 dp rim of the same colour at 32 %, a 14 px dark halo drawn outside the shape only; the microphone bubble keeps its accent rim, the stop bubble its solid tint. (2) **Top row, in sync**: the spark, still, in the place of the check: `( spark | ⚡n | turning spark )`. (3) **Notification**: collapsed `[ 🎙 ] [ ✎ ]` (pen → compose window); expanded: a wide `[ 🎙 ]` and under it the action `✎` (a text symbol, no words) that opens Android's inline field with the hint `Write a thought`. (4) **Capture view panel**: the Status group ends with `Empty` (microphone-off icon, secondary colour). (5) **Folder default style**: the sheet's last row is `Original words`. (6) **Switches**: every switch takes the theme — accent track with a dark thumb when on, a line-coloured track with a grey thumb and outline when off; no per-switch colours.
>
> **Round 6 (user, 2026-11-29) — supersedes Section 2.A's colour values and the round-5 block where they differ**: (1) **Palette Honey**: background `#151310`, card `#1F1C17`, raised card `#28241D`, line `#302B22`, text `#F0EBE0`, secondary text `#A8A091`, accent `#E5C98A` with `#221906` on it, warning `#E8B98A`, error and recording `#E39E96`. One card colour for every thought and note; state only by chips, dots, icons and words. The 20 options live in `lib/features/theme/app_palettes.dart`. (2) **Top row**: `( ✓ | ⚡n | spark )  [ Capture | Synthesis ]  ( ⚙ )` — two 44 dp circles around a 44 dp tab pill, symmetric, the left one never changes size. (3) **Editing in place**: the text stays where it is at full height with a thin accent outline; `Cancel | Save` is one bar on the keyboard; the bubbles step aside. (4) **Notification**: `[ 🎙 ] [ ✎ ]` and nothing else; recording: `0:06 / 5:00  [ ■ ]`. **Compose window**: a card above the keyboard with one text field, `Cancel` and `Save`. (5) **Style sheet**: first row `Write again`, last row `Original words`. (6) `Rewriting…  Stop` on a note being rewritten. (7) View buttons carry no dot; the text names the filter. (8) Written-note marker: a plain pen in the play button's place.
>
> **Round 5 (user, 2026-11-28) — this block supersedes the wireframes below where they differ; the wireframes are to be redrawn with the chosen palette.**
> - **No app-name bar.** One row under the status bar: status pill (left) · `Capture | Synthesis` segmented tabs (middle, taking the remaining width) · Settings gear (right).
> - **Bottom row on both screens: three translucent, glass-like bubbles**, 52 dp high — round pen (written note) · obround `Search` · round microphone (no text). While recording, the microphone bubble shows stop and the middle bubble shows a dot, the voice wave and `00:07 / 05:00`. The row steps aside while the keyboard is up, except during a recording.
>   ```
>   ┌──────────────────────────────────────────────┐
>   │ [⚡ 1 in Pipeline ▾] [ Capture | Synthesis ] ⚙ │
>   │ [≡ All thoughts ▾]                            │
>   │  …cards…                                      │
>   │ (✎)  (  🔍 Search                )  (🎤)      │
>   └──────────────────────────────────────────────┘
>   ```
> - **Search page**: one list, newest first; each row carries a `Thoughts` or `Notes` label (`Capture` or `Synthesis` until 2026-12-13), a title line, a snippet with the matched words in bold; choosing a row opens that thought or note in its screen.
> - **Capture**: one view control (`All thoughts ▾`) opening a side panel with the groups Show (All thoughts / Unread / Read) and Status (Any status / Processing / Processed / Synthesized / Failed; the words shown since 2026-12-12 are Capturing and Captured, see the Round 8 block above), each row with its count. A written note shows a pen where a voice thought shows play; a voice thought whose recording was removed shows a muted speaker. Tapping a waiting thought's text edits it in place.
> - **Synthesis**: tapping a note's text edits it in place (Save / Cancel under the field); a raw thought under a note opens Capture at that thought; `+` beside `Manage folders`; the folder chooser and the merge chooser have a search field; the Copy icon sits at the right end of the `From N thoughts` row.
> - **Folder editor**: a caption above each field (Name, Description, Default style); the style is chosen from a list sheet showing each style with its description.

The global top navigation shell clearly separates **AI Machine Processing** from **Human Cognitive Consumption**:

1. **Top AI Status Pill (`[ ⚡ X in Pipeline ▾ ]` / `[ 🌿 In Sync ▾ ]`)**:
   - Represents the aggregate state of the on-device AI pipeline.
   - When jobs are active or queued: Vibrant amber/cyan pill with bolt icon: `[ ⚡ 3 in Pipeline ▾ ]`.
   - When pipeline is fully caught up: Subtle emerald pill: `[ 🌿 In Sync ▾ ]`.
   - **Interactive Pipeline HUD (Tap to Open)**: Tapping this pill opens an interactive modal sheet detailing machine tasks across all 4 stages:
     - **Capture**: Audio files currently awaiting STT & grammar cleanup (`#06 transcribing`).
     - **Synthesis**: Blue capture notes ready to cluster (`2 raw thoughts ready`) + manual `[ ⚡ Synthesize Now ]` button.
     - **Insights**: Periodic refresh countdown (`Next daily refresh in 14h`).
     - **Action**: Synthesized notes awaiting action extraction (`All current sessions extracted`).
     - **Messages (Round 8, 2026-12-12)**: above the stage tiles, a `Messages` section lists what the app has to say (failures and notes not read yet; the chip shows a red dot for a failure not seen and the unread-note dot for notes not read); see Section 3.D. Only the Capture and Synthesis stages exist in the first release.

2. **Tab Headers with Zero-Suppression Numbers (Human Attention Currency)**:
   - Numbers on tabs strictly denote **unconsumed human value** (unread items or open commitments), eliminating ambiguous dots:
     - `Thoughts` (the Capture stage; the tab read `Capture` until 2026-12-13): Unread raw thoughts (e.g. `Thoughts (2)`).
     - `Notes` (the Synthesis stage; the tab read `Synthesis` until 2026-12-13): Unread synthesized notes (e.g. `Notes (1)`).
     - `Insights`: Unreviewed behavioral pattern alerts or mood shifts (e.g. `Insights (1)`).
     - `Action`: Incomplete / open to-do commitments (e.g. `Action (3)`).
   - **Zero-Suppression Contract**: When a stage has `0` unread/pending items, **the number is omitted entirely** (e.g. `Synthesis` instead of `Synthesis (0)`). This prevents visual clutter and draws the user's eye only to stages requiring attention.

### Visual ASCII Wireframe

```
┌────────────────────────────────────────────────────────┐
│  Eudae               [ ⚡ 3 in Pipeline ▾ ]  [ ⚙ ]  │ ◄── Logo + AI Pipeline Pill + Settings
├────────────────────────────────────────────────────────┤
│  ┌──────────────────────────────────────────────────┐  │ ◄── Persistent 4-Stage Segmented Bar
│  │ [Capture (2)] Synthesis (1) Insights (1) Action(3│  │     (Numbers = Unconsumed Value only;
│  └──────────────────────────────────────────────────┘  │      0-count stages show clean label)
│                                                        │
│  (Tapping [ ⚡ 3 in Pipeline ▾ ] opens Pipeline HUD:)   │
│  ┌──────────────────────────────────────────────────┐  │
│  │ 🧠 AI PIPELINE STATUS                     [ ✕ ]  │  │
│  │ • Capture:   1 audio transcribing (#06)          │  │
│  │ • Synthesis: 2 blue notes ready to cluster       │  │
│  │              [ ⚡ Synthesize Now ]                │  │ ◄── Instant manual override
│  │ • Insights:  Next daily refresh in 14h           │  │ ◄── Periodic compute protection
│  │ • Action:    All current notes extracted         │  │
│  └──────────────────────────────────────────────────┘  │
```

### D. Messages in the Status Sheet: One List for Failures and Unread Notes (Red Dot and Unread Dot on the Chip, `Messages` Section, Row Layout, Texts, Actions; Round 8, 2026-12-12; the Unread Dot, the Orchestrator's Design in Answer to the User's Report of 2026-12-13, and the User's Decision That the Chip Is the One Place, TASK-158)
The user (decision 5): "like a notification icon tab at the top. where the user can click and view all the notifications like 'x new messages in unread', 'x failed messages to synthesis' etc. we should still have the notification dot the way we have currently for unread messages. maybe similarly we can have a red dot on such error entries." **Who decided what**: the user asked for one common place for all such messages: a notification icon at the top, a click to see them all, the existing dot kept for unread notes and a red dot on error entries. **Everything below is the orchestrator's design, 2026-12-12**: the top row has no room for a third control at 360 dp, so the status chip is the notification icon and its sheet is the list; the dot's place and size, the `Messages` section, the row layout, the texts, the order, the 20 stored events and the rules for dismissing. Screenshots of the chip and of the sheet (invented data) were sent to the user; **no objection or approval of this design was recorded until 2026-12-13; since then the user has approved one part of it, that the chip is the one place (their message of about 09:40, point 3: "existing button of top left icon works. we don't need a separate notification bell."); no approval of the rest (the section, the rows, the texts, the order, the 20 stored events, the rules for dismissing) is recorded**. (Requirement FR20 in `PRODUCT_SPEC.md`; code `IMPLEMENTATION.md` 1.U.)
- **The dot on the chip** (`top_ai_pipeline_message_dot`): a 10 dp circle in the error colour (`accentError`) with a 1 dp ring in the background colour, 3 dp from the top and the left of the 44 dp circle, while a failure message has not been seen; the count badge of waiting thoughts keeps the top-right corner. The chip's spoken label gains `, 1 message` / `, N messages` (`In sync, 1 message`). Opening the sheet sees every failure it lists, also one that arrives while it is open.
- **The unread dot on the chip (the orchestrator's design in answer to the user's report of 2026-12-13, about 09:40, point 1; the user's own decision is point 3, that the chip stays the one place; TASK-158, commit `97673ca`)**: the user wrote, as a report of what they did not see, "I don't see the top left icon unread dots at least and there are no messages also corresponding to it when I open the mind pipeline view." The dot and all its rules below (one dot at a time with the failure first, it stays until the notes are read, 10 dp, the wording of the label, the key) are the orchestrator's. While no failure message is unseen and at least one note is not read, the same corner carries a dot in the colour of a note's own unread dot (`unreadDot`), key `top_ai_pipeline_unread_dot`, in the place and size of the red one (10 dp with a 1 dp ring in the background colour, 3 dp from the top and the left of the 44 dp circle). **One dot at a time**: an unseen failure shows the red dot (`top_ai_pipeline_message_dot`) and not the unread one. The unread dot stays until the notes are read, as the count in the `Synthesis (N)` tab does; opening the sheet does not remove it (it only sees failures). The chip's spoken label gains `, 1 unread note` / `, N unread notes` after the state, and after `, N messages` when both apply (`In sync, 1 message, 1 unread note`); the count is `unreadNotesMessageCountProvider`, read from the list of messages. *Why it was missing*: what the user saw was checked on their phone at 09:44: the tab said `Synthesis (1)`, the sheet listed `1 note you have not read yet.`, and the chip had no dot, because the dot had been built for failures only. The other half of the report, "there are no messages also corresponding to it when I open the mind pipeline view", has a simpler cause: when the user looked (09:22 to 09:32) no note was unread yet, so the list of messages was empty (and a section with nothing to say draws nothing); the note of the 09:40 run came after, and at 09:44 the tab said `Synthesis (1)` and the list had its line. *Seen* on the Android 16 emulator on 2026-12-13 (the dot on the chip, its label reading `In sync, 8 unread notes`); not seen on the user's phone.
- **The `Messages` section**: the first thing under the sheet's title line (`Mind Pipeline Status`, `Everything is processed on this phone`) and above the stage tiles. Its title `Messages` is 13 sp bold in the primary text colour; the rows follow 8 dp below, 6 dp apart, and 18 dp of space close the section. While there are no messages the section draws nothing, no title and no gap. The sheet scrolls, because with several messages it is taller than a small screen (`TASKS.md` records that five messages measure 356 dp at 360 x 780 with the phone's font).
- **A row** (`notice_row_<id>`): a card-coloured box with the subtle border and the button radius; padding 12 dp left, 6 dp top, 44 dp right on a failure (so the text never runs under the `×`; 12 dp on information). A dot of 8 dp (`notice_dot_<id>`; the error colour on a failure, the ordinary unread-dot colour `unreadDot` on information) sits level with the first line; the text (12.5 sp, line height 1.3, primary colour) starts 18 dp from the row's content edge and wraps; the action (`notice_action_<id>`) is under the text, left-aligned with it, drawn 32 dp high in the action accent colour, 12.5 sp bold, with a touch area of 44 dp that reaches past what is drawn (`ExtendedHitArea`); a failure has a `×` (`notice_dismiss_<id>`, tooltip `Dismiss`, an 18 dp close icon in the secondary colour) in a 44 dp box in the row's top-right corner that takes no room of its own. A message with an action ends with the 32 dp button and a 4 dp space under it (the row's bottom padding is then 0); a message with no action (a note too long for a short summary) has no button and no such space, and its bottom padding is 8 dp.
- **Order and texts** (failures first; stored events newest first, then thoughts, recordings, then information):

| Message | Text | Action | Dot, `×` |
| :--- | :--- | :--- | :--- |
| Thoughts Synthesis could not write | `1 thought could not be written into a note.` / `N thoughts could not be written into notes.` | `View`: closes the sheet and shows Capture under `Failed` | red, `×` |
| Recordings that could not be transcribed | `1 recording could not be transcribed.` / `N recordings could not be transcribed.` | `View`: Capture under `Failed` | red, `×` |
| A rewrite the user chose that failed | `#S-01 could not be rewritten as Journal entry. It is unchanged.` | `Try again`: asks for the same rewrite and removes the message | red, `×` |
| A rewrite that was not a style change that failed | `#S-01 could not be written again. It is unchanged.` | `Try again` | red, `×` |
| A note too long for a short summary | `#S-01: This note is too long for a short summary. It is unchanged.` | none (it fails the same way every time) | red, `×` |
| A run that failed | `Synthesis stopped before it finished. What was waiting is still waiting.` | `Try again`: closes the sheet and starts a run as `Synthesize Now` does | red, `×` |
| Notes not read yet | `1 note you have not read yet.` / `N notes you have not read yet.` | `View`: closes the sheet and shows Synthesis under `Unread`, every folder | ordinary unread dot, no `×` |

- **When a row goes away** is FR20.4: `×` dismisses a failure (a dismissed thoughts or recordings message comes back only when another thought or recording fails); a rewrite's message goes when that note is rewritten, edited by hand, deleted or merged away; the run's message goes when a later run completes or finds nothing to do; the unread message goes when the notes are read.
- **The short messages at the bottom of the screen stay** (`Could not rewrite this note as "Journal entry". It is unchanged.`, `This note is too long for a short summary. It is unchanged.`, `Synthesis started.`, `Synthesis finished. N thoughts could not be written.` with `View`). A style chosen while no writing model is chosen applies nothing and says `Choose a writing model first` with `Choose` for 4 seconds (the same text and action as a `Synthesize Now` with no model).
- **Sandbox**: the production sheet on the mock world of `previews/` holds a failed Journal rewrite, a failed run, a failed thought, a failed recording and unread notes (`SynthesisPreviewData.messages`, `PreviewNoticeLogStore`).

```
┌────────────────────────────────────────────────────────┐
│                          ───                           │
│  ✦ Mind Pipeline Status                          [ ✕ ] │
│  Everything is processed on this phone                 │
│                                                        │
│  Messages                                              │ ◄── Only while there is a message
│  ┌──────────────────────────────────────────────────┐  │
│  │ ● Synthesis stopped before it finished. What     │  │ ◄── Red dot; text starts 18 dp in
│  │   was waiting is still waiting.               ×  │  │ ◄── × dismisses (44 dp box in the corner)
│  │   Try again                                      │  │ ◄── The one action, under the text
│  └──────────────────────────────────────────────────┘  │
│  ┌──────────────────────────────────────────────────┐  │
│  │ ● #S-01 could not be rewritten as Journal        │  │
│  │   entry. It is unchanged.                     ×  │  │
│  │   Try again                                      │  │
│  └──────────────────────────────────────────────────┘  │
│  ┌──────────────────────────────────────────────────┐  │
│  │ ● 1 thought could not be written into a note. ×  │  │
│  │   View                                           │  │
│  └──────────────────────────────────────────────────┘  │
│  ┌──────────────────────────────────────────────────┐  │
│  │ ○ 3 notes you have not read yet.                 │  │ ◄── Information: ordinary dot, no ×
│  │   View                                           │  │
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  ① Capture    All raw voice recordings transcribed     │ ◄── The stage tiles as before
│  ② Synthesis  …                                        │
│  Memory line                                           │
└────────────────────────────────────────────────────────┘
```

### E. What a Synthesis Run Shows While It Works: Steps, Time So Far and "Usually About N Min" (Specified 2026-12-12 in TASK-149; Built the Same Day: Two Lines Under the First Line of the Synthesis Banner and in the Status Sheet's Stage 2 Tile)
> *History*: until the evening of 2026-12-12 this section said the screens were in progress and described only what `TASKS.md` specified. Part 2 is built (`TASKS.md` TASK-149, "Part 2 built"; code `IMPLEMENTATION.md` 1.V); what follows is the build.

The user (decision 12) asked to show exact steps during a run (`Sorting 5 thoughts`, `Writing note 2 of 3`) and a rough range learned from the phone's own earlier runs ("usually about 2 minutes"). The requirement is FR11.42 in `PRODUCT_SPEC.md`. The lines, the rounding rule and the method behind the estimate (median, percentiles, the thresholds of three and ten runs, the 45-second rule) are the orchestrator's design, 2026-12-12; the user has not been asked about them.
- **The two lines** (`SynthesisRunLine`, keys `synthesis_run_step` and `synthesis_run_time`): the step over the time, both in 11.5 sp secondary text (the secondary colour at 90 %), both wrapping, so the lines never overflow at 360 dp:

```
Writing note 2 of 3
1:10 so far · usually about 2 min
```

- **The step** (from the moment the run holds the writing model; nothing is drawn while no run works): `Getting the writing model ready` while the model loads; `Sorting 5 thoughts` (`Sorting 1 thought`) while the new thoughts are sorted into notes and folders; `Writing note 2 of 3` while a note is written from new thoughts; `Rewriting note 1 of 2` while a flagged note is written again. A run that writes or rewrites one note says `Writing your note` / `Rewriting your note`, because "note 1 of 1" counts nothing.
- **The time so far**: `m:ss so far` (`0:07 so far`, `1:10 so far`, `12:03 so far`): minutes are not padded and not wrapped into hours, a part of a second is dropped, a negative time (the clock was set back) counts as zero. It is counted from the moment the run holds the writing model, not from the press of the button. It is redrawn once a second by a timer that exists only while a run works (made when the run begins, cancelled when it ends and when the widget goes); the clock it reads is `synthesisRunClockProvider` (a test or a preview moves it by hand).
- **The usual time** (`usually …`, after the time and ` · `): only in the `writing` and `rewriting` steps (before them the words the run will read are not known) and only when the phone has an estimate from its own earlier runs (FR11.42: at least three runs of the model, a range only once ten back it); otherwise nothing is added. Said in whole minutes, never seconds and never a countdown: a minute count is the seconds over 60, rounded, and at least 1. A range whose two ends are different minutes is said as it is, `usually 2 to 4 min`; otherwise (no range, or both ends the same minute) the typical time is said alone: `usually about 2 min`, or `usually under a minute` when it is under 45 seconds (it would round to one minute and overstate a run that is mostly short).
- **Where the two lines appear**: (1) **in the Synthesis banner**, under its first line (`N thoughts ready for Synthesis` and `Synthesize Now`), in line with the text of that line (24 dp in, 2 dp below it); the banner exists only while thoughts wait, so a run that only rewrites notes shows no banner and tells its step in the status sheet only. (2) **in the status sheet's Stage 2 tile** (`Synthesis`), under `N thoughts ready for Synthesis` when thoughts wait, and in place of `Writing your notes` / `Rewriting N notes` when none do; only while a run works (otherwise Stage 2 says what it said before). The two places show the same lines.
- **Spoken**: a screen reader reads the two lines as one sentence, `step. time`; the lines are not a live region, because the time changes every second and is not to be announced.
- **Known and left** (`TASKS.md`): the usual time is never withdrawn when a run takes longer than usual (`6:40 so far · usually 1 to 2 min`); the time starts when the run holds the model, not when the button was pressed; a run that only rewrites notes shows its step in the status sheet only.
- **Sandbox**: the preview entry `synthesis_run`, `The app during a Synthesis run (frozen at Writing note 2 of 3)` (`PreviewWorldSpec.synthesisRun()`), holds a run at `Writing note 2 of 3` with the time at `1:10` (`PreviewFrozenRun`: the world's run clock stands still, so the picture is the same whenever it is looked at), on twelve invented earlier runs of the 4B (70 to 175 words, about 0.8 s a word; twelve are enough for a range); by the rule above those runs give `usually 1 to 2 min`. A run started by hand in the entry `The app (Capture, Synthesis, Settings)` goes through preparing, sorting, writing and rewriting in about 2.5 s. Screenshots of the banner and the sheet were sent to the user.

### F. What the App Shows While It Reads Its Instruction Texts Once After a Writing Model Is Set Up (`Getting ready` on the Chip, the Line on the Model's Card, the Run Line, the Answer to a Synthesis Asked for by Hand; Round 8, Answer r8-07; Built 2026-12-12, TASK-151)
**Who decided what**: the user answered `yes` (answer r8-07) to the question as put: the app reads its instructions once right after the writing model is downloaded or chosen, and **the setup screen says so** (about 2 minutes with the app open; the writing model is in memory during that time, as it is during a Synthesis). *Told to the user in chat on 2026-12-12, no objection or approval recorded*: that meanwhile the chip and `Synthesize Now` say the app is getting ready. **Designed by the orchestrator, 2026-12-12; `TASKS.md` does not record that the user was told these**: the exact wording of the card's line, of the step, of the chip and of the answer to a manual Synthesis, and which places show it. (Requirement FR16.11 in `PRODUCT_SPEC.md`; code `IMPLEMENTATION.md` 1.Y.)
- **The writing model's card** (Section 13): under the state line (`In use`, `Ready`), 8 dp below it, one line of 12.5 sp text in the secondary colour with height 1.4, key `model_preparing_<model id>`: `Getting ready for your first notes. This takes about two minutes and happens once.` It is on the card of the model whose file is being read, only while that happens, and only on a card that fits the phone.
- **The status chip** (Section 3.C): while the preparation holds the writing model, the chip's turning spark is the same as during a Synthesis run, and its tooltip and spoken label are `Getting ready` instead of `Synthesizing` (the words `In sync` and `N in pipeline` are unchanged). No count and no red dot change.
- **The run line** (Section 3.E): the step is `Reading the instructions for the first time` for every text read, and the time line is `m:ss so far` with no `usually` part (the usual time is said only while notes are written). It shows in the Synthesis banner when thoughts wait and in the status sheet's Stage 2 tile, as for a run.
- **A Synthesis asked for by hand meanwhile**: the visible `Synthesize Now` buttons are disabled while anything holds the writing model (FR11.16), as during a run; a request that reaches the app all the same (for example `Try again`, which starts a run as `Synthesize Now` does) is answered at the bottom of the screen with `Eudae is getting ready for your first notes. Try again in a minute or two.` in place of `Synthesis is already running.`
- **When it ends**: nothing is announced and no message is made; the card's line, the chip's wording and the run line simply go. What was waiting (a note flagged for a rewrite, thoughts whose time had come) is looked at again at that moment (`IMPLEMENTATION.md` 1.Y).
- **Not shown**: at start-up, after an update of the app, when the speech model is set up; and not for a model the app picks itself (Section 13).
- **Sandbox**: the preview entry `On-device models: reading the instructions (frozen)` (`model_setup_reading`, `PreviewWorldSpec.modelSetupReading()`) holds the model setup screen on a phone with the speech model and the 4B ready and in use, with the preparation frozen at the third of four texts and `0:45` (`PreviewFrozenRun.reading`), so the line on the card can be looked at without waiting two minutes.

---

## 4. UI/UX Modification SDLC & Sandbox Architecture

```
previews/
├── main_preview.dart                 # Preview sandbox runner: flutter run -t previews/main_preview.dart -d macos
├── preview_gallery.dart              # Thin strip (the menu of entries) over one entry in a phone-wide column
├── preview_entries.dart              # The entries: PreviewEntries.production (screens of lib/), then PreviewEntries.designMocks
├── preview_world.dart                # PreviewWorldSpec (the phone the app runs on) and PreviewWorld (every provider override)
├── preview_fakes.dart                # In-memory stand-ins for every service that would reach the phone
├── preview_stores.dart               # In-memory stand-ins for the settings stores (no shared preferences)
├── synthesis_preview_data.dart       # Mock thoughts, notes, queue and two-level folders (production models)
├── design_mocks_page.dart            # The page `Design mocks (not built)`: Insights and Action tabs
├── mock_data.dart                    # Typed mock data of the design mocks only (Insights, Action)
└── screens/
    ├── insights_screen_preview.dart  # Design mock, Screen 3: Insights (not built)
    └── action_screen_preview.dart    # Design mock, Screen 4: Action Engine (not built)
```

**What the sandbox is (owner's decision 2026-12-08)**: `previews/` runs the **production app of `lib/`** (the navigation shell, Capture, Synthesis, Settings, the search, the model setup and the introduction) under Riverpod provider overrides. There are no hand-made copies of production screens, no preview theme (the theme is the app's own) and no scenario switcher inside an entry: a state is reached the way a user reaches it.
- **Entries**: the gallery strip's menu lists `IN THE APP` — `The app (Capture, Synthesis, Settings)`, `The app during a Synthesis run (frozen at Writing note 2 of 3)` (entry `synthesis_run`, added 2026-12-12: a run held at `Writing note 2 of 3` and `1:10`, Section 3.E), `Hints (a new user: each shows once, the next after it was dismissed)` (entry `hints`, added 2026-12-12, Section 14), `First launch (introduction, then an empty app)`, five `On-device models: <state>` entries (nothing downloaded, speech downloading, 4B ready and in use, phone too small for 4B, no model fits) and `On-device models: reading the instructions (frozen)` (entry `model_setup_reading`, added 2026-12-12, Section 3.F) — and, apart, `NOT IN THE APP YET` — `Design mocks (not built)`. Leaving an entry throws its world away, so every visit starts as new. On a window wider than a phone the app is shown in a 412 dp column.
- **Nothing real is touched**: no native service, model, microphone, database, shared preferences, file or network. Every service that would reach the phone is replaced by an in-memory stand-in (`preview_fakes.dart`, `preview_stores.dart`); the production screens, providers and notifiers run on them unchanged. A choice made in a preview is kept until the entry is left and never written anywhere.
- **Mock data**: the thoughts, notes and queue of the app are production models (`synthesis_preview_data.dart`), dated relative to today. `mock_data.dart` serves the design mocks only; no screen that exists shows anything from it.
- **Design mocks**: screens of later stages that are not built (Insights, Action) are drawn by hand with mock data under `Design mocks (not built)`, apart from the screens that exist. A design mock is promoted to `lib/` once the user approves it, and its mock is then removed.
- **Run**: `~/flutter/bin/flutter run -t previews/main_preview.dart -d macos`. The project has a macOS target and no web target. Never run it on the phone that holds the real notes: a debug install replaces the installed app (same application id).
- **Tests**: `test/previews/` opens every entry on a 360 dp phone and checks the stand-ins, the mock data and that the preview touches nothing real. The procedure is the skill [`eudaemonia-preview-sandbox`](file:///Users/harshmavani/Documents/Eudemonia/.agents/skills/eudaemonia-preview-sandbox/SKILL.md).

---

## 5. Screen 1: Capture — Instant Voice Stream & Unfiltered Feed

### Screen Overview
The default landing screen. Displays all captured thoughts in reverse-chronological order. 
- **AI Processing Scope**: Strictly **Speech-to-Text (STT)** and **basic language cleanup** (grammar correction, filler word removal, punctuation) via local LLM.
- **Card State Color Accents (Processing Pipeline Transparency)**:
  - Cards do not carry folder tags (folders live under Synthesis), but indicate cognitive state via **background and border color coding**:
    - **Yellow (`stateEnqueuedBg` / Amber `#F59E0B`)**: Pending audio queue processing / STT transcription.
    - **Blue (`stateProcessedBg` / Electric Blue `#3B82F6`)**: Post-STT and language cleanup completed; raw thought ready for synthesis.
    - **Green (`stateSynthesizedBg` / Emerald `#10B981`)**: Synthesis completed (this raw thought has been clubbed into a synthesized session).
    - **Red (`stateFailedBg` / Rose `#EF4444`)**: Processing failed (with 1-tap retry button).
- **A thought Synthesis could not write (requested by the user, Round 8, decisions 2 and 4; the card's lines and `Try again` designed by the orchestrator, 2026-12-12)**: it is a failed thought from the first run that failed it, listed under `Failed` and not under `Captured`, so the view panel's counts still add up (FR9.25). Its card keeps the thought's text, which a tap edits in place like any waiting thought's; under the text one line of 12.5 sp medium-weight text in the error colour says what happened: `Could not be written into a note: the model's answer was not usable.` or `Could not be written into a note: Synthesis stopped three times before it was done.`; the footer shows the chip `⚠️ Failed`, the red button `Try again` and `Edit`, which wrap onto a second line where the phone is narrow. `Try again` makes the thought wait again and starts a run as `Synthesize Now` does. The `View` of a message about failed thoughts, and of the end-of-run message `Synthesis finished. N thoughts could not be written.`, shows the Capture tab under `Failed` with the view panel's Show choice reset to all, so every failed thought is listed. The Synthesis screen shows nothing permanent about such thoughts (Section 6). *(Changed 2026-12-12, Round 8, answer r8-01, TASK-153: a thought whose write turn gave no valid note (after the strict second try where there is one, after the single try otherwise; exactly when and who decided what: `PRODUCT_SPEC.md` FR5.5) is no longer failed; it is a note in its own words (Section 6) and its card says `Synthesized in #S-NN` like any other. So the first red line, `…the model's answer was not usable.`, is now seen only on a thought for which the model gave no valid folder reply; the second line and the buttons are unchanged.)*
- **A thought that is part of a note (user 2026-11-29, decision 14 of Round 6; message and `Open note` changed 2026-12-12, Round 8, answer r8-04, TASK-132)**: tapping the text of a synthesized thought does not edit it (the user's rule, `PRODUCT_SPEC.md` FR9.21); a SnackBar floats clear of the bottom bubbles for 4 seconds (key `synthesized_edit_notice`, surface-raised background, primary text) with the text `This thought is part of a note. Changes go into the note.` and the action `Open note` (key `synthesized_edit_open_note`, accent colour). *Superseded text, until 2026-12-12 (answer r8-04: "sure let's keep it and make the message and 'open note' clearer")*: `This thought is part of a note. Edit the note in Synthesis.` **`Open note`** now shows the thought's note in the Synthesis tab (opened, scrolled to, glowing for a moment, as before) **with its text editor already open** at the end of the text (the same editor as `Edit text`, Save and Cancel on the keyboard); it was only the note brought into view before. The message is shown at every tap, not once; the user's `Replace a word` is for the next release (TASK-152) and is not here.
- **The first-thought hint (Round 8, decision 10; answer r8-06)**: under the newest thought that has its text, once, a bubble with the user's own words (Section 14).
- **The hint about the app having been closed (the eleventh item of the list put to the user, answer r8-06, and answer r8-03, 2026-12-12; TASK-154)**: under the same thought, once, after the first-thought hint was dismissed and only when this start of the app found thoughts that had waited for it: `Eudae writes notes while it stays in your recent apps. If you swipe it away, or Android closes it, that pauses until you open it again.` With `Got it`; Capture shows one hint per visit (Section 14).
- **Compact Dual Dropdown Filter Bar**:
  - Located directly above the feed to preserve vertical space and maintain visual uniformity with the Synthesis screen's dropdown controls:
    - **Triage Filter Dropdown**: `[ 👁️ All Triage ▾ ]` (`All`, `Unread`, `Read`).
    - **Status Filter Dropdown**: `[ ⚡ All Statuses ▾ ]` (`All Statuses`, `Processing`, `Processed`, `Synthesized`, `Failed`). *(Superseded twice: the two dropdowns became the one view panel in round 5, and since 2026-12-12, Round 8, decision 4, the words shown for `Processing` and `Processed` are `Capturing` and `Captured`; the other words are unchanged.)*
- **Daily Sequence Numbering**: Every raw note receives a daily number (`#01`, `#02`, `#03`...). The counter **resets to `#01` every day** at midnight.
- **Permanent Numbering On Delete**: If a note is deleted, later notes **retain their assigned number** (e.g., deleting `#02` leaves `#01`, `#03`, `#04`). Gaps are intentional to preserve citation and voice audio permanence.
- **Card Heading Layout Contract**:
  - Exact element ordering: **`[# Number]`** $\longrightarrow$ **`[ ▶ Audio Playback ]`** $\longrightarrow$ **`[ • Unread Dot ]`** $\longrightarrow$ **`[ 🗑️ Delete Action ]`**.
  - Placing the playback button immediately after the sequence badge guarantees that note numbers and audio controls remain in **identical, uninterrupted horizontal alignment** across all cards, whether read or unread. When read, the unread dot is simply hidden without causing layout jitter or a "missing content" gap between the number and player.
- **Card Bottom Section**:
  - Formatted strictly as **Date then Time**: `DD/MM  HH:MM AM/PM` (e.g. `05/11  09:42 AM`).
  - Followed by action trigger: `[ ✎ Edit ]`. (Raw capture is strictly STT and grammatical cleanup; high-level AI Style Re-writing operates on the final synthesized note in the Synthesis screen).
- **Interactive Floating Capture Trigger**:
  - Prominent, high-contrast floating capsule hovering at the bottom center of the screen, elevated above the scrolling list.
  - Large mic icon (`20sp`), visual `"/"` slash separator, and explicit hint text:
    `[ 🎙️  /  Press Vol Up + Down to Capture ]`
  - **Clickable Soft Trigger**: Tapping this floating pill starts recording immediately (providing an in-app soft trigger alternative to physical volume buttons).
  - **Interactive Waveform & Loader**: When recording is initiated, the button dynamically transforms: the mic icon and text are replaced by a **live pulsating audio waveform / listening loader bar** inside the button itself, with elapsed timer (`00:04`). Tapping the button again stops recording, immediately dismisses the waveform, and enqueues the note as a Yellow pending card in the feed with clean, concise SnackBar feedback: `"Thought #0X captured"` (`"Captured a new note [#0X]"` until 2026-12-14) (free of internal implementation or debug filler text).
- **Text Modification Options**:
  - **Manual Edit**: Inline or bottom sheet text editor to correct any transcript details manually.

### Visual ASCII Wireframe

```
┌────────────────────────────────────────────────────────┐
│  Eudae                    [ ⚡ 1 pending ]  [ ⚙ ]  │ ◄── Header & Live Queue
├────────────────────────────────────────────────────────┤
│  ┌──────────────────────────────────────────────────┐  │
│  │  [ Capture (6) ]  Synthesis   Insights   Action  │  │ ◄── Stage Switcher (Capture Active)
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  FILTERS:                                              │
│  [ 👁️ All Triage ▾ ]    [ ⚡ All Statuses ▾ ]           │ ◄── Compact Dropdown Filters (replaces chip rows)
│                                                        │
│  TODAY — 05/11 (#01 - #06)                             │ ◄── Daily Grouping & Reset Counter
│                                                        │
│  ┌──────────────────────────────────────────────────┐  │ ◄── 🟡 Yellow Card (Pending Processing)
│  │ [#06]  [ ▶ 00:05 ]  •                    [ 🗑️ ] │  │
│  │ ⏳ Transcribing audio and cleaning speech...     │  │
│  │ ──────────────────────────────────────────────── │  │
│  │ 05/11  10:15 AM                   [ Processing ] │  │
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  ┌──────────────────────────────────────────────────┐  │ ◄── 🔵 Blue Card (STT + Language Cleaned)
│  │ [#04]  [ ▶ 00:08 ]  •                    [ 🗑️ ] │  │     (Awaiting session synthesis)
│  │ "Need to verify whether the accessibility key    │  │
│  │  debouncer works properly when device is locked" │  │
│  │ ──────────────────────────────────────────────── │  │
│  │ 05/11  09:42 AM                         [ ✎ Edit ]│ │ ◄── Date then Time: "DD/MM  HH:MM", Manual Edit
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  ┌──────────────────────────────────────────────────┐  │ ◄── 🟢 Green Card (Synthesized into #S-02)
│  │ [#01]  [ ▶ 00:04 ]                       [ 🗑️ ] │  │
│  │ "Idea about splitting raw & processed notes..."  │  │
│  │ ──────────────────────────────────────────────── │  │
│  │ 05/11  07:10 AM  • Synthesized in #S-02          │  │
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  ┌──────────────────────────────────────────────────┐  │ ◄── 🔴 Red Card (Processing Failed)
│  │ [#02]  [ ▶ 00:02 ]                       [ 🗑️ ] │  │
│  │ ⚠️ No speech detected in audio recording         │  │
│  │ ──────────────────────────────────────────────── │  │
│  │ 05/11  07:40 AM                     [ ↻ Retry ]  │  │
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│     ┌────────────────────────────────────────────┐     │ ◄── FLOATING CLICKABLE TRIGGER (Sticky)
│     │   🎙️   /   Press Vol Up + Down to Capture   │     │     (Tap to start recording / or use Vol keys)
│     └────────────────────────────────────────────┘     │
│       (When Recording: [ ⏹  |||||||||||  00:04 ])      │ ◄── Morphing listening waveform loader inside button
└────────────────────────────────────────────────────────┘
```

### Component Contract & Sandbox
- **Sandbox**: the production `CaptureScreen` in the preview entry `The app (Capture, Synthesis, Settings)` (`previews/preview_entries.dart`), on the mock thoughts and queue of `previews/synthesis_preview_data.dart`; no hand-made copy exists (`previews/screens/capture_screen_preview.dart` was deleted 2026-12-08).
- **Production Target**: `lib/features/capture/presentation/capture_screen.dart`
- **Key Parameters**:
  - `String activeTriageFilter`: Selected triage dropdown value (`all`, `unread`, `read`).
  - `String activeStatusFilter`: Selected status dropdown value (`all`, `processing`, `processed`, `synthesized`, `failed`).
  - `List<RawNoteItem> notes`: Ordered list of raw notes containing:
    - `String id`: Unique persistent ID.
    - `int dailySequenceNumber`: `#01`, `#02`, `#03` (calculated relative to capture date, immutable on deletion of sibling notes).
    - `DateTime timestamp`: Precise time of capture. Formatted at card footer as `intl.DateFormat('dd/MM  hh:mm a').format(timestamp)`.
    - `String audioFilePath`: Path to local PCM/WAV recording.
    - `Duration audioDuration`: Recording duration.
    - `String cleanedText`: STT transcript with grammar and filler cleanup.
    - `bool isUnread`: Toggles electric blue unread indicator dot (`unreadDot`).
  - Callbacks:
    - `onSelectTriageFilter(filter)`: Updates triage dropdown filter.
    - `onSelectStatusFilter(status)`: Updates status dropdown filter.
    - `onPlayAudio(noteId)`: Toggles playback of raw voice.
    - `onDeleteNote(noteId)`: Removes note permanently (without renumbering later notes).
    - `onManualEdit(noteId, newText)`: Updates text manually.
    - `onToggleReadStatus(noteId)`: Clears unread indicator dot.

---

## 6. Screen 2: Synthesis — Clustered & Synthesized Sessions

### Screen Overview
The second screen in the application. Thoughts captured in close proximity or sharing strong semantic similarity are automatically clustered and synthesized into structured notes.
- **Synthesis Bar, Folder Button & Folder Panel (replace the dual dropdown filter bar)**:
  - One row at the top of the tab, fitting 360 dp: on the left the **folder button**, which names what is listed (`All notes ▾`, a folder's name, or the read filter in front: `Unread · Work`); on the right the open-all / collapse-all toggle and the `Read | Edit` switch.
  - The folder button opens the **Folder Panel** (wireframe below): the triage chips `All`, `Unread`, `Read` at the top (filtering new against reviewed notes), the row `All notes`, one row per folder with its note count and an unread badge, and the footer `Manage folders` with a `+` that adds a folder.
  - **Two folder levels (user decision 2026-12-07, `PRODUCT_SPEC.md` FR11.40)**: a folder may hold folders, never deeper; at most 24 folders, `Uncategorized` included. A folder inside another is listed directly under it, indented. A folder that holds folders shows **totals**, and selecting it lists its own notes and its folders' notes together; selecting a folder inside another lists only its own.
  - Strict **Single-Folder Discipline**: Synthesized notes are strictly assigned to one folder of the user's list (names are unique across both levels). Unconstrained auto-tagging or arbitrary tag generation is prohibited to prevent tag explosion and naming chaos.
- **Card State Color Accents (Pipeline Maturation Transparency)**:
  - Synthesis cluster cards reflect lifecycle state via border and background color accents:
    - **Yellow (`stateEnqueuedBg` / Amber `#F59E0B`)**: Currently re-synthesizing / regenerating (e.g. after style change or raw note ejection).
    - **Blue (`stateProcessedBg` / Electric Blue `#3B82F6`)**: Synthesized narrative ready; action extraction pass queued / pending.
    - **Green (`stateSynthesizedBg` / Emerald `#10B981`)**: Action extraction pass completed (promoted to Action stage).
      > [!IMPORTANT]
      > **The Zero-Action Rule**: Green represents **Action Extraction Pass Completed**, not "has tasks". If a reflective or journal entry yields 0 action items, it still turns Green once the LLM extraction pass concludes, confirming the thought is fully processed and closed.
- **Unread Indicator Dot (`• Unread`)**:
  - Each cluster card hosts an electric blue unread dot when newly synthesized. Tapping or inspecting the card marks it as read, decrementing the `Synthesis (X)` header count.
- **Pending Batch Synthesis Banner & Manual Override**:
  - When unprocessed Blue capture notes exist in the queue, a quiet banner appears above the cluster list:
    `[ 🧩 3 raw thoughts ready to cluster • [ ⚡ Synthesize Now ] ]`
  - Allows users to bypass the automatic batch threshold ($X$ capture messages or $Y$ minutes of quiet) to cluster thoughts on demand immediately.
  - **Changed 2026-12-12 (Round 8, decisions 2 and 4)**: the banner says only how many thoughts are ready (`N thoughts ready for Synthesis`) and counts waiting thoughts only. Until then it carried a second line for thoughts a run could not write (the user saw `1 thought could not be written… the reply was incomplete…` permanently on the Synthesis screen and could not dismiss it: "there should not be a persistent error message always which cannot be dismissed"). That line is gone; such thoughts are failed thoughts in Capture (Section 5) and are told in the Messages list (Section 3.D). A screen whose only waiting thoughts failed shows no banner. A run started by hand that ends having failed thoughts says `Synthesis finished. N thoughts could not be written.` with `View` (also when it ends minutes after `Synthesis started.`).
  - **Hints (Round 8, decision 10, 2026-12-12)**: one small bubble may stand in the list where what it is about is: first in the list under this bar, directly under the banner, directly under a note, or directly under an open note's actions. Never two at once; Section 14.
  - **While a run works (Round 8, decision 12, 2026-12-12)**: the banner carries two more lines of secondary text under its first line, the step of the run and the time so far (`Writing note 2 of 3`, `1:10 so far · usually about 2 min`): Section 3.E.
- **Clustering Mechanics**:
  - **Session Timestamp Proximity**: Captures occurring within a contiguous activity window (e.g., 20–45 minute morning walk, meeting, or commute).
  - **Semantic Vector Similarity**: On-device embedding / LLM similarity clustering disjointed fragments on the same topic.
- **Clubbed Note Attributes**:
  - **Sequential Synthesis Identifier**: e.g., `#S-01`, `#S-02` (Synthesis Session #).
  - **Folder Chip & Move-to-Folder Sheet** (in Edit mode): the chip names the note's folder (`[ Work ▾ ]`; `Work › Atlas` for a folder inside another, `Parent › Child`) and opens the `Move to folder` sheet: a search field (`Search folders`, matching folder names and the name of the folder a folder is inside, never descriptions), one row per folder, a folder inside another indented 20 dp under its parent, the note's own folder marked with a check. A folder that matches the search is listed with its folders; a folder listed without its parent is named `Parent › Child`; nothing matching shows `No folder matches`. The merge and move-out target pickers name each note's folder the same way.
  - **AI Style Re-Writer (`[ Style Organised ▾ ]`)**:
    - Among the actions of each opened note in Edit mode, as this is where final structured text is consolidated; the chip carries the name of the note's style.
    - Tapping opens the Style Re-Writer sheet offering the offered styles, `Write again` and `Original words` (see AI Style Re-Writer Preset Options below).
    - **Active Style Checkmark**: The currently active style is marked `Active` with an explicit checkmark (`Icons.check`).
    - **Yellow Re-Processing State**: When a user selects a different style written by the model, that synthesized note is flagged for re-generation and its card color transitions to **Yellow (`stateEnqueuedBg`)** while the local LLM runs inference.
  - **Explicit Synthesis Note Merging (`[ 🔗 Merge ]`)**:
    - Embedded alongside Style and Edit actions on each cluster card.
    - Tapping opens the `NoteMergeModal` listing other synthesized sessions (`#S-01`, `#S-02`, etc.) with sequence labels and content previews.
    - Selecting a target session transfers all origin raw notes into the target cluster, removes the source cluster, and transitions the target cluster to **Yellow (`stateEnqueuedBg` / `isReprocessing = true`)** for consolidated re-synthesis with clean feedback: `"Merged #S-02 into #S-01"`.
  - **Consolidated Synthesis**: A cohesive narrative written by the LLM merging all fragments.
  - **Active Session Horizon & 2D Domain Clustering Architecture**:
    - **2D Routing (`Time Window ∩ Target Folder`)**: Captures within the active session window are strictly segregated by target folder. A Work thought and a Journal thought never merge together into the same cluster.
    - **Sliding Inactivity Window ($Y=45$m)**: The session remains open and receptive to incoming notes until 45 minutes of quiet elapse.
    - **Hard Session Ceiling ($T_{max}=2$ hours)**: Prevents runaway infinite clusters across full-day captures by automatically capping the cluster at 2 hours from its first note.
    - **Delta Synthesis**: Integrating new notes into an active cluster passes the existing summary + delta thoughts (<300 tokens), preventing full-context re-computation.
    - **Delta Action Extraction & Task Immutability**: Appending new notes triggers an additive action extraction pass. Existing completed and pending action items in Isar are immutable and never duplicated or reset.
  - **Footer Metadata**:
    - Creation date and time span formatted as date then times (e.g., `05/11  07:10 AM - 07:45 AM`).
    - The time the note's thoughts span (e.g., `⏱️ 35 min of thoughts`; `⏱️ 35m session` until 2026-12-14).
    - **Raw Notes Count Pill** (e.g. `[ 🧩 3 Raw Notes ▾ ]`): **Clickable and expandable** to inspect included raw notes.
- **Raw Note Ejection / Reorganization**:
  - **Single Note Guard**: If a synthesized cluster has only 1 origin note (`originNotes.length <= 1`), the `[ ⤢ Move Out ]` action is **hidden / disabled**. Ejecting the only note would leave an orphaned cluster.
  - When a cluster has 2 or more origin notes, each origin note displays `[ ⤢ Move Out ]`.
  - Tapping `[ ⤢ Move Out ]` opens the sheet titled `Move thought #01` (`Reassign Raw Note [#01]` until 2026-12-14) with two clean options (free of repetitive debug/instructional filler text):
    1. **Move to another note** (`Move to another clubbed note` until 2026-12-14; under it `Add this thought to a note you already have.`): Opens an interactive target picker (`Choose a note`) listing the other notes (`#N-01`, `#N-02`, etc.) with their numbers and summaries; with none, `No other note to move it to.`
       - *State Transition*: When confirmed, the raw note is detached from the source cluster and appended to the target cluster. Both source and target clubbed notes turn Yellow (`stateEnqueuedBg` / pending re-processing) for LLM re-synthesis.
    2. **Make it its own note** (`Make it an independent note` until 2026-12-14; under it `This thought becomes a new note.`): Detaches the thought into a note of its own.
       - *State Transition*: The source clubbed note turns Yellow (`stateEnqueuedBg`) to trigger re-synthesis, and a new independent synthesized session is created.

### Note Text Forms: Organised Note with To Do Boxes, Journal Entry, Original Words, In Your Own Words & Ticking
The text of a note is light Markdown (`note_markdown.dart`), drawn by `NoteMarkdownView`; the style a note is written in decides its form. The title is the note's first heading: it is shown on the note's row and is **not repeated** inside the opened note.
- **`Organised` (the default style; user decisions 2026-12-07, `PRODUCT_SPEC.md` FR11.35)**: an opened note shows one or two sentences that say what the matter is and where it stands (the opening line), the details as bulleted points, and only when something is still to be done a heading `To do` followed by one **box row** for each thing to do. No other headings. The opening line is the first plain point when it has at least five words; a shorter first point is the first item of a list and stays a point. A single short line that is a task becomes a title and one box. What is done, agreed or only felt is not a task.
- **Box row**: a 16 dp rounded box in the synthesis accent colour, filled with a check when ticked; the text of a ticked row is dimmed and struck through; the row is at least 44 dp high and the whole row is the tap target; a wrapped line starts under the text, not under the box. **Changed 2026-12-12 (Round 8, decision 3)**: the user saw the box midway beside the text of a point of several lines; it belongs at the top, where the point begins. The box now sits level with the first line of its point: it stands in a cell as high as one line of the text as drawn with the phone's text size (so it follows that size), the row is aligned at the top, a one-line point keeps its 44 dp tap height with the box centred and equal space above and below, and the whole row, however many lines, stays the tap target. A tap on a box ticks it and does **not** start text editing (a tap on any other text of the note does).
- **Ticking is the user's own change**: the tick is stored in the note's text (`- [x]` / `- [ ]`), works in Read and Edit mode, and does not mark the note unread, does not flag it for a rewrite and does not make it `Edited by hand`.
- **A tick survives a rewrite** (a style change, `Write again`, new thoughts joined to the note, an edited, deleted or moved thought): a thing to do that was ticked is ticked again in the new text when it is the same thing to do (the same words, or words that overlap enough); a ticked thing that matches nothing in the new text is added with its tick at the end of the `To do` section when new thoughts joined the note, and dropped for every other rewrite. A note edited by hand is never rewritten, so its ticks stay as they are; a note in `Original words` is made from its thoughts and has no `To do` section.
- **`Journal entry`**: a title and paragraphs in the speaker's own voice, keeping feelings and reasons; no points and no boxes. The `Journal` folder defaults to it (FR11.37); a `Journal` folder that was still on `Organised` when the app was updated was switched once and can be set back in Settings.
- **`Original words`**: the thoughts exactly as said or written, in order, under the note's title; made from the thoughts at once, with no model.
- **`In your own words` (user, Round 8, answer r8-01, 2026-12-12; built as TASK-153)**: what a thought becomes when the model could not write it (`PRODUCT_SPEC.md` FR5.5): the text is made exactly like `Original words`, the thoughts as said or written, in order, under the model's own title when its last reply had one (a note with no title line otherwise); it is made from the thoughts at once, with no model, and changes at once when a thought is edited, deleted, moved in or moved out. It is not a choice: no style sheet and no folder's `Default style` sheet lists it. *Who decided what*: the user decided that such a thought is kept as a note in its own words, marked `In your own words`, with `Write again`; **the orchestrator designed, 2026-12-12, and the user has not been asked about**: the line's wording, its size and place, and the rest below; and **when it applies**: the user's answer spoke of "both tries", the code applies it whenever the write turn of a plan of new thoughts gives no valid note and for all the new thoughts of that plan (said to the user in chat, no objection or approval recorded; `PRODUCT_SPEC.md` FR5.5). **The marker**: under the note's text, in Read mode and in Edit mode (not while the text is being edited), 8 dp below it, the notice text at 11 sp, height 1.35, in the secondary colour at 85 %, wrapping to as many lines as it needs (key `own_words_notice_<note id>`; `own_words_screen_test.dart` checks that the notice and `Write again` stay inside the screen and do not overflow at 360 x 640 at text scales 1.0 and 1.3): `In your own words. The model's version did not keep to what you said.`; under it the text button `Write again` (key `own_words_write_again_<note id>`, accent colour, 12 sp semibold, left-aligned, at least 48 x 40 dp). In Edit mode the `Style` chip names the style `In your own words`. **`Write again`** asks for the note in its folder's default style through the same style change as choosing that style (Section 6, style sheet): the card shows `Rewriting…`, a message at the bottom of the screen says `Writing #S-02 again as "Organised"...` (or `Applying style "Original words" to #S-02...` when the folder's default is `Original words`, which needs no model), and when the model's note is valid the note becomes the model's, in that style. When it is not valid the note goes back to `In your own words` exactly as it was and the failure is a message in the status sheet (Section 3.D). With no writing model chosen it says `Choose a writing model first` with `Choose` and changes nothing. The style sheet of such a note has no `Write again` row (this line is its `Write again`). Moving the note to another folder does not rewrite it.

### Visual ASCII Wireframe

```
┌────────────────────────────────────────────────────────┐
│  (pipeline)   [ Capture | Synthesis ]            ( ⚙ ) │ ◄── Shell top row: pipeline chip, tabs, Settings
├────────────────────────────────────────────────────────┤
│  All notes ▾                   [ ⇳ ]  [ Read | Edit ]  │ ◄── Synthesis bar: folder button, open all, mode
│                                                        │
│  ┌──────────────────────────────────────────────────┐  │
│  │ 2 thoughts ready for Synthesis [Synthesize Now]  │  │ ◄── Banner, only while thoughts wait
│  └──────────────────────────────────────────────────┘  │
│  TODAY                                                 │ ◄── Day header
│  ┌──────────────────────────────────────────────────┐  │ ◄── Opened note, Read mode (accent dot = unread; card colour by state)
│  │ [#S-02] Renew the passport        07:10 AM  ●  ⌄ │  │ ◄── Number, whole title, time, unread dot, chevron
│  │ Work › Atlas                                     │  │ ◄── Folder label: bold, only when the list mixes folders
│  │                                                  │  │ ◄── A 6 dp gap under the row (`NoteRow.bodyTopGap`)
│  │ The passport must be renewed before the trip;    │  │ ◄── Opening line (the title is on the row, not repeated)
│  │ the form takes three weeks.                      │  │
│  │ • The trip is on the 14th.                       │  │ ◄── Points
│  │ • The photos are done.                           │  │
│  │ To do                                            │  │ ◄── Heading, only when something is still to be done
│  │ [ ] Renew the passport before the trip           │  │ ◄── Box row: tap to tick
│  │ [✓] Book the photo appointment (struck through)  │  │ ◄── Ticked: filled box, dimmed, struck through
│  │                                                  │  │
│  │ From 2 thoughts ⌄   05/11  07:10 AM   ⧉ Copy     │  │ ◄── Origin link, time span, Copy
│  └──────────────────────────────────────────────────┘  │
│  ┌──────────────────────────────────────────────────┐  │ ◄── Closed note
│  │ [#S-01] Prepare the quarterly review 04:15 PM  › │  │
│  │ Work                                             │  │
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  (✎)  (  🔍 Search                            )  (🎤)  │ ◄── Bottom row of three glass bubbles
└────────────────────────────────────────────────────────┘
```

**The folder under a note's title and the gap under it (the user's requests of 2026-12-13, about 09:40, points 4 and 5, with the figures chosen by the orchestrator; `lib/features/synthesis/presentation/note_row.dart`)**: the user wrote "The folder name in the synthesis individual notes section needs to be marked as bold. it's feeling a bit difficult to spot it and the mind ends up ignoring that piece of information which is crucial." The folder line under a row's title (shown when the list mixes folders; `Parent › Child` for a folder inside another) is now **bold** (`FontWeight.w700`), 11 sp, in `AppColors.textSecondary` at full strength; until then it was regular weight at 80 % opacity. The user asked for bold; the full strength is the orchestrator's choice. The user also asked: "also increase the spacing a little bit in the actual synthesis note section between the folder name and the actual start of the note." The body of an open note now starts `NoteRow.bodyTopGap`, 6 dp, below the row (title and folder); the gap was 0. The user asked for "a little bit" more; the 6 dp is the orchestrator's figure. *Seen on the Android 16 emulator on 2026-12-13 (a debug build of the tree that was committed as `71e22ff` a minute later): the bold folder name in Read and in Edit mode and the gap under it in Read mode. Not seen on the user's phone.*

Edit mode adds the actions above the opened note (`NoteActionRow`):

```
┌────────────────────────────────────────────────────────┐
│  Edit mode: the actions above the opened note          │
│  [ Work › Atlas ▾ ] [ Style Organised ▾ ] [ Edit text ]│ ◄── Folder chip, style chip, edit in place
│  [ Merge ] [ Delete ]  ⧉                               │ ◄── Merge needs another note; Copy at the end
└────────────────────────────────────────────────────────┘
```

**One colour for every action of the row (the user's message of 2026-12-13, about 16:30, point 5)**: the user wrote "all the options in the edit section are grey except 'Merge' option. It feels like those options are not available. mark them also as yellow same as 'Merge option'." Every chip of the row (folder, style, `Edit text`, `Merge`, `Delete`) and the copy icon is drawn in `AppColors.accentAction`, the colour `Merge` always had (`NoteActionRow.actionColor`): label and icon in it, the fill at 12 % of it, the line at 24 %; the dimmer word `Style` before the style's name at 70 %. Until then the folder chip, the style chip, `Edit text` and the copy icon were in the secondary text colour and `Delete` in the tertiary one. That `Delete` and the copy icon are included is the orchestrator's reading of "all the options"; the user was told. `Delete` still asks before it deletes. The rule of 2026-11-27 "no violet in the restyle selection" holds: the palette has had one accent since Round 6 (decision 5), and no violet. *Not yet seen on any device when this was written.*

The origin link `From N thoughts` reveals the thoughts the note was written from (`RawThoughtsList`):

```
┌────────────────────────────────────────────────────────┐
│  From 2 thoughts ⌃                    05/11  07:10 AM  │ ◄── The origin link, open
│  THOUGHTS (2)                                          │
│  ┌──────────────────────────────────────────────────┐  │
│  │ [#01] 07:10 AM                [ Move Out ]  ›    │  │ ◄── Number, time, text; Move Out only in Edit mode and only
│  │       Idea about splitting raw & processed       │  │ ◄── when the note has more than one thought; the arrow opens
│  └──────────────────────────────────────────────────┘  │ ◄── the thought in Capture
│  ┌──────────────────────────────────────────────────┐  │
│  │ [#02] 07:21 AM                [ Move Out ]  ›    │  │
│  │       Need local embeddings for walk notes       │  │
│  └──────────────────────────────────────────────────┘  │
└────────────────────────────────────────────────────────┘
```

### Folder Panel Wireframe (Two Folder Levels, Totals on a Parent)
The folder button of the Synthesis bar opens this panel from the left (about 80 % of the width, at most 320 dp, with a scrim behind that closes it when tapped; there is no drag to open it, because horizontal swipes switch the tab). The footer is lifted so the floating row of bubbles never covers it.

```
┌────────────────────────────────────────────┐
│  [ All ]  [ Unread ]  [ Read ]             │ ◄── Triage chips; the chosen one has the accent fill
├────────────────────────────────────────────┤
│  ▤  All notes                      [3]  12 │ ◄── Unread badge, then the total count
│  ▢  Work                           [2]   8 │ ◄── Parent: totals include the folders inside it
│       ▢  Atlas                     [1]   4 │ ◄── Child: 28 dp further right, its icon under the name above
│       ▢  Billing                         3 │ ◄── No unread notes: no badge
│  ▢  Personal                       [1]   2 │
│  ▢  Journal                              1 │
│  ▢  Uncategorized                        1 │ ◄── Always last
├────────────────────────────────────────────┤
│  ⚙ Manage folders                   [ + ]  │ ◄── `+` opens the editor for a new folder
└────────────────────────────────────────────┘
```
- A row is 48 dp high at least: icon, name on one line, the unread badge, the count. The chosen folder (or `All notes`) has a 12 % accent fill and a bold name.
- A folder inside another is listed directly under its parent and starts 28 dp further right, so its icon stands under the parent's name. There is no collapse control.
- A folder that holds folders shows totals (its own notes and those of its folders); selecting it lists its own notes and those of its folders, and each row of that list names its folder (`Work › Atlas`). `All notes` lists the notes of every folder, and its rows name their folders too.
- A folder removed since that still holds notes is listed after the others.

### Synthesis Note Merge Modal Wireframe
When tapping `[ 🔗 Merge ]` on any synthesis session card:

```
┌────────────────────────────────────────────────────────┐
│               ••••  DRAG INDICATOR                     │
│                                                        │
│  🔗 Merge note #N-02                              ✕    │
│  Move every thought of #N-02 into another note. Its    │
│  text is added underneath that note's text; nothing    │
│  is rewritten.                                         │
│  ┌──────────────────────────────────────────────────┐  │
│  │ 🔍 Search notes                                  │  │
│  └──────────────────────────────────────────────────┘  │
│  ┌──────────────────────────────────────────────────┐  │
│  │ [#N-01]  Work • 1 thought                      › │  │ ◄── A note to merge into (a tap chooses it);
│  │          Prepare quarterly deliverables before…  │  │     one of another day reads `#N-01 · 13/12`
│  └──────────────────────────────────────────────────┘  │
└────────────────────────────────────────────────────────┘
```

Each candidate note names its folder: `Work › Atlas` for a folder inside another (`Parent › Child`). With no other note the sheet says `No other note to merge into.`; a search that finds none says `No note matches`. *(Redrawn on 2026-12-14 from the sheet as built and seen in the sandbox on the emulator; until then this wireframe showed the first design's words, `Select target session to consolidate raw notes into:`, `1 raw note`, `[ Select to Merge ➔ ]`.)*

### Raw Note Ejection Modal Wireframe
When tapping `[ ⤢ Move Out ]` on an origin note inside the expanded drawer:

```
┌────────────────────────────────────────────────────────┐
│               ••••  DRAG INDICATOR                     │
│                                                        │
│  Move thought #02                                      │
│  "Need local embeddings for walk notes"                │
│                                                        │
│  ┌──────────────────────────────────────────────────┐  │
│  │ 📂 Move to another note                          │  │ ◄── Option 1: opens the list `Choose a note`
│  │    Add this thought to a note you already have.  │  │     (`#N-01` Work …, `#N-03` Journal …); with
│  └──────────────────────────────────────────────────┘  │     none: `No other note to move it to.`
│  ┌──────────────────────────────────────────────────┐  │
│  │ 📄 Make it its own note                          │  │ ◄── Option 2
│  │    This thought becomes a new note.              │  │
│  └──────────────────────────────────────────────────┘  │
└────────────────────────────────────────────────────────┘
```

*(The words are those of 2026-12-14, TASK-163; the layout of the two options is as it was. Until then: `Move to Another Clubbed Note`, `Choose target clubbed note:`, `Make It An Independent Note`, `Detach and generate a separate synthesized note`. This sheet was not looked at on a device after the rewording; its texts are asserted by tests.)*

Each candidate note names its folder: `Work › Atlas` for a folder inside another (`Parent › Child`).

### AI Style Re-Writer Preset Options
When the user taps the style chip (`[ Style Organised ▾ ]`) among a note's Edit-mode actions, a bottom sheet titled `Change style` (`AI Style Re-Writer` until 2026-12-14; with the note's number, and under the title `Choose how this note is written:`) lists the rows below. The note's current style is marked `Active` and a check (`Icons.check`). Choosing a row closes the sheet. Choosing a style written by the model turns the card Yellow (`stateEnqueuedBg` / pending re-processing) while the model works; `Original words` needs no model. **Round 8 (2026-12-12, decision 5)**: a style chosen while no writing model is chosen applies nothing and says `Choose a writing model first` with `Choose` (4 seconds, opening the model setup); a rewrite that ends with the note unchanged keeps its short message at the bottom of the screen and also leaves a message in the status sheet with a red dot on the chip (Section 3.D).

```
┌────────────────────────────────────────────────────────┐
│               ••••  DRAG INDICATOR                     │
│  ✎ Change style                                [#N-02] │ ◄── Title and the note number
│  Select an on-device prompt preset to rewrite this     │
│  synthesized note:                                     │
│  ┌──────────────────────────────────────────────────┐  │
│  │ ↻ Write again                                    │  │ ◄── First; notes written by the model only
│  │  From this note's thoughts, in the current style │  │
│  │   (Organised).                                   │  │
│  └──────────────────────────────────────────────────┘  │
│  ┌──────────────────────────────────────────────────┐  │ ◄── The style in use: Active + outline
│  │ ▤ Organised  [Active]                          ✓ │  │
│  │ A title, an opening line, points and a checklist │  │
│  │ of what is still to do, with every detail kept.  │  │
│  └──────────────────────────────────────────────────┘  │
│  ┌──────────────────────────────────────────────────┐  │
│  │ ☘ Journal entry                                  │  │
│  │   A title and paragraphs in your own voice,      │  │
│  │   keeping feelings and reasons.                  │  │
│  └──────────────────────────────────────────────────┘  │
│  ┌──────────────────────────────────────────────────┐  │ ◄── Last; made from the thoughts with no model
│  │ ❝ Original words                                 │  │
│  │ Your thoughts exactly as you said or wrote them, │  │
│  │   in order. Nothing is rewritten.                │  │
│  └──────────────────────────────────────────────────┘  │
└────────────────────────────────────────────────────────┘
```

| Row | Icon | Shown | What the row says it writes |
| :--- | :--- | :--- | :--- |
| **Write again** | `Icons.refresh` | First; only for a note the model wrote (not for a note edited by hand, in `Original words` or, since 2026-12-12, in `In your own words`, whose own `Write again` is under its text, Section 6 Note Text Forms). Never marked active. | *From this note's thoughts, in the current style (Organised).* Writes the note again in the style it already has. |
| **Organised** | `Icons.view_agenda_outlined` | Always | *A title, an opening line, points and a checklist of what is still to do, with every detail kept.* |
| **Journal entry** | `Icons.spa` | Always | *A title and paragraphs in your own voice, keeping feelings and reasons.* |
| *the note's own style* | that style's icon | Only when the note is on a hidden style (table below); marked `Active` | that style's description |
| **Original words** | `Icons.format_quote` | Last, always | *Your thoughts exactly as you said or wrote them, in order. Nothing is rewritten.* |

**Hidden styles (user decisions 2026-12-07 and 2026-12-09; `PRODUCT_SPEC.md` FR11.39)**: a style is offered only when it has been verified. These five are valid styles of existing notes and folders, which keep them and keep working, but no picker offers them:

| Hidden style | Hidden since | Description |
| :--- | :--- | :--- |
| **Short summary** | 2026-12-07 | A title and one to three sentences with the core of what you said. |
| **Key points** | 2026-12-07 | A title and one flat list of bullet points, with every detail kept. |
| **Professional** | 2026-12-07 | The organised note in polished, neutral business wording. |
| **Casual note** | 2026-12-07 | A friendly, natural note, as you would write it to yourself. |
| **Actionable next steps** | 2026-12-09 | A checklist of the things to do, each starting with a verb. |

A folder's `Default style` sheet (Section 10) lists the same rows without `Write again`: the offered styles, the folder's own style as an extra when it is a hidden one, and `Original words` last, the chosen row marked with a check. The `Journal` folder defaults to `Journal entry`; every other starter folder to `Organised`.

### Component Contract & Sandbox
- **Sandbox**: the production `SynthesisScreen` in the preview entry `The app (Capture, Synthesis, Settings)` (`previews/preview_entries.dart`), on the mock notes and two-level folders of `previews/synthesis_preview_data.dart`; no hand-made copy exists (`previews/screens/synthesis_screen_preview.dart` was deleted 2026-12-08).
- **Production Target**: `lib/features/synthesis/presentation/synthesis_screen.dart`
- **Naming**: the names below are the contract's vocabulary; the production widget is `SynthesisView` (`lib/features/synthesis/presentation/synthesis_view.dart`), whose parameters are `folder`, `folderNames`, `folderParents`, `triage`, `onSelectFolder`, `onSelectAllNotes`, `onTriageChanged`, `onFolderChanged`, `onStyle`, `onTaskToggled`, `onWriteAgain` (the `Write again` of `In your own words`, since 2026-12-12), `hint` and `hintBubble` (the one hint due and its bubble, Section 14, since 2026-12-12) and so on.
- **Key Parameters**:
  - `String? activeFolderFilter`: The selected folder's name; `null` is `All notes`. A folder that holds folders lists the notes of its folders too. `SynthesisTriage triage`: `all`, `unread`, `read`.
  - `List<String> availableFolders` and `Map<String, String> folderParents`: The user's folders in list order (a folder inside another directly after its parent) and each folder that is inside another with its parent's name (two levels, at most 24 folders; the starter list is `Work`, `Personal`, `Journal`, `Uncategorized`).
  - `List<SynthesisClusterItem> clusters`:
    - `String clusterId`: Unique cluster ID.
    - `String clusterSequenceNumber`: e.g. `#S-01`, `#S-02`.
    - `String folder`: The name of the folder the note is filed under (names are unique across both levels; a folder inside another is shown as `Parent › Child`).
    - `String appliedStyleId`: Currently selected style ID (default: `'organised'`; `'journal'`, `'original'` for Original words, `'own_words'` for `In your own words` (never a choice; since 2026-12-12), `'manual'` for a note edited by hand, and the hidden `'concise'`, `'bullets'`, `'professional'`, `'actionable'`, `'casual'`).
    - `bool isReprocessing`: Toggles Yellow pending state accent when style is changed or cluster is modified.
    - `String synthesizedContent`: Unified synthesis text.
    - `DateTime sessionStart`, `DateTime sessionEnd`: Session boundary timestamps.
    - `Duration sessionDuration`: Elapsed session length.
    - `List<RawNoteItem> originNotes`: Complete list of origin raw notes.
    - `bool isExpanded`: Controls expansion of included raw notes drawer.
  - Callbacks:
    - `onSelectFolderFilter(folder)`: Selects a folder in the folder panel (a folder that holds folders lists its folders' notes too); `onSelectAllNotes` and `onTriageChanged(triage)` select `All notes` and the triage chip.
    - `onReassignFolder(clusterId, newFolder)`: Updates the folder via the `Move to folder` sheet; a folder inside another is named `Parent › Child`.
    - `onApplyStyleRewrite(clusterId, presetId)`: Opens the style sheet (`Write again`, the offered styles, `Original words`); a chosen style regenerates the cluster text and sets `isReprocessing = true` (`Original words` needs no model).
    - `onToggleExpand(clusterId)`: Expands/collapses included raw notes list.
    - `onPlayRawAudio(rawNoteId)`: Plays individual audio snippet.
    - `onMoveRawNoteToCluster(rawNoteId, targetClusterId)`: Transfers raw note to another session.
    - `onMakeRawNoteIndependent(rawNoteId)`: Promotes raw note to a standalone synthesized note.
    - `onEditSynthesis(clusterId, newText)`: Manual edit of the consolidated summary.
    - `onToggleTask(clusterId, taskIndex, checked)`: Ticks or unticks a box of the `To do` section; the user's own change, stored in the note's text, not an edit and not a reason to rewrite.

---

## 7. Screen 3: Insights — Higher-Order Cognitive Dashboards

### Screen Overview
The macro-intelligence hub of Eudae. Organizes synthesized thoughts across time, emotional valence, topic density, and recurrent behavioral patterns.
- **View Selector (Segmented Chips)**:
  1. **Thematic Synthesis**: Clustered cards grouped by overarching projects or life domains.
  2. **Emotional Climate Heatmap**: Weekly/Monthly emotional valence curve (-1.0 to +1.0) and cognitive energy derived locally from reflective thoughts.
  3. **Topic & Work Heatmap**: Visual density matrix displaying cognitive load and time invested across work vs. personal topics.
  4. **Recurrent Patterns & Habits**: Surfaces recurring blockers, recurring chores, and repetitive thought loops detected by LLM over time.

### Visual ASCII Wireframe

```
┌────────────────────────────────────────────────────────┐
│  Eudae                                      [ ⚙ ]  │
├────────────────────────────────────────────────────────┤
│  ┌──────────────────────────────────────────────────┐  │
│  │   Capture (4)  Synthesis  [ Insights ]   Action  │  │ ◄── Stage Switcher (Insights Active)
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  VIEW SELECTOR                                         │
│  ┌──────────────┐ ┌──────────────┐ ┌────────────────┐  │
│  │ • Emotion Map│ │ Topic Density│ │ Recurrent Loop │  │ ◄── Sub-View Switcher
│  └──────────────┘ └──────────────┘ └────────────────┘  │
│                                                        │
│  WEEKLY EMOTIONAL VALENCE & CLIMATE                    │
│  Dominant State: Focused & Constructive (+0.6 Valence) │
│                                                        │
│  Mon   Tue   Wed   Thu   Fri   Sat   Sun               │
│  [🟢]  [🟢]  [🟡]  [🟢]  [🟣]  [🟢]  [🟢]              │ ◄── Daily Valence Chips:
│  +0.7  +0.5   0.0  +0.8  -0.4  +0.6  +0.9              │     🟢 Constructive / Flow
│                                                        │     🟡 Pondering / Neutral
│  COGNITIVE ENERGY BREAKDOWN                            │     🟣 Depleted / Blocked
│  ┌──────────────────────────────────────────────────┐  │
│  │ 💡 58% Creative Architecture (High Energy)       │  │
│  │ 💼 28% Logistics & Work Coordination             │  │
│  │ 🌿 14% Rest & Somatic Reflection                 │  │
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  RECURRENT THOUGHT PATTERNS DETECTED                   │
│  ┌──────────────────────────────────────────────────┐  │
│  │ 🔁 "Memory optimization on low-end Android"      │  │ ◄── Cross-session recurrent pattern
│  │    Mentioned 4 times across 3 different sessions │  │
│  │    [ View Linked Notes (4) ➔ ]                   │  │
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  [ 🧘 2-Minute Coherence Breath (Haptic Reset) ]       │ ◄── Somatic Reset Button
└────────────────────────────────────────────────────────┘
```

### Component Contract & Sandbox
- **Sandbox File** (design mock, the screen is not built): [`previews/screens/insights_screen_preview.dart`](file:///Users/harshmavani/Documents/Eudemonia/previews/screens/insights_screen_preview.dart), the `Insights` tab of [`previews/design_mocks_page.dart`](file:///Users/harshmavani/Documents/Eudemonia/previews/design_mocks_page.dart), on `previews/mock_data.dart`; shown under the gallery entry `Design mocks (not built)`.
- **Production Target**: `lib/features/insights/presentation/insights_screen.dart`
- **Key Parameters**:
  - `String activeSubView`: `emotionMap`, `topicDensity`, `recurrentLoops`.
  - `List<DayValence> weeklyValence`: Daily average valence scores (-1.0 to +1.0) and dominant cognitive states.
  - `Map<String, double> topicDistribution`: Percentage distribution across life/work domains.
  - `List<RecurrentPatternItem> recurrentPatterns`: Recurring themes, frequency counts, and linked note IDs.
  - Callbacks: `onSelectSubView(view)`, `onSelectDay(day)`, `onStartCoherenceBreath()`, `onInspectPattern(patternId)`.

---

## 8. Screen 4: Action — Commitments Engine & Calendar Time-Blocking

### Screen Overview
Converts passive voice reflections into intentional momentum. Surfaces actionable commitments extracted automatically by the on-device LLM from synthesized notes.
- **Core Capabilities**:
  1. **Commitments Todo List**: Checkbox list of commitments categorized by urgency (High, Normal, Low) with explicit time anchors and source note links.
  2. **Calendar Time-Block Preview**: Visual timeline showing suggested schedule blocks to execute captured tasks.
  3. **Calendar Synchronization**:
     - System Calendar / Google Calendar integration setup is configured in **Settings**.
     - Action Screen displays current sync status (e.g. `Synced with Google Calendar (work@gmail.com)` or `Local Only`).
     - Includes a 1-tap `[ 📅 Push to Calendar ]` action to export time blocks directly to the device calendar.

### Visual ASCII Wireframe

```
┌────────────────────────────────────────────────────────┐
│  Eudae                    [ 📅 Synced ]     [ ⚙ ]  │
├────────────────────────────────────────────────────────┤
│  ┌──────────────────────────────────────────────────┐  │
│  │   Capture (4)  Synthesis   Insights   [ Action ] │  │ ◄── Stage Switcher (Action Active)
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  CALENDAR INTEGRATION STATUS                           │
│  ┌──────────────────────────────────────────────────┐  │
│  │ 📅 Device Calendar: Connected (Personal)         │  │ ◄── Calendar Sync Status Card
│  │    Next sync: Auto on task completion [Settings] │  │     (Configured in Settings)
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  ACTION COMMITMENTS (3 PENDING)                        │
│  ┌──────────────────────────────────────────────────┐  │
│  │ [ ] Verify accessibility debouncer on locked phone│  │ ◄── Extracted Action Item
│  │     📅 05/11  02:00 PM  •  ⚡ High Urgency        │  │     Date/Time anchor & urgency
│  │     Source: Synthesis [#S-02] App Ideas          │  │     Direct link to origin session
│  │     [ 📅 Schedule Time Block ]                   │  │
│  └──────────────────────────────────────────────────┘  │
│  ┌──────────────────────────────────────────────────┐  │
│  │ [ ] Buy replacement guitar strings (.010 gauge)  │  │
│  │     📅 06/11  10:00 AM  •  Normal Urgency        │  │
│  │     Source: Synthesis [#S-01] Music Session      │  │
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  SCHEDULE TIME-BLOCKS (TODAY)                          │
│  ┌──────────────────────────────────────────────────┐  │
│  │ 14:00 - 15:00  [ App Ideas: Accessibility Test ] │  │ ◄── Proposed Time Block
│  │ [ Push 1 Block to Calendar ➔ ]                   │  │
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  COMPLETED TODAY (1)                                   │
│  ┌──────────────────────────────────────────────────┐  │
│  │ [✓] Review PR for background keep-alive service   │  │ ◄── Strikethrough Completed Item
│  │     Finished at 05/11  08:30 AM                  │  │
│  └──────────────────────────────────────────────────┘  │
└────────────────────────────────────────────────────────┘
```

### Component Contract & Sandbox
- **Sandbox File** (design mock, the screen is not built): [`previews/screens/action_screen_preview.dart`](file:///Users/harshmavani/Documents/Eudemonia/previews/screens/action_screen_preview.dart), the `Action` tab of [`previews/design_mocks_page.dart`](file:///Users/harshmavani/Documents/Eudemonia/previews/design_mocks_page.dart), on `previews/mock_data.dart`; shown under the gallery entry `Design mocks (not built)`.
- **Production Target**: `lib/features/action/presentation/action_screen.dart`
- **Key Parameters**:
  - `List<ActionItem> pendingActions`: List of extracted commitments with description, time anchor, urgency level, and origin cluster ID.
  - `List<ActionItem> completedActions`: List of completed tasks with completion timestamps.
  - `List<TimeBlockItem> suggestedTimeBlocks`: Generated calendar blocks with start/end times.
  - `bool isCalendarSyncEnabled`: True if calendar provider is connected in Settings.
  - `String connectedCalendarAccount`: e.g. "Google Calendar (work@gmail.com)".
  - Callbacks:
    - `onToggleAction(actionId)`: Checks/unchecks action item.
    - `onEditAction(actionId, newDesc)`: Edits description or urgency.
    - `onScheduleBlock(actionId, timeSlot)`: Creates a time-block.
    - `onExportBlocksToCalendar()`: Pushes blocks to native device calendar via Android Intent/API.
    - `onOpenCalendarSettings()`: Jumps to Calendar configuration section in Settings.

---

## 9. Screen 5: Instant Audio Capture HUD & Waveform Sheet

### Screen Overview
Triggered instantaneously (<5ms) upon dual-volume button hardware press or lock screen capture action. Displays a dark translucent glassmorphic HUD with a pulsating emerald recording indicator, elapsed duration timer, and dynamic soundwave visualizer. Dismisses immediately on button release, enqueuing audio into the background worker.

### Visual ASCII Wireframe

```
┌────────────────────────────────────────────────────────┐
│                                                        │
│                    [ (Backdrop Blur) ]                 │
│                                                        │
│    ┌──────────────────────────────────────────────┐    │
│    │               ••••  DRAG BAR                 │    │ ◄── Subtle drag handle
│    │                                              │    │
│    │                  (( 🎙️ ))                    │    │ ◄── Emerald Pulsating Glow Ring
│    │                                              │    │
│    │                  00:04.2                     │    │ ◄── Monospace Audio Timer
│    │                                              │    │
│    │        ▂ ▃ ▅ ▇ █ ▇ ▅ ▃ ▂ ▃ ▅ ▇ ▅ ▃           │    │ ◄── Animated Soundwave Visualizer
│    │                                              │    │
│    │     [ ⚡ Haptic Confirmed • <5ms Capture ]    │    │ ◄── Zero-Latency Confirmation Badge
│    │                                              │    │
│    │         Release buttons to save thought      │    │ ◄── Contextual Micro-Copy
│    └──────────────────────────────────────────────┘    │
└────────────────────────────────────────────────────────┘
```

### Component Contract & Sandbox
- **Sandbox**: none. No preview of this screen exists (a file `previews/screens/capture_hud_preview.dart` was named here and never existed) and no widget of `lib/` is this HUD today: the volume-button trigger is parked until after the first public release (`PRODUCT_SPEC.md` Section 5 R1), and a recording in the app is shown by the bottom row's bubbles (Section 3.C, Round 5) and in the notification (Section 12).
- **Key Parameters**:
  - `Duration elapsedDuration`: Current recording time (formatted as `mm:ss.S`).
  - `List<double> soundwaveAmplitudes`: Normalized audio amplitude levels (0.0 to 1.0).
  - `bool isLocked`: Indicates whether capture occurred from device lock screen.
  - Callbacks: `onCancel`, `onStopAndSave`.

---

## 10. Screen 6: Settings (Folders, Automatic Synthesis, Notes, On-Device Models, Capture, Phone Memory & Temperature, Permissions, Backup; Calendar Sync & the Log Viewer Parked)

### Screen Overview
Controls, in the order the production `SettingsScreen` shows them (FR17, `IMPLEMENTATION.md` 1.K): the folders Synthesis files notes under, when automatic synthesis starts, whether notes are shown opened, the speech and writing models, capture (the home-screen widget, the Quick Settings tile, keeping capture ready in the background, how long original recordings are kept), the collapsed phone memory and temperature readings, the collapsed microphone and notification permissions, the Google backup switch, and five small links (introduction, tips, send feedback, privacy policy, open-source licences; `Send feedback` since 2026-12-12, Round 8, decision 15, and `Tips` since 2026-12-12, Round 8, decision 10; the first version of this sentence said four). The earlier overview also named the hardware button listener status, calendar synchronization setup and real-time rotating diagnostic logs; they are not in the first public release (see `Parked, not in the first public release` below the wireframe).

### Visual ASCII Wireframe

```
┌────────────────────────────────────────────────────────┐
│  [ ← ]  Settings                                       │ ◄── App bar: the back arrow and the title `Settings`
├────────────────────────────────────────────────────────┤
│  FOLDERS                                               │ ◄── Section header; the first section of Settings
│  ┌──────────────────────────────────────────────────┐  │
│  │ Synthesis files each note in one of these        │  │ ◄── Intro line
│  │ folders. The description tells it what belongs   │  │
│  │ there.                                           │  │
│  │ ──────────────────────────────────────────────── │  │
│  │ Work                                           ✎ │  │ ◄── Top-level folder: name, description (2 lines at most)
│  │ the speaker's job, business, trade or studies,   │  │
│  │ whatever it is: customers and clients, ...       │  │
│  │   ────────────────────────────────────────────── │  │ ◄── A folder inside another: row and divider indented 20 dp
│  │   Atlas                                        ✎ │  │
│  │   the Atlas app; its sprints, bugs, ...          │  │
│  │   Style: Original words                          │  │ ◄── Only when the default style is not Organised
│  │ ──────────────────────────────────────────────── │  │
│  │ Journal                                        ✎ │  │
│  │ how the speaker feels: mood, worries, anger or   │  │
│  │ joy about a day or a person, sleep and ...       │  │
│  │ Style: Journal entry                             │  │
│  │ ──────────────────────────────────────────────── │  │
│  │ Uncategorized                                  ⚿ │  │ ◄── Always last; only its default style can be chosen
│  │ ──────────────────────────────────────────────── │  │
│  │ + Add folder                                     │  │ ◄── Disabled at 24 folders, with the hint below it
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  AUTOMATIC SYNTHESIS                                   │ ◄── When Synthesis starts by itself, and the button to start it now
│  ┌──────────────────────────────────────────────────┐  │
│  │ Synthesis turns waiting thoughts into notes by   │  │ ◄── Intro line
│  │ itself. Choose when it starts.                   │  │
│  │ Start after this many thoughts     [ 3 notes ▾ ] │  │ ◄── Accumulation threshold: 1, 2, 3, 5, 8 or 10 notes
│  │ Synthesis starts once this many thoughts are     │  │
│  │ waiting.                                         │  │
│  │ ──────────────────────────────────────────────── │  │
│  │ Or after a quiet period            [ 15 mins ▾ ] │  │ ◄── Quiet period: 5, 10, 15, 30, 45 or 60 mins
│  │ Synthesis also starts when no new thought has    │  │
│  │ arrived for this long.                           │  │
│  │ ──────────────────────────────────────────────── │  │
│  │ ┌──────────────────────────────────────────────┐ │  │ ◄── Buffer status and the manual override
│  │ │ 2 thoughts ready for                         │ │  │ ◄── `No thoughts waiting` when none are
│  │ │ Synthesis                 [ Synthesize Now ] │ │  │ ◄── Disabled while none wait or a run goes; then `Synthesizing…`
│  │ │ Starts by itself when the settings above     │ │  │
│  │ │ are met                                      │ │  │
│  │ └──────────────────────────────────────────────┘ │  │
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  NOTES                                                 │ ◄── How the Synthesis list shows notes
│  ┌──────────────────────────────────────────────────┐  │
│  │ Show notes opened                        [ ○── ] │  │ ◄── Switch, off by default
│  │ Off: a list of titles that open when tapped. On: │  │
│  │ every note is shown in full.                     │  │
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  ON-DEVICE MODELS                                      │ ◄── Each row opens the models screen (Section 13)
│  ┌──────────────────────────────────────────────────┐  │
│  │ Speech model · Parakeet v2 (English)           › │  │
│  │ ──────────────────────────────────────────────── │  │
│  │ Writing model · Qwen3 4B                       › │  │ ◄── `Not chosen` when no writing model is chosen
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  CAPTURE                                               │ ◄── Ways to start a capture without opening the app
│  ┌──────────────────────────────────────────────────┐  │
│  │ ▦ Add a widget to the home screen                │  │ ◄── Opens the widget chooser: Record, Write or both
│  │   Record, Write, or both together.               │  │
│  │ ──────────────────────────────────────────────── │  │
│  │ ▦ Add Record tile to Quick Settings              │  │
│  │   One swipe and one tap records a thought, also  │  │
│  │   on the lock screen.                            │  │
│  │ ──────────────────────────────────────────────── │  │
│  │ ☁ Keep capture ready in the background   [ ──● ] │  │ ◄── Replaces `Keep Alive Foreground Service`; on by default
│  │   Instant capture from your notifications and    │  │
│  │   lock screen. Your notes are finished in the    │  │ ◄── One text per state: on, off, Android hiding the notification
│  │   background while Eudae stays in your recent    │  │
│  │   apps. ...                                      │  │
│  │ ──────────────────────────────────────────────── │  │
│  │ ⌫ Keep original recordings                     › │  │ ◄── Chooser: Always, 90 days, 30 days, 7 days
│  │   Always                                         │  │
│  │ A recording takes about 1.9 MB per minute. Only  │  │
│  │ the audio is removed; the text and your notes    │  │
│  │ always stay.                                     │  │
│  │ Recordings on this phone: 12 MB in 18 recordings │  │ ◄── When the size is known
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  ┌──────────────────────────────────────────────────┐  │
│  │ PHONE MEMORY AND TEMPERATURE                   ▾ │  │ ◄── Collapsed until tapped; readings are taken only while it is open
│  └──────────────────────────────────────────────────┘  │
│  ┌──────────────────────────────────────────────────┐  │
│  │ PERMISSIONS               [ Needs attention ]  ▾ │  │ ◄── Collapsed until tapped; the badge shows only while a permission is missing
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  BACKUP                                                │ ◄── Google backup is the user's choice (FR17.4)
│  ┌──────────────────────────────────────────────────┐  │
│  │ Google backup                            [ ○── ] │  │ ◄── Switch, off by default
│  │ Off. Your notes are not included in this phone's │  │
│  │ Google backup. Copying this phone directly to a  │  │
│  │ new phone still brings them along.               │  │ ◄── A different line when on
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│                   Show introduction                    │ ◄── Small links: replays the introduction (FR18.2)
│                          Tips                          │ ◄── Opens the list of the one-time hints; a tap on one shows it in its place (FR17.7, FR21.4, FR21.7; Round 8; the tour since 2026-12-13)
│                     Send feedback                      │ ◄── Opens a mail draft to hello@hashilabs.org (FR17.6; Round 8)
│                     Privacy policy                     │ ◄── Opens the privacy policy in the browser (FR17.5)
│                 Open-source licences                   │ ◄── Models and libraries (FR17.3)
└────────────────────────────────────────────────────────┘
```

The two collapsed sections, opened (a tap on the header; another tap closes them):

```
┌────────────────────────────────────────────────────────┐
│  ┌──────────────────────────────────────────────────┐  │
│  │ PHONE MEMORY AND TEMPERATURE                   ▴ │  │ ◄── Opened: its readings refresh every 5 s while it stays open
│  │ ──────────────────────────────────────────────── │  │
│  │ Thermal Headroom               [ 84% (Nominal) ] │  │ ◄── Live OS reading; `Unavailable on this device` when there is none
│  │ ──────────────────────────────────────────────── │  │
│  │ App Memory In Use                         412 MB │  │ ◄── Green with no model loaded, amber while one is
│  │ AI models unloaded                               │  │ ◄── Or: Speech model loading / loaded, Writing model loading / loaded
│  │ Device: 2.10 GB free of 7.60 GB                  │  │ ◄── Adds `low memory` when Android reports it
│  │ ┌──────────────────────────────────────────────┐ │  │
│  │ │            Free model memory now             │ │  │ ◄── Frees the AI models; a snackbar says what came of it
│  │ └──────────────────────────────────────────────┘ │  │
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  ┌──────────────────────────────────────────────────┐  │
│  │ PERMISSIONS                                    ▴ │  │ ◄── Opened: with a permission missing the header also carries `Needs attention`
│  │ ──────────────────────────────────────────────── │  │
│  │ ✓ Microphone                         [ Enabled ] │  │ ◄── When missing: `Disabled`, `Needed to capture thoughts. Tap to allow.`
│  │   Thoughts are recorded on this device.          │  │
│  │ ──────────────────────────────────────────────── │  │
│  │ ✓ Notifications (lock-screen Record  [ Enabled ] │  │ ◄── Blocked in Android's settings: that page opens on a tap
│  │   button)                                        │  │
│  │   Start a capture from the lock screen.          │  │
│  └──────────────────────────────────────────────────┘  │
└────────────────────────────────────────────────────────┘
```

**The three texts of `Keep capture ready in the background`** (`lib/features/settings/presentation/capture_section.dart`, `_KeepReadySwitch`; the switch is on while the Record button is in the notification shade): *on* — `Instant capture from your notifications and lock screen. Your notes are finished in the background while Eudae stays in your recent apps. Uses very little battery while idle, under 1% a day. Android lists Eudae as an active app while this is on.`; *off by the user's choice* — `Off. No background activity, which saves that bit of battery. No Record button in your notifications or on the lock screen, and notes are only processed while the app is open. The app and the widgets still record; the Quick Settings tile needs this on.`; *Android hiding the Record notification* — `Android is hiding the Record notification. Turn this on to open Android's settings and allow it.` **Changed the evening of 2026-12-12 (commit 3447916; answer r8-03, TASK-154)**: *until then* the `on` text read `Instant capture from your notifications and lock screen, and your notes are finished in the background. Uses very little battery while idle, under 1% a day. Android lists Eudae as an active app while this is on.`; *since then* it names the condition, because with the app swiped away, or its process ended by Android, notes are not finished until the app is opened (`PRODUCT_SPEC.md` FR10.12, FR10.13). The wording is the orchestrator's design; the user decided that it be said "at necessary places". The other two texts did not change.

**What stands behind `under 1% a day` (read from the user's phone on 2026-12-13; the sentence stays as it is)**: the night of 2026-12-12 22:33 to 2026-12-13 09:40 (test build `eudae18`, the switch on; Android's own battery statistics) cost the phone 742 mAh of 3,810 mAh (100 % to 81 %, 11 h 6 min 40 s on battery, the screen on 25 min 40 s, deep Doze 10 h 25 min); Android's estimate for Eudae was 10.5 mAh, 0.28 % of the battery in 11.1 hours, which is 0.6 % in 24 hours, with all its work in that night included (recording, transcriptions, one Synthesis run of 103 s with the screen off, the capture service in the foreground 11 h 3 min 47 s). Limits: Android's figure is an estimate from the phone's power profile; one night, almost all in Doze; a day of heavy use costs more, which the text (`while idle`) does not claim to cover (`PRODUCT_SPEC.md` FR10.12).

**Parked, not in the first public release** (the production screen shows none of these; each returns with what it belongs to):
- `Accessibility Interceptor` status row (the hardware button listener): the dual-volume-button trigger and its Accessibility Service are parked until after the first public release (user decision 2026-11-26; `PRODUCT_SPEC.md` Section 5 R1 and FR1; the code is in `android/app/src/parked/hardware_trigger/`). The row returns with the trigger.
- `CALENDAR SYNCHRONIZATION` block (`Sync Action Items with Calendar` toggle, `Active Calendar Provider` dropdown, `Target Calendar`, `Auto-Sync on Task Extraction` toggle): it belongs to the Action stage, deferred with it (FR14.3; `PRODUCT_SPEC.md` Section 5 R1, decision 2026-11-26). The mock `Google Calendar` control was removed from the production Settings on 2026-11-26 (`IMPLEMENTATION.md` 1.K). The block returns with Action.
- `DIAGNOSTIC LOGGING (2MB ROTATING)` row (`View Live Logs`, `Copy Dump`, `Clear`): the in-app log viewer is parked (FR17.3; 2026-11-27) with its code and tests in `parked/diagnostic_log_viewer/`; `AppLogger` still writes the rotating log file for support.

**Removed or replaced in the first public release** (an earlier version of this wireframe showed them):
- `Battery Optimization Exemption` status row: removed by user decision 2026-11-26; the exemption is no longer requested (Google Play restricts it; `AGENTS.md` 4.D, `IMPLEMENTATION.md` 1.K).
- `Inactivity Eviction Countdown: 02:44 (to <60MB)` line: a figure only the design mock showed (`previews/screens/settings_preview.dart`, deleted 2026-12-08); the production screen never counted down and now says which model is loaded (`AI models unloaded`, `Speech model loaded`, ...); the eviction itself still runs after the inactivity period (`IMPLEMENTATION.md` 1.D).
- `Keep Alive Foreground Service` toggle: now the switch `Keep capture ready in the background` in `CAPTURE` (user decision 2026-12-04).
- `AUDIO CAPTURE STORAGE`, `Keep Raw WAV Audio Files` toggle: now `Keep original recordings` in `CAPTURE` (Always, 90, 30 or 7 days; the `Keep Raw Audio Files` mock control was removed on 2026-11-26, `KeepRecordingsRow` was built on 2026-11-28, `IMPLEMENTATION.md` 1.K).
- `DEVICE THERMAL & INFERENCE GATING` (`Thermal Headroom` with `Status: NORMAL`) and `ON-DEVICE AI MEMORY TELEMETRY` (`Model State`, `RAM`, `[ Evict Models Now (<60 MB) ]`): now the one collapsed section `PHONE MEMORY AND TEMPERATURE` with the live thermal headroom, the memory in use, the device memory and `Free model memory now`.
- `AUTOMATIC SYNTHESIS TRIGGER & BATCHING`: now `AUTOMATIC SYNTHESIS`; `Trigger after X captures` is `Start after this many thoughts`, `Trigger after Y minutes of quiet` is `Or after a quiet period`, `Unprocessed Thoughts in Buffer: 2 notes ready` is `2 thoughts ready for Synthesis` (since 2026-12-12 it counts thoughts that wait only: a thought Synthesis could not write is not counted, Round 8, decision 2) and `Synthesize Buffer Now` is `Synthesize Now`.
- The app bar read `Settings & Diagnostics` with a `‹ Back` button; it reads `Settings` with a back arrow.

### Component Contract & Sandbox
- **Sandbox**: the production `SettingsScreen`, reached with the gear of the preview entry `The app (Capture, Synthesis, Settings)` (`previews/preview_entries.dart`), on in-memory settings stores; no hand-made copy exists (`previews/screens/settings_preview.dart` was deleted 2026-12-08).
- **Production Target**: [`lib/features/settings/settings_screen.dart`](file:///Users/harshmavani/Documents/Eudemonia/lib/features/settings/settings_screen.dart)
- **Key Parameters**: the production `SettingsScreen` takes none; it composes one widget per section from `lib/features/settings/presentation/`, and each reads its own providers:
  - `foldersProvider` (`FoldersSection`; at most `maxFolderCount` = 24 folders).
  - `synthesisSettingsProvider`: `noteThreshold` (default 3; offered 1, 2, 3, 5, 8, 10) and `inactivityMinutes` (default 15; offered 5, 10, 15, 30, 45, 60); `rawNotesReadyToClusterCountProvider`: thoughts ready for synthesis; `synthesisBusyProvider`: a run is going; action `startManualSynthesis`.
  - `notesViewPrefsProvider` (`notesOpenByDefault`, default off).
  - `selectedSpeechModelProvider`, `speechModelAvailabilityProvider` and `activeSynthesisProfileProvider`: the two model rows.
  - `backgroundPermissionStatusProvider` (microphone, notifications, `keepCaptureReady`, `notificationBlock`) and `recordingRetentionProvider` (Always, 90 days, 30 days, 7 days; default Always).
  - `residentModelProvider` and `systemTelemetryProvider` (refreshed every 5 s while `PHONE MEMORY AND TEMPERATURE` is open); action `ModelLifecycleManager.evictModels` (`Free model memory now`).
  - `androidBackupEnabledProvider` (default off).
  - `mailComposerProvider` (`SendFeedbackLink`, key `settings_send_feedback_link`; Round 8, decision 15): a small centred text button `Send feedback` (12.5 sp, secondary colour) between `Show introduction` and `Privacy policy` *(since 2026-12-12 `Tips` stands between `Show introduction` and it, see the next item)*. A tap hands a draft to the phone's mail app: to `hello@hashilabs.org`, subject `Eudae feedback`, a body of two empty lines and then the last line `Eudae <version> (<code>) · Android <release> · <model>` (for example `Eudae 1.0.0 (4) · Android 16 · Pixel 7a`). The app sends nothing. When no mail app takes the draft a SnackBar says `No mail app found. Write to hello@hashilabs.org`.
  - `TipsLink` (key `settings_tips_link`; Round 8, decision 10, TASK-132): a small centred text button `Tips` (12.5 sp, secondary colour) directly under `Show introduction`; a tap pushes `TipsScreen` (Section 14), which reads `synthesisSettingsProvider` for the numbers of the automatic-Synthesis hint and dismisses nothing; since 2026-12-13 (TASK-157) a tap on one of its bubbles, or its `Show me`, starts the tour of the tips at that tip and closes Tips and Settings (Section 14, `The Tour of the Tips`).
- **Parameters of the earlier mock of this screen** (kept so that none of that contract is lost): `bool isAccessibilityGranted` (Accessibility status badge), `bool isBatteryExemptGranted` (Battery Exemption status badge), `bool isCalendarSyncEnabled` (calendar sync master toggle), `String selectedCalendarProvider` (e.g. "Google Calendar", "Device Local Calendar"), callbacks `onToggleCalendarSync`, `onSelectCalendarProvider`, `onViewLogs`: parked or removed with their rows (above). `int synthesisNoteThreshold` (default 3), `int synthesisInactivityMinutes` (default 15), `int unprocessedCaptureCount`, `String modelLifecycleState` (`Unloaded`, `Loading`, `Ready`), `String activeRamFootprint` (`< 60 MB` idle or `~1.58 GB` active) and callbacks `onUpdateSynthesisThresholds`, `onTriggerSynthesisNow`, `onEvictModels`: replaced by the providers and actions above.

### Folders Section & Folder Editor Wireframes (Two Folder Levels, Inside Field, Default Style, Delete)
The `FOLDERS` section is the first section of the production Settings screen (`FoldersSection`); the folder panel's `+` and Settings' `Add folder` open the same editor.

```
┌────────────────────────────────────────────────────────┐
│  FOLDERS                                               │ ◄── Section header; the first section of Settings
│  ┌──────────────────────────────────────────────────┐  │
│  │ Synthesis files each note in one of these        │  │ ◄── Intro line
│  │ folders. The description tells it what belongs   │  │
│  │ there.                                           │  │
│  │ ──────────────────────────────────────────────── │  │
│  │ Work                                           ✎ │  │ ◄── Top-level folder: name, description (2 lines at most)
│  │ the speaker's job, business, trade or studies,   │  │ ◄── The starter text since 2026-12-10 (FR11.41); the earlier one began `the job and the app or software being built;`
│  │ whatever it is: customers and clients, ...       │  │
│  │   ────────────────────────────────────────────── │  │ ◄── A folder inside another: row and divider indented 20 dp
│  │   Atlas                                        ✎ │  │
│  │   the Atlas app; its sprints, bugs, ...          │  │
│  │   Style: Original words                          │  │ ◄── Only when the default style is not Organised
│  │ ──────────────────────────────────────────────── │  │
│  │ Journal                                        ✎ │  │
│  │ how the speaker feels: mood, worries, anger or   │  │ ◄── The starter text since 2026-12-10; the earlier one began `how the speaker feels; mood, sleep, health,`
│  │ joy about a day or a person, sleep and ...       │  │
│  │ Style: Journal entry                             │  │
│  │ ──────────────────────────────────────────────── │  │
│  │ Uncategorized                                  ⚿ │  │ ◄── Always last; only its default style can be chosen
│  │ ──────────────────────────────────────────────── │  │
│  │ + Add folder                                     │  │ ◄── Disabled at 24 folders, with the hint below it
│  └──────────────────────────────────────────────────┘  │
└────────────────────────────────────────────────────────┘
```

**Folder list contract**
- One row per folder in list order: a folder inside another directly after its parent, its row and its divider indented 20 dp. A row shows the name (bold), the description on two lines at most, and a line `Style: <style>` only when the folder's default style is not `Organised`; a pencil icon, or a lock for `Uncategorized`. Tapping a row opens the editor.
- **Asking for keywords (FR11.41, user decision 2026-12-09 `fold-keywords`)**: the empty description field shows the hint `A few keywords, e.g. clients, invoices, staff rota`. When a NEW folder is saved with an empty description, the first `Save` does not save: under the field, above the help text, the line `Add a few keywords so Synthesis knows what belongs here, or tap Save again to keep it empty.` appears in the warning colour (key `folder_description_ask`); a second `Save` keeps it empty, and typing in the description withdraws the line. A folder that exists is never asked. A description may have up to 300 characters (200 until 2026-12-10).
- `Add folder` is disabled at 24 folders (`Uncategorized` included) and `You can have up to 24 folders.` appears under it. A name is unique across both levels ignoring case, up to 24 characters; a description is up to 300 characters (200 until 2026-12-10).
- Rules kept on load and in every change: two levels at most; a folder can be put only inside an existing top-level folder other than `Uncategorized`; `Uncategorized` is always last, holds no folders and cannot be renamed, moved or deleted (only its default style can be chosen, saved as soon as it is picked, with no Save button); a renamed parent keeps its folders.
- **Delete a folder**: a dialog `Delete folder?` says `Notes in "Work" will move to Uncategorized.`; for a parent it adds `The folders inside it keep their notes and move to the top level.` The folders of a deleted parent become top-level folders, at its place in the list.

**Folder editor** (`FolderEditorSheet`, a bottom sheet; the title reads `New folder` or `Edit folder`):

```
┌────────────────────────────────────────────────────────┐
│               ••••  DRAG INDICATOR                     │
│  Edit folder                                     [ ✕ ] │ ◄── New folder: the title reads `New folder`
│                                                        │
│  Inside                                                │ ◄── A caption above each field
│  ┌──────────────────────────────────────────────────┐  │
│  │ Work                                           ⇅ │  │ ◄── `None (top level)` when it is inside no folder; opens the Inside sheet
│  └──────────────────────────────────────────────────┘  │
│  Name                                                  │
│  ┌──────────────────────────────────────────────────┐  │
│  │ Atlas                                            │  │
│  └──────────────────────────────────────────────────┘  │
│                                                  5/24  │ ◄── Name counter
│  Description                                           │
│  ┌──────────────────────────────────────────────────┐  │
│  │ the Atlas app; its sprints, bugs, releases and   │  │
│  │ the people on the team.                          │  │
│  └──────────────────────────────────────────────────┘  │
│  Synthesis reads this description to decide which      │ ◄── Help under the description
│  notes belong in this folder. A few keywords are       │
│  enough: topics, people, projects.                     │
│                                                        │
│  Default style                                         │
│  ┌──────────────────────────────────────────────────┐  │
│  │ Original words                                 ⇅ │  │ ◄── Opens the Default style sheet
│  │ Your thoughts exactly as you said or wrote them, │  │
│  │ in order. Nothing is rewritten.                  │  │
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  ┌──────────────────────────────────────────────────┐  │
│  │                       Save                       │  │ ◄── Why a change was refused shows in red above Save
│  └──────────────────────────────────────────────────┘  │
│                    Delete folder                       │ ◄── Existing folders only
└────────────────────────────────────────────────────────┘
```
- Field order, each with a caption above it (never a floating label): `Inside`, `Name`, `Description` (with its help text), `Default style`, then an error line when a change was refused (plain words, in red), `Save`, and `Delete folder` for an existing folder.
- **`Inside` field**: shows the folder it is inside, or `None (top level)`. Tapping opens the `Inside` sheet; choosing a row closes it. A new folder whose style was not picked by hand takes the default style of the folder it is put inside (`Organised` for the top level).
- **Locked `Inside`**: a folder that has folders inside it stays at the top level (no third level): the field is dimmed, does nothing, and one line under it reads `This folder has folders inside it, so it stays at the top level.` `Uncategorized` has no `Inside` field.
- **`Default style` field**: the chosen style's name with its description under it; tapping opens the `Default style` sheet (the rows of the style sheet without `Write again`, Section 6).

**`Inside` sheet** (`FolderParentSheet`): the row `None (top level)` and one row per top-level folder that can hold folders (not `Uncategorized`, not the folder being edited), the chosen one with a check:

```
┌────────────────────────────────────────────────────────┐
│               ••••  DRAG INDICATOR                     │
│  Inside                                                │
│  ┌──────────────────────────────────────────────────┐  │
│  │ None (top level)                                 │  │
│  └──────────────────────────────────────────────────┘  │
│  ┌──────────────────────────────────────────────────┐  │ ◄── The chosen row: check and focus outline
│  │ Work                                           ✓ │  │
│  └──────────────────────────────────────────────────┘  │
│  ┌──────────────────────────────────────────────────┐  │ ◄── Every top-level folder that can hold folders
│  │ Personal                                         │  │ ◄── (not Uncategorized, not the folder itself)
│  └──────────────────────────────────────────────────┘  │
└────────────────────────────────────────────────────────┘
```

**Move-to-folder sheet** of a note (Section 6) with a folder inside another:

```
┌────────────────────────────────────────────────────────┐
│               ••••  DRAG INDICATOR                     │
│  Move to folder                                  [ ✕ ] │
│  ┌──────────────────────────────────────────────────┐  │
│  │ 🔍 Search folders                                │  │ ◄── Matches folder names, never descriptions
│  └──────────────────────────────────────────────────┘  │
│  ┌──────────────────────────────────────────────────┐  │
│  │ Work                                             │  │
│  └──────────────────────────────────────────────────┘  │
│      ┌──────────────────────────────────────────────┐  │ ◄── A folder inside another: indented 20 dp
│      │ Atlas                                      ✓ │  │ ◄── The note's own folder: check and outline
│      └──────────────────────────────────────────────┘  │
│      ┌──────────────────────────────────────────────┐  │
│      │ Billing                                      │  │
│      └──────────────────────────────────────────────┘  │
│  ┌──────────────────────────────────────────────────┐  │
│  │ Personal                                         │  │
│  └──────────────────────────────────────────────────┘  │
└────────────────────────────────────────────────────────┘
```

---

## 11. Screen 7: Background Permissions Dual-Onboarding Sheet

### Screen Overview
Explains clearly why Eudae requires both **Accessibility Service** (for zero-latency physical hardware key interception when locked) and **Battery Optimization Exemption** (to prevent Android Doze hibernation from killing the background listening loop).

### Visual ASCII Wireframe

```
┌────────────────────────────────────────────────────────┐
│               ••••  DRAG INDICATOR                     │
│                                                        │
│  Zero-Friction Voice Setup                             │
│  Eudae operates 100% locally on-device. Two        │
│  permissions allow instantaneous button capture        │
│  without keeping the screen turned on:                 │
│                                                        │
│  ┌──────────────────────────────────────────────────┐  │
│  │ 1. Accessibility Service         [ ENABLED / ➔ ] │  │ ◄── Step 1: Hardware keys
│  │    Allows dual volume button press detection     │  │
│  │    even when screen is locked.                   │  │
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  ┌──────────────────────────────────────────────────┐  │
│  │ 2. Battery Optimization Exemption [ ENABLED / ➔ ] │ ◄── Step 2: Prevent Doze
│  │    Prevents Android OS from freezing the         │  │
│  │    transcription queue worker.                   │  │
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  [ All Set — Start Capturing ]                         │ ◄── Activates once both are granted
└────────────────────────────────────────────────────────┘
```

### Component Contract & Sandbox
- **Sandbox**: none. No preview of this sheet exists (a file `previews/screens/permissions_modal_preview.dart` was named here and never existed) and no widget of `lib/` implements it today: the Accessibility Service is parked and the battery exemption is removed for the first public release (`AGENTS.md` Section 4.D).
- **Key Parameters**:
  - `bool isAccessibilityGranted`: Visual checkmark for Step 1.
  - `bool isBatteryExemptGranted`: Visual checkmark for Step 2.
  - Callbacks: `onRequestAccessibility`, `onRequestBatteryExempt`, `onDismiss`.

---

## 12. Screen 8: Persistent Lock Screen Notification Capture Controller

### Screen Overview
Enables instant zero-friction thought recording directly from the lock screen, Always-On Display (AOD), or status bar shade without unlocking the device. Managed seamlessly by `EudaemoniaForegroundService`.

### Visual ASCII Wireframe

```
┌────────────────────────────────────────────────────────┐
│  COLLAPSED NOTIFICATION (Lock Screen / Shade)          │
│  ┌──────────────────────────────────────────────────┐  │
│  │ 🎙️ Eudae • Background Service Ready          │  │
│  │ Double-volume keys active • Standby              │  │
│  │                                                  │  │
│  │            [ 🎙️ Record Thought ]                 │  │ ◄── 1-Tap Trigger (Zero Unlock)
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  ACTIVE RECORDING NOTIFICATION                         │
│  ┌──────────────────────────────────────────────────┐  │
│  │ 🔴 Recording Thought...                00:07.4   │  │ ◄── Live Timer
│  │ Speak freely • Tap to finish                     │  │
│  │                                                  │  │
│  │            [ ⏹ Stop & Save ]                     │  │ ◄── Immediate Handoff to Queue
│  └──────────────────────────────────────────────────┘  │
└────────────────────────────────────────────────────────┘
```

*Note on this wireframe*: it is older than the first release's notification. Since Round 6 (decision 13) the idle body shows symbols and no sentence, and `Double-volume keys active` belongs to the volume-button trigger, which is parked (`PRODUCT_SPEC.md` Section 5 R1). The forms of the body (microphone alone unlocked, microphone and pen on the lock screen) are in Section 3.C.

### The Header Line While Thoughts Wait for the App (Idle Notification With No App Engine: `1 thought waits: open the app`, `N thoughts wait: open the app`; Answer r8-03, 2026-12-12; TASK-154; Shown on the Lock Screen as Built, Decided by the User 2026-12-13)
**Who decided what.** *The user decided* (answer r8-03, 2026-12-12, 22:10): "let's leave the architecture as is for the current release. and mention it at necessary places as per your recommendation." *The orchestrator designed* the places, the line, its wording and the rule below. The requirement is `PRODUCT_SPEC.md` FR10.13; the code is `IMPLEMENTATION.md` Section 1.A.
- **The line**: `1 thought waits: open the app` for one thought, `N thoughts wait: open the app` for two or more, the number in digits. It stands in the notification's header, in Android's sub-text position after the app's name (on the Android 16 emulator: `Eudae • 1 thought waits: open the app`, not cut off), and nowhere else: the body stays symbols only (Section 3.C, Round 6 decision 13 and the block `Writing outside the app`); the line is built the same way unlocked and locked.
- **When it shows**: only while the notification is idle (the notification of a recording never carries it), no app engine is attached (the app's screen was swiped away from recent apps, or Android ended the process and restarted only the capture service) and at least one thought waits. A thought waits when it is a recording to be transcribed with a speech model ready, a thought waiting for Synthesis with a writing model ready, or a recording or written note saved natively that no engine has taken; a failed one never counts, so that no line appears that the user cannot clear (`PRODUCT_SPEC.md` FR10.13). It goes when the app is opened and comes back when the app's engine goes away and after a recording or a written note was saved while none is attached.
- **It adds nothing to the start of a recording**: the line is read only for an idle notification with no engine; the notification that a tap on Record enters the foreground with reads nothing (`AGENTS.md` 4.A). The time from the tap to the microphone with the line showing was not measured in milliseconds; on the emulator a tap started a recording at once with the line showing.
- **Not seen**: on the user's phone and on a lock screen. That the count is visible on the lock screen follows from the code (the notification is `VISIBILITY_PUBLIC` and `CaptureNotificationFactory.build` does not withhold the line while the phone is locked); it is a count only, never the text of a thought.
- **Shown on the lock screen: decided by the user on 2026-12-13** (their message of about 09:40, point 6: `"show": The new header line (2 thoughts wait: open the app) on the lock screen. this is fine.`). Anything new shown over the lock screen needs the user's decision (`AGENTS.md` 4.B): the orchestrator had told the user in chat on 2026-12-12 at 22:58 that the count is visible there and asked it as a decision at 23:25. The answer is that the line is shown there as built; the withholding that was to follow had the answer been no (the line left out while the phone is locked) is not built. The decision is about the line as built: it has still not been seen on a lock screen, and the `Not seen` above stands.

```
┌────────────────────────────────────────────────────────┐
│  IDLE NOTIFICATION, NO APP ENGINE, TWO THOUGHTS WAIT   │
│  ┌──────────────────────────────────────────────────┐  │
│  │ Eudae • 2 thoughts wait: open the app            │  │ ◄── Header line (Android's sub-text); gone when nothing waits or the app is open
│  │                                                  │  │
│  │                  [ microphone ]                  │  │ ◄── Body unchanged: symbols only
│  └──────────────────────────────────────────────────┘  │
└────────────────────────────────────────────────────────┘
```

### Component Contract & Sandbox
- **Sandbox**: none. No preview of this screen exists (a file `previews/screens/notification_preview.dart` was named here and never existed): the notification is drawn by Android from native code and cannot be shown by `previews/`.
- **Production Target**: `android/app/src/main/kotlin/org/hashilabs/eudaemonia/EudaemoniaForegroundService.kt`
- **Key Parameters**:
  - `bool isRecording`: Toggles between standby capture button and active timer/stop button.
  - `String elapsedDuration`: Active recording timer string (`00:07.4`).
  - Actions: `ACTION_START_CAPTURE`, `ACTION_STOP_CAPTURE`.
  - `String? headerText` (`CaptureNotificationContent`, since 2026-12-12, TASK-154): the header line while thoughts wait for the app (`1 thought waits: open the app`, `N thoughts wait: open the app`); null while recording and whenever nothing waits or an app engine is attached; drawn with `setSubText`, never in the body.

---

## 13. Screen 9: On-Device Models Setup — Speech Model, Writing Model & Wi-Fi-Only Downloads

### Screen Overview
Opened from the model rows of Settings, from the Capture and Synthesis cards that ask for a model, and once, on its own, on a first launch without a speech model (never again on its own). The user downloads the two model files Eudae runs on, once, and chooses the speech model and the writing model. Capture and transcription do not need the writing model.
- **Layout**: title `On-device models`; the introduction line `Eudae runs on this phone. It needs two model files, downloaded once.`; the group `Speech model` (`Turns your recordings into text.`), the group `Writing model` (`Used by Synthesis to turn your thoughts into notes. Choose one.`) with the largest model first, and the switch `Download on Wi-Fi only` (`Models are large. Turn this off to allow mobile data.`).
- **Model card**: name (on a phone that fits Qwen3 4B, `(Recommended)` follows that name on the same line, 12.5 sp in the secondary colour, 6 dp after it; when the line is full the name wraps first, so the words are never cut; added 2026-12-12, Round 8, decision 18; nothing is marked on a smaller phone, and the Settings row still reads `Writing model · Qwen3 4B`), a one-line description, the download size and, for a writing model, the memory it uses while writing (`2.5 GB download · Uses about 3.7 GB of memory while writing`), then its state: `Download`; a progress bar with `312 MB of 661 MB` and `Cancel` (a paused download says why, for example `Waiting for Wi-Fi`); `Checking file…`; ready, with a radio mark and `In use`, or `Ready` with `Use this model`; failed, with the reason in plain words and `Try again`. A ready model has a `⋮` menu with `Delete`. The model in use has the accent outline.
- **While the app reads its instruction texts into a writing model (answer r8-07, 2026-12-12, TASK-151; the user decided that the setup screen says so, the words are the orchestrator's design, Section 3.F)**: that model's card has one more line under its state line, 8 dp below it, 12.5 sp in the secondary colour: `Getting ready for your first notes. This takes about two minutes and happens once.` It goes when the reading ends.

```
│  │ Qwen3 4B (Recommended)                         ⋮ │  │
│  │ Best notes. Well organised and keeps the         │  │
│  │ details.                                         │  │
│  │ 2.5 GB download · Uses about 3.7 GB of memory    │  │
│  │ while writing                                    │  │
│  │ (●) In use                                       │  │
│  │ Getting ready for your first notes. This takes   │  │ ◄── Only while the app reads its instruction texts
│  │ about two minutes and happens once.              │  │
```
- **A model the phone cannot run** is greyed to 45 % with a warning line (`Needs a phone with 8 GB of memory. This phone has 6 GB.`). When no writing model fits, the group shows one card: `Synthesis needs a phone with at least N GB of memory. Capture and transcription work on this phone.`
- **The descriptions**:

| Model | Description on its card | Memory line |
| :--- | :--- | :--- |
| **Parakeet v2 (English)** (speech) | English only. The most accurate for English. | Not shown: a speech model's card shows its download size only (it is loaded only while transcribing) |
| **Qwen3 4B** (writing) | Best notes. Well organised and keeps the details. | Uses about 3.7 GB of memory while writing |
| **Qwen3 1.7B** (writing) | Smaller and faster, for phones with 6 GB of memory. Notes are less tidy and can miss a detail now and then. It groups thoughts by folder and time, while the larger model also gives each subject its own note. | Uses about 1.8 GB of memory while writing (estimate) |

  The last sentence of the small model's description (since 2026-12-10) says how it differs in Synthesis: the larger model files each subject in its own note, the small one groups thoughts by folder and time.

### Visual ASCII Wireframe

```
┌────────────────────────────────────────────────────────┐
│  [ ← ]  On-device models                               │
├────────────────────────────────────────────────────────┤
│  Eudae runs on this phone. It needs two model files,   │ ◄── Introduction line
│  downloaded once.                                      │
│                                                        │
│  Speech model                                          │
│  Turns your recordings into text.                      │
│  ┌──────────────────────────────────────────────────┐  │ ◄── The model in use has the accent outline
│  │ Parakeet v2 (English)                          ⋮ │  │ ◄── ⋮ (Delete) only when the model is ready
│  │ English only. The most accurate for English.     │  │
│  │ 661 MB download                                  │  │
│  │ (●) In use                                       │  │
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  Writing model                                         │
│  Used by Synthesis to turn your thoughts into notes.   │
│  Choose one.                                           │
│  ┌──────────────────────────────────────────────────┐  │ ◄── Largest first
│  │ Qwen3 4B (Recommended)                         ⋮ │  │ ◄── `(Recommended)` only on a phone that fits the 4B (Round 8)
│  │ Best notes. Well organised and keeps the         │  │
│  │ details.                                         │  │
│  │ 2.5 GB download · Uses about 3.7 GB of memory    │  │
│  │ while writing                                    │  │
│  │ ( ) Ready                    [ Use this model ]  │  │
│  └──────────────────────────────────────────────────┘  │
│  ┌──────────────────────────────────────────────────┐  │
│  │ Qwen3 1.7B                                       │  │
│  │ Smaller and faster, for phones with 6 GB of      │  │
│  │ memory. Notes are less tidy and can miss a       │  │
│  │ detail now and then. It groups thoughts by       │  │
│  │ folder and time, while the larger model also     │  │ ◄── The sentence about grouping
│  │ gives each subject its own note.                 │  │
│  │ 1.1 GB download · Uses about 1.8 GB of memory    │  │
│  │ while writing (estimate)                         │  │
│  │                                  [ Download ]    │  │ ◄── Progress bar and Cancel while downloading
│  └──────────────────────────────────────────────────┘  │
│                                                        │
│  Download on Wi-Fi only                         [ ●  ] │ ◄── Models are large. Turn this off to allow mobile data.
└────────────────────────────────────────────────────────┘
```

### Component Contract & Sandbox
- **Sandbox**: the production `ModelSetupScreen` in the five preview entries `On-device models: <state>` (nothing downloaded, speech downloading, 4B ready and in use, phone too small for 4B, no model fits), each with its own mock phone memory and download state (`PreviewModelScenario`, `previews/preview_world.dart`); no download or file is real. A sixth entry, `On-device models: reading the instructions (frozen)` (`model_setup_reading`, 2026-12-12), shows the card with the line above on a phone with both models ready and in use (`PreviewWorldSpec.modelSetupReading()`).
- **Production Target**: `lib/features/models/presentation/model_setup_screen.dart` (the pure widget is `ModelSetupView`, `model_setup_view.dart`); the texts come from `lib/features/models/domain/model_catalogue.dart` and `model_setup_texts.dart`.
- **Key Parameters** (`ModelSetupView`): `ModelSetupData data` (the speech cards, the writing cards, the no-fit message, the Wi-Fi switch; since 2026-12-12 `ModelCardData.preparing`, true for the card of the model whose file `readingInstructionsModelFileProvider` names); callbacks `onDownload(id)`, `onCancel(id)`, `onDelete(id)`, `onSelect(id)`, `onWifiOnlyChanged(value)`.

---

## 14. Screen 10: One-Time Hints & the Tips List (Ten Bubbles Shown Once Each, Nine Until the Evening of 2026-12-12, Commit 3447916, `Got it`, Placement in Capture and Synthesis, the `Tips` Screen in Settings, the Tour of the Tips with `Show me`, `Next`, `End tour` and `Done`; Round 8, Decision 10, Answers r8-06, r8-04 and r8-03; Built 2026-12-12, TASK-132 and, for the tenth, TASK-154; the Tour 2026-12-13, TASK-157)

### Screen Overview
**Who decided what.** *The user decided*: hints instead of a full guided tour (2026-12-03); that they are built now, because some answers exist in the app but feel hidden (the Edit option in Synthesis, merging notes); the hint after a note is moved to another folder (to update the folder's description) and the hints on what each option of Edit does (Round 8, decision 10); that the question about what the user does is asked in a hint and no longer in the introduction (decision 9); and that the list and the texts are approved with three wording changes (answer r8-06, `change`: "all of the hints and texts look good. just a few minor edits"), which are the texts of the first thought, of the first note and of the question about work below. **Where the build departs from the list the user approved** (`TASKS.md` TASK-132). **The user accepted the changed wordings on 2026-12-13** (their message of about 09:40, point 8: "yes i think the modified hint words are fine."); it does not name them one by one, and the orchestrator reads it as covering the wordings named below (`a thought` and `Move Out`, the full stop, the Folder line's parenthesis, "or Android closes it"); no objection or approval is recorded of the departures that are rules rather than words. *Told to the user in chat on 2026-12-12*: the first-note text says `a thought` (the user wrote `the thought`) and the app's own label `Move Out` (the user wrote `Move out`), and shows that sentence only for a note of two or more thoughts; the `Merge` line of the options only while the `Merge` chip is shown; an install that already has notes skips four hints; one hint per visit of a screen; the `Got it` button; the folder hint belongs to its moment; the automatic-Synthesis hint is shown only when a writing model is chosen; `editHasMore` is not shown in Edit mode. *Not yet told to the user* (these too were told to the user in chat later on 2026-12-12; the wordings among them are covered by the acceptance of 2026-12-13 above, the rules are not): the Folder line of the options reads `Folder (the chip with the folder's name): Move this note to another folder.` (the approved text had no parenthesis); `editHasMore` and the work question are due only after the first-note hint was dismissed (the approved wording for the work question was "after your first note is written", and for `editHasMore` "after that, on `Read | Edit`"); the message for a thought that is part of a note is shown at every tap, as item 10 of the approved list describes it *(the tenth item of the list put to the user: the message of Section 5, not a bubble, and not the hint `appWasClosed`, which was the eleventh item)*, and there is no separate one-time hint for it (the option text of `r8-04` had said "a hint teaches it once"; Section 5). *Found in the code and not in that list of `TASKS.md`*: the first-note text ends with a full stop (the user's had none); the automatic-Synthesis hint is also due only while no note exists yet. *The tenth hint* (the eleventh item of the approved list, built after the decision on answer r8-03, TASK-154; told to the user in chat on 2026-12-12; its changed wording is read as covered by the acceptance of 2026-12-13): the text of that item, as `TASKS.md` TASK-154 quotes it, is `Eudae writes notes while it stays in your recent apps. Swiping it away pauses that until you open it again.`; the built text adds "or Android closes it" (see the table), because what the user met on 2026-12-11 was Android ending the process, not a swipe. Everything about how a bubble looks and where it stands is the orchestrator's design too. The requirement is FR21 in `PRODUCT_SPEC.md`; the code is `IMPLEMENTATION.md` 1.Z.

- **The bubble (`HintBubble`)**: a small highlighted card: the card colour (`surface`), a 1 dp border in the accent colour at 70 %, the card radius, 12 dp left and right and 10 dp above and below; a lightbulb outline icon, 16 dp in the accent colour, at the left with 10 dp between it and the text; the text 12.5 sp, line height 1.45, primary colour, and **the app's own labels** (the names of controls, written between backticks in the table below) in bold accent colour. A tap on the bubble dismisses it for good; a tap on one of its buttons does what the button does and then dismisses the bubble; the one tap that does not dismiss it is a tap in its text field. **`Got it`**: a text button at the lower right (12.5 sp bold, accent colour, at least 48 x 40 dp, 6 dp below the text), key `hint_got_it_<hint id>`; the hint about work has `Not now` instead, and the hint about a folder's description has `Edit description` before it. The bubble sits in the list, never as a pop-up, and its key is `hint_<hint id>`.
- **One at a time, once**: on a screen only one bubble is shown, the first due one in the order of the table; a dismissed one never returns; after one was dismissed no other follows on that screen until the screen is shown again (the tab selected again, the app opened again), except the one about a moved note, which belongs to its moment. Capture keeps to this since the evening of 2026-12-12 (commit 3447916, TASK-154), when it got its second hint: the first-thought bubble dismissed, the one about the app having been closed follows on the next visit of Capture. No bubble is shown during the introduction or on the model setup screen.
- **Where each one stands, and the exact words** (a label of the app is drawn bold in the accent colour in the bubble and is **bold** here; the words of the first thought, of the first note and of the work question are the user's, answer r8-06; the other texts were approved by the user in the list of the same answer, except that of the tenth hint, `appWasClosed`: its text departs from the approved eleventh item by "or Android closes it", the orchestrator's change, told to the user in chat on 2026-12-12 and covered by the user's acceptance of the changed wordings on 2026-12-13):

| Hint (id) | When it is due | Where it stands | Text | Buttons |
| :--- | :--- | :--- | :--- | :--- |
| **First thought** (`firstThought`) | Capture holds its first thought that has its text (not a recording still being transcribed) | Capture, directly under the newest thought that has its text, with 12 dp of space below the bubble | This is what you said, word for word. Tap the text to correct it. Long press to copy it to clipboard | `Got it` |
| **The app was closed** (`appWasClosed`; added 2026-12-12, TASK-154) | This start of the app found thoughts that had waited for it (native code counted them as the engine attached: above 0), Capture holds a thought that has its text, `firstThought` was dismissed and no hint was dismissed in this visit | Capture, directly under the newest thought that has its text, with 12 dp of space below the bubble | Eudae writes notes while it stays in your recent apps. If you swipe it away, or Android closes it, that pauses until you open it again. | `Got it` |
| **Automatic Synthesis** (`automaticSynthesis`) | Thoughts wait for Synthesis, no note exists yet and a writing model is chosen | Synthesis, directly under the banner | Eudae turns thoughts into notes on its own: after 3 thoughts, or 15 minutes after the last one. Change this in Settings. (the numbers are those set at that moment; `1 thought` and `1 minute` in the singular) | `Got it` |
| **First note** (`firstNote`) | The first note exists | Synthesis, directly under the card of the newest listed note | Your first note. Tap the text to change it. **From 2 thoughts** shows what you said. If you want to shift a thought to a separate note, press **Move Out** on **Edit** screen for individual thoughts. (the label is the note's own, **From 1 thought** for one thought; for a note of one thought the last sentence is left out, because such a note has no `Move Out`; the words after **Move Out** are the user's of 2026-12-13, see below) | `Got it` |
| **Edit has more** (`editHasMore`) | After `firstNote` was dismissed, a note exists and the user is in Read mode (a user in Edit mode has found it: it is dismissed without being shown) | Synthesis, first in the list, directly under the bar with `Read \| Edit` | **Edit** has more: move a note to another folder, change its style, merge two notes, delete. | `Got it` |
| **What each option does** (`editOptions`) | The user is in Edit mode with a note open | Synthesis, directly under the actions of the first open note | Four lines, one under the other: **Folder** (the chip with the folder's name): Move this note to another folder. / **Style**: Have it written again, for example as a journal entry. / **Edit text**: Change the words yourself. / **Merge**: Join it with another note. (the last line only while the `Merge` chip is shown, that is with two or more notes) | `Got it` |
| **A folder's description** (`folderDescription`) | Right after the user moved a note to a folder other than `Uncategorized` | Synthesis, directly under that note, ahead of every other hint | Wrong folder? Say in the folder's description what belongs there, and Eudae files the next ones better. | `Edit description` (opens the editor of the folder the note went to), `Got it` |
| **Merging notes** (`mergeNotes`) | Two or more notes exist | Synthesis, first in the list, directly under the bar | Two notes about the same thing? **Edit**, then **Merge**. | `Got it` |
| **Unread dot** (`unreadDot`) | A note not read yet is listed | Synthesis, directly under the first such note | A dot marks a note you have not read yet. | `Got it` |
| **What the user does** (`workLine`) | After `firstNote` was dismissed, while a note exists | Synthesis, first in the list, directly under the bar | What do you do? One line helps Eudae tell your work from the rest. Adding folder description helps segregate notes into correct folders better. It stays on this phone. Under it a one-line field (hint `e.g. I run a small catering business`, at most 80 characters, sentences capitalised, key `hint_work_line_field`) | `Save` (puts the line into the Work folder's description, FR11.41), `Not now` |

  *Compared with the user's words (answer r8-06)*: the first thought and the work question are as the user wrote them (the work question is due after the first-note hint was dismissed, not when the note is written). The first note is as the user wrote it except: the user's last sentence was `If you want to shift the thought to a separate note, press 'Move out'` with no full stop; the build says `shift a thought`, `Move Out` (the app's own label) and ends the sentence with a full stop. The sentence about shifting is not in the hint for a note of one thought. **Since 2026-12-13 (the user's message of about 16:30, point 4: "In the tip 4 mention the note as '... press Move Out on Edit screen for individual thoughts'") that sentence ends `press Move Out on Edit screen for individual thoughts.`, in the user's words, with `Edit` drawn as a label like `Move Out`; until then it ended `press Move Out.` and did not say where the button is (it exists only in Edit mode, on each thought under `From N thoughts`).** In the options hint the Folder line has a parenthesis the approved text did not have, and the Merge line is shown only while the chip is. The other texts are as approved. Every departure is listed under "Who decided what" above. The tenth hint's text is the eleventh item of the approved list with "or Android closes it" added.

- **The folder hint belongs to its moment**: it is dropped, and not offered again for that move, when the user leaves the Synthesis tab, scrolls the moved note out of view, does anything else to a note (opens or closes it or all notes, ticks a box, shows its thoughts, opens a thought in Capture, changes its style, edits its text, merges it, moves a thought out of it, stops its rewrite, deletes it) or changes the folder or the read filter of the list, or another note is brought into view; it is offered again at the next move to a folder other than `Uncategorized` until it has been dismissed once. While the moved note is not listed (the filter shows another folder) there is no place for it and none is shown.
- **For an install from before the hints**: `firstThought` is stored as dismissed when the phone holds a thought; `automaticSynthesis`, `firstNote` and `unreadDot` when it holds a note; the five others are still shown when their moment comes *(six since the evening of 2026-12-12, commit 3447916: `appWasClosed` is never stored as met in advance, because whether it is due depends on how this start of the app began)*.

```
┌────────────────────────────────────────────────────────┐
│ ( spark )   [ Capture | Synthesis ]            ( ⚙ )   │
│ [ All notes ▾ ]                         [ Read | Edit ]│
│ ┌──────────────────────────────────────────────────┐   │
│ │ 💡 Two notes about the same thing? Edit, then    │   │ ◄── A hint first in the list; labels in bold accent
│ │    Merge.                              [ Got it ]│   │ ◄── Accent border at 70 %, card colour, 12.5 sp text
│ └──────────────────────────────────────────────────┘   │
│  Today                                                 │
│  #S-02  Plumber visit                      02:35 PM  • │
│ ┌──────────────────────────────────────────────────┐   │
│ │ 💡 A dot marks a note you have not read yet.     │   │ ◄── A hint directly under the note it is about
│ │                                        [ Got it ]│   │
│ └──────────────────────────────────────────────────┘   │
│  #S-01  Roadmap review                     09:10 AM    │
└────────────────────────────────────────────────────────┘
```
(Only one of the two bubbles is ever shown at a time; the wireframe shows two places.)

### The Tips Screen (`TipsScreen`, Settings → `Tips`)
Opened by `Tips` under `Show introduction`. A normal screen with the back arrow (key `tips_back_button`) and the title `Tips` (18 sp bold, primary colour), on the background colour. A list (16 dp at the sides, 8 dp above, 24 dp below) that begins with one line, **`Tap a tip to see it in its place in the app.`** (12.5 sp, line height 1.45, `textSecondary`, 4 dp in at the sides, 14 dp below; since 2026-12-13, TASK-157), then **all ten hints in the order of the table** *(nine until the evening of 2026-12-12, commit 3447916)*, each under a short heading drawn as a settings section header, and in its bubble (key `tip_<hint id>`) with **one button, `Show me`** (key `tip_show_me_<hint id>`, at the lower right like `Got it`, 12.5 sp bold, accent colour, at least 48 x 40 dp); 16 dp between two. A tap on the bubble does the same as `Show me`: it starts the tour of the tips at that tip and closes Tips and Settings (`The Tour of the Tips` below). *Until 2026-12-13 the bubbles were **to read only** (no button, no tap that did anything); the user found that "the tips section just reads out the messages without any view in sight and that's very difficult to follow" (`PRODUCT_SPEC.md` FR21.7).* Still there: no `Got it`, no field, no `Edit description`, no `Save`. The headings: `Thoughts` (`Capture` until 2026-12-13, TASK-160), `When the app was closed`, `Synthesis`, `Your first note`, `Edit`, `In Edit`, `Wrong folder`, `Merging notes`, `Unread notes`, `About your work`. The bubbles show the longest variant of each text: the first note of two thoughts with its sentence about `Move Out`, the options with the `Merge` line, and the numbers of automatic Synthesis as set in Settings now. Opening the list or starting the tour does not bring a dismissed hint back and does not dismiss any (a tip already dismissed is started all the same).

### The Tour of the Tips (`Show me`, `Tip 3 of 10`, `Next`, `End tour`, `Done`; Where Each Tip Stands; User, 2026-12-13, Point 2; TASK-157)
*The user's words*: "In the tips section where the hints are, maybe clicking it should redirect to the actual section where the hints would pop up. and there should be next button also to go the next hint like a tutorial. however this next button should come up only when the user is referring to the hints via tips and not on normal hints view. because currently the tips section just reads out the messages without any view in sight and that's very difficult to follow." **Who decided what**: the user asked for the redirect to the section and for a `Next` that shows only when the hints are reached through Tips; the labels, the caption, the places, the rules below and what the tour leaves alone are the orchestrator's design (`PRODUCT_SPEC.md` FR21.7), built by a Sonnet implementer (the field of the tip about work, added afterwards, by the orchestrator). The user said (point 8) that they will look at all the hints on the phone after this update. The one thing they added afterwards: the last tip carries its field and `Save` ("yes add the field and save option there", 2026-12-13, about 11:00).
- **How it starts and ends**: `Show me` on a bubble of the Tips screen, or a tap on the bubble, sets the tip, selects the tab of its screen (Capture for `firstThought` and `appWasClosed`, Synthesis for the others) and closes Tips and Settings (`Navigator.popUntil` to the first route, the shell), so the shell shows that tab with the tip's bubble in its place. It ends with `End tour`, with `Done` on the last tip (the last tip has no `Next`), or when the user changes tabs by hand (a tap on a tab or a swipe). It lives in memory only (`tipsTourProvider`) and nothing of it is stored.
- **The tour's bubble** (`TourHintBubble`, key `tour_hint_<hint id>`): the bubble of Section 14 (card colour, accent border at 70 %, lightbulb icon, 12.5 sp text, the app's own labels in bold accent colour) with **the tip's words**, as the Tips screen reads them (the first-note text follows the number of thoughts of the note it sits under, two when there is none; the `Merge` line while the `Merge` chip is shown, that is with two or more notes; the numbers of automatic Synthesis as set now), and a row of buttons whose left end holds the caption **`Tip 3 of 10`** (11 sp, `textSecondary`; the caption takes two fifths of the row and the buttons three fifths, right-aligned) and whose right end holds **`End tour`** (key `tour_end`) and **`Next`** (key `tour_next`); on the last tip (`Tip 10 of 10`, `workLine`) **`Done`** (key `tour_done`), preceded, while a line about work would still be kept, by the field and **`Save`** (below). Buttons are 12.5 sp bold, accent colour, at least 48 x 40 dp. **`Next` exists only here**: an ordinary one-time hint keeps exactly its own buttons, as the user asked ("only when the user is referring to the hints via tips and not on normal hints view"). A tap on the bubble's body does nothing; it has no text field except the one of the tip about work (next bullet) and no `Edit description`; it dismisses nothing, with the one exception of that tip's `Save`.
- **The tip about work on the tour** (`workLine`, `Tip 10 of 10`; the user, 2026-12-13, about 11:00: "yes add the field and save option there", in answer to the orchestrator's question whether the last tip should carry its field; commit `95b49b9`; the rule for when it does is the orchestrator's design): under the tip's words the bubble shows the one-line field (key `tour_work_line_field`, placeholder `e.g. I run a small catering business`, at most 80 characters, drawn as the one-time hint's field) and its buttons are **`Save`** (key `tour_work_line_save`) then **`Done`** (key `tour_done`), with the caption at the left as on every tip, **while a line would still be kept**: a top-level `Work` folder exists and its description is still the app's starter text (`workTakesALine`; a description of the user's own is never replaced). With a description of the user's own the bubble shows its words and `Done` alone, as before. `Save` cleans the line, puts it into the `Work` folder's description (`… About the job: <the line>. …`, FR11.41), dismisses the one-time hint about work (the question is answered) and moves the tour on, which ends it; with nothing typed it keeps nothing, dismisses nothing and ends the tour. `Done` ends the tour and keeps nothing of what was typed. A tap in the field, and typing, leave the tour where it is. There is no `Not now` and no `Got it` here, and the tip about a folder's description still has no `Edit description` on the tour.
```
┌──────────────────────────────────────────────────┐
│ 💡 What do you do? One line helps Eudae tell your│   ◄── The tip's words
│    work from the rest. ... It stays on this phone│
│ [ e.g. I run a small catering business         ] │   ◄── The field, only while a line would be kept
│ Tip 10 of 10                  [ Save ]  [ Done ] │   ◄── Caption; Save then Done
└──────────────────────────────────────────────────┘
```
```
┌──────────────────────────────────────────────────┐
│ 💡 Two notes about the same thing? Edit, then    │   ◄── The tip's words only
│    Merge.                                        │
│ Tip 8 of 10                [ End tour ] [ Next ] │   ◄── Caption at the left; buttons at the right
└──────────────────────────────────────────────────┘
```
- **Where each tip stands** (the number is the one in the caption; the order is the order the hints are offered, the table above; the place is what the tour uses whatever was dismissed and whatever would make the ordinary hint due):

| Tip | Hint (id) | Tab | Place |
| :--- | :--- | :--- | :--- |
| 1 | `firstThought` | Capture | Directly under the newest listed thought that has its text; when none is listed, at the top of the list area, after the banners (12 dp below the bubble) |
| 2 | `appWasClosed` | Capture | Same as tip 1 |
| 3 | `automaticSynthesis` | Synthesis | Directly under the banner place (where the banner of thoughts that wait stands; where none is there, after the writing-model card when it is shown, else at the head of the list) |
| 4 | `firstNote` | Synthesis | Directly under the first listed note; with no note listed, first in the list |
| 5 | `editHasMore` | Synthesis | First in the list, directly under the bar with `Read \| Edit` |
| 6 | `editOptions` | Synthesis | Directly under the actions of the first listed note when the screen is in Edit mode and that note is open; otherwise directly under the first listed note; with no note listed, first in the list |
| 7 | `folderDescription` | Synthesis | Directly under the first listed note; with no note listed, first in the list |
| 8 | `mergeNotes` | Synthesis | First in the list, directly under the bar |
| 9 | `unreadDot` | Synthesis | Directly under the first listed note (also when that note is already read); with no note listed, first in the list |
| 10 | `workLine` | Synthesis | First in the list, directly under the bar |

- **What happens on the screen when a step starts**: the screen's list scrolls to its top (300 ms) when the tip is on that screen, and the bubble then scrolls itself fully into view once (250 ms); a tip of the other screen shows nothing on this one, and `Next` moves the shell to the other tab. While a tour is on **no ordinary hint is shown or dismissed on either screen** (the one dismissal that happens is the user's own `Save` on the tip about work, which answers that one-time hint), the automatic dismissal of `editHasMore` for a user in Edit mode waits, and the one-hint-per-visit flags of the screens are not touched; when the tour ends the ordinary hints are due as before.
- **What the tour does not do**: it opens no note, does not switch `Read | Edit` and stores nothing of its own (what `Save` on tip 10 keeps is the user's own line); it only selects the tab and scrolls. Putting the screen into Edit mode with a note open would change a stored choice and mark an unread note read, so tip 6 is shown under the first listed note's actions only when the user already has Edit on with that note open, and otherwise under the note's row. Visiting a screen during the tour is a visit like any other: thoughts on screen and open notes become read after their usual moment.
- **Seen on the Android 16 emulator on 2026-12-13, 10:04 to 10:07** (a debug build of the tree that was committed as `71e22ff` a minute later, over the upgrade check's data, by the orchestrator): Tips with its top line and `Show me`; the tour from tip 1 to tip 10 (the Capture tips under the newest thought, the crossing to Synthesis at tip 3, tip 6 under the actions of the open note in Edit mode, `Done` on tip 10); the ordinary hint back after `Done`. On 2026-12-13 from 11:07 to 11:08 (a debug build of the tree committed as `95b49b9`): tip 10 with a `Work` folder already described showed its words and `Done`; on a fresh app it showed the field with `Save` and `Done`, and `I run a bakery` typed and saved ended the tour and Settings then showed `Work` as `… About the job: I run a bakery. …`. **Not seen on the user's phone**, which holds test build `eudae19` (the code of `71e22ff`, installed on 2026-12-13 at 11:03:29 over `eudae18`, data kept), which has the tour without the field of tip 10.
- **Known and left**: an open folder panel is not closed when a step starts; scrolling to the top can drop a pending "note moved" hint; tip 9 sits under the first listed note even when that note is already read (seen on the emulator); Settings opened during a tour leaves the tour on; the one-time hint about work still offers its field when `Work` already has the user's own description, where its `Save` keeps nothing; at text scale 2.0 the caption or the buttons may wrap (no overflow at 360 dp, tested).

### The Card That Asks for Feedback Once (`FeedbackCard`: After 20 Thoughts, on Both Screens, a Field, `Send` and `Not now`; Drawn Like a Hint but Not One; User, 2026-12-13 and 2026-12-14; TASK-161, TASK-164)

**Who decided what.** *The user decided* (2026-12-13, about 16:30, point 8, and about 22:30, point 2): that the app asks for feedback after the first ten to fifteen thoughts, with a field whose words go into the mail draft, drawn "through hints", and that a link to Google Play waits ("we can do the playstore one later"). *The user decided on 2026-12-14* (about 00:00, points 5 and 6): 20 thoughts instead of 15; the card on `Notes` too; never while a thought is being recorded or transcribed ("show after that"). *The orchestrator chose and told the user*: a card in the list rather than a pop-up that interrupts; the first number 15; every word; the field's limits; that `Not now` is final; the top of the list as its place on `Notes`; that the typed words are kept.

```
┌────────────────────────────────────────────────────────┐
│  [#15] ▶                                   ⧉   🗑      │ ◄── the newest listed thought that has its text
│  …its words…                                           │
│ ┌────────────────────────────────────────────────────┐ │
│ │ 💡 How is Eudae working for you? Tell us what to   │ │ ◄── the hints' bubble: accent line, card colour
│ │    fix or add. Send opens your mail app with what  │ │     (`Send` drawn stronger, as a label)
│ │    you wrote.                                      │ │
│ │    ┌────────────────────────────────────────────┐  │ │
│ │    │ What should be better?                     │  │ │ ◄── 1 to 4 lines, then it scrolls; 1,000 characters
│ │    └────────────────────────────────────────────┘  │ │
│ │                                  Send    Not now   │ │
│ └────────────────────────────────────────────────────┘ │
└────────────────────────────────────────────────────────┘
```

- **When**: the phone holds 20 or more thoughts that have their text (15 until 2026-12-14) (a stored thought that was transcribed or written: one that is part of a note counts, and so does one that Synthesis could not write, although the screen lists it under Failed; a recording still being transcribed, or one whose transcription failed, does not count), it was read that the card was not answered before, **no thought is being recorded or transcribed** (a recording is on, one ended less than six seconds ago and may not stand in the queue yet, a recording waits for its text, or a stored thought has no text yet; one that failed does not hold the card back; the card comes back when that is over), no hint of the screen that shows it is due, none was dismissed there in this visit (one bubble per visit, as for the hints), and the tour of the tips is not on. Nothing is shown before the stored answer and the dismissed hints have been read, and nothing when the stored answer cannot be read. An install that already holds 20 thoughts sees it once.
- **Where**: on the first screen in the place of that screen's hint, directly under the newest listed thought that has its text (when a filter leaves no such thought in the list, it is not shown there); on the second screen as the first thing of the list, under the bar with `Read | Edit` and above the banner and the notes, also when there is no note yet. Both screens decide from the same count and the same answer; after `Send` or `Not now` on either it is gone on both.
- **The typed words are kept** while the app runs: one text is the field of the card on both screens, so the words are the same on `Thoughts` and `Notes` and are still there when the card went away for a recording, moved under a newer thought or was scrolled out of sight. A draft that a mail app took clears them. They are not kept when the app is closed.
- **`Send`** (key `feedback_card_send`): opens the phone's mail app with the draft of `Send feedback` (to `hello@hashilabs.org`, subject `Eudae feedback`) whose body is what was typed, trimmed, then an empty line, then the line that names the build. An empty field opens the draft all the same. Once a mail app took the draft the card is gone for good. When none takes it, a floating message says `No mail app found. Write to hello@hashilabs.org`, and the card stays with the typed words, so `Send` can be pressed again.
- **`Not now`** (key `feedback_card_not_now`): the card is gone for good, without any draft. `Send feedback` in Settings stays.
- **A tap on the card** does nothing (a hint is dismissed by a tap; this card is not). The field (key `feedback_card_field`) starts a new line on Enter. What was typed stays when the card is scrolled out of sight and back.
- **It is not a hint**: it teaches nothing, so it is not on the Tips screen, not in the tour (`Tip N of 10` stays ten) and not in the rules for installs that already hold thoughts.
- **The count is live**: when thoughts are deleted and fewer than 20 with their text are left, the card goes again until there are 20. A second tap on `Send` while the draft is being handed over opens no second draft.
- **Known and left**: when the card goes away for a recording, the keyboard closes with it (the words stay); the typed words do not survive the app being closed; the answer is stored after it is taken, so if storing fails the card comes back at the next start of the app.
- **Sandbox**: the entries `Feedback card (after 20 thoughts)` (thoughts and no note, so the app opens on the first screen) and `Feedback card on Notes (after 20 thoughts)` (thoughts and notes, so it opens on the second); in every other entry the card counts as answered. *Seen on the Android 16 emulator in the sandbox on 2026-12-14: the card at the top of `Notes`; words typed there shown on `Thoughts`; the card gone during a recording and back after it with the words. Not seen on the user's phone, nor a real mail app receiving the words.*

### Component Contract & Sandbox
- **Sandbox**: the production app in the preview entry `Hints (a new user: each shows once, the next after it was dismissed)` (`hints`, `PreviewWorldSpec.hints()`): a user who has just begun, with two thoughts waiting (one spoken, one typed), no note, the speech model and the 4B ready, and no hint dismissed (`SynthesisPreviewData.freshUser()`, `PreviewDismissedHintsStore(dismissedAll: false)`); `Synthesize Now` writes the first note and the hints follow one after the other. Since the evening of 2026-12-12 (commit 3447916) the entry's world also reports two thoughts that had waited for the app (`PreviewWorldSpec.waitedWithoutApp`, answered by `PreviewNativeCaptureChannel(waited: 2)`), so that after the first-thought bubble was dismissed and Capture is shown again, the bubble about the app having been closed follows. Every other entry has every hint dismissed, so the sandbox shows the app of a user who has seen them all. `Tips` is reached from the gear of any entry, and since TASK-157 its `Show me` starts the tour there: the production tour runs in this world (`test/previews/preview_hints_test.dart` walks Tips → `Show me` → `Next` across the change from Capture to Synthesis). No hand-made copy exists.
- **Production Target**: `lib/features/hints/` (`domain/hint.dart`, `dismissed_hints.dart`, `existing_install.dart`; `application/hint_store.dart`, `due_hints.dart`, and since TASK-157 `tips_tour.dart` and `hint_placement.dart` (the tour's tip about work also uses `workTakesALine` of `lib/features/synthesis/application/folder_settings.dart`); `presentation/hint_bubble.dart`, `connected_hint_bubble.dart`, `hint_texts.dart`, `tips_screen.dart`, and since TASK-157 `tour_hint_bubble.dart`), `lib/features/capture/application/waited_without_app.dart` (`waitedWithoutAppProvider`, the number the tenth hint depends on) and `lib/features/settings/presentation/tips_link.dart`.
- **Key Parameters**: `HintBubble(text, onDismiss, buttons, field, caption)` is the pure widget (a bubble with no `onDismiss` only shows; on the Tips screen `onDismiss` starts the tour, on the tour's own bubble there is none; `caption` is the tour's `Tip 3 of 10` at the left of the buttons); `ConnectedHintBubble(hint, thoughtsInNote, canMerge, movedToFolder, onDismissed)` adds the words of the hint (`hintText`), the dismissal that is stored, and what `Save` and `Edit description` do. `SynthesisView(hintPlacement: HintPlacement?, hintBubble: Widget?)` places the bubble (before TASK-157 it took `hint: DueHint?`); `TourHintBubble(tip, thoughtsInNote, mergeChipShown)` is the tour's bubble and `tipsTourProvider` holds the tip shown now; `NoteBody(actionsHint:)` carries the one under the actions.
