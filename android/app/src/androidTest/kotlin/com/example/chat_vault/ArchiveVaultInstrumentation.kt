package com.example.chat_vault

import android.app.Activity
import android.app.Instrumentation
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.database.DatabaseErrorHandler
import android.database.sqlite.SQLiteDatabase
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.Base64
import android.view.accessibility.AccessibilityNodeInfo
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.RandomAccessFile
import java.util.UUID
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

class ArchiveVaultInstrumentation : Instrumentation() {
    private var checkSearch = false

    override fun onCreate(arguments: Bundle?) {
        super.onCreate(arguments)
        checkSearch = arguments?.getString("check") == "search"
        start()
    }

    override fun onStart() {
        val result = runCatching {
            if (checkSearch) {
                verifySearchHint()
                "Search field exposes its Android hint."
            } else {
                verifyArchiveRoundTrip()
                "Protected archive round trip and rollback passed."
            }
        }
        val report = Bundle().apply {
            putString("stream", result.fold({ "$it\n" }, { it.stackTraceToString() }))
        }
        finish(if (result.isSuccess) Activity.RESULT_OK else Activity.RESULT_CANCELED, report)
    }

    private fun verifySearchHint() {
        check(Build.VERSION.SDK_INT >= 28)
        val activity = startActivitySync(
            Intent(targetContext, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
        try {
            repeat(100) {
                if (uiAutomation.rootInActiveWindow?.hasSearchHint() == true) return
                SystemClock.sleep(250)
            }
            error("Search hint missing from the Android accessibility node")
        } finally {
            runOnMainSync(activity::finish)
        }
    }

    private fun AccessibilityNodeInfo.hasSearchHint(): Boolean {
        if (isEditable && hintText?.toString() == "Search chat names") return true
        return (0 until childCount).any { getChild(it)?.hasSearchHint() == true }
    }

    private fun verifyArchiveRoundTrip() {
        val root = File(targetContext.cacheDir, "archive-vault-check-" + UUID.randomUUID()).apply {
            check(mkdir())
        }
        val password = "synthetic archive test credential".toByteArray()
        try {
            val zipCache = File(root, "zip").apply { check(mkdir()) }
            val raw = "[11/28/26, 1:28:09 PM] Alex: photo.png (file attached)\n".toByteArray()
            val png = Base64.decode(
                "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jR1sAAAAASUVORK5CYII=",
                Base64.DEFAULT,
            )
            val zip = File(root, "synthetic.zip")
            ZipOutputStream(zip.outputStream()).use { output ->
                for ((name, bytes) in listOf("export.txt" to raw, "photo.png" to png)) {
                    output.putNextEntry(ZipEntry(name))
                    output.write(bytes)
                    output.closeEntry()
                }
            }
            val candidate = zip.inputStream().use { input ->
                val parsed = WhatsAppZip.read(input, zipCache, keepMedia = true)
                (parsed.getValue("texts") as List<*>).single() as Map<*, *>
            }
            val draft = JSONObject().put("name", "Synthetic chat").put("initials", "S")
                .put("file", "export.txt").put("kind", "personal").put("ownSender", "Alex")
                .put("newMembers", JSONObject().put("Alex", "Alex"))
                .put("zipStage", candidate["zipStage"])
                .put("messages", JSONArray().put(
                    JSONObject().put("side", "out").put("sourceSender", "Alex").put("memberKey", "Alex")
                        .put("text", "photo.png (file attached)").put("media", "photo.png")
                        .put("rawTimestamp", "11/28/26, 1:28:09 PM").put("timePrecision", "second")
                        .put("possibleDuplicate", true)
                ))

            val original = isolatedArchive(File(root, "original"))
            val restored = isolatedArchive(File(root, "restored"))
            val interrupted = isolatedArchive(File(root, "interrupted"))
            var clock = System.currentTimeMillis()
            val credentials = ArchiveVaultCredentials(original) { clock }
            check(!credentials.isEnrolled())
            val initial: JSONObject
            val protected: ArchiveVault.Snapshot
            ArchiveDatabase(original).use { archive ->
                check(File(archive.writableDatabase.path).canonicalFile == original.getDatabasePath("chatvault.db").canonicalFile)
                initial = JSONObject(archive.saveText(draft.toString(), raw, zipCache))
                val id = initial.getString("id")
                val event = initial.getJSONArray("messages").getJSONObject(0)
                archive.starEvent(id, event.getString("id"), true)
                credentials.enroll(password).use { vault -> protected = archive.prepareLockedSnapshot(id, vault) }
                // Recreate the previous schema against an actual populated archive.
                archive.writableDatabase.execSQL("DROP TABLE conversation_lock")
                archive.writableDatabase.execSQL("DROP TABLE locked_snapshot")
                archive.writableDatabase.version = 3
            }
            check(runCatching { credentials.enroll(password).close() }.exceptionOrNull() is IllegalStateException)
            val wrongPassword = "incorrect synthetic password".toByteArray()
            try {
                repeat(5) {
                    val attempt = ArchiveVaultCredentials(original) { clock }
                    check(runCatching { attempt.unlock(wrongPassword).close() }
                        .exceptionOrNull() is java.security.GeneralSecurityException)
                }
                val delay = runCatching { credentials.unlock(password).close() }.exceptionOrNull()
                check(delay is ArchiveVaultCredentials.RetryLater && delay.milliseconds == 1000L)
                clock += 1000L
            } finally {
                wrongPassword.fill(0)
            }
            val id = initial.getString("id")
            val originalEvent = initial.getJSONArray("messages").getJSONObject(0)
            val attachmentId = originalEvent.getJSONArray("attachments").getJSONObject(0).getString("id")
            val stableSource = initial.getJSONArray("imports").getJSONObject(0).getString("id")
            credentials.unlock(password).use { vault ->
                ArchiveDatabase(restored).use { archive ->
                    check(archive.restoreLockedSnapshot(vault, protected) == 1)
                    check(runCatching { archive.restoreLockedSnapshot(vault, protected) }.isFailure)
                    check(archive.storageSummary()["chats"] == 1L)
                }
                ArchiveDatabase(restored).use { archive ->
                    val reopened = JSONObject(archive.openChat(id))
                    val message = reopened.getJSONArray("messages").getJSONObject(0)
                    check(message.getString("id") == originalEvent.getString("id"))
                    check(message.getBoolean("starred"))
                    check(message.getBoolean("possibleDuplicate"))
                    check(reopened.getJSONArray("imports").getJSONObject(0).getString("id") == stableSource)
                    check(File(restored.noBackupFilesDir, "archive-sources/$id/$stableSource.txt").readBytes().contentEquals(raw))
                    check(archive.resolveMedia(attachmentId)!!.file.readBytes().contentEquals(png))
                    check(archive.shareableMedia(attachmentId) != null)
                    check(archive.replaceChatLock(id, null, """{"version":1,"failures":0}"""))
                    check(archive.resolveMedia(attachmentId) != null)
                    check(archive.shareableMedia(attachmentId) == null)
                    check(!archive.replaceChatLock(id, null, "stale"))
                    check(runCatching { archive.openChat(id) }.isFailure)
                    check(JSONObject(archive.openChat(id, access = true)).getBoolean("locked"))
                    archive.pinChat(id, true)
                    check(JSONObject(archive.openChat(id, access = true)).getBoolean("pinned"))
                }
                ArchiveDatabase(restored).use { archive ->
                    check(archive.chatLockRecord(id) == """{"version":1,"failures":0}""")
                    check(runCatching { archive.writeBackup(null, false, File(root, "excluded.txt")) }.isFailure)
                    val lock = archive.chatLockRecord(id)
                    check(!archive.replaceChatLock(id, "stale", null))
                    check(archive.chatLockRecord(id) == lock)
                    check(archive.replaceChatLock(id, lock, null))
                    check(archive.shareableMedia(attachmentId) != null)
                    val unlocked = JSONObject(archive.openChat(id))
                    check(!unlocked.getBoolean("locked"))
                    check(unlocked.getBoolean("pinned"))
                    check(unlocked.getJSONArray("messages").getJSONObject(0).getString("id") == originalEvent.getString("id"))
                    check(archive.replaceChatLock(id, null, lock))
                    archive.deleteChat(id)
                    check(archive.chatLockRecord(id) == null)
                    check(archive.storageSummary()["chats"] == 0L)
                }
                RandomAccessFile(File(protected.directory, "$attachmentId.cv"), "rw").use {
                    it.setLength(it.length() - 1)
                }
                ArchiveDatabase(interrupted).use { archive ->
                    check(runCatching { archive.restoreLockedSnapshot(vault, protected) }.isFailure)
                    check(archive.storageSummary()["chats"] == 0L)
                    check(!File(interrupted.noBackupFilesDir, "archive-sources/$id").exists())
                }
            }
            val plain = File(original.noBackupFilesDir, "archive-sources/$id/$stableSource.txt")
            val publicBackup = File(root, "before-lock.zip")
            val lockedMedia: File
            credentials.unlock(password).use { vault ->
                ArchiveDatabase(original).use { archive ->
                    check(JSONObject(archive.openChat(id)).getString("name") == "Synthetic chat")
                    check(archive.resolveMedia(attachmentId)!!.file.readBytes().contentEquals(png))
                    archive.writeBackup(id, true, publicBackup)
                    archive.lockConversation(id, vault)
                    check(archive.isLocked(id) && archive.lockedCount() == 1)
                    check(archive.listLockedChats(vault) == listOf(mapOf("id" to id, "name" to "Synthetic chat")))
                    check(runCatching { archive.resetLockedChats(0) }.isFailure)
                    check(!plain.exists())
                    check(archive.storageSummary()["chats"] == 0L)
                    check(archive.resolveMedia(attachmentId) == null)
                    check(runCatching { archive.openChat(id) }.isFailure)
                    val locked = archive.openLockedChat(id, vault)
                    check(locked.getString("name") == "Synthetic chat")
                    val lockedEvent = locked.getJSONArray("messages").getJSONObject(0)
                    check(lockedEvent.getString("id") == originalEvent.getString("id"))
                    check(lockedEvent.getBoolean("starred") && lockedEvent.getBoolean("possibleDuplicate"))
                    check(lockedEvent.getJSONArray("attachments").getJSONObject(0).getString("id") == attachmentId)
                    val cleared = archive.readLockedAttachment(id, attachmentId, vault) {
                        check(it.contentEquals(png))
                        it
                    }
                    check(cleared.all { it == 0.toByte() })
                    check(runCatching {
                        archive.readLockedAttachment(id, UUID.randomUUID().toString(), vault) {}
                    }.isFailure)
                    check(!plain.parentFile!!.exists() && archive.resolveMedia(attachmentId) == null)
                    check(JSONObject(archive.load()).getJSONArray("chats").length() == 0)
                    val preview = archive.previewBackup(publicBackup)
                    check(preview.chats == 1 && preview.conflicts == 1)
                    check(archive.restoreBackup(publicBackup, preview) == 0)

                    val generation = archive.readableDatabase.rawQuery(
                        "SELECT generation FROM locked_snapshot WHERE id = ?", arrayOf(id),
                    ).use { cursor ->
                        check(cursor.moveToFirst())
                        cursor.getString(0)
                    }
                    lockedMedia = File(original.noBackupFilesDir, "locked-chat-snapshots/$generation.vault/$attachmentId.cv")
                    archive.writableDatabase.execSQL("UPDATE locked_snapshot SET cleanup_pending = 1 WHERE id = ?", arrayOf(id))
                    check(plain.parentFile!!.mkdirs())
                    plain.writeBytes(raw)
                }
                val intactCiphertext = lockedMedia.readBytes()
                RandomAccessFile(lockedMedia, "rw").use { it.setLength(it.length() - 1) }
                ArchiveDatabase(original).use { archive ->
                    check(JSONObject(archive.load()).getJSONArray("chats").length() == 0)
                    check(plain.readBytes().contentEquals(raw))
                    check(runCatching { archive.openLockedChat(id, vault) }.isFailure)
                    var reachedReader = false
                    check(runCatching {
                        archive.readLockedAttachment(id, attachmentId, vault) { reachedReader = true }
                    }.isFailure)
                    check(!reachedReader)
                    check(runCatching { archive.unlockConversation(id, vault) }.isFailure)
                    check(plain.exists())
                    lockedMedia.writeBytes(intactCiphertext)
                    check(JSONObject(archive.load()).getJSONArray("chats").length() == 0)
                    check(!plain.exists())
                    archive.unlockConversation(id, vault)
                }
            }
            ArchiveDatabase(original).use { archive ->
                val reopened = JSONObject(archive.openChat(id))
                check(reopened.getString("name") == "Synthetic chat")
                val message = reopened.getJSONArray("messages").getJSONObject(0)
                check(message.getString("id") == originalEvent.getString("id"))
                check(message.getBoolean("possibleDuplicate"))
                check(plain.readBytes().contentEquals(raw))
                check(archive.resolveMedia(attachmentId)!!.file.readBytes().contentEquals(png))
                credentials.unlock(password).use { archive.lockConversation(id, it) }
                archive.resetLockedChats(1)
                credentials.reset()
                check(!credentials.isEnrolled())
                check(archive.lockedCount() == 0 && !archive.isLocked(id))
                check(!File(original.noBackupFilesDir, "locked-chat-snapshots").exists())
                check(!plain.exists())
                check(runCatching { archive.openChat(id) }.isFailure)
            }
        } finally {
            password.fill(0)
            check(root.deleteRecursively())
        }
    }

    private fun isolatedArchive(root: File): Context {
        check(root.mkdir())
        val files = File(root, "no-backup").apply { check(mkdir()) }
        return object : ContextWrapper(targetContext) {
            override fun getDatabasePath(name: String): File {
                require(name == "chatvault.db")
                return File(root, name)
            }

            override fun openOrCreateDatabase(
                name: String, mode: Int, factory: SQLiteDatabase.CursorFactory?,
            ): SQLiteDatabase = SQLiteDatabase.openOrCreateDatabase(getDatabasePath(name), factory)

            override fun openOrCreateDatabase(
                name: String, mode: Int, factory: SQLiteDatabase.CursorFactory?, errorHandler: DatabaseErrorHandler?,
            ): SQLiteDatabase = SQLiteDatabase.openOrCreateDatabase(getDatabasePath(name).path, factory, errorHandler)

            override fun deleteDatabase(name: String): Boolean =
                SQLiteDatabase.deleteDatabase(getDatabasePath(name))

            override fun getNoBackupFilesDir(): File = files
        }
    }
}
