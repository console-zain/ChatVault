# ChatVault — App Flow

**Scope:** First release in the browser, with Microsoft Edge as the development and verification target. Imports and reading happen locally. The source export is read-only. The [README](../README.md) lists current Edge capabilities. This flow marks pending browser paths alongside the release UX. Main navigation: **Calls · Chats · Settings**; Chats is the initial and central destination. Back returns to the previous place and preserves list/reader scroll position.

## First use and library

1. Open app → Chats. An optional skippable guide explains exports, local privacy and incomplete histories. No login gate.
2. Chats → **+** → Import setup. Search in Chats filters local chat names. An unmatched query shows an actionable empty state; the AI entry, if displayed, opens the future-update notice rather than accepting a question.
3. Tap a chat → Conversation reader. Tap the information icon in the header → Chat details. Header **+** → add import to that chat. Reader has no send composer or online state.
4. Calls → evidenced call list, ordered newest known first with no sort controls → event in its conversation. Calls with unknown time appear in a labeled section. Current Edge Settings → **Light theme**, **Help and privacy**, and **AI and account**. Local data, backup controls, and protected chat access belong to later browser work.

## Import journey

Current Edge review has two screens, **Select files** and **Review**. Choose one text export, review its dates and sender, and select **Save and open chat**. For an append, verify that the file belongs to the same chat and choose whether to merge matching entries. An existing sender mapped to someone else cannot be selected as **You**. ZIP/media import and separate analysis and confirmation stages are planned.

| Planned step | User action and system response | Next / recovery |
| --- | --- | --- |
| 1. Setup | Choose WhatsApp file(s)/ZIP and optional media; suggest name/picture and personal/group interpretation. For add-to-chat, preselect destination. Labels remain visible above fields. | Continue → local analysis; invalid selection explains which file is needed. |
| 2. Analysis | Stage selected files, validate ZIP paths/limits, parse source evidence and report a progress bar plus step number. No chat is committed yet. | Cancel → setup with temporary data cleaned; unreadable files listed separately. |
| 3. Review | Show each detected conversation, date coverage/unknowns, file names, participant labels, calls, media, unmatched media and failures. One archive with multiple conversations proposes separate chats. If unambiguous numeric dates in the transcript agree, prefill a suggested date order and explain it. Review can override it or keep ambiguous dates unresolved. | Back → setup; valid files may continue while failed files are omitted explicitly. |
| 4. Decisions | Identify You; assign unique local group names. For each unfamiliar later sender choose existing local person or new person. Confirm identity conflicts; choose Merge/Don't merge and review uncertain matches. Ask for a starting date/time for unanchored undated content; optional end date is context, not a way to invent times. | Return to review with choices preserved; missing required decision explains why Continue is disabled. |
| 5. Confirm | Show affected chats and counts, then atomically store confirmed files/events. | Success → brief truthful confirmation → open imported chat. Failure → no partial commit for a failed file; show retry and clean temporary files. |

For **Merge**, match cross-file occurrences conservatively by mapped sender, full content, recorded timestamp precision and neighboring order. Identical repeats within one file are distinct. Uncertain cases remain visible as **Possible duplicate**. **Don't merge** retains all occurrences. Known timestamps determine placement, then source order resolves equal/unknown times without falsely assigning precision. A changed display name alone never forces a new chat; conflicting identifiers require a warning and explicit choice. Another source app is unsupported in release 1.

## Reader and details

- Reader: compact messages on the correct side with pointed tails; group labels appear at the first incoming bubble in a sender cluster and when the sender changes. Quoted replies show a local name, excerpt and attribution stripe as in the supplied group screenshot. A quiet date pill separates dates. Calls use distinct compact cards showing type/direction/duration only when provided; otherwise **Call was made**. Missing media has an outlined icon placeholder. Footer has **Read-only archive** and search-and-jump, not a send field. Unknown time and approximate placement are labeled. Display a known date as `17/Nov/2026` and a known time as `4:27 PM`. When both appear together, use `17/Nov/2026, 4:27 PM`. The archived source timestamp keeps its seconds and original date order.
- Edge Chat details shows the profile, source, Search in chat, participants, available references and links, and Imported files. **Edit chat** changes the local name or pin, and the picture buttons manage the profile image. Starred, verified group links, Lock, exports, and local attachment viewing are pending for the browser. Search results jump to the entry.
- In Edge, use the reader header **+** to add files. From **Chat details → Imported files → Delete import**, review the counts of unique entries removed and shared entries retained. Cancel leaves the archive intact.
- Media viewer opens supported local files. Missing explicit references show **Media not found**. Unsupported but present files offer original/open externally where safe; unattached files stay separate.

## Locked Chats

**Edge status:** Locked Chats and Lock chat are pending encrypted browser storage. Android has **Settings → Locked chats** for password unlock and **Chat details → Lock chat** to move a chat into the protected list. Device authentication remains planned for Android.

In the planned protected flow, Settings → **Locked chats** → authenticate → list or open locked chats. Before authentication, no locked names or snippets appear in ordinary lists or search. Forgot password → explain that device authentication may still work; if no method works, **Reset Locked Chats** → show counts and exact loss → separate destructive confirmation → remove protected app-owned files, indexes, records and keys. Unlocked chats remain. Files the user saved outside ChatVault remain available for deliberate re-import.

## Export and future entries

- Planned in Edge and available for ordinary chats on Android. Chat details → Export chat and Settings → Export all. Choose text-only or include-media **on every export**, preview scope and destination; authenticate and explicitly opt in before including locked chats. Completion identifies the saved file; failure keeps local chats intact.
- Settings Help → WhatsApp guide / privacy / support. Optional donation opens an external destination only after user action, never from a chat event.
- The current **AI and account** entry opens a brief **Coming in a future update** notice. AI, sign-in, and account creation are future features.

## Shared interaction rules

Use one primary action per step, consistently placed. Show step progress during import. Keep labels above inputs and errors next to the affected file/field with a repair action. Preserve selections on Back. Selected rows need shape/icon and text cues as well as accent color. Empty states explain what is absent and offer Import or a relevant next action. No notification, unread state, call-back action or send button is shown for archives.

Import review is full-screen on mobile, with focused sheets/dialogs for secondary choices. Motion may be expressive for navigation, sheets and progress but must be interruptible and honor reduced-motion settings. The light/dark theme choice and system text scale persist locally. Glass surfaces and fallback treatments follow the UI/UX brief; no action depends on a blur effect.
