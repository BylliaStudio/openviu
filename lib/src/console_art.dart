// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'dart:math' as math;
import 'package:flutter/material.dart';

enum ConsoleKind { ps5, xbox, nswitch }

/// Contornos de una sola tinta, con un reflejo de cristal suave a tamaño de tarjeta.
class ConsoleArtwork extends StatelessWidget {
  const ConsoleArtwork({
    super.key,
    required this.kind,
    this.color = Colors.white,
    this.width = 100,
    this.height = 80,
  });
  final ConsoleKind kind;
  final Color color;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SizedBox(
      width: width,
      height: height,
      child: CustomPaint(painter: _SilhouettePainter(kind, color)),
    ),
  );
}

class _SilhouettePainter extends CustomPainter {
  const _SilhouettePainter(this.kind, this.color);
  final ConsoleKind kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 120, size.height / 120);
    canvas.save();
    canvas.translate(
      (size.width - 120 * scale) / 2,
      (size.height - 120 * scale) / 2,
    );
    canvas.scale(scale);
    final glass = size.shortestSide >= 40;
    final bounds = const Rect.fromLTWH(0, 0, 120, 120);
    final ink = Paint()..color = color;
    if (glass) {
      ink.shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          color.withValues(alpha: color.a * 0.92),
          color.withValues(alpha: color.a * 0.76),
          color.withValues(alpha: color.a * 0.58),
        ],
        stops: const [0, 0.45, 1],
      ).createShader(bounds);
    }
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeJoin = StrokeJoin.round
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          color,
          color.withValues(alpha: color.a * 0.12),
          color.withValues(alpha: color.a * 0.5),
        ],
        stops: const [0, 0.55, 1],
      ).createShader(bounds);
    void draw(Path shape) {
      canvas.drawPath(shape, ink);
      if (glass) canvas.drawPath(shape, rim);
    }

    switch (kind) {
      case ConsoleKind.ps5:
        // Silueta de la PS5 Slim en la misma vista de la foto: frontal ancho,
        // coronación asimétrica y mando separado a su izquierda.
        draw(
          Path()
            ..moveTo(70, 18)
            ..lineTo(95, 2)
            ..quadraticBezierTo(98, 0, 98, 5)
            ..quadraticBezierTo(99, 13, 107, 10)
            ..lineTo(114, 6)
            ..quadraticBezierTo(117, 4, 116, 10)
            ..lineTo(110, 113)
            ..quadraticBezierTo(110, 118, 104, 119)
            ..lineTo(68, 119)
            ..quadraticBezierTo(63, 119, 64, 114)
            ..lineTo(68, 23)
            ..quadraticBezierTo(68, 20, 70, 18)
            ..close(),
        );
        draw(_dualsense());
      case ConsoleKind.xbox:
        draw(
          Path()..addRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(67, 8, 46, 111),
              const Radius.circular(1.5),
            ),
          ),
        );
        draw(
          Path()
            ..moveTo(5, 91)
            ..quadraticBezierTo(8, 85, 15, 86)
            ..lineTo(23, 88)
            ..lineTo(34, 88)
            ..quadraticBezierTo(47, 82, 51, 93)
            ..lineTo(57, 112)
            ..quadraticBezierTo(59, 120, 52, 119)
            ..lineTo(40, 107)
            ..lineTo(18, 107)
            ..lineTo(7, 119)
            ..quadraticBezierTo(0, 121, 1, 111)
            ..close(),
        );
      case ConsoleKind.nswitch:
        // Solo pantalla y contorno exterior de los Joy-Con; dos separaciones
        // grandes conservan la forma reconocible al reducirla a tamaño de icono.
        draw(Path()..addRect(const Rect.fromLTWH(29, 35, 62, 50)));
        draw(
          Path()
            ..moveTo(24, 35)
            ..lineTo(24, 85)
            ..lineTo(16, 85)
            ..quadraticBezierTo(3, 85, 3, 72)
            ..lineTo(3, 48)
            ..quadraticBezierTo(3, 35, 16, 35)
            ..close(),
        );
        draw(
          Path()
            ..moveTo(96, 35)
            ..lineTo(104, 35)
            ..quadraticBezierTo(117, 35, 117, 48)
            ..lineTo(117, 72)
            ..quadraticBezierTo(117, 85, 104, 85)
            ..lineTo(96, 85)
            ..close(),
        );
    }
    canvas.restore();
  }

  Path _dualsense() => Path()
    ..moveTo(4, 93)
    ..quadraticBezierTo(6, 85, 13, 85)
    ..quadraticBezierTo(26, 83, 41, 85)
    ..quadraticBezierTo(48, 85, 51, 94)
    ..quadraticBezierTo(55, 105, 54, 115)
    ..quadraticBezierTo(53, 122, 47, 119)
    ..lineTo(39, 107)
    ..quadraticBezierTo(37, 105, 33, 105)
    ..lineTo(20, 105)
    ..quadraticBezierTo(16, 105, 14, 108)
    ..lineTo(8, 119)
    ..quadraticBezierTo(2, 123, 1, 115)
    ..quadraticBezierTo(0, 105, 4, 93)
    ..close();

  @override
  bool shouldRepaint(_SilhouettePainter old) =>
      old.kind != kind || old.color != color;
}
