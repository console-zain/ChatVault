# ChatVault Development Log

Read this file first for the current implementation and handoff, then use the six planning documents linked from [AGENTS.md](../AGENTS.md) for approved requirements.

Add a dated entry for every project change, including one-line edits. Record each created, modified, and deleted path, what changed and why, commands and results, decisions and limitations, and the next unfinished step. Update the current state when it changes. Record generated files if they affect the project. Keep private chat content and credentials out of this log.

## Current state

Microsoft Edge remains the browser development and verification target. The web app imports local WhatsApp text, ZIPs, companion files and folders, saves its archive and theme in IndexedDB, appends text with reviewable merge, deletes imports by source, and supports local chat name and picture edits. The portfolio release is web first. The site bundles the MIT license and a synthetic export. Local Edge release checks passed. Static HTTPS deployment and production-origin verification remain pending. GitHub hosts the development source. A signed Android APK is an optional follow-up. The Android adapter has a private SQLite archive, batch review, append/merge, provenance-aware deletion, persistent metadata, confirmed Groups in Common, attachment storage and viewing, Local data, and portable text or media ZIP backups. Both surfaces show exact timestamped `[Call]` markers and in-chat search. The Android reader shows thumbnails for saved video attachments and plays those files locally inside ChatVault. Other Android attachments keep the existing viewer flow.

New locks use local per-chat passwords, with three failed attempts per calendar day. Chat details removes a lock after a fresh check of that chat’s password. The Android adapter still preserves read-only access to earlier encrypted vaults when present. Android device verification and signed APK distribution remain open for that follow-up.

## 2026-12-19 - Prepare the web release

- Added the approved MIT `LICENSE` and the fictional `web/sample-chat.txt`. Bundled the license through `pubspec.yaml`, updated `web/index.html` and `web/manifest.json`, and documented first-run import, the sample, and static hosting in `README.md`. Updated `.gitignore` to cover private ZIP and WhatsApp text export filenames below the repository root.
- Migrated to Flutter's supported `material_ui` package in `pubspec.yaml` and `pubspec.lock`. Updated `lib/main.dart`, `lib/app/{chat_vault_app,vault_home}.dart`, `lib/calls/archive_calls_tab.dart`, `lib/chats/{archive_attachment_viewer,archive_delete_undo,archive_video_web,chat_detail_entries,chat_details_page,chat_password_dialog,chat_reader,locked_chats_page,message_bubble}.dart`, `lib/import/{whatsapp_folder_review,whatsapp_import_page,whatsapp_import_summary}.dart`, `lib/settings/{archive_backup_page,archive_help_page,archive_storage_page,settings_tab}.dart`, `lib/theme/vault_style.dart`, and `docs/TRD.md`.
- Updated `tool/check_whatsapp_call.dart` to validate the shipped sample and `tool/check_edge_release.cjs` to exercise real Tab traversal from Chat name to Save. Disabled autofill on the import name field because Edge retained the field after leaving import and axe reported it outside the export landmark. Added a contrasting outline to the selected light-mode navigation pill and updated the rendered contrast check for the pill's outline and dark text.
- Removed generated capture directories `.dart_tool/{empty-chat-edge-360,empty-chat-edge-508,motion-edge-508,motion-edge-canvas,motion-edge-verify}/` and the synthetic `.tmp/ChatVault-Locked-QA.txt` fixture. Kept local exports, browser profiles, and toolchain caches. Updated `docs/IMPLEMENTATION_PLAN.md` and this log.
- Full Flutter analysis reported zero issues. All eight Dart assertion scripts passed. The release build succeeded and the deployed-file hashes matched the source license and sample. The Edge archive smoke test at 508 CSS px, folder import check at 360 CSS px, and release audit passed. The release audit checked a 24,000-message import, search, and backup, keyboard export and focus restoration, 320 CSS px reflow, and zero axe export findings. Light navigation outline and selected label contrast measured 6.17:1 and 8.87:1. The isolated `main.dart` web debug build passed, and its generated `.tmp/chatvault-release-debug-check/` output was removed after verification. `git diff --check` passed. Static hosting verification remains open.

## 2026-12-19 - Animate navigation and import controls

- Updated `lib/app/vault_home.dart` so the bottom navigation slides a single selected pill while tab content switches immediately. The pill uses the theme's container colors in dark and light mode, and keyboard focus stays on the selected tab.
- Updated `lib/theme/vault_style.dart`, `lib/import/whatsapp_import_page.dart`, and `lib/import/whatsapp_folder_review.dart` for pointer press feedback on import, picker, and save buttons. Files and Folder ease between selection colors. Reduced motion skips the added animations.
- Updated `tool/check_edge_folder_import.cjs` and this log. Folder import passed at 508 and 360 CSS px, including pointer navigation and keyboard selection with focus retained. Inspected the 508 px Edge captures of the Calls highlight and the pressed import button. The button compressed with default motion and held its size with reduced motion. The 508 px archive smoke test, release web build, and `git diff --check` passed. Targeted Flutter analysis reported only the existing Material import deprecations. Physical Android verification remains open.

## 2026-12-19 - Refresh the Graphify code graph

- The installed Python 3.13 launcher now runs Graphify. Created the ignored `graphify-out/.graphify_python` interpreter marker and ran `graphify update .` with the existing allowlist. Graphify regenerated `graphify-out/graph.json`, `graphify-out/graph.html`, `graphify-out/GRAPH_REPORT.md`, and the incremental metadata and cache under `graphify-out/`. It saved the prior curated graph in `graphify-out/2026-12-19/`. Updated the report's project map and this log.
- The graph has 1,410 nodes, 2,077 edges, and 70 communities. Graphify lookups verified `_EmptyChats`, `_ChatSketch`, `WhatsAppFolderReview`, `shareableMedia`, and `revokeSharedMedia`. This code-only refresh reused existing documentation concepts and repaired 194 metadata fields without dropping nodes or edges for malformed fields. It skipped the Android manifest and partially extracted `ArchiveVaultInstrumentation.kt` after flagging a parse error at line 23. Graph outputs are ignored by Git.

## 2026-12-19 - Redesign the first-run Chats screen

- Updated `lib/app/vault_home.dart` and `docs/UI_UX_DESIGN_BRIEF.md` to show a centered, themed chat-bubble illustration and a single import action in the empty library. Chat search and the toolbar import shortcut appear with existing chats. The button opens the existing Files and Folder flow.
- Updated `tool/check_edge_archive.cjs`, `tool/check_edge_folder_import.cjs`, `tool/check_edge_release.cjs`, and this log for the first-run action. Inspected the dark-theme Edge captures at 508 and 360 CSS px. Folder import passed with Enter at both widths, and the 508 px archive smoke test passed. The separate 24,000-message audit reached import review through the new button and timed out waiting for the reader after the Save keyboard step. The web release build and `git diff --check` passed. Targeted Flutter analysis reported the existing Material import deprecation.

## 2026-12-19 - Clarify the folder import destination

- Updated `lib/import/whatsapp_folder_review.dart` to separate the selected-export count, destination field, and Continue action. Added help for creating a separate chat or adding exports to an existing one.
- Updated `tool/check_edge_folder_import.cjs` and this log. The Edge folder import check passed at 514 and 360 CSS px, including adding exports to an existing chat. Inspected the destination footer capture at 514 CSS px. The capture run later hit a disk-space error, and both complete checks passed with captures disabled. The web release build and `git diff --check` passed. Targeted Flutter analysis reported only the existing Material import deprecation.

## 2026-12-19 - Separate participant questions and group the import review

- Updated `lib/import/whatsapp_folder_review.dart` to separate Chat details, Who is You?, Private contact or Group members, and Message matching. The final review shows Destination, Exports, Messages, and Attachments separately with aligned counts and expandable file details.
- Updated `tool/check_edge_folder_import.cjs`, `docs/UI_UX_DESIGN_BRIEF.md`, and this log. The Edge folder check passed at 514 and 360 CSS px. It confirmed that the private-contact checkbox enables Review, that an expanded missing attachment is exposed separately from its toggle, and that Save stays visible at a 690 px viewport height. Inspected settled screenshots of both screens at 514 px. The release web build and `git diff --check` passed. Targeted Flutter analysis reported only the existing Material import deprecation.

## 2026-12-19 - Simplify the import picker and conversation review

- Updated `lib/import/whatsapp_import_page.dart` with side-by-side Files and Folder tiles and a separate full-width picker action. Updated `lib/import/whatsapp_folder_review.dart` to keep the chat decision above the scrolling cards and the destination and Continue action below them. Different chats mode selects a conversation directly on its card.
- Updated `tool/check_edge_folder_import.cjs`, `docs/UI_UX_DESIGN_BRIEF.md`, and this log. The Edge folder flow passed at 425 and 360 CSS px. The check scrolled through an expanded 50-export list while both decisions and Continue stayed visible, then switched to Different chats and verified that both conversation summaries were available. It also exercised sender mapping, the final save, and appending to an existing chat. Reviewed settled 425 px screenshots. The release web build and `git diff --check` passed. Targeted Flutter analysis reported the existing Material import deprecations. Android device testing remains open.

## 2026-12-18 - Implement Edge folder import

