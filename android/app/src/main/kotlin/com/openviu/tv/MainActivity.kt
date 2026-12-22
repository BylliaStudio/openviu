// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

package com.openviu.tv

import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.ResolveInfo
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.media.tv.TvContract
import android.media.tv.TvInputInfo
import android.media.tv.TvInputManager
import android.provider.Settings
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.os.Process
import java.io.ByteArrayOutputStream
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.File
import java.util.concurrent.Executors

/**
 * Lanzador Openviu. Expone a Flutter un canal `openviu/apps` con:
 *  - `listApps`   → [{packageName, label, icon (PNG|null), banner (PNG|null), accent (ARGB)}]
 *  - `launch`     → abre la app por packageName; true si se pudo.
 *  - `openAction` → atajos del sistema: search | wifi | settings | inputs.
 *  - `recentApps` → packageNames usados hace poco (más reciente primero), o null si no
 *                   tenemos el permiso de uso (se da una vez por ADB, ver README.md).
 */
class MainActivity : FlutterActivity() {

    private val io = Executors.newFixedThreadPool(2)
    private val prefs by lazy { getSharedPreferences("openviu", Context.MODE_PRIVATE) }
    private val main = Handler(Looper.getMainLooper())
    private lateinit var channel: MethodChannel
    private val tvInputs by lazy { getSystemService(Context.TV_INPUT_SERVICE) as? TvInputManager }
    private val inputCallback = object : TvInputManager.TvInputCallback() {
        private fun changed() {
            if (::channel.isInitialized) channel.invokeMethod("inputsChanged", null)
        }
        override fun onInputStateChanged(inputId: String, state: Int) = changed()
        override fun onInputAdded(inputId: String) = changed()
        override fun onInputRemoved(inputId: String) = changed()
        override fun onInputUpdated(inputId: String) = changed()
    }

