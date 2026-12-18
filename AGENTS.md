# AGENTS.md — Eudae Guidelines & Developer Contract

> This document defines the operating guidelines, core invariants, architectural guardrails, and context router for AI agents working in the **Eudae** codebase. It adheres to open agentic standards (Linux Foundation / AAIF), prioritizing high-level contracts and non-negotiable invariants over brittle implementation details.

---

## 1. Prime Directive: Critical Thinking & Anti-Regression Discipline

All AI agents working on Eudae must operate under strict engineering rigor:

### A. Anti-Regression & Verification Mandate
- **Never Silently Drop Context or Contracts**: When refactoring code, migrating architectural guidelines, or updating skills/documentation, **never omit, drop, or soften existing rules, historical edge cases, or verification criteria**. A regression or dropped invariant during migration is a major red flag.
- **Audit Diffs Before Concluding**: Always run `git diff` to verify that no intended behavior, test contract, or guardrail was accidentally deleted or weakened.
- **Verify All Claims**: Never mark a task `[x]` or claim a fix works without running the exact test and static analysis commands to prove it.
- **No Removal Without the User's Decision**: Never remove, hide or downgrade a user-visible feature or control — including one that turns out to be a mock with no backend — without asking the user first; report it and offer to make it real. Mentioning the removal in a report afterwards is not consent.
- **Tests Are Contracts, Not Obstacles**: A test that asserts user-visible behaviour may be deleted or have its assertion changed only when a recorded user decision changes that behaviour (cite it in `TASKS.md`). When a test blocks a change, stop and question the change before touching the test. Briefs to subagents must forbid weakening existing assertions unless they quote such a decision.

### B. Independent Critical Thinking & Intellectual Honesty
- **Autonomous Rigor (Self-Directed Critical Thinking)**: Critical thinking applies at all times, including when the agent is reasoning, planning, or working autonomously without explicit user steering. Never default to shallow assumptions, convenient shortcuts, or unexamined first ideas. Actively stress-test your own designs, code changes, and refactoring proposals against edge cases, failure modes, mobile resource constraints, and system invariants before executing.
- **Do Not Simply Agree with the User**: Do not be a passive "yes-agent". If the user proposes an architecture, UX pattern, or optimization that introduces technical debt, violates system invariants (e.g. latency budgets, mobile RAM ceilings, single-folder discipline), or risks regressions, **think through the solution independently**.
- **Provide Unbiased Analysis with Pros & Cons**: Present objective, reasoned technical trade-offs, state the risks and failure modes clearly, and recommend the best engineering path forward before executing.

### C. First-Principles Architecture & Overcoming the Minimal-Diff Trap
AI agents naturally suffer from the **"Minimal-Diff" Bias (Structural Timidity)**: the subconscious tendency to squeeze new concepts into existing classes, sections, or files to minimize diff size. This is a severe anti-pattern that introduces structural technical debt.

To maintain world-class engineering rigor, every agent must adhere to these structural laws:

1. **First-Principles Decomposition over Historical Analogy**:
   - When evaluating code, state providers, or documentation, never reason by historical accident (e.g. *"Subsystem G already handles UI, so let's put the sandbox there"*, or *"Service X handles audio, so let's add playback there"*).
   - Deconstruct the problem into its fundamental, irreducible, orthogonal concerns before designing solutions. Re-derive the optimal structure from first principles.

2. **Contract Invariance vs. Structural Courage**:
   - Anti-regression applies strictly to **behavioral contracts, user requirements, and test assertions**—it does **never** apply to obsolete structural containers.
   - Never compromise clean architecture just to produce a smaller git diff. When structural boundaries are leaky, refactor the containers boldly while keeping 100% of the behavioral contracts green.

