package com.example.chat_vault

import android.content.ContentValues
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.util.Base64
import org.json.JSONObject
import java.io.BufferedReader
import java.io.File
import java.io.FileOutputStream
import java.io.FilterInputStream
import java.io.InputStreamReader
import java.io.InputStream
import java.io.OutputStream
import java.io.OutputStreamWriter
import java.io.Writer
import java.nio.charset.CodingErrorAction
import java.security.MessageDigest
import java.util.UUID
import java.util.zip.CRC32
import java.util.zip.CheckedInputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream

private typealias CopyArchiveMedia = (String, Long, OutputStream) -> Unit
private typealias ReadArchiveRows = ((String, JSONObject, CopyArchiveMedia?) -> Unit) -> Boolean

internal object ArchiveTransfer {
    const val MAX_BYTES = 256L * 1024 * 1024
    const val PROTECTED_READER_MAX_BYTES = 16L * 1024 * 1024
    private const val MAX_LINE = 5 * 1024 * 1024
    private const val MAX_ROWS = 500_000
    private const val FORMAT = "ChatVault"
    private const val VERSION = 1
    private const val MANIFEST = "chatvault.txt"
    private val uuid = Regex("[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}")
    private val batchId = Regex("[0-9a-f]{32}")
    private val hexDigest = Regex("[a-f0-9]{64}")

    private data class Table(val name: String, val columns: String, val owner: String) {
        val fields = columns.split(',')
    }

    private val tables = listOf(
        Table("conversation", "id,name,initials,kind,own_sender,created_at,pinned_rank,appended,picture", "id"),
        Table("conversation_member", "conversation_id,source_label,local_name,joined_order", "conversation_id"),
        Table("person_alias", "conversation_id,source_label,member_key", "conversation_id"),
        Table("import_batch", "id,committed_at", "id IN (SELECT batch_id FROM source_file WHERE conversation_id = ?)"),
        Table("source_file", "id,batch_id,conversation_id,original_filename,byte_length,sha256", "conversation_id"),
        Table("event", "id,conversation_id,source_order,source_timestamp,known_local_datetime,time_precision,kind,member_key,order_hint", "conversation_id"),
        Table("event_source", "event_id,source_file_id,occurrence_index,raw_sender_label,raw_timestamp",
            "source_file_id IN (SELECT id FROM source_file WHERE conversation_id = ?)"),
        Table("local_event_mark", "event_id,starred_at", "event_id IN (SELECT id FROM event WHERE conversation_id = ?)"),
        Table("source_media", "id,source_file_id,filename,mime_type,byte_length",
            "source_file_id IN (SELECT id FROM source_file WHERE conversation_id = ?)"),
        Table("event_source_media", "source_file_id,occurrence_index,media_id",
            "source_file_id IN (SELECT id FROM source_file WHERE conversation_id = ?)"),
    ).associateBy(Table::name)
    private val groupLinks = Table(
        "confirmed_group_member", "personal_chat,personal_member,group_chat,group_member", "personal_chat",
    )
    private val mediaTables = setOf("source_media", "event_source_media")

    private fun line(output: Writer, row: JSONObject) {
        val encoded = row.toString()
        check(encoded.length <= MAX_LINE)
        output.write(encoded)
        output.write("\n")
    }

