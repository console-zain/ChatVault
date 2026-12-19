# ChatVault — App Flow

**Scope:** Planned local-only flow for the web-first portfolio release and the Android adapter. Edge is the web verification target. The source export is read-only. The [README](../README.md) describes currently available features. Main navigation is **Calls · Chats · Settings**. Open directly to Chats and preserve scroll position on Back. On narrow screens the three text destinations float over the scrolling surface.

## First use and library

1. Open the app → Chats. An optional skippable guide explains exports, local privacy and incomplete histories. There is no login gate.
2. Chats → **+** → Import setup. Search filters local chat names, including locked chat titles. Keep the WhatsApp mark at the right of the row and add lock and pin icons for the applicable states.
3. Tap an unlocked chat → existing Conversation reader. Tap a locked chat → password dialog → the same reader after a successful password check. In the reader, tap the chat name or profile picture to open Chat details. The **+** button adds another import.
4. Calls lists recorded calls. Type a chat name or choose an inclusive start and end date to filter the list. Combine the filters and choose **Sort by date** (newest first) or **Sort by name** (A–Z) at any time. Clearing the range restores records without a known date, and calls from locked chats stay hidden. Settings keeps theme and help, with local data and backups where supported.

## Import journey

Edge supports WhatsApp text, ZIPs and companion files. Folder selection lets the user review several exports for one chat together. The folder flow shows four steps and keeps prior choices when the user goes Back.

| Step | User action and system response |
| --- | --- |
| 1. Select and analyze | Open Import from Chats or **+** in the reader. Default to **Files** and offer **Folder** above the picker. The primary action is **Choose files** or **Choose folder**. Scan locally, detect valid WhatsApp transcripts by their contents, and report exact file copies, unrelated files and parse failures. Match supported media using explicit references and show missing or ambiguous matches. |
| 2. Confirm the conversation | For competing groups of exports, show filenames, date coverage, sender labels and a short transcript preview. Ask whether they belong to the **Same chat** or **Different chats**. Combine confirmed groups for review, or ask **Which chat do you want to import?** and continue with the one the user selects. Offer **Create new chat** and **Add to existing chat**. When starting inside a chat, preselect it and flag files that may belong elsewhere. |
| 3. Map participants | Enter the name and confirm **Private** or **Group** for a new chat. Reuse the type and known mappings of an existing chat. **Who is You?** lists all source sender labels in the chosen conversation, including names and emoji, and supports multiple selections. Those labels appear as You on the right. For a private chat, confirm the remaining labels belong to one contact and show the chat name on the left. For a group, select multiple source labels and assign them to a nickname or an existing member. Preserve the original source labels. |
| 4. Review and import | Show the destination, files to import, skipped files, attachment results and possible duplicates. Review **Merge** or **Don't merge** where applicable, then commit only the chosen conversation. On success, open it. On cancellation or failure, clean up staged data and leave the archive unchanged. |

Use strong evidence such as several consecutive matching messages with compatible timestamps to suggest which exports belong together. Names, filenames, and date ranges help the user review the suggestion. Files for a different chat stay in the original folder for a separate import. If an export cannot establish its numeric date order, use **Settings → Import date order**.

For **Merge**, match cross-file occurrences conservatively by mapped sender, full content, recorded timestamp precision and neighboring order. Identical repeats within one file are distinct. Uncertain cases remain visible as **Possible duplicate**. **Don't merge** retains overlapping occurrences. Known timestamps determine placement, then source order resolves equal or unknown times without assigning false precision. Report conflicts in conversation identifiers and require a user decision.

## Reader and details

- Reader: compact messages on the correct side with pointed tails; group labels appear at the first incoming bubble in a sender cluster and when the sender changes. Quoted replies show a local name, excerpt and attribution stripe as in the supplied group screenshot. Quiet pills mark day changes, and a small pill at the top follows the date of the first visible entry. Calls use distinct compact cards showing type/direction/duration only when provided; otherwise **Call was made**. Show an italic Forwarded indicator above marked messages. For omitted attachments, show a type icon, the filename when present, and **Not included in export**. Show captions below the attachment card. Center WhatsApp system notices in a compact neutral pill. The **Read-only archive** footer offers **Jump to date** beside **Search messages**. The calendar selects days that contain archived entries. Unknown time and approximate placement are labeled. Display a known date as `17/November/2026` and a known time as `4:27 PM`. When both appear together, use `17/November/2026, 4:27 PM`. The archived source timestamp keeps its seconds and original date order.
- Chat details shows the profile, source, Search in chat, participants, links, and Imported files. **Media** opens All media for that chat, including saved attachments, unavailable references, and unattached files. **Calls** opens that chat’s call records. Search results, media message links, and call records jump to the original entry. Use the chat-row menu to set a lock and Chat details to remove it.
- In Edge, use the reader header **+** to add files. Folder import in Edge uses the same entry point. From **Chat details → Imported files → Delete import**, review the counts of unique entries removed and shared entries retained. Cancel leaves the archive intact. Confirming chat or import deletion opens a seven-second **Undo** window before local data is removed. Removing a chat picture or a saved group link also offers **Undo**.
- Media viewer opens supported local files. Missing explicit references show **Media not found**. Unsupported but present files offer original/open externally where safe; unattached files stay separate.

## Lock a chat

1. Long-press or right-click a row to open **Delete**, **Pin** (or **Unpin**) and **Lock chat**. A focused row opens the same menu with the Menu key or Shift+F10. Assistive technology can invoke its long-press action. **Delete** opens a separate confirmation.
2. Choose **Lock chat**. One dialog explains that the password cannot be recovered and asks for **Password** and **Confirm password**. Cancel leaves the chat unchanged. A blank or mismatched password shows an inline error. Confirming matching passwords locks only that chat.
3. Tap the row to open the **Enter password** dialog. A correct password opens the usual reader for that visit. Leaving the reader or backgrounding the app ends access. Cancel returns to Chats without using an attempt.
4. A wrong password keeps the dialog open and shows how many attempts remain. After the third failure, disable further attempts for that chat until the next local calendar day. Other chats still work. There is no recovery option.
5. To remove an existing lock, select the chat name in the reader, choose **Remove lock** in Chat details, and enter that chat’s password again. The same daily attempt limit applies. After confirmation, the chat opens without a password.

## Export and future entries

- Web v1 and Android use **Chat details → Export chat** and **Settings → Export all**. Choose text-only or media ZIP each time and review the scope. Authenticate and explicitly opt in before including a locked chat. Use **Settings → Restore backup** to review and restore a ChatVault backup. Show the saved file on success and preserve the local archive if export or restore fails.
- Settings Help → WhatsApp guide / privacy / support. Optional donation opens an external destination only after user action, never from a chat event.
- The existing **AI and account** notice is a development placeholder. The planned Settings keeps the local controls and removes that entry.

## Shared interaction rules

Use one primary action per step, consistently placed. Show step progress during import. Keep labels above inputs and errors next to the affected file/field with a repair action. Preserve selections on Back. Selected rows need shape/icon and text cues as well as accent color. Empty states explain what is absent and offer Import or a relevant next action. No notification, unread state, call-back action or send button is shown for archives.

Import review is full-screen on mobile, with focused sheets/dialogs for secondary choices. Motion may be expressive for navigation, sheets and progress but must be interruptible and honor reduced-motion settings. The light/dark theme choice and system text scale persist locally. Glass surfaces and fallback treatments follow the UI/UX brief; no action depends on a blur effect.
