# ChatVault — Local Data Schema

**Why this is the “backend schema”:** Release 1 has **no backend server, account database or authentication API**. The first-release browser archive is stored locally in IndexedDB per site and profile. A transactional snapshot stores chat metadata, ordered events and the event IDs backed by each import. A shared event survives until its final source is deleted. The SQLite and protected-file details below describe the existing Android adapter.

## Browser snapshot

IndexedDB database `chatvault` stores the archive as a JSON snapshot in object store `archive` under key `state`. Each chat stores local metadata and participant mappings, normalized events with raw timestamps, and a source map with filenames and ordered event IDs. Profile pictures are stored as thumbnails. Imports, edits, and deletes commit in a read-write transaction. The original WhatsApp file stays in its original location. Browser Locked Chats is pending its own encrypted storage design.

## Android storage boundaries

1. **Public catalog:** ordinary unlocked conversations and opaque locked-chat IDs/count only. It contains no locked names, text, media paths, thumbnails or FTS entries.
2. **Unlocked conversation data:** SQLite tables below and app-owned files partitioned by conversation.
3. **Locked conversation data:** the same logical tables inside separately protected encrypted storage per conversation. Only a protected key can open them; public metadata must not reveal content. The exact crypto/KDF/Keystore implementation is a mandatory security design gate in the TRD.
4. **Temporary staging:** private files awaiting validation; a recovery journal cleans or completes interrupted commits. No selected full ZIP spanning locked and unlocked chats is retained as an unprotected app copy.

Use opaque generated IDs. Never derive an ID solely from message text or timestamp; identical real messages must stay distinct. Store timestamps as nullable values plus their precision and source string. Preserve the exact source order independently of interpreted date.

## Android logical tables

| Table | Columns (required unless marked nullable) | Keys and relationships |
| --- | --- | --- |
| `conversation` | `id`, `source_app`, `kind` (personal/group), `local_name` nullable, `picture_object_id` nullable, `created_at`, `pinned_rank` nullable | PK `id`; source is WhatsApp in release 1. Lock state is represented by storage boundary, not a public content flag. |
| `locked_stub` (public catalog only) | `opaque_id`, `vault_locator`, `created_at` | PK `opaque_id`. No display fields. If counts are shown before auth, derive only aggregate count. |
| `person` | `id`, `is_you`, `created_at` | PK `id`. A global person link across chats requires explicit confirmation; a matching string is not proof. |
| `conversation_member` | `conversation_id`, `person_id`, `local_display_name`, `joined_order` nullable | Composite PK (`conversation_id`,`person_id`), FKs to conversation/person; unique normalized `local_display_name` per conversation, with user-facing conflict handling. |
| `person_alias` | `id`, `person_id`, `conversation_id`, `source_label`, `source_identifier` nullable, `first_seen_file_id` nullable | PK `id`, FKs; multiple raw labels can map to one local person. Do not discard older labels. |
| `import_batch` | `id`, `selected_at`, `committed_at` nullable, `status`, `decision_summary`, `warning_summary` nullable | PK `id`; one user confirmation may affect several conversations. Do not store a full readable mixed archive as the batch. |
| `source_file` | `id`, `batch_id`, `conversation_id`, `original_filename`, `source_format`, `content_object_id`, `byte_length`, `sha256`, `parse_status`, `imported_at` | PK `id`, FKs to batch/conversation/file_object. One logical per-conversation copy/excerpt; shared selection provenance remains `batch_id`. Failed files have no committed source_file. |
| `event` | `id`, `conversation_id`, `sender_person_id` nullable, `kind` (message/call/system), `raw_body` nullable, `source_order`, `source_timestamp` nullable, `known_local_datetime` nullable, `utc_instant` nullable, `time_precision` (unknown/date/minute/second), `timezone_status`, `placement_approximate`, `reply_event_id` nullable, `event_payload` nullable | PK `id`; FKs to conversation/person/self for confirmed replies. A call's known type/direction/duration are typed fields in versioned payload, absent values remain null. Immutable source values are never overwritten by local corrections. |
| `event_source` | `event_id`, `source_file_id`, `occurrence_index`, `byte_start` nullable, `byte_end` nullable, `raw_sender_label` nullable, `raw_timestamp` nullable, `merge_confidence` | Composite PK (`event_id`,`source_file_id`,`occurrence_index`); FKs to event/source_file. Many-to-many provenance permits merged visible events to survive removal of one import. A source occurrence can support at most one visible event. |
| `file_object` | `id`, `conversation_id`, `relative_private_path`, `kind` (source/media/picture), `mime_detected` nullable, `byte_length`, `sha256`, `created_at` | PK `id`; path is generated within that conversation's private root. Never trust archive paths as disk destinations. Delete only when all owning references are removed. |
| `attachment` | `id`, `conversation_id`, `event_id` nullable, `file_object_id` nullable, `source_file_id`, `source_reference` nullable, `original_filename`, `media_kind`, `link_status` (linked/unmatched/missing/unsupported), `preview_status` | PK `id`; FKs. A missing explicit reference has no file object. Unmatched physical files have no event. Unsupported preview is distinct from missing bytes. |
| `local_event_mark` | `event_id`, `starred_at` nullable | PK/FK to event. Star state is local metadata; original event remains read-only. |
| `import_operation` | `id`, `batch_id` nullable, `phase`, `staging_locator`, `started_at`, `last_checkpoint_at` | Recovery journal for interrupted staging/promotion. Remove after a verified commit or rollback. No raw chat text in logs. |
| `app_preferences` (unlocked settings store) | `singleton_id`, `theme_mode` (dark/light), `updated_at` | One non-sensitive row; dark is the default. Device text scale, reduced-motion, transparency and high-contrast preferences are read from the platform at runtime rather than copied into the chat schema. |

