// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openviu/src/apps_channel.dart';
import 'package:openviu/src/input_shortcuts.dart';
import 'package:openviu/src/prefs.dart';

HdmiInput input(String port, {String? device, bool connected = true}) =>
    HdmiInput(
      id: 'input-$port',
      portId: port,
      label: 'HDMI $port',
      detected: connected,
      device: device,
    );

void main() {
  test('La cabecera oculta los colores de consolas no detectadas', () {
    const prefs = LauncherPrefs(inputPresets: {'1': 'xbox', '3': 'nswitch'});
    final hints = availableHdmiHints([
      input('1', connected: false),
      input('2', device: 'PlayStation 5'),
      input('3', connected: false),
    ], prefs);
    expect(hints.map((h) => h.shortcut), [HdmiShortcut.playstation]);
    expect(hints.single.label, 'PS5');
  });

  test('El naranja de la cabecera usa el nombre del dispositivo conectado', () {
    const prefs = LauncherPrefs(inputPresets: {'1': 'pc', '4': 'hidden'});
    final hints = availableHdmiHints([input('1'), input('4')], prefs);
    expect(hints.single.shortcut, HdmiShortcut.other);
    expect(hints.single.label, 'PC');
    expect(
      availableHdmiHints([input('2', connected: false)], const LauncherPrefs()),
      isEmpty,
    );
  });

  test('Cada color corresponde al aparato pedido y no intercepta el D-pad', () {
    expect(
      hdmiShortcutForKey(LogicalKeyboardKey.colorF3Blue),
      HdmiShortcut.playstation,
    );
    expect(
      hdmiShortcutForKey(LogicalKeyboardKey.colorF1Green),
      HdmiShortcut.xbox,
    );
    expect(
      hdmiShortcutForKey(LogicalKeyboardKey.colorF0Red),
      HdmiShortcut.nintendo,
    );
    expect(
      hdmiShortcutForKey(LogicalKeyboardKey.colorF2Yellow),
      HdmiShortcut.other,
    );
    expect(hdmiShortcutForKey(LogicalKeyboardKey.arrowDown), isNull);
  });

  test('Reconoce una PS5 por CEC sin asignación manual', () {
    final inputs = [
      input('1', device: 'Xbox'),
      input('2', device: 'PlayStation 5'),
    ];
    expect(
      inputsForShortcut(
        inputs,
        const LauncherPrefs(),
        HdmiShortcut.playstation,
      ).map((i) => i.portId),
      ['2'],
    );
  });

  test('La asignación manual permite abrir consolas en reposo', () {
    const prefs = LauncherPrefs(inputPresets: {'1': 'xbox', '3': 'nswitch'});
    final inputs = [input('1', connected: false), input('3', connected: false)];
    expect(
      inputsForShortcut(inputs, prefs, HdmiShortcut.xbox).single.portId,
      '1',
    );
    expect(
      inputsForShortcut(inputs, prefs, HdmiShortcut.nintendo).single.portId,
      '3',
    );
  });

  test('Naranja excluye consolas, puertos vacíos y entradas ocultas', () {
    const prefs = LauncherPrefs(
      inputPresets: {'3': 'nswitch', '4': 'hidden', '5': 'pc'},
    );
    final inputs = [
      input('1', device: 'Xbox'),
      input('2', device: 'PS5'),
      input('3'),
      input('4'),
      input('5'),
      input('6', connected: false),
      input('7', device: 'Receptor'),
    ];
    expect(
      inputsForShortcut(inputs, prefs, HdmiShortcut.other).map((i) => i.portId),
      ['5', '7'],
    );
  });

  test('Conserva varias opciones y prioriza las detectadas', () {
    final inputs = [
      input('1', device: 'PS5', connected: false),
      input('2', device: 'PS5'),
    ];
    expect(
      inputsForShortcut(
        inputs,
        const LauncherPrefs(),
        HdmiShortcut.playstation,
      ).map((i) => i.portId),
      ['2', '1'],
    );
    expect(
      inputsForShortcut(inputs, const LauncherPrefs(), HdmiShortcut.other),
      isEmpty,
    );
  });
}
