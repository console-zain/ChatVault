package com.example.chat_vault

import android.app.Activity
import android.app.AlertDialog
import android.graphics.Bitmap
import android.graphics.Color
import android.media.MediaMetadataRetriever
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.MediaController
import android.widget.VideoView
import java.io.ByteArrayOutputStream
import java.io.File

internal fun archiveVideoThumbnail(file: File): ByteArray? {
    val retriever = MediaMetadataRetriever()
    try {
        retriever.setDataSource(file.absolutePath)
        val frame = if (Build.VERSION.SDK_INT >= 27) {
            retriever.getScaledFrameAtTime(-1, MediaMetadataRetriever.OPTION_CLOSEST_SYNC, 320, 180)
        } else {
            val width = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toLongOrNull() ?: return null
            val height = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toLongOrNull() ?: return null
            if (width !in 1..1920 || height !in 1..1920 || width * height > 2_073_600) return null
            retriever.getFrameAtTime(-1, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
        } ?: return null
        val scale = minOf(1f, 320f / frame.width, 180f / frame.height)
        val thumbnail = Bitmap.createScaledBitmap(
            frame, (frame.width * scale).toInt().coerceAtLeast(1),
            (frame.height * scale).toInt().coerceAtLeast(1), true,
        )
        return try {
            val output = ByteArrayOutputStream()
            if (thumbnail.compress(Bitmap.CompressFormat.JPEG, 80, output)) output.toByteArray() else null
        } finally {
            if (thumbnail !== frame) thumbnail.recycle()
            frame.recycle()
        }
    } finally {
        retriever.release()
    }
}

class ArchiveVideoActivity : Activity() {
    private lateinit var video: VideoView
    private lateinit var controls: MediaController
    private var securePlayback = false
    private var resumed = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val uri = intent.data ?: run { finish(); return }
        securePlayback = intent.getBooleanExtra("protected", false)
        if (securePlayback) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.BLACK)
            fitsSystemWindows = true
        }
        val toolbar = LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            addView(Button(context).apply {
                text = "Close"
                setOnClickListener { finish() }
            })
        }
        root.addView(toolbar)
        video = VideoView(this).apply { contentDescription = "Video" }
        val frame = FrameLayout(this).apply {
            addView(video, FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT, Gravity.CENTER,
            ))
        }
        root.addView(frame, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f,
        ))
        setContentView(root)
        controls = MediaController(this, false)
        video.setMediaController(controls)
        video.setOnPreparedListener {
            if (resumed) {
                video.start()
                controls.show()
            }
        }
        video.setOnErrorListener { _, _, _ ->
            if (resumed) AlertDialog.Builder(this)
                .setMessage("This phone could not play the video.")
                .setPositiveButton("Close") { _, _ -> finish() }
                .show()
            true
        }
        video.setVideoURI(uri)
    }

    override fun onResume() {
        super.onResume()
        resumed = true
    }

    override fun onPause() {
        resumed = false
        if (::video.isInitialized) video.pause()
        if (securePlayback) finish()
        super.onPause()
    }

    override fun onDestroy() {
        if (::controls.isInitialized) controls.hide()
        if (::video.isInitialized) video.stopPlayback()
        super.onDestroy()
    }
}
