# ChatVault — Implementation Plan

**Source:** `PRD.md`, `APP_FLOW.md`, `UI_UX_DESIGN_BRIEF.md`, `TRD.md`, `DATA_SCHEMA.md`. This replaces the older six-platform/AI-first task plan. See [DEVELOPMENT_LOG.md](DEVELOPMENT_LOG.md) for implementation status.

## Web-first portfolio release

| Order | Deliverable | Acceptance |
| --- | --- | --- |
| 1 | Browser ZIP and attachment import | Review a ZIP or text export with companion attachments. Validate archive limits and paths, disclose failed or unmatched files, and open supported attachments locally. |
| 2 | Portable browser backups | Export a chat or all eligible chats as text or a media ZIP. Restore with review and verify stable IDs, attachment links, and existing data after failure. |
| 3 | Release checks | Add an open-source license. Verify the core flows with keyboard, screen reader, text scaling, contrast and reduced motion. Use a representative large synthetic archive to check import, reading, search and backup. |
| 4 | Publish the portfolio demo | Deploy to Vercel Hobby on a dedicated, stable origin. Retest in Edge and link the live app, public source and a synthetic sample export from the portfolio. The sample enables a walkthrough without anyone sharing a real chat. |

Vercel Hobby is the chosen host for the portfolio release. Serve the prebuilt web app at a dedicated production HTTPS address and keep that address stable because IndexedDB is scoped to the origin. [Vercel Hobby](https://vercel.com/docs/plans/hobby)

Browser WhatsApp ZIP and folder import, attachment viewing and download, and portable backups are implemented. The MIT license and fictional sample ship with the static build. The local Edge release audit covers keyboard export, reflow, contrast, and a 24,000-message import, search, and backup. Deployment and verification on the production HTTPS origin remain open.

## Edge folder import

1. Add **Files / Folder** selection in Edge and validate folder contents locally. Prove a synthetic folder with about 50 exports can proceed even with unrelated text, music and movies, while exact file copies are reported.
2. Review candidate groups, confirm **Same chat** or **Different chats** when needed, and select one new or existing destination. Verify that only the chosen conversation is committed from a mixed folder.
3. Confirm **Private** or **Group** for a new chat. Support multiple labels for You, private-contact confirmation, and group nicknames or existing-member mappings. Review attachment matches and message overlap after mapping, then commit the chosen sources together. Verify append, cancellation and failure recovery in Edge.

Folder selection and review are implemented in the web app. The Android adapter uses the existing file import flow.

## Optional Android follow-up

The Android APK can demonstrate native storage and file handling for Android-focused roles. Before publishing it, sign the release APK, verify install and update on a representative device, and smoke-test offline import, reading, a per-chat lock and backup. Check that an upgrade retains access to a synthetic legacy encrypted vault. The existing in-app lock is the security baseline. Google Play is outside scope. [GitHub Releases](https://github.com/console-zain/ChatVault/releases)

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
