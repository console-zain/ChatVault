package com.example.chat_vault

import android.content.Context
import android.util.AtomicFile
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.File
import java.io.FileNotFoundException
import java.security.GeneralSecurityException

internal class ArchiveVaultCredentials(
    context: Context,
    private val nowMillis: () -> Long = System::currentTimeMillis,
) {
    private val file = AtomicFile(File(context.noBackupFilesDir, "chatvault-password.v1"))

    fun isEnrolled(): Boolean = synchronized(access) { readState() != null }

    fun reset() = synchronized(access) {
        file.delete()
        check(!file.baseFile.exists())
        check(readState() == null)
    }

    fun enroll(password: ByteArray): ArchiveVault = synchronized(access) {
        check(readState() == null)
        val enrollment = ArchiveVault.enroll(password)
        try {
            save(State(enrollment.passwordRecord, 0, 0))
            enrollment.vault
        } catch (failure: Exception) {
            enrollment.vault.close()
            throw failure
        }
    }

    fun unlock(password: ByteArray): ArchiveVault = synchronized(access) {
        val state = checkNotNull(readState())
        val remaining = (state.retryAt - nowMillis()).coerceAtMost(MAX_DELAY_MS)
        if (remaining > 0L) throw RetryLater(remaining)
        val vault = try {
            ArchiveVault.unlock(password, state.password)
        } catch (failure: GeneralSecurityException) {
            val failures = (state.failures + 1).coerceAtMost(MAX_FAILURES)
            val delay = if (failures < 5) 0L else (1L shl (failures - 5)) * 1000L
            save(State(state.password, failures, if (delay == 0L) 0L else nowMillis() + delay))
            throw failure
        }
        try {
            if (state.failures > 0) save(State(state.password, 0, 0))
            vault
        } catch (failure: Exception) {
            vault.close()
            throw failure
        }
    }

    private data class State(val password: ByteArray, val failures: Int, val retryAt: Long)

    internal class RetryLater(val milliseconds: Long) : IllegalStateException("Vault password retry delayed")

    private fun readState(): State? {
        val stream = try {
            file.openRead()
        } catch (missing: FileNotFoundException) {
            if (file.baseFile.exists()) throw missing
            return null
        }
        return DataInputStream(stream).use { input ->
            require(input.readInt() == FORMAT)
            val failures = input.readUnsignedByte()
            val retryAt = input.readLong()
            require(failures <= MAX_FAILURES && retryAt >= 0L)
            val record = ByteArray(ArchiveVault.PASSWORD_RECORD_BYTES)
            input.readFully(record)
            require(input.read() == -1)
            State(record, failures, retryAt)
        }
    }

    private fun save(state: State) {
        val stream = file.startWrite()
        try {
            DataOutputStream(stream).apply {
                writeInt(FORMAT)
                writeByte(state.failures)
                writeLong(state.retryAt)
                write(state.password)
                flush()
            }
            file.finishWrite(stream)
        } catch (failure: Exception) {
            file.failWrite(stream)
            throw failure
        }
        val persisted = checkNotNull(readState())
        check(persisted.password.contentEquals(state.password) &&
            persisted.failures == state.failures && persisted.retryAt == state.retryAt)
    }

    private companion object {
        const val FORMAT = 0x43564331
        const val MAX_FAILURES = 10
        const val MAX_DELAY_MS = 32_000L
        val access = Any()
    }
}
