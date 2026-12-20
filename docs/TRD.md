# ChatVault — Technical Requirements Document

**Status:** The web build has passed synthetic tests in Microsoft Edge. [GitHub hosts the development source](https://github.com/console-zain/ChatVault). Static HTTPS deployment remains pending. The project also includes the Android adapter.

## Stack and boundaries

| Layer | Choice | Contract / validation |
| --- | --- | --- |
| App | Flutter and Dart for Android and web | Ship the static web app first and verify it in Edge. A signed APK through GitHub Releases is an optional follow-up. |
| Source parser | Pure Dart WhatsApp parser in `lib/import/whatsapp_text_parser.dart` | Detect supported Android/iPhone header variants, multiline text, senders, system/call/media markers and uncertain dates. Return normalized events and date-order evidence. |
| Picker | Browser File API and Android Storage Access Framework | Browser selection accepts WhatsApp text files up to 2 MiB each, ZIPs up to 32 MiB each, and supported companion files up to 24 MiB each. The batch is bounded to 64 MiB and 256 selected files. Browser picture selection validates PNG, JPEG and WebP and stores thumbnails up to 256 pixels per side. |
| ZIP | Dart `archive` in Edge and native ZIP handling on Android | Check paths, entry counts, encryption, compression methods, expansion ratios and CRCs before saving. Browser review stages data in memory and saves the selected conversation in one IndexedDB transaction. |
| Local index | IndexedDB in the browser and SQLite on Android | Browser imports, edits and deletes commit atomically before the UI reports success. Keep browser data on the current origin and profile. |
| Android app-owned files | Private per-conversation directories | Keep validated sources and media under generated IDs. Stage and validate before committing. Journal interrupted file operations. Exclude app archives from automatic cloud backup. |
| Local chat lock | Per-chat password check | Store a salted password verifier and daily failed-attempt state in the platform's local archive. Keep the existing reader and storage layout. |
| UI state | Flutter state local to feature, repository streams where needed | Keep parsing/storage separate from widgets. Preserve navigation and scroll state; paginate reader queries. Avoid a global state framework until complexity warrants it. |
| Design system | Flutter's standalone `material_ui` package and ChatVault theme tokens | Dark default/light choice, system text scale, 4-point spacing, rounded/pill shapes, medium outline local icons, translucent tinted chat/call bubbles and glass chrome. Persist local theme choice. Test compositing in Edge at narrow and wide widths. |
| Glass and motion | Bounded backdrop effects and platform-respectful animation | The retired fictional HTML preview explored the owner-supplied AIDesigner Liquid Metal CDN runtime behind glass, with a plain fallback. This third-party WebGL script is **not** a production dependency: real chat content must stay offline and must not be exposed to a remote script. Use translucent tinted bubbles, lens buttons and readable solid fallbacks. Choose a bundled background effect only after license and privacy review, reduced-motion checks, and Edge performance testing. |
| Portable backup and restore on web and Android | Versioned UTF-8 ChatVault text; ZIP + manifest when media chosen | Stable IDs, escaping/length rules, timestamp precision/status, aliases/local names and provenance. Write to a temporary destination and finalize only after success; test round trip and migration. |
| Network | None for core release | No account/AI backend, upload, hosted database or analytics SDK. Optional external support destination opens only by explicit user action; no chat data in the URL. |

Host `build/web` as static files on a stable, dedicated HTTPS origin. Production storage is tied to that origin and browser profile. Use synthetic data in the live demo and keep private exports out of the public repository.

## Flutter source boundaries

`lib/app/` owns startup and navigation. `lib/import/` owns parsing and review, while `lib/platform/` adapts file picking to the browser or Android. `lib/archive/` owns archive models, persistence, and overlap matching. `lib/chats/`, `lib/calls/`, and `lib/settings/` contain the user-facing features.

## Import pipeline

```mermaid
flowchart TD
  A["Select local files"] --> B["Bounded staging and validation"]
  B --> C["WhatsApp parser and normalized records"]
  C --> D["Review identity, dates and overlap"]
  D --> E["Atomic local commit"]
  E --> F["Local browser archive or Android private files"]
  F --> G["Reader, search, Calls and export"]
```

The browser saves normalized events, raw timestamps, and source membership in IndexedDB. Android also retains imported text bytes in app-private storage. The current parser returns the original timestamp, its precision, and an interpreted local date and time when supported by the evidence. Unambiguous numeric dates can provide a suggested order for ambiguous dates in the same transcript. If the export cannot establish a consistent order, use the local import preference, which defaults to day first. The preference applies to new analysis. Equal timestamps retain source order. The merge engine compares **occurrences**, not just strings: mapped sender + full content + compatible timestamp precision + neighboring order, with one-to-one alignment. A doubtful match is never silently dropped. Media links require explicit reference/path evidence; collisions and unattached media remain reviewable. Calls without time/direction/duration do not inherit guesses. Presentation formats known dates as `dd/MMMM/yyyy` and clocks as `h:mm a`; combined labels use a comma. Display formatting leaves stored timestamps, precision, sort keys and merge evidence intact. The shared reader derives omitted-attachment captions and senderless notices from the preserved event body, so previously saved chats get the same presentation. An omitted filename is display metadata and never resolves to a physical attachment.

The Calls projection matches a case-insensitive chat-name substring and an inclusive range of known calendar dates before sorting. Sort by newest known timestamp or by case-insensitive chat name with newest first within a name. Unknown dates are excluded while a range is active. Calls from locked chats stay excluded.

For Android and web batch import, stage and validate each file independently. Let the user confirm the valid subset. Android uses a recovery journal to coordinate metadata and app-owned files. In Edge, IndexedDB commits the snapshot only after a successful transaction. Append checks source membership and participant mappings and reports conflicts or storage failures. Both adapters preview deletion impact and retain events backed by another source. The UI waits for the seven-second Undo window to expire before invoking the existing storage operation. Undo cancels the pending operation in memory.

### Edge folder import

Use a read-only Edge folder picker and stage the selected exports locally. Check file metadata and recognized references before reading media bytes so unrelated large media does not consume the import byte budget. Parse text candidates as WhatsApp exports before accepting them. Keep source paths relative to the selected folder for review and matching. A shared basename alone does not identify a source or attachment.

Recognize exact source copies using a content digest. Use sequences of matching messages and compatible timestamps to suggest conversation groups. Treat conflicting or insufficient evidence as a decision for the user. Resolve the selected group, destination, and sender mappings before running message overlap detection. For a folder import, accept media only when a valid WhatsApp export in the selected group explicitly and unambiguously references it. Keep skipped and unresolved files visible in the review summary.

Commit all chosen sources, aliases, event links and attachment ownership for one chat together. Preserve previously saved identities and provenance on append. Cancellation and commit failure leave the original files and existing archive intact.

## Local chat lock, privacy and backup

New locks are app-level access checks. Keep archive content in existing IndexedDB or app-private SQLite and files. Store a separate 16-byte random salt, versioned PBKDF2-HMAC-SHA-256 verifier, and retry state for each chat. Derive a 256-bit verifier with 600,000 iterations using browser Web Crypto or Android's bundled Bouncy Castle library. Store no plaintext passwords. The lock adds no archive encryption and offers no protection against direct database or browser-profile access.

Check access before loading a locked conversation or exposing its content through reader routes, search, Calls, attachments, or export. A successful check grants access only to that chat for the current reader visit. Clear access on Back or backgrounding. Keep names, avatars and indicators visible on the list. Exclude locked chats from normal bulk export. An explicit locked-chat export, where supported, requires successful authentication and confirmation.

Removing a lock requires a fresh password check and atomically deletes the matching lock record while preserving the archive. Persist and update the failed-attempt count atomically with the applicable device-local calendar date, scoped to the chat ID. Cap failures at three. A success or cancellation does not restore used attempts that day. Closing or restarting the app does not restore attempts. On the next local calendar day, a new attempt window starts. The limit uses the device clock.

Exclude private stores from Android automatic cloud backup. Manual exports are user-controlled and kept outside app control once saved. Treat imported content as untrusted data. Do not log message text, media paths or passwords.

### Browser backup format v1

Browser backups use UTF-8 JSON Lines with a `storage: web` header, one row per chat and a closing chat count. The backup keeps the original message IDs and source membership. A media ZIP uses uncompressed entries, a `chatvault.txt` manifest and files under `media/<chat-index>/<file-index>`. The web picker caps input at 64 MiB. Restore validates ZIP structure and checksums, checks message provenance and attachment links, and commits new chats in one IndexedDB transaction. Existing backup IDs are skipped. Exported backups omit password records. The Android backup format below has a separate schema.

### Android backup format v1

A text backup uses UTF-8 JSON Lines. The first line identifies `format: ChatVault`, `version: 1` and `media: false`. Each following object is one typed archive row. The final object has `type: end` and the row count. Native JSON escaping preserves line breaks and Unicode. Event rows include their stable UUID, exact original timestamp, time precision, nullable interpreted date/time and normalized payload. Text sources include their original bytes as Base64 plus SHA-256 and provenance. Export preserves local names, aliases, pins, stars and confirmed group links contained within the scope.

A media ZIP contains the same manifest as `chatvault.txt` with `media: true` and files at `media/<attachment-id>`. Picture metadata and attachment provenance are included in this mode. Text-only export omits image bytes and preserves attachment references. Android uses a private stage and the user's document picker. Restore validates the version, text encoding, row and size limits, source digests, ZIP entry names, sizes and checksums, and database relationships. A reviewed restore imports new chat IDs and reports existing IDs as skipped. A transaction and source cleanup protect the existing archive if validation or copying fails.

### Existing Android vault data

The earlier Android vault stores encrypted archives under a shared password. The version 5 upgrade keeps those objects intact. A read-only compatibility entry in Chats appears only when that archive contains legacy locked chats. It uses the previous password and retains the legacy retry policy. New chats use per-chat locks. Conversion of legacy encrypted data into the new storage format is deferred.

## Quality gates

1. Pure-Dart fixtures: Android/iPhone personal/group, multiline/Unicode, system events, replies, repeated identical messages, ambiguous date and missing media. The synthetic overlap pair should yield 45 events on Merge and 60 on Don't merge, preserving two same-time repeats.
2. Edge import and restore. Verify text and ZIP with companion media, linked and unmatched attachments, malformed archives and configured limits, storage failure, cancellation and interruption. Round-trip text and media ZIP backups and verify that failed restores leave the existing archive intact. For folder import, include about 50 exports of one chat, a mixed folder with two chats, identical source copies under different names, overlapping and repeated messages, renamed participants, an emoji self alias, unrelated large media and non-export text, ambiguous attachment names, and append to an existing chat. Verify Same chat and Different chats both commit one destination only.
3. Local privacy and integrity. Verify provenance and delete impact, basic password gating, retry persistence, and exclusion of locked chats from ordinary Calls and bulk backup. Keep existing protections and validate local operations with synthetic data.
4. Edge accessibility and large archives. Check keyboard navigation and visible focus, screen-reader labels, scalable text, light and dark contrast and reduced motion at narrow and wide widths. With a representative large synthetic archive, record import, scroll, search and backup behavior and check responsiveness and correct ordering.
5. Release. Add an open-source license and verify import, reading, media and backup on the final HTTPS origin in Edge. Confirm archive data persists after reload in the same browser profile and stays local. For a later Android APK, verify signed install and update, a basic offline workflow and continued access to synthetic legacy vault data.

## Deferred interfaces

Other source adapters implement the same normalized contract after evidence. Web uses browser storage rather than assuming native SQLite/file paths. AI is a later opt-in retrieval/answer system with source-linked citations and injection-resistant treatment of chat text; account/authentication schema is not designed as a release-1 service.

## Primary technical references

- [Flutter Android setup](https://docs.flutter.dev/platform-integration/android/setup)
- [Drift documentation](https://drift.simonbinder.eu/)
- [Android document picker](https://developer.android.com/reference/android/content/Intent#ACTION_OPEN_DOCUMENT)
- [archive package](https://pub.dev/packages/archive)
