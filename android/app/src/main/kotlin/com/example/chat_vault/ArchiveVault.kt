package com.example.chat_vault

import com.google.crypto.tink.Aead
import com.google.crypto.tink.KeysetHandle
import com.google.crypto.tink.RegistryConfiguration
import com.google.crypto.tink.StreamingAead
import com.google.crypto.tink.TinkProtoKeysetFormat
import com.google.crypto.tink.streamingaead.PredefinedStreamingAeadParameters
import com.google.crypto.tink.streamingaead.StreamingAeadConfig
import org.bouncycastle.crypto.generators.Argon2BytesGenerator
import org.bouncycastle.crypto.params.Argon2Parameters
import java.io.Closeable
import java.io.DataOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.FilterOutputStream
import java.io.InputStream
import java.io.OutputStream
import java.security.DigestOutputStream
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

internal class ArchiveVault private constructor(private val vaultKey: ByteArray) : Closeable {
    data class Enrollment(val passwordRecord: ByteArray, val vault: ArchiveVault)

    @ConsistentCopyVisibility
    data class Snapshot internal constructor(
        val directory: File,
        val conversation: UUID,
        val generation: UUID,
    )

    private var closed = false

    @Synchronized
    fun stage(
        root: File,
        conversation: UUID,
        write: SnapshotWriter.() -> Unit,
    ): Snapshot {
        check(!closed)
        val canonicalRoot = root.canonicalFile
        check(canonicalRoot.isDirectory || canonicalRoot.mkdirs())
        val generation = UUID.randomUUID()
        val directory = File(canonicalRoot, "$generation.pending")
        check(directory.mkdir())
        val snapshot = Snapshot(directory, conversation, generation)
        try {
            StreamingAeadConfig.register()
            val keyset = KeysetHandle.generateNew(PredefinedStreamingAeadParameters.AES128_GCM_HKDF_1MB)
            val wrapped = TinkProtoKeysetFormat.serializeEncryptedKeyset(
                keyset, VaultAead(vaultKey), aad(snapshot, KEYSET),
            )
            FileOutputStream(File(directory, KEYSET)).use { output ->
                output.write(wrapped)
                output.fd.sync()
            }
            val writer = SnapshotWriter(snapshot, keyset.streaming())
            writer.write()
            writer.verify(openKeyset(snapshot))
            return snapshot
        } catch (error: Throwable) {
            if (!directory.deleteRecursively()) {
                error.addSuppressed(java.io.IOException("Could not discard the encrypted staging directory"))
            }
            throw error
        }
    }

    @Synchronized
    fun <T> readManifest(
        snapshot: Snapshot,
        maxBytes: Long = MAX_SNAPSHOT_BYTES,
        read: (InputStream) -> T,
    ): T = readObject(snapshot, MANIFEST, minOf(maxBytes, MAX_SNAPSHOT_BYTES), read)

    @Synchronized
    fun <T> readAttachment(snapshot: Snapshot, id: UUID, read: (InputStream) -> T): T =
        readObject(snapshot, attachmentName(id), MAX_ATTACHMENT_BYTES, read)

    private fun <T> readObject(
        snapshot: Snapshot, name: String, limit: Long, read: (InputStream) -> T,
    ): T {
        val streaming = openKeyset(snapshot)
        val file = objectFile(snapshot, name)
        require(file.length() in 1..(limit + ENCRYPTION_OVERHEAD))
        file.inputStream().buffered().use { source ->
            streaming.newDecryptingStream(source, aad(snapshot, name)).use { decrypted ->
                val bounded = BoundedInput(decrypted, limit)
                val value = read(bounded)
                // The reader can stop early. Authenticate the final segment before returning its result.
                val buffer = ByteArray(8192)
                while (bounded.read(buffer) != -1) { /* authenticate the remaining bytes */ }
                return value
            }
        }
    }

    private fun openKeyset(snapshot: Snapshot): StreamingAead {
        check(!closed)
        StreamingAeadConfig.register()
        val file = objectFile(snapshot, KEYSET)
        require(file.length() in 1..4096)
        return TinkProtoKeysetFormat.parseEncryptedKeyset(
            file.readBytes(), VaultAead(vaultKey), aad(snapshot, KEYSET),
        ).streaming()
    }

    private fun KeysetHandle.streaming(): StreamingAead =
        getPrimitive(RegistryConfiguration.get(), StreamingAead::class.java)

    @Synchronized
    override fun close() {
        vaultKey.fill(0)
        closed = true
    }