Indexes: (`event.conversation_id`, known time, source order), `event_source.source_file_id`, `attachment.event_id`, `conversation_member.local_display_name`, and an **unlocked-only** local full-text index for searchable event text. A search result must resolve to an event ID. Delete and lock transitions update indexes in the same recoverable operation. FTS never contains locked content in the public database.

## Android operations and integrity

- **Import:** validate and stage first; begin SQLite transaction; write batch, per-conversation source files, persons/aliases, events, event_source and attachments; promote staged files with a journal; commit or recover to a prior consistent state. The user sees only committed imports.
- **Merge:** new source occurrences may point to an existing event only after one-to-one review rules pass. Duplicate text inside a single source file yields separate event IDs. Uncertain matches remain separate with a review status in `event_payload`/decision record.
- **Delete import:** query source_file IDs and event_source links; preview the resulting orphaned events/media. After confirmation, remove these links, orphaned events and app-owned objects in a recoverable operation. An event backed by another source remains. Batch metadata is retained only while it has committed files or as a non-sensitive audit summary.
- **Correct group identity:** change conversation_member/person_alias mapping, not the raw event body or source label. The reader resolves the current local name for all historical events; alias history remains inspectable.
- **Lock/reset:** move data into the protected boundary without leaking into public indexes or thumbnails. Reset removes the relevant protected keys, stores, files and search data; other conversation roots remain untouched. Mixed batches are partitioned before lock.
- **Visible locked entry and theme:** the static **Locked chats** row in Settings links to authentication without querying protected names. Persist only the theme selection in `app_preferences`; no chat content, glass animation state or AI/sign-in placeholder state is stored there.
- **Export/re-import:** stable IDs are serialized; import treats prior IDs as provenance and reviews conflicts rather than overwriting a different event. A format version is mandatory.

## Android authentication and future schema

Release 1 has no `users`, `sessions`, `password_reset`, sync or AI tables. The app password for Locked Chats is a local secret/key-unlock mechanism, not a ChatVault account. Device authentication is also local. Future accounts and AI require a separate PRD/TRD update, explicit consent and a new schema; they must not be inferred from the placeholder screens.

## Migration policy

Number every local schema version. Back up a recoverable migration state, test upgrades from each released version, and never silently discard events or provenance. Changes to timestamp interpretation add a derived field/migration, leaving raw timestamp text intact.
