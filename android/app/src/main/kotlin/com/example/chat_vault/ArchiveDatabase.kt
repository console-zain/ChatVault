package com.example.chat_vault

import android.content.ContentValues
import android.content.Context
import android.database.DatabaseErrorHandler
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteDatabaseCorruptException
import android.database.sqlite.SQLiteOpenHelper
import android.system.ErrnoException
import android.system.Os
import android.system.OsConstants
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import java.util.UUID

internal class ArchiveDatabase(context: Context) :
    SQLiteOpenHelper(
        context, "chatvault.db", null, 5,
        DatabaseErrorHandler { throw SQLiteDatabaseCorruptException("The private archive is corrupt") },
    ) {

    private val sources = File(context.noBackupFilesDir, "archive-sources")
    private val vaultRoot = File(context.noBackupFilesDir, "locked-chat-snapshots")
    private val generatedId = Regex("[0-9a-f-]{36}")

    override fun onConfigure(db: SQLiteDatabase) {
        db.setForeignKeyConstraintsEnabled(true)
        db.execSQL("PRAGMA synchronous = FULL")
    }

    override fun onCreate(db: SQLiteDatabase) {
        if (vaultRoot.listFiles()?.any { it.isDirectory && it.extension == "vault" } == true) {
            error("Cannot recreate an archive index while protected snapshots exist")
        }
        if (sources.listFiles()?.any { directory ->
            directory.listFiles()?.any {
                (it.isFile && it.extension == "txt") || (it.isDirectory && it.extension == "media")
            } == true
        } == true) {
            error("Cannot recreate an archive index while source files exist")
        }
        createSchema(db)
    }

    private fun createSchema(db: SQLiteDatabase) {
        db.execSQL("""
            CREATE TABLE conversation (
                id TEXT PRIMARY KEY, name TEXT NOT NULL, initials TEXT NOT NULL,
                kind TEXT NOT NULL, own_sender TEXT,
                created_at INTEGER NOT NULL, pinned_rank INTEGER, appended INTEGER NOT NULL DEFAULT 0,
                picture BLOB
            )
        """.trimIndent())
        db.execSQL("""
            CREATE TABLE conversation_member (
                conversation_id TEXT NOT NULL REFERENCES conversation(id) ON DELETE CASCADE,
                source_label TEXT NOT NULL, local_name TEXT NOT NULL, joined_order INTEGER NOT NULL,
                PRIMARY KEY(conversation_id, source_label)
            )
        """.trimIndent())
        db.execSQL("""
            CREATE TABLE person_alias (
                conversation_id TEXT NOT NULL, source_label TEXT NOT NULL, member_key TEXT NOT NULL,
                PRIMARY KEY(conversation_id, source_label, member_key),
                FOREIGN KEY(conversation_id, member_key)
                    REFERENCES conversation_member(conversation_id, source_label) ON DELETE CASCADE
            )
        """.trimIndent())
        db.execSQL("""
            CREATE TABLE import_batch (
                id TEXT PRIMARY KEY, committed_at INTEGER NOT NULL
            )
        """.trimIndent())
        db.execSQL("""
            CREATE TABLE source_file (
                id TEXT PRIMARY KEY,
                batch_id TEXT NOT NULL REFERENCES import_batch(id),
                conversation_id TEXT NOT NULL REFERENCES conversation(id) ON DELETE CASCADE,
                original_filename TEXT NOT NULL, relative_path TEXT NOT NULL UNIQUE,
                byte_length INTEGER NOT NULL, sha256 TEXT NOT NULL
            )
        """.trimIndent())
        db.execSQL("""
            CREATE TABLE event (
                id TEXT PRIMARY KEY,
                conversation_id TEXT NOT NULL REFERENCES conversation(id) ON DELETE CASCADE,
                source_order INTEGER NOT NULL, raw_body TEXT NOT NULL,
                source_timestamp TEXT NOT NULL, known_local_datetime TEXT,
                time_precision TEXT NOT NULL, kind TEXT NOT NULL,
                member_key TEXT, order_hint TEXT NOT NULL, payload TEXT NOT NULL
            )
        """.trimIndent())
        db.execSQL("""
            CREATE TABLE event_source (
                event_id TEXT NOT NULL REFERENCES event(id) ON DELETE CASCADE,
                source_file_id TEXT NOT NULL REFERENCES source_file(id) ON DELETE CASCADE,
                occurrence_index INTEGER NOT NULL, raw_sender_label TEXT, raw_timestamp TEXT NOT NULL,
                PRIMARY KEY(source_file_id, occurrence_index),
                UNIQUE(event_id, source_file_id)
            )
        """.trimIndent())
        db.execSQL("""
            CREATE TABLE local_event_mark (
                event_id TEXT PRIMARY KEY REFERENCES event(id) ON DELETE CASCADE,
                starred_at INTEGER NOT NULL
            )
        """.trimIndent())
        db.execSQL("CREATE INDEX event_order ON event(conversation_id, source_order)")
        db.execSQL("CREATE INDEX source_conversation ON source_file(conversation_id)")
        db.execSQL("CREATE INDEX event_provenance ON event_source(event_id)")
        db.execSQL("""
            CREATE TABLE app_preferences (
                id INTEGER PRIMARY KEY CHECK (id = 1), theme_mode TEXT NOT NULL
            )
        """.trimIndent())
        createGroupLinks(db)
        createMediaTables(db)
        createLockedIndex(db)
        createChatLockTable(db)
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        check(oldVersion in 1..4 && newVersion == 5)
        if (oldVersion == 1) createGroupLinks(db)
        if (oldVersion <= 2) createMediaTables(db)
        if (oldVersion <= 3) createLockedIndex(db)
        createChatLockTable(db)
    }

    private fun createChatLockTable(db: SQLiteDatabase) {
        db.execSQL("""
            CREATE TABLE conversation_lock (
                conversation_id TEXT PRIMARY KEY NOT NULL REFERENCES conversation(id) ON DELETE CASCADE,
                record TEXT NOT NULL
            )
        """.trimIndent())
    }

    private fun createLockedIndex(db: SQLiteDatabase) {
        db.execSQL("""
            CREATE TABLE locked_snapshot (
                id TEXT NOT NULL PRIMARY KEY,
                generation TEXT NOT NULL UNIQUE,
                ciphertext_digest BLOB NOT NULL,
                cleanup_pending INTEGER NOT NULL CHECK (cleanup_pending IN (0, 1))
            )
        """.trimIndent())
    }

    private fun createMediaTables(db: SQLiteDatabase) {
        db.execSQL("""
            CREATE TABLE source_media (
                id TEXT PRIMARY KEY,
                source_file_id TEXT NOT NULL REFERENCES source_file(id) ON DELETE CASCADE,
                filename TEXT NOT NULL, mime_type TEXT NOT NULL, byte_length INTEGER NOT NULL,
                UNIQUE(source_file_id, id)
            )
        """.trimIndent())
        db.execSQL("""
            CREATE TABLE event_source_media (
                source_file_id TEXT NOT NULL, occurrence_index INTEGER NOT NULL, media_id TEXT NOT NULL,
                PRIMARY KEY(source_file_id, occurrence_index),
                FOREIGN KEY(source_file_id, occurrence_index)
                    REFERENCES event_source(source_file_id, occurrence_index) ON DELETE CASCADE,
                FOREIGN KEY(source_file_id, media_id)
                    REFERENCES source_media(source_file_id, id) ON DELETE CASCADE
            )
        """.trimIndent())
        db.execSQL("CREATE INDEX media_occurrences ON event_source_media(source_file_id, media_id)")
    }

    data class MediaFile(val file: File, val name: String, val mimeType: String, val size: Long, val chat: String)

    fun resolveMedia(id: String): MediaFile? {
        if (!generatedId.matches(id)) return null
        return readableDatabase.rawQuery(
            """
                SELECT source_file.conversation_id, source_file.id, media.filename,
                       media.mime_type, media.byte_length
                FROM source_media media JOIN source_file ON source_file.id = media.source_file_id
                WHERE media.id = ?
            """.trimIndent(),
            arrayOf(id),
        ).use {
            if (!it.moveToFirst()) return@use null
            val chat = it.getString(0)
            val source = it.getString(1)
            if (!generatedId.matches(chat) || !generatedId.matches(source)) return@use null
            val file = File(sources, "$chat/$source.media/$id")
            val size = it.getLong(4)
            if (!file.isFile || file.length() != size) return@use null
            MediaFile(file, it.getString(2), it.getString(3), size, chat)
        }
    }

    // External viewers must never receive a locked chat's attachment.
    fun shareableMedia(id: String): MediaFile? =
        resolveMedia(id)?.takeIf { chatLockRecord(it.chat) == null }

    private fun createGroupLinks(db: SQLiteDatabase) {
        db.execSQL("""
            CREATE TABLE confirmed_group_member (
                personal_chat TEXT NOT NULL, personal_member TEXT NOT NULL,
                group_chat TEXT NOT NULL, group_member TEXT NOT NULL,
                PRIMARY KEY(personal_chat, personal_member, group_chat),
                FOREIGN KEY(personal_chat, personal_member)
                    REFERENCES conversation_member(conversation_id, source_label) ON DELETE CASCADE,
                FOREIGN KEY(group_chat, group_member)
                    REFERENCES conversation_member(conversation_id, source_label) ON DELETE CASCADE,
                CHECK(personal_chat != group_chat)
            )
        """.trimIndent())
        db.execSQL("CREATE INDEX confirmed_group_owner ON confirmed_group_member(group_chat, group_member)")
    }

    private val groupCandidates = """
        SELECT g.id, g.name, m.source_label AS group_member, m.local_name, peer.source_label AS personal_member,
               COALESCE(link.group_member = m.source_label, 0)
        FROM conversation p
        JOIN conversation_member peer
          ON peer.conversation_id = p.id AND peer.source_label != p.own_sender
        JOIN conversation g ON g.kind = 'group'
        JOIN conversation_member m
          ON m.conversation_id = g.id AND m.source_label != g.own_sender
        LEFT JOIN confirmed_group_member link
          ON link.personal_chat = p.id AND link.personal_member = peer.source_label AND link.group_chat = g.id
        WHERE p.id = ? AND p.kind = 'personal'
          AND EXISTS (SELECT 1 FROM conversation_member WHERE conversation_id = p.id AND source_label = p.own_sender)
          AND EXISTS (SELECT 1 FROM conversation_member WHERE conversation_id = g.id AND source_label = g.own_sender)
          AND NOT EXISTS (
              SELECT 1 FROM conversation_member other
              WHERE other.conversation_id = p.id AND other.source_label NOT IN (p.own_sender, peer.source_label)
          )
          AND (link.group_member IS NULL OR link.group_member = m.source_label)
    """.trimIndent()

    fun listGroupLinks(chat: String): List<Map<String, Any>> = readableDatabase.rawQuery(
        "$groupCandidates ORDER BY g.name COLLATE NOCASE, g.id, m.local_name COLLATE NOCASE",
        arrayOf(chat),
    ).use { cursor ->
        buildList {
            while (cursor.moveToNext()) add(mapOf(
                "group" to cursor.getString(0),
                "groupName" to cursor.getString(1),
                "member" to cursor.getString(2),
                "memberName" to cursor.getString(3),
                "confirmed" to (cursor.getInt(5) == 1),
            ))
        }
    }

    fun changeGroupLink(chat: String, group: String, member: String, confirmed: Boolean) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            val peer = db.rawQuery(
                "$groupCandidates AND g.id = ? AND m.source_label = ?",
                arrayOf(chat, group, member),
            ).use {
                check(it.moveToFirst())
                check((it.getInt(5) == 1) != confirmed)
                it.getString(4)
            }
            if (confirmed) {
                db.insertOrThrow("confirmed_group_member", null, ContentValues().apply {
                    put("personal_chat", chat)
                    put("personal_member", peer)
                    put("group_chat", group)
                    put("group_member", member)
                })
            } else {
                check(db.delete(
                    "confirmed_group_member",
                    "personal_chat = ? AND personal_member = ? AND group_chat = ? AND group_member = ?",
                    arrayOf(chat, peer, group, member),
                ) == 1)
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    fun load(): String {
        val db = writableDatabase
        val pending = db.rawQuery("SELECT id FROM locked_snapshot WHERE cleanup_pending = 1", null).use { cursor ->
            buildList { while (cursor.moveToNext()) add(cursor.getString(0)) }
        }
        for (id in pending) runCatching { finishLockedCleanup(db, id) }
        recoverSources(db)
        val chats = JSONArray()
        db.rawQuery(
            "SELECT id FROM conversation ORDER BY created_at DESC, id",
            null,
        ).use { cursor ->
            while (cursor.moveToNext()) chats.put(readChat(db, cursor.getString(0), summary = true))
        }
        val light = db.rawQuery(
            "SELECT theme_mode FROM app_preferences WHERE id = 1",
            null,
        ).use { it.moveToFirst() && it.getString(0) == "light" }
        return JSONObject().put("chats", chats).put("light", light).put("legacyLocked", lockedCount()).toString()
    }

    fun chatLockRecord(id: String): String? = chatLockRecord(readableDatabase, id)

    private fun chatLockRecord(db: SQLiteDatabase, id: String): String? =
        db.rawQuery("SELECT record FROM conversation_lock WHERE conversation_id = ?", arrayOf(id)).use {
            if (it.moveToFirst()) it.getString(0) else null
        }

    fun replaceChatLock(id: String, expected: String?, updated: String?): Boolean {
        val db = writableDatabase
        db.beginTransaction()
        try {
            if (chatLockRecord(db, id) != expected) return false
            if (updated == null) {
                db.delete("conversation_lock", "conversation_id = ?", arrayOf(id))
            } else {
                val values = ContentValues().apply {
                    put("conversation_id", id)
                    put("record", updated)
                }
                check(db.replaceOrThrow("conversation_lock", null, values) != -1L)
            }
            db.setTransactionSuccessful()
            return true
        } finally {
            db.endTransaction()
        }
    }

    fun pinChat(id: String, pinned: Boolean) {
        val values = ContentValues().apply {
            if (pinned) put("pinned_rank", System.currentTimeMillis()) else putNull("pinned_rank")
        }
        check(writableDatabase.update("conversation", values, "id = ?", arrayOf(id)) == 1)
    }

    fun deleteChat(id: String) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            check(db.delete("conversation", "id = ?", arrayOf(id)) == 1)
            db.execSQL("DELETE FROM import_batch WHERE NOT EXISTS (SELECT 1 FROM source_file WHERE batch_id = import_batch.id)")
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
        // The startup sweep retries cleanup if the process stops after the commit.
        runCatching { recoverSources(db) }
    }

    fun openChat(id: String, access: Boolean = false): String {
        val db = readableDatabase
        check(access || chatLockRecord(db, id) == null)
        return readChat(db, id).toString()
    }

    fun writeBackup(chat: String?, media: Boolean, file: File, access: Boolean = false) {
        val db = readableDatabase
        check(chat == null || access || chatLockRecord(db, chat) == null)
        ArchiveTransfer.export(db, sources, chat, media, file) { readLargeEvent(db, it) }
    }

    fun prepareLockedSnapshot(chat: String, vault: ArchiveVault): ArchiveVault.Snapshot {
        val conversation = UUID.fromString(chat)
        require(conversation.toString() == chat)
        val db = readableDatabase
        check(db.rawQuery("SELECT 1 FROM conversation WHERE id = ?", arrayOf(chat)).use { it.moveToFirst() })
        val snapshot = vault.stage(vaultRoot, conversation) {
            ArchiveTransfer.writeProtectedChat(db, sources, conversation, this) { readLargeEvent(db, it) }
        }
        syncDirectory(snapshot.directory)
        syncDirectory(vaultRoot)
        syncDirectory(requireNotNull(vaultRoot.parentFile))
        return snapshot
    }

    fun lockConversation(chat: String, vault: ArchiveVault) {
        val db = writableDatabase
        if (db.isWriteAheadLoggingEnabled) db.disableWriteAheadLogging()
        check(db.rawQuery("PRAGMA journal_mode=DELETE", null).use {
            it.moveToFirst() && it.getString(0).equals("delete", ignoreCase = true)
        })
        db.beginTransaction()
        try {
            check(db.rawQuery("PRAGMA secure_delete=ON", null).use {
                it.moveToFirst() && it.getInt(0) == 1
            })
            val stage = prepareLockedSnapshot(chat, vault)
            // shortcut: the protected reader loads one bounded manifest until it supports paging.
            try {
                ArchiveTransfer.readProtectedManifest(vault, stage, ArchiveTransfer.PROTECTED_READER_MAX_BYTES) { _, _ -> }
            } catch (failure: Exception) {
                discardArchiveTree(stage.directory)
                throw failure
            }
            val destination = File(vaultRoot.canonicalFile, "${stage.generation}.vault")
            check(!destination.exists())
            Os.rename(stage.directory.path, destination.path)
            syncDirectory(vaultRoot)
            val digest = ArchiveVault.encryptedSnapshotDigest(stage.copy(directory = destination))
            db.insertOrThrow("locked_snapshot", null, ContentValues().apply {
                put("id", chat)
                put("generation", stage.generation.toString())
                put("ciphertext_digest", digest)
                put("cleanup_pending", 1)
            })
            check(db.delete("conversation", "id = ?", arrayOf(chat)) == 1)
            db.execSQL("DELETE FROM import_batch WHERE NOT EXISTS (SELECT 1 FROM source_file WHERE batch_id = import_batch.id)")
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
        finishLockedCleanup(db, chat)
    }

    fun isLocked(id: String): Boolean = id in lockedIds(readableDatabase)

    fun lockedCount(): Int = lockedIds(readableDatabase).size

    fun listLockedChats(vault: ArchiveVault): List<Map<String, String>> =
        lockedIds(readableDatabase).map { id ->
            val name = runCatching {
                val snapshot = finishLockedCleanup(writableDatabase, id)
                var title = ""
                ArchiveTransfer.readProtectedManifest(vault, snapshot, ArchiveTransfer.PROTECTED_READER_MAX_BYTES) { type, row ->
                    if (type == "conversation") title = row.getString("name")
                }
                title
            }.getOrDefault("")
            mapOf("id" to id, "name" to name)
        }

    fun resetLockedChats(expectedCount: Int) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            val ids = lockedIds(db)
            check(ids.size == expectedCount)
            for (id in ids) {
                check(UUID.fromString(id).toString() == id)
                check(!db.rawQuery("SELECT 1 FROM conversation WHERE id = ?", arrayOf(id)).use { it.moveToFirst() })
                discardArchiveTree(File(sources.canonicalFile, id))
            }
            if (sources.isDirectory) syncDirectory(sources)
            discardArchiveTree(vaultRoot)
            syncDirectory(requireNotNull(vaultRoot.parentFile))
            check(db.delete("locked_snapshot", null, null) == ids.size)
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    private fun lockedIds(db: SQLiteDatabase): List<String> =
        db.rawQuery("SELECT id FROM locked_snapshot ORDER BY rowid DESC", null).use { cursor ->
            buildList { while (cursor.moveToNext()) add(cursor.getString(0)) }
        }

    fun openLockedChat(chat: String, vault: ArchiveVault): JSONObject {
        val snapshot = finishLockedCleanup(writableDatabase, chat)
        return SQLiteDatabase.create(null).use { memory ->
            memory.setForeignKeyConstraintsEnabled(true)
            memory.execSQL("PRAGMA temp_store=MEMORY")
            check(memory.rawQuery("PRAGMA temp_store", null).use { it.moveToFirst() && it.getInt(0) == 2 })
            createSchema(memory)
            check(ArchiveTransfer.restoreProtectedChat(memory, null, vault, snapshot, ::syncDirectory) == 1)
            readChat(memory, chat)
        }
    }

    fun <T> readLockedAttachment(
        chat: String, attachment: String, vault: ArchiveVault, read: (ByteArray) -> T,
    ): T {
        val id = UUID.fromString(attachment)
        require(id.toString() == attachment)
        val snapshot = finishLockedCleanup(writableDatabase, chat)
        val plaintext = vault.readAttachment(snapshot, id) { it.readBytes() }
        return try {
            read(plaintext)
        } finally {
            plaintext.fill(0)
        }
    }

    fun unlockConversation(chat: String, vault: ArchiveVault) {
        val db = writableDatabase
        val snapshot: ArchiveVault.Snapshot
        try {
            db.beginTransaction()
            try {
                snapshot = finishLockedCleanup(db, chat)
                check(ArchiveTransfer.restoreProtectedChat(db, sources, vault, snapshot, ::syncDirectory) == 1)
                check(db.delete("locked_snapshot", "id = ?", arrayOf(chat)) == 1)
                db.setTransactionSuccessful()
            } finally {
                db.endTransaction()
            }
        } catch (failure: Exception) {
            runCatching { recoverSources(db) }
            throw failure
        }
        runCatching { discardArchiveTree(snapshot.directory); syncDirectory(vaultRoot) }
    }

    private fun finishLockedCleanup(db: SQLiteDatabase, chat: String): ArchiveVault.Snapshot {
        val conversation = UUID.fromString(chat)
        require(conversation.toString() == chat)
        db.beginTransaction()
        try {
            val (generation, expectedDigest, pending) = db.rawQuery(
                "SELECT generation, ciphertext_digest, cleanup_pending FROM locked_snapshot WHERE id = ?",
                arrayOf(chat),
            ).use {
                check(it.moveToFirst())
                Triple(UUID.fromString(it.getString(0)), it.getBlob(1), it.getInt(2) != 0)
            }
            val directory = File(vaultRoot.canonicalFile, "$generation.vault")
            check(directory.canonicalFile == directory && directory.isDirectory)
            val snapshot = ArchiveVault.Snapshot(directory, conversation, generation)
            check(MessageDigest.isEqual(expectedDigest, ArchiveVault.encryptedSnapshotDigest(snapshot)))
            if (pending) {
                val plainRoot = sources.canonicalFile
                discardArchiveTree(File(plainRoot, chat))
                if (plainRoot.isDirectory) syncDirectory(plainRoot)
                db.execSQL("UPDATE locked_snapshot SET cleanup_pending = 0 WHERE id = ?", arrayOf(chat))
            }
            db.setTransactionSuccessful()
            return snapshot
        } finally {
            db.endTransaction()
        }
    }

    private fun discardArchiveTree(file: File) {
        val mode = try {
            Os.lstat(file.path).st_mode
        } catch (error: ErrnoException) {
            if (error.errno == OsConstants.ENOENT) return
            throw error
        }
        if (OsConstants.S_ISDIR(mode)) {
            for (child in requireNotNull(file.listFiles())) discardArchiveTree(child)
        }
        check(file.delete())
    }

    fun restoreLockedSnapshot(vault: ArchiveVault, snapshot: ArchiveVault.Snapshot): Int {
        val db = writableDatabase
        return try {
            ArchiveTransfer.restoreProtectedChat(db, sources, vault, snapshot, ::syncDirectory)
        } catch (failure: Exception) {
            runCatching { recoverSources(db) }
            throw failure
        }
    }

    fun previewBackup(file: File): ArchiveTransfer.Preview =
        ArchiveTransfer.preview(readableDatabase, file)

    fun restoreBackup(file: File, approval: ArchiveTransfer.Preview): Int {
        val db = writableDatabase
        return try {
            ArchiveTransfer.restore(db, sources, file, approval, ::syncDirectory)
        } catch (failure: Exception) {
            runCatching { recoverSources(db) }
            throw failure
        }
    }

    fun saveText(input: String, original: ByteArray, zipDirectory: File): String {
        require(original.isNotEmpty() && original.size <= 2 * 1024 * 1024)
        val draft = JSONObject(input)
        val name = draft.getString("name")
        val filename = draft.getString("file")
        val messages = draft.getJSONArray("messages")
        require(name.isNotBlank() && name.length <= 200)
        require(filename.isNotBlank() && filename.length <= 255 && messages.length() > 0)
        val target = draft.nullableString("target")
        val id = target ?: UUID.randomUUID().toString()
        require(generatedId.matches(id))
        val batch = draft.nullableString("batch") ?: UUID.randomUUID().toString()
        require(generatedId.matches(batch) || batch.matches(Regex("[0-9a-f]{32}")))
        val source = UUID.randomUUID().toString()
        val now = System.currentTimeMillis()
        val db = writableDatabase
        val directory = File(sources, id)
        check(directory.isDirectory || directory.mkdirs())
        syncDirectory(sources.parentFile!!) 
        syncDirectory(sources)
        val relativePath = "$id/$source.txt"
        val staged = File(directory, "$source.pending")
        val finalFile = File(sources, relativePath)
        val mediaStage = File(directory, "$source.media-pending")
        val mediaFinal = File(directory, "$source.media")
        val sha = MessageDigest.getInstance("SHA-256").digest(original)
            .joinToString("") { "%02x".format(it.toInt() and 255) }

        val saved: String
        try {
            val zipName = draft.nullableString("zipStage")
            val attachments = if (zipName == null) {
                WhatsAppZip.AttachmentImport(emptyList(), 0)
            } else {
                check(mediaStage.mkdir())
                val references = (0 until messages.length()).mapNotNullTo(hashSetOf<String>()) {
                    messages.getJSONObject(it).nullableString("media")
                }
                val zip = WhatsAppZip.stageFile(zipDirectory, zipName)
                WhatsAppZip.extractMedia(zip, filename, references, draft.optBoolean("keepUnmatched"), mediaStage)
            }
            val mediaByName = attachments.files.associateBy { it.filename }
            FileOutputStream(staged).use {
                it.write(original)
                it.fd.sync()
            }
            db.beginTransaction()
            try {
                if (target == null) {
                    db.insertOrThrow("conversation", null, ContentValues().apply {
                        put("id", id)
                        put("name", name)
                        put("initials", draft.getString("initials"))
                        put("kind", draft.getString("kind"))
                        put("own_sender", draft.nullableString("ownSender"))
                        put("created_at", now)
                    })
                } else {
                    check(db.rawQuery("SELECT 1 FROM conversation WHERE id = ?", arrayOf(id))
                        .use { it.moveToFirst() })
                    db.execSQL("UPDATE conversation SET appended = 1 WHERE id = ?", arrayOf(id))
                    draft.nullableString("ownSender")?.let {
                        db.execSQL(
                            "UPDATE conversation SET own_sender = ? WHERE id = ? AND own_sender IS NULL",
                            arrayOf(it, id),
                        )
                    }
                }
                val knownNames = hashSetOf<String>()
                val knownLabels = hashSetOf<String>()
                db.rawQuery("SELECT source_label, local_name FROM conversation_member WHERE conversation_id = ?", arrayOf(id))
                    .use { rows ->
                        while (rows.moveToNext()) {
                            knownLabels.add(rows.getString(0))
                            knownNames.add(rows.getString(1).lowercase())
                        }
                    }
                val members = draft.getJSONObject("newMembers")
                for (label in members.keys()) {
                    val localName = members.getString(label)
                    if (!knownNames.add(localName.lowercase())) throw DuplicateMemberName()
                    check(knownLabels.add(label) && localName.isNotBlank() && localName.length <= 200)
                    db.insertOrThrow("conversation_member", null, ContentValues().apply {
                        put("conversation_id", id)
                        put("source_label", label)
                        put("local_name", localName)
                        put("joined_order", knownLabels.size - 1)
                    })
                }
                db.execSQL(
                    "INSERT OR IGNORE INTO import_batch(id, committed_at) VALUES (?, ?)",
                    arrayOf<Any>(batch, now),
                )
                db.insertOrThrow("source_file", null, ContentValues().apply {
                    put("id", source)
                    put("batch_id", batch)
                    put("conversation_id", id)
                    put("original_filename", filename)
                    put("relative_path", relativePath)
                    put("byte_length", original.size)
                    put("sha256", sha)
                })
                for (media in attachments.files) {
                    db.insertOrThrow("source_media", null, ContentValues().apply {
                        put("id", media.id)
                        put("source_file_id", source)
                        put("filename", media.filename)
                        put("mime_type", media.mimeType)
                        put("byte_length", media.size)
                    })
                }
                val firstOrder = db.rawQuery(
                    "SELECT COALESCE(MAX(source_order) + 1, 0) FROM event WHERE conversation_id = ?",
                    arrayOf(id),
                ).use { it.moveToFirst(); it.getInt(0) }
                var lastKnownTime = ""
                for (index in 0 until messages.length()) {
                    val event = messages.getJSONObject(index)
                    val member = event.nullableString("memberKey")
                    check(member == null || member in knownLabels)
                    val rawSender = event.nullableString("sourceSender")
                    if (rawSender != null && member != null) {
                        db.execSQL(
                            "INSERT OR IGNORE INTO person_alias(conversation_id, source_label, member_key) VALUES (?, ?, ?)",
                            arrayOf(id, rawSender, member),
                        )
                    }
                    val localTime = event.nullableString("localDateTime")
                    if (localTime != null) lastKnownTime = localTime
                    val candidate = event.nullableString("mergeEventId")
                    event.remove("mergeEventId")
                    val eventId = if (candidate == null) {
                        val newId = UUID.randomUUID().toString()
                        event.put("id", newId)
                        db.insertOrThrow("event", null, ContentValues().apply {
                            put("id", newId)
                            put("conversation_id", id)
                            put("source_order", firstOrder + index)
                            put("raw_body", event.getString("text"))
                            put("source_timestamp", event.getString("rawTimestamp"))
                            put("known_local_datetime", localTime)
                            put("time_precision", event.getString("timePrecision"))
                            put("kind", if (!event.isNull("call")) "call" else if (event.isNull("sourceSender")) "system" else "message")
                            put("member_key", member)
                            put("order_hint", lastKnownTime)
                            put("payload", event.toString())
                        })
                        newId
                    } else {
                        check(target != null && localTime != null)
                        db.rawQuery(
                            """
                                SELECT 1 FROM event WHERE id = ? AND conversation_id = ?
                                AND raw_body = ? AND COALESCE(member_key, '') = ?
                                AND known_local_datetime = ? AND time_precision = ?
                            """.trimIndent(),
                            arrayOf(candidate, id, event.getString("text"), member ?: "", localTime, event.getString("timePrecision")),
                        ).use { check(it.moveToFirst()) }
                        candidate
                    }
                    db.insertOrThrow("event_source", null, ContentValues().apply {
                        put("event_id", eventId)
                        put("source_file_id", source)
                        put("occurrence_index", index)
                        put("raw_sender_label", rawSender)
                        put("raw_timestamp", event.getString("rawTimestamp"))
                    })
                    event.nullableString("media")?.let(mediaByName::get)?.let { media ->
                        db.insertOrThrow("event_source_media", null, ContentValues().apply {
                            put("source_file_id", source)
                            put("occurrence_index", index)
                            put("media_id", media.id)
                        })
                    }
                }
                Os.rename(staged.path, finalFile.path)
                if (mediaStage.exists()) {
                    if (attachments.files.isEmpty()) {
                        check(mediaStage.delete())
                    } else {
                        syncDirectory(mediaStage)
                        Os.rename(mediaStage.path, mediaFinal.path)
                    }
                }
                syncDirectory(directory)
                saved = readChat(db, id).put("skippedMedia", attachments.skipped).toString()
                db.setTransactionSuccessful()
            } finally {
                db.endTransaction()
            }
        } catch (failure: Exception) {
            try {
                recoverSources(db)
            } catch (_: Exception) {
                // Startup can retry cleanup if storage was unavailable.
            }
            throw failure
        }
        return saved
    }

    fun saveTheme(light: Boolean) {
        writableDatabase.execSQL(
            "INSERT OR REPLACE INTO app_preferences(id, theme_mode) VALUES (1, ?)",
            arrayOf(if (light) "light" else "dark"),
        )
    }

    fun editChat(chatId: String, name: String, initials: String, pinned: Boolean): String {
        require(name.isNotBlank() && name.length <= 200 && initials.length <= 200)
        return editMetadata(chatId) { db ->
            check(db.update("conversation", ContentValues().apply {
                put("name", name)
                put("initials", initials)
                if (pinned) put("pinned_rank", System.currentTimeMillis()) else putNull("pinned_rank")
            }, "id = ?", arrayOf(chatId)) == 1)
        }
    }

    fun savePicture(chatId: String, bytes: ByteArray?): String {
        require(bytes == null || bytes.isNotEmpty() && bytes.size <= 128 * 1024)
        return editMetadata(chatId) { db ->
            check(db.update("conversation", ContentValues().apply {
                if (bytes == null) putNull("picture") else put("picture", bytes)
            }, "id = ?", arrayOf(chatId)) == 1)
        }
    }

    fun renameMember(chatId: String, sourceLabel: String, name: String): String {
        require(name.isNotBlank() && name.length <= 200)
        return editMetadata(chatId) { db ->
            val duplicate = db.rawQuery(
                "SELECT local_name FROM conversation_member WHERE conversation_id = ? AND source_label != ?",
                arrayOf(chatId, sourceLabel),
            ).use { rows ->
                var found = false
                while (rows.moveToNext() && !found) {
                    found = rows.getString(0).equals(name, ignoreCase = true)
                }
                found
            }
            if (duplicate) throw DuplicateMemberName()
            check(db.update("conversation_member", ContentValues().apply {
                put("local_name", name)
            }, "conversation_id = ? AND source_label = ?", arrayOf(chatId, sourceLabel)) == 1)
        }
    }

    fun starEvent(chatId: String, eventId: String, starred: Boolean): String {
        return editMetadata(chatId) { db ->
            check(db.rawQuery(
                "SELECT 1 FROM event WHERE conversation_id = ? AND id = ?",
                arrayOf(chatId, eventId),
            ).use { it.moveToFirst() })
            if (starred) {
                db.execSQL(
                    "INSERT OR IGNORE INTO local_event_mark(event_id, starred_at) VALUES(?, ?)",
                    arrayOf<Any>(eventId, System.currentTimeMillis()),
                )
            } else {
                db.delete("local_event_mark", "event_id = ?", arrayOf(eventId))
            }
        }
    }

    private fun editMetadata(chatId: String, change: (SQLiteDatabase) -> Unit): String {
        val db = writableDatabase
        db.beginTransaction()
        try {
            change(db)
            val updated = readChat(db, chatId).toString()
            db.setTransactionSuccessful()
            return updated
        } finally {
            db.endTransaction()
        }
    }

    class DuplicateMemberName : IllegalArgumentException()

    fun storageSummary(): Map<String, Long> = readableDatabase.rawQuery(
        """
            SELECT (SELECT COUNT(*) FROM conversation), (SELECT COUNT(*) FROM source_file),
                (SELECT COALESCE(SUM(byte_length), 0) FROM source_file),
                (SELECT COUNT(*) FROM source_media),
                (SELECT COALESCE(SUM(byte_length), 0) FROM source_media)
        """.trimIndent(),
        null,
    ).use {
        check(it.moveToFirst())
        mapOf("chats" to it.getLong(0), "imports" to it.getLong(1), "textBytes" to it.getLong(2),
            "attachments" to it.getLong(3), "mediaBytes" to it.getLong(4))
    }

    fun previewDelete(sourceId: String): Map<String, Int> {
        val (unique, retained, attachments) = deletionImpact(readableDatabase, sourceId)
        return mapOf("unique" to unique, "retained" to retained, "attachments" to attachments)
    }

    fun deleteImport(sourceId: String, approvedUnique: Int, approvedRetained: Int, approvedMedia: Int): String? {
        val db = writableDatabase
        val staged: File
        val stagedMedia: File
        val updated: String?
        try {
            db.beginTransaction()
            try {
                val (chat, batch, storedPath) = db.rawQuery(
                    "SELECT conversation_id, batch_id, relative_path FROM source_file WHERE id = ?",
                    arrayOf(sourceId),
                ).use {
                    check(it.moveToFirst())
                    Triple(it.getString(0), it.getString(1), it.getString(2))
                }
                check(deletionImpact(db, sourceId) == Triple(approvedUnique, approvedRetained, approvedMedia))
                check(generatedId.matches(chat) && generatedId.matches(sourceId))
                check(storedPath == "$chat/$sourceId.txt")
                val file = File(sources, storedPath)
                val tombstone = File(file.parentFile, "$sourceId.deleting")
                staged = tombstone
                val media = File(file.parentFile, "$sourceId.media")
                stagedMedia = File(file.parentFile, "$sourceId.media-deleting")
                if (media.isDirectory) {
                    check(!stagedMedia.exists())
                    Os.rename(media.path, stagedMedia.path)
                    syncDirectory(file.parentFile!!)
                }
                if (file.isFile) {
                    check(!tombstone.exists())
                    Os.rename(file.path, tombstone.path)
                    syncDirectory(file.parentFile!!)
                }
                db.execSQL(
                    """
                        DELETE FROM event WHERE id IN (
                            SELECT link.event_id FROM event_source link
                            WHERE link.source_file_id = ? AND NOT EXISTS (
                                SELECT 1 FROM event_source other
                                WHERE other.event_id = link.event_id
                                AND other.source_file_id != link.source_file_id
                            )
                        )
                    """.trimIndent(),
                    arrayOf(sourceId),
                )
                db.delete("source_file", "id = ?", arrayOf(sourceId))
                db.execSQL(
                    """
                        DELETE FROM person_alias WHERE conversation_id = ? AND NOT EXISTS (
                            SELECT 1 FROM event_source link JOIN event ON event.id = link.event_id
                            WHERE event.conversation_id = person_alias.conversation_id
                            AND event.member_key = person_alias.member_key
                            AND link.raw_sender_label = person_alias.source_label
                        )
                    """.trimIndent(),
                    arrayOf(chat),
                )
                db.execSQL(
                    """
                        DELETE FROM conversation_member WHERE conversation_id = ? AND NOT EXISTS (
                            SELECT 1 FROM event
                            WHERE event.conversation_id = conversation_member.conversation_id
                            AND event.member_key = conversation_member.source_label
                        )
                    """.trimIndent(),
                    arrayOf(chat),
                )
                db.execSQL(
                    """
                        UPDATE conversation SET own_sender = NULL WHERE id = ? AND NOT EXISTS (
                            SELECT 1 FROM conversation_member
                            WHERE conversation_id = conversation.id AND source_label = conversation.own_sender
                        )
                    """.trimIndent(),
                    arrayOf(chat),
                )
                db.execSQL(
                    "DELETE FROM import_batch WHERE id = ? AND NOT EXISTS (SELECT 1 FROM source_file WHERE batch_id = ?)",
                    arrayOf(batch, batch),
                )
                val hasFiles = db.rawQuery(
                    "SELECT 1 FROM source_file WHERE conversation_id = ? LIMIT 1",
                    arrayOf(chat),
                ).use { it.moveToFirst() }
                updated = if (hasFiles) {
                    readChat(db, chat).toString()
                } else {
                    db.delete("conversation", "id = ?", arrayOf(chat))
                    null
                }
                db.setTransactionSuccessful()
            } finally {
                db.endTransaction()
            }
        } catch (failure: Exception) {
            try {
                recoverSources(db)
            } catch (_: Exception) {
                // A later open can retry a file rename after storage recovers.
            }
            throw failure
        }
        if (stagedMedia.isDirectory) stagedMedia.deleteRecursively()
        if (staged.exists() && staged.delete()) {
            try {
                syncDirectory(staged.parentFile!!) 
            } catch (_: Exception) {
                // The orphan sweep retries if the deletion is lost on power failure.
            }
        }
        return updated
    }

    private fun deletionImpact(db: SQLiteDatabase, sourceId: String): Triple<Int, Int, Int> {
        check(db.rawQuery("SELECT 1 FROM source_file WHERE id = ?", arrayOf(sourceId)).use {
            it.moveToFirst()
        })
        return db.rawQuery(
            """
                SELECT SUM(CASE WHEN EXISTS (
                    SELECT 1 FROM event_source other WHERE other.event_id = link.event_id
                    AND other.source_file_id != link.source_file_id
                ) THEN 1 ELSE 0 END), COUNT(*),
                (SELECT COUNT(*) FROM source_media WHERE source_file_id = ?)
                FROM event_source link WHERE link.source_file_id = ?
            """.trimIndent(),
            arrayOf(sourceId, sourceId),
        ).use {
            check(it.moveToFirst())
            val shared = it.getInt(0)
            Triple(it.getInt(1) - shared, shared, it.getInt(2))
        }
    }

    private fun readChat(db: SQLiteDatabase, id: String, summary: Boolean = false): JSONObject {
        val chat = db.rawQuery(
            "SELECT name, initials, kind, own_sender, pinned_rank, picture FROM conversation WHERE id = ?",
            arrayOf(id),
        ).use { cursor ->
            check(cursor.moveToFirst())
            JSONObject().put("id", id)
                .put("name", cursor.getString(0))
                .put("initials", cursor.getString(1))
                .put("kind", cursor.getString(2))
                .put("avatar", "archive")
                .put("type", "WhatsApp text export")
                .put("ownSender", cursor.getString(3))
                .put("pinned", !cursor.isNull(4))
                .put("summary", summary)
                .put("picture", if (cursor.isNull(5)) null else Base64.encodeToString(cursor.getBlob(5), Base64.NO_WRAP))
        }
        val locked = chatLockRecord(db, id) != null
        chat.put("locked", locked)
        val members = JSONArray()
        val names = JSONObject()
        db.rawQuery(
            "SELECT source_label, local_name FROM conversation_member WHERE conversation_id = ? ORDER BY joined_order",
            arrayOf(id),
        ).use { cursor ->
            while (cursor.moveToNext()) {
                members.put(cursor.getString(1))
                names.put(cursor.getString(0), cursor.getString(1))
            }
        }
        val aliases = JSONObject()
        db.rawQuery(
            "SELECT source_label, MIN(member_key) FROM person_alias WHERE conversation_id = ? GROUP BY source_label HAVING COUNT(*) = 1",
            arrayOf(id),
        ).use { cursor ->
            while (cursor.moveToNext()) aliases.put(cursor.getString(0), cursor.getString(1))
        }
        chat.put("members", members).put("memberNames", names).put("sourceAliases", aliases)
        val imports = JSONArray()
        db.rawQuery(
            "SELECT id, original_filename FROM source_file WHERE conversation_id = ? ORDER BY rowid",
            arrayOf(id),
        ).use { cursor ->
            while (cursor.moveToNext()) {
                imports.put(JSONObject().put("id", cursor.getString(0)).put("name", cursor.getString(1)))
            }
        }
        val mediaByEvent = hashMapOf<String, JSONArray>()
        val unmatchedMedia = JSONArray()
        if (!summary) db.rawQuery(
            """
                SELECT media.id, media.filename, media.mime_type, link.event_id
                FROM source_media media
                JOIN source_file ON source_file.id = media.source_file_id
                LEFT JOIN event_source_media relation ON relation.source_file_id = media.source_file_id
                    AND relation.media_id = media.id
                LEFT JOIN event_source link ON link.source_file_id = relation.source_file_id
                    AND link.occurrence_index = relation.occurrence_index
                WHERE source_file.conversation_id = ?
                ORDER BY media.rowid
            """.trimIndent(),
            arrayOf(id),
        ).use { cursor ->
            while (cursor.moveToNext()) {
                val item = JSONObject().put("id", cursor.getString(0))
                    .put("name", cursor.getString(1)).put("mimeType", cursor.getString(2))
                val eventId = cursor.getString(3)
                if (eventId == null) unmatchedMedia.put(item)
                else mediaByEvent.getOrPut(eventId) { JSONArray() }.put(item)
            }
        }
        val events = JSONArray()
        val eventFilter = when {
            summary && locked -> "AND 0"
            summary -> "AND event.kind = 'call'"
            else -> ""
        }
        db.rawQuery(
            """
                SELECT event.id, CASE WHEN length(CAST(payload AS BLOB)) <= 262144 THEN payload END,
                    local_event_mark.starred_at
                FROM event LEFT JOIN local_event_mark ON local_event_mark.event_id = event.id
                WHERE conversation_id = ? $eventFilter
                ORDER BY CASE WHEN (SELECT appended FROM conversation WHERE id = event.conversation_id) = 1
                    THEN order_hint ELSE '' END, source_order, event.rowid
            """.trimIndent(),
            arrayOf(id),
        ).use { cursor ->
            while (cursor.moveToNext()) {
                val payload = if (cursor.isNull(1)) readLargeEvent(db, cursor.getString(0))
                    else cursor.getString(1)
                val event = JSONObject(payload).put("starred", !cursor.isNull(2))
                val attached = mediaByEvent[cursor.getString(0)]
                if (attached != null) {
                    event.put("attachments", attached)
                } else if (!summary) {
                    val reference = event.nullableString("media")
                    if (reference != null && WhatsAppZip.mediaType(reference) == null) {
                        event.put("attachmentFormatUnsupported", true)
                    }
                }
                if (event.optString("side") != "out" && !event.isNull("sourceSender")) {
                    val label = event.nullableString("memberKey") ?: event.getString("sourceSender")
                    event.put("sender", names.optString(label, label))
                }
                events.put(event)
            }
        }
        val adjacent = JSONArray()
        if (!summary) db.rawQuery(
            """
                SELECT DISTINCT preceding.event_id, following.event_id
                FROM event_source preceding
                JOIN event_source following ON following.source_file_id = preceding.source_file_id
                    AND following.occurrence_index = preceding.occurrence_index + 1
                JOIN source_file ON source_file.id = preceding.source_file_id
                WHERE source_file.conversation_id = ?
            """.trimIndent(),
            arrayOf(id),
        ).use { cursor ->
            while (cursor.moveToNext()) adjacent.put(
                JSONArray().put(cursor.getString(0)).put(cursor.getString(1))
            )
        }
        return chat.put("unmatchedMedia", unmatchedMedia)
            .put("adjacentSourcePairs", adjacent)
            .put("file", imports.optJSONObject(0)?.optString("name") ?: "")
            .put("imports", imports)
            .put("messages", events)
    }

    private fun readLargeEvent(db: SQLiteDatabase, id: String): String {
        val buffer = ByteArrayOutputStream()
        var offset = 1
        while (true) {
            val bytes = db.rawQuery(
                "SELECT substr(CAST(payload AS BLOB), ?, 262144) FROM event WHERE id = ?",
                arrayOf(offset.toString(), id),
            ).use {
                check(it.moveToFirst())
                it.getBlob(0)
            }
            if (bytes.isEmpty()) return buffer.toString(Charsets.UTF_8.name())
            buffer.write(bytes)
            offset += bytes.size
        }
    }

    private fun recoverSources(db: SQLiteDatabase) {
        db.beginTransaction()
        try {
            if (!sources.isDirectory) return
            val owned = hashSetOf<String>()
            db.rawQuery("SELECT relative_path FROM source_file", null).use { cursor ->
                while (cursor.moveToNext()) owned.add(cursor.getString(0))
            }
            val pendingLocked = db.rawQuery("SELECT id FROM locked_snapshot WHERE cleanup_pending = 1", null).use { cursor ->
                buildSet { while (cursor.moveToNext()) add(cursor.getString(0)) }
            }
            sources.listFiles()?.forEach { directory ->
                if (!directory.isDirectory || !generatedId.matches(directory.name) || directory.name in pendingLocked) return@forEach
                directory.listFiles()?.forEach fileLoop@{ file ->
                    if (!generatedId.matches(file.nameWithoutExtension)) return@fileLoop
                    val path = "${directory.name}/${file.nameWithoutExtension}.txt"
                    if (file.isDirectory) {
                        when {
                            file.extension == "media-deleting" && path in owned -> {
                                val restored = File(directory, "${file.nameWithoutExtension}.media")
                                if (!restored.exists()) {
                                    Os.rename(file.path, restored.path)
                                    syncDirectory(directory)
                                }
                            }
                            file.extension == "media-pending" ||
                                file.extension in setOf("media", "media-deleting") && path !in owned ->
                                file.deleteRecursively()
                        }
                        return@fileLoop
                    }
                    if (!file.isFile) return@fileLoop
                    when {
                        file.extension == "deleting" && path in owned -> {
                            val restored = File(sources, path)
                            if (!restored.exists()) {
                                Os.rename(file.path, restored.path)
                                syncDirectory(directory)
                            }
                        }
                        file.extension == "pending" ||
                            (file.extension == "txt" || file.extension == "deleting") && path !in owned -> file.delete()
                    }
                }
                if (directory.list()?.isEmpty() == true) directory.delete()
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    private fun syncDirectory(directory: File) {
        val fd = Os.open(directory.path, OsConstants.O_RDONLY, 0)
        try {
            Os.fsync(fd)
        } finally {
            Os.close(fd)
        }
    }

    private fun JSONObject.nullableString(key: String) = if (isNull(key)) null else getString(key)
}
