# ChatVault — Implementation Plan

**Source:** `PRD.md`, `APP_FLOW.md`, `UI_UX_DESIGN_BRIEF.md`, `TRD.md`, `DATA_SCHEMA.md`. This replaces the older six-platform/AI-first task plan. See [DEVELOPMENT_LOG.md](DEVELOPMENT_LOG.md) for implementation status.

## Web release order

1. **Verified with synthetic data in Edge** — text import, date/sender review, append and merge, import deletion, rename, picture changes, and persistence after reload. The release smoke check passed at narrow and wide widths.
2. **Pending in Edge** — ZIP/media, portable backup, and encrypted Locked Chats. Validate browser storage and archive size, interruption recovery, accessibility, and media support before release.
3. **Development source** — [ChatVault on GitHub](https://github.com/console-zain/ChatVault) is the source repository.
4. **Pending web release** — select a project license, verify the static build on an HTTPS host, and publish the site.

## Existing Android implementation sequence

The Android sequence below documents the existing native work. Android devices, Play internal testing and an AAB are outside the web release path.

Each task should be a small, independently verifiable slice. Keep the app runnable after each slice. A decision or evidence gate is not silently converted into a feature claim.

| Order | Deliverable | Acceptance / verification |
| --- | --- | --- |
| 0 | Align six documents and design form | Owner's 2 December design choices are incorporated. Review proposed new bubble/light colors, exact rounded tokens, glass rendering and updated geometric tile in Android mockups. Old notes remain dated reference, not competing requirements. |
| 1 | Flutter/Android toolchain and skeleton | `flutter doctor` issues understood; Android emulator/device launches a minimal app offline. Pin SDK and packages in lockfile; record build command and available devices. |
| 2 | Pure Dart normalized model and fixture corpus | Source order, nullable timestamps, participants, calls, replies, media references and provenance round-trip in tests. Use synthetic/redacted fixtures; private originals stay out of source control. |
| 3 | WhatsApp text parser | Android/iPhone personal and group variants, multiline text, Unicode and system events parsed against expected counts. Ambiguous headers retain raw data. Consistent evidence within one transcript can prefill a reviewable date order. Absent or conflicting evidence leaves dates unresolved. |
| 4 | Local import setup and review | Select files, stage safely, cancel, report failed files, show detected chats/participants/date coverage before saving. A mixed valid/corrupt batch can confirm only the valid subset. |
| 5 | SQLite/private file commit and reader slice | Import one text export, open chat list and read messages on correct sides offline. App restart retains data; interrupted commit leaves no half-created chat or abandoned staging. |
| 6 | Group identity and append imports | Local unique names, changed aliases, correction after import, explicit identity warning and conservative Merge/Don't merge. Synthetic overlap: 45 vs 60 events; real repeats inside one file remain distinct. |
| **Checkpoint A** | First complete text path | Owner reads an imported **synthetic** personal and group chat on an Android device; event count, order, names and read-only controls match fixtures. |
| 7 | Media/call evidence | Link only proven references; missing, unsupported and unmatched states are distinct. Inspect an actual consented Android with-media export before claiming full coverage. Calls tab shows only evidenced fields. |
| 8 | Search, details and local metadata | Name search, in-chat text search, picture/name, Starred, Pin, Groups in Common and file provenance work; no raw source event changes. |
| 9 | Deletion and storage recovery | Impact preview accurately distinguishes unique vs shared events; confirmed deletion removes app-owned bytes and indexes. Storage-full/cancel/process-death scenarios recover without harming other chats. |
| 10 | Locked Chats threat model then implementation | Review encryption/key derivation, Android Keystore, device-auth alternative, app password, re-lock and backup leakage. Only then code lock/reset. A mixed locked/unlocked batch reset removes locked content while preserving unlocked content. |
| **Checkpoint B** | Privacy and loss paths | Owner sees actual impact wording for Delete import and Reset Locked Chats. Tests verify external originals are untouched and no locked content appears in public search/catalog. |
| 11 | ChatVault export and re-import | Specify exact versioned grammar/escaping; text-only and media ZIP prompts each time; stable IDs and uncertainty round-trip. Export all explicitly excludes locked chats until authenticated and selected. |
| 12 | Design-system pass on Android | Build dark/light tokens, 4-point spacing, a shared 16-unit corner radius, compact floating navigation and search pills, a bare import plus, medium outline local icons, translucent tinted chat/call bubbles and glass chrome with solid fallbacks. Keep the conversation background plain for the initial functional build. Review group quote style, full-screen import flow and the Locked chats entry in Settings. Verify dates like `17/Nov/2026` and 12-hour clocks like `4:27 PM`. Inspect small/large system text, TalkBack, long/non-Latin names, reduced transparency and composited contrast. |
| **Later visual pass** | Offline animated background and polish | The retired browser test explored the owner-provided CDN Liquid Metal effect behind glass. Once import/reader behavior works, evaluate that look and implement or license an offline-bundled alternative for Android; never run the remote preview script against private imports. Compare animated and still/reduced-motion modes, visibility, license, battery/GPU cost and scrolling on lower-end devices before choosing the final animation. The static geometric tile is optional. |
| 13 | Help, privacy and support | WhatsApp export guide, incomplete-history note, no-account/no-upload language, optional donation entry separated from app content. Verify current Google Play rules before enabling the external destination. |
| 14 | Release hardening and internal test | Large archive/performance, backup exclusion and device transfer, parser safety, migrations, signed AAB and Play internal testing. Publish a precise tested format/media support matrix. Public release requires owner approval after observed install/import/read/export. |

## Native dependencies and checkpoints

- 1 → 2/3 → 4/5 → 6; 5/6 → 7–9; 9 + security review → 10; 5–10 → 11–14.
- Android with-media sample is required to call media linking verified. A missing sample limits the claimed support; it does not justify guessed linking.
- Locked Chats cannot ship with only a visual password gate. If the protected-storage review fails, pause that feature and revisit the release promise with the owner.
- Store/payment rules, target SDK and dependency versions are verified near implementation/release because they change.
- Later source apps, AI, accounts, and additional native distributions are separate future plans.

## Design workflow and skill set

1. **Wireframe and contract:** start each screen from `APP_FLOW.md` and the screen states in `UI_UX_DESIGN_BRIEF.md`. Identify the reader's job, primary action, empty/error states and where Back goes.
2. **Design and critique:** apply the installed UI Taste workflow and the free Impeccable guidance where appropriate. Use their ideas for hierarchy, typography and rendered review; the approved ChatVault palette and read-only behavior outrank generic landing-page rules.
3. **Icons and motion:** Better Icons helps choose a consistent medium-outline set and local SVGs. Emil Kowalski's motion/review guidance supports the owner's expressive-motion direction: coherent lens, navigation, sheet and progress interactions with reduced-motion alternatives; content order and reading must stay stable.
4. **Accessibility and implementation:** use the project's frontend and accessibility engineering guidance, Flutter's native widgets and platform behavior. Inspect actual screens/states, not only code or an image target. Prefer simple widgets over a new UI dependency for one control.
5. **Learn from owner corrections:** update the UI/UX brief when the owner changes a token or interaction; review representative Edge screens again. Treat online icon catalogues or optional MCP services as design-time aids only; ship needed assets locally so the app stays offline.
6. **Spacing and glass:** apply the owner's `ui-spacing` and `glassmorphism-design-rules` skills at `~/.codex/skills/` when designing components. Their 4-point hierarchy and lens/edge/background guidance inform the mockups; contrast, solid fallbacks and measured browser rendering cost are implementation gates.

### Free project skill packages

| Package | Project path and role | License / source snapshot |
| --- | --- | --- |
| UI Taste | `.agents/skills/ui-taste/` — existing design/critique guidance | Existing free skill; optional paid MCP is not connected or required. |
| Better Icons | `skills/better-icons/` — design-time icon search; use locally bundled SVGs in the app | MIT; `better-auth/better-icons`. Its optional CLI is run through `npx` only when needed, not installed as an app dependency. |
| Impeccable | `skills/impeccable/` — app-screen audit, hierarchy and Android playbooks | Apache-2.0; `pbakaus/impeccable` at `b539465`. Public skill/engine are free; no paid service configured. Its launcher has not been run. |
| Taste Skill | Optional local `skills/design-taste-frontend/` copy for a later marketing site | MIT; [upstream repository](https://github.com/Leonxlnx/taste-skill), snapshot `952435f`. Its demo assets are kept outside this repository. |
| Emil Kowalski skills | `skills/emil/` — targeted motion review, interaction edge cases and design learning | MIT; `emilkowalski/skills` at `cdc447a`. Choose one narrow skill for a task, not the entire pack at once. |

These are **project copies** referenced by `AGENTS.md`, not a claim that a personal Skills-directory install or optional MCP/engine setup succeeded. Review third-party instructions before invoking executable scripts. Their licenses permit use without a subscription; no paid integration is included in release 1.

## Coverage map for the six documents

| Question | Authority |
| --- | --- |
| What and why, release boundaries | `PRD.md` |
| What happens after a tap / Back / error | `APP_FLOW.md` |
| How it looks and behaves visually | `UI_UX_DESIGN_BRIEF.md` |
| Stack, safety, storage and integration | `TRD.md` |
| Tables, columns, relationships and local auth boundary | `DATA_SCHEMA.md` |
| Build order, acceptance and gates | This plan |
