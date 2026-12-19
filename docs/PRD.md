# ChatVault — Product Requirements Document

**Status:** The portfolio release targets web first. The following are release requirements. The [README](../README.md) and [development log](DEVELOPMENT_LOG.md) describe what currently works.

## Product and audience

ChatVault turns user-selected exported chats into a familiar, read-only conversation view. It helps people browse messages, replies, calls and available media without implying that an export is a complete chat history. The owner cares particularly about preserving private conversations on the device and making an offline first release affordable.

## Release boundary

The first public release is a web app on a free static HTTPS host with a stable, dedicated origin. Verify it in Microsoft Edge. Link the live app and open-source GitHub repository from the portfolio so a reviewer can try it without installing software. Provide a synthetic sample export so reviewers can try the import flow without sharing private data. An optional signed Android APK can follow through GitHub Releases. Google Play is outside scope.

ChatVault opens directly to Chats. Importing, reading, organizing, locking and manual export work on the device with no account, login, cloud storage, sync, or ChatVault server. A static web host serves the app files. The browser keeps archive data in the current site and browser profile.

Other platforms, other chat sources, and AI are deferred.

## Release-1 capabilities and acceptance

| ID | Capability | Acceptance criterion |
| --- | --- | --- |
| P1 | Chats library | Open straight to Chats. List personal and group chats by local name and picture. Keep the WhatsApp mark on the right and show lock and pin indicators beside it when applicable. Search local chat names. Keep message previews, timestamps, unread badges and notifications out of the list. |
| P2 | Reviewed import | Default to Files and offer Folder. Accept WhatsApp text, ZIPs and supported companion media. Analyze selected files locally and show proposed conversations, date coverage, sender labels, media and skipped items. Confirm whether proposed groups are the same conversation. If they are different, choose one to import. Each confirmation targets one new or existing chat. Valid files can continue when another file fails, with omissions disclosed. |
| P3 | Faithful reader | Show You on the right and others on the left, with compact tailed bubbles, dates only when known, WhatsApp-like group sender clusters and quoted replies with local names, media and compact call cards. The source text cannot be edited. An unproved time stays unknown. Mark forwarded messages above their content. Show unavailable attachments as cards with a type icon, the original filename when present and a short status. Preserve attachment captions and center senderless WhatsApp notices. Keep the first visible entry’s date in a compact floating pill. Show a **Read-only archive** note, a calendar for jumping to a day with archived entries, and a search control. State that only imported data is shown. |
| P4 | Add imports and merge | Add several selected exports to one existing chat in a single confirmation. Warn before joining conflicting identifiers. Skip exact copies of the same source as reported in review. Merge confirmed cross-file occurrences one-to-one after sender mapping and preserve repeated messages within one file. Offer Don't merge for overlapping occurrences. Uncertain matches stay visible as Possible duplicate. Maintain source order and approximate placement for unreliable dates. |
| P5 | Local metadata | Let the user select multiple source labels for You and map multiple group sender labels to a local nickname or an existing member. For a private chat, confirm that remaining labels belong to one contact and use the chat name as its display alias. Edit local names, picture, mappings, stars and pins while preserving raw events and source aliases. Local names are unique within a group. |
| P6 | Calls and media | Calls lists only evidenced calls, with chat-name and inclusive date-range filters and sortable results. Date sorting starts with the most recent known call. Name sorting is A–Z. Unknown dates remain labeled. Media, links and documents open from their linked event; unattached items are separate. The reader distinguishes an omitted-media marker, an unavailable supported attachment, and a filename whose format the active importer does not support. Unsupported previews explain their limitation without claiming a file is missing. |
| P7 | Provenance and deletion | Chat details show imports and file names. Delete import previews unique content lost and overlapping events retained by other imports. After the seven-second Undo window, confirmed deletion removes app-owned source bytes and derived data for that import. Cancelling or storage failure leaves no half-import. Original exports elsewhere on the device are unaffected. |
| P8 | Per-chat password lock | Long-press a chat and select Lock chat. One dialog confirms the decision and collects a password and its confirmation. Each chat can have a different password and remains in Chats. Tapping a locked chat prompts for its password. Chat details offers **Remove lock** after a fresh check of that chat’s password. Allow three failed attempts per chat per local calendar day, then try again the next day. No separate Locked Chats screen, forgot-password option, reset, biometric unlock or account recovery in the new flow. This lock gates access inside the app. |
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

Web v1 requires reviewed browser ZIP and companion attachment import, local viewing of supported media, and portable text and media ZIP backup and restore. Verify the full flow on the production HTTPS origin in Edge with synthetic fixtures. Complete the accessibility and large-archive checks in the technical requirements and add an open-source license before publishing. A later Android APK needs a basic device smoke test and a compatibility check with synthetic legacy vault data. Existing per-chat locks remain a basic in-app privacy feature.

## Future product decisions (excluded from release 1)

AI, other chat sources, and support for additional platforms are deferred. ChatVault requires no account.