3. **The "Split-Smell" Razor (Zero-Hybrid Containers)**:
   - Every container (top-level document heading, Dart class, Kotlin service, Riverpod provider) must have a single, orthogonal responsibility.
   - If a proposal requires internally bifurcating a container (e.g. *"Subsystem G will handle both production UI and sandbox previews"*, or *"Service X will handle both recording and playback"*), **that container is mathematically proven to be too coarse**. Elevate those concerns to independent, top-level entities immediately.

4. **Universal Parity Across Code, State, and Documentation**:
   - In **Dart/Kotlin Code**: Reject bloated classes. Create dedicated single-purpose services with explicit dependency injection.
   - In **Riverpod State**: Keep providers granular. Never mix transient UI interaction state with persistent domain models.
   - In **Documentation**: Maintain 1:1 structural parity with physical reality (e.g. `lib/` vs `previews/` mapped to separate top-level sections). Never mix runtime truth with forward-looking design proposals.

---

## 2. Project Overview & Tech Stack

Eudae is an on-device, zero-friction, voice-first thought capture system for Android. It captures fleeting thoughts instantaneously via physical hardware buttons, enqueues audio without blocking the user, transcribes speech on-device, and categorizes thoughts locally.

- **Frontend**: Flutter / Dart (State management: Riverpod)
- **Native Android**: Kotlin (native capture core that records from the notification, the home-screen widget and the in-app button; Foreground Service for process keep-alive; the Accessibility Service for the volume-button trigger is parked until after the first public release)
- **Native iOS (branch `ios`, user decision 2026-12-18; checked in the simulator and, for the model path, on one iPhone since 2026-12-19; not part of any release)**: Swift (native capture core and playback in the local package `packages/eudae_ios`; llama.cpp as an embedded framework in `packages/eudae_llama_apple`). The invariants of Section 4 apply to it as written; what has no iOS mechanism yet is listed in `PRODUCT_SPEC.md` Section 5 **R-iOS**
- **On-Device AI**: Local Speech-to-Text (STT) and Large Language Model (LLM) inference runtimes
- **Persistence**: Local database (Isar, via the maintained `isar_community` fork) & file storage

---

## 3. Essential Commands & Verification Loop

Always use these exact CLI commands to build, test, and verify changes.

### Testing Commands
- **Run all Flutter tests**:
  ```bash
  ~/flutter/bin/flutter test
  ```
- **Run a single test file**:
  ```bash
  ~/flutter/bin/flutter test test/path_to_test.dart
  ```
- **Run native Android unit tests**:
  ```bash
  cd android && ./gradlew :app:testDebugUnitTest
  ```
- **Run native iOS unit tests (the Swift capture rules, on the Mac, no simulator needed)**:
  ```bash
  cd packages/eudae_ios/ios/eudae_ios && swift test
  ```
- **Build and start the app in the iPhone simulator** (never more than one build at a time in a worktree; steps in `IMPLEMENTATION.md` 5.A):
  ```bash
  ~/flutter/bin/flutter build ios --simulator --debug
  ```

### Static Analysis & Quality Gate
- **Analyze Dart code**:
  ```bash
  ~/flutter/bin/dart analyze
  ```
  *Standard*: All code contributions must achieve **0 errors** and **0 warnings**.

### UI/UX Component Sandbox
- **Run UI/UX preview sandbox (isolated from backend services)**:
  ```bash
  ~/flutter/bin/flutter run -t previews/main_preview.dart -d macos # macOS desktop (no web target) or an Android emulator, never the phone with real notes
  ```

---

## 4. Core Architectural Invariants (Non-Negotiable Guardrails)

Future agents may evolve algorithms, models, and UI screens, but must **NEVER** compromise the following system invariants:

### A. Zero-Latency Capture (<5ms)
- Pressing the hardware trigger to start or stop recording must feel instantaneous to the user.
- Enqueue audio and dismiss the recording UI indicator immediately.
- Recording start/stop must **never** block on model loading, disk conversion, or AI inference.

