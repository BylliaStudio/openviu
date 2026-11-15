// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'dart:async';

import 'package:flutter/material.dart';

import 'panel_kit.dart';
import 'prefs.dart';
import 'system.dart';

/// Lo que el centro de control le pide al inicio al cerrarse.
enum ControlAction { inputs, customize, wifi, tvSettings }

/// Centro de control: panel rápido a la derecha con lo que se toca a menudo.
/// Temporizador de apagado, apagar ya, memoria, Wi-Fi, sonidos y modo reposo.
Future<ControlAction?> showControlCenter(
  BuildContext context, {
  required PrefsController prefs,
}) {
  return showGlassRoute<ControlAction>(
    context,
    side: true,
    builder: (context) => Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Material(
          type: MaterialType.transparency,
          child: _ControlCenter(prefs: prefs),
        ),
      ),
    ),
  );
}

class _ControlCenter extends StatefulWidget {
  const _ControlCenter({required this.prefs});
  final PrefsController prefs;

  @override
  State<_ControlCenter> createState() => _ControlCenterState();
}

class _ControlCenterState extends State<_ControlCenter> {
  final _bridge = SystemBridge.instance;
  int? _memPct;
  bool _freeing = false;

  @override
  void initState() {
    super.initState();
    _loadMemory();
  }

  Future<void> _loadMemory() async {
    try {
      final (used, total) = await _bridge.memory();
      if (mounted && total > 0) {
        setState(() => _memPct = (used * 100 / total).round());
      }
    } catch (_) {}
  }

  Future<void> _freeMemory() async {
    if (_freeing) return;
    setState(() => _freeing = true);
    try {
      await _bridge.freeMemory();
    } catch (_) {}
    await _loadMemory();
    if (mounted) setState(() => _freeing = false);
  }

  void _stepSounds() {
    final p = widget.prefs.value;
    const v = SoundLevel.values;
    widget.prefs.update(p.copyWith(sounds: v[(p.sounds.index + 1) % v.length]));
  }

  void _close(ControlAction a) => Navigator.of(context).pop(a);

  @override
  Widget build(BuildContext context) {
    return FocusTraversalGroup(
      child: GlassPanel(
        width: 400,
        child: ValueListenableBuilder<LauncherPrefs>(
          valueListenable: widget.prefs,
          builder: (context, prefs, _) =>
              ValueListenableBuilder<NetworkStatus?>(
                valueListenable: _bridge.network,
                builder: (context, net, _) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Centro de control',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _grid([
                        _ControlTile(
                          autofocus: true,
                          icon: Icons.memory_rounded,
                          label: 'Memoria',
                          value: _freeing
                              ? 'Liberando…'
                              : (_memPct == null
                                    ? 'Liberar'
                                    : '$_memPct% · Liberar'),
                          onPressed: _freeMemory,
                        ),
                        _ControlTile(
                          icon: net?.icon ?? Icons.wifi_rounded,
                          label: 'Red',
                          value: net?.label ?? 'Wi-Fi',
                          onPressed: () => _close(ControlAction.wifi),
                        ),
                        _ControlTile(
                          active: prefs.sounds != SoundLevel.off,
                          icon: prefs.sounds == SoundLevel.off
                              ? Icons.volume_off_rounded
                              : Icons.volume_up_rounded,
                          label: 'Sonidos',
                          value: prefs.sounds.label,
                          onPressed: _stepSounds,
                        ),
                        _ControlTile(
                          icon: Icons.settings_input_hdmi_rounded,
                          label: 'Entradas',
                          value: 'HDMI y TV',
                          onPressed: () => _close(ControlAction.inputs),
                        ),
                        _ControlTile(
                          icon: Icons.palette_rounded,
                          label: 'Personalizar',
                          value: 'Tema y filas',
                          onPressed: () => _close(ControlAction.customize),
                        ),
                        _ControlTile(
                          icon: Icons.settings_rounded,
                          label: 'Ajustes',
                          value: 'De la tele',
                          onPressed: () => _close(ControlAction.tvSettings),
                        ),
                      ]),
                    ],
                  );
                },
              ),
        ),
      ),
    );
  }

  /// Dos columnas de botones iguales.
  Widget _grid(List<Widget> tiles) => Column(
    children: [
      for (var i = 0; i < tiles.length; i += 2)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              Expanded(child: tiles[i]),
              const SizedBox(width: 10),
              Expanded(
                child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox(),
              ),
            ],
          ),
        ),
    ],
  );
}

/// Botón del centro de control: icono, nombre y estado. Blanco al enfocarlo.
class _ControlTile extends StatefulWidget {
  const _ControlTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.onPressed,
    this.active = false,
    this.autofocus = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onPressed;

  /// Encendido (p. ej. temporizador en marcha): se marca con un punto verde.
  final bool active;
  final bool autofocus;

  @override
  State<_ControlTile> createState() => _ControlTileState();
}

class _ControlTileState extends State<_ControlTile> {
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final fg = _focus ? const Color(0xFF0B0F14) : Colors.white;
    return FocusableActionDetector(
      autofocus: widget.autofocus,
      onFocusChange: (f) => setState(() => _focus = f),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onPressed();
            return null;
          },
        ),
      },
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: _focus ? 1.04 : 1,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 80,
            padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
            decoration: BoxDecoration(
              color: _focus
                  ? Colors.white.withValues(alpha: 0.95)
                  : Colors.white.withValues(alpha: widget.active ? 0.14 : 0.07),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(widget.icon, size: 21, color: fg),
                    const Spacer(),
                    if (widget.active)
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Color(0xFF34D17A),
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                    Text(
                      widget.value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: fg.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
