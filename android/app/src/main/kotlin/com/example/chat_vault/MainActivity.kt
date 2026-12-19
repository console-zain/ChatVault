package com.example.chat_vault

import android.content.ContentResolver
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.io.File
import java.util.concurrent.Executors
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import org.bouncycastle.crypto.digests.SHA256Digest
import org.bouncycastle.crypto.generators.PKCS5S2ParametersGenerator
import org.bouncycastle.crypto.params.KeyParameter

class MainActivity : FlutterActivity() {
    private var pendingImport: MethodChannel.Result? = null
    private data class BackupExport(val chat: String?, val media: Boolean, val access: Boolean)

    private var backupExport: BackupExport? = null
    private var reviewedBackup: Pair<File, ArchiveTransfer.Preview>? = null

    private var lockedScreen = false
    private var foreground = false
    private var vaultEpoch = 0L
    private var vault: ArchiveVault? = null
    private val sharedMedia = mutableSetOf<Uri>()

    private fun revokeSharedMedia() {
        for (uri in sharedMedia) revokeUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
        sharedMedia.clear()
    }

    override fun onResume() {
        super.onResume()
        foreground = true
    }

    override fun onPause() {
        foreground = false
        clearVault()
        super.onPause()
    }

    private fun clearVault() {
        vaultEpoch++
        archiveWorker.execute {
            vault?.close()
            vault = null
        }
    }

