// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Ciudades para el tiempo (sin GPS en la tele: se elige en "Personalizar").
const cities = <(String, double, double)>[
  ('Madrid', 40.4168, -3.7038),
  ('Barcelona', 41.3874, 2.1686),
  ('Valencia', 39.4699, -0.3763),
  ('Sevilla', 37.3891, -5.9845),
  ('Zaragoza', 41.6488, -0.8891),
  ('Málaga', 36.7213, -4.4214),
  ('Bilbao', 43.2630, -2.9350),
  ('Murcia', 37.9922, -1.1307),
  ('Palma', 39.5696, 2.6502),
  ('Las Palmas', 28.1235, -15.4363),
  ('Valladolid', 41.6523, -4.7245),
  ('A Coruña', 43.3623, -8.4115),
  ('Alicante', 38.3452, -0.4810),
  ('Granada', 37.1773, -3.5986),
];

enum WeatherKind { clear, partly, cloudy, fog, drizzle, rain, snow, storm }

const weatherLabels = {
  WeatherKind.clear: 'Despejado',
  WeatherKind.partly: 'Poco nuboso',
  WeatherKind.cloudy: 'Nublado',
  WeatherKind.fog: 'Niebla',
  WeatherKind.drizzle: 'Llovizna',
  WeatherKind.rain: 'Lluvia',
  WeatherKind.snow: 'Nieve',
  WeatherKind.storm: 'Tormenta',
};

/// Códigos WMO de Open-Meteo → tipo de icono.
WeatherKind kindFromWmo(int code) => switch (code) {
      0 => WeatherKind.clear,
      1 || 2 => WeatherKind.partly,
      3 => WeatherKind.cloudy,
      45 || 48 => WeatherKind.fog,
      >= 51 && <= 57 => WeatherKind.drizzle,
      >= 61 && <= 67 || >= 80 && <= 82 => WeatherKind.rain,
      >= 71 && <= 77 || 85 || 86 => WeatherKind.snow,
      >= 95 => WeatherKind.storm,
      _ => WeatherKind.cloudy,
    };

class WeatherData {
  const WeatherData({
    required this.city,
    required this.temp,
    required this.min,
    required this.max,
    required this.kind,
    required this.isDay,
    required this.fetchedAt,
  });

  final String city;
  final double temp;
  final double min;
  final double max;
  final WeatherKind kind;
  final bool isDay;
  final DateTime fetchedAt;
}

/// Tiempo actual de Open-Meteo (gratis, sin clave). Solo se envían las coordenadas de
/// la ciudad elegida.
Future<WeatherData> fetchWeather(int cityIndex) async {
  final (name, lat, lon) = cities[cityIndex.clamp(0, cities.length - 1)];
  final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
    'latitude': '$lat',
    'longitude': '$lon',
    'current': 'temperature_2m,weather_code,is_day',
    'daily': 'temperature_2m_max,temperature_2m_min',
    'forecast_days': '1',
    'timezone': 'auto',
  });
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final req = await client.getUrl(uri);
    final res = await req.close().timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
    final body = jsonDecode(await res.transform(utf8.decoder).join()) as Map<String, dynamic>;
    final cur = body['current'] as Map<String, dynamic>;
    final daily = body['daily'] as Map<String, dynamic>;
    return WeatherData(
      city: name,
      temp: (cur['temperature_2m'] as num).toDouble(),
      min: ((daily['temperature_2m_min'] as List).first as num).toDouble(),
      max: ((daily['temperature_2m_max'] as List).first as num).toDouble(),
      kind: kindFromWmo((cur['weather_code'] as num).toInt()),
      isDay: (cur['is_day'] as num) == 1,
      fetchedAt: DateTime.now(),
    );
  } finally {
    client.close();
  }
}

// ───────────────────────────── Icono animado ─────────────────────────────

/// Icono del tiempo dibujado a mano y animado en bucle (sol que gira, nubes que flotan,
/// lluvia/nieve que cae, rayo que destella). Es una zona pequeña: casi no gasta GPU.
class WeatherIcon extends StatefulWidget {
  const WeatherIcon({super.key, required this.kind, required this.isDay, this.size = 44});
  final WeatherKind kind;
  final bool isDay;
  final double size;

  @override
  State<WeatherIcon> createState() => _WeatherIconState();
}

class _WeatherIconState extends State<WeatherIcon> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _WeatherPainter(_c, widget.kind, widget.isDay),
        ),
      );
}

class _WeatherPainter extends CustomPainter {
  _WeatherPainter(this.t, this.kind, this.isDay) : super(repaint: t);
  final Animation<double> t;
  final WeatherKind kind;
  final bool isDay;