    // Nativo → Flutter: avisos de "Reproduciendo ahora" y de la red.
    private val media by lazy { MediaBridge(this) { channel.invokeMethod("nowPlaying", it) } }
    private val status by lazy { SystemStatus(this) { channel.invokeMethod("network", it) } }
    private val sounds by lazy { UiSounds(this) }
    private var livePlayer: LivePlayer? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        sounds.hashCode() // cargar ya los sonidos: SoundPool los decodifica en segundo plano
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        channel
            .setMethodCallHandler { call, result ->
                fun background(name: String, work: () -> Any?) = io.execute {
                    try {
                        val value = work()
                        main.post { result.success(value) }
                    } catch (e: Exception) {
                        Log.w(TAG, "$name falló", e)
                        main.post { result.error("${name.uppercase()}_FAILED", e.message, null) }
                    }
                }
                when (call.method) {
                    "liveConfig" -> background("liveConfig") {
                        val spanish = java.util.Locale.forLanguageTag("es")
                        mapOf(
                            "file" to File(cacheDir, "live.m3u").absolutePath,
                            "countries" to java.util.Locale.getISOCountries().associateWith {
                                java.util.Locale.forLanguageTag("und-$it").getDisplayCountry(spanish)
                            },
                        )
                    }
                    "checkStream" -> background("checkStream") {
                        LivePlayer.check(call.argument<String>("url").orEmpty())
                    }
                    "playStream" -> {
                        if (isFinishing || isDestroyed || livePlayer != null || !visible) {
                            result.success("cancel")
                        } else {
                            val player = LivePlayer(this, call.argument<String>("title").orEmpty()) {
                                livePlayer = null
                                result.success(it)
                            }
                            livePlayer = player
                            player.play(call.argument<String>("url").orEmpty())
                        }
                    }
                    // Cargar iconos y pasarlos a PNG es lento: fuera del hilo principal.
                    "listApps" -> background("listApps") { listApps(call.argument("known")) }
                    "recentApps" -> background("recentApps") { recentApps() }
                    "appUsage" -> background("appUsage") { appUsage() }
                    // Menú de una app: ficha del sistema y desinstalar (Android confirma).
                    "appInfo" -> result.success(
                        start(
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                                .setData(Uri.parse("package:" + call.argument<String>("packageName"))),
                        ),
                    )
                    "uninstall" -> result.success(
                        start(
                            Intent(Intent.ACTION_DELETE)
                                .setData(Uri.parse("package:" + call.argument<String>("packageName"))),
                        ),
                    )
                    // Preferencias del lanzador (tema, animaciones…), en SharedPreferences.
                    "getPrefs" -> result.success(prefs.all)
                    "setPref" -> {
                        val key = call.argument<String>("key")
                        val editor = prefs.edit()
                        when (val v = call.argument<Any>("value")) {
                            is Boolean -> editor.putBoolean(key, v)
                            is Int -> editor.putInt(key, v)
                            is String -> editor.putString(key, v)
                            null -> editor.remove(key)
                        }
                        editor.apply()
                        result.success(null)
                    }
                    "launch" -> {
                        val pkg = call.argument<String>("packageName")
                        if (pkg == null) result.error("BAD_ARGS", "Falta packageName", null)
                        else result.success(launch(pkg))
                    }
                    "openAction" -> result.success(openAction(call.argument<String>("action") ?: ""))
                    "listInputs" -> background("listInputs") { listInputs() }
                    "openInput" -> result.success(openInput(call.argument<String>("id") ?: ""))
                    // Tarjeta "TV": la antena (TDT), no la última entrada HDMI.
                    "liveTv" -> background("liveTv") { liveTv() }
                    "openLiveTv" -> result.success(openLiveTv())
                    "setupLiveTv" -> result.success(setupLiveTv())
                    "nowPlaying" -> result.success(
                        mapOf("available" to media.available, "item" to media.snapshot()),
                    )
                    "mediaControl" -> result.success(media.control(call.argument<String>("action") ?: ""))
                    "network" -> result.success(status.network())
                    "uptime" -> result.success(android.os.SystemClock.elapsedRealtime())
                    "memory" -> result.success(status.memory())
                    // Sonidos de la interfaz: move | select | open | close.
                    "sfx" -> result.success(
                        sounds.play(
                            call.argument<String>("pack") ?: "glass",
                            call.argument<String>("name") ?: "",
                            (call.argument<Double>("volume") ?: 0.5).toFloat(),
                        ),
                    )
                    "freeMemory" -> background("freeMemory") { status.freeMemory() }
                    // Abrir un enlace (p. ej. plex://…) en una app concreta, o en la que toque.
                    "openUri" -> {
                        val uri = Uri.parse(call.argument<String>("uri") ?: "")
                        val pkg = call.argument<String>("package")
                        val intent = Intent(Intent.ACTION_VIEW, uri)
                        result.success(
                            (pkg != null && start(Intent(intent).setPackage(pkg))) || start(intent),
                        )
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // Saludo al encender: aviso a Flutter cuando la tele sale del reposo.
    private val screenOnReceiver = object : android.content.BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (::channel.isInitialized) channel.invokeMethod("screenOn", null)
        }
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        registerReceiver(screenOnReceiver, android.content.IntentFilter(Intent.ACTION_SCREEN_ON))
    }

    /** `am start -n com.openviu.tv/.MainActivity --ez greet true`: probar el saludo. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        // Home con Openviu ya delante: cerrar el canal, el catálogo o el diálogo abierto.
        if (intent.action == Intent.ACTION_MAIN && intent.hasCategory(Intent.CATEGORY_HOME)) {
            livePlayer?.dismiss()
            if (::channel.isInitialized) channel.invokeMethod("home", null)
        }
        if (intent.getBooleanExtra("greet", false) && ::channel.isInitialized) {
            channel.invokeMethod("screenOn", null)
        }
    }

    private var visible = false

    override fun onStart() {
        super.onStart()
        visible = true
        media.start()
        status.start()
        tvInputs?.registerCallback(inputCallback, main)
    }

    override fun onStop() {
        visible = false
        livePlayer?.dismiss()
        tvInputs?.unregisterCallback(inputCallback)
        media.stop()
        status.stop()
        super.onStop()
    }

    override fun onDestroy() {
        try {
            unregisterReceiver(screenOnReceiver)
        } catch (_: IllegalArgumentException) {
        }
        sounds.release()
        io.shutdown()
        super.onDestroy()
    }

    // ─────────────────────────────── Apps ───────────────────────────────

    /** Apps con actividad de TV (LEANBACK_LAUNCHER) y, de reserva, las de LAUNCHER normal. */
    private fun listApps(known: Map<String, String>?): List<Map<String, Any?>>? {
        val pm = packageManager
        fun query(category: String): List<ResolveInfo> =
            pm.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(category), 0)

        // LEANBACK primero: si una app tiene las dos, nos quedamos con la de TV.
        val byPackage = LinkedHashMap<String, ResolveInfo>()
        for (ri in query(Intent.CATEGORY_LEANBACK_LAUNCHER) + query(Intent.CATEGORY_LAUNCHER)) {
            val pkg = ri.activityInfo.packageName
            if (pkg == packageName) continue // no listarnos a nosotros mismos
            byPackage.putIfAbsent(pkg, ri)
        }

        synchronized(cache) { cache.keys.retainAll(byPackage.keys) } // olvidar desinstaladas
        val t0 = System.currentTimeMillis()
        val lang = resources.configuration.locales[0].toLanguageTag()
        var fromDisk = 0
        var built = 0
        val apps = byPackage.values
            .map { ri ->
                val ai = ri.activityInfo
                // Pasar iconos a PNG es lo caro: solo se repite si la app se actualizó.
                val updated = try {
                    pm.getPackageInfo(ai.packageName, 0).lastUpdateTime
                } catch (e: Exception) {
                    0L
                }
                val revision = "$lang@$updated"
                synchronized(cache) { cache[ai.packageName] }?.takeIf { it["revision"] == revision }
                    ?: readDisk(ai.packageName, updated, lang)?.also {
                        fromDisk++
                        synchronized(cache) { cache[ai.packageName] = it }
                    }
                    ?: run {
                        built++
                        val bannerDrawable = ai.loadBanner(pm) ?: ai.applicationInfo.loadBanner(pm)
                        val banner = bannerDrawable?.let { toBitmap(it, BANNER_W, BANNER_H) }
                        // El icono solo hace falta si no hay banner.
                        val icon = if (banner == null) {
                            ri.loadIcon(pm)?.let { toBitmap(it, ICON_PX, ICON_PX) }
                        } else null
                        mapOf(
                            "packageName" to ai.packageName,
                            "revision" to revision,
                            "label" to ri.loadLabel(pm).toString(),
                            "banner" to banner?.let { png(it) },
                            "icon" to icon?.let { png(it) },
                            "accent" to ((banner ?: icon)?.let { accentOf(it) } ?: DEFAULT_ACCENT),
                        ).also {
                            synchronized(cache) { cache[ai.packageName] = it }
                            writeDisk(ai.packageName, updated, lang, it)
                        }
                    }
            }
            .sortedBy { (it["label"] as String).lowercase() }
            .also {
                Log.i(TAG, "listApps: ${it.size} apps en ${System.currentTimeMillis() - t0} ms " +
                    "(disco $fromDisk, nuevas $built)")
                if (built > 0) pruneDisk(byPackage.keys)
            }
        // Al volver de otra app, no volver a enviar todos los PNG por el canal.
        return apps.takeUnless { known?.size == it.size && it.all { app ->
            known[app["packageName"] as String] == app["revision"]
        } }
    }

