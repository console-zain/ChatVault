package com.example.chat_vault

import java.io.File
import java.io.RandomAccessFile
import java.nio.file.Files
import java.security.GeneralSecurityException
import java.util.UUID

fun main() {
    val root = Files.createTempDirectory("chatvault-protected-check").toFile()
    val password = "test passphrase for local validation".toByteArray()
    val wrongPassword = "wrong test passphrase".toByteArray()
    try {
        // CVP1 fixture generated independently with Node's Argon2id and AES-GCM.
        val knownRecord = java.util.HexFormat.of().parseHex(
            "4356503130313233343536373839616263646566010101010101010101010101e6cad75e6b6badb6" +
                "e0c3e0e3e389232956ea927143c9eea3cf112b7c045c8f275d45fd74a88a75f4d245331503f7ead3",
        )
        ArchiveVault.unlock("ChatVault known answer".toByteArray(), knownRecord).close()

        val chat = UUID.randomUUID()
        val title = "Archive catalog synthetic message"
        val message = (
            """{"format":"ChatVault","version":1,"media":true}""" + "\n" +
            """{"type":"conversation","id":"$chat","name":"$title"}""" + "\n" +
            """{"type":"end","rows":1}""" + "\n"
        ).toByteArray()
        val attachment = File(root, "original-media").apply {
            writeBytes(ByteArray(1100 * 1024) { i -> (i % 251).toByte() })
        }
        val secondAttachment = File(root, "other-original-media").apply { writeText("Other synthetic attachment") }
        val protected = File(root, "protected")
        val attachmentId = UUID.randomUUID()
        val secondId = UUID.randomUUID()
        val start = System.nanoTime()
        val enrolled = ArchiveVault.enroll(password)
        val enrollmentMillis = (System.nanoTime() - start) / 1_000_000
        val staging = enrolled.vault.use { vault ->
            vault.stage(protected, chat) {
                manifest { it.write(message) }
                this.attachment(attachmentId, attachment)
                attachment(secondId, secondAttachment)
            }
        }
        val fingerprint = ArchiveVault.encryptedSnapshotDigest(staging)
        val published = File(protected, "${staging.generation}.vault")
        check(staging.directory.renameTo(published))
        val staged = staging.copy(directory = published)
        check(ArchiveVault.encryptedSnapshotDigest(staged).contentEquals(fingerprint))
        check(runCatching { enrolled.vault.readManifest(staged) { it.readBytes() } }.isFailure)
        check(staged.directory.listFiles()?.size == 4)
        check(staged.directory.listFiles()!!.none { file ->
            file.readBytes().toString(Charsets.ISO_8859_1).contains(message.toString(Charsets.UTF_8))
        })

        val refused = runCatching { ArchiveVault.unlock(wrongPassword, enrolled.passwordRecord).close() }
        check(refused.exceptionOrNull() is GeneralSecurityException)
        val damagedRecord = enrolled.passwordRecord.copyOf()
        damagedRecord[damagedRecord.lastIndex] = (damagedRecord.last().toInt() xor 1).toByte()
        check(runCatching { ArchiveVault.unlock(password, damagedRecord).close() }.isFailure)
        val unsupported = enrolled.passwordRecord.copyOf()
        unsupported[3] = '9'.code.toByte()
        check(runCatching { ArchiveVault.unlock(password, unsupported).close() }.exceptionOrNull() is IllegalArgumentException)

        val init = System.nanoTime()
        ArchiveVault.unlock(password, enrolled.passwordRecord).use { vault ->
            val unlockMillis = (System.nanoTime() - init) / 1_000_000
            check(vault.readManifest(staged) { it.readBytes() }.contentEquals(message))
            check(runCatching {
                vault.readManifest(staged, maxBytes = message.size.toLong() - 1) { it.read() }
            }.isFailure)
            val names = mutableListOf<String>()
            ArchiveTransfer.readProtectedManifest(vault, staged) { type, row ->
                check(type == "conversation")
                names.add(row.getString("name"))
            }
            check(names == listOf(title))
            check(vault.readAttachment(staged, attachmentId) { it.readBytes() }.contentEquals(attachment.readBytes()))
            check(runCatching {
                vault.readManifest(staged.copy(conversation = UUID.randomUUID())) { it.readBytes() }
            }.isFailure)
            val original = File(staged.directory, "$attachmentId.cv")
            val moved = File(staged.directory, "$secondId.cv")
            val originalCiphertext = original.readBytes()
            moved.copyTo(original, overwrite = true)
            check(runCatching { vault.readAttachment(staged, attachmentId) { it.read() } }.isFailure)
            original.writeBytes(originalCiphertext)
            RandomAccessFile(original, "rw").use { it.setLength(it.length() - 8) }
            check(!ArchiveVault.encryptedSnapshotDigest(staged).contentEquals(fingerprint))
            check(runCatching { vault.readAttachment(staged, attachmentId) { it.read() } }.isFailure)
            check(runCatching {
                vault.stage(protected, UUID.randomUUID()) {
                    manifest { it.write(message); error("Synthetic interruption") }
                }
            }.isFailure)
            check(protected.listFiles()!!.single() == staged.directory)
            check(attachment.length() == (1100 * 1024).toLong())
            check(secondAttachment.readText() == "Other synthetic attachment")
            println("Vault encryption assertions passed. JVM password enrollment: $enrollmentMillis ms. Unlock: $unlockMillis ms.")
        }
    } finally {
        password.fill(0)
        wrongPassword.fill(0)
        check(root.deleteRecursively())
    }
}
