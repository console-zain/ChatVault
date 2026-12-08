# ChatVault — Technical Requirements Document

**Status:** The web build has passed synthetic tests in Microsoft Edge. [GitHub hosts the development source](https://github.com/console-zain/ChatVault). Static HTTPS deployment remains pending. The project also includes the Android adapter.

## Stack and boundaries

| Layer | Choice | Contract / validation |
| --- | --- | --- |
| App | Flutter and Dart, web first | Build and exercise the shared UI in Edge. Publish only the static Flutter build output. Native adapters have their own verification. |
| Source parser | Pure Dart WhatsApp parser in `lib/import/whatsapp_text_parser.dart` | Detect supported Android/iPhone header variants, multiline text, senders, system/call/media markers and uncertain dates. Return normalized events and date-order evidence. |
| Picker | Browser File API and Android Storage Access Framework | Browser input accepts one UTF-8 WhatsApp text file up to 2 MiB per pick. The browser validates PNG, JPEG, and WebP image data, limits input to 8 MiB, 8,192 pixels per side and 32 megapixels, and stores thumbnails up to 256 pixels per side. ZIP and media import are pending in Edge. |
| ZIP | Dart `archive` candidate with bounded entry-by-entry extraction | Validate entry paths, symlinks, expanded size, count and compression ratio before writing into a private staging area. Do not trust an archive's filename or MIME alone. |
| Local index | IndexedDB in the browser and SQLite on Android | Browser imports, edits and deletes commit atomically before the UI reports success. Keep browser data on the current origin and profile. |
| Android app-owned files | Private per-conversation directories | Store validated source excerpts/copies and media by immutable generated ID. Batch provenance is metadata. A mixed locked/unlocked archive must not persist as one readable ZIP. Stage → validate → transactional metadata commit → atomic file promotion or rollback/recovery journal. |
| Android device auth | Android platform secure key APIs | Device authentication is an alternative unlock path, not itself encryption. Design protected keys, app-password derivation, re-lock timing and reset with a security review before implementation. Never store plaintext app passwords. |
| UI state | Flutter state local to feature, repository streams where needed | Keep parsing/storage separate from widgets. Preserve navigation and scroll state; paginate reader queries. Avoid a global state framework until complexity warrants it. |
| Design system | Flutter theme tokens and reusable widgets | Dark default/light choice, system text scale, 4-point spacing, rounded/pill shapes, medium outline local icons, translucent tinted chat/call bubbles and glass chrome. Persist local theme choice. Test compositing in Edge at narrow and wide widths. |
| Glass and motion | Bounded backdrop effects and platform-respectful animation | The retired fictional HTML preview explored the owner-supplied AIDesigner Liquid Metal CDN runtime behind glass, with a plain fallback. This third-party WebGL script is **not** a production dependency: real chat content must stay offline and must not be exposed to a remote script. Use translucent tinted bubbles, lens buttons and readable solid fallbacks. Choose a bundled background effect only after license and privacy review, reduced-motion checks, and Edge performance testing. |
| Android export and planned browser backup | Versioned UTF-8 ChatVault text; ZIP + manifest when media chosen | Stable IDs, escaping/length rules, timestamp precision/status, aliases/local names and provenance. Write to a temporary destination and finalize only after success; test round trip and migration. |
| Network | None for core release | No account/AI backend, upload, hosted database or analytics SDK. Optional external support destination opens only by explicit user action; no chat data in the URL. |

Host `build/web` as static files. Production storage is tied to its stable HTTPS origin. Test imports with synthetic or redacted data and keep export files out of the public source repository.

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

The browser saves normalized events, raw timestamps, and source membership in IndexedDB. Android also retains imported text bytes in app-private storage. The current parser returns the original timestamp, its precision, and an interpreted local date and time when supported by the evidence. Unambiguous numeric dates can provide a suggested order for ambiguous dates in the same transcript. If evidence is absent or conflicting, leave those dates unresolved. Review can always override the suggestion or keep uncertainty. Equal timestamps retain source order. The merge engine compares **occurrences**, not just strings: mapped sender + full content + compatible timestamp precision + neighboring order, with one-to-one alignment. A doubtful match is never silently dropped. Media links require explicit reference/path evidence; collisions and unattached media remain reviewable. Calls without time/direction/duration do not inherit guesses. Presentation formats known dates as `dd/MMM/yyyy` and clocks as `h:mm a`; combined labels use a comma. Display formatting leaves stored timestamps, precision, sort keys and merge evidence intact.

The Calls query sorts known timestamps descending, without a user-sort mode. Events without an evidenced time are presented in a separate unknown-time section, not inserted by a guessed clock value. Edge keeps Locked Chats unavailable pending an independently verified encrypted browser design. The protected UI must keep names and snippets hidden before key release.

For Android batch import and future browser batch support, stage and validate each file independently. Let the user confirm the valid subset. Android uses a recovery journal to coordinate metadata and app-owned files. In Edge, IndexedDB commits the snapshot only after a successful transaction. Append checks source membership and participant mappings and reports conflicts or storage failures. Both adapters preview deletion impact and retain events backed by another source.

## Android lock, privacy and backup

The ordinary catalog must expose no locked names, snippets, media thumbnails or searchable text. Protected conversations use separate encrypted content/key material with only opaque locked counts in the public catalog. Device auth or app password can release the key; a lost password with working device auth remains unlockable. No recovery key/server exists. Destructive reset deletes protected records, app-owned files, indexes and keys after a count-only preview; separate external originals are unaffected. Define the actual encryption primitive, KDF parameters, Android Keystore binding, migration and crash recovery in a dedicated threat-model task **before coding Locked Chats**; a UI gate alone is insufficient.

Exclude private stores from Android automatic cloud backup and test device transfer/restore. Manual Export all is user-controlled; locked chats require authentication and explicit inclusion. No promise of forensic erasure from flash or external backups. Never log message text, media paths or passwords. Imported content is untrusted data, never executable HTML or app instructions.

### ChatVault backup format v1

A text backup uses UTF-8 JSON Lines. The first line identifies `format: ChatVault`, `version: 1` and `media: false`. Each following object is one typed archive row. The final object has `type: end` and the row count. Native JSON escaping preserves line breaks and Unicode. Event rows include their stable UUID, exact original timestamp, time precision, nullable interpreted date/time and normalized payload. Text sources include their original bytes as Base64 plus SHA-256 and provenance. Export preserves local names, aliases, pins, stars and confirmed group links contained within the scope.

A media ZIP contains the same manifest as `chatvault.txt` with `media: true` and files at `media/<attachment-id>`. Picture metadata and attachment provenance are included in this mode. Text-only export omits image bytes and preserves attachment references. Android uses a private stage and the user's document picker. Restore validates the version, text encoding, row and size limits, source digests, ZIP entry names, sizes and checksums, and database relationships. A reviewed restore imports new chat IDs and reports existing IDs as skipped. A transaction and source cleanup protect the existing archive if validation or copying fails.

### Locked Chats threat model for implementation review

The protected assets are source files, normalized events, media, names, thumbnails, search results, and unlock keys. Treat backups, transfers, unlocked catalog queries, interruption during migration, and repeated password guesses as exposure paths. A process compromise while the vault is unlocked and forensic recovery from external originals are outside the app’s protection guarantees.

- **Content encryption.** Generate a random data key per conversation. Encrypt authenticated conversation records and files with a vetted AEAD implementation using a fresh nonce per encryption. Authenticate the conversation ID, object ID and format version with each ciphertext. Never use unverified decrypted bytes to render content.
- **App password.** Wrap the vault key with a key derived from a fresh random salt and a versioned, memory-hard KDF. Calibrate parameters on the minimum supported device and record them before implementation. Persist the salt, parameters and authenticated key wrapper. A successful authenticated unwrap verifies the password without storing it. Rate-limit interactive attempts. Password loss never transfers data to a recovery service.
- **Device authentication.** On devices that support it, keep a distinct vault-key wrapper backed by a device-bound Android Keystore key with user authentication required. Verify the permitted credential and biometric combinations for each supported API level. An authentication screen alone must never release protected bytes. A missing or invalidated device key leaves the password path available.
- **Journaled transition.** Stage and verify the encrypted store before the catalog switches to an opaque stub. Keep public indexes, filenames, media previews and search history free of protected data. Enable deletion safeguards for SQLite and checkpoint any WAL after the transition. Delete plaintext staging and old app-owned source files after the switch. On interruption, recover to either a fully readable unlocked archive or a verified encrypted vault; keep the source until one of those states is durable.
- **Session and reset.** Release keys only inside the unlocked session. On relock or backgrounding, clear reader and search state with keys and plaintext previews. Reset shows the number of affected chats, requires separate destructive confirmation, and removes only protected app-owned records, files, indexes and wrappers. Do not report success until cleanup can be verified.
- **Release evidence.** Verify wrong-password behavior, key invalidation, background relock, crash at every transition, shared-batch isolation, exclusion from backup and device transfer, and reset on Android before shipping the feature.

Platform reference: [Android authentication and Keystore keys](https://developer.android.com/identity/sign-in/biometric-auth).

#### Locked Chats implementation design

- Keep the normal SQLite catalog for unlocked conversations. A locked conversation has only an opaque ID and a transition state in the public database. An encrypted catalog object carries names, members, normalized events, provenance, local edits, and object identities. Store each original file and media object separately so opening an attachment does not decrypt the whole conversation. Object names are random IDs. Use Tink Streaming AEAD with the AES128-GCM-HKDF 1 MiB template and bind the format version, conversation ID, object ID, and record type as associated data. Include expected sizes and object identities in the encrypted catalog. Verify the complete catalog before use and verify every object's completeness and integrity before committing a lock transition. [Tink Streaming AEAD](https://developers.google.com/tink/streaming-aead)
- Generate a random vault key and independently generated conversation keysets. Use AES-256-GCM to wrap conversation keysets with the vault key. Derive the password wrapper key with Argon2id and use a versioned parameter preset. The starting calibration candidate is 64 MiB, three passes, four lanes, a fresh 128-bit salt, and a 256-bit derived key. Compare with the RFC test vectors and measure memory and time on the minimum supported Android device before selecting the production preset. Persist a preset identifier and reject unknown values before allocating memory. Interactive retries use persisted backoff and never erase chats automatically. [RFC 9106 parameter choice](https://www.rfc-editor.org/rfc/rfc9106.html#section-4)
- An optional Android Keystore wrapper uses an authentication-required key for each sensitive operation. On Android 11 and later, confirm device credential and strong biometric support before enabling the wrapper. Release keys through the authenticated operation and keep password unlock usable if the device key changes or is invalidated. Keep all unlocked material in the active session. Clear key references, protected reader state, and protected previews on backgrounding or explicit relock. [Android biometric authentication](https://developer.android.com/identity/sign-in/biometric-auth)
- Stage ciphertext in app-private, backup-excluded storage. Sync and verify it, then make the public cutover a single transaction that inserts the opaque stub and removes the unlocked rows and cross-chat relations. Journal cleanup evidence for the exact old conversation file root before committing. Recovery leaves the normal archive available after an uncommitted transition, or completes cleanup after commit. Shared import batches and other conversation roots stay outside that cleanup. Enable SQLite secure deletion before migration and handle any journal or WAL that can retain plaintext. Report a lock as complete after verifying plaintext cleanup.
- The initial native protected-reader projection validates a locked manifest into a private in-memory SQLite database. It uses the regular reader mapping and no source or media files are written. The Android viewer still resolves attachments only through the unlocked archive. A separate native protected attachment read delivers bytes to its caller after authentication and clears the supplied buffer when the caller returns. The in-memory projection currently limits the manifest to 16 MiB. Add a bounded large-history path and lifecycle-owned protected UI before exposing the control.
- Normal exports and searches work only from unlocked rows. Including a protected chat in a manual export requires a fresh unlock and explicit selection. Protected media can be rendered from authenticated reads during an unlocked session. A user-authorized external copy remains outside the vault and cannot be recalled. Destructive reset clears the protected records and wrappers only after counting affected chats and obtaining the separate reset confirmation.

## Quality gates

1. Pure-Dart fixtures: Android/iPhone personal/group, multiline/Unicode, system events, replies, repeated identical messages, ambiguous date and missing media. The synthetic overlap pair should yield 45 events on Merge and 60 on Don't merge, preserving two same-time repeats.
2. Edge import: text-only and, when implemented, with-media WhatsApp exports, ZIP limits, low storage, cancellation and interruption. Verify media linking with a representative consented or redacted export.
3. Persistence: migration, multi-import provenance, correction of group identity, delete-impact accuracy, locked/unlocked shared batch reset, manual export round trip and backup exclusion.
4. UX: small/large text, screen readers, keyboard/focus, reduced motion/transparency and high contrast, long and non-Latin names, narrow/wide Edge, local processing and realistic large histories. Render dark and light themes with glass/solid fallbacks and inspect composited text/control contrast. Profile blur, transitions and reader scrolling on a representative modest device; animation must not reorder visible archive events.
5. Release: versioned privacy/support information, reviewed open-source license and repository contents, static HTTPS preview, and an observed Edge import/read/export path before public rollout.

## Deferred interfaces

Other source adapters implement the same normalized contract after evidence. Web uses browser storage rather than assuming native SQLite/file paths. AI is a later opt-in retrieval/answer system with source-linked citations and injection-resistant treatment of chat text; account/authentication schema is not designed as a release-1 service.

## Primary technical references

- [Flutter Android setup](https://docs.flutter.dev/platform-integration/android/setup)
- [Drift documentation](https://drift.simonbinder.eu/)
- [Android document picker](https://developer.android.com/reference/android/content/Intent#ACTION_OPEN_DOCUMENT)
- [archive package](https://pub.dev/packages/archive)
- [local_auth package](https://pub.dev/packages/local_auth)
