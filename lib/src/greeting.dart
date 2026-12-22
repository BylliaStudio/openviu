// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'glass.dart';
import 'panel_kit.dart';
import 'prefs.dart';
import 'search_panel.dart' show KeyCap;
import 'weather.dart';

/// "Buenos días", "Buenas tardes" o "Buenas noches", con el nombre si lo hay.
String greetingText(DateTime now, String name) {
  final h = now.hour;
  final base = h >= 6 && h < 13
      ? 'Buenos días'
      : h >= 13 && h < 21
          ? 'Buenas tardes'
          : 'Buenas noches';
  final n = name.trim();
  return n.isEmpty ? base : '$base, $n';
}

const _days = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const _months = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
  'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];

/// Saludo al encender la tele: pantalla completa durante unos segundos, con la fecha, el
/// tiempo y lo que tenías a medias en Plex. Cualquier tecla lo cierra antes
/// ([GreetingScreenState.dismiss]).
class GreetingScreen extends StatefulWidget {
  const GreetingScreen({
    super.key,
    required this.name,
    required this.theme,
    required this.onDone,
    this.weather,
    this.continueWatching,
  });

  final String name;
  final BgTheme theme;
  final WeatherData? weather;

  /// Título de lo último a medias en Plex (null = no se muestra).
  final String? continueWatching;
  final VoidCallback onDone;

  @override
  State<GreetingScreen> createState() => GreetingScreenState();
}