  static const _sun = Color(0xFFFFC94A);
  static const _moon = Color(0xFFE8ECFF);
  static const _cloud = Color(0xF2FFFFFF);
  static const _cloudDark = Color(0xFFB9C2D3);
  static const _drop = Color(0xFF7CC4FF);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final v = t.value; // 0..1 en bucle
    final wave = math.sin(v * 2 * math.pi);
    switch (kind) {
      case WeatherKind.clear:
        isDay ? _drawSun(canvas, Offset(s / 2, s / 2), s * 0.22, v, s) : _drawMoon(canvas, s, v);
      case WeatherKind.partly:
        if (isDay) {
          _drawSun(canvas, Offset(s * 0.62, s * 0.36), s * 0.16, v, s * 0.7);
        } else {
          _drawMoonAt(canvas, Offset(s * 0.64, s * 0.34), s * 0.16);
        }
        _drawCloud(canvas, Offset(s * 0.44 + wave * s * 0.03, s * 0.62), s * 0.58, _cloud);
      case WeatherKind.cloudy:
        _drawCloud(canvas, Offset(s * 0.60 - wave * s * 0.03, s * 0.42), s * 0.45, _cloudDark);
        _drawCloud(canvas, Offset(s * 0.44 + wave * s * 0.04, s * 0.62), s * 0.62, _cloud);
      case WeatherKind.fog:
        final p = Paint()
          ..strokeWidth = s * 0.07
          ..strokeCap = StrokeCap.round
          ..color = _cloud.withValues(alpha: 0.85);
        for (var i = 0; i < 3; i++) {
          final dx = math.sin((v + i / 3) * 2 * math.pi) * s * 0.06;
          final y = s * (0.32 + i * 0.18);
          canvas.drawLine(Offset(s * 0.18 + dx, y), Offset(s * 0.82 + dx, y), p);
        }
      case WeatherKind.drizzle || WeatherKind.rain:
        _drawFalling(canvas, s, v, heavy: kind == WeatherKind.rain, snow: false);
        _drawCloud(canvas, Offset(s * 0.5 + wave * s * 0.02, s * 0.42), s * 0.66, _cloud);
      case WeatherKind.snow:
        _drawFalling(canvas, s, v, heavy: false, snow: true);
        _drawCloud(canvas, Offset(s * 0.5 + wave * s * 0.02, s * 0.42), s * 0.66, _cloud);
      case WeatherKind.storm:
        // Destello breve dos veces por ciclo.
        final flash = (v % 0.5) < 0.06;
        _drawBolt(canvas, s, flash ? 1 : 0.55);
        _drawCloud(canvas, Offset(s * 0.5 + wave * s * 0.02, s * 0.40), s * 0.66,
            flash ? _cloud : _cloudDark);
    }
  }

  void _drawSun(Canvas canvas, Offset c, double r, double v, double s) {
    // Halo que respira + rayos girando despacio.
    final pulse = 0.5 + 0.5 * math.sin(v * 4 * math.pi);
    canvas.drawCircle(
      c,
      r * (1.7 + 0.15 * pulse),
      Paint()
        ..shader = RadialGradient(colors: [_sun.withValues(alpha: 0.35), _sun.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: c, radius: r * 1.9)),
    );
    final ray = Paint()
      ..color = _sun
      ..strokeWidth = s * 0.045
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 8; i++) {
      final a = v * 2 * math.pi / 4 + i * math.pi / 4;
      final d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(c + d * r * 1.35, c + d * r * 1.75, ray);
    }
    canvas.drawCircle(c, r, Paint()..color = _sun);
  }

  void _drawMoon(Canvas canvas, double s, double v) {
    _drawMoonAt(canvas, Offset(s * 0.48, s * 0.5), s * 0.24);
    // Estrellas que parpadean desfasadas.
    for (final (x, y, ph) in const [(0.80, 0.24, 0.0), (0.74, 0.70, 0.4), (0.20, 0.22, 0.7)]) {
      final a = 0.25 + 0.75 * (0.5 + 0.5 * math.sin((v + ph) * 2 * math.pi * 2));
      canvas.drawCircle(Offset(s * x, s * y), s * 0.035, Paint()..color = _moon.withValues(alpha: a));
    }
  }

  void _drawMoonAt(Canvas canvas, Offset c, double r) {
    final path = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: c, radius: r)),
      Path()..addOval(Rect.fromCircle(center: c + Offset(r * 0.55, -r * 0.35), radius: r * 0.85)),
    );
    canvas.drawPath(path, Paint()..color = _moon);
  }

  void _drawCloud(Canvas canvas, Offset c, double w, Color color) {
    final h = w * 0.42;
    final p = Paint()..color = color;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: c + Offset(0, h * 0.18), width: w, height: h * 0.64),
        Radius.circular(h * 0.32),
      ),
      p,
    );
    canvas.drawCircle(c + Offset(-w * 0.18, -h * 0.02), h * 0.36, p);
    canvas.drawCircle(c + Offset(w * 0.10, -h * 0.18), h * 0.48, p);
  }

  void _drawFalling(Canvas canvas, double s, double v, {required bool heavy, required bool snow}) {
    final n = heavy ? 4 : 3;
    final speed = snow ? 1.0 : 2.0;
    for (var i = 0; i < n; i++) {
      final phase = ((v * speed) + i / n) % 1.0;
      final x = s * (0.30 + i * (0.42 / (n - 1)));
      final y = s * (0.55 + phase * 0.40);
      final alpha = (1 - phase).clamp(0.0, 1.0);
      if (snow) {
        canvas.drawCircle(Offset(x + math.sin(phase * 6) * s * 0.03, y), s * 0.045,
            Paint()..color = Colors.white.withValues(alpha: alpha));
      } else {
        canvas.drawLine(
          Offset(x, y),
          Offset(x - s * 0.03, y + s * (heavy ? 0.12 : 0.08)),
          Paint()
            ..color = _drop.withValues(alpha: alpha)
            ..strokeWidth = s * 0.05
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  void _drawBolt(Canvas canvas, double s, double alpha) {
    final path = Path()
      ..moveTo(s * 0.52, s * 0.48)
      ..lineTo(s * 0.38, s * 0.74)
      ..lineTo(s * 0.50, s * 0.74)
      ..lineTo(s * 0.42, s * 0.95)
      ..lineTo(s * 0.66, s * 0.64)
      ..lineTo(s * 0.53, s * 0.64)
      ..lineTo(s * 0.62, s * 0.48)
      ..close();
    canvas.drawPath(path, Paint()..color = _sun.withValues(alpha: alpha));
  }

  @override
  bool shouldRepaint(_WeatherPainter old) => old.kind != kind || old.isDay != isDay;
}