    internal class SnapshotWriter internal constructor(
        private val snapshot: Snapshot,
        private val streaming: StreamingAead,
    ) {
        private val expected = linkedMapOf<String, ByteArray>()
        private var total = 0L

        fun manifest(write: (OutputStream) -> Unit) =
            emit(MANIFEST, MAX_SNAPSHOT_BYTES, write)

        fun attachment(id: UUID, source: File) {
            require(source.isFile && source.length() in 1..MAX_ATTACHMENT_BYTES)
            emit(attachmentName(id), MAX_ATTACHMENT_BYTES) { sink ->
                source.inputStream().use { original -> original.copyTo(sink) }
            }
        }

        private fun emit(name: String, limit: Long, write: (OutputStream) -> Unit) {
            check(name !in expected)
            val digest = MessageDigest.getInstance("SHA-256")
            FileOutputStream(File(snapshot.directory, name)).use { file ->
                val keepOpen = object : FilterOutputStream(file) {
                    override fun write(bytes: ByteArray, offset: Int, length: Int) =
                        out.write(bytes, offset, length)
                    override fun close() = flush()
                }
                streaming.newEncryptingStream(keepOpen, aad(snapshot, name)).use { encrypted ->
                    val bounded = BoundedOutput(DigestOutputStream(encrypted, digest), minOf(limit, MAX_SNAPSHOT_BYTES - total))
                    write(bounded)
                    require(bounded.size > 0)
                    total += bounded.size
                }
                file.fd.sync()
            }
            expected[name] = digest.digest()
        }

        internal fun verify(restored: StreamingAead) {
            check(MANIFEST in expected)
            val buffer = ByteArray(8192)
            for ((name, original) in expected) {
                val digest = MessageDigest.getInstance("SHA-256")
                objectFile(snapshot, name).inputStream().buffered().use { source ->
                    restored.newDecryptingStream(source, aad(snapshot, name)).use { input ->
                        while (true) {
                            val count = input.read(buffer)
                            if (count < 0) break
                            digest.update(buffer, 0, count)
                        }
                    }
                }
                check(MessageDigest.isEqual(original, digest.digest()))
            }
        }
    }

    private class BoundedInput(private val source: InputStream, private val limit: Long) : InputStream() {
        private var count = 0L
        override fun read(): Int = source.read().also { if (it != -1) require(++count <= limit) }
        override fun read(bytes: ByteArray, offset: Int, length: Int): Int =
            source.read(bytes, offset, length).also {
                if (it > 0) {
                    count += it
                    require(count <= limit)
                }
            }
    }

    private class BoundedOutput(output: OutputStream, private val limit: Long) : FilterOutputStream(output) {
        var size = 0L
            private set

        override fun write(value: Int) {
            require(++size <= limit)
            out.write(value)
        }

        override fun write(bytes: ByteArray, offset: Int, length: Int) {
            size += length
            require(size <= limit)
            out.write(bytes, offset, length)
        }

        override fun close() = flush()
    }

    private class VaultAead(private val key: ByteArray) : Aead {
        override fun encrypt(plaintext: ByteArray, associatedData: ByteArray): ByteArray {
            val nonce = randomBytes(NONCE_BYTES)
            return nonce + cipher(Cipher.ENCRYPT_MODE, nonce, associatedData).doFinal(plaintext)
        }

        override fun decrypt(ciphertext: ByteArray, associatedData: ByteArray): ByteArray {
            require(ciphertext.size >= NONCE_BYTES + 16)
            val nonce = ciphertext.copyOfRange(0, NONCE_BYTES)
            return cipher(Cipher.DECRYPT_MODE, nonce, associatedData)
                .doFinal(ciphertext, NONCE_BYTES, ciphertext.size - NONCE_BYTES)
        }

        private fun cipher(mode: Int, nonce: ByteArray, aad: ByteArray): Cipher =
            Cipher.getInstance("AES/GCM/NoPadding").apply {
                init(mode, SecretKeySpec(key, "AES"), GCMParameterSpec(128, nonce))
                updateAAD(aad)
            }
    }

