// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// "Fondo de cine": la imagen de lo enfocado (una peli de Plex, lo que suena) llena la
/// pantalla con un fundido, bajo un velo oscuro que deja legibles la cabecera y las filas.
///
/// Rendimiento (GPU PowerVR): la imagen y el velo se funden pintándose con su propia
/// opacidad (sin capa intermedia), y el velo es una textura pequeña precalculada en vez
/// de degradados a pantalla completa.
class CinemaBackdrop extends StatefulWidget {
  const CinemaBackdrop({super.key, required this.image});

  /// JPEG/PNG a mostrar; null = sin fondo de cine (se ve el tema normal).
  final ValueListenable<Uint8List?> image;

  @override
  State<CinemaBackdrop> createState() => _CinemaBackdropState();
}

class _CinemaBackdropState extends State<CinemaBackdrop> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    reverseDuration: const Duration(milliseconds: 260),
  );
  late final _fade = CurvedAnimation(parent: _c, curve: Curves.easeOut);

  /// La imagen que se está viendo (o desvaneciendo).
  Uint8List? _shown;

  static ui.Image? _scrimImage;

  /// Velo: oscuro abajo (filas) y a la izquierda (título); claro arriba a la derecha.
  static ui.Image get _scrim => _scrimImage ??= () {
        const w = 256.0, h = 144.0;
        final rec = ui.PictureRecorder();
        final c = Canvas(rec);
        const rect = Rect.fromLTWH(0, 0, w, h);
        c.drawRect(
          rect,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x66000000), Color(0x40000000), Color(0xB8000000), Color(0xF2000000)],
              stops: [0, 0.22, 0.55, 1],
            ).createShader(rect),
        );
        c.drawRect(
          rect,
          Paint()
            ..shader = const LinearGradient(
              colors: [Color(0xA6000000), Color(0x00000000)],
              stops: [0, 0.62],
            ).createShader(rect),
        );
        return rec.endRecording().toImageSync(w.toInt(), h.toInt());
      }();

  @override
  void initState() {
    super.initState();
    widget.image.addListener(_onImage);
    _c.addStatusListener(_onStatus);
  }

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Aquí y no en initState: precargar la imagen necesita el contexto ya montado.
    if (!_started) {
      _started = true;
      _onImage();
    }
  }

  @override
  void dispose() {
    widget.image.removeListener(_onImage);
    _c.dispose();
    super.dispose();
  }

  void _onImage() {
    final next = widget.image.value;
    if (identical(next, _shown) && next != null) {
      _c.forward();
      return;
    }
    if (_shown == null && next != null) {
      // Decodificar antes de aparecer: así el fundido no empieza con la imagen a medias.
      final provider = MemoryImage(next);
      precacheImage(provider, context).whenComplete(() {
        if (!mounted || !identical(widget.image.value, next)) return;
        setState(() => _shown = next);
        _c.forward();
      });
    } else {
      // Había otra imagen: se desvanece y, al terminar, entra la nueva (ver _onStatus).
      _c.reverse();
    }
  }

  void _onStatus(AnimationStatus s) {
    if (s != AnimationStatus.dismissed) return;
    setState(() => _shown = null);
    if (widget.image.value != null) _onImage();
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _shown;
    if (bytes == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.memory(
              bytes,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              opacity: _fade,
            ),
            RawImage(
              image: _scrim,
              fit: BoxFit.fill,
              filterQuality: FilterQuality.low,
              opacity: _fade,
            ),
          ],
        ),
      ),
    );
  }
}