### B. Hardware Button & Audio Safety
> **First public release (2026-11-26)**: the volume-button trigger is parked (`android/app/src/parked/hardware_trigger/`, `PRODUCT_SPEC.md` Section 5 R1). *Pass-Through* applies again when it returns; *Native Haptics* and *No Rogue Launches* apply now to every capture trigger: haptics fire in the native capture core, and no service or receiver ever starts an activity — a capture never brings the app to the front or shows it over the lock screen.
>
> **Written notes (user decision 2026-11-28)**: the pen on the notification and on the widget opens `WriteNoteActivity`, a small native compose window, directly from the user's tap (`PendingIntent.getActivity`). It is the one exception and it is narrow: it is never started by a service or receiver, it runs in its own task so the main app is not brought to the front, and it saves without a Flutter engine. A voice capture still opens nothing. **Over the lock screen (user decisions 2026-12-02 and 2026-12-04, replacing "not shown over the lock screen")**: the compose window is the only screen with `showWhenLocked`. On the lock screen it is opened by the notification's own tap (Android asks for unlock before any button inside a notification); while the phone is unlocked the notification opens no window and writing there is the inline field. There it only takes text in: it never shows a stored note or a draft typed while the phone was unlocked, refuses to paste while locked, and never stays open in the background. Anything new shown over the lock screen must keep to the same rule and needs the user's decision. The expanded notification also offers Android's inline field (user decision 2026-11-29): what is typed there goes to a receiver that only saves it; that opens no window at all.

- **Pass-Through**: Standard volume adjustment (single clicks, continuous holds) must pass through to system audio transparently. Avoid runaway volume loops or unhandled key consumption.
- **Native Haptics**: Trigger haptic feedback must execute directly in Android native code upon event confirmation. Never defer haptics across asynchronous bridges.
- **No Rogue Launches**: Background hardware interceptors must never launch activities directly from the background; dispatch events via intent broadcasts.

### C. Mobile Memory & Resource Management
- Mobile RAM is severely constrained (~1.6 GB+ for AI models). Unmanaged models risk triggering Android Low Memory Killer (LMK) kills or system blackouts.
- **On-Demand Loading & Inactivity Eviction**: Heavy models must be evicted from memory when idle for a configurable period, returning baseline memory footprint to <60 MB.
- **Sequential Loading**: When loading multiple models, load them sequentially rather than concurrently to prevent peak memory allocation spikes.
- **No Orphaned Models (2026-11-28)**: the capture service keeps the process alive after the app's screen is gone. Memory held by a model must never remain in a process that can no longer use or unload it: Back sends the app to the background instead of destroying its engine, and every worker that holds a model frees it when the isolate that owns it exits (`IMPLEMENTATION.md` 1.D, Chronicle #43). Anything new that loads a model in a worker must honour both.
- **Stateless Inference**: A turn's result must never depend on earlier turns. Within one synthesis run the model's cached reading of an identical prompt start (the fixed instructions) may be reused; nothing of an earlier turn's thoughts or replies is kept. All inference context and KV cache allocations are released when the run ends or is preempted. **Between runs (user decision 2026-12-07)** one thing may be kept: the reading of text the synthesis layer has declared as fixed instructions, as files in the app's cache directory within a size limit. Never a thought, a note or a reply, and a restored reading must be exactly what a cold reading computes (`IMPLEMENTATION.md` 4.D).

### D. Background Reliability
- Reliable background operation requires both Accessibility Service (button interception) and Battery Optimization Exemption (`REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`). *First public release (user decisions 2026-11-26)*: neither is requested — the Accessibility Service is parked and the battery exemption is removed (Google Play restricts it). Capture relies on the microphone and notification permissions and on the foreground service (which runs at all times only while the user keeps `Keep capture ready in the background` on, user decision 2026-12-04; off, it runs for the length of a recording); processing with the screen off relies on that service plus a bounded wake lock; a recording must be saved even when no Flutter engine is alive.
- Keep-alive foreground services must be used responsibly to prevent OS hibernation without draining unnecessary battery.

