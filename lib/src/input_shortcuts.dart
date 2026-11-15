// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'apps_channel.dart';
import 'devices.dart';
import 'glass.dart';
import 'prefs.dart';

enum HdmiShortcut {
  playstation('PS5', DevicePreset.ps5),
  xbox('Xbox', DevicePreset.xbox),
  nintendo('Switch', DevicePreset.nswitch),
  other('Otros dispositivos', null);

  const HdmiShortcut(this.label, this.preset);
  final String label;
  final DevicePreset? preset;

  Color get color => switch (this) {
    playstation => const Color(0xFF58AFFF),
    xbox => const Color(0xFF4CDE74),
    nintendo => const Color(0xFFFF5454),
    other => const Color(0xFFFFAB40),
  };
}

typedef HdmiShortcutHint = ({HdmiShortcut shortcut, String label});

/// La cabecera anuncia únicamente entradas detectadas, aunque una tecla de consola
/// también permita abrir un puerto asignado que esté en reposo.
List<HdmiShortcutHint> availableHdmiHints(
  List<HdmiInput> inputs,
  LauncherPrefs prefs,
) {
  final hints = <HdmiShortcutHint>[];
  for (final shortcut in HdmiShortcut.values) {
    final connected = inputsForShortcut(
      inputs,
      prefs,
      shortcut,
    ).where((input) => input.detected).toList();
    if (connected.isEmpty) continue;
    var label = shortcut.label;
    if (shortcut == HdmiShortcut.other) {
      if (connected.length == 1) {
        final input = connected.single;
        final preset = presetFor(prefs, input);
        label = preset == DevicePreset.hdmi
            ? (input.device ?? input.label)
            : preset.label;
      } else {
        label = 'Otros · ${connected.length}';
      }
    }
    hints.add((shortcut: shortcut, label: label));
  }
  return hints;
}

/// Android llama amarillo al cuarto botón, aunque algunos mandos lo pintan naranja.
HdmiShortcut? hdmiShortcutForKey(LogicalKeyboardKey key) => switch (key) {
  LogicalKeyboardKey.colorF3Blue => HdmiShortcut.playstation,
  LogicalKeyboardKey.colorF1Green => HdmiShortcut.xbox,
  LogicalKeyboardKey.colorF0Red => HdmiShortcut.nintendo,
  LogicalKeyboardKey.colorF2Yellow => HdmiShortcut.other,
  _ => null,
};

/// Consolas: admite reposo para poder despertarlas por CEC. Otros: exige detección.
List<HdmiInput> inputsForShortcut(
  List<HdmiInput> inputs,
  LauncherPrefs prefs,
  HdmiShortcut shortcut,
) {
  final matches = inputs.where((input) {
    final preset = presetFor(prefs, input);
    if (preset == DevicePreset.hidden) return false;
    if (shortcut.preset != null) return preset == shortcut.preset;
    return input.detected && preset.console == null;
  }).toList();
  matches.sort((a, b) {
    final connection = (b.detected ? 1 : 0).compareTo(a.detected ? 1 : 0);
    return connection != 0 ? connection : a.label.compareTo(b.label);
  });
  return matches;
}

Future<HdmiInput?> showHdmiShortcutPicker(
  BuildContext context,
  HdmiShortcut shortcut,
  List<HdmiInput> inputs,
  LauncherPrefs prefs,
) => showDialog<HdmiInput>(
  context: context,
  builder: (dialogContext) => Dialog(
    backgroundColor: const Color(0xFF141820),
    insetPadding: const EdgeInsets.symmetric(horizontal: 48, vertical: 28),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height - 56,
      ),
      child: SizedBox(
        width: 480,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                shortcut.label,
                style: const TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Elige una entrada HDMI',
                style: TextStyle(color: Colors.white60, fontSize: 14),
              ),
              const SizedBox(height: 16),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: [
                    for (final (index, input) in inputs.indexed)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: GlassPillButton(
                          autofocus: index == 0,
                          alwaysShowLabel: true,
                          icon: Icons.settings_input_hdmi_rounded,
                          label:
                              '${input.label} · ${presetFor(prefs, input).label}',
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(input),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: GlassPillButton(
                  icon: Icons.close_rounded,
                  label: 'Cancelar',
                  alwaysShowLabel: true,
                  onPressed: () => Navigator.of(dialogContext).pop(),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  ),
);