    private fun configureLockedChats(engine: FlutterEngine, archive: ArchiveDatabase) {
        val credentials = ArchiveVaultCredentials(applicationContext)
        MethodChannel(engine.dartExecutor.binaryMessenger, "chat_vault/locked")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "enter" -> {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        lockedScreen = true
                        result.success(null)
                    }
                    "relock", "exit" -> {
                        clearVault()
                        if (call.method == "exit") {
                            lockedScreen = false
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(null)
                    }
                    "authenticate", "list", "open" -> {
                        val password = call.arguments as? ByteArray
                        if (!foreground || !lockedScreen) {
                            password?.fill(0)
                            result.error("relocked", null, null)
                            return@setMethodCallHandler
                        }
                        val epoch = vaultEpoch
                        archiveWorker.execute {
                            val outcome = runCatching {
                                when (call.method) {
                                    "authenticate" -> {
                                        val secret = requireNotNull(password)
                                        require(secret.size in 1..1024)
                                        vault?.close()
                                        vault = null
                                        vault = credentials.unlock(secret)
                                        null
                                    }
                                    "list" -> archive.listLockedChats(checkNotNull(vault))
                                    else -> archive.openLockedChat(call.arguments as String, checkNotNull(vault)).toString()
                                }
                            }
                            password?.fill(0)
                            runOnUiThread {
                                if (!foreground || !lockedScreen || epoch != vaultEpoch) {
                                    result.error("relocked", null, null)
                                } else outcome.fold(
                                    onSuccess = result::success,
                                    onFailure = { failure ->
                                        val code = when {
                                            failure is ArchiveVaultCredentials.RetryLater -> "retry_later"
                                            call.method == "authenticate" && failure is java.security.GeneralSecurityException -> "wrong_password"
                                            else -> "locked_io"
                                        }
                                        result.error(code, null, null)
                                    },
                                )
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val archive = archiveStore ?: ArchiveDatabase(applicationContext).also {
            archiveStore = it
            cacheDir.listFiles()?.forEach { file ->
                if (file.isFile && file.name.startsWith("chatvault-backup-") && file.extension == "staging") {
                    file.delete()
                }
            }
            zipDirectory().listFiles()?.forEach { file ->
                if (file.isFile && (file.name.startsWith("chatvault-zip-") || file.name.startsWith("chatvault-companions-")) &&
                    file.name.endsWith(".staging")
                ) file.delete()
            }
        }
        configureLockedChats(flutterEngine, archive)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "chat_vault/archive")
            .setMethodCallHandler { call, result ->
                if (call.method !in setOf("load", "openChat", "saveText", "saveTheme", "previewDelete", "deleteImport", "editChat", "renameMember", "starEvent", "savePicture", "listGroupLinks", "changeGroupLink", "storageSummary", "chatLockRecord", "replaceChatLock", "pinChat", "deleteChat", "deriveChatPassword", "importDateOrder", "saveImportDateOrder")) {
                    result.notImplemented()
                } else {
                    archiveWorker.execute {
                        try {
                            val data = when (call.method) {
                                "load" -> archive.load()
                                "storageSummary" -> archive.storageSummary()
                                "importDateOrder" -> getSharedPreferences("import_preferences", MODE_PRIVATE)
                                    .getString("date_order", null)
                                "saveImportDateOrder" -> {
                                    val order = call.arguments as? String
                                    require(order == "dayFirst" || order == "monthFirst")
                                    check(getSharedPreferences("import_preferences", MODE_PRIVATE).edit()
                                        .putString("date_order", order).commit())
                                    null
                                }
                                "openChat" -> archive.openChat(
                                    requireNotNull(call.argument<String>("chat")),
                                    call.argument<Boolean>("access") == true,
                                )
                                "chatLockRecord" -> archive.chatLockRecord(requireNotNull(call.arguments as? String))
                                "replaceChatLock" -> archive.replaceChatLock(
                                    requireNotNull(call.argument<String>("chat")),
                                    call.argument<String>("expected"),
                                    call.argument<String>("updated"),
                                )
                                "pinChat" -> archive.pinChat(
                                    requireNotNull(call.argument<String>("chat")),
                                    call.argument<Boolean>("pinned") == true,
                                ).let { null }
                                "deleteChat" -> archive.deleteChat(requireNotNull(call.arguments as? String)).let { null }
                                "deriveChatPassword" -> {
                                    val secret = requireNotNull(call.argument<ByteArray>("password"))
                                    val salt = requireNotNull(call.argument<ByteArray>("salt"))
                                    try {
                                        require(secret.size in 1..1024 && salt.size == 16)
                                        val generator = PKCS5S2ParametersGenerator(SHA256Digest())
                                        generator.init(secret, salt, 600000)
                                        (generator.generateDerivedParameters(256) as KeyParameter).key
                                    } finally {
                                        secret.fill(0)
                                    }
                                }
                                "listGroupLinks" -> archive.listGroupLinks(requireNotNull(call.arguments as? String))
                                "changeGroupLink" -> archive.changeGroupLink(
                                    requireNotNull(call.argument<String>("chat")),
                                    requireNotNull(call.argument<String>("group")),
                                    requireNotNull(call.argument<String>("member")),
                                    requireNotNull(call.argument<Boolean>("confirmed")),
                                ).let { null }
                                "savePicture" -> archive.savePicture(
                                    requireNotNull(call.argument<String>("chat")),
                                    call.argument<ByteArray>("picture"),
                                )
                                "saveText" -> archive.saveText(
                                    requireNotNull(call.argument<String>("draft")),
                                    requireNotNull(call.argument<ByteArray>("original")),
                                    zipDirectory(),
                                )
                                "previewDelete" -> archive.previewDelete(requireNotNull(call.arguments as? String))
                                "deleteImport" -> archive.deleteImport(
                                    requireNotNull(call.argument<String>("id")),
                                    requireNotNull(call.argument<Int>("unique")),
                                    requireNotNull(call.argument<Int>("retained")),
                                    requireNotNull(call.argument<Int>("attachments")),
                                )
                                "editChat" -> archive.editChat(
                                    requireNotNull(call.argument<String>("chat")),
                                    requireNotNull(call.argument<String>("name")),
                                    requireNotNull(call.argument<String>("initials")),
                                    call.argument<Boolean>("pinned") == true,
                                )
                                "renameMember" -> archive.renameMember(
                                    requireNotNull(call.argument<String>("chat")),
                                    requireNotNull(call.argument<String>("label")),
                                    requireNotNull(call.argument<String>("name")),
                                )
                                "starEvent" -> archive.starEvent(
                                    requireNotNull(call.argument<String>("chat")),
                                    requireNotNull(call.argument<String>("event")),
                                    call.argument<Boolean>("starred") == true,
                                )
                                else -> archive.saveTheme(call.arguments == true).let { null }
                            }
                            if (call.method == "replaceChatLock" && data == true &&
                                call.argument<String>("updated") != null) {
                                runOnUiThread {
                                    revokeSharedMedia()
                                    result.success(data)
                                }
                            } else result.success(data)
                        } catch (_: ArchiveDatabase.DuplicateMemberName) {
                            result.error("duplicate_member", null, null)
                        } catch (_: Exception) {
                            result.error("archive_io", null, null)
                        }
                    }
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "chat_vault/import")
            .setMethodCallHandler { call, result ->
                when {
                    call.method == "openLink" -> {
                        val uri = (call.arguments as? String)?.let(Uri::parse)
                        if (uri == null || uri.scheme !in setOf("https", "http")
                            || uri.host.isNullOrEmpty() || !uri.userInfo.isNullOrEmpty()
                        ) {
                            result.error("invalid_link", null, null)
                        } else {
                            try {
                                startActivity(Intent(Intent.ACTION_VIEW, uri)
                                    .addCategory(Intent.CATEGORY_BROWSABLE))
                                result.success(null)
                            } catch (_: RuntimeException) {
                                result.error("open_failed", null, null)
                            }
                        }
                    }
                    call.method in setOf("exportBackup", "pickBackup") -> {
                        if (pendingImport != null) {
                            result.error("busy", null, null)
                        } else {
                            val exporting = call.method == "exportBackup"
                            val media = exporting && call.argument<Boolean>("media") == true
                            val mime = if (media) "application/zip" else "text/plain"
                            val backupName = if (media) "ChatVault backup.zip" else "ChatVault backup.txt"
                            backupExport = if (exporting) BackupExport(
                                call.argument<String>("chat"), media, call.argument<Boolean>("access") == true,
                            ) else null
                            val intent = Intent(if (exporting) Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT)
                                .addCategory(Intent.CATEGORY_OPENABLE)
                                .setType(if (exporting) mime else "*/*")
                                .putExtra(Intent.EXTRA_LOCAL_ONLY, true)
                            if (exporting) intent.putExtra(Intent.EXTRA_TITLE, backupName)
                            pendingImport = result
                            try {
                                startActivityForResult(intent, BACKUP_REQUEST)
                            } catch (_: RuntimeException) {
                                pendingImport = null
                                backupExport = null
                                result.error("open_failed", null, null)
                            }
                        }
                    }
                    call.method in setOf("restoreBackup", "discardBackup") -> archiveWorker.execute {
                        val selected = reviewedBackup
                        reviewedBackup = null
                        try {
                            val imported = if (call.method == "restoreBackup") {
                                check(selected != null)
                                archive.restoreBackup(selected.first, selected.second)
                            } else null
                            result.success(imported)
                        } catch (_: Exception) {
                            result.error("backup_failed", null, null)
                        } finally {
                            selected?.first?.delete()
                        }
                    }
                    call.method in setOf("playVideo", "videoThumbnail") -> {
                        val thumbnail = call.method == "videoThumbnail"
                        val id = call.argument<String>("id")
                        val access = call.argument<String>("access")
                        val epoch = vaultEpoch
                        val worker = if (thumbnail) videoThumbnailWorker else archiveWorker
                        worker.execute {
                            val media = runCatching { id?.let(archive::resolveMedia) }.getOrNull()
                            val locked = media?.let {
                                runCatching { archive.chatLockRecord(it.chat) != null }.getOrDefault(true)
                            } ?: false
                            val allowed = media != null && media.mimeType.startsWith("video/") &&
                                (!locked || access == media.chat)
                            val preview = if (thumbnail && allowed) {
                                runCatching { archiveVideoThumbnail(checkNotNull(media).file) }.getOrNull()
                            } else null
                            runOnUiThread {
                                if (!foreground || epoch != vaultEpoch || !allowed || media == null || id == null) {
                                    if (thumbnail) result.success(null) else result.error("missing_media", null, null)
                                } else if (thumbnail) {
                                    result.success(preview)
                                } else {
                                    val uri = Uri.Builder().scheme(ContentResolver.SCHEME_CONTENT)
                                        .authority("$packageName.archive-media").appendPath(id).build()
                                    try {
                                        startActivity(Intent(this, ArchiveVideoActivity::class.java).setData(uri)
                                            .putExtra("protected", locked))
                                        result.success(null)
                                    } catch (_: RuntimeException) {
                                        result.error("video_failed", null, null)
                                    }
                                }
                            }
                        }
                    }
                    call.method == "openAttachment" -> archiveWorker.execute {
                        val id = call.arguments as? String
                        val media = runCatching { id?.let(archive::resolveMedia) }.getOrNull()
                        val attachment = runCatching { id?.let(archive::shareableMedia) }.getOrNull()
                        runOnUiThread {
                            if (id == null || media == null) {
                                result.error("missing_media", null, null)
                            } else if (attachment == null) {
                                result.error("chat_locked", null, null)
                            } else {
                                val uri = Uri.Builder().scheme(ContentResolver.SCHEME_CONTENT)
                                    .authority("$packageName.archive-media").appendPath(id).build()
                                val view = Intent(Intent.ACTION_VIEW).setDataAndType(uri, attachment.mimeType)
                                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                try {
                                    startActivity(Intent.createChooser(view, null))
                                    sharedMedia.add(uri)
                                    result.success(null)
                                } catch (_: RuntimeException) {
                                    result.error("no_viewer", null, null)
                                }
                            }
                        }
                    }
                    call.method == "discardZipStages" -> archiveWorker.execute {
                        for (stage in (call.arguments as? List<*>).orEmpty()) {
                            if (stage is String) runCatching { WhatsAppZip.stageFile(zipDirectory(), stage).delete() }
                        }
                        result.success(null)
                    }
                    call.method !in setOf("pickText", "pickPicture") -> result.notImplemented()
                    pendingImport != null -> result.error("busy", null, null)
                    else -> {
                        pendingImport = result
                        val picture = call.method == "pickPicture"
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType(if (picture) "image/*" else "*/*")
                            .apply {
                                if (!picture) {
                                    putExtra(Intent.EXTRA_ALLOW_MULTIPLE, call.arguments == true)
                                    putExtra(Intent.EXTRA_MIME_TYPES, arrayOf(
                                        "text/plain", "application/zip", "application/x-zip-compressed",
                                        "application/octet-stream",
                                        "image/*", "video/*", "audio/*", "application/pdf",
                                        "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
                                        "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                                        "application/vnd.openxmlformats-officedocument.presentationml.presentation",
                                        "text/vcard",
                                    ))
                                }
                            }
                            .putExtra(Intent.EXTRA_LOCAL_ONLY, true)
                        try {
                            startActivityForResult(intent, if (picture) IMPORT_PICTURE_REQUEST else IMPORT_TEXT_REQUEST)
                        } catch (_: RuntimeException) {
                            pendingImport = null
                            result.error("open_failed", null, null)
                        }
                    }
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == BACKUP_REQUEST) {
            finishBackupPicker(resultCode, data?.data)
            return
        }
        if (requestCode != IMPORT_TEXT_REQUEST && requestCode != IMPORT_PICTURE_REQUEST) return
        val result = pendingImport ?: return
        if (resultCode != RESULT_OK) {
            pendingImport = null
            result.success(null)
            return
        }
        val selection = data?.clipData
        val documents = if (selection != null && selection.itemCount > 0) {
            (0 until minOf(selection.itemCount, 10)).mapNotNull { selection.getItemAt(it).uri }
        } else listOfNotNull(data?.data)
        val permitted = documents.filter { it.scheme == ContentResolver.SCHEME_CONTENT }
        if (permitted.isEmpty()) {
            pendingImport = null
            result.error("open_failed", null, null)
            return
        }

        Thread {
            val response = runCatching {
                if (requestCode == IMPORT_PICTURE_REQUEST) readPicture(permitted.single())
                else if (permitted.size == 1 && (selection?.itemCount ?: 1) <= 1) readText(permitted.single())
                else readBatch(permitted, selection?.itemCount ?: documents.size)
            }
            runOnUiThread {
                pendingImport = null
                response.fold(
                    onSuccess = result::success,
                    onFailure = { result.error("open_failed", null, null) },
                )
            }
        }.start()
    }

    private fun finishBackupPicker(resultCode: Int, uri: Uri?) {
        val result = pendingImport ?: return
        val export = backupExport
        backupExport = null
        if (resultCode != RESULT_OK || uri?.scheme != ContentResolver.SCHEME_CONTENT) {
            pendingImport = null
            result.success(null)
            return
        }
        val archive = requireNotNull(archiveStore)
        archiveWorker.execute {
            val response = runCatching {
                val file = File.createTempFile("chatvault-backup-", ".staging", cacheDir)
                var retained = false
                try {
                    if (export != null) {
                        archive.writeBackup(export.chat, export.media, file, export.access)
                        val output = contentResolver.openOutputStream(uri, "wt")
                            ?: error("No backup destination")
                        output.use { destination -> file.inputStream().use { it.copyTo(destination) } }
                        displayName(uri) ?: if (export.media) "ChatVault backup.zip" else "ChatVault backup.txt"
                    } else {
                        reviewedBackup?.first?.delete()
                        reviewedBackup = null
                        val input = contentResolver.openInputStream(uri) ?: error("No backup stream")
                        input.use { source ->
                            file.outputStream().use { ArchiveTransfer.copyBounded(source, it, ArchiveTransfer.MAX_BYTES) }
                        }
                        val review = archive.previewBackup(file)
                        reviewedBackup = file to review
                        retained = true
                        review.result()
                    }
                } catch (error: Exception) {
                    if (export != null) runCatching { DocumentsContract.deleteDocument(contentResolver, uri) }
                    throw error
                } finally {
                    if (!retained) file.delete()
                }
            }
            runOnUiThread {
                pendingImport = null
                response.fold(result::success) { result.error("backup_failed", null, null) }
            }
        }
    }

    private fun displayName(uri: Uri): String? =
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }

    private fun readBatch(uris: List<Uri>, selectedCount: Int): Map<String, Any> {
        val names = uris.mapNotNull { uri -> runCatching { displayName(uri) }.getOrNull()?.let { uri to it } }
        val text = names.filter { it.second.endsWith(".txt", ignoreCase = true) }.singleOrNull()
        val media = names.filter { WhatsAppZip.mediaType(it.second) != null }
        if (text != null && media.isNotEmpty() && names.none { it.second.endsWith(".zip", ignoreCase = true) }) {
            return bundleCompanions(text, media, selectedCount)
        }
        var skipped = selectedCount - uris.size
        var totalBytes = 0
        var otherFiles = 0
        val texts = arrayListOf<Map<*, *>>()
        val zipStages = hashSetOf<String>()
        for (uri in uris) {
            val document = try {
                readText(uri, keepMedia = zipStages.size < 4)
            } catch (_: Exception) {
                skipped++
                continue
            }
            if (document["error"] != null) {
                skipped++
                continue
            }
            (document["zipStages"] as? List<*>)?.filterIsInstance<String>()?.let { zipStages.addAll(it) }
            skipped += (document["failures"] as? List<*>)?.size ?: 0
            otherFiles += document["otherFiles"] as? Int ?: 0
            val candidates = document["texts"] as? List<*> ?: listOf(document)
            for (candidate in candidates) {
                check(candidate is Map<*, *>)
                val bytes = candidate["bytes"] as ByteArray
                if (texts.size >= 16 || bytes.size > 8 * 1024 * 1024 - totalBytes) {
                    skipped++
                    continue
                }
                texts.add(candidate)
                totalBytes += bytes.size
            }
        }
        return mapOf("texts" to texts, "skipped" to skipped, "otherFiles" to otherFiles, "zipStages" to zipStages.toList())
    }

    private fun bundleCompanions(
        text: Pair<Uri, String>, media: List<Pair<Uri, String>>, selectedCount: Int,
    ): Map<String, Any> {
        val original = readBounded(text.first, MAX_TEXT_BYTES)
            ?: return mapOf("error" to "too_large")
        require(WhatsAppZip.isSafeBasename(text.second))
        val directory = zipDirectory()
        check(directory.isDirectory || directory.mkdirs())
        val combined = File.createTempFile("chatvault-companions-", ".staging", directory)
        try {
            val duplicateNames = media.groupingBy { it.second }.eachCount()
            var included = 0
            var remaining = (30L * 1024 * 1024) - original.size
            ZipOutputStream(combined.outputStream().buffered()).use { zip ->
                zip.setLevel(0)
                zip.putNextEntry(ZipEntry(text.second))
                zip.write(original)
                zip.closeEntry()
                for ((uri, name) in media) {
                    if (duplicateNames[name] != 1 || !WhatsAppZip.isSafeBasename(name) || remaining <= 0) continue
                    val temporary = File.createTempFile("chatvault-companions-", ".staging", directory)
                    try {
                        val size = runCatching {
                            val input = contentResolver.openInputStream(uri) ?: error("Missing attachment")
                            input.use { source ->
                                temporary.outputStream().use { output ->
                                    ArchiveTransfer.copyBounded(source, output, minOf(remaining, 24L * 1024 * 1024))
                                }
                            }
                        }.getOrNull() ?: continue
                        if (size == 0L) continue
                        zip.putNextEntry(ZipEntry("companions/$name"))
                        temporary.inputStream().use { it.copyTo(zip) }
                        zip.closeEntry()
                        remaining -= size
                        included++
                    } finally {
                        temporary.delete()
                    }
                }
            }
            return readWhatsAppZip(combined.inputStream(), "Selected text and attachments", true) +
                ("skippedCompanions" to selectedCount - 1 - included)
        } finally {
            combined.delete()
        }
    }

    private fun readWhatsAppZip(input: java.io.InputStream, name: String, keepMedia: Boolean): Map<String, Any> =
        input.use {
            val directory = zipDirectory()
            check(directory.isDirectory || directory.mkdirs())
            val bundle = WhatsAppZip.read(it, directory, keepMedia)
            val first = (bundle["texts"] as? List<*>)?.firstOrNull() as? Map<*, *>
            val stage = first?.get("zipStage") as? String
            bundle + mapOf("archiveName" to name, "zipStages" to listOfNotNull(stage))
        }

    private fun readText(uri: Uri, keepMedia: Boolean = true): Map<String, Any> {
        val name = displayName(uri)
        if (name == null) return mapOf("error" to "unsupported")
        if (name.endsWith(".zip", ignoreCase = true)) {
            val input = contentResolver.openInputStream(uri) ?: error("No archive stream")
            return try {
                readWhatsAppZip(input, name, keepMedia)
            } catch (_: Exception) {
                mapOf("error" to "invalid_archive")
            }
        }
        if (!name.endsWith(".txt", ignoreCase = true)) {
            return mapOf("error" to "unsupported")
        }

        val bytes = readBounded(uri, MAX_TEXT_BYTES)
            ?: return mapOf("error" to "too_large")
        return mapOf("name" to name, "bytes" to bytes)
    }

    private fun zipDirectory() = File(cacheDir, "chatvault-zip-import")

    private fun readPicture(uri: Uri): ByteArray {
        val bytes = readBounded(uri, 8 * 1024 * 1024) ?: error("Picture exceeds input limit")
        val bitmap = if (Build.VERSION.SDK_INT >= 28) {
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(ByteBuffer.wrap(bytes))) { decoder, info, _ ->
                val (width, height) = pictureSize(info.size.width, info.size.height)
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                decoder.setTargetSize(width, height)
            }
        } else {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            pictureSize(bounds.outWidth, bounds.outHeight)
            var sample = 1
            while (maxOf(bounds.outWidth, bounds.outHeight) / sample > 512) sample *= 2
            val opts = BitmapFactory.Options().apply { inSampleSize = sample }
            val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, opts)
                ?: error("Unsupported picture")
            val (width, height) = pictureSize(decoded.width, decoded.height)
            Bitmap.createScaledBitmap(decoded, width, height, true).also {
                if (it !== decoded) decoded.recycle()
            }
        }
        return try {
            val output = ByteArrayOutputStream()
            check(bitmap.compress(Bitmap.CompressFormat.JPEG, 84, output))
            val thumbnail = output.toByteArray()
            check(thumbnail.size <= 128 * 1024)
            thumbnail
        } finally {
            bitmap.recycle()
        }
    }

    private fun pictureSize(width: Int, height: Int): Pair<Int, Int> {
        require(width in 1..20_000 && height in 1..20_000 && width.toLong() * height <= 80_000_000)
        val scale = minOf(1.0, 256.0 / maxOf(width, height))
        return maxOf(1, (width * scale).toInt()) to maxOf(1, (height * scale).toInt())
    }

    private fun readBounded(uri: Uri, limit: Int): ByteArray? {
        val output = ByteArrayOutputStream()
        val buffer = ByteArray(8192)
        val stream = contentResolver.openInputStream(uri) ?: error("No file stream")
        stream.use {
            while (true) {
                val count = it.read(buffer, 0, minOf(buffer.size, limit + 1 - output.size()))
                if (count == -1) break
                if (output.size() + count > limit) return null
                output.write(buffer, 0, count)
            }
        }
        return output.toByteArray()
    }

    private companion object {
        val archiveWorker = Executors.newSingleThreadExecutor()
        val videoThumbnailWorker = Executors.newSingleThreadExecutor()
        var archiveStore: ArchiveDatabase? = null
        const val IMPORT_TEXT_REQUEST = 2301
        const val IMPORT_PICTURE_REQUEST = 2302
        const val BACKUP_REQUEST = 2303
        // shortcut: 2 MiB in memory, switch to streaming staging for larger exports.
        const val MAX_TEXT_BYTES = 2 * 1024 * 1024
    }
}
