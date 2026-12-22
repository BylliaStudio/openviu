// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.


import 'package:flutter/services.dart';

/// Una app instalada en la tele, tal como la devuelve el puente nativo.
class TvApp {
  const TvApp({
    required this.packageName,
    required this.label,
    required this.accent,
    this.revision = '',
    this.icon,
    this.banner,
  });

  final String packageName;
  final String revision;
  final String label;

  /// Color dominante del banner/icono, para teñir el fondo.
  final Color accent;

  /// PNG del icono (máx. 192 px). Solo viene si la app no tiene banner.
  final Uint8List? icon;

  /// PNG del banner de TV (máx. 320x180), si la app tiene uno.
  final Uint8List? banner;

  factory TvApp.fromMap(Map<Object?, Object?> m) => TvApp(
        packageName: m['packageName'] as String,
        revision: m['revision'] as String? ?? '',
        label: m['label'] as String,
        accent: Color(m['accent'] as int),
        icon: m['icon'] as Uint8List?,
        banner: m['banner'] as Uint8List?,
      );
}

/// Un puerto HDMI de la tele (ver `listInputs` en `MainActivity.kt`).
class HdmiInput {
  const HdmiInput({
    required this.id,
    required this.portId,
    required this.label,
    required this.detected,
    this.device,
  });

  /// Entrada a abrir: la del aparato CEC si lo hay (así la tele puede encenderlo).
  final String id;

  /// Puerto físico: clave estable para guardar qué aparato hay enchufado.
  final String portId;
  final String label;
  /// Se ha detectado algo enchufado (aparato CEC o señal).
  final bool detected;

  /// Nombre que anuncia el aparato por HDMI-CEC (p. ej. "PlayStation 5").
  final String? device;

  factory HdmiInput.fromMap(Map<Object?, Object?> m) => HdmiInput(
        id: m['id'] as String,
        portId: m['portId'] as String,
        label: m['label'] as String,
        detected: m['detected'] as bool? ?? false,
        device: m['device'] as String?,
      );
}

/// Atajos del sistema de la barra superior (ver `openAction` en `MainActivity.kt`).
enum SystemAction { search, inputs, wifi, settings }

/// Cliente del canal `openviu/apps` (ver `MainActivity.kt`).
class AppsChannel {
  const AppsChannel();

  static const _channel = MethodChannel('openviu/apps');

  /// Apps lanzables (TV primero), ordenadas por nombre, sin el propio launcher.
  Future<List<TvApp>> listApps({List<TvApp>? known}) async {
    final raw = await _channel.invokeListMethod<Map<Object?, Object?>>('listApps', {
      if (known != null) 'known': {for (final app in known) app.packageName: app.revision},
    });
    if (known != null && raw == null) return known;
    return (raw ?? const []).map(TvApp.fromMap).toList();
  }

  Future<List<HdmiInput>> listInputs() async {
    final raw = await _channel.invokeListMethod<Map<Object?, Object?>>('listInputs');
    return (raw ?? const []).map(HdmiInput.fromMap).toList();
  }

  /// Antena de la tele: `channels` guardados y si se puede buscar canales (`canSetup`).
  /// null si la tele no tiene sintonizador.
  /// `internet`: hay canales por internet del fabricante (TCL Channel), sin antena.
  Future<({int channels, bool internet, bool canSetup})?> liveTv() async {
    final m = await _channel.invokeMapMethod<String, Object?>('liveTv');
    if (m == null) return null;
    return (
      channels: (m['channels'] as num?)?.toInt() ?? 0,
      internet: m['internet'] as bool? ?? false,
      canSetup: m['canSetup'] as bool? ?? false,
    );
  }

  /// Abre el primer canal de la antena en la app de TV.
  Future<bool> openLiveTv() async => await _channel.invokeMethod<bool>('openLiveTv') ?? false;

  /// Abre la búsqueda de canales del fabricante.
  Future<bool> setupLiveTv() async => await _channel.invokeMethod<bool>('setupLiveTv') ?? false;

  Future<bool> openInput(String id) async =>
      await _channel.invokeMethod<bool>('openInput', {'id': id}) ?? false;

  /// Apps usadas hace poco (más reciente primero). `null` si falta el permiso de uso.
  Future<List<String>?> recentApps() => _channel.invokeListMethod<String>('recentApps');

  /// packageName → última vez en primer plano (ms). `null` si falta el permiso de uso.
  Future<Map<String, int>?> appUsage() async {
    final raw = await _channel.invokeMapMethod<String, Object?>('appUsage');
    return raw?.map((k, v) => MapEntry(k, (v as num).toInt()));
  }

  /// Ficha de la app en los Ajustes de la tele.
  Future<bool> appInfo(String packageName) async =>
      await _channel.invokeMethod<bool>('appInfo', {'packageName': packageName}) ?? false;

  /// Pide a Android desinstalar la app (Android muestra su confirmación).
  Future<bool> uninstall(String packageName) async =>
      await _channel.invokeMethod<bool>('uninstall', {'packageName': packageName}) ?? false;

  Future<Map<String, Object?>> getPrefs() async =>
      (await _channel.invokeMapMethod<String, Object?>('getPrefs')) ?? {};

  Future<void> setPref(String key, Object? value) =>
      _channel.invokeMethod('setPref', {'key': key, 'value': value});

  /// Abre la app. Devuelve `false` si no tiene actividad lanzable.
  Future<bool> launch(String packageName) async =>
      await _channel.invokeMethod<bool>('launch', {'packageName': packageName}) ?? false;

  Future<bool> openAction(SystemAction action) async =>
      await _channel.invokeMethod<bool>('openAction', {'action': action.name}) ?? false;
}
