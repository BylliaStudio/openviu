// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'landscape.dart';
import 'prefs.dart';

/// Superficie de "cristal líquido": desenfoca lo de detrás, tiñe de blanco muy suave
/// y dibuja un borde con brillo especular (más intenso arriba a la izquierda).
///
/// [blur] usa BackdropFilter. En esta tele (GPU PowerVR) cuesta muchísimo, así que por
/// defecto es 0: cristal "falso" (tinte + reflejo + borde) que se ve casi igual porque
/// el fondo de detrás ya es suave.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.radius = 999,
    this.blur = 0,
    this.padding = EdgeInsets.zero,
    this.tint = 0.14,
    this.rim = 1,
  });

  final Widget child;
  final double radius;
  final double blur;
  final EdgeInsetsGeometry padding;

  /// Opacidad del blanco de relleno (0 = transparente).
  final double tint;

  /// Intensidad del borde brillante (0..1.5).
  final double rim;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    Widget body = CustomPaint(
      foregroundPainter: GlassRimPainter(radius: radius, intensity: rim),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: r,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: tint + 0.08),
              Colors.white.withValues(alpha: tint * 0.35),
            ],
          ),
        ),
        child: Padding(padding: padding, child: child),
      ),
    );
    // Sin blur no hace falta recortar (el relleno ya va redondeado): un ClipRRect con
    // antialias es caro en esta GPU.
    if (blur <= 0) return body;
    return ClipRRect(
      borderRadius: r,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: body,
      ),
    );
  }
}

/// Borde especular + reflejo superior del cristal. También lo usan las tarjetas de apps.
class GlassRimPainter extends CustomPainter {
  const GlassRimPainter({required this.radius, this.intensity = 1});

  final double radius;
  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    if (intensity <= 0) return;
    final rect = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(
      rect.deflate(0.75),
      Radius.circular(radius.clamp(0, size.shortestSide / 2)),
    );
    double a(double v) => (v * intensity).clamp(0.0, 1.0);

    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: a(.14)),
    );
  }

  @override
  bool shouldRepaint(GlassRimPainter old) =>
      old.radius != radius || old.intensity != intensity;
}

/// Dibuja [painter] una sola vez en una imagen pequeña. Los degradados son suaves, así
/// que estirarla a 1080p no se nota, y pintar una textura cuesta casi nada.
/// (Medido en la tele: los degradados radiales a pantalla completa costaban ~19 ms
/// por fotograma; como imagen, menos de 1 ms.)
ui.Image _bake(CustomPainter painter, int w, int h) {
  final rec = ui.PictureRecorder();
  painter.paint(Canvas(rec), Size(w.toDouble(), h.toDouble()));
  final picture = rec.endRecording();
  final image = picture.toImageSync(w, h);
  picture.dispose();
  return image;
}

/// Colores de cada tema: base + manchas (x, y, radio relativos, color).
const themeBlobs = <BgTheme, (Color, List<(double, double, double, Color)>)>{
  BgTheme.aurora: (Color(0xFF05070D), [
    (0.12, 0.10, 0.95, Color(0x663A5BFF)),
    (0.88, 0.18, 0.80, Color(0x55A14BFF)),
    (0.70, 0.95, 0.90, Color(0x4400C2B8)),
    (0.18, 0.92, 0.60, Color(0x33FF6A3D)),
  ]),
  BgTheme.sunset: (Color(0xFF0D0507), [
    (0.10, 0.12, 0.95, Color(0x66FF5E3A)),
    (0.85, 0.15, 0.85, Color(0x55FF2D87)),
    (0.65, 0.95, 0.90, Color(0x44FFB13B)),
    (0.20, 0.90, 0.60, Color(0x337A3BFF)),
  ]),
  BgTheme.ocean: (Color(0xFF03080C), [
    (0.15, 0.10, 0.95, Color(0x6600A8E8)),
    (0.85, 0.20, 0.80, Color(0x5500D2B4)),
    (0.70, 0.95, 0.90, Color(0x44206CFF)),
    (0.15, 0.90, 0.60, Color(0x3300FFC8)),
  ]),
  BgTheme.forest: (Color(0xFF040A06), [
    (0.12, 0.10, 0.95, Color(0x5530C26B)),
    (0.88, 0.18, 0.80, Color(0x44B6E34A)),
    (0.70, 0.95, 0.90, Color(0x44108A7A)),
    (0.18, 0.92, 0.60, Color(0x33FFD35A)),
  ]),
  BgTheme.graphite: (Color(0xFF070708), [
    (0.12, 0.10, 0.95, Color(0x40A0A8B8)),
    (0.88, 0.18, 0.80, Color(0x30C8C8D0)),
    (0.70, 0.95, 0.90, Color(0x30707888)),
    (0.18, 0.92, 0.60, Color(0x20FFFFFF)),
  ]),
  BgTheme.dawn: (Color(0xFF0C0608), [
    (0.12, 0.10, 0.95, Color(0x66FF7A59)),
    (0.88, 0.18, 0.80, Color(0x559B6BFF)),
    (0.70, 0.95, 0.90, Color(0x443FA9F5)),
    (0.18, 0.92, 0.60, Color(0x33FFC857)),
  ]),
  BgTheme.day: (Color(0xFF04090E), [
    (0.12, 0.10, 0.95, Color(0x662E9BFF)),
    (0.88, 0.18, 0.80, Color(0x5500C6D8)),
    (0.70, 0.95, 0.90, Color(0x4460B8FF)),
    (0.18, 0.92, 0.60, Color(0x30FFE08A)),
  ]),
  BgTheme.night: (Color(0xFF030409), [
    (0.12, 0.10, 0.95, Color(0x55283CB8)),
    (0.88, 0.18, 0.80, Color(0x44502A9E)),
    (0.70, 0.95, 0.90, Color(0x33104E78)),
    (0.18, 0.92, 0.60, Color(0x22A03C8C)),
  ]),
};