- Created `lib/import/whatsapp_folder_sources.dart` and `lib/import/whatsapp_folder_review.dart`. Updated `lib/import/whatsapp_import_page.dart`, `lib/import/whatsapp_archive_messages.dart`, `lib/platform/archive_file_picker.dart`, `lib/platform/archive_file_picker_web.dart`, `lib/archive/browser_archive.dart`, `lib/archive/archive_store.dart`, and `lib/app/vault_home.dart` for local folder selection, conversation review, sender aliases, and a single transactional browser save.
- Created `tool/check_whatsapp_folder.dart` and `tool/check_edge_folder_import.cjs`. Updated `tool/check_edge_archive.cjs` to run the folder fixture when requested. Updated `README.md`, `docs/PRD.md`, `docs/APP_FLOW.md`, `docs/TRD.md`, `docs/DATA_SCHEMA.md`, `docs/IMPLEMENTATION_PLAN.md`, and this log with implementation status.
- Updated `lib/app/chat_vault_app.dart` and `lib/theme/vault_style.dart`. Created `lib/platform/browser_emoji_font.dart` and `lib/platform/browser_emoji_font_web.dart`. Added `web/NotoColorEmoji.ttf` and `web/NotoColorEmoji-OFL.txt` from the pinned [Noto Emoji v2.051 release](https://github.com/googlefonts/noto-emoji/releases/tag/v2.051) so the tested emoji sender labels can render with a font served from the app origin.
- The domain assertions and initial web build passed. The mixed-folder scenario selected one chat from 50 related exports and one different export, mapped renamed senders and an emoji self alias, skipped an exact copy and unrelated files, attached a referenced PDF, and appended to the existing chat. The final release web build, folder check, archive smoke check, 24,000-message Edge release audit, and `git diff --check` passed. Flutter analysis reported only Material import deprecation notices. Inspected the folder review in Edge at 425 px and verified no external requests in the folder fixture. The build and screenshot were generated in ignored `build/web/` and the system temporary directory, respectively. Android folder selection is outside this web implementation. Exact cross-import file detection is available when the earlier import has a stored digest.

## 2026-12-18 - Folder import requirements

- Updated `docs/PRD.md`, `docs/APP_FLOW.md`, `docs/UI_UX_DESIGN_BRIEF.md`, `docs/TRD.md`, `docs/DATA_SCHEMA.md`, `docs/IMPLEMENTATION_PLAN.md`, and this log. The approved flow defaults to Files, analyzes selected folders locally, asks whether suggested conversations are the same or different, and imports the selected sources into one new or existing chat per confirmation.
- Documented multi-label You selection, private contact confirmation, group nickname mappings, exact-copy detection, conservative message overlap, and review of skipped or ambiguous files. Preserved the original source labels and the existing merge choice in the plan.
- Reviewed the six planning documents for consistency and ran `git diff --check` on the documentation. This entry records planning only. Folder import implementation and Edge verification remain pending.

## 2026-12-18 - Export accessibility follow-up

- Reproduced the six axe `region` findings and the “Back Back” name with the existing Edge release audit. Updated `lib/settings/archive_backup_page.dart` to expose the backup route as a main landmark, provide one accessible Back label, announce backup feedback, and retain focus on the export action while blocking a second export in progress. Updated `lib/chats/chat_reader.dart` to disable unnecessary autofill on chat search so Edge does not expose a dormant search textbox outside the export landmark. Updated `tool/check_edge_release.cjs`, `tool/check_edge_archive.cjs`, `README.md`, and this log. The release audit now requires axe and checks export and Settings focus order, focus after download and Back, and export status. The archive smoke check locates restore errors in the main landmark so it does not match the live announcement as a second copy.
- The Edge release audit passed with zero axe violations. At 320 CSS px, Tab visited Back, Text only, and Include media in ZIP in that order, and Shift+Tab reversed it. Focus stayed on Text only after download and returned to Export chat after keyboard Back. The Settings traversal reached the theme switch, import date order, export, restore, help, and the three navigation tabs. The release web build, Edge archive smoke check, and `git diff --check` passed. Targeted Flutter analysis passed with existing Material import deprecation notices. One earlier smoke run timed out in the Calls name filter. The final clean run passed that step.
- Live Edge at 200% page zoom showed the full heading, wrapping instructions, and both export controls. Windows Narrator Speech Recap confirmed the main landmark, heading, single Back name, export button names, and ZIP download announcement. Live screen-reader coverage used Narrator in Edge.

## 2026-12-18 - Media and Calls pages in Chat details

- Updated `lib/chats/chat_details_page.dart` and `lib/chats/chat_detail_entries.dart` with two chat-scoped destinations. All media contains saved attachments, unavailable references, and unattached files. Chat calls shows the active chat's archived call records, including from an unlocked protected chat. Attachment viewing and jumps to the original reader entries use the existing behavior.
- Updated `lib/import/whatsapp_import_summary.dart`, `docs/APP_FLOW.md`, `tool/check_edge_archive.cjs`, and this log. The Edge check covers omitted media, the jump back to the reader, calls in an unlocked chat, an empty call list in another chat, and unattached file downloads.
- Flutter analysis passed with the three existing Material import deprecation notices. The release web build, Edge archive smoke checks at 425 and 486 px, and `git diff --check` passed. Inspected settled dark-mode captures of both pages at 486 px. Build output and screenshots were generated in ignored `build/web/` and the system temporary directory, respectively. Android device verification remains open.

## 2026-12-18 - Graphify refresh blocked by Python runtime

- Attempted `graphify update .` with the existing `.graphifyignore` allowlist. The installed Python 3.13 Store launcher could not start in this sandbox. Running its installed Graphify package through Python 3.14 reached extraction but failed with `No module named 'tree_sitter._binding'` because the available native binding targets Python 3.13. A workspace-local Python 3.13 installation failed because the package host could not be resolved.
- Modified only `docs/DEVELOPMENT_LOG.md` for this entry. The existing `graphify-out/graph.json`, `graphify-out/graph.html`, and `graphify-out/GRAPH_REPORT.md` remain at 1,262 nodes, 1,891 edges and 61 communities; they do not yet include the new `shareableMedia` and `revokeSharedMedia` code. Once the Python 3.13 Graphify launcher is usable, run `graphify update .`, verify those symbols, and update the report's project map if needed.

## 2026-12-18 - Android attachment lock access

- Modified `android/app/src/main/kotlin/com/example/chat_vault/ArchiveDatabase.kt` to expose a media lookup that rejects attachments belonging to chats with an active lock. Modified `ArchiveMediaProvider.kt` to apply that lookup to external readers for type, metadata and file access while retaining same-app video playback.
- Modified `android/app/src/main/kotlin/com/example/chat_vault/MainActivity.kt` to refuse external attachment sharing from a locked chat and revoke previously granted archive-media URIs when a new lock is committed. Modified `lib/chats/archive_attachment_viewer.dart` to explain why locked-chat files cannot open in another app. Android videos continue playing inside ChatVault.
- Modified `android/app/src/androidTest/kotlin/com/example/chat_vault/ArchiveVaultInstrumentation.kt` to check that media becomes unshareable after locking and shareable again after removing the lock. Modified this log. `git diff --check` passed. The instrumentation and Android build were not run in this session; they remain the next verification step on a build-capable Android toolchain/device. A file descriptor already opened by another app before locking cannot be withdrawn; the app-level lock does not encrypt source media.

## 2026-12-18 - Clarify browser catalog projection

- Modified `lib/archive/browser_archive.dart` to collect call entries in a named list before building the catalog summary. The locked-chat guard and sender-name mapping remain explicit, and the projection still skips ordinary message objects.
- Modified this log. Archive projection and browser backup assertions passed with `dart --enable-asserts` using the local package configuration; `git diff --check` passed. The Edge build limitation recorded below remains, so rendered behavior has not been rechecked in this session.

## 2026-12-18 - Browser catalog projection performance

- Modified `lib/archive/browser_archive.dart` so browser catalog loading projects call entries directly and skips constructing message objects for the rest of each chat. Opening a chat still constructs its full reader projection. Call navigation resolves the stable event ID in the opened reader.
- Modified this log. A local synthetic 24,000-message probe measured ten catalog loads at 266 ms with the original projection and 12 ms with the narrower projection. The archive projection and browser backup assertions passed, as did a disposable catalog equivalence check for call IDs, sender names, imports and locked-chat exclusion. The web build and Edge audit are blocked because this session cannot write the Flutter SDK lockfile outside the workspace. The browser's whole-snapshot IndexedDB storage remains a scaling limit.
- Tried reusing a secure random generator for ID creation. A 24,000-ID probe measured 48 ms with separate generators and 45 ms with one; the difference was too small to justify the change, so it was reverted. Temporary probes under `.tmp/` were removed after measurement.

## 2026-12-18 — Graphify refresh

- Ran `graphify update .` with the existing allowlist. Regenerated `graphify-out/graph.json`, `graphify-out/graph.html`, and `graphify-out/GRAPH_REPORT.md`, along with the extraction cache and a dated graph backup. Restored the report's project map and added the Android video player to it. Updated this log.
- The graph has 1,262 nodes, 1,891 edges, and 61 communities. Graphify lookups confirmed `ArchiveVideoActivity` and `archiveEntryDisplayTitle`. The incremental refresh reused existing documentation concepts, skipped the Android manifest, and repaired 61 metadata fields. App tests were outside this graph refresh.

## 2026-12-17 — Android video preview labels and hover

- Updated `lib/chats/archive_attachment_viewer.dart`, `lib/chats/message_bubble.dart`, `lib/chats/chat_detail_entries.dart`, `lib/chats/chat_reader.dart`, `android/app/src/main/kotlin/com/example/chat_vault/ArchiveVideoActivity.kt`, `android/app/src/main/kotlin/com/example/chat_vault/MainActivity.kt`, and this log. Saved Android videos use a thumbnail or a generic action label in the reader and attachment lists. Search and starred entries use a generic video title, and the player no longer receives a displayed filename. Pointer hover changes the play icon color instantly. Playback still uses the original private attachment ID.
- The offline arm64 debug build, Flutter analysis with existing Material deprecation notices, and `git diff --check` passed. Installed the update on the Samsung SM-E055F. A synthetic H.264 MP4 showed a filename-free thumbnail and played in a filename-free player. The Android UI hierarchy exposed the thumbnail button as Play video. Removed the synthetic chat and its temporary files. A physical pointer hover and the browser version were outside the device check.

## 2026-12-17 — Android video thumbnails and playback

- Created `android/app/src/main/kotlin/com/example/chat_vault/ArchiveVideoActivity.kt` and updated `android/app/src/main/AndroidManifest.xml`, `android/app/src/main/kotlin/com/example/chat_vault/MainActivity.kt`, and `android/app/src/main/kotlin/com/example/chat_vault/ArchiveDatabase.kt`. The private player uses an archive URI and Android’s built-in playback controls. The bridge validates the attachment and chat access before playback or thumbnail extraction.
- Updated `lib/archive/archive_store.dart`, `lib/chats/archive_attachment_viewer.dart`, `lib/chats/chat_detail_entries.dart`, `lib/chats/message_bubble.dart`, and this log. Android message and attachment list rows show a local video thumbnail with a play affordance. The app shows a placeholder if Android cannot extract a frame.
- The offline arm64 debug build passed and was installed with `adb install -r`. On the Samsung SM-E055F, imported a synthetic ZIP, verified its matched H.264 MP4 showed a real thumbnail, watched playback in ChatVault, and used Close to return to the chat. Removed the synthetic chat and temporary ZIP, text, and clip. `flutter analyze --no-pub --no-fatal-infos` passed with 20 Flutter Material import deprecation notices. Other codecs, protected-chat playback, and browser regression checks remain unverified in this pass.

## 2026-12-17 — Samsung debug launch

- Flutter detected the connected Samsung SM-E055F. The online debug build retried a slow download of the Kotlin 2.3.20 compiler. Reused the existing isolated Gradle cache and local Maven init script with `:app:assembleDebug --offline -Ptarget-platform=android-arm64`. The build passed in 2 minutes 24 seconds and generated `build/app/outputs/flutter-apk/app-debug.apk`.
- Installed the APK with `adb install -r` and launched ChatVault. Android reported a successful cold start. Verified that Chats, the import action, and Settings were visible and that ChatVault remained in the foreground. Device feature and instrumentation checks remain open.

## 2026-12-17 — Graphify refresh

- Ran `graphify update .` with the existing allowlist. Regenerated `graphify-out/graph.json`, `graphify-out/graph.html`, `graphify-out/GRAPH_REPORT.md`, and the local extraction cache and backup metadata. Restored the report’s project map and recorded the refresh here.
- The graph has 1,232 nodes, 1,839 edges and 62 communities. Lookups located ZIP import, browser backups, in-app video, the Edge release audit and the light-mode search style. Graphify carried forward existing documentation concepts, skipped the Android manifest and repaired 182 metadata fields. App tests were skipped for this graph refresh.

## 2026-12-16 — Light-mode control contrast

- Updated `lib/theme/vault_style.dart` and `lib/app/vault_home.dart`. Added a visible light search-field outline, used the deep-green primary color for selected navigation, and increased the light glass tint over changing backgrounds.
- Updated `tool/check_edge_release.cjs` with rendered light-tab contrast and a search-outline contrast check. The release web build, narrow Edge release audit, and `git diff --check` passed. The selected tab measured 7.40:1 against its neighboring surface and its label measured 7.83:1. The search outline palette measured 4.02:1 against the page background. Wide layout and Android device checks were outside this verification.

## 2026-12-16 — Edge accessibility and large-archive audit

- Created `tool/check_edge_release.cjs` and updated `tool/check_edge_archive.cjs` to run it with `CHATVAULT_EDGE_RELEASE_AUDIT=1`. The audit builds its 24,000-message WhatsApp fixture in memory and exercises the real Edge importer, reader, search and backup on a fresh browser profile. It also checks keyboard activation, Edge accessibility names, narrow reflow, theme contrast and the reduced-motion preference.
- Updated `lib/chats/chat_reader.dart` to focus the newly opened search field after the frame and remove its duplicate semantics label. The Edge audit exposed both issues while opening search by keyboard.
- The release web build, Edge audit and `git diff --check` passed. The final run checked a 1,980,867-byte synthetic export with 24,000 messages. Review took 999 ms, save and open 5,595 ms, the scroll sample 124 ms, a search for the last message 178 ms, and a text backup 1,545 ms. The 11,809,388-byte backup contained all 24,000 unique message IDs.
- Edge exposed accessible names for the reader controls and the tested actions accepted keyboard activation. The export layout fit 320 CSS px at 2× device scaling. Sampled dark and light headers measured 15.78:1 and 13.29:1. The flow ran with reduced motion emulated. Axe flagged six export nodes outside landmarks, and Edge exposed a duplicate Back label in the narrow export view. The automated Tab probe did not establish the full focus order. Live screen-reader, actual browser zoom, and visual motion comparisons remain open.

## 2026-12-16 — Edge video playback and sender choice

- Created `lib/chats/archive_video.dart` and `lib/chats/archive_video_web.dart`. Updated `lib/chats/archive_attachment_viewer.dart` with an in-app video dialog that reads saved bytes, uses a temporary local browser URL, and keeps a download action for unsupported codecs.
- Updated `lib/import/whatsapp_import_page.dart` with a sender card for exports without an unambiguous You label. The source label can be an emoji. Checked the provided export locally and kept its contents out of fixtures and the repository.
- Updated `README.md`, `docs/PRD.md`, `docs/APP_FLOW.md`, `docs/UI_UX_DESIGN_BRIEF.md`, `tool/check_edge_archive.cjs` and this log. Flutter analysis, the release web build, the Edge smoke check at 490 px, and `git diff --check` passed. Edge verified that an explicit You label skips the picker, an emoji selected in a synthetic dotted-date export saves as the outgoing sender, and a local WebM plays in the dialog and detaches on close. Other codecs and Android device behavior were outside the playback check.

## 2026-12-16 — Browser WhatsApp ZIP and attachments

- Created `lib/import/browser_whatsapp_files.dart`. Updated `lib/platform/archive_file_picker_web.dart`, `lib/import/whatsapp_import_candidate.dart`, `lib/import/whatsapp_import_page.dart`, `lib/import/whatsapp_import_summary.dart`, `lib/app/vault_home.dart`, and `lib/settings/archive_help_page.dart` to validate stored and deflated ZIP entries and review matched, missing, unattached and skipped files. Browser staging is in memory.
- Updated `lib/archive/browser_archive.dart`, `lib/archive/archive_store.dart`, `lib/archive/browser_backup.dart`, and `lib/chats/archive_attachment_viewer.dart` to commit attachment bytes, links and source ownership together, preserve shared files on deletion, preview local images and download other supported attachments.
- Updated `tool/check_edge_archive.cjs`, `tool/check_browser_backup.dart`, `README.md`, `docs/TRD.md`, `docs/DATA_SCHEMA.md`, `docs/IMPLEMENTATION_PLAN.md` and this log. Browser import accepts ZIPs up to 32 MiB, with a 64 MiB batch budget. Multiple conversations are reviewed and confirmed individually. The Dart archive assertions, Flutter analysis, release web build, Edge smoke check at 490 px, and `git diff --check` passed. Edge verified deflated ZIPs, loose companion review, an image preview, linked and unattached file downloads, and unchanged browser data after damaged and canceled imports. Android devices and real-world export samples remain unverified.

## 2026-12-16 — Export backup spacing

- Updated `lib/settings/archive_backup_page.dart` with 24-unit page insets and separation before the export actions, 48-unit minimum button heights, and a 12-unit gap between buttons. Added spacing before the conditional lock note.
- Updated `tool/check_edge_archive.cjs` to check the rendered button sizes and separation. The release web build, Edge smoke check at 490 px, and `git diff --check` passed. Edge confirmed both export buttons were at least 48 px high with a gap of at least 12 px after setting standard density on those controls. Android device verification remains open.

## 2026-12-16 — Portable browser backup and restore

- Created `lib/archive/browser_backup.dart`. Updated `lib/archive/browser_archive.dart`, `lib/archive/archive_store.dart`, both `lib/platform/archive_file_picker*.dart` files, `lib/settings/archive_backup_page.dart`, `lib/settings/settings_tab.dart`, `lib/chats/chat_details_page.dart`, and `lib/chats/archive_attachment_viewer.dart`. Added local web backup download, reviewed restore, stable backup IDs, attachment download, and a single IndexedDB commit. Standard bulk export skips locked chats and all exported files omit lock records.
- Updated `pubspec.yaml` and `pubspec.lock` for the ZIP codec. Updated `tool/check_edge_archive.cjs`, `README.md`, `docs/TRD.md`, `docs/IMPLEMENTATION_PLAN.md`, and this log. The browser format accepts browser backups up to 64 MiB with stored ZIP entries. Android-format interoperability and direct WhatsApp ZIP and media import are outside this change.
- Created `tool/check_browser_backup.dart` to verify text and media restore and the deletion of attachment bytes when their final linked message is removed. The Dart assertions, Flutter analysis, and release web build passed. Edge verified single and bulk export, exclusion of locked chats from bulk export, stable message IDs, matching attachment bytes, duplicate review, and unchanged IndexedDB data after a damaged ZIP was rejected. `git diff --check` passed. Next, implement direct browser import of WhatsApp ZIPs and companion attachments.

## 2026-12-15 — Web-first portfolio release plan

- Updated `AGENTS.md`, `README.md`, `docs/PRD.md`, `docs/APP_FLOW.md`, `docs/UI_UX_DESIGN_BRIEF.md`, `docs/TRD.md`, `docs/DATA_SCHEMA.md`, `docs/IMPLEMENTATION_PLAN.md`, and this log. Set the release order and documented the portfolio link, synthetic sample, browser ZIP and attachments, portable backups, license, accessibility and large-archive gates. Kept current local password protections and basic data-preservation checks for an optional Android release.
- Compared the official Vercel Hobby and GitHub Pages documentation. Recorded Vercel Hobby as the recommended candidate and GitHub Pages as an alternative with a dedicated origin. The production address and license choice are still open.
- The owner approved the web-first release on Vercel Hobby. Updated `README.md` and `docs/IMPLEMENTATION_PLAN.md` to record the decision. The production address will be set at deployment after the web release requirements are met.
- Reviewed the updated documents for release-scope consistency and ran `git diff --check`, which passed. Next, implement browser ZIP and attachment import and portable backups, then complete the release checks before publishing.

## 2026-12-15 — Documentation and Graphify refresh

- Updated `README.md`, `docs/PRD.md`, `docs/UI_UX_DESIGN_BRIEF.md`, `docs/TRD.md`, `docs/DATA_SCHEMA.md`, `docs/IMPLEMENTATION_PLAN.md`, and this log. Aligned the public walkthrough, reader expectations, storage notes, and verification status with captions, system notices, date navigation, aliases, and Undo.
- Ran `graphify update .` with the existing project allowlist. Regenerated `graphify-out/graph.json`, `graphify-out/graph.html`, `graphify-out/GRAPH_REPORT.md`, and Graphify’s local cache and backup metadata. Restored the report’s project map. The graph contains 1,089 nodes, 1,670 edges, and 53 communities. Queries located the caption projection, system notice, date jump, personal contact alias, and Undo code. The `whatsAppOmission` helper is linked from the report’s project map. `git diff --check` passed.
- Carried forward existing documentation concepts. Graphify skipped the Android manifest, partially extracted the Android instrumentation source, and repaired 157 graph metadata fields. App tests were skipped for this documentation and graph refresh.

## 2026-12-15 — Attachment captions and WhatsApp notices

- Updated `lib/import/whatsapp_text_parser.dart`, `lib/archive/archive_models.dart`, `lib/chats/message_bubble.dart`, and `lib/chats/chat_detail_entries.dart`. Recognize multiline captions on omitted attachments and center explicit senderless WhatsApp notices. Keep the raw source body, support previously saved imports, and omit the message-history action from notice text.
- Updated `docs/APP_FLOW.md`, `tool/check_media_evidence.dart`, `tool/check_edge_archive.cjs`, and this log. Checked the supplied export locally and used synthetic fixtures for verification. Media, call, and merge assertions, the offline release web build, Edge smoke checks at 400 and 1,200 px, and `git diff --check` passed. Analysis reported the existing 19 Material import deprecations. Android device verification remains pending.

## 2026-12-14 — Seven-second delete undo

- Created `lib/chats/archive_delete_undo.dart` for the seven-second Undo notification. Updated `lib/app/vault_home.dart` and `lib/chats/chat_details_page.dart` for chat and import deletion, picture removal, and group-link removal. Keep the underlying data until the notification times out. Hide pending chats and imports in the UI and restore them immediately on Undo.
- Updated `docs/APP_FLOW.md`, `tool/check_edge_archive.cjs`, and this log. Edge checks cover picture Undo and both Undo and expiry for chats and imports. The offline release web build, 400 and 1,200 px Edge smoke checks, and `git diff --check` passed. Flutter analysis reported only Material import deprecations. Group-link removal and Android device behavior remain unverified.

## 2026-12-14 — Personal-chat contact aliases

- Updated `lib/archive/archive_models.dart`, `lib/chats/chat_details_page.dart` and `lib/import/whatsapp_import_page.dart`. The local title is also the display alias for the sole identified contact in a personal chat, including earlier imports. Sender labels, quoted names, search and participant display use the alias. Group names, identity mappings and raw source labels stay intact.
- Updated `docs/APP_FLOW.md`, `tool/check_archive_projection.dart`, `tool/check_edge_archive.cjs`, and this log. Added coverage for imported aliases, rename and reload, group and unidentified-sender behavior, and preserved source identity. The archive projection and merge assertions, offline release web build, Edge smoke checks at 400 and 1,200 px, and `git diff --check` passed. Flutter analysis reported the existing 18 Material deprecation notices. Android device verification remains pending.

## 2026-12-14 — Reader date navigation

- Updated `lib/chats/chat_reader.dart` and `lib/archive/archive_models.dart`. Added a calendar beside Search messages that goes to the first entry for the chosen day. A compact floating pill follows the first visible date across both lazy list sections without intercepting input. The reader retains the archive’s existing order.
- Updated `docs/APP_FLOW.md`, `docs/PRD.md`, `docs/UI_UX_DESIGN_BRIEF.md`, `tool/check_archive_projection.dart`, `tool/check_edge_archive.cjs`, and this log. The checks cover the date index, choosing a day, and the floating date changing on scroll. The archive projection assertions, offline release web build, Edge smoke checks at 400 and 1,200 px, screenshot inspection, and `git diff --check` passed. Flutter analysis reported the existing 18 Material deprecation notices. Android device verification remains pending.

## 2026-12-14 — Import screen hierarchy

- Updated `lib/import/whatsapp_import_page.dart` and `lib/import/whatsapp_import_summary.dart`. Centered the import form at wide widths, gave file selection a dedicated panel, grouped the reviewed file and its counts, moved notes into a separate card, and grouped append controls. Kept the existing import decisions, checks, and save flow.
- Updated `docs/UI_UX_DESIGN_BRIEF.md`, `tool/check_edge_archive.cjs`, and this log. The Edge check exercises file selection, review with import notes, and append. The offline release web build, Edge smoke checks at 360, 490, and 1,200 px, and `git diff --check` passed. Inspected the rendered selection, review and append states. Flutter analysis reported the existing 18 Material deprecation notices. Android device verification remains pending.

## 2026-12-14 — Floating navigation hover insets

- Updated `lib/app/vault_home.dart` to use the same inset pill for the selected fill and the hover, focus, and press effects. Each tab retains its 48-unit tap target.
- Updated `tool/check_edge_archive.cjs` and this log. The Edge capture shows hover on Calls alongside the selected Settings pill. The offline release web build, 360 px Edge smoke check, visual inspection and `git diff --check` passed. Android device verification remains pending.

## 2026-12-14 — Floating navigation spacing

- Updated `lib/app/vault_home.dart` so the selected pill has a 4-unit inset wherever it meets the edge of the bar. Reduced the visible pill height from 48 to 40 units while keeping each tab’s tap target at least 48 units tall.
- Updated `tool/check_edge_archive.cjs` and this log. The narrow Edge capture selects Settings to match the supplied example and checks all three tap target heights. The offline release web build, 360 px Edge smoke check and `git diff --check` passed. Android device verification remains pending.

## 2026-12-14 — Forwarded messages and omitted attachments

- Updated `lib/import/whatsapp_text_parser.dart` and `lib/archive/archive_models.dart` to recognize English forwarding and typed omission markers. The reader derives the display from the archived body for older imports too. Raw message text and merge identity stay intact. An omitted filename is display evidence, with no file to match or open.
- Updated `lib/chats/message_bubble.dart`, `lib/chats/chat_detail_entries.dart`, and `lib/chats/chat_reader.dart`. Forwarded entries show an italic arrow label. Unavailable attachments show icons, names when present, and an availability status. Chat details and search use the readable attachment names.
- Updated `docs/APP_FLOW.md`, `docs/PRD.md`, `docs/UI_UX_DESIGN_BRIEF.md`, and this log. Extended `tool/check_media_evidence.dart` and `tool/check_edge_archive.cjs` with synthetic markers for parsing, earlier imports, and reader presentation. Inspected the supplied export locally to confirm the marker forms.
- The media-evidence assertions, offline release web build, Edge smoke checks at 360 and 1,200 px, and `git diff --check` passed. Inspected rendered PDF, image and forwarded text bubbles at both widths. Flutter analysis reported the existing 18 Material deprecation notices. Localized markers and Android device rendering were outside this check.

## 2026-12-14 — Reader hover and per-chat lock removal

- Updated `lib/chats/chat_reader.dart` so the avatar and chat name highlight the full rectangular title row. Updated `lib/chats/chat_details_page.dart`, `lib/chats/chat_password_dialog.dart`, and `lib/app/vault_home.dart` to offer **Remove lock** from Chat details. Removal asks again for that chat’s password and uses its existing daily attempts.
- Updated `lib/archive/archive_store.dart`, `lib/archive/browser_archive.dart`, `android/app/src/main/kotlin/com/example/chat_vault/ArchiveDatabase.kt`, and `android/app/src/main/kotlin/com/example/chat_vault/MainActivity.kt`. Replace the verified lock record with no record in one local transaction. Preserve the chat’s messages and metadata, and refresh the reader, Chats and Calls after removal.
- Updated `README.md`, `docs/APP_FLOW.md`, `docs/DATA_SCHEMA.md`, `docs/PRD.md`, `docs/TRD.md`, `docs/UI_UX_DESIGN_BRIEF.md`, and this log. Extended `tool/check_edge_archive.cjs` for a wrong password, cancellation, successful removal and reopening after reload. Extended `android/app/src/androidTest/kotlin/com/example/chat_vault/ArchiveVaultInstrumentation.kt` for a stale record, successful deletion of the lock record and preserved chat data.
- The release web build with `--no-web-resources-cdn`, Edge smoke checks and hover captures at 360 and 1,200 px, all six Dart checks with assertions enabled, and `git diff --check` passed. Flutter analysis reported the existing 18 Material deprecation notices. Android device instrumentation remains pending.

## 2026-12-14 — Calls date filter dialog

- Updated `lib/calls/archive_calls_tab.dart` and `docs/UI_UX_DESIGN_BRIEF.md`. The Calls **Filter** button opens a dialog with separate Start date and End date calendars. Each calendar can jump to a year, and the dialog displays the full dates on separate rows. Apply is disabled when the end date precedes the start date.
- Updated `tool/check_edge_archive.cjs` and this log. The smoke check selects dates two years apart through the separate calendars. Used Graphify to locate the Calls filter. The release web build, 360 px and 1,200 px Edge smoke checks, Dart archive projection check, and `git diff --check` passed. Flutter analysis reported the existing 18 Material deprecation notices. Android device verification remains pending.

## 2026-12-14 — Calls date range and chat details header

- Updated `lib/calls/archive_calls_tab.dart` and `lib/archive/archive_models.dart`. The Calls filter accepts an inclusive start and end date, combines with chat-name filtering, and applies the selected sort. Clearing the range restores calls with unknown dates.
- Updated `lib/chats/chat_reader.dart`. The profile picture and local chat name form one accessible Chat details button. Removed the separate info icon. The plus button still adds imports.
- Updated `docs/APP_FLOW.md`, `docs/PRD.md`, `docs/UI_UX_DESIGN_BRIEF.md`, `docs/TRD.md`, and this log. Used Graphify to trace the reader and Calls code before editing.
- Updated `tool/check_archive_projection.dart` and `tool/check_edge_archive.cjs` for inclusive bounds, combined filters, clearing dates, and keyboard activation of the header. All six Dart checks, the web release build, and Edge smoke checks at 425 and 1,200 px passed. `git diff --check` passed. Analysis reported the existing 18 Material deprecation notices. Android device verification remains pending.

## 2026-12-14 — Graphify refresh

- Ran `graphify update .` with the existing source allowlist. Regenerated `graphify-out/graph.json`, `graphify-out/graph.html`, `graphify-out/GRAPH_REPORT.md`, and the local Graphify cache and backup metadata. Updated the report’s navigation and recorded the refresh here.
- Verified 1,007 nodes, 1,581 relationships and 51 communities. The graph resolves the current Calls tab and sort option, import date preference, and password dialog. All previous semantic edges were retained.
- Reused existing documentation concepts. Full semantic re-extraction and app tests were skipped. The Android manifest remains unclassified, and the Kotlin instrumentation file was only partly parsed.

## 2026-12-13 — Calls filters and sorting

- Updated `docs/APP_FLOW.md`, `docs/PRD.md`, `docs/TRD.md`, `docs/UI_UX_DESIGN_BRIEF.md`, and this log. Specified combined chat-name and date filters, with newest-first or A–Z sorting.
- Updated `lib/calls/archive_calls_tab.dart` and `lib/archive/archive_models.dart`. Name matching uses the local chat title and ignores case. The date filter matches a single known calendar date. Filters combine before sorting, and locked calls stay excluded.
- Updated `tool/check_archive_projection.dart` and `tool/check_edge_archive.cjs` to verify combined filters, both sort orders, date selection and clearing, and locked-chat exclusion. All six Dart checks passed. Analysis reported only 18 Material deprecation notices. The release build and Edge smoke checks passed at 425 and 1,200 px. Android device verification remains pending.

## 2026-12-13 — Simpler import review and tighter navigation

- Updated the import and design docs before implementation. The review relies on detected type and sender attribution. Settings holds the date-order fallback, and the reader displays full month names.
- Updated `README.md`, `docs/APP_FLOW.md`, `docs/PRD.md`, `docs/TRD.md`, `docs/DATA_SCHEMA.md`, `docs/UI_UX_DESIGN_BRIEF.md`, and this log. Updated `lib/import/whatsapp_import_page.dart`, `lib/import/whatsapp_import_summary.dart`, `lib/import/whatsapp_import_candidate.dart`, and `lib/import/whatsapp_text_parser.dart`. Imports classify chat type, recognize You without asking, and preserve source attribution if no identity is available.
- Updated `lib/settings/settings_tab.dart`, `lib/archive/archive_store.dart`, `lib/archive/archive_models.dart`, and `lib/archive/browser_archive.dart` for saved date-order preferences, full-month display, and preservation of new sender attribution on append. Updated Android `MainActivity.kt` and `android/app/src/main/res/xml/archive_backup_rules.xml` for local-only preference storage. Reduced the floating bar’s vertical insets in `lib/app/vault_home.dart` while retaining the 48-unit tap target.
- Updated `tool/check_archive_projection.dart`, `tool/check_whatsapp_call.dart`, and `tool/check_edge_archive.cjs`. Flutter analysis reported only 18 Material deprecations. All six Dart checks passed. The release build passed Edge smoke tests at 425 and 1,200 px, covering detected chat types, sender handling, a saved date preference after reload, full month names, and merge. `git diff --check` passed. Android device verification remains pending.

## 2026-12-13 — Floating navigation and lock dialog refinement

- Updated `docs/UI_UX_DESIGN_BRIEF.md`, `docs/APP_FLOW.md`, `README.md`, and this log before implementation. The brief specifies a text-only frosted bar over scrolling content, gesture and keyboard row actions, and spaced password fields.
- Updated `lib/app/vault_home.dart`, `lib/theme/vault_style.dart`, `lib/calls/archive_calls_tab.dart`, and `lib/settings/settings_tab.dart` so the narrow navigation overlays scrolling content while the last row can scroll above it. Removed the visible overflow button and kept long press, right-click, and keyboard row actions.
- Updated `lib/chats/chat_password_dialog.dart` for dialog and field spacing. Updated `tool/check_edge_archive.cjs` to exercise the row menu without the overflow button and to capture synthetic screenshots under `.tmp/floating-nav-review/` during review.
- Flutter analysis reported only 18 Material deprecation notices. The release web build and Edge smoke checks passed at 425 and 1,200 px, and `git diff --check` passed. Reviewed the rendered narrow dialog and bar. Android device and assistive-technology verification remain pending.

## 2026-12-13 — Implemented local per-chat locks and row actions

- Created `lib/archive/chat_lock_policy.dart`, `lib/chats/chat_password_dialog.dart`, `lib/platform/chat_password_native.dart`, `lib/platform/chat_password_web.dart`, and `tool/check_chat_lock_policy.dart`.
- Updated `lib/app/chat_vault_app.dart`, `lib/app/vault_home.dart`, `lib/archive/archive_models.dart`, `lib/archive/archive_store.dart`, `lib/archive/browser_archive.dart`, `lib/chats/chat_details_page.dart`, `lib/chats/locked_chats_page.dart`, and `lib/settings/settings_tab.dart`. Added row actions, independent password dialogs and retry state, reader relock, and visible pin and lock indicators. Removed the ordinary Settings vault and AI/account entries. Preserved a read-only path for existing encrypted chats.
- Updated `MainActivity.kt`, `ArchiveDatabase.kt`, and `ArchiveTransfer.kt` in the Android adapter, and extended `ArchiveVaultInstrumentation.kt`. Android schema v5 adds per-chat lock records and bulk exports omit locked chats. Browser lock state lives in IndexedDB. Both platforms use salted PBKDF2 verifiers without adding archive encryption.
- Updated `tool/check_edge_archive.cjs`, `README.md`, `docs/DATA_SCHEMA.md`, `docs/TRD.md`, and this log. Verification results are recorded below.
- `flutter analyze --no-pub --no-fatal-infos` passed with 18 Material import deprecation notices. All six Dart assertion checks passed. A new release web build passed the Edge smoke check at 425 and 1,200 px, including pin and lock indicators, password isolation, the retry limit after reload, Calls filtering, and confirmed deletion. Android Gradle could not obtain the required Kotlin plugin and Android builder JARs in this environment, so APK and instrumentation verification remain pending. No device data was used. APK signing and publication are separate release work.

## 2026-12-13 — Local-only release and per-chat lock plan

- Updated `README.md`, `docs/PRD.md`, `docs/APP_FLOW.md`, `docs/UI_UX_DESIGN_BRIEF.md`, `docs/TRD.md`, `docs/DATA_SCHEMA.md`, `docs/IMPLEMENTATION_PLAN.md`, and this log. Planned Android APK distribution through GitHub Releases and an optional free mobile channel. Confirmed no login, cloud storage or Google Play release.
- Replaced the planned shared vault UX with locked rows, long-press actions, one password-confirmation dialog and independent daily retry limits. Kept legacy Android data preservation as an upgrade requirement. The existing application and data were untouched.
- Documentation consistency review only. Implementation, runtime checks, and APK distribution remain pending.

## 2026-12-08 — GitHub development source

- Prepared the standalone [ChatVault repository](https://github.com/console-zain/ChatVault) with application source, design assets, verification tools and current documentation. Updated `README.md`, `AGENTS.md`, `docs/PRD.md`, `docs/TRD.md`, `docs/IMPLEMENTATION_PLAN.md`, `docs/DEVELOPMENT_LOG.md`, and `.gitignore`. The README identifies the app as still in development.
- Removed private sample metadata and machine-specific identifiers from this log. Kept private exports, generated builds, local Graphify output, and optional marketing demo media outside the Git index. The hosted release and project license remain pending.
- Initialized Git in the project directory so the parent repository stays separate. The staged-file audit found no matching private artifact paths or credential signatures. `flutter analyze --no-pub --no-fatal-infos` completed with 17 Material deprecation notices, and all five Dart assertion checks passed.

## 2026-12-08 — Graphify refresh after Dart reorganization

- Ran `graphify update .` with the existing project allowlist. Reconnected ten documentation links to the current Dart symbol IDs and ran `graphify cluster-only . --no-label` to regenerate the visualization and report. Refreshed `graphify-out/graph.json`, `graphify-out/graph.html`, `graphify-out/GRAPH_REPORT.md`, and Graphify's clustering, labeling, cache and backup metadata. Updated the project navigation in the report and recorded the refresh here.
- The refreshed graph has 893 nodes, 1,444 edges and 47 communities. Confirmed all ten remapped edges, no stale root-level Dart paths, the new WhatsApp import summary definition, and one-hop paths from planning docs to browser storage, import matching, and Locked Chats.
- Existing documentation concepts were reused. Full semantic re-extraction and app tests were outside this refresh. Graphify still skips the Android manifest and only partially parses the Kotlin instrumentation test.

## 2026-12-08 — Descriptive Dart files and focused screens

- Renamed or relocated these Dart files.
  - `lib/archive/preview_data.dart` → `lib/archive/archive_models.dart`
  - `lib/archive/browser_archive_io.dart` → `lib/archive/browser_archive_storage_stub.dart`
  - `lib/archive/browser_archive_web.dart` → `lib/archive/browser_archive_storage_web.dart`
  - `lib/chats/archive_link_platform.dart` → `lib/chats/archive_link_opener.dart`
  - `lib/chats/archive_link_platform_web.dart` → `lib/chats/archive_link_opener_web.dart`
  - `lib/chats/preview_flows.dart` → `lib/chats/chat_details_page.dart`
  - `lib/chats/locked_chats.dart` → `lib/chats/locked_chats_page.dart`
  - `lib/import/whatsapp_import.dart` → `lib/import/whatsapp_import_page.dart`
  - `lib/import/whatsapp_text.dart` → `lib/import/whatsapp_text_parser.dart`
  - `lib/import/whatsapp_text_picker.dart` → `lib/platform/archive_file_picker.dart`
  - `lib/import/whatsapp_text_picker_web.dart` → `lib/platform/archive_file_picker_web.dart`
  - `lib/settings/archive_backup.dart` → `lib/settings/archive_backup_page.dart`
  - `lib/settings/archive_help.dart` → `lib/settings/archive_help_page.dart`
  - `lib/settings/archive_storage.dart` → `lib/settings/archive_storage_page.dart`
- Created `lib/app/chat_vault_app.dart`, `lib/app/vault_home.dart`, `lib/calls/archive_calls_tab.dart`, `lib/settings/settings_tab.dart`, `lib/chats/message_bubble.dart`, `lib/chats/archive_attachment_viewer.dart`, `lib/chats/chat_detail_entries.dart`, `lib/import/whatsapp_import_candidate.dart`, `lib/import/whatsapp_archive_messages.dart`, `lib/import/whatsapp_import_summary.dart`. Kept bootstrapping in `lib/main.dart`, screen navigation in the app shell, shared event rendering in Chats, and export parsing and review in Import.
- Modified `lib/main.dart`, `lib/chats/chat_reader.dart`, `lib/archive/archive_merge.dart`, `lib/archive/archive_store.dart`, `lib/archive/browser_archive.dart`, and `lib/theme/vault_style.dart`. Updated the paths in `docs/TRD.md`, `tool/check_archive_merge.dart`, `tool/check_archive_projection.dart`, `tool/check_media_evidence.dart`, and `tool/check_whatsapp_call.dart`. Extended `tool/check_edge_archive.cjs` to exercise the extracted Calls and Settings tabs, and recorded the refactor here.
- `flutter analyze --no-pub --no-fatal-infos` completed with 17 Material import deprecation notices and no other diagnostics. All five Dart assertion checks passed. `flutter build web --release --no-pub --no-web-resources-cdn` regenerated `build/web/`. The updated `node tool/check_edge_archive.cjs` passed at 425 and 1,200 px, including Calls and Settings navigation and the existing archive workflows.
- Android runtime verification and refreshing the Graphify index remain pending.

## 2026-12-08 — Flutter source layout

- Moved 20 Dart files from the root of `lib/` into feature folders. The filenames stayed the same, and `lib/main.dart` remains the Flutter entry point.
  - `lib/archive/` received `archive_merge.dart`, `archive_store.dart`, `browser_archive.dart`, `browser_archive_io.dart`, `browser_archive_web.dart`, `preview_data.dart`.
  - `lib/chats/` received `archive_link_platform.dart`, `archive_link_platform_web.dart`, `archive_links.dart`, `chat_reader.dart`, `locked_chats.dart`, `preview_flows.dart`.
  - `lib/import/` received `whatsapp_import.dart`, `whatsapp_text.dart`, `whatsapp_text_picker.dart`, `whatsapp_text_picker_web.dart`.
  - `lib/settings/` received `archive_backup.dart`, `archive_help.dart`, `archive_storage.dart`.
  - `lib/theme/` received `vault_style.dart`.
- Updated relative and conditional imports in the moved files and `lib/main.dart`. Updated imports in `tool/check_archive_links.dart`, `tool/check_archive_merge.dart`, `tool/check_archive_projection.dart`, `tool/check_media_evidence.dart`, and `tool/check_whatsapp_call.dart`. Updated the parser path in `docs/TRD.md` and recorded the moves here.
- `flutter analyze --no-pub --no-fatal-infos` passed with the same nine Material import deprecation notices as before the move. All five Dart assertion checks passed. `flutter build web --release --no-pub --no-web-resources-cdn` regenerated `build/web/`. `node tool/check_edge_archive.cjs` passed at 425 and 1,200 px with Playwright installed outside the repository.
- Android runtime verification and refreshing the pre-move Graphify index are pending.

## 2026-12-08 — Project-wide Graphify map

- Created `.graphifyignore` to allowlist project source and current documentation. Excluded private exports, generated app builds, bundled skills, and archived drafts.
- Created `graphify-out/graph.json`, `graphify-out/graph.html`, `graphify-out/GRAPH_REPORT.md`, and Graphify label, clustering, and backup metadata. Structural staging was generated in `.tmp/chatvault-graph-ast/` and the nine-file semantic extraction in `.tmp/chatvault-graph-docs.json`. The graph contains 844 nodes, 1,372 edges, and 45 named communities. The Android Manifest has no parser coverage, and the Kotlin instrumentation source has partial coverage.
- Verified the combined graph with Graphify path queries from the IndexedDB schema to `BrowserArchive` and from the Android Locked Chats flow to `LockedChatsPage`. Structural scan and clustering used no model tokens. Semantic token usage was unavailable. Application code was not changed.

## 2026-12-08 — Documentation alignment

- Updated `README.md`, `docs/PRD.md`, `docs/APP_FLOW.md`, `docs/UI_UX_DESIGN_BRIEF.md`, `docs/TRD.md`, `docs/DATA_SCHEMA.md`, and `docs/IMPLEMENTATION_PLAN.md`. Aligned the Edge capability list, supported profile images, append and merge review, IndexedDB storage, and the GitHub/static hosting plan. Marked Locked Chats as pending in Edge and documented its current Android routes.
- Verified the descriptions against the Flutter platform guards, import review, picture validation, and storage code. Kept archived drafts and Android implementation history for reference. Documentation-only update. Hosted release and browser ZIP/media, backup, and encrypted Locked Chats remain pending.

## 2026-12-08 — Edge append validation and storage feedback

- Modified `lib/whatsapp_import.dart` to catch a sender already mapped to another participant before saving an append. A new alias can still be mapped to the existing You identity. Modified `lib/browser_archive.dart`, `lib/browser_archive_web.dart`, and `lib/preview_flows.dart` to report known archive conflicts and browser storage reasons in append and picture operations. Stored archives need no migration.
- Updated `tool/check_edge_archive.cjs` to cover a conflicting sender and successful append with a different sender label and manual date-order review. The previous Edge debug build passed the original walkthrough and allowed the conflict through review. Flutter analysis passed with nine existing notices. The release build passed Edge tests at 425 px and 1,200 px. A rebuilt debug bundle in `.tmp/edge-append-debug/` passed at 1,200 px. Both accepted the manually reviewed append, merged two shared entries, and blocked the conflicting sender before saving. The reported export and Edge profile were unavailable.

## 2026-12-08 — Edge picture feedback

- Modified `lib/whatsapp_text_picker_web.dart` and `lib/preview_flows.dart` to distinguish pictures over 8 MiB, unrecognized image data, oversized dimensions, decode failures, and browser archive save failures. Kept the same dimension limits and validated the actual image bytes.
- Modified `tool/check_edge_archive.cjs` to try an invalid file named `.jpg` before adding a real JPEG. The older build failed the new feedback assertion. Flutter analysis passed with nine existing notices, the web release build succeeded, and the Edge smoke check passed the specific error message and a resized JPEG that survived reload. The original reported file was unavailable for inspection.

## 2026-12-08 — Web-first archive and release direction

- Created `lib/browser_archive.dart`, `lib/browser_archive_web.dart`, and `lib/browser_archive_io.dart` for the browser archive and IndexedDB transactions. Stores chat metadata, normalized events, and source membership locally. Preserves stable IDs and shared events across source deletion. Browser data belongs to the origin and profile and can be removed by clearing site data.
- Modified `lib/archive_store.dart`, `lib/main.dart`, `lib/chat_reader.dart`, `lib/preview_flows.dart` and `lib/whatsapp_import.dart` to share the archive controls across Edge and Android. Modified `lib/whatsapp_text_picker.dart` and `lib/whatsapp_text_picker_web.dart` for bounded local pictures with validated thumbnail storage. Updated `lib/archive_help.dart` for persistent browser storage. No runtime dependencies added.
- Modified `.gitignore`, `AGENTS.md`, `README.md`, `web/index.html`, `docs/PRD.md`, `docs/APP_FLOW.md`, `docs/UI_UX_DESIGN_BRIEF.md`, `docs/TRD.md`, `docs/DATA_SCHEMA.md`, and `docs/IMPLEMENTATION_PLAN.md` for Edge, GitHub source distribution, and static HTTPS hosting. Ignore local temporary data, Graphify caches, and Vercel project metadata. The release build uses local Flutter renderer assets. No GitHub repository or hosted deployment was created.
- Created `tool/check_edge_archive.cjs`. The synthetic Microsoft Edge release smoke check passed initial import, append and deduplication, rename, picture selection, reload, deletion that preserves shared entries, and final import removal. It observed no external HTTP requests or browser errors. All five existing Dart assertion checks passed. `flutter analyze --no-pub --no-fatal-infos` passed with nine existing Material import deprecation notices. `flutter build web --release --no-pub --no-web-resources-cdn` generated the verified `build/web/` output.
- Remaining web work includes ZIP/media import and viewing, portable backup, protected storage and the remaining release checks. Large libraries need storage and performance verification. Review the public source and select an open-source license before publication.

## 2026-12-08 — Local Android build cleanup

- Removed the generated `build/app/`, `build/.cxx/`, `android/build/`, `android/.gradle/`, and `android/.kotlin/` directories and cleared the shared Gradle `caches/` directory on C:. Updated this log and verified the targeted directories were removed, `build/web/` was still present, and free space increased by 1,854 MiB on C: and 1,963 MiB on D:.
- Skipped rebuilding so the freed space remains available. The next Android run will fetch dependencies and regenerate the debug APK.

## 2026-12-07 — Android Locked chats screens

- Created `lib/locked_chats.dart` for password setup and unlock, the protected list and reader, and count-checked reset with typed confirmation. Wired Settings, Chat details and the shared message renderer through `lib/main.dart`, `lib/preview_flows.dart` and `lib/chat_reader.dart`. Protected message bubbles suppress external links and attachment opening.
- Modified `MainActivity.kt`, `ArchiveDatabase.kt`, `ArchiveTransfer.kt` and `ArchiveVaultCredentials.kt` under `android/app/src/main/kotlin/com/example/chat_vault/`. All password and vault operations run on the existing archive worker. Android protects the window from capture, drops protected responses after relock and closes the key on backgrounding. An archive too large for the bounded reader stays in the normal archive. If cutover succeeds but plaintext cleanup fails, the ordinary row stays hidden and the protected list retries cleanup.
- Extended the synthetic test in `android/app/src/androidTest/kotlin/com/example/chat_vault/ArchiveVaultInstrumentation.kt` to cover enrollment state, protected list, stale reset confirmation and actual reset. Corrected `docs/APP_FLOW.md` to locate the Locked chats entry in Settings.
- Graphify indexed and queried Flutter and Kotlin separately. Generated local indexes, reports and caches under `lib/graphify-out/` and `android/app/src/main/kotlin/graphify-out/`. Private WhatsApp data was outside both graph scopes.
- Built both debug APKs and installed them on a connected Samsung SM-E055F (API 35) as updates without clearing data. The synthetic native instrumentation passed the archive round trip, password retry handling, corrupted-object rollback, protected reads, and count-checked reset.
- Created `.tmp/ChatVault-Locked-QA.txt` and temporarily copied it to the phone's Downloads. Through the app UI, imported it, created a vault password, moved the chat into Locked chats, and confirmed that its Call disappeared from the ordinary Calls tab. Opened Settings → Locked chats, unlocked, read the synthetic messages and Call, and verified that backgrounding required authentication again. Reset the sole synthetic locked chat through typed confirmation. The password setup screen returned and the ordinary archive still listed one saved chat. Removed the phone's temporary download.
- After the device walkthrough, added explicit semantics labels to the three input fields and revised the reset count wording in `lib/locked_chats.dart`. Flutter analysis passed with nine Material import deprecation notices. Rebuilt both APKs, refreshed both Graphify indexes, and installed the final APK on the same phone. The final build opened the password setup page and the ordinary archive still listed one saved chat. The Android hierarchy did not confirm the labels on its editable nodes. TalkBack verification, Keystore-backed unlock and protected attachment viewing remain open.

## Working handoff

- ChatVault is a Flutter local archive reader. Develop and verify in Edge. The browser supports persistent text archives, source-aware merge and delete, name and picture edits, pins, Calls and search. Android additionally supports ZIP/media, stars, confirmed Groups in Common, Local data and portable backup/restore.
- Locked chats now uses the native encrypted snapshot and persisted password retry handling. Backgrounding and leaving the protected screen relock the session. The protected reader shows attachment filenames. Keystore unlock and protected attachment viewing remain open.
- A private export was checked locally. It contained a transcript and no eligible media. Use synthetic data for public tests. BlueStacks is available for smoke tests.
- The current code has a compact floating navigation pill, pill-shaped search, a bare import plus, larger root page titles and one shared 16-unit radius for regular surfaces. It displays known timestamps as `17/Nov/2026, 4:27 PM` where both parts appear and retains the original evidence. Continue from the six planning docs and the ledger below.

## 2026-12-06 — Protected reader groundwork

- Modified `android/app/src/main/kotlin/com/example/chat_vault/ArchiveDatabase.kt`, `ArchiveTransfer.kt` and `ArchiveVault.kt`. The native reader can authenticate a locked snapshot, validate its encrypted manifest, temporarily project metadata and events into in-memory SQLite, and reuse the existing reader mapping. No ordinary conversation row is restored and no decrypted transcript or attachment file is written. The public viewer remains confined to ordinary archive rows. Added a separate authenticated native attachment read that verifies the encrypted object before invoking a consumer and clears the supplied plaintext buffer afterward.
- Updated `docs/TRD.md` with the temporary 16 MiB protected-manifest bound and the remaining large-history and session requirements. The Settings placeholder remains gated. A native caller still owns the lifetime of the authenticated vault and returned read data.
- Extended `android/app/src/androidTest/kotlin/com/example/chat_vault/ArchiveVaultInstrumentation.kt` with protected reader assertions for identity, stars, duplicate hints, media metadata, ordinary archive isolation and corrupt ciphertext. Added an optional Android accessibility probe for the library search hint. Extended `tool/CheckArchiveVault.kt` with a bounded-read assertion that rejects an oversized manifest even if the reader stops early.
- Initial Android debug build and native protected-reader instrumentation passed on a disposable API 34 emulator. The first rebuild adding the optional accessibility probe hit its 180-second host timeout during guest boot. Stopped the guest to free resources, then rebuilt both final APKs successfully and verified their signatures.
- The host JVM vault, archive-transfer and ZIP checks passed, including the new bounded manifest read. Created and removed `.tmp/chatvault-android-build/host-vault-reader-json.jar` and `.tmp/chatvault-android-build/host-vault-reader-tests.jar` for the isolated host run.
- Reminded the owner before device testing. The disposable API 34 profile lives under `.tmp/chatvault-android-build/protected-reader-emulator-20261206/`. Reusing it for confirmation of the protected attachment and Android accessibility assertions.

## 2026-12-06 — Attachment evidence and reader accessibility

- Modified `lib/main.dart` and `lib/chat_reader.dart` to give both pill-shaped search fields an explicit accessibility label. Preserved the visual hint and separate search/clear actions.
- Modified `lib/whatsapp_text.dart`, `lib/whatsapp_import.dart`, `lib/preview_data.dart`, `lib/chat_reader.dart` and `lib/preview_flows.dart` to distinguish a WhatsApp omitted-media marker from a missing attachment. Import review distinguishes named references, matching files, and source omission counts. Reader and Details share unavailable-media labels.
- Modified `android/app/src/main/kotlin/com/example/chat_vault/ArchiveDatabase.kt` to project a format-unavailable flag from the existing native extension allowlist for unsupported references without a retained attachment. The flag is derived when opening a chat. Database schema, stored transcript bytes and the portable backup format are preserved. Updated `docs/PRD.md` to match the reader states.
- Extended `tool/check_media_evidence.dart` with omitted, missing and unsupported display assertions. All five Dart checks passed. Flutter analysis exited 0 with the existing eight Material import notices. The offline Gradle APK build and both signature checks passed.
- Created temporary `.tmp/chatvault-android-build/CreateMediaSmoke.kt` and `.tmp/chatvault-android-build/ChatVault-synthetic-media-20261206.zip`. The native host check proved byte-identical extraction for a linked PNG and WAV and an unattached PNG, excluding a synthetic unsupported item. The first fixture invocation needed PowerShell quoting around the Java system property, then passed.
- Reminded the owner before Android testing. ADB listed no devices. There was no saved Android SDK AVD, and the expected BlueStacks state path was absent. Provisioned and booted the isolated API 34 test AVD at `.tmp/chatvault-android-build/emulator-20261206/`, with the SDK image already installed. The emulator rejected a 4096 MB command-line partition override, then booted with the device profile's configured partition size.
- Installed both signed APKs in the throwaway guest. The first combined install and instrumentation command timed out. A standalone test reproduced an Android SQLite exception during lock cutover. `PRAGMA secure_delete=ON` returns a row, which Android's `execSQL` rejects. Modified `ArchiveDatabase.kt` to set and verify it with one `rawQuery` inside the lock transaction. The final offline Gradle build and both APK signature checks passed. Reinstalled the fixed app and ran the real instrumentation test on API 34. It passed password retry persistence, v3-to-v4 migration, encrypted round trip, attachment restoration, public-catalog isolation, interrupted cleanup and corruption rollback.
- Imported the generated ZIP through Android's Downloads picker. Review showed six events, one call, four named references, two matches and one omission. Saved with the unattached image option enabled. The reader showed the linked PNG and WAV and distinguished missing, source omission and unsupported format. Opened the generated PNG in Google Photos and verified its two color blocks. Android's local audio preview opened the WAV, reported its one-second duration and offered replay. No real chat or media was passed to a viewer.
- The Android UI hierarchy still flagged the library search edit field as missing a label despite the added Flutter semantics. TalkBack verification is open. Physical-device and real-media verification, protected reader sessions, Keystore, relock and reset remain open.
- Shut down only the isolated API 34 emulator. Deleted the generated AVD directory, media fixture ZIP and Kotlin fixture generator. No persistent SDK image, user emulator, or archive was changed.

## 2026-12-05 — Real export, date review and Android build

- Android Studio's Run console selected Edge (web) and showed a wait for the browser debug service. The IDE's earlier unsuccessful run supplied no detailed exception. The isolated offline Gradle Android build succeeded after the compact redesign and again after date-review changes. SDK apksigner verified the application and instrumentation APKs.
- A local read-only check ran `WhatsAppZip.read` and `parseWhatsAppText` against a private export. It verified parsing and call recognition. The sample had no eligible media and did not verify playback or link matching.
- Modified `lib/whatsapp_text.dart` and `lib/whatsapp_import.dart` to prefill the date-order review only when unambiguous headers in that transcript agree. The review explains the suggestion and retains both manual orders and Keep uncertain. Raw timestamp, time precision, event order and unsupported-media handling are preserved. The sample's default review now interprets all 641 previously unresolved dates.
- Updated `docs/APP_FLOW.md`, `docs/IMPLEMENTATION_PLAN.md`, and `docs/TRD.md` with the review contract. Corrected `docs/PRD.md` to record the sample's actual attachment coverage.
- Extended `tool/check_whatsapp_call.dart` and `tool/check_archive_projection.dart` for month-first and day-first evidence, mixed/no evidence, explicit uncertainty, raw timestamp retention and time/date rendering. All five Dart assertion scripts, the synthetic ZIP check, and Flutter analysis passed. Flutter analyzer reports eight SDK Material import deprecations.
- Created temporary `.tmp/chatvault-android-build/CheckRealWhatsAppZip.kt`, `.tmp/chatvault-android-build/check_real_whatsapp.dart`, `.tmp/chatvault-android-build/check_date_evidence.dart`, and `.tmp/chatvault-android-build/ChatVault smoke check.txt`. The real-export harness passed only aggregate counts across the tool boundary and removed its private temporary files after processing.
- Reminded the owner before BlueStacks testing. ADB connected on Android API 28. The initial streamed APK install stalled. The non-streaming install completed for the app and the test APK. After the test APK install, BlueStacks exited before the test runner could start. Reopening restored the app UI and changed the ADB port from 5555 to 5556. A repeat test APK install also succeeded and the player exited again before instrumentation. Verified Chats, floating navigation, pill search, the plain plus and Settings-only Locked chats on the installed Android app. The isolated ADB server was stopped. No private ZIP was placed on the emulator.
- Updated `README.md` with the reviewable date suggestion, dynamic BlueStacks debug-port lookup, non-streaming install and Edge web-server fallback. Rebuilt `build/web` and verified the local preview on port 8274 returned HTTP 200. Android APK SHA-256 `9405AB309D6609A67FD894D9ECF0CDCE1F932856C4BD1ADF2190D434DD93CD65`; test APK SHA-256 `87CD762A38F46340538DFEE1FFFA0DCEFF54415F14040CCE6B03A465DCF73B7B`. After the final emulator restart, the installed app imported a generated three-event text file through the native Downloads picker. Review suggested month-first and counted one call. The reader rendered the date separators, 12-hour clocks and call card. The Calls tab displayed `17/Nov/2026, 4:29 PM`. The archive listed the generated chat after a force-stop and cold launch. Removed the four temporary workspace verification files and the shared Android Downloads fixture. The generated `chatvault-smoke-20261205` archive remains available for inspection. Vault instrumentation, real-media linking/playback, and physical-device verification remain open. The test APK was absent after the second emulator exit, so instrumentation was not recorded as a pass.

## 2026-12-05 — Compact navigation and archived timestamps

- Updated this log first with a compact working handoff. Reread the six planning docs before implementation. Updated `docs/PRD.md`, `docs/APP_FLOW.md`, `docs/UI_UX_DESIGN_BRIEF.md`, `docs/TRD.md`, `docs/DATA_SCHEMA.md`, and `docs/IMPLEMENTATION_PLAN.md` to record Settings-only Locked chats, compact floating navigation, pill search, shared corners and timestamp display where applicable.
- Modified `lib/main.dart` to use a compact centered floating navigation pill with a high-contrast selected segment and 48-unit touch height on phones. Kept the wide navigation rail. The root title uses a 32-unit scalable heading, and the import action uses a bare plus. Removed the duplicate Chats-list preview row and labeled availability in the Settings entry.
- Modified `lib/vault_style.dart` and `lib/chat_reader.dart` to share a 16-unit radius for standard surfaces and a true pill search treatment across the library and reader. Retained round avatars and pointed message tails. Updated `lib/preview_data.dart`, `lib/main.dart`, and `lib/chat_reader.dart` so known dates use `dd/MMM/yyyy`, times use `h:mm a`, and combined Call labels use a comma. Stored seconds, original timestamp strings, date-order review and sorting stay intact.
- Created and removed `.tmp/check_compact_timestamp.dart` and `.tmp/chatvault_design_check.txt`. The timestamp check passed for November, a zero-padded day, midnight/noon, exact Call recognition, uncertain dates, raw seconds preservation and formatted-time search. Flutter analysis passed with eight informational Material deprecations. The first and final `flutter build web --no-pub` both built `build/web`.
- The first 400-pixel Chrome preview exposed a vertically stretched navigation child. Corrected the height constraint in `lib/main.dart` and rebuilt. Verified the compact floating nav, active selection, pill search, larger title and plain plus in dark and light themes. Confirmed Locked chats appears in Settings and the plus opens Import. Browser automation stopped at the native file picker when it could not verify the browser URL. The imported reader was verified by the timestamp check only.
- A local, read-only check confirmed bracketed 12-hour headers, exact Call markers and month-first examples without recording messages. The session did not exercise media linking or run the app on Android.

## 2026-12-03

- Created `docs/DEVELOPMENT_LOG.md` as the handoff and change ledger. This entry records its initial update.
- Modified `AGENTS.md` to require this log to be read and updated alongside every future change.
- Created `lib/whatsapp_text.dart` for pure Dart parsing of bracketed and dash-delimited numeric headers. It preserves source order, identical repeats, multiline bodies, and raw timestamp text. Calendar/clock validation rejects malformed headers. Ambiguous dates remain unresolved. Sender recognition is preliminary and only explicitly handles the English encryption notice as a special case.
- Created `lib/whatsapp_import.dart` for file picking with a bounded read, background parsing on native targets, selection/error states, and sender review. It maps entries to existing reader models for the current session. No source file is written by Dart.
- Modified `lib/main.dart` to load an empty library, open the import route, retain opened chats in memory, replace fictional call rows, support an empty wide reader, and dispose the search controller through Flutter's own method.
- Modified `lib/preview_data.dart` to remove bundled sample loading and retain the reader models. Modified `lib/preview_flows.dart` to remove the mock import route and the fictional label from file details. Modified `lib/chat_reader.dart` to remove the mock add-import action until real append is implemented.
- Modified `pubspec.yaml` to add Flutter's `file_selector`, remove the fictional asset and remove the unused `flutter_test` dependency. `flutter pub get` regenerated `pubspec.lock` and local plugin metadata.
- Modified `README.md`, `docs/UI_UX_DESIGN_BRIEF.md`, `docs/TRD.md`, and `docs/IMPLEMENTATION_PLAN.md` to document the runnable slice, file-picker choice, and retired visual previews. Historical Markdown drafts and their original wording are preserved.
- Removed the owner-confirmed project tests, synthetic fixtures, HTML previews and scripts that only supported them. Deleted these exact paths:
  - `test/chat_vault_test.dart`
  - `docs/fixtures/whatsapp-overlap-synthetic.zip`
  - `.tmp/android-samples/make_overlap_fixture.py`
  - `assets/preview_chats.json`
  - `design/chatvault-desktop-preview.html`
  - `design/chatvault-glass-test.html`
  - `design/build-preview-static.cjs`
  - `design/check-preview.cjs`
  - `docs/archive/pre-consolidation/old-home.html`
- Created and then deleted the temporary `check_whatsapp_import.dart` self-check. `dart --enable-asserts check_whatsapp_import.dart` failed before the parser existed, then passed for bracketed and dashed headers, chronological uncertainty, invalid date/time inputs, multiline content, Unicode and same-file repeats.
- The initial `flutter analyze --no-pub` ran while the old widget test still existed and reported stale test references. After deletion, `flutter analyze --no-pub --no-fatal-infos` passed with five Material import deprecation notices from the installed Flutter SDK.
- `git status --short --branch` showed ChatVault as untracked in a parent repository with unrelated changes. Changes remain local to ChatVault. External original chat exports, Flutter's web entry point and reusable skill templates are outside the cleanup.

- Replaced the intermediate Flutter picker with Android’s Storage Access Framework after reviewing the plugin’s eager native loading. Modified `android/app/src/main/kotlin/com/example/chat_vault/MainActivity.kt` to select a local document, validate its URI and filename, and read a bounded stream off the UI thread without writing a cache copy. Updated `lib/whatsapp_import.dart`, `pubspec.yaml`, `pubspec.lock`, `README.md`, and `docs/TRD.md` to reflect the Android-only import and remove the temporary dependency.
- The first Android build ran Flutter’s Android migration and modified `android/gradle.properties`, adding `android.builtInKotlin=false` and `android.newDsl=false`. Stopped that build after switching to the native picker. Offline dependency resolution completed for the final dependency set.
- The standard emulator launch failed before app startup. A verbose software-rendering retry reported 3.45 GB available on the system drive and a 7.37 GB requirement for the configured emulator data partition. Windows Hypervisor Platform passed its acceleration check.

- Final `flutter analyze --no-pub --no-fatal-infos` passed with zero errors and five Flutter Material deprecation notices. Removed the unused Dart typed-data import identified in the first analysis of the native bridge.
- Standalone Kotlin compilation of `MainActivity.kt` passed against Android API 37, the cached Flutter embedding and the official AndroidX Lifecycle classpath. Temporary verification jars were removed. This check covers source compilation only.
- The Gradle wrapper still needed to download Gradle 8.14 when retried with `--offline`. Stopped the download after roughly four minutes. A complete Android APK build and on-device file-picker-to-reader check are still pending. Resume those checks before treating the import slice as device verified.

### Browser import

- The user previewed the app in a browser and reached the Android-only import guard.
- Created `lib/whatsapp_text_picker.dart` to call the existing Android picker and `lib/whatsapp_text_picker_web.dart` to open the browser file chooser, handle cancellation, and validate the filename and 2 MiB size limit before reading. The browser reads selected bytes locally and keeps them in the current tab session.
- Modified `lib/whatsapp_import.dart` to select the appropriate picker at compile time and show the browser session limit. Modified `pubspec.yaml` and regenerated `pubspec.lock` to add `web` 1.1.2. Updated `README.md` with browser steps. Updated this log with the new state.
- `flutter pub get --offline`, `flutter analyze --no-pub --no-fatal-infos`, and `flutter build web --no-pub` completed. The analyzer reported the same five Flutter Material deprecation notices. Flutter generated the web output under `build/web/`.
- Verified the built app in isolated headless Microsoft Edge with a synthetic two-message export. The native browser chooser opened, the review showed two entries and two senders, choosing the sender opened the reader, both messages were displayed, and the temporary file input was removed. Initial smoke attempts exposed accessibility selector mismatches in the temporary harness. Corrected those selectors and reran to a passing result.
- Created and deleted `.tmp/chatvault-web-smoke.cjs` and `.tmp/chatvault-web-smoke.txt` for that check. Removed the isolated browser profile. Android end-to-end import, persistence, and browser cancellation and size boundary checks remain pending.

### Imported call records

- User confirmed the browser import worked and requested the Calls tab.
- Modified `lib/whatsapp_text.dart` to recognize complete English voice, video, and audio call markers. Preserves the original message text and timestamp, records only evidenced details, and builds a local chronological key when the date is known. Bare participant message text such as “Voice call” remains a message. The separate WhatsApp call log is outside the chat export.
- Modified `lib/preview_data.dart` to carry the call sort key and collect sourced calls by newest known local date/time, followed by uncertain timestamps. Calls with identical times in one conversation retain source order.
- Modified `lib/whatsapp_import.dart` to map detected calls into reader events and show the count before opening the chat. Modified `lib/main.dart` to display them across session chats with a separate unknown-time group, truthful empty states, and tap-to-open navigation.
- Modified `lib/chat_reader.dart` to open and highlight the selected event using the existing reader scroll anchor, and to render call details without fabricated duration, direction, or callback controls. Modified `README.md` to explain the Calls tab and coverage. Updated this log with the feature state.
- The temporary assertion check failed before implementation, then passed for missed calls, durations, repeated calls, 12-hour clock sorting, ambiguous dates, source order, and rejection of ordinary call-related messages. Flutter analysis passed with the same five Material import notices, and the web build succeeded.
- Verified the rebuilt app in isolated headless Edge using a synthetic export. Review detected exactly three calls. The list showed the PM video call before the AM missed call, then the ambiguous-date call under Unknown time. Tapping the video call jumped to its card in a longer conversation, and Back returned to the Calls tab.
- Created and deleted `.tmp/check_chatvault_calls.dart`, `.tmp/chatvault-calls-smoke.cjs`, and `.tmp/chatvault-calls-smoke.txt` for verification. The isolated browser profile was removed. Real export variants, non-English markers, and Android on-device navigation remain unverified.

## 2026-12-04

- User supplied the exact call record format `[11/28/26, 1:28:09 PM] - [Call]`. The parser accepted its timestamp but left the body as ordinary text because the marker was absent from the call classifier.
- Modified `lib/whatsapp_text.dart` to recognize an exact senderless `[Call]` marker after the timestamp, with or without the dash separator. The event uses the existing “Call was made” label, preserves the raw body and timestamp, and carries no inferred call details. Edited `README.md` and this log to document the format.
- Created `tool/check_whatsapp_call.dart`, a dependency-free assertion check for the supplied line, same-timestamp repeats, known sort time, lookalikes, and the existing missed-call classification. The temporary copy reproduced the missing result before the fix and passed after it.
- Deleted the temporary `.tmp/check_exact_call.dart` after moving the check to `tool/`. `dart --enable-asserts tool/check_whatsapp_call.dart`, `flutter analyze --no-pub --no-fatal-infos` (five existing Material notices), and `flutter build web --no-pub` passed. Flutter regenerated `build/web/`. Did not rerun the interactive browser flow for this parser-only fix.

### First-release archive storage

- Created `android/app/src/main/kotlin/com/example/chat_vault/ArchiveDatabase.kt` for the versioned SQLite catalog, normalized text events, source occurrence links, and persistent theme. It keeps original text bytes under a generated per-conversation directory in `noBackupFilesDir`, syncs staged content and its renamed final path before committing metadata, and removes unreferenced generated paths at startup. Large normalized payloads are read in bounded UTF-8 byte slices to avoid CursorWindow failures. Member labels occupy separate rows. A read-only adversarial review identified both oversize-row paths and the SQLite sync issue; those were addressed.
- Modified `android/app/src/main/kotlin/com/example/chat_vault/MainActivity.kt` to dispatch archive operations on a single background executor, `android/app/src/main/AndroidManifest.xml` to disable backup, and created `android/app/src/main/res/xml/archive_backup_rules.xml` to exclude archive databases and files from Android cloud backup and device transfer.
- Created `lib/archive_store.dart`. Modified `lib/whatsapp_text.dart` to carry original timestamps, interpreted local date/time and precision. Modified `lib/preview_data.dart` so saved records retain event IDs and rebuild display-only date dividers. Modified `lib/whatsapp_import.dart` to confirm, preserve source bytes, and open the chat after Android storage acknowledges the save. Modified `lib/main.dart` to restore chats and theme at startup and offer a retry if storage cannot open. The browser preview is session-only.
- Created `tool/check_archive_projection.dart` for stable IDs, date dividers, repeated text, and call event jump indices after archive reconstruction. Dart analysis passed with five existing Material notices. Kotlin archive and channel classes compiled against Android SDK 37 with the Flutter embedding and AndroidX lifecycle classpath after replacing the unavailable directory-open flag.

### Archive management and review

- Modified `ArchiveDatabase.kt` and `MainActivity.kt` under `android/app/src/main/kotlin/com/example/chat_vault/` to support pinned chats, local chat and participant names, starred entries, append with per-occurrence links, and import deletion. SQLite retains the source aliases, timestamps and evidence needed to decide which entries survive deletion. Delete uses an app-private tombstone so startup can restore an uncommitted deletion or clean committed leftovers.
- Modified `lib/archive_store.dart`, `lib/main.dart`, `lib/preview_data.dart`, `lib/chat_reader.dart`, `lib/preview_flows.dart`, and `lib/whatsapp_import.dart` to expose archive controls. Chat details shows source files and a deletion impact confirmation. The reader can star entries and jump from the starred list. Adding a text export requires explicit same-chat confirmation, sender review, and a merge or keep-all decision.
- Created `lib/archive_merge.dart` and `tool/check_archive_merge.dart`. The adversarial review found fictional adjacency from chronological reader ordering, crossed merge claims, and missing flags when only one source has an interpreted date. The matcher now requires adjacent pairs from persisted original-source occurrences, rejects crossed or multiply claimed matches, and retains uncertain overlaps with a possible-duplicate flag.
- Created `lib/archive_help.dart` and connected Settings help in `lib/main.dart`. Modified `lib/whatsapp_text.dart`, `lib/whatsapp_import.dart`, and `lib/chat_reader.dart` to render explicit text-export attachment markers as missing media. Created `tool/check_media_evidence.dart` to verify that ordinary text remains a message. Updated `README.md` to distinguish private Android persistence from browser session storage.
- Expanded `docs/TRD.md` with the Locked Chats threat model and evidence required for the encrypted implementation. The authentication and encryption feature is pending.
- The original Gradle 8.14 build failed under the installed Java 25. A temporary, checksum-verified JDK 21 compiled the Flutter Gradle plugin, then the daemon crashed at an 8 GiB heap setting because Windows could not allocate native memory. The crash generated `hs_err_pid3848.log`. Modified `android/gradle.properties` to cap Gradle heap at 2 GiB and metaspace at 768 MiB. The first cleanup of the temporary JDK found a locked JVM binary.
- Remaining release work includes batch and ZIP import, actual media and reply linking, editable chat pictures and confirmed groups in common, encrypted Locked Chats, ChatVault export/re-import, large-archive performance, and device/release checks. Any donation link requires an approved destination.

### Android toolchain and reader refinements

- Modified `android/settings.gradle.kts`, `android/app/build.gradle.kts`, `android/gradle.properties`, and `android/gradle/wrapper/gradle-wrapper.properties` to align with the installed Flutter toolchain. Gradle 8.14 reached app configuration under JDK 21 and then failed Flutter's minimum-version check. The project now uses Gradle 9.5.0 with the published binary checksum, AGP 9.3.1, built-in Kotlin targeting JVM 17, and the installed Android API 37 compiler platform. Flutter 3.47's legacy AGP DSL compatibility flag remains enabled as required by its migration guidance.
- Removed the generated `hs_err_pid3848.log` after recording its Windows native-memory failure. A Gradle 9.5 download on the system drive failed for disk space. Created the isolated build cache and JVM temp directory under `.tmp/chatvault-android-build/` on the workspace drive, where the checksum-verified distribution downloaded successfully. Reused the verified temporary JDK 21 without changing Flutter's global configuration.
- Modified `ArchiveDatabase.kt` to preserve files when an archive index is corrupt or missing. Android startup now loads a catalog containing call rows rather than full message histories. Modified the Android channel, `lib/archive_store.dart`, `lib/preview_data.dart`, and `lib/main.dart` to open a complete conversation on demand and resolve call jumps by stable event ID.
- Added the Android chat picture picker, private thumbnail storage and edit/remove controls in `MainActivity.kt`, `ArchiveDatabase.kt`, `lib/archive_store.dart`, `lib/preview_data.dart`, `lib/preview_flows.dart`, and `lib/vault_style.dart`. Only a bounded, re-encoded thumbnail is kept in the app.
- Created `lib/archive_links.dart`, `lib/archive_link_platform.dart`, `lib/archive_link_platform_web.dart`, and `tool/check_archive_links.dart`. Modified `MainActivity.kt`, `lib/chat_reader.dart`, and `lib/preview_flows.dart` to display HTTPS/HTTP controls in the reader, list linked entries in details, and open links only on an explicit tap.
- Updated `tool/check_archive_projection.dart` to exercise catalog call projection and picture metadata. Standalone Kotlin compilation, the first four Dart assertion checks, Flutter analysis, and the browser build passed before the latest catalog, picture and link additions. The latest Android build and device checks are pending.

### Android WhatsApp ZIP text selection

- Created `android/app/src/main/kotlin/com/example/chat_vault/WhatsAppZip.kt` to read ZIPs through a bounded app-cache copy. It checks central-directory offsets, entry paths, duplicate names, encryption and symlink flags, entry count, sizes, expansion ratio, and CRC for each accepted text entry. It sends only validated text candidates to Flutter and deletes the temporary archive. Cache recovery retries the removal of interrupted ZIP stages.
- Modified `MainActivity.kt`, `lib/whatsapp_import.dart`, `lib/archive_help.dart`, and `README.md` so Android can choose a ZIP, select a supported text conversation, and disclose skipped text and non-text files before saving. ZIP processing currently imports the selected text conversation only. App-owned storage keeps that conversation’s text source, while media extraction and batch confirmation remain pending.
- Created `tool/CheckWhatsAppZip.kt` for multiple text entries, omission of non-text entries, path traversal and symlink rejection, bad-CRC isolation, and staging cleanup. Tightened `WhatsAppZip.kt` to reject corrupt candidates independently and enforce the candidate limit on valid text.

### Batch review and long-chat reading

- Modified `android/app/src/main/kotlin/com/example/chat_vault/MainActivity.kt` and `lib/whatsapp_import.dart` to accept multiple selected documents on Android, review successful text candidates one at a time, skip individual candidates, and save independently. A reviewed batch shares an import batch ID. ZIP media members remain skipped. Browser file selection remains one text file per session.
- Modified `lib/chat_reader.dart` to render long conversations lazily while supporting direct jumps regardless of the target offset. Added an in-chat result list with excerpts and direct jumps. Modified `lib/preview_flows.dart` to expose search from details and show attachment references with explicit missing-media status.
- Android SDK standalone Kotlin compilation and the ZIP check passed. All five Dart self-checks passed. Flutter analysis passed with six Material deprecation notices and the web build passed. The isolated Edge smoke check passed synthetic text import, an exact `[Call]` jump inside a long reader, the missing-media placeholder, links, and Help. The check was then extended for search results and the details attachment index.
- The upgraded Android Gradle retry reached app configuration and reported that the existing SDK NDK `28.2.13676358` directory lacks `source.properties`. The SDK Manager shim bootstrapped the Android CLI, then treated the legacy semicolon argument as two packages. Listing packages identified `ndk/28.2.13676358`, and the Android CLI began downloading it from Google's repository.
- The Edge follow-up passed the search result and details attachment checks. Changed `lib/chat_reader.dart` again so selecting a result opens its entry on a reader route and Back can restore the previous reading position. Extended the temporary browser check for that return path.

### Confirmed groups in common

- Modified `ArchiveDatabase.kt` and `MainActivity.kt` to add database version 2 and an additive migration for explicitly confirmed personal-to-group member links. The archive uses actual member IDs, rejects a second link to the same group from the same contact, and cascades deletions of either member. Matching display names are never automatic evidence.
- Modified `lib/archive_store.dart`, `lib/preview_flows.dart`, and `lib/chat_reader.dart` to let the user choose and confirm a member, open the confirmed group, and remove its link. The action is available from a personal archive with a confirmed You and one other member.
- Created temporary `.tmp/chatvault-group-sql.mjs` for confirmation, same-name isolation, rename, deletion and three-person eligibility checks with the production SQLite statements. Its run and final Kotlin, Dart and browser verification are pending.
- The owner offered to provide a harmless WhatsApp Android with-media ZIP. The file has not arrived yet. It is evidence for actual attachment matching and whether reply relationships survive WhatsApp's export.
- The prior Studio session completed the SQLite group-link assertions, standalone Kotlin and ZIP checks, all five Dart assertions, Flutter analysis and web build. The Edge check passed the search jump and Back restoration, long chat call jump, attachment index, links and Help.

## 2026-12-05

### Android attachments, backups and local data

- Modified `WhatsAppZip.kt` and `MainActivity.kt` under `android/app/src/main/kotlin/com/example/chat_vault/` for bounded attachment staging, exact case-sensitive filename matching, and one text export selected with separate companion documents. A same-name collision is left unresolved. If an archive has only one transcript, review can elect to keep supported unmatched files separately. Interrupted cache staging is swept on restart.
- Modified `ArchiveDatabase.kt` for schema version 3, provenance-scoped attachment links and private file directories recovered alongside text sources. Added attachment counts to import deletion, and added aggregate text/media/storage counts. Created `ArchiveMediaProvider.kt` and modified `android/app/src/main/AndroidManifest.xml` for explicit read-only, per-file Android viewer grants. Import retains attachment files only when committed.
- Modified `lib/whatsapp_text.dart`, `lib/whatsapp_import.dart`, `lib/preview_data.dart`, `lib/archive_store.dart`, `lib/chat_reader.dart`, `lib/preview_flows.dart`, and `lib/main.dart` for attachment review, missing and unattached states, reader and details actions, and the deletion count. Extended `tool/CheckWhatsAppZip.kt` and `tool/check_media_evidence.dart` for exact names, ambiguity and attachment markers. Created `lib/archive_storage.dart` for the Local data page.
- Created `ArchiveTransfer.kt` and `lib/archive_backup.dart`. Modified `MainActivity.kt`, `ArchiveDatabase.kt`, `lib/archive_store.dart`, `lib/main.dart`, and `lib/preview_flows.dart` for a reviewed versioned UTF-8 backup, ZIP media export, private staging, Android save destination, and restore with stable IDs. Restore skips matching chat IDs, keeps existing archive rows, and validates sizes, content hashes, required provenance and referential constraints before commit.
- Android CLI installed its pinned NDK after a slow first download timed out. Created a partial-download copy under `.tmp/chatvault-android-build/android-ndk-r28c-windows.zip` during recovery. The SDK's installed `source.properties` is now present. Gradle progressed through resource processing and then failed resolving dependencies through Maven Central due to DNS. Standalone Kotlin and ZIP verification succeeded outside the sandbox before the most recent storage and companion additions. Final checks are running.
- Modified `docs/TRD.md` to record the backup grammar and restore behavior, `README.md` and `lib/archive_help.dart` for current attachment and backup navigation, and this log for the complete session.
- Modified `lib/whatsapp_text.dart` and `lib/whatsapp_import.dart` to let the user resolve numeric date ambiguity during import review. The chosen date order affects only ambiguous dates, including their call sort keys. Added assertions to `tool/check_whatsapp_call.dart` for both orders and preservation of original timestamps.
- Created `tool/CheckArchiveTransfer.kt` to exercise the production text/ZIP framing, JSON escaping, truncation, version rejection and unsafe ZIP names. A full archive database round trip still requires an Android runtime.
- Final standalone Kotlin compilation passed. The production ZIP attachment checks and backup framing checks passed, including Unicode, truncation, version handling, and unsafe ZIP paths. All five Dart assertion checks, Flutter web build, and Edge smoke test passed with the date-order change. Flutter analysis reported eight Material API deprecations and one local formatting notice. The conditional body in `lib/whatsapp_import.dart` was then braced.
- Android Gradle resolved its earlier dependency blockers and reached the app's Kotlin compilation task. It stopped before compiling because Maven Central DNS failed for `annotations:23.0.0` and `jspecify:1.0.0`. Created a temporary `.tmp/chatvault-android-build/central-fallback.init.gradle` to retry those two modules on the alternate Maven Central hostname. The project dependency versions were preserved. ADB listed zero devices.
- The scoped Maven retry reached the Kotlin compile task and timed out before producing an APK. The web output was regenerated under `build/web/`. Android Gradle generated dependency diagnostics under `build/reports/problems/`.
- Removed temporary `.tmp/chatvault-release-smoke.cjs`, `.tmp/chatvault-release-smoke.txt`, `.tmp/chatvault-group-sql.mjs`, and `.tmp/chatvault-android-build/central-fallback.init.gradle` after verification. Retained the isolated Gradle cache for subsequent builds.
- Remaining release work includes the encrypted Locked Chats flow, verified reply relationships, real Android WhatsApp media evidence, and the on-device archive restart, attachment playback, and backup/restore checks.

### Android build recovery and Locked Chats design

- Reproduced the Android packaging failure offline and located the two compile-time JARs and POMs in the isolated Gradle cache. Verified the cache files against their recorded digests. Created `.tmp/chatvault-android-build/verified-local-maven.init.gradle` and the temporary `local-maven/` repository inside the build scratch directory so Gradle could reuse the exact artifacts.
- Gradle next requested two uncached runtime artifacts. Downloaded AndroidX Concurrent Futures and Guava ListenableFuture from the official Google and Maven Central repositories. Verified them against the AndroidX module's SHA-256 and Maven Central's published checksum respectively. Compilation and dex tasks then passed.
- The Gradle-pinned AAPT2 download failed at Google Maven. An invocation-only override to the installed SDK Build Tools 36.0.0 `aapt2.exe` passed navigation and manifest resource processing. The next newly reported prerequisite was Flutter's CMake 3.22.1. The SDK installation and build retry are running.
- Created an isolated API 34 AVD under `.tmp/chatvault-android-build/avd/`. Its default filesystem image exceeded the host's free-space preflight. A derived, sparse QCOW2 copy of the SDK userdata image started the emulator. ADB currently shows it offline. The SDK system image and ordinary AVD profiles were preserved. Created the synthetic transcript `.tmp/chatvault-android-build/ChatVault synthetic.txt` for the planned on-device import.
- Updated `docs/TRD.md` with the Locked Chats per-object encryption design, a candidate Argon2id preset, password and authenticated Android Keystore wrappers, protected session boundaries and transactional cutover/recovery. Implementation and minimum-device calibration remain pending.
- Installed Flutter's pinned CMake 3.22.1. Gradle compiled native components for ARM64, ARMv7, and x86-64. The emulator filled the workspace volume before boot, so the first packaging attempt hit insufficient disk space. Stopped the isolated emulator and deleted only its generated `ChatVaultVerification.avd` profile, disk images and matching `.ini`.
- The follow-up `:app:assembleDebug` completed in 1 minute 38 seconds using the verified local Maven repository and installed AAPT2 override. It generated `build/app/outputs/flutter-apk/app-debug.apk`. SDK `apksigner` verified the debug v2 signature. AAPT2 identified `com.example.chat_vault`, version 0.1.0, `MainActivity` and all three expected ABIs. SHA-256 `19509BDC8F9A76D7E13AC7BAECB35FDBDD292F661907C12C6922CEC14F6606D2`. ADB listed no device after the emulator cleanup. Runtime archive checks remain open.
- Retained the temporary verified Gradle repository and init script for repeat builds. Verified Google's original checksums for the Gradle-pinned AAPT2 9.3.1-15703166 POM and Windows JAR. `:app:assembleDebug` then succeeded in 44 seconds with the pinned compiler. The Flutter APK and Gradle APK matched byte for byte. The final APK's signature, SHA-256, package name, and supported architectures matched the prior verification. It declares minimum Android API 24 and target API 36.
- Reproduce the verified offline build from `android/` using `:app:assembleDebug -I ../.tmp/chatvault-android-build/verified-local-maven.init.gradle --offline` with JDK 21 and the isolated `GRADLE_USER_HOME` at `.tmp/chatvault-android-build/gradle`. An online build without the temporary repository is being checked separately.
- Removed synthetic `.tmp/chatvault-android-build/ChatVault synthetic.txt`, unused `.tmp/chatvault-android-build/device-ui.cjs`, and the two emulator boot logs after the emulator attempt. ADB still showed no connected device. No real WhatsApp sample was available in the project.
- The normal online `:app:assembleDebug` succeeded in 1 minute 3 seconds with the warmed Gradle cache and without the temporary repository or AAPT2 override. Its packaging task was up to date and the previously verified APK remains the build output. Stopped the optional normal-offline recheck at the end of the time window. The normal online and locally staged offline results above are verified.

### Locked Chats native storage and verification

- Created `android/app/src/main/kotlin/com/example/chat_vault/ArchiveVault.kt`. A fresh vault key wraps a fresh streaming keyset per snapshot. The manifest and each attachment use Tink Streaming AEAD with authenticated chat ID, generation ID and object name. The password wraps the vault key with AES-GCM after Argon2id derivation using the 64 MiB, three passes and four lanes already in the TRD. The writer syncs ciphertext and verifies manifest and media digests before cutover. Snapshot fingerprints allow interrupted cleanup to verify the encrypted files before removing plaintext.
- Created `android/app/src/main/kotlin/com/example/chat_vault/ArchiveVaultCredentials.kt`. Android AtomicFile persists a versioned password wrapper and retry state under the no-backup directory. Five bad attempts start a delay that increases up to 32 seconds. Successful authentication resets the count. This is exercised through the instrumentation entry point. The app UI has no enrollment or lock entry point.
- Modified `android/app/src/main/kotlin/com/example/chat_vault/ArchiveDatabase.kt`. Schema v4 adds an opaque locked-snapshot registry. Locking verifies and promotes a snapshot, records a cleanup obligation and deletes visible archive rows in one database transaction. Startup retries cleanup for a matching ciphertext fingerprint. Missing or damaged ciphertext retains the isolated source files. Unlock restores the chat transactionally and retires the encrypted generation after commit.
- Modified `android/app/src/main/kotlin/com/example/chat_vault/ArchiveTransfer.kt`. Portable restore and the vault share validation and normalized JSON Lines handling. Protected snapshots preserve transcripts, attachments, stars and duplicate hints. Cross-chat links are restored only when their counterpart still exists, and a current confirmed link takes precedence. An ordinary backup restore reports a conflicting locked chat ID and skips it.
- Modified `android/app/build.gradle.kts` to add Tink Android and Bouncy Castle and register the debug instrumentation runner. Corrected the Tink keyset API after the initial compiler failure. Created `tool/CheckArchiveVault.kt` and `android/app/src/androidTest/kotlin/com/example/chat_vault/ArchiveVaultInstrumentation.kt`. The instrumentation uses a generated transcript and attachment within an isolated temporary Android database and filesystem. It covers migration, rollback, backup conflicts, retry delays and cleanup recovery.
- Indexed plaintext cleanup, ordinary orphan recovery and protected restore now use SQLite write transactions in `ArchiveDatabase.kt`. This serializes filesystem cleanup with archive writes and prevents a restore from acting on a stale encrypted generation after a concurrent unlock and relock.
- Host JVM checks passed for protected-format round trips, multi-segment media, wrong password, incorrect associated data, swapped or truncated ciphertext, cancellation and snapshot fingerprint validation. `tool/CheckArchiveVault.kt` also passed a fixed CVP1 wrapper generated with [Node crypto](https://nodejs.org/api/crypto.html) as an independent check on the candidate Argon2id preset and AES-GCM record. The existing archive transfer and WhatsApp ZIP assertion checks passed. The final host enrollment and unlock measurements were about 276 ms and 255 ms. Android calibration remains open.
- Created, ran and deleted the disposable host check `.tmp/chatvault-android-build/check-locked-sql.mjs`. It passed the SQLite v4 migration, rollback, shared-batch isolation, child cleanup, locked-ID collision and foreign-key checks.
- Final offline `:app:assembleDebug :app:assembleDebugAndroidTest` succeeded in 42 seconds on JDK 21 with the isolated Gradle cache. SDK apksigner verified both APKs. `build/app/outputs/flutter-apk/app-debug.apk` SHA-256 is `2471D178FD11B899B5A875363FF9F5C54152387717ED92CFDB6DFFCAD6A30881`. `build/app/outputs/apk/androidTest/debug/app-debug-androidTest.apk` SHA-256 is `87CD762A38F46340538DFEE1FFFA0DCEFF54415F14040CCE6B03A465DCF73B7B`.
- `flutter analyze --no-pub --no-fatal-infos` returned exit 0 with eight informational Material import deprecations from the installed SDK. SDK AAPT2 verified the test APK package `com.example.chat_vault.test`, target `com.example.chat_vault` and custom runner `com.example.chat_vault.ArchiveVaultInstrumentation`.
- The phone test has not run. The owner will connect a USB debugging test phone when available and asked for a reminder before testing. On that selected test device, after the reminder and installing both verified APKs, run `adb -s <serial> shell am instrument -w com.example.chat_vault.test/com.example.chat_vault.ArchiveVaultInstrumentation`. Expect the runner's protected round-trip and rollback success message and `INSTRUMENTATION_CODE: -1`. The test verifies synthetic import, v3 migration, credential retries, corruption rollback and recovery. Device authentication, protected reader and relock, protected export, reset and UI remain open.

## 2026-12-06 — Samsung device connection, Gradle cache fix and physical device launch

- Connected a physical Android 15 / API 35 test device. Installed the official Samsung Android USB driver to resolve Windows ADB enumeration.
- Copied the pre-cached Gradle 9.5.0 distribution into the local wrapper cache so the IDE and command-line builds could resolve it offline.
- Built debug APK `build/app/outputs/flutter-apk/app-debug.apk` and installed on `SM-E055F` via `adb install -r`.
- Launched `com.example.chat_vault/.MainActivity` on the connected Samsung phone and verified the app UI via screenshot (Chats title, search bar, WhatsApp import action, floating navigation bar).
- Built and installed `app-debug.apk` and `app-debug-androidTest.apk` on physical device `R92Y40B877L`. Executed native Android instrumentation test suite (`ArchiveVaultInstrumentation`). Output: `Protected archive round trip and rollback passed.` (Exit status 0).