    // Caché en disco de las tarjetas (nombre, color e imágenes ya en PNG): al encender la
    // tele no hay que volver a dibujar y comprimir los iconos de todas las apps.
    private val appCacheDir by lazy { File(cacheDir, "apps").apply { mkdirs() } }

    private fun diskFile(pkg: String, updated: Long, lang: String) =
        File(appCacheDir, "$pkg@$updated@$lang.bin")

    private fun readDisk(pkg: String, updated: Long, lang: String): Map<String, Any?>? {
        val f = diskFile(pkg, updated, lang)
        if (!f.exists()) return null
        return try {
            DataInputStream(f.inputStream().buffered()).use { d ->
                fun bytes(): ByteArray? {
                    val n = d.readInt()
                    require(n in -1..1048576)
                    return if (n < 0) null else ByteArray(n).also { d.readFully(it) }
                }
                val label = d.readUTF()
                val accent = d.readInt()
                mapOf(
                    "packageName" to pkg,
                    "revision" to "$lang@$updated",
                    "label" to label,
                    "banner" to bytes(),
                    "icon" to bytes(),
                    "accent" to accent,
                )
            }
        } catch (e: Exception) {
            f.delete()
            null
        }
    }

    private fun writeDisk(pkg: String, updated: Long, lang: String, m: Map<String, Any?>) {
        try {
            // Quitar versiones anteriores de esta app (otra fecha de actualización o idioma).
            appCacheDir.listFiles { f -> f.name.startsWith("$pkg@") }?.forEach { it.delete() }
            DataOutputStream(diskFile(pkg, updated, lang).outputStream().buffered()).use { d ->
                fun bytes(b: ByteArray?) {
                    d.writeInt(b?.size ?: -1)
                    if (b != null) d.write(b)
                }
                d.writeUTF(m["label"] as String)
                d.writeInt(m["accent"] as Int)
                bytes(m["banner"] as ByteArray?)
                bytes(m["icon"] as ByteArray?)
            }
        } catch (e: Exception) {
            Log.w(TAG, "No se pudo guardar la caché de $pkg", e)
        }
    }