    fun export(
        db: SQLiteDatabase, sources: File, selected: String?, includeMedia: Boolean,
        destination: File, eventPayload: (String) -> String,
    ) {
        val chats = db.rawQuery(
            if (selected == null) "SELECT id FROM conversation WHERE id NOT IN (SELECT conversation_id FROM conversation_lock) ORDER BY created_at, id"
            else "SELECT id FROM conversation WHERE id = ?",
            selected?.let { arrayOf(it) },
        ).use { cursor -> buildList { while (cursor.moveToNext()) add(cursor.getString(0)) } }
        check(chats.isNotEmpty())
        val mediaFiles = arrayListOf<Pair<UUID, File>>()
        fun manifest(writer: Writer) {
            val links = if (selected == null) groupLinks.copy(
                owner = "personal_chat = ? AND group_chat NOT IN (SELECT conversation_id FROM conversation_lock)",
            ) else null
            writeManifest(db, sources, chats, includeMedia, links, writer, eventPayload, mediaFiles)
        }
        if (!includeMedia) {
            destination.bufferedWriter().use { manifest(it) }
        } else {
            ZipOutputStream(destination.outputStream().buffered()).use { zip ->
                // Store ZIP entries directly to keep decompression bounds predictable on restore.
                zip.setLevel(0)
                zip.putNextEntry(ZipEntry(MANIFEST))
                manifest(OutputStreamWriter(zip, Charsets.UTF_8).buffered())
                zip.closeEntry()
                for ((id, file) in mediaFiles) {
                    zip.putNextEntry(ZipEntry("media/$id"))
                    file.inputStream().use { it.copyTo(zip) }
                    zip.closeEntry()
                }
            }
        }
        check(destination.length() <= MAX_BYTES)
    }

    fun writeProtectedChat(
        db: SQLiteDatabase, sources: File, chat: UUID,
        output: ArchiveVault.SnapshotWriter, eventPayload: (String) -> String,
    ) {
        val mediaFiles = arrayListOf<Pair<UUID, File>>()
        val related = groupLinks.copy(owner = "personal_chat = ?1 OR group_chat = ?1")
        output.manifest { stream ->
            writeManifest(
                db, sources, listOf(chat.toString()), true, related,
                stream.writer(Charsets.UTF_8).buffered(), eventPayload, mediaFiles,
            )
        }
        for ((id, file) in mediaFiles) output.attachment(id, file)
    }

    private fun writeManifest(
        db: SQLiteDatabase, sources: File, chats: List<String>, includeMedia: Boolean,
        groupLinkScope: Table?, writer: Writer, eventPayload: (String) -> String,
        mediaFiles: MutableList<Pair<UUID, File>>,
    ) {
        line(writer, JSONObject().put("format", FORMAT).put("version", VERSION).put("media", includeMedia))
        var rows = 0
        for (chat in chats) {
            require(uuid.matches(chat))
            for (table in tables.values) {
                if (!includeMedia && table.name in mediaTables) continue
                query(db, table, chat) { row ->
                    val id = row.optString("id")
                    when (table.name) {
                        "conversation" -> if (!includeMedia) row.put("picture", JSONObject.NULL)
                        "source_file" -> {
                            require(uuid.matches(id))
                            val original = File(sources, "$chat/$id.txt")
                            check(original.length() == row.getLong("byte_length") && original.length() in 1..2_097_152L)
                            val bytes = original.readBytes()
                            check(digest(bytes) == row.getString("sha256"))
                            row.put("original", Base64.encodeToString(bytes, Base64.NO_WRAP))
                        }
                        "event" -> row.put("payload", JSONObject(eventPayload(id)))
                        "source_media" -> {
                            val source = row.getString("source_file_id")
                            require(uuid.matches(id) && uuid.matches(source))
                            val file = File(sources, "$chat/$source.media/$id")
                            check(file.isFile && file.length() == row.getLong("byte_length"))
                            mediaFiles.add(UUID.fromString(id) to file)
                        }
                    }
                    check(++rows <= MAX_ROWS)
                    line(writer, row)
                }
            }
        }
        if (groupLinkScope != null) for (chat in chats) {
            query(db, groupLinkScope, chat) { row ->
                check(++rows <= MAX_ROWS)
                line(writer, row)
            }
        }
        line(writer, JSONObject().put("type", "end").put("rows", rows))
        writer.flush()
    }

