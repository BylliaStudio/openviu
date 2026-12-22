// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'prefs.dart';

/// Una ilustración por tema. Se rasteriza una vez, fuera de las animaciones de foco.
class LandscapePainter extends CustomPainter {
  const LandscapePainter(this.theme);

  final BgTheme theme;

  // Cielo alto, neblina, horizonte, luz.
  static const _colors = {
    BgTheme.aurora: (0xFF121D3F, 0xFF496C9F, 0xFF68C7B9, 0xFFDDFFEE),
    BgTheme.sunset: (0xFF242442, 0xFFA36379, 0xFFFFAB73, 0xFFFFF1CA),
    BgTheme.ocean: (0xFF0D2947, 0xFF2878A1, 0xFF6ACBD3, 0xFFE9FFFC),
    BgTheme.forest: (0xFF0D282C, 0xFF3B8074, 0xFFAEC7A1, 0xFFFFF6CC),
    BgTheme.graphite: (0xFF1E2431, 0xFF566477, 0xFF98A6B7, 0xFFE4ECF5),
    BgTheme.dawn: (0xFF25294B, 0xFF897EB6, 0xFFFFBBA0, 0xFFFFF2DB),
    BgTheme.day: (0xFF0F2845, 0xFF447FAB, 0xFFA0CDE4, 0xFFFFFCE9),
    BgTheme.night: (0xFF0D1631, 0xFF39477E, 0xFF888BC5, 0xFFE5EDFF),
  };

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 960, size.height / 540);
    const frame = Rect.fromLTWH(0, 0, 960, 540);
    const dark = Color(0xFF090D16);
    final (sky, mist, edge, light) = _colors[theme]!;
    final rng = math.Random(41);
    final brush = Paint();
    void wash(Gradient gradient) {
      canvas.drawRect(frame, Paint()..shader = gradient.createShader(frame));
    }

    wash(
      LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(sky), Color(mist), Color(edge), dark],
        stops: const [0, .23, .326, .55],
      ),
    );
    const sun = Offset(560, 134);
    if (theme != BgTheme.graphite) {
      final glow = Color(light);
      canvas.drawCircle(
        sun,
        114,
        brush
          ..shader = RadialGradient(
            colors: [
              glow.withValues(alpha: .64),
              glow.withValues(alpha: .12),
              glow.withValues(alpha: 0),
            ],
            stops: const [0, .4, 1],
          ).createShader(Rect.fromCircle(center: sun, radius: 114)),
      );
      brush.shader = null;
      canvas.drawCircle(sun, 15, brush..color = glow);
      if (theme == BgTheme.night || theme == BgTheme.aurora) {
        final stars = math.Random(5);
        for (var i = 0; i < 145; i++) {
          final p = Offset(stars.nextDouble() * 960, stars.nextDouble() * 128);
          canvas.drawCircle(
            p,
            .25 + stars.nextDouble() * .55,
            brush
              ..color = Colors.white.withValues(alpha: stars.nextDouble() * .7),
          );
        }
      }
    }

    // Crestas irregulares con capas de bruma entre ellas. La silueta se mantiene
    // al cambiar de hora para que la transición no duplique las montañas.
    void ridge(
      List<double> heights,
      Color top,
      Color bottom,
      double roughness,
    ) {
      final path = Path()..moveTo(0, 540);
      var jitter = 0.0;
      for (var x = 0; x < 960; x++) {
        final t = x / 960 * (heights.length - 1);
        final i = t.floor();
        jitter = jitter * .88 + (rng.nextDouble() - .5) * roughness;
        final y = heights[i] + (heights[i + 1] - heights[i]) * (t - i);
        path.lineTo(x.toDouble(), y + jitter);
      }
      path.lineTo(960, 540);
      path.close();
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [top, bottom],
          ).createShader(Rect.fromLTRB(0, path.getBounds().top, 960, 268)),
      );
    }

    final rock = Color(sky);
    final haze = Color(mist);
    ridge(
      [
        116,
        128,
        142,
        135,
        143,
        128,
        153,
        145,
        159,
        165,
        142,
        154,
        130,
        148,
        128,
        108,
        116,
      ],
      Color.lerp(rock, haze, .62)!,
      Color(edge),
      2.4,
    );
    ridge(
      [
        146,
        138,
        150,
        144,
        122,
        142,
        158,
        168,
        173,
        187,
        172,
        166,
        145,
        125,
        133,
        117,
        127,
      ],
      Color.lerp(rock, haze, .32)!,
      haze,
      1.8,
    );
    ridge(
      [
        106,
        119,
        150,
        164,
        151,
        179,
        187,
        192,
        209,
        196,
        186,
        175,
        169,
        159,
        162,
        136,
        107,
      ],
      rock,
      Color.lerp(rock, haze, .55)!,
      1.3,
    );
    ridge(
      [
        185,
        165,
        151,
        126,
        150,
        162,
        179,
        201,
        207,
        219,
        211,
        198,
        181,
        160,
        127,
        111,
        85,
      ],
      dark,
      Color.lerp(rock, dark, .52)!,
      1.1,
    );
    wash(
      LinearGradient(
        colors: [
          dark,
          dark.withValues(alpha: .74),
          dark.withValues(alpha: 0),
          dark.withValues(alpha: .20),
          dark.withValues(alpha: .89),
        ],
        stops: const [0, .29, .55, .66, 1],
      ),
    );
    wash(
      const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x90090D16), Color(0x00090D16), Color(0x00090D16), dark],
        stops: [0, .20, .31, .56],
      ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(LandscapePainter old) => theme != old.theme;
}
