// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Qué hacen las partículas del fondo.
enum ParticleMode {
  /// Luces que suben flotando (lo normal).
  bokeh,

  /// Lluvia: trazos finos que caen rápido, algo inclinados.
  rain,

  /// Nieve: copos pequeños que caen despacio meciéndose.
  snow,
}

/// Partículas de luz que suben flotando, se mecen y titilan (estilo "bokeh"); con
/// [mode] se convierten en lluvia o nieve (fondo vivo según el tiempo).
///
/// Rendimiento: todas se pintan con UNA sola llamada `drawRawAtlas` usando formas
/// precalculadas (un punto difuminado y un trazo) que se tiñen y escalan por partícula.
/// Nada de blur ni de degradados en tiempo real: en la GPU PowerVR de la tele cuesta ~1 ms.
class ParticleField extends StatefulWidget {
  const ParticleField({
    super.key,
    required this.colors,
    this.mode = ParticleMode.bokeh,
    this.count = 34,
    this.minSize = 4,
    this.maxSize = 26,
    this.speed = 1,
    this.opacity = 0.5,
    this.seed = 7,
  });

  final List<Color> colors;
  final ParticleMode mode;

  /// Número de luces en modo [ParticleMode.bokeh] (lluvia y nieve usan el suyo).
  final int count;
  final double minSize;
  final double maxSize;

  /// Multiplicador de velocidad.
  final double speed;
  final double opacity;
  final int seed;

  @override
  State<ParticleField> createState() => _ParticleFieldState();
}

class _Particle {
  _Particle(math.Random r, double minSize, double maxSize)
      : x = r.nextDouble(),
        y = r.nextDouble(),
        depth = r.nextDouble(),
        sway = 0.008 + r.nextDouble() * 0.025,
        swayFreq = 0.15 + r.nextDouble() * 0.35,
        twinkle = 0.3 + r.nextDouble() * 0.9,
        phase = r.nextDouble() * math.pi * 2,
        color = r.nextInt(1 << 16) {
    // Las cercanas (depth→1) son grandes y rápidas; las lejanas, pequeñas y lentas.
    size = minSize + (maxSize - minSize) * depth * depth;
    rise = 0.006 + depth * 0.018;
  }

  final double x, y, depth, sway, swayFreq, twinkle, phase;
  final int color;
  late final double size, rise;
}

class _ParticleFieldState extends State<ParticleField> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _time = ValueNotifier<double>(0);
  late List<_Particle> _particles;

  static ui.Image? _sprite;

  /// Atlas de 96×64: a la izquierda un punto blanco difuminado (64×64) y a la derecha un
  /// trazo vertical suave (16×64) para la lluvia.
  static ui.Image get sprite => _sprite ??= () {
        const s = 64.0;
        final rec = ui.PictureRecorder();
        final c = Canvas(rec);
        const center = Offset(s / 2, s / 2);
        c.drawCircle(
          center,
          s / 2,
          Paint()
            ..shader = const RadialGradient(
              colors: [Color(0xFFFFFFFF), Color(0x99FFFFFF), Color(0x22FFFFFF), Color(0x00FFFFFF)],
              stops: [0, 0.18, 0.55, 1],
            ).createShader(Rect.fromCircle(center: center, radius: s / 2)),
        );
        // Trazo: más brillante abajo (la gota) y desvanecido hacia arriba (la estela).
        for (final (w, a) in const [(6.0, 0x30), (3.0, 0x80), (1.4, 0xFF)]) {
          final rect = Rect.fromLTWH(72 - w / 2, 2, w, 60);
          c.drawRRect(
            RRect.fromRectAndRadius(rect, Radius.circular(w / 2)),
            Paint()
              ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [const Color(0x00FFFFFF), Color.fromARGB(a, 255, 255, 255)],
              ).createShader(rect),
          );
        }
        return rec.endRecording().toImageSync(96, 64);
      }();

  @override
  void initState() {
    super.initState();
    _build();
    _ticker = createTicker((elapsed) => _time.value = elapsed.inMicroseconds / 1e6)..start();
  }

  void _build() {
    final r = math.Random(widget.seed);
    final n = switch (widget.mode) {
      ParticleMode.bokeh => widget.count,
      ParticleMode.rain => 70,
      ParticleMode.snow => 60,
    };
    _particles = List.generate(n, (_) => _Particle(r, widget.minSize, widget.maxSize));
  }

  @override
  void didUpdateWidget(ParticleField old) {
    super.didUpdateWidget(old);
    if (old.count != widget.count || old.maxSize != widget.maxSize || old.mode != widget.mode) {
      _build();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: SizedBox.expand(
            child: CustomPaint(
              painter: _ParticlePainter(
                time: _time,
                particles: _particles,
                colors: widget.colors,
                mode: widget.mode,
                speed: widget.speed,
                opacity: widget.opacity,
              ),
            ),
          ),
        ),
      );
}

