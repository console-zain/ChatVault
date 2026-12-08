package com.example.chat_vault

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.nio.file.Files
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

fun main() {
    val temp = Files.createTempDirectory("chatvault-zip-check").toFile()
    try {
        val valid = zipOf("first.txt", "nested/second.txt", "photo.jpg")
        val result = WhatsAppZip.read(ByteArrayInputStream(valid), temp)
        val texts = result["texts"] as List<*>
        check(texts.map { (it as Map<*, *>)["name"] } == listOf("first.txt", "nested/second.txt"))
        check(result["otherFiles"] == 1)
        check(runCatching { WhatsAppZip.read(ByteArrayInputStream(zipOf("../escape.txt")), temp) }.isFailure)

        val mixed = zipOf("broken.txt", "valid.txt")
        val mixedCentral = firstCentralEntry(mixed)
        mixed[mixedCentral + 16] = (mixed[mixedCentral + 16].toInt() xor 1).toByte()
        val mixedResult = WhatsAppZip.read(ByteArrayInputStream(mixed), temp)
        check((mixedResult["failures"] as List<*>).single() == "broken.txt")
        check(((mixedResult["texts"] as List<*>).single() as Map<*, *>)["name"] == "valid.txt")

        val symlink = zipOf("trick.txt")
        val central = firstCentralEntry(symlink)
        symlink[central + 41] = 0xa0.toByte()
        check(runCatching { WhatsAppZip.read(ByteArrayInputStream(symlink), temp) }.isFailure)
        check(temp.listFiles().orEmpty().isEmpty())

        val mediaZip = zipOf("chat.txt", "media/photo.jpg", "unattached.mp4", "a/duplicate.png", "b/duplicate.png")
        val mediaBundle = WhatsAppZip.read(ByteArrayInputStream(mediaZip), temp, keepMedia = true)
        val candidate = ((mediaBundle["texts"] as List<*>).single() as Map<*, *>)
        check(candidate["mediaNames"] == listOf("photo.jpg", "unattached.mp4"))
        val stage = WhatsAppZip.stageFile(temp, candidate["zipStage"] as String)
        val linked = temp.resolve("linked").apply { check(mkdir()) }
        val files = WhatsAppZip.extractMedia(stage, "chat.txt", setOf("photo.jpg", "duplicate.png"), false, linked)
        check(files.files.map { it.filename to it.mimeType } == listOf("photo.jpg" to "image/jpeg"))
        check(files.skipped == 1 && linked.resolve(files.files.single().id).length() == files.files.single().size)
        val separate = temp.resolve("separate").apply { check(mkdir()) }
        val all = WhatsAppZip.extractMedia(stage, "chat.txt", setOf("photo.jpg"), true, separate)
        check(all.files.map { it.filename } == listOf("photo.jpg", "unattached.mp4"))
        check(all.skipped == 1)
        check(stage.delete())
        check(linked.deleteRecursively() && separate.deleteRecursively())
        check(temp.listFiles().orEmpty().isEmpty())
    } finally {
        temp.delete()
    }
}

private fun firstCentralEntry(zip: ByteArray): Int = zip.indices.first { offset ->
    offset + 4 < zip.size && zip[offset].toInt() == 0x50 &&
        zip[offset + 1].toInt() == 0x4b && zip[offset + 2].toInt() == 0x01 &&
        zip[offset + 3].toInt() == 0x02
}

private fun zipOf(vararg paths: String): ByteArray {
    val output = ByteArrayOutputStream()
    ZipOutputStream(output).use { zip ->
        for (path in paths) {
            zip.putNextEntry(ZipEntry(path))
            zip.write("[11/28/26, 13:01] Alex: Example".toByteArray())
            zip.closeEntry()
        }
    }
    return output.toByteArray()
}