/// Fondo de pantalla del [theme], precalculado como textura.
///
/// Con [animated], la textura "flota" muy despacio (deriva + zoom suave). Solo mueve una
/// imagen ya hecha con una transformación, así que cuesta lo mismo que dibujarla quieta.
/// Al cambiar de tema se funde con el anterior.
class AuroraBackground extends StatelessWidget {
  const AuroraBackground({super.key, required this.theme, required this.animated, this.motion});

  final BgTheme theme;
  final bool animated;
  final ValueNotifier<bool>? motion;

  static final _cache = <BgTheme, ui.Image>{};
  static ui.Image imageFor(BgTheme t) {
    final hit = _cache.remove(t);
    if (hit != null) return _cache[t] = hit;
    // Una textura visible y la anterior durante el fundido.
    if (_cache.length >= 2) _cache.remove(_cache.keys.first)!.dispose();
    return _cache[t] = _bake(LandscapePainter(t), 960, 540);
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: ValueListenableBuilder<bool>(
          key: ValueKey(theme),
          valueListenable: motion ?? _always,
          builder: (_, enabled, child) => TickerMode(enabled: enabled, child: child!),
          child: _Drift(
            animated: animated,
            child: SizedBox.expand(
              child: RawImage(
                image: imageFor(theme),
                fit: BoxFit.fill,
                filterQuality: FilterQuality.low,
              ),
            ),
          ),
        ),
      ),
    );
  }

  static final _always = ValueNotifier(true);
}

class _Drift extends StatefulWidget {
  const _Drift({required this.animated, required this.child});
  final bool animated;
  final Widget child;

  @override
  State<_Drift> createState() => _DriftState();
}

class _DriftState extends State<_Drift> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 40));

  @override
  void initState() {
    super.initState();
    if (widget.animated) _c.repeat();
  }

  @override
  void didUpdateWidget(_Drift old) {
    super.didUpdateWidget(old);
    if (widget.animated && !_c.isAnimating) _c.repeat();
    if (!widget.animated) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.animated) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = _c.value * 2 * math.pi;
        // Lissajous lento: nunca se repite exactamente igual a simple vista.
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..translateByDouble(math.sin(t) * 9, math.cos(t * 2) * 4, 0, 1)
            ..scaleByDouble(1.04, 1.04, 1, 1),
          child: child,
        );
      },
    );
  }
}

/// Botón de cápsula: icono blanco; al enfocarlo se convierte en una pastilla blanca con
/// el texto (como los botones de Apple TV). Se usa en la barra superior y en el panel.
class GlassPillButton extends StatefulWidget {
  const GlassPillButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.focusNode,
    this.onFocused,
    this.autofocus = false,
    this.alwaysShowLabel = false,
    this.iconOnly = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final FocusNode? focusNode;
  final VoidCallback? onFocused;
  final bool autofocus;
  final bool alwaysShowLabel;
  final bool iconOnly;

  @override
  State<GlassPillButton> createState() => _GlassPillButtonState();
}

class _GlassPillButtonState extends State<GlassPillButton> {
  static const _anim = Duration(milliseconds: 200);
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final fg = _focus ? const Color(0xFF0B0F14) : Colors.white;
    final showLabel = !widget.iconOnly && (_focus || widget.alwaysShowLabel);
    return FocusableActionDetector(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onFocusChange: (f) {
        setState(() => _focus = f);
        if (f) widget.onFocused?.call();
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          widget.onPressed();
          return null;
        }),
      },
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: _anim,
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.symmetric(horizontal: _focus && !widget.iconOnly ? 16 : 10, vertical: 10),
          decoration: BoxDecoration(
            color: _focus ? Colors.white.withValues(alpha: 0.95) : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, size: 20, color: fg, semanticLabel: showLabel ? null : widget.label),
              AnimatedSize(
                duration: _anim,
                curve: Curves.easeOutCubic,
                child: showLabel
                    ? Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          widget.label,
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: fg),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Colores de las partículas de un tema: sus manchas, opacas, más blanco.
List<Color> themeParticleColors(BgTheme t) => [
      for (final b in themeBlobs[t]!.$2) b.$4.withValues(alpha: 1),
      Colors.white,
      Colors.white,
    ];
