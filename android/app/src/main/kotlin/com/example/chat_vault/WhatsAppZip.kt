package com.example.chat_vault

import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.util.UUID
import java.util.zip.ZipException
import java.io.InputStream
import java.io.RandomAccessFile
import java.util.zip.CRC32
import java.util.zip.ZipFile

internal object WhatsAppZip {
    private const val MAX_ARCHIVE_BYTES = 32L * 1024 * 1024
    private const val MAX_EXPANDED_BYTES = 128L * 1024 * 1024
    private const val MAX_TEXT_BYTES = 2 * 1024 * 1024
    private const val MAX_TOTAL_TEXT = 8 * 1024 * 1024

    fun read(input: InputStream, dir: File, keepMedia: Boolean = false): Map<String, Any> {
        val staged = File.createTempFile("chatvault-zip-", ".staging", dir)
        var retained = false
        try {
            var total = 0L
            val buffer = ByteArray(8192)
            staged.outputStream().use { output ->
                while (true) {
                    val count = input.read(buffer)
                    if (count == -1) break
                    total += count
                    require(total <= MAX_ARCHIVE_BYTES) { "ZIP exceeds the input limit" }
                    output.write(buffer, 0, count)
                }
            }

            validateCentralDirectory(staged)
            return ZipFile(staged).use { zip ->
                val texts = arrayListOf<Map<String, Any>>()
                val media = arrayListOf<String>()
                val failures = arrayListOf<String>()
                val names = hashSetOf<String>()
                var expanded = 0L
                var loadedText = 0
                var otherFiles = 0
                for (entry in zip.entries()) {
                    require(isSafeName(entry.name) && names.add(entry.name)) { "Invalid ZIP entry path" }
                    require(entry.size in 0..MAX_EXPANDED_BYTES && entry.compressedSize in 0..MAX_ARCHIVE_BYTES)
                    require(entry.size <= MAX_EXPANDED_BYTES - expanded)
                    expanded += entry.size
                    require(entry.size <= maxOf(1024L, entry.compressedSize * 200))
                    if (entry.isDirectory) continue
                    if (!entry.name.endsWith(".txt", ignoreCase = true)) {
                        otherFiles++
                        if (keepMedia && entry.size in 1..MAX_MEDIA_FILE && mediaType(entry.name) != null) {
                            media.add(entry.name)
                        }
                        continue
                    }
                    if (texts.size >= 16 || entry.size > MAX_TEXT_BYTES ||
                        entry.size > MAX_TOTAL_TEXT - loadedText
                    ) {
                        failures.add(entry.name)
                        continue
                    }
                    val bytes = try {
                        val output = ByteArrayOutputStream()
                        val crc = CRC32()
                        zip.getInputStream(entry).use { stream ->
                            while (true) {
                                val count = stream.read(buffer)
                                if (count == -1) break
                                check(output.size() + count <= entry.size)
                                output.write(buffer, 0, count)
                                crc.update(buffer, 0, count)
                            }
                        }
                        check(output.size().toLong() == entry.size && crc.value == entry.crc)
                        output.toByteArray()
                    } catch (_: Exception) {
                        failures.add(entry.name)
                        continue
                    }
                    loadedText += bytes.size
                    texts.add(mapOf("name" to entry.name, "bytes" to bytes))
                }
                retained = texts.isNotEmpty() && media.isNotEmpty()
                val candidates = if (retained) {
                    val filenames = media.map { it.substringAfterLast('/') }
                        .groupingBy { it }.eachCount().filterValues { it == 1 }.keys.toList()
                    texts.map { text ->
                        text + mapOf(
                            "zipStage" to staged.name,
                            "mediaNames" to filenames,
                            "canKeepUnmatched" to (texts.size == 1 && failures.isEmpty()),
                        )
                    }
                } else texts
                mapOf("texts" to candidates, "failures" to failures, "otherFiles" to otherFiles)
            }
        } finally {
            if (!retained) staged.delete()
        }
    }

    private const val MAX_MEDIA_FILE = 24L * 1024 * 1024
    private const val MAX_MEDIA_TOTAL = 64L * 1024 * 1024
    private val stageName = Regex("chatvault-zip-[0-9]+\\.staging")

    data class StagedMedia(val id: String, val filename: String, val mimeType: String, val size: Long)
    data class AttachmentImport(val files: List<StagedMedia>, val skipped: Int)

    fun stageFile(directory: File, name: String): File {
        require(stageName.matches(name))
        return File(directory, name)
    }

