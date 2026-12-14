---
name: eudaemonia-preview-sandbox
description: Standard Operating Procedure (SOP) for the Flutter Code-as-Design UI/UX component sandbox in previews/, which runs the production screens of lib/ on mock data and in-memory stand-ins, keeps pure presentational widget contracts, and holds design mocks of stages that are not built before they are promoted to production in lib/.
---

# Eudae UI/UX Component Sandbox (Flutter Code-as-Design)

This skill governs the UI/UX modification, redesign, and rapid prototyping lifecycle in the Eudae codebase. It enforces an architectural separation between exploratory UI iteration and production code.

**What the sandbox is (owner's decision 2026-12-08)**: `previews/` runs the production app of `lib/` (the navigation shell, Capture, Synthesis, Settings, the search, the model setup and the introduction) under Riverpod provider overrides. There are no hand-made copies of production screens: a copy drifts from the app within a week ("The UI is all mix and match of old and new UI"). What `previews/` holds is the phone the app believes it runs on (stand-ins and mock data), a thin gallery strip, and design mocks of screens that are not built.

---

## 1. Core Architectural Guardrails

### A. Strict Sandbox Isolation (`previews/`)
- All exploratory UI/UX design, visual redesigns, mock data experiments, and layout modifications requested by the user **must take place in `previews/`** (design mocks of screens that are not built) **or on the production widget in `lib/`, seen through the preview app** (a screen that exists is never copied into `previews/`; see Section 3, Step 2).
- **Never introduce prototype boilerplate, mock datasets, or preview scenario switchers into production (`lib/`)**. Mock data, stand-ins and the gallery live only in `previews/`.
- **Nothing from `previews/` is imported by `lib/`.** Only `previews/` itself and the tests under `test/previews/` import from it.
- The preview has no scenario switcher inside an entry (owner, 2026-12-08: "there is an additional tab select widget saying 'many notes', 'open(read)', 'edit mode' and 'folder panel'. remove that. it's unnecessary."): a state is reached the way a user reaches it, by tapping in the app.

### B. Pure Presentational Widget Contract
- Presentational widgets in `lib/` must remain pure: accept primitive models/values and callback closures.
- **Never** make direct calls from presentational widgets to native platform channels (`MethodChannel`), local databases (`Isar`), or heavy AI models (`sherpa_onnx`, `llama_cpp_dart`).
- This guarantees widgets can be rendered, tested, and hot-reloaded instantly in `previews/` without booting backend services or native dependencies.

### C. Nothing Real Is Touched (Stand-Ins for Every Service)
- No native service, model, microphone, database (Isar), shared preferences, file or network is touched by a preview. Every service of the production app that would reach the phone is replaced in `PreviewWorld.overrides` (`previews/preview_world.dart`) by an in-memory stand-in from `previews/preview_fakes.dart` (the recorder, the capture inbox, the transcription queue, the model files and downloads, the synthesis run, permissions, telemetry, the link opener, the logger) or `previews/preview_stores.dart` (the settings stores: folders, models, introduction, synthesis, view preferences, backup, recording retention). The production notifiers and screens run on them unchanged.
- A stand-in of a service with a lifecycle throws when used before it is set up, like the real one; a stand-in is a contract-enforcing double, not a stub that accepts anything.
- **When `lib/` gains a service that reaches the platform, or a store that reads or writes a file or shared preferences, the same change adds its override to `PreviewWorld.overrides` and its stand-in to `previews/`**, and a test under `test/previews/` proves the preview still touches nothing (`preview_next_release_test.dart` is the model: the shared preferences stay empty, no prompt reading is kept or deleted).
- A preview is never run on the phone that holds the real notes: a debug install replaces the installed app (same application id and debug key; TASK-142, 2026-12-08, the preview build was installed over the test build).

---

## 2. Directory Layout

```
previews/
├── main_preview.dart          # Standalone launcher: flutter run -t previews/main_preview.dart -d macos
├── main_store_screenshots.dart # Launcher for the store listing's pictures: the store_listing entry alone, no strip (skill eudaemonia-store-release)
├── store_listing_data.dart    # The one example of those pictures, built from the introduction's example (never a second data set)
├── preview_gallery.dart       # Thin strip (the menu of entries) over one entry in a phone-wide column; runs an entry in its own world
├── preview_entries.dart       # The entries: PreviewEntries.production (screens in lib/), then PreviewEntries.designMocks
├── preview_world.dart         # PreviewWorldSpec (the phone the app runs on) and PreviewWorld (the ProviderContainer with every override)
├── preview_fakes.dart         # In-memory stand-ins for every service that would reach the phone
├── preview_stores.dart        # In-memory stand-ins for the settings stores (no shared preferences)
├── synthesis_preview_data.dart# Mock thoughts, notes, queue and two-level folders: production models, dated relative to today
├── design_mocks_page.dart     # Page of the design mocks (not built): Insights and Action tabs
├── mock_data.dart             # Typed mock data of the design mocks ONLY (Insights, Action)
└── screens/                   # Design mocks of screens that are not built
    ├── insights_screen_preview.dart
    └── action_screen_preview.dart
test/previews/
├── preview_test_harness.dart  # pumpPreview (360 dp phone), settle, pickEntry, leavePreview, loadPhoneFonts
├── preview_gallery_test.dart  # every entry opens on a 360 dp phone without a framework error; entries start as new
├── preview_entries_test.dart  # Settings, model setup, first launch and design mocks entries
├── preview_app_test.dart      # the app entry: shell, Capture, Synthesis and the screens they open
├── preview_fakes_test.dart    # the stand-ins keep the contract of the services they replace
├── preview_mock_data_test.dart# the mock data and the world (design mocks data, SynthesisPreviewData, model scenarios)
├── preview_next_release_test.dart  # the world touches no shared preferences and no file, whatever lib/ gains
└── two_level_folders_preview_test.dart  # the two folder levels on the mock folders, the panel and Settings
```

- The gallery's strip (`PREVIEW  <entry> ▾`) is the only thing in `previews/` that is drawn by hand. Its menu lists `IN THE APP` (the production entries) and, apart, `NOT IN THE APP YET` (the design mocks).
- `PreviewEntry(id, label, world, app)`: `world` is the phone the app runs on (null for an entry that needs no app services, the design mocks); `app` builds a whole `MaterialApp`. Leaving an entry throws its world away, so every visit starts as new.
- `PreviewWorldSpec` has the factories `populated()` (thoughts and notes, speech model and the 4B writing model ready), `firstLaunch` (a fresh install: introduction first, then an empty app) and `modelSetup(scenario)` (one of `PreviewModelScenario.all`). Added on 2026-12-12 (Round 8): `synthesisRun()` (the populated app held at one moment of a Synthesis run, `Writing note 2 of 3`: a `PreviewFrozenRun` sets `synthesisProgressProvider` and a fixed clock through `synthesisRunClockProvider`, so the elapsed time shown stays the same), `modelSetupReading()` (the model setup screen held while the app reads its instruction texts into the 4B) and `hints()` (a new user's app with no hint dismissed, so each hint shows once and the next one after it was dismissed; since TASK-154 it also reports 2 thoughts that had waited for the app, `PreviewWorldSpec.waitedWithoutApp`, so the hint about the app having been closed can be seen on Capture after the first-thought hint).
- The production entries today (`PreviewEntries` ids): `app`, `synthesis_run`, `hints`, `first_launch`, `model_setup_<n>` for each scenario and `model_setup_reading`; then `design_mocks`. A state that needs time to reach in the real app (a run in progress, a preparation) gets its own entry with a world frozen at that moment; it is never a switch inside another entry (Guardrail A).

---

## 3. The 5-Step Prototyping & Promotion Workflow

```mermaid
flowchart LR
    A["1. Update Mock Data (synthesis_preview_data.dart / mock_data.dart)"] --> B["2. Change the production widget, or draw a design mock in previews/screens/"]
    B --> C["3. Interactive Review (flutter run previews)"]
    C --> D["4. 360dp Layout & Widget Test (test/previews/)"]
    D --> E["5. Approval, then promote a design mock to lib/ & Wire Riverpod"]
```

### Step 1: Update Mock Data
- When a new UI feature or state is needed (e.g. a new folder level, a new note form, new status colors), add it to the mock data of the screen's world: typed **production models** with deterministic values in `previews/synthesis_preview_data.dart` (`SynthesisPreviewData`: thoughts, notes, queue, folders), or a new `PreviewWorldSpec`/`PreviewModelScenario` when the phone's state is what changes.
- `previews/mock_data.dart` is for the **design mocks only** (Insights and Action). Nothing that a screen of `lib/` shows may come from it.
- Verify the data in `test/previews/preview_mock_data_test.dart` (and, for the two folder levels, `two_level_folders_preview_test.dart`). The mock data must hold only what the app offers: `preview_next_release_test.dart` checks that every mock folder defaults to a style the pickers offer.

### Step 2: Change the Screen
- **A screen that exists in `lib/`**: there is no copy to prototype in. Change the production widget (a pure presentational widget fed by values and callbacks, Section 1.B); the preview shows it at once and hot reloads. Never add a preview-only branch, flag or mock constant to the production widget.
- **A screen that is not built**: draw a design mock as a widget under `previews/screens/` on `mock_data.dart`, add it as a tab of `design_mocks_page.dart` (it appears under the entry `Design mocks (not built)`), and keep it apart from the entries of screens that exist. A design mock is not an entry of `PreviewEntries.production`.
- **A new entry for a screen that exists**: add a `PreviewEntry` to `PreviewEntries.production` in `previews/preview_entries.dart` (`world:` the `PreviewWorldSpec` it needs, `app:` the whole app or the production screen in a `MaterialApp` with the app's theme). The menu row gets the key `preview_entry_<id>` automatically.
- The theme is the app's own (`AppTheme`); there is no preview theme. Tokens come from `lib/features/theme/`.
- Add descriptive `Key` annotations to interactive buttons, dropdowns, and cards (e.g., `Key('merge_button_$cleanSeq')`). In a design mock keep actions self-contained with mock callbacks and local `setState` state transitions.

### Step 3: Interactive Visual Verification
Launch the standalone preview runner on the Mac:
```bash
~/flutter/bin/flutter run -t previews/main_preview.dart -d macos
```
- The project has a macOS target and **no web target** (do not run it in Chrome). An Android emulator also works. **Never run it on the phone that holds the real notes** (Section 1.C).
- Validate layout aesthetics, tap responses, animations, and zero-suppression badges.

### Step 4: Narrow Viewport & Widget Testing
Add or extend tests in `test/previews/`, using `preview_test_harness.dart` (`pumpPreview` opens the gallery on a 360 dp phone; `settle` lets time pass in small steps, because the app has animations that never end and `pumpAndSettle` would never return; `loadPhoneFonts` in `setUpAll` makes text measure as on a phone; `leavePreview` ends the world so no timer outlives the test):
- Verify the entry renders without framework assertions (`preview_gallery_test.dart` already opens **every** entry of `PreviewEntries.all` on a 360 dp phone, so a new entry is covered at once).
- Verify actions (tap, dropdown select, modal open/close, edit text, delete) on the production screen, with its real keys and wording.
- Explicitly test on 360dp mobile viewport to guarantee 0 `RenderFlex` overflows:
  ```dart
  tester.view.physicalSize = const Size(360 * 2, 800 * 2);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(() => tester.view.resetPhysicalSize());
  ```
- Production widget tests of a changed screen belong under `test/features/<feature>/`, as before.

### Step 5: Approval and Promotion to Production (`lib/`)
- A change to a screen that exists is already in `lib/`: the user's look at it in the preview is the approval before the task is closed (TASK-142 waited for exactly that look).
- A **design mock** is promoted once visually approved by the user:
  1. Build the presentational widget in `lib/features/<feature>/presentation/`.
  2. Connect Riverpod state notifiers/providers for real runtime data.
  3. Keep production models clean without prototype mock fixtures.
  4. Add production widget tests under `test/features/<feature>/`.
  5. Add its `PreviewEntry` to `PreviewEntries.production` (with the stand-ins its services need, Section 1.C), and remove the design mock, its tab in `design_mocks_page.dart` and its data in `mock_data.dart` together with their tests.
