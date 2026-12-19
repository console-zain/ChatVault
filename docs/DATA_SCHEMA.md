# ChatVault — Local Data Schema

ChatVault uses local storage only. The browser archive lives in IndexedDB for the current site and profile. Android stores its archive in private SQLite and app-owned files. ChatVault has no server, login, or account database.

The date-order fallback is an app preference. It is saved in the IndexedDB snapshot on web and in Android’s private import preferences. It defaults to day first and is applied when parsing new source files.

## Browser snapshot

IndexedDB database `chatvault` stores the archive as a JSON snapshot in object store `archive` under key `state`. Chats store local metadata and participant mappings, ordered events with raw timestamps, source membership and picture thumbnails. A shared event survives until the final backing source is deleted. The per-chat lock record lives beside chat metadata in the same snapshot. Store updates transactionally and leave the original WhatsApp file in place. The attachment byte map is keyed by generated ID. Events and the unattached list store attachment metadata, and source records carry media ownership. Import commits all three together so delete and backup can preserve shared files and message links.

### Folder import data rules

A folder selection can stage candidate groups for several chats. A confirmed folder import writes source and event data for one destination chat. Files outside the chosen conversation remain uncommitted. Use content digests to identify identical source bytes and keep each accepted source's own provenance even when overlapping occurrences share an event.

Each chosen source label maps to a stable participant identity scoped to the destination conversation. Multiple source labels may resolve to the same You identity or the same local contact or group member. Keep the source label and source occurrence unchanged when assigning or correcting local display names. A private chat keeps one confirmed contact identity and uses the chat title for display. Appending reuses established member identities and mappings where confirmed.

## Android storage boundaries

1. **Chat catalog:** all chat rows expose their normal name, picture, source, pin, and lock indicator.
2. **Conversation data:** keep the existing SQLite tables and app-owned files. Access checks gate locked content in the app.
3. **Temporary staging:** private files await validation. A recovery journal completes or cleans interrupted commits.
4. **Existing vault:** preserve its encrypted objects and opaque entries until a verified migration or compatible read path is available.

Use opaque generated IDs. Never derive an ID solely from message text or timestamp; identical real messages must stay distinct. Store timestamps as nullable values plus their precision and source string. Preserve the exact source order independently of interpreted date.

## Android logical tables