    companion object {
        private const val MAX_SNAPSHOT_BYTES = 256L * 1024 * 1024
        private const val MAX_ATTACHMENT_BYTES = 24L * 1024 * 1024
        private const val ENCRYPTION_OVERHEAD = 8192L
        private const val SALT_BYTES = 16
        private const val KEY_BYTES = 32
        private const val NONCE_BYTES = 12
        const val PASSWORD_RECORD_BYTES = 4 + SALT_BYTES + NONCE_BYTES + KEY_BYTES + 16
        private const val KEYSET = "keyset.cv"
        private const val MANIFEST = "manifest.cv"
        private val passwordFormat = "CVP1".toByteArray(Charsets.US_ASCII)
        private val random = SecureRandom()

        fun enroll(password: ByteArray): Enrollment {
            val salt = randomBytes(SALT_BYTES)
            val header = passwordFormat + salt
            val wrapping = passwordKey(password, salt)
            val key = randomBytes(KEY_BYTES)
            return try {
                Enrollment(header + VaultAead(wrapping).encrypt(key, header), ArchiveVault(key))
            } catch (error: Throwable) {
                key.fill(0)
                throw error
            } finally {
                wrapping.fill(0)
            }
        }

        fun unlock(password: ByteArray, record: ByteArray): ArchiveVault {
            val headerLength = passwordFormat.size + SALT_BYTES
            require(record.size == PASSWORD_RECORD_BYTES)
            require(record.copyOfRange(0, passwordFormat.size).contentEquals(passwordFormat))
            val header = record.copyOfRange(0, headerLength)
            val wrapping = passwordKey(password, header.copyOfRange(passwordFormat.size, headerLength))
            return try {
                ArchiveVault(VaultAead(wrapping).decrypt(record.copyOfRange(headerLength, record.size), header))
            } finally {
                wrapping.fill(0)
            }
        }

        private fun passwordKey(password: ByteArray, salt: ByteArray): ByteArray {
            require(password.isNotEmpty() && password.size <= 1024)
            val parameters = Argon2Parameters.Builder(Argon2Parameters.ARGON2_id)
                .withVersion(Argon2Parameters.ARGON2_VERSION_13)
                .withMemoryAsKB(64 * 1024)
                .withIterations(3)
                .withParallelism(4)
                .withSalt(salt)
                .build()
            return ByteArray(KEY_BYTES).also {
                Argon2BytesGenerator().apply { init(parameters) }.generateBytes(password, it)
            }
        }

        fun encryptedSnapshotDigest(snapshot: Snapshot): ByteArray {
            val directory = snapshot.directory.canonicalFile
            val names = requireNotNull(directory.list()).sorted()
            require(names.size in 2..10_000 && KEYSET in names && MANIFEST in names)
            val digest = MessageDigest.getInstance("SHA-256")
            val sink = object : OutputStream() {
                override fun write(value: Int) = Unit
                override fun write(bytes: ByteArray, offset: Int, length: Int) = Unit
            }
            val buffer = ByteArray(8192)
            var total = 0L
            DataOutputStream(DigestOutputStream(sink, digest)).use { hash ->
                for (name in names) {
                    require(name == KEYSET || name == MANIFEST || name.endsWith(".cv") &&
                        UUID.fromString(name.removeSuffix(".cv")).toString() + ".cv" == name)
                    val file = objectFile(snapshot, name)
                    val size = file.length()
                    require(size in 1..(MAX_SNAPSHOT_BYTES + ENCRYPTION_OVERHEAD))
                    total += size
                    require(total <= MAX_SNAPSHOT_BYTES + names.size * ENCRYPTION_OVERHEAD)
                    hash.writeUTF(name)
                    hash.writeLong(size)
                    var remaining = size
                    file.inputStream().use { input ->
                        while (remaining > 0) {
                            val read = input.read(buffer, 0, minOf(remaining, buffer.size.toLong()).toInt())
                            check(read > 0)
                            hash.write(buffer, 0, read)
                            remaining -= read
                        }
                        check(input.read() == -1)
                    }
                }
            }
            return digest.digest()
        }

        private fun randomBytes(size: Int): ByteArray = ByteArray(size).also(random::nextBytes)

        private fun attachmentName(id: UUID): String = "$id.cv"

        private fun aad(snapshot: Snapshot, name: String): ByteArray =
            "ChatVault/v1/${snapshot.conversation}/${snapshot.generation}/$name".toByteArray(Charsets.UTF_8)

        private fun objectFile(snapshot: Snapshot, name: String): File {
            val directory = snapshot.directory.canonicalFile
            require(directory.name == "${snapshot.generation}.pending" || directory.name == "${snapshot.generation}.vault")
            val file = File(directory, name)
            require(file.canonicalFile == file && file.isFile)
            return file
        }
    }
}
