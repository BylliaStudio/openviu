// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

package com.openviu.tv

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool

/**
 * Sonidos de la interfaz (res/raw, generados con tools/generate_ui_sounds.py), en varios
 * estilos: glass, bubble, click, minimal. SoundPool los tiene ya decodificados en memoria:
 * suenan al instante. (Las referencias R.raw van escritas a mano para que el empaquetado
 * de la versión final no las quite por "no usadas".)
 */
class UiSounds(context: Context) {

    private val pool = SoundPool.Builder()
        .setMaxStreams(4)
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build(),
        )
        .build()

    private val raw = mapOf(
        "glass/move" to R.raw.ui_glass_move,
        "glass/select" to R.raw.ui_glass_select,
        "glass/open" to R.raw.ui_glass_open,
        "glass/close" to R.raw.ui_glass_close,
        "bubble/move" to R.raw.ui_bubble_move,
        "bubble/select" to R.raw.ui_bubble_select,
        "bubble/open" to R.raw.ui_bubble_open,
        "bubble/close" to R.raw.ui_bubble_close,
        "click/move" to R.raw.ui_click_move,
        "click/select" to R.raw.ui_click_select,
        "click/open" to R.raw.ui_click_open,
        "click/close" to R.raw.ui_click_close,
        "minimal/move" to R.raw.ui_minimal_move,
        "minimal/select" to R.raw.ui_minimal_select,
        "minimal/open" to R.raw.ui_minimal_open,
        "minimal/close" to R.raw.ui_minimal_close,
    )

    private val ids = raw.mapValues { (_, res) -> pool.load(context, res, 1) }

    /** [volume] 0..1. Devuelve false si el sonido no existe o aún no se ha cargado. */
    fun play(pack: String, name: String, volume: Float): Boolean {
        val id = ids["$pack/$name"] ?: ids["glass/$name"] ?: return false
        val v = volume.coerceIn(0f, 1f)
        return pool.play(id, v, v, 1, 0, 1f) != 0
    }

    fun release() = pool.release()
}
