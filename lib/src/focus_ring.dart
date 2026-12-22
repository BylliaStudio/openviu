// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'prefs.dart';

/// Borde animado de la tarjeta enfocada, con los colores de cada app (su color de acento
/// y dos tonos derivados). Solo existe en la tarjeta enfocada: una sola animación a la vez.
class FocusRing extends StatefulWidget {
  const FocusRing({
    super.key,
    required this.style,
    required this.accent,
    required this.radius,
  });

  final FocusRingStyle style;
  final Color accent;
  final double radius;

  @override
  State<FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<FocusRing>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.style == FocusRingStyle.off) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          isComplex: false,
          willChange: true,
          painter: _RingPainter(_c, widget.style, widget.accent, widget.radius),
        ),
      ),
    );
  }
}

/// Paleta de una app a partir de su acento: el acento, un tono vecino más claro y blanco.
List<Color> ringPalette(Color accent) {
  final hsl = HSLColor.fromColor(accent);
  final light = hsl
      .withLightness((hsl.lightness + 0.25).clamp(0.0, 0.85))
      .toColor();
  final shifted = hsl
      .withHue((hsl.hue + 40) % 360)
      .withSaturation((hsl.saturation + 0.1).clamp(0.0, 1.0))
      .withLightness((hsl.lightness + 0.1).clamp(0.3, 0.75))
      .toColor();
  return [accent, shifted, light, Colors.white];
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.t, this.style, this.accent, this.radius)
    : super(repaint: t);
  final AnimationController t;
  final FocusRingStyle style;
  final Color accent;
  final double radius;
  late final _palette = ringPalette(accent);
  Size? _lastSize;
  ui.PathMetric? _edge;

  // El reflejo aprovecha el mismo reloj que el borde y solo cruza una vez.
  void _shine(Canvas canvas, Rect bounds) {
    final ms = t.lastElapsedDuration?.inMilliseconds ?? 0;
    if (ms < 35 || ms > 685) return;
    final x =
        bounds.left +
        (bounds.width + 2 * bounds.height) *
            Curves.easeInOut.transform((ms - 35) / 650) -
        bounds.height;
    final half = Offset(bounds.height * .58, bounds.height * .22);
    final center = Offset(x, bounds.center.dy);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bounds, Radius.circular(radius)),
      Paint()
        ..shader = ui.Gradient.linear(
          center - half,
          center + half,
          const [Color(0x00FFFFFF), Color(0x52FFFFFF), Color(0x00FFFFFF)],
          const [0, .5, 1],
        ),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final pal = _palette;
    final v = t.value;
    // El lienzo incluye un margen para el halo, dentro del RepaintBoundary.
    final card = (Offset.zero & size).deflate(9);
    _shine(canvas, card);
    final rect = card.inflate(3);
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius + 3));
    switch (style) {
      case FocusRingStyle.aurora:
        // Degradado cónico que gira alrededor de la tarjeta.
        final shader = SweepGradient(
          colors: [pal[2], pal[1], pal[3], pal[0], pal[2]],
          stops: const [0, 0.3, 0.5, 0.75, 1],
          transform: GradientRotation(v * 2 * math.pi),
        ).createShader(rect);
        // Halo ancho y suave + línea fina nítida (sin blur: dos trazos).
        canvas.drawRRect(
          rr.inflate(2),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5
            ..shader = shader
            ..color = const Color(0x42FFFFFF),
        );
        canvas.drawRRect(
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..shader = shader,
        );
      case FocusRingStyle.pulse:
        // Late suavemente: el borde crece y brilla al ritmo de una respiración.
        final b = 0.5 + 0.5 * math.sin(v * 2 * math.pi);
        canvas.drawRRect(
          rr.inflate(1 + b),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4 + b * 2
            ..color = pal[0].withValues(alpha: 0.18 + b * 0.25),
        );
        canvas.drawRRect(
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..color = Color.lerp(pal[2], Colors.white, b)!,
        );
      case FocusRingStyle.neon:
        // Tubo de neón del color de la app con un destello que recorre el contorno.
        canvas.drawRRect(
          rr.inflate(2),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 8
            ..color = pal[0].withValues(alpha: 0.30),
        );
        canvas.drawRRect(
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..color = pal[2],
        );
        if (_lastSize != size) {
          _lastSize = size;
          _edge = (Path()..addRRect(rr)).computeMetrics().first;
        }
        final metric = _edge!;
        final len = metric.length;
        final head = v * len;
        const tail = 70.0;
        final comet = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round
          ..shader = ui.Gradient.linear(
            metric.getTangentForOffset(math.max(0, head - tail))!.position,
            metric.getTangentForOffset(head)!.position,
            [Colors.white.withValues(alpha: 0), Colors.white],
          );
        if (head >= tail) {
          canvas.drawPath(metric.extractPath(head - tail, head), comet);
        } else {
          // El destello cruza el punto de inicio del contorno.
          canvas.drawPath(metric.extractPath(len - (tail - head), len), comet);
          canvas.drawPath(metric.extractPath(0, head), comet);
        }
      case FocusRingStyle.off:
        break;
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.style != style || old.accent != accent || old.radius != radius;
}