| Table | Columns (required unless marked nullable) | Keys and relationships |
| --- | --- | --- |
| `conversation` | `id`, `source_app`, `kind` (personal/group), `local_name` nullable, `picture_object_id` nullable, `created_at`, `pinned_rank` nullable | PK `id`; source is WhatsApp. The presence of a per-chat lock record drives the lock indicator. |
| `conversation_lock` | `conversation_id`, `record` | Added in Android schema v5. PK/FK `conversation_id` cascades on delete. The JSON record holds version, salt, verifier, optional local date, and a failed count from 0 to 3. IndexedDB uses the same record on the chat. |
| `person` | `id`, `is_you`, `created_at` | PK `id`. A global person link across chats requires explicit confirmation; a matching string is not proof. |
| `conversation_member` | `conversation_id`, `person_id`, `local_display_name`, `joined_order` nullable | Composite PK (`conversation_id`,`person_id`), FKs to conversation/person; unique normalized `local_display_name` per conversation, with user-facing conflict handling. |
| `person_alias` | `id`, `person_id`, `conversation_id`, `source_label`, `source_identifier` nullable, `first_seen_file_id` nullable | PK `id`, FKs; multiple raw labels can map to one local person. Do not discard older labels. |
| `import_batch` | `id`, `selected_at`, `committed_at` nullable, `status`, `decision_summary`, `warning_summary` nullable | PK `id`; a folder-import confirmation writes sources for one conversation. The staging selection can contain several candidates. Keep each accepted source's provenance. |
| `source_file` | `id`, `batch_id`, `conversation_id`, `original_filename`, `source_format`, `content_object_id`, `byte_length`, `sha256`, `parse_status`, `imported_at` | PK `id`, FKs to batch/conversation/file_object. One logical per-conversation copy/excerpt; shared selection provenance remains `batch_id`. Failed files have no committed source_file. |
| `event` | `id`, `conversation_id`, `sender_person_id` nullable, `kind` (message/call/system), `raw_body` nullable, `source_order`, `source_timestamp` nullable, `known_local_datetime` nullable, `utc_instant` nullable, `time_precision` (unknown/date/minute/second), `timezone_status`, `placement_approximate`, `reply_event_id` nullable, `event_payload` nullable | PK `id`; FKs to conversation/person/self for confirmed replies. A call's known type/direction/duration are typed fields in versioned payload, absent values remain null. Immutable source values are never overwritten by local corrections. |
| `event_source` | `event_id`, `source_file_id`, `occurrence_index`, `byte_start` nullable, `byte_end` nullable, `raw_sender_label` nullable, `raw_timestamp` nullable, `merge_confidence` | Composite PK (`event_id`,`source_file_id`,`occurrence_index`); FKs to event/source_file. Many-to-many provenance permits merged visible events to survive removal of one import. A source occurrence can support at most one visible event. |
| `file_object` | `id`, `conversation_id`, `relative_private_path`, `kind` (source/media/picture), `mime_detected` nullable, `byte_length`, `sha256`, `created_at` | PK `id`; path is generated within that conversation's private root. Never trust archive paths as disk destinations. Delete only when all owning references are removed. |
| `attachment` | `id`, `conversation_id`, `event_id` nullable, `file_object_id` nullable, `source_file_id`, `source_reference` nullable, `original_filename`, `media_kind`, `link_status` (linked/unmatched/missing/unsupported), `preview_status` | PK `id`; FKs. A missing explicit reference has no file object. Unmatched physical files have no event. Unsupported preview is distinct from missing bytes. |
| `local_event_mark` | `event_id`, `starred_at` nullable | PK/FK to event. Star state is local metadata; original event remains read-only. |
| `import_operation` | `id`, `batch_id` nullable, `phase`, `staging_locator`, `started_at`, `last_checkpoint_at` | Recovery journal for interrupted staging/promotion. Remove after a verified commit or rollback. No raw chat text in logs. |
| `app_preferences` (unlocked settings store) | `singleton_id`, `theme_mode` (dark/light), `updated_at` | One non-sensitive row; dark is the default. Device text scale, reduced-motion, transparency and high-contrast preferences are read from the platform at runtime rather than copied into the chat schema. |

Indexes cover event time/source order, import provenance, attachments and local display names. General content queries exclude locked chats. In-chat search is scoped to the authenticated conversation. Unlocked access for a reader visit stays in memory.

Captions on omitted attachments and display text for WhatsApp notices are derived from the preserved body. The display alias for an identified personal contact comes from the conversation title. These projections keep existing event and sender identities intact.

## Android operations and integrity

- **Import:** validate and stage first; begin SQLite transaction; write batch, per-conversation source files, persons/aliases, events, event_source and attachments; promote staged files with a journal; commit or recover to a prior consistent state. The user sees only committed imports.
- **Merge:** new source occurrences may point to an existing event only after one-to-one review rules pass. Duplicate text inside a single source file yields separate event IDs. Uncertain matches remain separate with a review status in `event_payload`/decision record.
- **Delete import:** query source_file IDs and event_source links; preview the resulting orphaned events/media. After confirmation and expiry of the Undo window, remove these links, orphaned events and app-owned objects in a recoverable operation. An event backed by another source remains. Batch metadata is retained only while it has committed files or as a non-sensitive audit summary.
- **Correct group identity:** change conversation_member/person_alias mapping, not the raw event body or source label. The reader resolves the current local name for all historical events; alias history remains inspectable.
- **Lock:** write only the local verifier and attempt state after matching password confirmation. Existing message, source, pin and picture records remain in place.
- **Retry and deletion:** atomically update the chat's attempt date/count on a failed check. A correct password can remove that chat’s lock record, preserving its archive and metadata. Leave other chats untouched. Deleting a conversation also deletes its lock record and preserves external originals.
- **Export/re-import:** stable IDs are serialized; import treats prior IDs as provenance and reviews conflicts rather than overwriting a different event. A format version is mandatory.

## Local access and migration

The per-chat password is local and has no recovery record, account, biometric credential or sync state. Existing ordinary chats stay unlocked on upgrade. Preserve the legacy Android encrypted store until its authenticated conversion has been verified.

## Migration policy

Number every local schema version. Back up a recoverable migration state, test upgrades from each released version, and never silently discard events or provenance. Changes to timestamp interpretation add a derived field/migration, leaving raw timestamp text intact.
