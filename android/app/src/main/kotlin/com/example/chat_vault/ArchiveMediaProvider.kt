package com.example.chat_vault

import android.content.ContentProvider
import android.content.ContentValues
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Binder
import android.os.ParcelFileDescriptor
import android.os.Process
import android.provider.OpenableColumns
import java.io.FileNotFoundException

class ArchiveMediaProvider : ContentProvider() {
    private val archive by lazy { ArchiveDatabase(requireNotNull(context).applicationContext) }

    override fun onCreate(): Boolean = true

    private fun resolve(uri: Uri): ArchiveDatabase.MediaFile? {
        val id = uri.pathSegments.singleOrNull() ?: return null
        return runCatching {
            if (Binder.getCallingUid() == Process.myUid()) archive.resolveMedia(id)
            else archive.shareableMedia(id)
        }.getOrNull()
    }

    override fun getType(uri: Uri): String? = resolve(uri)?.mimeType

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        if (mode != "r") throw FileNotFoundException("Attachments are read-only")
        val media = resolve(uri) ?: throw FileNotFoundException("Attachment unavailable")
        return ParcelFileDescriptor.open(media.file, ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun query(
        uri: Uri, projection: Array<out String>?, selection: String?,
        selectionArgs: Array<out String>?, sortOrder: String?,
    ): Cursor? {
        val media = resolve(uri) ?: return null
        val columns = projection?.toList() ?: listOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        return MatrixCursor(columns.toTypedArray(), 1).apply {
            addRow(columns.map { column ->
                when (column) {
                    OpenableColumns.DISPLAY_NAME -> media.name
                    OpenableColumns.SIZE -> media.size
                    else -> null
                }
            })
        }
    }

    override fun insert(uri: Uri, values: ContentValues?): Uri? = throw UnsupportedOperationException()
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int =
        throw UnsupportedOperationException()
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?): Int =
        throw UnsupportedOperationException()
}
