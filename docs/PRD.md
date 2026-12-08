# ChatVault — Product Requirements Document

**Status:** Web-first release direction approved 8 December 2026. The acceptance criteria below describe release targets. See the [README](../README.md) for current Edge capabilities and the [development log](DEVELOPMENT_LOG.md) for verification.

## Product and audience

ChatVault turns user-selected exported chats into a familiar, read-only conversation view. It helps people browse messages, replies, calls and available media without implying that an export is a complete chat history. The owner cares particularly about preserving private conversations on the device and making an offline first release affordable.

## Release boundary

[GitHub contains the development source](https://github.com/console-zain/ChatVault). Public web rollout remains a separate milestone.

**First public release:** Flutter web, developed and verified in Microsoft Edge, with public source on GitHub and a free static host such as Vercel. WhatsApp exports are processed and stored locally in the browser. The host serves the application files. Importing, reading, local search, organizing, locking and manual export require no account or ChatVault server. The app has no hosted AI, account service, automatic cloud sync, chat upload or subscription. A dormant AI/account entry, if shown, says **Coming in a future update** and does not present a usable submission form. The Chats field searches local chat names; it does not pretend to answer questions.

**Later releases:** native platform distribution, including Android, iOS and desktop; Telegram, Facebook Messenger, Snapchat, WeChat and other source adapters; cross-chat AI with evidence links and explicit consent for any online request; optional accounts. A shared Flutter codebase is a goal, not proof of equal platform behavior or simultaneous launch. Do not advertise a source until a user-obtainable export and representative fixtures demonstrate it.

## Release-1 capabilities and acceptance

| ID | Capability | Acceptance criterion |
| --- | --- | --- |
| P1 | Chats library | Open straight to Chats; list multiple imported personal/group chats by local name, picture and WhatsApp source mark. Search names locally. No message previews, unread badges, last-message time or notification claims. |
| P2 | Reviewed import | Select one or more WhatsApp text files/ZIPs and companion media. Suggest optional local name/picture. Review detected conversations, participants, date coverage, media and warnings before committing. One archive may produce multiple chats. Valid files can continue when another file fails, with omissions disclosed. |
| P3 | Faithful reader | Show You on the right and others on the left, with compact tailed bubbles, dates only when known, WhatsApp-like group sender clusters and quoted replies with local names, media and compact call cards. The source text cannot be edited. An unproved time stays unknown; an explicitly missing attachment has an outlined **Media not found** placeholder. Show a small **Read-only archive** note and search/jump control, not a composer. State that only imported data is shown. |
| P4 | Add imports and merge | Add further files to an existing same-source chat. Warn before joining conflicting identifiers. Merge confirmed cross-file occurrences one-to-one; preserve repeated messages within one file. Offer Don't merge. Uncertain matches stay visible as Possible duplicate. Maintain source order and approximate placement for unreliable dates. |
| P5 | Local metadata | Edit local chat name/picture, group member names/mappings, star and pin without changing raw events. Local names are unique within a group. Correcting a mistaken mapping updates historical display while retaining source aliases. |
| P6 | Calls and media | Calls tab lists only evidenced calls, most recent known date/time first with no user sort control; unknown-time calls are labeled separately. Media, links and documents open from their linked event; unattached items are separate. The reader distinguishes an omitted-media marker, an unavailable supported attachment, and a filename whose format the active importer does not support. Unsupported previews explain their limitation without claiming a file is missing. |
| P7 | Provenance and deletion | Chat details show imports and file names. Delete import previews unique content lost and overlapping events retained by other imports. Confirmed deletion removes app-owned source bytes and derived data for that import. Cancelling or storage failure leaves no half-import. Original exports elsewhere on the device are unaffected. |
| P8 | Locked Chats | Edge Locked Chats is pending a separately verified encrypted storage design. After implementation, access the protected list through **Settings → Locked chats**, and keep names and content hidden before authentication. The Android variant targets device authentication and an app password. No password recovery: if neither unlock works, Reset Locked Chats previews affected counts and deletes all locked app-owned content and keys, while preserving unlocked chats. External originals remain outside app control. |
| P9 | Portable export | Export a chat or all chats in a versioned, readable UTF-8 ChatVault format with stable conversation/person/event IDs, local names, order and explicit time precision/status. Ask text-only or media ZIP every time. Locked chats require authentication and explicit inclusion. Re-import preserves IDs and reviews overlap. |
| P10 | Help and support | Explain how to export WhatsApp chats, missing-history limits and privacy. A dismissible Support the developer prompt and persistent Settings entry may open an optional donation destination; no chat data or paid benefit is attached. Host terms and any donation destination are checked before publication. |
| P11 | Visual and interaction system | Dark near-black by default with a light toggle; electric green only for important actions/selection. Safe, elegant, futuristic glass treatment with noticeably rounded surfaces, pill buttons, medium outline icons, compact WhatsApp-like density and expressive but accessible motion. Keep messages readable with solid fallbacks, respect system text size and reduced motion. Validate in Edge before freezing exact tokens. |

## Nonfunctional requirements

- **Privacy:** Keep chat bytes on device by default. No analytics or crash report may include chat content. No network permission is needed for core reading/import. Browser data is scoped to the site and browser profile. Manual export is the intended backup path. The Android adapter excludes its private archive from automatic Android cloud backup.
- **Safety:** Treat exports as untrusted input; cap archive expansion, reject path traversal, avoid active HTML, stage and atomically commit validated files. The reader never fabricates recovery of absent history.
- **Accessibility:** Scalable text, readable contrast, visible focus/selection, accessible controls and clear error recovery. Do not rely on color alone.
- **Performance:** Large histories must scroll and search without loading every message/media byte at once. Parsing offers progress and cancel; correctness and rollback outrank a cosmetic speed target.
- **Offline:** After the web app loads, archive operations use local data and require no sign-in or backend. An external donation action is optional and separate.

## Release gates and open engineering evidence

The owner supplied a private WhatsApp ZIP for local verification. It verified text and Call markers on the host. It contained no playable attachment, so real-media linking in Edge remains unverified. Fixture-driven tests must cover Android/iPhone header variants, multiline text, groups, repeated messages, uncertain dates, damaged archives, cancellation and deletion. Browser protected storage and portable backup behavior need review before those features ship. These are implementation/release checks, not reasons to re-open the accepted product behavior.

## Future product decisions (excluded from release 1)

AI provider, pricing/cost, offline versus consented online inference, consent wording and citations; account purpose and recovery; exact support for other apps and platforms. No schema or UI should imply these features work now.
