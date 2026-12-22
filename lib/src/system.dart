// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Lo que suena ahora mismo en la tele (sesión multimedia activa).
@immutable
class NowPlaying {
  const NowPlaying({
    required this.packageName,
    required this.appLabel,
    required this.title,
    required this.playing,
    this.subtitle,
    this.art,
  });

  final String packageName;
  final String appLabel;
  final String title;
  final String? subtitle;
  final bool playing;
  final Uint8List? art;

  static NowPlaying? fromMap(Object? raw) {
    if (raw is! Map) return null;
    return NowPlaying(
      packageName: raw['packageName'] as String? ?? '',
      appLabel: raw['appLabel'] as String? ?? '',
      title: raw['title'] as String? ?? '',
      subtitle: raw['subtitle'] as String?,
      playing: raw['playing'] as bool? ?? false,
      art: raw['art'] as Uint8List?,
    );
  }
}

/// Conexión de red, para pintar el icono de Wi-Fi con la señal real.
@immutable
class NetworkStatus {
  const NetworkStatus({
    required this.type,
    required this.level,
    required this.internet,
  });

  /// wifi | ethernet | other | none
  final String type;

  /// 0..4
  final int level;
  final bool internet;

  static NetworkStatus fromMap(Map<Object?, Object?> m) => NetworkStatus(
    type: m['type'] as String? ?? 'none',
    level: m['level'] as int? ?? 0,
    internet: m['internet'] as bool? ?? false,
  );

  IconData get icon {
    if (type == 'none') return Icons.wifi_off_rounded;
    if (!internet) return Icons.signal_wifi_connected_no_internet_4_rounded;
    if (type == 'ethernet') return Icons.settings_ethernet_rounded;
    return switch (level) {
      <= 1 => Icons.network_wifi_1_bar_rounded,
      2 => Icons.network_wifi_2_bar_rounded,
      3 => Icons.network_wifi_3_bar_rounded,
      _ => Icons.wifi_rounded,
    };
  }

  String get label {
    if (type == 'none') return 'Sin conexión';
    if (!internet) return 'Sin internet';
    if (type == 'ethernet') return 'Cable · conectado';
    if (type != 'wifi') return 'Conectado';
    return 'Wi-Fi · ${const ['muy débil', 'débil', 'regular', 'buena', 'excelente'][level.clamp(0, 4)]}';
  }
}

/// Avisos que manda el lado nativo (Kotlin) y llamadas de sistema sueltas.
class SystemBridge {
  SystemBridge._() {
    _ch.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'nowPlaying':
          nowPlaying.value = NowPlaying.fromMap(call.arguments);
        case 'network':
          network.value = NetworkStatus.fromMap(
            call.arguments as Map<Object?, Object?>,
          );
        case 'inputsChanged':
          inputChanges.value++;
        case 'screenOn':
          screenOn.value++;
        case 'home':
          home.value++;
      }
      return null;
    });
  }

  static final instance = SystemBridge._();
  static const _ch = MethodChannel('openviu/apps');

  final nowPlaying = ValueNotifier<NowPlaying?>(null);

  /// false si falta el permiso de notificaciones (se da por ADB).
  final mediaAvailable = ValueNotifier<bool>(true);
  final network = ValueNotifier<NetworkStatus?>(null);
  final inputChanges = ValueNotifier<int>(0);

  /// Sube cada vez que la tele se enciende (sale del reposo).
  final screenOn = ValueNotifier<int>(0);

  /// Sube al pulsar Home, también cuando Openviu ya está delante.
  final home = ValueNotifier<int>(0);

  /// Milisegundos desde que arrancó la tele (para saludar solo al encenderla).
  Future<int> uptimeMs() async => (await _ch.invokeMethod<num>('uptime'))?.toInt() ?? 1 << 30;

  Future<void> init() async {
    try {
      final np = await _ch.invokeMapMethod<String, Object?>('nowPlaying');
      mediaAvailable.value = np?['available'] as bool? ?? false;
      nowPlaying.value = NowPlaying.fromMap(np?['item']);
      final net = await _ch.invokeMapMethod<Object?, Object?>('network');
      if (net != null) network.value = NetworkStatus.fromMap(net);
    } catch (_) {
      // Fuera de la tele (o sin el lado nativo): sin estos extras.
    }
  }

  Future<bool> mediaControl(String action) async =>
      await _ch.invokeMethod<bool>('mediaControl', {'action': action}) ?? false;

  /// (usada, total) en bytes.
  Future<(int, int)> memory() async {
    final m = await _ch.invokeMapMethod<String, Object?>('memory') ?? const {};
    final total = (m['total'] as num?)?.toInt() ?? 0;
    final avail = (m['available'] as num?)?.toInt() ?? 0;
    return (total - avail, total);
  }

  /// Bytes liberados.
  Future<int> freeMemory() async =>
      (await _ch.invokeMethod<num>('freeMemory'))?.toInt() ?? 0;

  Future<bool> openUri(String uri, {String? package}) async =>
      await _ch.invokeMethod<bool>('openUri', {
        'uri': uri,
        'package': package,
      }) ??
      false;
}