    private inline fun query(db: SQLiteDatabase, table: Table, chat: String, onRow: (JSONObject) -> Unit) {
        val owner = if ("?" in table.owner) table.owner else table.owner + " = ?"
        db.rawQuery("SELECT ${table.columns} FROM ${table.name} WHERE $owner ORDER BY rowid", arrayOf(chat)).use { cursor ->
            while (cursor.moveToNext()) {
                val row = JSONObject().put("type", table.name)
                for ((index, field) in table.fields.withIndex()) {
                    val value = when (cursor.getType(index)) {
                        Cursor.FIELD_TYPE_INTEGER -> cursor.getLong(index)
                        Cursor.FIELD_TYPE_BLOB -> Base64.encodeToString(cursor.getBlob(index), Base64.NO_WRAP)
                        Cursor.FIELD_TYPE_STRING -> cursor.getString(index)
                        else -> JSONObject.NULL
                    }
                    row.put(field, value)
                }
                onRow(row)
            }
        }
    }

    data class Preview(val chats: Int, val conflicts: Int, val media: Boolean) {
        fun result() = mapOf("chats" to chats, "conflicts" to conflicts, "media" to media)
    }

    fun preview(db: SQLiteDatabase, file: File): Preview {
        val ids = hashSetOf<String>()
        var conflicts = 0
        val media = read(file) { type, row, _ ->
            if (type == "conversation") {
                val id = row.id("id")
                require(ids.add(id))
                if (hasChat(db, id)) conflicts++
            }
        }
        require(ids.isNotEmpty())
        return Preview(ids.size, conflicts, media)
    }

    private fun hasChat(db: SQLiteDatabase, id: String, includeLocked: Boolean = true): Boolean =
        db.rawQuery(
            if (includeLocked) "SELECT 1 FROM conversation WHERE id = ?1 UNION ALL SELECT 1 FROM locked_snapshot WHERE id = ?1"
            else "SELECT 1 FROM conversation WHERE id = ?1",
            arrayOf(id),
        ).use { it.moveToFirst() }

    fun restore(
        db: SQLiteDatabase, sources: File, file: File, expected: Preview,
        syncDirectory: (File) -> Unit,
    ): Int = restoreRows(db, sources, expected, trustedSnapshot = false, syncDirectory) { onRow ->
        read(file) { type, row, zip ->
            val copyMedia: CopyArchiveMedia? = zip?.let { archive ->
                { id, size, output ->
                    val entry = requireNotNull(archive.getEntry("media/$id"))
                    require(size == entry.size)
                    val crc = CRC32()
                    archive.getInputStream(entry).use {
                        require(copyBounded(it, output, size, crc) == size && crc.value == entry.crc)
                    }
                }
            }
            onRow(type, row, copyMedia)
        }
    }

    fun restoreProtectedChat(
        db: SQLiteDatabase, sources: File?, vault: ArchiveVault, snapshot: ArchiveVault.Snapshot,
        syncDirectory: (File) -> Unit,
    ): Int {
        require((sources == null) == (db.path == ":memory:"))
        // shortcut: materializes one manifest, add bounded paging before enabling the reader UI.
        val maxBytes = if (sources == null) PROTECTED_READER_MAX_BYTES else MAX_BYTES
        return restoreRows(db, sources, Preview(1, 0, true), trustedSnapshot = true, syncDirectory) { onRow ->
            val copyMedia: CopyArchiveMedia = { id, size, output ->
                vault.readAttachment(snapshot, UUID.fromString(id)) { input ->
                    require(copyBounded(input, output, size) == size)
                }
            }
            readProtectedManifest(vault, snapshot, maxBytes) { type, row ->
                onRow(type, row, copyMedia)
            }
            true
        }
    }

