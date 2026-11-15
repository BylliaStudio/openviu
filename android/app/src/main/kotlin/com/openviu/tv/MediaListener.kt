// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

package com.openviu.tv

import android.service.notification.NotificationListenerService

/**
 * Servicio vacío: solo existe para que Android nos deje ver las sesiones multimedia
 * activas ("Reproduciendo ahora"). No lee ni guarda notificaciones.
 *
 * El permiso se da una vez por ADB (la tele no tiene pantalla para ello):
 * `adb shell cmd notification allow_listener com.openviu.tv/com.openviu.tv.MediaListener`
 */
class MediaListener : NotificationListenerService()
