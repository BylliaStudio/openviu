// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

package com.openviu.tv

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.media.MediaMetadata
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.os.Handler
import android.os.Looper
import android.util.Log
import java.io.ByteArrayOutputStream

/**
 * "Reproduciendo ahora": sigue la sesión multimedia más relevante (la que está sonando, o
 * si no la última pausada) y avisa a Flutter con [onChange] cada vez que cambia.
 */
class MediaBridge(private val context: Context, private val onChange: (Map<String, Any?>?) -> Unit) {

    private val msm = context.getSystemService(Context.MEDIA_SESSION_SERVICE) as MediaSessionManager
    private val listener = ComponentName(context, MediaListener::class.java)
    private val main = Handler(Looper.getMainLooper())
    private var current: MediaController? = null
    private var lastArtKey: Any? = null
    private var lastArt: ByteArray? = null

    /** false si falta el permiso de notificaciones (ver [MediaListener]). */
    var available = false
        private set

    private val sessionsListener = MediaSessionManager.OnActiveSessionsChangedListener { list ->
        pick(list ?: emptyList())
    }

    private val callback = object : MediaController.Callback() {
        override fun onMetadataChanged(metadata: MediaMetadata?) = push()
        override fun onPlaybackStateChanged(state: PlaybackState?) = push()
        override fun onSessionDestroyed() = pick(sessions())
    }

    fun start() {
        try {
            msm.addOnActiveSessionsChangedListener(sessionsListener, listener, main)
            available = true
            pick(sessions())
        } catch (e: SecurityException) {
            available = false
            Log.i(TAG, "Sin permiso de notificaciones: no hay 'Reproduciendo ahora'")
        }
    }

    fun stop() {
        if (available) msm.removeOnActiveSessionsChangedListener(sessionsListener)
        current?.unregisterCallback(callback)
        current = null
    }

    private fun sessions(): List<MediaController> = try {
        msm.getActiveSessions(listener)
    } catch (e: SecurityException) {
        emptyList()
    }

    private fun pick(list: List<MediaController>) {
        val best = list.firstOrNull { it.playbackState?.state == PlaybackState.STATE_PLAYING }
            ?: list.firstOrNull { it.metadata != null }
        if (best?.sessionToken != current?.sessionToken) {
            current?.unregisterCallback(callback)
            current = best
            best?.registerCallback(callback, main)
        }
        push()
    }

    fun snapshot(): Map<String, Any?>? {
        val c = current ?: return null
        val md = c.metadata ?: return null
        val title = md.getString(MediaMetadata.METADATA_KEY_TITLE)
            ?: md.getString(MediaMetadata.METADATA_KEY_DISPLAY_TITLE) ?: return null
        val state = c.playbackState
        return mapOf(
            "packageName" to c.packageName,
            "appLabel" to appLabel(c.packageName),
            "title" to title,
            "subtitle" to (md.getString(MediaMetadata.METADATA_KEY_ARTIST)
                ?: md.getString(MediaMetadata.METADATA_KEY_DISPLAY_SUBTITLE)
                ?: md.getString(MediaMetadata.METADATA_KEY_ALBUM)),
            "playing" to (state?.state == PlaybackState.STATE_PLAYING),
            "position" to (state?.position ?: 0L),
            "duration" to md.getLong(MediaMetadata.METADATA_KEY_DURATION),
            "art" to art(md),
        )
    }

    private fun push() = onChange(snapshot())

    /** Carátula en JPEG pequeño; solo se recodifica si cambia la imagen. */
    private fun art(md: MediaMetadata): ByteArray? {
        val bmp = md.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART)
            ?: md.getBitmap(MediaMetadata.METADATA_KEY_ART)
            ?: md.getBitmap(MediaMetadata.METADATA_KEY_DISPLAY_ICON)
            ?: return null
        if (bmp === lastArtKey) return lastArt
        val scale = minOf(1f, 640f / maxOf(bmp.width, bmp.height))
        val small = if (scale < 1f) {
            Bitmap.createScaledBitmap(bmp, (bmp.width * scale).toInt(), (bmp.height * scale).toInt(), true)
        } else bmp
        lastArt = ByteArrayOutputStream().use {
            small.compress(Bitmap.CompressFormat.JPEG, 85, it)
            it.toByteArray()
        }
        lastArtKey = bmp
        return lastArt
    }

    private fun appLabel(pkg: String): String = try {
        val pm = context.packageManager
        pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
    } catch (e: PackageManager.NameNotFoundException) {
        pkg
    }

    /** play_pause | next | previous */
    fun control(action: String): Boolean {
        val t = current?.transportControls ?: return false
        when (action) {
            "play_pause" -> if (current?.playbackState?.state == PlaybackState.STATE_PLAYING) t.pause() else t.play()
            "next" -> t.skipToNext()
            "previous" -> t.skipToPrevious()
            else -> return false
        }
        return true
    }

    companion object {
        private const val TAG = "Openviu"
    }
}
