// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'src/app_identity.dart';
import 'src/home_screen.dart';

/// `--dart-define=PERF=true` escribe en logcat el tiempo medio por fotograma.
const _perf = bool.fromEnvironment('PERF');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      appName,
    ], await rootBundle.loadString('LICENSE'));
  });
  // Tele con poca memoria (1,8 GB): la caché de imágenes ya decodificadas, acotada.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 48 << 20;
  if (_perf) _logFrameTimings();
  runApp(const OpenviuApp());
}

void _logFrameTimings() {
  final build = <int>[], raster = <int>[];
  SchedulerBinding.instance.addTimingsCallback((timings) {
    for (final t in timings) {
      build.add(t.buildDuration.inMicroseconds);
      raster.add(t.rasterDuration.inMicroseconds);
    }
    if (build.length >= 60) {
      double avg(List<int> l) => l.reduce((a, b) => a + b) / l.length / 1000;
      int worst(List<int> l) => l.reduce((a, b) => a > b ? a : b) ~/ 1000;
      final slow = [
        for (var i = 0; i < build.length; i++)
          if (build[i] + raster[i] > 16667) i,
      ].length;
      debugPrint(
        'PERF frames=${build.length} build=${avg(build).toStringAsFixed(1)}ms '
        'raster=${avg(raster).toStringAsFixed(1)}ms worstRaster=${worst(raster)}ms slow=$slow',
      );
      build.clear();
      raster.clear();
    }
  });
}

class OpenviuApp extends StatelessWidget {
  const OpenviuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF3A5BFF),
        // Sin "halo" gris de Material: el foco lo dibujamos nosotros.
        focusColor: Colors.transparent,
        splashFactory: NoSplash.splashFactory,
      ),
      home: const HomeScreen(),
    );
  }
}