    private fun pruneDisk(installed: Set<String>) {
        appCacheDir.listFiles()?.forEach { if (it.name.substringBefore('@') !in installed) it.delete() }
    }

    private val cache = HashMap<String, Map<String, Any?>>()

    private fun launch(pkg: String): Boolean {
        val intent = packageManager.getLeanbackLaunchIntentForPackage(pkg)
            ?: packageManager.getLaunchIntentForPackage(pkg)
            ?: return false
        return start(intent)
    }

    private fun start(intent: Intent): Boolean = try {
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(intent)
        true
    } catch (e: Exception) {
        Log.w(TAG, "No se pudo abrir $intent", e)
        false
    }

    /** Atajos de la barra superior. Cada uno prueba varias formas, de la más específica a la general. */
    // ─────────────────────────────── Entradas HDMI ───────────────────────────────

    /**
     * Puertos HDMI de la tele. Si en un puerto hay un aparato con HDMI-CEC (p. ej. una PS5),
     * Android crea una entrada "hija" con su nombre: devolvemos esa, porque al abrirla la
     * tele manda la orden CEC de cambiar a ese aparato y, si lo permite, lo enciende.
     * [{id, label, device (nombre CEC o null), connected}]
     */
    private fun listInputs(): List<Map<String, Any?>> {
        val tim = getSystemService(Context.TV_INPUT_SERVICE) as? TvInputManager ?: return emptyList()
        val hdmi = tim.tvInputList.filter { it.type == TvInputInfo.TYPE_HDMI }
        val ports = hdmi.filter { it.parentId == null }
        val children = hdmi.filter { it.parentId != null }.groupBy { it.parentId }
        return ports.map { port ->
            val child = children[port.id]?.firstOrNull()
            val label = port.loadCustomLabel(this)?.toString()?.takeIf { it.isNotBlank() }
                ?: port.loadLabel(this).toString()
            mapOf(
                "id" to (child ?: port).id,
                "portId" to port.id,
                "label" to label,
                "device" to child?.loadLabel(this)?.toString(),
                // Esta TCL dice "conectado en reposo" en todos los puertos aunque estén
                // vacíos, así que solo cuenta como detectado: un aparato CEC o señal real.
                "detected" to (child != null ||
                    tim.getInputState(port.id) == TvInputManager.INPUT_STATE_CONNECTED),
            )
        }.also { Log.i(TAG, "listInputs: $it") }
    }

    /**
     * Abre la entrada en la app de TV de TCL. Sin fijar el paquete, Android pregunta
     * "¿Abrir con…?" porque otra app (iptv.app) también acepta este tipo de enlace.
     */
    private fun openInput(id: String): Boolean {
        if (id.isEmpty()) return false
        val uri = TvContract.buildChannelUriForPassthroughInput(id)
        return start(Intent(Intent.ACTION_VIEW, uri).setPackage(TV_APP)) ||
            start(Intent(Intent.ACTION_VIEW, uri))
    }

    // ─────────────────────────────── TV (antena) ───────────────────────────────

    /**
     * Entrada de la antena: la de tipo sintonizador de una app del sistema (en esta TCL,
     * `com.tcl.tvinput/.TunerInputService/HW2`). Se descartan las de apps de terceros
     * (vistas previas de Google TV, SkyShowtime…) y los canales por internet.
     */
    private fun tunerInput(): TvInputInfo? {
        val tim = tvInputs ?: return null
        fun isSystem(pkg: String) = try {
            (packageManager.getApplicationInfo(pkg, 0).flags and
                android.content.pm.ApplicationInfo.FLAG_SYSTEM) != 0
        } catch (e: Exception) {
            false
        }
        return tim.tvInputList
            .filter { it.type == TvInputInfo.TYPE_TUNER && !it.isPassthroughInput }
            .filter { isSystem(it.serviceInfo.packageName) }
            .sortedBy { if (it.id.contains("/HW")) 0 else 1 }
            .firstOrNull()
    }