    private fun restoreRows(
        db: SQLiteDatabase, sources: File?, expected: Preview, trustedSnapshot: Boolean,
        syncDirectory: (File) -> Unit, readRows: ReadArchiveRows,
    ): Int {
        val imported = hashSetOf<String>()
        val seen = hashSetOf<String>()
        val readyDirectories = hashSetOf<File>()
        var conflicts = 0
        var current: String? = null
        var events = hashSetOf<String>()
        var sourceFiles = hashSetOf<String>()
        var mediaFiles = hashSetOf<String>()
        var inGroupLinks = false
        db.beginTransaction()
        try {
            val hasMedia = readRows { type, row, copyMedia ->
                if (type == groupLinks.name) {
                    inGroupLinks = true
                    val personal = row.id("personal_chat")
                    val group = row.id("group_chat")
                    val bothImported = personal in imported && group in imported
                    val verifiedExistingMembers = trustedSnapshot && db.rawQuery(
                        """
                            SELECT 1 FROM conversation_member personal
                            JOIN conversation_member member ON member.conversation_id = ?
                            WHERE personal.conversation_id = ? AND personal.source_label = ?
                                AND member.source_label = ?
                        """.trimIndent(),
                        arrayOf(group, personal, row.getString("personal_member"), row.getString("group_member")),
                    ).use { it.moveToFirst() }
                    if (bothImported || verifiedExistingMembers) {
                        val values = values(row, groupLinks, copyMedia != null)
                        if (trustedSnapshot) {
                            db.insertWithOnConflict(type, null, values, SQLiteDatabase.CONFLICT_IGNORE)
                        } else {
                            db.insertOrThrow(type, null, values)
                        }
                    }
                    return@readRows
                }
                check(!inGroupLinks)
                val table = requireNotNull(tables[type])
                if (type == "conversation") {
                    val id = row.id("id")
                    require(seen.add(id))
                    current = id
                    events = hashSetOf()
                    sourceFiles = hashSetOf()
                    mediaFiles = hashSetOf()
                    if (hasChat(db, id, includeLocked = !trustedSnapshot)) conflicts++ else imported.add(id)
                }
                val chat = requireNotNull(current)
                if (chat !in imported) return@readRows
                val content = values(row, table, copyMedia != null)
                when (type) {
                    "conversation" -> {
                        require(row.getString("kind") in setOf("personal", "group"))
                        require(row.getString("name").let { it.isNotBlank() && it.length <= 200 })
                    }
                    "conversation_member", "person_alias" -> require(row.id("conversation_id") == chat)
                    "import_batch" -> {
                        val id = row.getString("id")
                        require(uuid.matches(id) || batchId.matches(id))
                        db.insertWithOnConflict(type, null, content, SQLiteDatabase.CONFLICT_IGNORE)
                        db.rawQuery("SELECT committed_at FROM import_batch WHERE id = ?", arrayOf(id)).use {
                            check(it.moveToFirst() && it.getLong(0) == row.getLong("committed_at"))
                        }
                        return@readRows
                    }
                    "source_file" -> {
                        val id = row.id("id")
                        require(row.id("conversation_id") == chat && sourceFiles.add(id))
                        val sha = row.getString("sha256")
                        val size = row.getLong("byte_length")
                        require(hexDigest.matches(sha) && size in 1..2_097_152L)
                        val filename = row.getString("original_filename")
                        require(filename.isNotBlank() && filename.length <= 255)
                        if (sources != null) {
                            val directory = File(sources, chat)
                            if (readyDirectories.add(directory)) {
                                check(directory.isDirectory || directory.mkdirs())
                                syncDirectory(sources.parentFile!!)
                                syncDirectory(sources)
                            }
                            val original = Base64.decode(row.getString("original"), Base64.DEFAULT)
                            try {
                                require(original.size.toLong() == size && digest(original) == sha)
                                val output = File(directory, "$id.txt")
                                check(output.createNewFile())
                                FileOutputStream(output).use { it.write(original); it.fd.sync() }
                            } finally {
                                original.fill(0)
                            }
                        }
                        content.put("relative_path", "$chat/$id.txt")
                    }
                    "event" -> {
                        val id = row.id("id")
                        require(row.id("conversation_id") == chat && events.add(id))
                        val payload = row.getJSONObject("payload")
                        require(payload.getString("id") == id && payload.getString("rawTimestamp") == row.getString("source_timestamp"))
                        require(row.getString("kind") in setOf("message", "system", "call"))
                        require(row.getString("time_precision") in setOf("unknown", "date", "minute", "second"))
                        require(payload.getString("side") in setOf("out", "in"))
                        val normalized = JSONObject().put("id", id)
                        for (field in eventFields) {
                            if (!payload.isNull(field)) {
                                val value = payload.get(field)
                                require(value is String)
                                normalized.put(field, value)
                            }
                        }
                        if (!payload.isNull("possibleDuplicate")) {
                            val possibleDuplicate = payload.get("possibleDuplicate")
                            require(possibleDuplicate is Boolean)
                            normalized.put("possibleDuplicate", possibleDuplicate)
                        }
                        content.put("raw_body", normalized.getString("text"))
                        content.put("payload", normalized.toString())
                    }
                    "event_source" -> {
                        require(row.id("event_id") in events && row.id("source_file_id") in sourceFiles)
                    }
                    "local_event_mark" -> require(row.id("event_id") in events)
                    "source_media" -> {
                        val id = row.id("id")
                        val source = row.id("source_file_id")
                        require(copyMedia != null && source in sourceFiles && mediaFiles.add(id))
                        val size = row.getLong("byte_length")
                        require(size in 1..25_165_824L)
                        val mime = row.getString("mime_type")
                        require(WhatsAppZip.mediaType(row.getString("filename")) == mime)
                        if (sources != null) {
                            val directory = File(sources, "$chat/$source.media")
                            check(directory.isDirectory || directory.mkdir())
                            val output = File(directory, id)
                            check(output.createNewFile())
                            FileOutputStream(output).use { destination ->
                                copyMedia(id, size, destination)
                                destination.fd.sync()
                            }
                            syncDirectory(directory)
                        }
                    }
                    "event_source_media" -> {
                        require(copyMedia != null && row.id("source_file_id") in sourceFiles && row.id("media_id") in mediaFiles)
                    }
                }
                db.insertOrThrow(type, null, content)
            }
            check(expected == Preview(seen.size, conflicts, hasMedia))
            for (chat in imported) {
                check(db.rawQuery("SELECT 1 FROM source_file WHERE conversation_id = ?", arrayOf(chat))
                    .use { it.moveToFirst() })
                check(db.rawQuery(
                    """
                        SELECT 1 FROM event WHERE conversation_id = ? AND NOT EXISTS
                        (SELECT 1 FROM event_source WHERE event_source.event_id = event.id)
                    """.trimIndent(),
                    arrayOf(chat),
                ).use { !it.moveToFirst() })
            }
            for (directory in readyDirectories) syncDirectory(directory)
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
        return imported.size
    }

    private fun values(row: JSONObject, table: Table, media: Boolean): ContentValues =
        ContentValues().apply {
            for (field in table.fields) {
                require(row.has(field))
                when (val value = row.get(field)) {
                    JSONObject.NULL -> putNull(field)
                    is Int -> put(field, value)
                    is Long -> put(field, value)
                    is String -> if (field == "picture") {
                        require(media && value.length <= 174_764)
                        put(field, Base64.decode(value, Base64.DEFAULT).also { require(it.size <= 131_072) })
                    } else put(field, value)
                    else -> error("Invalid backup value")
                }
            }
        }

    private val eventFields = listOf(
        "side", "sender", "sourceSender", "memberKey", "text", "media", "sourceDate", "rawTimestamp",
        "localDateTime", "timePrecision", "call", "detail", "callSortKey", "time",
    )

    private class SizedInput(input: InputStream, private val limit: Long) : FilterInputStream(input) {
        var count = 0L
            private set

        override fun read(): Int = super.read().also {
            if (it != -1) require(++count <= limit)
        }

        override fun read(buffer: ByteArray, offset: Int, length: Int): Int =
            super.read(buffer, offset, length).also {
                if (it > 0) {
                    count += it
                    require(count <= limit)
                }
            }
    }

    fun read(file: File, onRow: (String, JSONObject, ZipFile?) -> Unit): Boolean {
        require(file.length() in 1..MAX_BYTES)
        val zipped = file.inputStream().use { it.read() == 0x50 && it.read() == 0x4b }
        // The portable ZIP validates entry bounds and CRC before restore commits.
        if (zipped) ZipFile(file).use { zip ->
            val names = hashSetOf<String>()
            var expanded = 0L
            var count = 0
            for (entry in zip.entries()) {
                require(!entry.isDirectory && ++count <= 10_000 && names.add(entry.name))
                require(entry.name == MANIFEST || entry.name.startsWith("media/") &&
                    uuid.matches(entry.name.removePrefix("media/")))
                require(entry.size in 1..(MAX_BYTES - expanded))
                expanded += entry.size
            }
            val entry = requireNotNull(zip.getEntry(MANIFEST))
            val crc = CRC32()
            val stream = SizedInput(CheckedInputStream(zip.getInputStream(entry), crc), entry.size)
            stream.use { input -> readRecords(input, true) { type, row -> onRow(type, row, zip) } }
            require(stream.count == entry.size && crc.value == entry.crc)
        } else file.inputStream().use { input -> readRecords(input, false) { type, row -> onRow(type, row, null) } }
        return zipped
    }

    fun readProtectedManifest(
        vault: ArchiveVault, snapshot: ArchiveVault.Snapshot, maxBytes: Long = MAX_BYTES,
        onRow: (String, JSONObject) -> Unit,
    ) {
        var sawConversation = false
        vault.readManifest(snapshot, maxBytes) { input ->
            readRecords(input, true) { type, row ->
                if (type == "conversation") {
                    require(!sawConversation && row.id("id") == snapshot.conversation.toString())
                    sawConversation = true
                }
                require(sawConversation)
                onRow(type, row)
            }
        }
        require(sawConversation)
    }

    private fun readRecords(input: InputStream, hasMedia: Boolean, onRow: (String, JSONObject) -> Unit) = InputStreamReader(
        input,
        Charsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.REPORT)
            .onUnmappableCharacter(CodingErrorAction.REPORT),
    ).buffered().use { stream ->
        val header = JSONObject(requireNotNull(boundedLine(stream)))
        require(header.getString("format") == FORMAT && header.getInt("version") == VERSION)
        require(header.getBoolean("media") == hasMedia)
        var count = 0
        while (true) {
            val row = JSONObject(requireNotNull(boundedLine(stream)))
            val type = row.getString("type")
            if (type == "end") {
                require(count == row.getInt("rows") && boundedLine(stream) == null)
                break
            }
            require(++count <= MAX_ROWS && (type in tables || type == groupLinks.name))
            require(hasMedia || type !in mediaTables)
            onRow(type, row)
        }
    }

    private fun boundedLine(reader: BufferedReader): String? {
        val buffer = StringBuilder()
        while (true) {
            val char = reader.read()
            if (char == -1) return buffer.toString().ifEmpty { null }
            if (char == 10) return buffer.toString()
            require(buffer.length < MAX_LINE)
            buffer.append(char.toChar())
        }
    }

    fun copyBounded(
        input: InputStream, output: java.io.OutputStream, limit: Long,
        checksum: java.util.zip.CRC32? = null,
    ): Long {
        val buffer = ByteArray(8192)
        var total = 0L
        while (true) {
            val size = input.read(buffer)
            if (size == -1) return total
            total += size
            require(total <= limit)
            checksum?.update(buffer, 0, size)
            output.write(buffer, 0, size)
        }
    }

    private fun JSONObject.id(key: String): String = getString(key).also { require(uuid.matches(it)) }

    private fun digest(bytes: ByteArray): String = MessageDigest.getInstance("SHA-256")
        .digest(bytes).joinToString("") { "%02x".format(it.toInt() and 255) }
}