class _ParticlePainter extends CustomPainter {
  _ParticlePainter({
    required this.time,
    required this.particles,
    required this.colors,
    required this.mode,
    required this.speed,
    required this.opacity,
  }) : super(repaint: time);

  final ValueNotifier<double> time;
  final List<_Particle> particles;
  final List<Color> colors;
  final ParticleMode mode;
  final double speed;
  final double opacity;

  /// Inclinación de la lluvia (radianes): cae hacia la izquierda.
  static const _tilt = 0.20;
  static final _tiltCos = math.cos(_tilt);
  static final _tiltSin = math.sin(_tilt);

  @override
  void paint(Canvas canvas, Size size) {
    if (particles.isEmpty || colors.isEmpty) return;
    final img = _ParticleFieldState.sprite;
    final n = particles.length;
    final xf = Float32List(n * 4);
    final rects = Float32List(n * 4);
    final cols = Int32List(n);
    final t = time.value;

    for (var i = 0; i < n; i++) {
      final p = particles[i];
      switch (mode) {
        case ParticleMode.bokeh:
          // Sube en bucle (con margen para que entren y salgan por fuera de la pantalla).
          final y = 1.1 - ((1.1 - p.y + t * p.rise * speed) % 1.2);
          final x = p.x + math.sin(t * p.swayFreq + p.phase) * p.sway;
          final scale = p.size / 64;
          // Titileo suave + desvanecido cerca de los bordes de arriba y abajo.
          final tw = 0.55 + 0.45 * math.sin(t * p.twinkle + p.phase);
          final edge = (math.min(y + 0.1, 1.1 - y) * 4).clamp(0.0, 1.0);
          final a = (opacity * tw * edge * (0.45 + 0.55 * p.depth)).clamp(0.0, 1.0);
          xf[i * 4] = scale;
          xf[i * 4 + 2] = x * size.width - 32 * scale;
          xf[i * 4 + 3] = y * size.height - 32 * scale;
          rects[i * 4 + 2] = 64;
          rects[i * 4 + 3] = 64;
          cols[i] = colors[p.color % colors.length].withValues(alpha: a).toARGB32();

        case ParticleMode.rain:
          // Cae rápido; las cercanas, más largas y veloces. Se mueve en la dirección del trazo.
          final y = ((p.y + t * (0.75 + p.depth * 0.9) * speed) % 1.25) - 0.12;
          final cx = (p.x * 1.2 - y * _tiltSin * size.height / size.width) * size.width;
          final cy = y * size.height;
          final scale = (20 + p.depth * 34) / 64;
          final scos = scale * _tiltCos, ssin = scale * _tiltSin;
          xf[i * 4] = scos;
          xf[i * 4 + 1] = ssin;
          // Ancla en el centro del trazo (8, 32 dentro de su rectángulo de 16×64).
          xf[i * 4 + 2] = cx - scos * 8 + ssin * 32;
          xf[i * 4 + 3] = cy - ssin * 8 - scos * 32;
          rects[i * 4] = 64;
          rects[i * 4 + 2] = 80;
          rects[i * 4 + 3] = 64;
          cols[i] = const Color(0xFFCFE6FF)
              .withValues(alpha: (opacity * (0.25 + 0.5 * p.depth)).clamp(0.0, 1.0))
              .toARGB32();

        case ParticleMode.snow:
          final y = ((p.y + t * (0.025 + p.depth * 0.05) * speed) % 1.2) - 0.1;
          final x = p.x + math.sin(t * p.swayFreq * 1.6 + p.phase) * p.sway * 1.8;
          final scale = (3 + p.depth * 8) / 64;
          final edge = (math.min(y + 0.1, 1.1 - y) * 5).clamp(0.0, 1.0);
          xf[i * 4] = scale;
          xf[i * 4 + 2] = x * size.width - 32 * scale;
          xf[i * 4 + 3] = y * size.height - 32 * scale;
          rects[i * 4 + 2] = 64;
          rects[i * 4 + 3] = 64;
          cols[i] = Colors.white
              .withValues(alpha: (opacity * 1.5 * edge * (0.4 + 0.6 * p.depth)).clamp(0.0, 1.0))
              .toARGB32();
      }
    }
    canvas.drawRawAtlas(
      img,
      xf,
      rects,
      cols,
      BlendMode.modulate,
      null,
      Paint()
        ..blendMode = BlendMode.plus // la luz se suma: brilla sin oscurecer
        ..filterQuality = FilterQuality.low,
    );
  }

  @override
  bool shouldRepaint(_ParticlePainter old) =>
      old.particles != particles ||
      old.colors != colors ||
      old.opacity != opacity ||
      old.mode != mode;
}
