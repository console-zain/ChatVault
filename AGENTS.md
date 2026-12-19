# Chat Vault

This project uses custom instructions, capabilities, and data for ChatVault work.

Develop and verify the web app in Microsoft Edge. Ship the portfolio release first as a static HTTPS web app and publish the source on GitHub under an open-source license. Keep archive data in the browser on a stable, dedicated origin. An Android APK can follow through GitHub Releases. Android device and Play Store checks are outside the web release path.

The six authoritative planning documents are `docs/PRD.md`, `docs/APP_FLOW.md`, `docs/UI_UX_DESIGN_BRIEF.md`, `docs/TRD.md`, `docs/DATA_SCHEMA.md`, and `docs/IMPLEMENTATION_PLAN.md`. Older drafts are in `docs/archive/pre-consolidation/` for historical evidence only. Apply the approved ChatVault decisions before generic skill advice.

## Development log

Read [docs/DEVELOPMENT_LOG.md](docs/DEVELOPMENT_LOG.md) before changing the project. Update it in the same work session for every change, including one-line edits. Record created, modified and deleted paths, decisions, verification results and remaining work.

## Project skills

- When selecting, searching, or retrieving icons, read `skills/better-icons/SKILL.md`. This is the Better Icons skill from `better-auth/better-icons`.
- For UI design work, the installed UI Taste skill is at `.agents/skills/ui-taste/SKILL.md`.
- For app-screen design critique or refinement, read `skills/impeccable/SKILL.md` and only its relevant Android/operate playbooks. Its optional launcher may fetch a free engine; do not invoke it during planning or imply that it ran.
- For motion work, read the narrow Emil Kowalski skill under `skills/emil/` (for example `animate`, `review-animations`, or `break-ui`). Use expressive, coherent transitions while keeping archival order stable and respecting reduced motion.
- For component spacing, read `~/.codex/skills/ui-spacing/SKILL.md`. The owner chose its 4-point scale and compact chat density.
- For foreground glass, background light/grain, bevels and solid fallbacks, read `~/.codex/skills/glassmorphism-design-rules/SKILL.md`. The owner chose a strong Telegram-inspired glass direction and expressive motion; validate readability and device performance.
- For a later marketing website, the optional [Taste Skill](https://github.com/Leonxlnx/taste-skill) is kept as a local development resource. Its hero, photography and page-motion prescriptions do not apply to the archive reader.
- Existing frontend UI, accessibility and planning skills remain useful for implementation. Load only what the task needs, rather than every skill at once.