    /**
     * Canales por internet del fabricante (en TCL, "TCL Channel" / "Live TV":
     * `com.tcl.channelplus/...InputService`). Se ven dentro de la app de TV y no necesitan
     * antena. Es una entrada de una app del sistema que no es HDMI ni el sintonizador.
     */
    private fun internetTvInput(tuner: TvInputInfo?): TvInputInfo? {
        val tim = tvInputs ?: return null
        return tim.tvInputList.firstOrNull { info ->
            !info.isPassthroughInput && info.id != tuner?.id &&
                info.type != TvInputInfo.TYPE_HDMI &&
                info.serviceInfo.packageName.startsWith("com.tcl.")
        }
    }

    /** Ids de los canales guardados de la antena (orden de la lista de canales). */
    private fun tunerChannels(input: TvInputInfo): List<Long> = try {
        contentResolver.query(
            TvContract.buildChannelsUriForInput(input.id),
            arrayOf(TvContract.Channels._ID),
            null,
            null,
            TvContract.Channels.COLUMN_DISPLAY_NUMBER,
        )?.use { c -> List(c.count) { c.moveToPosition(it); c.getLong(0) } } ?: emptyList()
    } catch (e: Exception) {
        Log.w(TAG, "No se pudieron leer los canales", e)
        emptyList()
    }

    /** {input, channels, internet, canSetup} o null si la tele no tiene sintonizador. */
    private fun liveTv(): Map<String, Any?>? {
        val input = tunerInput() ?: return null
        val channels = tunerChannels(input)
        val internet = internetTvInput(input)
        Log.i(TAG, "liveTv: ${input.id} con ${channels.size} canales; internet: ${internet?.id}")
        return mapOf(
            "input" to input.id,
            "channels" to channels.size,
            "internet" to (internet != null),
            "canSetup" to (input.createSetupIntent() != null ||
                Intent("com.tcl.tv.action.CHANNEL_TUNING_FROM_TV").setPackage(TV_APP)
                    .resolveActivity(packageManager) != null),
        )
    }

    /**
     * Abre la app de TV en el primer canal de la antena; sin canales de antena, en los
     * canales por internet del fabricante (TCL Channel). Nunca en la última entrada HDMI.
     */
    private fun openLiveTv(): Boolean {
        val tuner = tunerInput()
        val first = tuner?.let { tunerChannels(it).firstOrNull() }
        val uri = when {
            first != null -> TvContract.buildChannelUri(first)
            else -> internetTvInput(tuner)?.let { TvContract.buildChannelsUriForInput(it.id) }
                ?: return false
        }
        val intent = Intent(Intent.ACTION_VIEW, uri)
        return start(Intent(intent).setPackage(TV_APP)) || start(intent)
    }

    /**
     * Búsqueda de canales. En TCL, su menú de sintonización (la pantalla estándar de
     * Android, `createSetupIntent`, sale vacía en esta tele); en otras marcas, la estándar.
     */
    private fun setupLiveTv(): Boolean =
        start(Intent("com.tcl.tv.action.CHANNEL_TUNING_FROM_TV").setPackage(TV_APP)) ||
            tunerInput()?.createSetupIntent()?.let { start(it) } == true

    private fun openAction(action: String): Boolean = when (action) {
        "search" -> start(Intent(Intent.ACTION_ASSIST)) ||
            start(Intent("android.search.action.GLOBAL_SEARCH"))
        "wifi" -> start(Intent(Settings.ACTION_WIFI_SETTINGS)) ||
            start(Intent(Settings.ACTION_SETTINGS))
        "settings" -> start(Intent(Settings.ACTION_SETTINGS))
        // TV en directo / HDMI de TCL; si no, el selector genérico de entradas de Android TV.
        "inputs" -> launch("com.tcl.tv") ||
            start(Intent("com.android.tv.action.VIEW_INPUTS"))
        else -> false
    }

    // ─────────────────────────────── Recientes ───────────────────────────────

