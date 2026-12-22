// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

package com.openviu.tv

import android.app.Activity
import android.app.Dialog
import android.graphics.Color
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Gravity
import android.view.KeyEvent
import android.view.SurfaceView
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.TextView
import androidx.media3.common.AudioAttributes
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.VideoSize
import androidx.media3.datasource.okhttp.OkHttpDataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.hls.HlsMediaSource
import okhttp3.Dns
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.IOException
import java.net.InetAddress
import java.net.UnknownHostException
import java.util.concurrent.TimeUnit
import kotlin.math.roundToInt

/** Vídeo en SurfaceView, sin copiar fotogramas a Flutter ni salir de la app. */
class LivePlayer(
    private val activity: Activity,
    private val title: String,
    private val complete: (String) -> Unit,
) : Player.Listener {
    private val dialog = Dialog(activity, android.R.style.Theme_Material_NoActionBar_Fullscreen)
    private val frame = FrameLayout(activity)
    private val surface = SurfaceView(activity)
    private val info = TextView(activity)
    private val handler = Handler(Looper.getMainLooper())
    private var player: ExoPlayer? = null
    private var result = "cancel"
    private var finished = false
    private var catchUps = 0
    private val timeout = Runnable { finish(failure()) }
    private val hideInfo = Runnable { info.visibility = View.GONE }

    fun play(url: String) {
        try {
            frame.setBackgroundColor(Color.BLACK)
            frame.addView(surface, FrameLayout.LayoutParams(-1, -1, Gravity.CENTER))
            info.apply {
                setTextColor(Color.WHITE)
                setBackgroundColor(0xDB0C1420.toInt())
                textSize = 17f
                val pad = (resources.displayMetrics.density * 17).toInt()
                setPadding(pad * 2, pad, pad * 2, pad)
            }
            frame.addView(info, FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM))
            dialog.setContentView(frame)
            dialog.window?.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            dialog.setOnDismissListener { release() }
            dialog.setOnKeyListener { _, code, event ->
                when (code) {
                    KeyEvent.KEYCODE_DPAD_RIGHT, KeyEvent.KEYCODE_CHANNEL_UP,
                    KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_CHANNEL_DOWN -> {
                        if (event.action == KeyEvent.ACTION_UP) {
                            finish(if (code == KeyEvent.KEYCODE_DPAD_RIGHT ||
                                code == KeyEvent.KEYCODE_CHANNEL_UP) "next" else "previous")
                        }
                        true
                    }
                    KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_ENTER,
                    KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, KeyEvent.KEYCODE_MEDIA_PLAY,
                    KeyEvent.KEYCODE_MEDIA_PAUSE -> {
                        if (event.action == KeyEvent.ACTION_UP) player?.let {
                            catchUps = 0
                            it.playWhenReady = when (code) {
                                KeyEvent.KEYCODE_MEDIA_PLAY -> true
                                KeyEvent.KEYCODE_MEDIA_PAUSE -> false
                                else -> !it.playWhenReady
                            }
                            showPlaying()
                        }
                        true
                    }
                    else -> false
                }
            }
            dialog.show()
            showInfo("Conectando…", false)
            val item = MediaItem.Builder().setUri(url).setMimeType(MimeTypes.APPLICATION_M3U8).build()
            val source = HlsMediaSource.Factory(OkHttpDataSource.Factory(client)).createMediaSource(item)
            val load = DefaultLoadControl.Builder()
                .setBufferDurationsMs(5000, 18000, 1200, 2500)
                .setTargetBufferBytes(16 * 1024 * 1024).build()
            val exo = ExoPlayer.Builder(activity).setLoadControl(load).build()
            player = exo
            exo.setAudioAttributes(AudioAttributes.DEFAULT, true)
            exo.setVideoSurfaceView(surface)
            exo.addListener(this)
            exo.setMediaSource(source)
            exo.prepare()
            exo.play()
            handler.postDelayed(timeout, 16000)
        } catch (_: Exception) {
            finish("error")
        }
    }

    private fun showInfo(state: String, hide: Boolean) {
        info.text = "$title     ·     $state       |       ← →  Canal      OK  Pausa      Atrás  Lista"
        info.visibility = View.VISIBLE
        handler.removeCallbacks(hideInfo)
        if (hide) handler.postDelayed(hideInfo, 3400)
    }

    private fun showPlaying() {
        val playing = player?.playWhenReady == true
        showInfo(if (playing) "En directo" else "En pausa", playing)
    }

    override fun onVideoSizeChanged(videoSize: VideoSize) {
        if (videoSize.height == 0 || videoSize.width == 0) return
        val ratio = videoSize.width * videoSize.pixelWidthHeightRatio / videoSize.height
        frame.post {
            if (finished || frame.width <= 0) return@post
            val w = minOf(frame.width, (frame.height * ratio).roundToInt())
            surface.layoutParams = FrameLayout.LayoutParams(w, (w / ratio).roundToInt(), Gravity.CENTER)
        }
    }

    override fun onRenderedFirstFrame() {
        Log.i("Openviu", "TV abierta: primer fotograma")
        result = "played"
        handler.removeCallbacks(timeout)
        showPlaying()
    }

    override fun onPlaybackStateChanged(state: Int) {
        if (state == Player.STATE_ENDED) finish(result)
        if (result != "played") return
        if (state == Player.STATE_BUFFERING) {
            showInfo("Reconectando…", false)
            handler.removeCallbacks(timeout)
            handler.postDelayed(timeout, 16000)
        } else if (state == Player.STATE_READY) {
            handler.removeCallbacks(timeout)
            showPlaying()
        }
    }

    override fun onPlayerError(error: PlaybackException) {
        Log.i("Openviu", "TV abierta: ${error.errorCodeName}")
        // Tras una pausa larga la emisora ya no guarda ese punto: volver al directo.
        if (error.errorCode == PlaybackException.ERROR_CODE_BEHIND_LIVE_WINDOW && catchUps++ < 3) {
            player?.run {
                seekToDefaultPosition()
                prepare()
            }
            return
        }
        finish(failure())
    }

    /** Un canal que ya se veía no está caído: es un corte y no se retira de la lista. */
    private fun failure() = if (result == "played") "dropped" else "failed"

    fun dismiss() = finish("cancel")

    private fun finish(value: String) {
        if (finished) return
        result = value
        dialog.dismiss()
        release()
    }

    private fun release() {
        if (finished) return
        finished = true
        handler.removeCallbacksAndMessages(null)
        player?.removeListener(this)
        player?.release()
        player = null
        complete(result)
    }

    companion object {
        // El índice, las redirecciones y los segmentos HLS proceden de terceros.
        // Limitar las conexiones a HTTPS público, también al resolver nombres.
        private fun publicAddress(a: InetAddress): Boolean {
            val b = a.address
            if (a.isAnyLocalAddress || a.isSiteLocalAddress || a.isLinkLocalAddress ||
                a.isLoopbackAddress || a.isMulticastAddress) return false
            if (b.size == 16) return (b[0].toInt() and 0xE0) == 0x20
            val first = b[0].toInt() and 255
            val second = b[1].toInt() and 255
            return first in 1..223 && !(first == 100 && second in 64..127)
        }

        private val client = OkHttpClient.Builder()
            .connectTimeout(6, TimeUnit.SECONDS)
            .readTimeout(10, TimeUnit.SECONDS)
            .followSslRedirects(false)
            .dns(object : Dns {
                override fun lookup(hostname: String): List<InetAddress> =
                    Dns.SYSTEM.lookup(hostname).filter(::publicAddress).ifEmpty { throw UnknownHostException() }
            })
            .addInterceptor { chain ->
                val url = chain.request().url
                if (!url.isHttps || url.port != 443 || url.username.isNotEmpty() ||
                    url.password.isNotEmpty()) throw IOException("Enlace no admitido")
                chain.proceed(chain.request())
            }
            .addNetworkInterceptor { chain ->
                val url = chain.request().url
                if (!url.isHttps || url.port != 443 || url.username.isNotEmpty() ||
                    url.password.isNotEmpty() ||
                    chain.connection()?.route()?.socketAddress?.address?.let(::publicAddress) != true
                ) throw IOException("Redirección no admitida")
                chain.proceed(chain.request())
            }
            .build()

        /** Solo la cabecera de la lista. Un fallo de red nunca equivale a una baja. */
        fun check(url: String): String = try {
            val call = client.newCall(Request.Builder().url(url).build())
            call.timeout().timeout(5, TimeUnit.SECONDS)
            call.execute().use { response ->
                when {
                    response.code == 404 || response.code == 410 -> "gone"
                    response.isSuccessful && response.peekBody(32).string().trimStart().startsWith("#EXTM3U") -> "ok"
                    else -> "unknown"
                }
            }
        } catch (_: Exception) { "unknown" }
    }
}