class GreetingScreenState extends State<GreetingScreen> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
    reverseDuration: const Duration(milliseconds: 550),
  );
  Timer? _hold;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _c.forward();
    _hold = Timer(const Duration(milliseconds: 3600), dismiss);
  }

  /// Se desvanece y avisa al inicio para que lo quite.
  void dismiss() {
    if (_leaving) return;
    _leaving = true;
    _hold?.cancel();
    _c.reverse().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _hold?.cancel();
    _c.dispose();
    super.dispose();
  }

  /// Aparición escalonada: cada línea entra un poco después que la anterior.
  Widget _line(int i, Widget child) {
    final start = (i * 0.12).clamp(0.0, 0.6);
    final anim = CurvedAnimation(
      parent: _c,
      curve: Interval(start, (start + 0.55).clamp(0.0, 1.0), curve: Curves.easeOutCubic),
      reverseCurve: Curves.easeIn,
    );
    return FadeTransition(
      opacity: anim,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.35), end: Offset.zero).animate(anim),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final w = widget.weather;
    final accent = themeParticleColors(widget.theme).first;
    final fade = CurvedAnimation(parent: _c, curve: const Interval(0, 0.35), reverseCurve: Curves.easeIn);
    return FadeTransition(
      opacity: fade,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AuroraBackground(theme: widget.theme, animated: true),
          const ColoredBox(color: Color(0x59000000)),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _line(
                  0,
                  Text(
                    '${_days[now.weekday - 1]}, ${now.day} de ${_months[now.month - 1]}'.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 15,
                      letterSpacing: 4,
                      fontWeight: FontWeight.w600,
                      color: Colors.white70,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _line(
                  1,
                  Text(
                    greetingText(now, widget.name),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 76,
                      height: 1.05,
                      letterSpacing: -1.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                // Línea de luz que crece bajo el saludo.
                AnimatedBuilder(
                  animation: _c,
                  builder: (context, _) {
                    final t = Curves.easeOutCubic.transform(((_c.value - 0.25) / 0.6).clamp(0.0, 1.0));
                    return Container(
                      width: 220 * t,
                      height: 3,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(2),
                        gradient: LinearGradient(colors: [accent.withValues(alpha: 0), accent, accent.withValues(alpha: 0)]),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 26),
                _line(
                  2,
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 400),
                    child: w == null
                        ? const SizedBox(height: 46)
                        : Row(
                            key: ValueKey(w.kind),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              WeatherIcon(kind: w.kind, isDay: w.isDay, size: 46),
                              const SizedBox(width: 12),
                              Text(
                                '${w.temp.round()}° · ${weatherLabels[w.kind]} en ${w.city}',
                                style: const TextStyle(fontSize: 24, color: Colors.white),
                              ),
                            ],
                          ),
                  ),
                ),
                if (widget.continueWatching != null) ...[
                  const SizedBox(height: 18),
                  _line(
                    3,
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0x33FFFFFF),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: const Color(0x33FFFFFF)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 18, 8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.play_circle_fill_rounded, color: Color(0xFFE5A00D), size: 22),
                            const SizedBox(width: 10),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 640),
                              child: Text(
                                'Sigue viendo ${widget.continueWatching}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 17, color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pide el nombre para el saludo con un teclado en pantalla. Devuelve el texto (vacío =
/// sin nombre) o null si se cancela con BACK.
Future<String?> showNameDialog(BuildContext context, String initial, {bool channelSearch = false}) {
  return showGlassRoute<String>(
    context,
    builder: (context) => Center(
      child: Material(
        type: MaterialType.transparency,
        child: _NameDialog(initial: initial, channelSearch: channelSearch),
      ),
    ),
  );
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.initial, required this.channelSearch});
  final String initial;
  final bool channelSearch;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  String get _keys => 'ABCDEFGHIJKLMNÑOPQRSTUVWXYZ${widget.channelSearch ? '0123456789' : ''}';
  static const _columns = 9;
  static const _max = 16;
  late String _text = widget.initial;

  /// Mayúscula al empezar cada palabra; el resto, minúsculas ("Luis", "Ana María").
  void _type(String ch) {
    if (_text.length >= _max) return;
    if (ch == ' ') {
      if (_text.isEmpty || _text.endsWith(' ')) return;
      setState(() => _text += ' ');
      return;
    }
    final first = _text.isEmpty || _text.endsWith(' ');
    setState(() => _text += first ? ch.toUpperCase() : ch.toLowerCase());
  }

  void _backspace() {
    if (_text.isNotEmpty) setState(() => _text = _text.substring(0, _text.length - 1));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.backspace) {
      _backspace();
      return KeyEventResult.handled;
    }
    final ch = e.character;
    if (ch != null && ch.length == 1 && (RegExp(r"[a-zA-ZñÑáéíóúÁÉÍÓÚ ]").hasMatch(ch) ||
        widget.channelSearch && RegExp('[0-9]').hasMatch(ch))) {
      _type(ch);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: GlassPanel(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.channelSearch ? 'Buscar en todos los países' : '¿Cómo te llamas?',
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Colors.white),
            ),
            const SizedBox(height: 4),
            if (!widget.channelSearch) const Text(
              'Openviu te saludará al encender la tele. Si lo dejas vacío, solo dirá «Buenos días».',
              style: TextStyle(fontSize: 13, color: Colors.white60, height: 1.35),
            ),
            const SizedBox(height: 18),
            Text(
              _text.isEmpty ? (widget.channelSearch ? 'Canal o país' : 'Sin nombre') : _text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w700,
                color: _text.isEmpty ? Colors.white30 : Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Container(height: 2, color: Colors.white24),
            const SizedBox(height: 6),
            if (!widget.channelSearch) Text(
              'Vista previa: «${greetingText(now, _text)}»',
              style: const TextStyle(fontSize: 12.5, color: Colors.white54),
            ),
            const SizedBox(height: 14),
            FocusTraversalGroup(
              child: Column(
                children: [
                  for (var r = 0; r * _columns < _keys.length; r++)
                    Row(
                      children: [
                        for (var c = 0; c < _columns && r * _columns + c < _keys.length; c++)
                          KeyCap(
                            label: _keys[r * _columns + c],
                            autofocus: r == 0 && c == 0,
                            onPressed: () => _type(_keys[r * _columns + c]),
                          ),
                      ],
                    ),
                  Row(
                    children: [
                      KeyCap(wide: 2, icon: Icons.space_bar_rounded, label: 'Espacio', onPressed: () => _type(' ')),
                      KeyCap(wide: 2, icon: Icons.backspace_outlined, label: 'Borrar', onPressed: _backspace),
                      KeyCap(
                        wide: 2,
                        icon: widget.channelSearch ? Icons.clear_rounded : Icons.person_off_outlined,
                        label: widget.channelSearch ? 'Limpiar' : 'Sin nombre',
                        onPressed: () => setState(() => _text = ''),
                      ),
                      KeyCap(
                        wide: 3,
                        icon: Icons.check_rounded,
                        label: widget.channelSearch ? 'Buscar' : 'Guardar',
                        onPressed: () => Navigator.of(context).pop(_text.trim()),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