---

## 5. Operational Boundaries (Always / Ask First / Never)

### Always
- Write unit or widget tests for every functional change (Test-Driven Development).
- Verify tests and static analysis (`flutter test`, `dart analyze`) pass with 0 errors before concluding.
- Consult and update [`TASKS.md`](file:///Users/harshmavani/Documents/Eudemonia/TASKS.md) when picking up or finishing tasks.
- Look at every UI/UX change in the isolated `previews/` sandbox before calling it done: since 2026-12-08 the sandbox runs the production screens of `lib/` on mock data (user decision: no hand-made copies of screens that exist), so a change to an existing screen is made on its production widget and checked there. A screen or stage that does not exist yet is first prototyped as a design mock in `previews/` (`Design mocks (not built)`) and promoted to `lib/` when approved. Never run the previews on a phone that holds real notes: the build has the app's own id and replaces the installed app.
- Provide failure isolation: if one queued item fails, log the error, mark it failed, and continue processing remaining items.
- Use resilient, synchronous state providers (like Riverpod `NotifierProvider`) for values required by new subscribers, avoiding raw broadcast streams that drop past events.
- **Update [`IMPLEMENTATION.md`](file:///Users/harshmavani/Documents/Eudemonia/IMPLEMENTATION.md)** whenever you refactor, optimize, or alter any subsystem to keep the living blueprint synchronized.

### Ask First
- Adding external cloud/network services (Eudae is fundamentally an on-device, local-first system).
- Changing database schemas or underlying persistence engines.
- Introducing large third-party native C++ libraries or framework dependencies.

### Never
- **Never invent requirements not grounded in [`PRODUCT_SPEC.md`](file:///Users/harshmavani/Documents/Eudemonia/PRODUCT_SPEC.md).**
- **Never create tasks for features defined as out-of-scope in [`PRODUCT_SPEC.md#b-out-of-scope-explicit-non-goals-for-v10`](file:///Users/harshmavani/Documents/Eudemonia/PRODUCT_SPEC.md#b-out-of-scope-explicit-non-goals-for-v10).**
- Never block the UI thread on AI inference or heavy I/O operations.
- Never wrap `ListTile` directly inside a decorated container without a `Material` ancestor (violates Material ink splash contracts).
- Never commit prototype boilerplate, mock preview data, or scenario switchers into `lib/`.
- Never hardcode machine-specific paths or commit API secrets.

---

## 6. Tri-Tier Agentic Architecture & Context Router

To maintain context precision and prevent token exhaustion, Eudae uses a **Tri-Tier Agentic Architecture**:

```mermaid
flowchart TD
    subgraph Tier1["Tier 1: Global Constitution (Always Loaded)"]
        A["AGENTS.md (Invariants, Tech Stack, Prime Directive, Router)"]
    end
    subgraph Tier2["Tier 2: Declarative Reference (Read on Demand via Line Ranges)"]
        B["PRODUCT_SPEC.md (Requirements & PRD)"]
        C["UX.md (Design System & Contracts)"]
        D["IMPLEMENTATION.md (Living Architectural Blueprint)"]
        E["TASKS.md (Active Milestone Backlog)"]
        F["TASKS_archive.md (Historical Completed Tasks)"]
    end
    subgraph Tier3["Tier 3: Procedural Capabilities (Skills - Executed on Demand)"]
        G[".agents/skills/eudaemonia-quality-gate/SKILL.md"]
        H[".agents/skills/eudaemonia-preview-sandbox/SKILL.md"]
        I[".agents/skills/eudaemonia-task-lifecycle/SKILL.md"]
        J[".agents/skills/eudaemonia-context-reading/SKILL.md"]
        K[".agents/skills/eudaemonia-store-release/SKILL.md"]
    end
    Tier1 --> Tier2
    Tier1 --> Tier3
```

### A. Declarative Document Router
When an agent or developer requires domain context, route inquiries to the specific document using dynamic wildcard outline searches:

| Domain | File | Primary Responsibility | Reading Guideline |
| :--- | :--- | :--- | :--- |
| **Product Requirements & PRD** | [`PRODUCT_SPEC.md`](file:///Users/harshmavani/Documents/Eudemonia/PRODUCT_SPEC.md) | User personas, functional requirements (FR), non-goals, and roadmap. | **Wildcard outline search mandatory** (`grep -E -n "^#{2,4} " PRODUCT_SPEC.md`). |
| **UI/UX Design Contracts** | [`UX.md`](file:///Users/harshmavani/Documents/Eudemonia/UX.md) | Component contracts, theme tokens, ASCII wireframes, layout rules, and accessibility standards. | **Wildcard outline search mandatory** (`grep -E -n "^#{2,3} " UX.md`). |
| **Subsystem Architecture** | [`IMPLEMENTATION.md`](file:///Users/harshmavani/Documents/Eudemonia/IMPLEMENTATION.md) | Production subsystems (`lib/`), sandbox architecture (`previews/`), bugfix chronicle, target blueprints, and the iOS native layer as built (`ios/`, `packages/`; Section 5). | **Wildcard outline search mandatory** (`grep -E -n "^#{2,3} " IMPLEMENTATION.md`). |
| **Active Task Backlog** | [`TASKS.md`](file:///Users/harshmavani/Documents/Eudemonia/TASKS.md) | Atomic tasks for active and upcoming milestones, spec anchor links, and verification criteria. | Read active milestone at top of file. |
| **Completed Task Archive** | [`TASKS_archive.md`](file:///Users/harshmavani/Documents/Eudemonia/TASKS_archive.md) | Historical task records (Milestones 1–7) and completed test coverage logs. | Consult only when auditing historical test coverage. |

> [!IMPORTANT]
> **Mandatory Line-Range Reading & Wildcard Heading Search Rule**:
> Large documentation files contain 300 to 800+ lines. **Never read whole files in a single tool call.** Agents **must** first run a dynamic wildcard heading search (`grep -E -n "^#{2,4} " <file>`) to generate the real-time outline with line numbers, and then read only the relevant line range using `read_file(StartLine, EndLine)`. Refer to the [`eudaemonia-context-reading`](file:///Users/harshmavani/Documents/Eudemonia/.agents/skills/eudaemonia-context-reading/SKILL.md) skill.
> 
> **Descriptive Semantic Headings Rule**:
> When creating or updating any heading (`##`, `###`, `####`), the title **must explicitly describe the domain, capabilities, and concepts covered**. Never use vague single-word headings (e.g. use `### D. AI Model Lifecycle & Memory Management (Sequential Loading, Inactivity Eviction & <60MB Baseline)` instead of `### D. Models`).

### B. Procedural Skills Router (`.agents/skills/`)
When executing operational engineering procedures, activate the dedicated skill:

1. **Verification & Testing**:
   - **Skill**: [`.agents/skills/eudaemonia-quality-gate/SKILL.md`](file:///Users/harshmavani/Documents/Eudemonia/.agents/skills/eudaemonia-quality-gate/SKILL.md)
   - *Use when*: Validating changes, running static analysis, or verifying 360dp narrow viewport constraints before marking tasks complete.
2. **UI/UX Component Sandbox (Flutter Code-as-Design)**:
   - **Skill**: [`.agents/skills/eudaemonia-preview-sandbox/SKILL.md`](file:///Users/harshmavani/Documents/Eudemonia/.agents/skills/eudaemonia-preview-sandbox/SKILL.md)
   - *Use when*: Changing any screen, UI component, or modal (to see the production widget in the sandbox), adding a preview entry or a fake, or prototyping a screen that is not built yet before promoting it to `lib/`.
3. **Task Lifecycle & TDD Engineering**:
   - **Skill**: [`.agents/skills/eudaemonia-task-lifecycle/SKILL.md`](file:///Users/harshmavani/Documents/Eudemonia/.agents/skills/eudaemonia-task-lifecycle/SKILL.md)
   - *Use when*: Creating new tasks, picking up `[ ]` tasks, enforcing Red-Green-Refactor, writing contract-enforcing test doubles, and updating `IMPLEMENTATION.md`.
4. **Context Optimization & Targeted Reading**:
   - **Skill**: [`.agents/skills/eudaemonia-context-reading/SKILL.md`](file:///Users/harshmavani/Documents/Eudemonia/.agents/skills/eudaemonia-context-reading/SKILL.md)
   - *Use when*: Querying large documentation files dynamically while preserving the LLM context window.
5. **Store Release (Captured Screens, Framed Store Pictures, Store Text, Release Notes, App Bundle & Release Sheet)**:
   - **Skill**: [`.agents/skills/eudaemonia-store-release/SKILL.md`](file:///Users/harshmavani/Documents/Eudemonia/.agents/skills/eudaemonia-store-release/SKILL.md)
   - *Use when*: Preparing a new version for Google Play: capturing the app's screens from an emulator and framing them into the store listing's pictures by the design principles in `business/launch/releases/STORE_PICTURE_PRINCIPLES.md`, checking the store text and the pictures' headlines against the code, writing the release notes, building and checking the signed bundle, and writing the release sheet in `business/launch/releases/<version>/`.

### C. Business Strategy Router (`business/`, Separate Contract for Market, Pricing & Distribution Work)
Business work (competitors, positioning, pricing, distribution, platform risk) is governed by its own contract, [`business/AGENTS.md`](file:///Users/harshmavani/Documents/Eudemonia/business/AGENTS.md), which extends Section 1 of this file. Business agents read only `PRODUCT_SPEC.md`, `UX.md` and `business/`; they never read code or engineering documents and never edit the product specification. One folder under `business/` is written by engineering (user decision 2026-12-14, because the store pictures need the app to be built and run): `business/launch/releases/<version>/`, the pictures and the release sheet of each Google Play release, made by the skill `eudaemonia-store-release`, with the design principles of the pictures beside them (`business/launch/releases/STORE_PICTURE_PRINCIPLES.md`, user request 2026-12-15); the business workstream reads it and keeps the marketing wording. A business agent starts with `business/AGENTS.md`, then the **Active Handoff** block in `business/BUSINESS_LOG.md`. Subagents: `eudaemonia-market-researcher` (gathers sourced facts) and `eudaemonia-fact-checker` (verifies them independently).

---

## 7. High-Level Project Structure

```
lib/
├── core/                # Core utilities, logging, shared database
├── features/
│   ├── ai_processing/   # STT, LLM inference, model lifecycle & queues
│   ├── capture/         # Native capture channel, inbox ingestor, capture controller, written notes, recording retention & capture screen
│   ├── home/            # Navigation shell (top row, bottom row of capture & search bubbles; Capture & Synthesis in the first release) & pipeline HUD
│   ├── notes/           # Note models, repositories & database storage
│   ├── search/          # Plain-text search across thoughts and notes (pure matcher & results page)
│   ├── synthesis/       # Synthesis sessions, persistence & screen
│   └── settings/        # Permissions, diagnostics, system telemetry & configuration
previews/                # Isolated UI/UX Component Sandbox (0 prod boilerplate)
├── main_preview.dart    # Standalone launcher: flutter run -t previews/main_preview.dart -d macos
├── main_store_screenshots.dart  # Launcher for the store listing's pictures: one entry, no gallery strip (emulator only)
├── store_listing_data.dart      # The one example of those pictures, built from the introduction's example
├── preview_*.dart       # Gallery strip, entries, mock world (provider overrides), in-memory fakes & stores
├── synthesis_preview_data.dart  # Mock thoughts, notes & two-level folders (production models)
├── mock_data.dart       # Mock data of the design mocks only
└── screens/             # Design mocks of stages not built (Insights, Action)
.agents/
└── skills/              # Model-agnostic procedural skills & standard operating procedures
android/
├── app/src/main/kotlin/ # Native capture core, foreground service, notification & home-screen widget
└── app/src/parked/      # Not compiled: the volume-button trigger and its Accessibility service
ios/                     # The iOS app shell (Runner): Info.plist, app delegate; plugins come in as Swift packages, no CocoaPods
packages/
├── eudae_ios/           # iOS only: Swift capture core (EudaeCore rules, tested with swift test) & the plugin with the microphone, playback and channels
└── eudae_llama_apple/   # iOS only: llama.xcframework plus the one-line source target Flutter needs, no logic (built by tool/build_llama_ios.sh)
tool/                    # Build scripts and labs (llama.cpp builds, model and prompt labs, the decisions page)
└── store_release/       # Captures the store listing's screens from an emulator; frames/ composes the framed pictures (skill eudaemonia-store-release)
test/                    # Unit, widget, and architecture tests mirroring lib/
```

---

## 8. Detailed Technical Reference & Evolution History

> [!IMPORTANT]
> **`IMPLEMENTATION.md` is a Living Blueprint, Not Absolute Dogma**:
> Treat [`IMPLEMENTATION.md`](file:///Users/harshmavani/Documents/Eudemonia/IMPLEMENTATION.md) as a point-in-time snapshot of the codebase, not an immutable truth set in stone. When touching any subsystem, **always question existing patterns, audit them, and seek to improve them** to meet new requirements rather than accepting legacy choices as rigid constraints. When you make changes to a subsystem, you **must** update [`IMPLEMENTATION.md`](file:///Users/harshmavani/Documents/Eudemonia/IMPLEMENTATION.md) to keep the documentation aligned with the active codebase.

---

## 9. Delegated Agent Workflow, Token Economy & Context Hand-off

When a session orchestrates subagents (definitions in `.claude/agents/`):

- **Roles**: The orchestrator designs each change, writes a narrow brief with decisions already made, reviews the returned diff (never just the summary), and owns documentation, git and all communication with the user. `eudaemonia-implementer` writes code and tests. `eudaemonia-verifier` runs the gate read-only. `eudaemonia-release-preparer` does the mechanical part of a store release by the skill `eudaemonia-store-release` (the captures and the framed pictures, the store text check, the release notes, the release sheet); it is the only subagent that may act on a device (install, tap, clear an app's data), **on an emulator only and only through `tool/store_release/capture_store_screenshots.py`**, which refuses a phone; it may start that emulator, and it never runs `adb` itself (user request 2026-12-14; the verifier, when asked, only reads from a device); the signed bundle stays with the orchestrator. Verification must be independent of the agent that wrote the code.
- **Escalation**: If a delegated piece is not correct after two attempts, the orchestrator finishes it directly.
- **Token Economy**: Do not delegate a handful of edits; do not run agents in parallel on overlapping files; measure before optimizing; keep replies short.
- **Documentation Before Compaction (Zero Knowledge Gap)**: Before any stopping point, and before the conversation is compacted or a new agent is started, the orchestrator must bring these up to date so that no decision, measurement or open question exists only in conversation:
  1. `TASKS.md` → **Active Work Handoff** block and the current task's status, **Progress Log** and measured evidence.
  2. `IMPLEMENTATION.md` → Section 1 for anything now true in code, Section 3 for root causes found, Section 4 for approved designs not yet built.
  3. This file only when an invariant or the workflow itself changes.
- A new agent starts by reading this file, then the **Active Work Handoff** block in `TASKS.md`.
