// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'package:flutter/material.dart';

import 'apps_channel.dart';
import 'console_art.dart';
import 'prefs.dart';

/// Aparato de una entrada: el elegido en Personalizar o, si no, el que se adivina por CEC.
DevicePreset presetFor(LauncherPrefs p, HdmiInput input) =>
    DevicePreset.values
        .where((d) => d.name == p.inputPresets[input.portId])
        .firstOrNull ??
    DevicePreset.guess(input.device);

/// Qué aparato hay enchufado en una entrada HDMI. Decide el icono, el nombre y los
/// colores de su tarjeta. Se elige en "Personalizar" (o se adivina por HDMI-CEC).
enum DevicePreset {
  hdmi(
    'HDMI',
    Icons.settings_input_hdmi_rounded,
    Color(0xFF3B4A63),
    Color(0xFF1A2233),
  ),
  ps5(
    'PS5',
    Icons.sports_esports_rounded,
    Color(0xFF0070D1),
    Color(0xFF00205B),
  ),
  xbox(
    'Xbox',
    Icons.sports_esports_rounded,
    Color(0xFF16A637),
    Color(0xFF0B3D17),
  ),
  nswitch(
    'Switch',
    Icons.videogame_asset_rounded,
    Color(0xFFE60012),
    Color(0xFF5E0008),
  ),
  decoder(
    'Decodificador',
    Icons.live_tv_rounded,
    Color(0xFF00A3E0),
    Color(0xFF0B2A4A),
  ),
  appletv('Apple TV', Icons.tv_rounded, Color(0xFF3A3A3C), Color(0xFF0A0A0B)),
  stick(
    'Fire TV / Chromecast',
    Icons.cast_rounded,
    Color(0xFFFF9900),
    Color(0xFF4A2400),
  ),
  pc('PC', Icons.computer_rounded, Color(0xFF7B5CFF), Color(0xFF24145A)),
  bluray('Blu-ray', Icons.album_rounded, Color(0xFF2A6DF4), Color(0xFF0A1C47)),
  soundbar(
    'Barra de sonido',
    Icons.speaker_rounded,
    Color(0xFF6E7681),
    Color(0xFF202428),
  ),
  hidden(
    'Oculta',
    Icons.visibility_off_rounded,
    Color(0xFF333333),
    Color(0xFF111111),
  );

  const DevicePreset(this.label, this.icon, this.from, this.to);
  final String label;
  final IconData icon;
  final Color from;
  final Color to;

  ConsoleKind? get console => switch (this) {
    ps5 => ConsoleKind.ps5,
    xbox => ConsoleKind.xbox,
    nswitch => ConsoleKind.nswitch,
    _ => null,
  };

  /// Adivina el aparato por el nombre que anuncia por HDMI-CEC ("PlayStation 5"…).
  static DevicePreset guess(String? cecName) {
    final n = (cecName ?? '').toLowerCase();
    if (n.contains('playstation') || n.contains('ps5') || n.contains('ps4')) {
      return ps5;
    }
    if (n.contains('xbox')) return xbox;
    if (n.contains('switch') || n.contains('nintendo')) return nswitch;
    if (n.contains('apple')) return appletv;
    if (n.contains('chromecast') ||
        n.contains('fire') ||
        n.contains('google tv')) {
      return stick;
    }
    if (n.contains('blu')) return bluray;
    if (n.contains('sound') || n.contains('bar')) return soundbar;
    return hdmi;
  }
}

/// Icono compartido por las entradas y el selector de aparatos de Personalizar.
class DeviceIcon extends StatelessWidget {
  const DeviceIcon({
    super.key,
    required this.preset,
    this.size = 30,
    this.color = Colors.white,
  });

  final DevicePreset preset;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final console = preset.console;
    return console == null
        ? Icon(preset.icon, size: size, color: color)
        : ConsoleArtwork(
            kind: console,
            color: color,
            width: size,
            height: size,
          );
  }
}

class DeviceCard extends StatelessWidget {
  const DeviceCard({
    super.key,
    required this.preset,
    required this.title,
    required this.port,
    required this.live,
  });

  final DevicePreset preset;
  final String title;
  final String port;
  final bool live;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Icon(
                      live ? Icons.circle : Icons.circle_outlined,
                      size: 7,
                      color: live ? const Color(0xFF81EBC3) : Colors.white54,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        port,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          height: 1.15,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          DeviceIcon(
            preset: preset,
            size: preset.console == null ? 28 : 47,
            color: live ? Colors.white : Colors.white54,
          ),
        ],
      ),
    );
  }
}
