// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

package com.openviu.tv

import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.wifi.WifiInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.Looper

/** Estado de la red (para el icono de Wi-Fi) y de la memoria (botón "Liberar memoria"). */
class SystemStatus(private val context: Context, private val onNetwork: (Map<String, Any?>) -> Unit) {

    private val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
    private val am = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
    private val main = Handler(Looper.getMainLooper())

    private val callback = object : ConnectivityManager.NetworkCallback() {
        override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) = push()
        override fun onLost(network: Network) = push()
        override fun onAvailable(network: Network) = push()
    }

    fun start() {
        if (Build.VERSION.SDK_INT >= 26) cm.registerDefaultNetworkCallback(callback, main)
        else cm.registerDefaultNetworkCallback(callback)
    }

    fun stop() {
        try {
            cm.unregisterNetworkCallback(callback)
        } catch (_: IllegalArgumentException) {
        }
    }

    private fun push() {
        main.post { onNetwork(network()) }
    }

    /** {type: wifi|ethernet|none, level: 0..4, internet: bool} */
    fun network(): Map<String, Any?> {
        val caps = cm.getNetworkCapabilities(cm.activeNetwork)
            ?: return mapOf("type" to "none", "level" to 0, "internet" to false)
        val internet = caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
        return when {
            caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) ->
                mapOf("type" to "ethernet", "level" to 4, "internet" to internet)
            caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> {
                val wm = context.applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                val rssi = (if (Build.VERSION.SDK_INT >= 29) caps.transportInfo as? WifiInfo else null)?.rssi
                    ?: @Suppress("DEPRECATION") wm.connectionInfo.rssi
                val level = if (Build.VERSION.SDK_INT >= 30) {
                    wm.calculateSignalLevel(rssi) * 4 / maxOf(1, wm.maxSignalLevel)
                } else {
                    @Suppress("DEPRECATION") WifiManager.calculateSignalLevel(rssi, 5)
                }
                mapOf("type" to "wifi", "level" to level.coerceIn(0, 4), "internet" to internet)
            }
            else -> mapOf("type" to "other", "level" to 4, "internet" to internet)
        }
    }

    /** {total, available} en bytes. */
    fun memory(): Map<String, Any?> {
        val info = ActivityManager.MemoryInfo().also { am.getMemoryInfo(it) }
        return mapOf("total" to info.totalMem, "available" to info.availMem)
    }

    /**
     * Cierra en segundo plano las apps instaladas que no se están usando (Android solo
     * deja matar procesos en segundo plano: lo que está en pantalla o sonando no se toca).
     * Devuelve la memoria ganada en bytes.
     */
    fun freeMemory(): Long {
        val before = memory()["available"] as Long
        val pm = context.packageManager
        val launchable = pm.queryIntentActivities(Intent(Intent.ACTION_MAIN), 0)
            .map { it.activityInfo.packageName }
            .toSet()
        for (pkg in launchable) {
            if (pkg != context.packageName) am.killBackgroundProcesses(pkg)
        }
        Thread.sleep(600) // dar tiempo al sistema a recuperar la memoria
        return (memory()["available"] as Long) - before
    }
}