    /**
     * Apps que han pasado a primer plano en los últimos [RECENT_DAYS] días, de la más
     * reciente a la más antigua, sin nosotros ni los lanzadores. Incluye las abiertas
     * desde fuera de Openviu (p. ej. con el botón Netflix del mando).
     *
     * Necesita el permiso especial de uso, que en la tele no tiene pantalla para darlo:
     * `adb shell appops set com.openviu.tv GET_USAGE_STATS allow`. Sin él → null.
     */
    private fun recentApps(): List<String>? =
        appUsage()?.entries?.sortedByDescending { it.value }?.map { it.key }

    /** packageName → última vez en primer plano (ms). Mismo permiso y filtro que [recentApps]. */
    private fun appUsage(): Map<String, Long>? {
        val ops = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        @Suppress("DEPRECATION")
        val mode = ops.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), packageName)
        if (mode != AppOpsManager.MODE_ALLOWED) {
            Log.i(TAG, "appUsage: sin permiso GET_USAGE_STATS")
            return null
        }
        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val now = System.currentTimeMillis()
        val events = usm.queryEvents(now - RECENT_DAYS * 24L * 3600 * 1000, now)
        val last = HashMap<String, Long>()
        val e = UsageEvents.Event()
        while (events.hasNextEvent()) {
            events.getNextEvent(e)
            if (e.eventType == UsageEvents.Event.ACTIVITY_RESUMED) last[e.packageName] = e.timeStamp
        }
        val homes = packageManager
            .queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), 0)
            .map { it.activityInfo.packageName }
            .toSet()
        return last.filter { it.key != packageName && it.key !in homes }
    }

    // ─────────────────────────────── Imágenes ───────────────────────────────

    /** Dibuja cualquier Drawable (incluidos iconos adaptativos) en un bitmap de tamaño acotado. */
    private fun toBitmap(d: Drawable, maxW: Int, maxH: Int): Bitmap {
        if (d is BitmapDrawable && d.bitmap != null &&
            d.bitmap.width <= maxW && d.bitmap.height <= maxH
        ) return d.bitmap
        val iw = if (d.intrinsicWidth > 0) d.intrinsicWidth else maxW
        val ih = if (d.intrinsicHeight > 0) d.intrinsicHeight else maxH
        val scale = minOf(maxW.toFloat() / iw, maxH.toFloat() / ih, 1f)
        val w = maxOf(1, (iw * scale).toInt())
        val h = maxOf(1, (ih * scale).toInt())
        return Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888).also {
            d.setBounds(0, 0, w, h)
            d.draw(Canvas(it))
        }
    }

    private fun png(bmp: Bitmap): ByteArray = ByteArrayOutputStream().use { out ->
        bmp.compress(Bitmap.CompressFormat.PNG, 100, out)
        out.toByteArray()
    }

    /**
     * Color de acento de un banner: media de los píxeles con color de verdad (ni casi
     * blancos, ni casi negros, ni grises). Sirve para teñir el fondo sin cargar imágenes.
     */
    private fun accentOf(bmp: Bitmap): Int {
        val small = Bitmap.createScaledBitmap(bmp, 16, 9, true)
        val hsv = FloatArray(3)
        var r = 0L; var g = 0L; var b = 0L; var n = 0
        for (y in 0 until small.height) for (x in 0 until small.width) {
            val p = small.getPixel(x, y)
            if (Color.alpha(p) < 128) continue
            Color.colorToHSV(p, hsv)
            if (hsv[1] < 0.30f || hsv[2] < 0.20f) continue
            r += Color.red(p); g += Color.green(p); b += Color.blue(p); n++
        }
        if (n == 0) return DEFAULT_ACCENT
        Color.colorToHSV(Color.rgb((r / n).toInt(), (g / n).toInt(), (b / n).toInt()), hsv)
        // Saturado y no demasiado brillante: queda bien sobre fondo oscuro.
        hsv[1] = maxOf(hsv[1], 0.55f)
        hsv[2] = minOf(maxOf(hsv[2], 0.55f), 0.85f)
        return Color.HSVToColor(hsv)
    }

    companion object {
        private const val TAG = "Openviu"
        private const val CHANNEL = "openviu/apps"
        private const val ICON_PX = 192
        private const val BANNER_W = 320
        private const val BANNER_H = 180
        private val DEFAULT_ACCENT = Color.rgb(58, 91, 255)
        private const val RECENT_DAYS = 14
        private const val TV_APP = "com.tcl.tv"
    }
}
