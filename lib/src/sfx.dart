// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'package:flutter/services.dart';

/// Sonidos de la interfaz (ver `UiSounds.kt` y `tools/generate_ui_sounds.py`).
enum UiSound { move, select, open, close }

/// Estilos de sonido (un juego de WAV por estilo).
enum SoundPack {
  glass('Cristal'),
  bubble('Burbuja'),
  click('Clic'),
  minimal('Mínimo');

  const SoundPack(this.label);
  final String label;
}

class Sfx {
  Sfx._();

  static const _ch = MethodChannel('openviu/apps');

  /// 0 = sin sonido. Lo fija HomeScreen según Personalizar → Sonidos.
  static double volume = 0.35;
  static SoundPack pack = SoundPack.glass;

  static DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  static void play(UiSound s) {
    if (volume <= 0) return;
    // Al mantener pulsada una flecha, no más de ~25 tics por segundo.
    final now = DateTime.now();
    if (s == UiSound.move && now.difference(_last) < const Duration(milliseconds: 40)) return;
    _last = now;
    _ch.invokeMethod('sfx', {'pack': pack.name, 'name': s.name, 'volume': volume}).ignore();
  }
}
