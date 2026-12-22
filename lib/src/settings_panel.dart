// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dart:async';

import 'apps_channel.dart';
import 'brand.dart';
import 'credits_dialog.dart';
import 'devices.dart';
import 'glass.dart';
import 'greeting.dart';
import 'plex.dart';
import 'prefs.dart';
import 'sfx.dart';
import 'weather.dart';

/// Panel lateral "Personalizar": se maneja con el mando.
/// ↑/↓ cambia de opción, ←/→ (u OK) cambia el valor, BACK o "Listo" cierra.
/// Los cambios se aplican y se guardan al momento.
class SettingsPanel extends StatefulWidget {
  const SettingsPanel({
    super.key,
    required this.prefs,
    required this.inputs,
    required this.plex,
    required this.mediaAvailable,
    required this.recentsAvailable,
    required this.onChanged,
    required this.onClose,
  });

  final LauncherPrefs prefs;
  final List<HdmiInput> inputs;
  final PlexService plex;
  final bool mediaAvailable;
  final bool recentsAvailable;
  final ValueChanged<LauncherPrefs> onChanged;
  final VoidCallback onClose;

  @override
  State<SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<SettingsPanel>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  )..forward();
  late final _curve = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  // Vincular Plex: código que el usuario escribe en plex.tv/link y sondeo cada 2 s.
  PlexPin? _pin;
  String? _plexError;
  Timer? _poll;

  Future<void> _startPlexLink() async {
    setState(() => _plexError = null);
    try {
      final pin = await widget.plex.createPin();
      if (!mounted) return;
      setState(() => _pin = pin);
      var tries = 0;
      _poll?.cancel();
      _poll = Timer.periodic(const Duration(seconds: 2), (t) async {
        if (++tries > 300) {
          t.cancel();
          if (mounted) setState(() => _pin = null);
          return;
        }
        try {
          if (await widget.plex.checkPin(pin)) {
            t.cancel();
            if (mounted) setState(() => _pin = null);
          }
        } catch (e) {
          t.cancel();
          if (mounted) {
            setState(() {
              _pin = null;
              _plexError = 'No se pudo conectar con tu servidor Plex.';
            });
          }
        }
      });
    } catch (e) {
      if (mounted) setState(() => _plexError = 'Sin conexión con plex.tv.');
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _c.dispose();
    super.dispose();
  }

  List<Widget> _plexSection() {
    final plex = widget.plex;
    if (plex.linked) {
      return [
        _Action(
          label: 'Plex',
          value: plex.serverName ?? 'Conectado',
          icon: Icons.link_off_rounded,
          onPressed: () async {
            await plex.unlink();
            if (mounted) setState(() {});
          },
        ),
        const _Hint('OK para desvincular.'),
      ];
    }
    final pin = _pin;
    return [
      _Action(
        label: 'Plex',
        value: pin == null ? 'Vincular' : 'Esperando…',
        icon: Icons.link_rounded,
        onPressed: _startPlexLink,
      ),
      if (pin != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
          child: Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'En el móvil, entra en '),
                const TextSpan(
                  text: 'plex.tv/link',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const TextSpan(text: ' y escribe:\n'),
                TextSpan(
                  text: pin.code,
                  style: const TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 6,
                    color: Color(0xFFE5A00D),
                  ),
                ),
              ],
            ),
            style: const TextStyle(
              fontSize: 14,
              color: Colors.white,
              height: 1.5,
            ),
          ),
        ),
      if (_plexError != null) _Hint(_plexError!),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.prefs;
    final set = widget.onChanged;
    return Stack(
      fit: StackFit.expand,
      children: [
        FadeTransition(
          opacity: _curve,
          child: GestureDetector(
            onTap: widget.onClose,
            child: const ColoredBox(color: Color(0x73000000)),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(1, 0),
              end: Offset.zero,
            ).animate(_curve),
            child: FocusScope(
              autofocus: true,
              child: Container(
                width: 400,
                margin: const EdgeInsets.all(24),
                padding: const EdgeInsets.fromLTRB(28, 26, 28, 22),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xF0202634), Color(0xF00D1017)],
                  ),
                ),
                foregroundDecoration: const _RimDecoration(radius: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const LauncherBrand(size: 30),
                    const SizedBox(height: 18),
                    const Text(
                      'Personalizar',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Los cambios se guardan solos.',
                      style: TextStyle(fontSize: 13, color: Colors.white60),
                    ),
                    const SizedBox(height: 18),
                    // Desplazable: el foco hace scroll solo al bajar con el mando.
                    Expanded(
                      child: ListView(
                        padding: EdgeInsets.zero,
                        children: [
                          _Action(
                            label: 'Créditos y licencia',
                            value: '',
                            icon: Icons.info_outline_rounded,
                            onPressed: () => showOpenviuCredits(context),
                          ),
                          const _Section('Aspecto'),
                          _Choice<BgTheme>(
                            label: 'Tema',
                            autofocus: true,
                            values: BgTheme.values,
                            value: p.theme,
                            text: (t) => t.label,
                            leading: (t) => _Swatch(theme: t),
                            // Elegir un tema a mano apaga el fondo vivo (que lo ignora).
                            onChanged: (v) =>
                                set(p.copyWith(theme: v, liveBg: false)),
                          ),
                          _Choice<bool>(
                            label: 'Fondo vivo (hora y clima)',
                            values: const [true, false],
                            value: p.liveBg,
                            text: _yesNo,
                            onChanged: (v) => set(p.copyWith(liveBg: v)),
                          ),
                          if (p.liveBg)
                            const _Note(
                              'El paisaje sigue la hora y el tiempo. Los efectos se pausan '
                              'tras cinco segundos sin usar el mando.',
                            ),
                          _Choice<bool>(
                            label: 'Fondo de cine (Plex y música)',
                            values: const [true, false],
                            value: p.cinemaBg,
                            text: _yesNo,
                            onChanged: (v) => set(p.copyWith(cinemaBg: v)),
                          ),
                          _Choice<bool>(
                            label: 'Fondo animado',
                            values: const [true, false],
                            value: p.animatedBg,
                            text: _yesNo,
                            onChanged: (v) => set(p.copyWith(animatedBg: v)),
                          ),
                          _Choice<bool>(
                            label: 'Partículas de luz',
                            values: const [true, false],
                            value: p.particles,
                            text: _yesNo,
                            onChanged: (v) => set(p.copyWith(particles: v)),
                          ),
                          _Choice<FocusRingStyle>(
                            label: 'Borde al enfocar',
                            values: FocusRingStyle.values,
                            value: p.focusRing,
                            text: (s) => s.label,
                            onChanged: (v) => set(p.copyWith(focusRing: v)),
                          ),
                          _Choice<SoundLevel>(
                            label: 'Sonidos',
                            values: SoundLevel.values,
                            value: p.sounds,
                            text: (s) => s.label,
                            onChanged: (v) => set(p.copyWith(sounds: v)),
                          ),
                          _Choice<SoundPack>(
                            label: 'Estilo de sonido',
                            values: SoundPack.values,
                            value: p.soundPack,
                            text: (s) => s.label,
                            onChanged: (v) {
                              set(p.copyWith(soundPack: v));
                              // Muestra del estilo nuevo: un paso y una confirmación.
                              Sfx.pack = v;
                              Future.delayed(const Duration(milliseconds: 180), () {
                                Sfx.play(UiSound.move);
                              });
                              Future.delayed(const Duration(milliseconds: 420), () {
                                Sfx.play(UiSound.select);
                              });
                            },
                          ),
                          const _Section('Información'),
                          _Choice<bool>(
                            label: 'Mostrar el tiempo',
                            values: const [true, false],
                            value: p.showWeather,
                            text: _yesNo,
                            onChanged: (v) => set(p.copyWith(showWeather: v)),
                          ),
                          _Choice<int>(
                            label: 'Ciudad',
                            values: [for (var i = 0; i < cities.length; i++) i],
                            value: p.cityIndex,
                            text: (i) => cities[i].$1,
                            onChanged: (v) => set(p.copyWith(cityIndex: v)),
                          ),
                          _Choice<TileSize>(
                            label: 'Tamaño de tarjetas',
                            values: TileSize.values,
                            value: p.tileSize,
                            text: (t) => t.label,
                            onChanged: (v) => set(p.copyWith(tileSize: v)),
                          ),
                          const _Section('Saludo'),
                          _Choice<bool>(
                            label: 'Saludo al encender',
                            values: const [true, false],
                            value: p.greeting,
                            text: _yesNo,
                            onChanged: (v) => set(p.copyWith(greeting: v)),
                          ),
                          _Action(
                            label: 'Tu nombre',
                            value: p.userName.isEmpty ? 'Sin nombre' : p.userName,
                            icon: Icons.edit_rounded,
                            onPressed: () async {
                              final name = await showNameDialog(context, p.userName);
                              if (name != null) set(widget.prefs.copyWith(userName: name));
                            },
                          ),
                          _Note(
                            p.userName.isEmpty
                                ? 'Al encender la tele dirá «${greetingText(DateTime.now(), '')}». Con tu nombre, te saluda a ti.'
                                : 'Al encender la tele dirá «${greetingText(DateTime.now(), p.userName)}».',
                          ),
                          const _Section('Filas'),
                          _Choice<bool>(
                            label: 'Fila Recientes',
                            values: const [true, false],
                            value: p.showRecents,
                            text: _yesNo,
                            onChanged: (v) => set(p.copyWith(showRecents: v)),
                          ),
                          if (!widget.recentsAvailable)
                            const Padding(
                              padding: EdgeInsets.fromLTRB(14, 0, 14, 8),
                              child: Text(
                                'Recientes necesita el permiso de uso (se da una vez por ADB).',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.amberAccent,
                                ),
                              ),
                            ),
                          _Choice<bool>(
                            label: 'Fila Sistema (TCL)',
                            values: const [true, false],
                            value: p.showSystem,
                            text: _yesNo,
                            onChanged: (v) => set(p.copyWith(showSystem: v)),
                          ),
                          if (p.favorites.isNotEmpty)
                            _Action(
                              label: 'Favoritas',
                              value: '${p.favorites.length} · Vaciar',
                              icon: Icons.star_border_rounded,
                              onPressed: () =>
                                  set(p.copyWith(favorites: const [])),
                            ),
                          if (p.hiddenApps.isNotEmpty)
                            _Action(
                              label: 'Apps ocultas',
                              value: '${p.hiddenApps.length} · Mostrar todas',
                              icon: Icons.visibility_rounded,
                              onPressed: () =>
                                  set(p.copyWith(hiddenApps: const [])),
                            ),
                          const _Note(
                            'Mantén OK sobre una app para marcarla como favorita, '
                            'moverla, ocultarla o desinstalarla.',
                          ),
                          if (!widget.mediaAvailable)
                            const _Hint(
                              '"Reproduciendo ahora" necesita el permiso de notificaciones '
                              '(se da una vez por ADB).',
                            ),
                          const _Section('Plex'),
                          ..._plexSection(),
                          if (widget.inputs.isNotEmpty)
                            const _Section('Entradas HDMI'),
                          for (final input in widget.inputs)
                            _Choice<DevicePreset>(
                              label: input.device == null
                                  ? input.label
                                  : '${input.label} · ${input.device}',
                              values: DevicePreset.values,
                              value: presetFor(p, input),
                              text: (d) => d.label,
                              leading: (d) =>
                                  DeviceIcon(preset: d, size: 18, color: d.from),
                              onChanged: (v) => set(
                                p.copyWith(
                                  inputPresets: {
                                    ...p.inputPresets,
                                    input.portId: v.name,
                                  },
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Glass(
                        padding: const EdgeInsets.all(4),
                        child: GlassPillButton(
                          icon: Icons.check_rounded,
                          label: 'Listo',
                          alwaysShowLabel: true,
                          onPressed: widget.onClose,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  static String _yesNo(bool v) => v ? 'Sí' : 'No';
}

/// Fila de opción: "Etiqueta      ‹ valor ›". ←/→ u OK recorren los valores.
class _Choice<T> extends StatefulWidget {
  const _Choice({
    super.key,
    required this.label,
    required this.values,
    required this.value,
    required this.text,
    required this.onChanged,
    this.leading,
    this.autofocus = false,
  });

  final String label;
  final List<T> values;
  final T value;
  final String Function(T) text;
  final Widget Function(T)? leading;
  final ValueChanged<T> onChanged;
  final bool autofocus;

  @override
  State<_Choice<T>> createState() => _ChoiceState<T>();
}

class _ChoiceState<T> extends State<_Choice<T>> {
  bool _focus = false;

  void _step(int delta) {
    final vs = widget.values;
    final i = vs.indexOf(widget.value);
    widget.onChanged(vs[(i + delta) % vs.length]);
  }

  @override
  Widget build(BuildContext context) {
    final fg = _focus ? const Color(0xFF0B0F14) : Colors.white;
    return FocusableActionDetector(
      autofocus: widget.autofocus,
      onFocusChange: (f) => setState(() => _focus = f),
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.arrowLeft): _StepIntent(-1),
        SingleActivator(LogicalKeyboardKey.arrowRight): _StepIntent(1),
      },
      actions: {
        _StepIntent: CallbackAction<_StepIntent>(
          onInvoke: (i) {
            _step(i.delta);
            return null;
          },
        ),
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _step(1);
            return null;
          },
        ),
      },
      child: GestureDetector(
        onTap: () => _step(1),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: _focus
                ? Colors.white.withValues(alpha: 0.95)
                : Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
              if (_focus) Icon(Icons.chevron_left_rounded, size: 20, color: fg),
              if (widget.leading != null) ...[
                widget.leading!(widget.value),
                const SizedBox(width: 8),
              ],
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 160),
                child: Text(
                  widget.text(widget.value),
                  key: ValueKey(widget.value),
                  style: TextStyle(
                    fontSize: 15,
                    color: fg.withValues(alpha: 0.85),
                  ),
                ),
              ),
              if (_focus)
                Icon(Icons.chevron_right_rounded, size: 20, color: fg),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepIntent extends Intent {
  const _StepIntent(this.delta);
  final int delta;
}

/// Muestra del tema: un círculo con sus colores.
class _Swatch extends StatelessWidget {
  const _Swatch({required this.theme});
  final BgTheme theme;

  @override
  Widget build(BuildContext context) {
    final (base, blobs) = themeBlobs[theme]!;
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white54),
        gradient: SweepGradient(
          colors: [
            for (final b in blobs) b.$4.withValues(alpha: 1),
            blobs.first.$4.withValues(alpha: 1),
          ],
        ),
        color: base,
      ),
    );
  }
}

/// Borde especular de cristal como `foregroundDecoration`.
class _RimDecoration extends Decoration {
  const _RimDecoration({required this.radius});
  final double radius;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _RimBoxPainter(radius);
}

class _RimBoxPainter extends BoxPainter {
  _RimBoxPainter(this.radius);
  final double radius;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size!;
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    GlassRimPainter(radius: radius).paint(canvas, size);
    canvas.restore();
  }
}

/// Título pequeño de grupo dentro del panel.
class _Section extends StatelessWidget {
  const _Section(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        letterSpacing: 1.6,
        fontWeight: FontWeight.w700,
        color: Colors.white54,
      ),
    ),
  );
}

/// Explicación pequeña bajo una opción (gris: no es un aviso).
class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 12, color: Colors.white54, height: 1.3),
    ),
  );
}

/// Aviso pequeño bajo una opción.
class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 12, color: Colors.amberAccent),
    ),
  );
}

/// Fila de acción: "Etiqueta      valor  ⟶" (OK la ejecuta).
class _Action extends StatefulWidget {
  const _Action({
    required this.label,
    required this.value,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  State<_Action> createState() => _ActionState();
}

class _ActionState extends State<_Action> {
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final fg = _focus ? const Color(0xFF0B0F14) : Colors.white;
    return FocusableActionDetector(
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
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: _focus
                ? Colors.white.withValues(alpha: 0.95)
                : Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
              Text(
                widget.value,
                style: TextStyle(
                  fontSize: 15,
                  color: fg.withValues(alpha: 0.85),
                ),
              ),
              const SizedBox(width: 8),
              Icon(widget.icon, size: 18, color: fg),
            ],
          ),
        ),
      ),
    );
  }
}
