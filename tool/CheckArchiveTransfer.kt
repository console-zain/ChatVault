package com.example.chat_vault

import java.nio.file.Files
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

fun main() {
    val scratch = Files.createTempDirectory("chatvault-transfer-check").toFile()
    try {
        val start = """{"format":"ChatVault","version":1,"media":false}"""
        val row = """{"type":"event","text":"Line one\nLine two \u2603"}"""
        val end = """{"type":"end","rows":1}"""
        val text = scratch.resolve("backup.txt")
        text.writeText("$start\n$row\n$end\n")
        val events = mutableListOf<String>()
        check(!ArchiveTransfer.read(text) { type, event, _ ->
            check(type == "event")
            events.add(event.getString("text"))
        })
        check(events == listOf("Line one\nLine two ☃"))

        text.writeText("$start\n$row\n")
        check(runCatching { ArchiveTransfer.read(text) { _, _, _ -> } }.isFailure)
        text.writeText("$start\n$row\n$end\n$end\n")
        check(runCatching { ArchiveTransfer.read(text) { _, _, _ -> } }.isFailure)
        text.writeText(start.replace("\"version\":1", "\"version\":2") + "\n$end\n")
        check(runCatching { ArchiveTransfer.read(text) { _, _, _ -> } }.isFailure)

        val zip = scratch.resolve("backup.zip")
        val manifest = start.replace("false", "true") + "\n" + row + "\n" + end + "\n"
        fun archive(extra: String?) {
            ZipOutputStream(zip.outputStream()).use {
                it.putNextEntry(ZipEntry("chatvault.txt"))
                it.write(manifest.toByteArray())
                it.closeEntry()
                if (extra != null) {
                    it.putNextEntry(ZipEntry(extra))
                    it.write(byteArrayOf(1))
                    it.closeEntry()
                }
            }
        }
        archive("media/12345678-1234-1234-1234-123456789012")
        check(ArchiveTransfer.read(zip) { _, _, _ -> })
        archive("../document")
        check(runCatching { ArchiveTransfer.read(zip) { _, _, _ -> } }.isFailure)
    } finally {
        check(scratch.deleteRecursively())
    }
}