    fun extractMedia(
        archive: File,
        transcript: String,
        references: Set<String>,
        keepUnmatched: Boolean,
        destination: File,
    ): AttachmentImport {
        validateCentralDirectory(archive)
        return ZipFile(archive).use { zip ->
            val entries = zip.entries().toList().filterNot { it.isDirectory }
            require(entries.any { it.name == transcript })
            val allowUnmatched = keepUnmatched && entries.count { it.name.endsWith(".txt", ignoreCase = true) } == 1
            val media = entries.filter { mediaType(it.name) != null }.groupBy { it.name.substringAfterLast('/') }
            val saved = arrayListOf<StagedMedia>()
            var total = 0L
            var skipped = 0
            val buffer = ByteArray(8192)
            for ((filename, matches) in media.entries.sortedBy { it.key !in references }) {
                if (filename !in references && !allowUnmatched) continue
                val entry = matches.singleOrNull()
                if (entry == null || entry.size !in 1..MAX_MEDIA_FILE || entry.size > MAX_MEDIA_TOTAL - total ||
                    saved.size >= 256 || !isSafeName(entry.name)
                ) {
                    skipped++
                    continue
                }
                val id = UUID.randomUUID().toString()
                val output = File(destination, id)
                val crc = CRC32()
                var written = 0L
                try {
                    zip.getInputStream(entry).use { input ->
                        FileOutputStream(output).use { stream ->
                            while (true) {
                                val count = input.read(buffer)
                                if (count == -1) break
                                written += count
                                if (written > entry.size) throw ZipException("Attachment size mismatch")
                                stream.write(buffer, 0, count)
                                crc.update(buffer, 0, count)
                            }
                            if (written != entry.size || crc.value != entry.crc) throw ZipException("Attachment validation failed")
                            stream.fd.sync()
                        }
                    }
                } catch (_: ZipException) {
                    check(!output.exists() || output.delete())
                    skipped++
                    continue
                }
                total += written
                saved.add(StagedMedia(id, filename, requireNotNull(mediaType(entry.name)), written))
            }
            AttachmentImport(saved, skipped)
        }
    }

    fun mediaType(name: String): String? = when (name.substringAfterLast('.', "").lowercase()) {
        "jpg", "jpeg" -> "image/jpeg"
        "png" -> "image/png"
        "gif" -> "image/gif"
        "webp" -> "image/webp"
        "heic" -> "image/heic"
        "mp4", "m4v" -> "video/mp4"
        "mov" -> "video/quicktime"
        "webm" -> "video/webm"
        "opus", "ogg" -> "audio/ogg"
        "m4a" -> "audio/mp4"
        "aac" -> "audio/aac"
        "mp3" -> "audio/mpeg"
        "wav" -> "audio/wav"
        "pdf" -> "application/pdf"
        "docx" -> "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
        "xlsx" -> "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        "pptx" -> "application/vnd.openxmlformats-officedocument.presentationml.presentation"
        "vcf" -> "text/vcard"
        else -> null
    }

    fun isSafeBasename(name: String): Boolean = name.length <= 240 && '/' !in name && isSafeName(name)

    private fun isSafeName(name: String): Boolean {
        if (name.length !in 1..255 || name.startsWith('/') || name.any { it == '\\' || it == ':' || it.isISOControl() }) {
            return false
        }
        return name.removeSuffix("/").split('/').none { it.isEmpty() || it == "." || it == ".." }
    }

    private fun validateCentralDirectory(file: File) {
        RandomAccessFile(file, "r").use { zip ->
            val length = zip.length()
            require(length >= 22)
            val tail = ByteArray(minOf(length, 65_557).toInt())
            zip.seek(length - tail.size)
            zip.readFully(tail)
            val end = (tail.size - 22 downTo 0).firstOrNull { position ->
                tail.u32(position) == 0x06054b50L &&
                    position + 22 + tail.u16(position + 20) == tail.size
            } ?: error("Missing ZIP directory")
            val count = tail.u16(end + 10)
            require(tail.u16(end + 4) == 0 && tail.u16(end + 6) == 0 && tail.u16(end + 8) == count)
            require(count <= 1024)
            val bytes = tail.u32(end + 12)
            val start = tail.u32(end + 16)
            require(start + bytes == length - tail.size + end)
            val fixed = ByteArray(46)
            zip.seek(start)
            repeat(count) {
                require(zip.filePointer + fixed.size <= start + bytes)
                zip.readFully(fixed)
                require(fixed.u32(0) == 0x02014b50L)
                require(fixed.u16(8) and 1 == 0 && fixed.u16(34) == 0)
                require((fixed.u32(38) shr 16) and 0xf000L != 0xa000L)
                val next = zip.filePointer + fixed.u16(28) + fixed.u16(30) + fixed.u16(32)
                require(next <= start + bytes)
                zip.seek(next)
            }
            require(zip.filePointer == start + bytes)
        }
    }

    private fun ByteArray.u16(offset: Int): Int =
        (this[offset].toInt() and 255) or ((this[offset + 1].toInt() and 255) shl 8)

    private fun ByteArray.u32(offset: Int): Long =
        u16(offset).toLong() or (u16(offset + 2).toLong() shl 16)
}
