// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'particles.dart';
import 'prefs.dart';
import 'weather.dart';

/// "Fondo vivo": el tema del fondo según la hora y el tiempo que hace.
///
/// Con lluvia, nieve, tormenta o niebla → Grafito (gris). Si no, por la hora:
/// Amanecer (6:00–9:30), Día (9:30–17:30), Atardecer (17:30–21:00) y Noche.
BgTheme liveTheme(DateTime now, WeatherData? weather) {
  switch (weather?.kind) {
    case WeatherKind.rain ||
          WeatherKind.drizzle ||
          WeatherKind.storm ||
          WeatherKind.snow ||
          WeatherKind.fog:
      return BgTheme.graphite;
    default:
  }
  final h = now.hour + now.minute / 60;
  if (h >= 6 && h < 9.5) return BgTheme.dawn;
  if (h >= 9.5 && h < 17.5) return BgTheme.day;
  if (h >= 17.5 && h < 21) return BgTheme.sunset;
  return BgTheme.night;
}

/// "Fondo vivo": las partículas se vuelven lluvia o nieve cuando llueve o nieva.
ParticleMode liveParticles(WeatherData? weather) => switch (weather?.kind) {
      WeatherKind.rain || WeatherKind.drizzle || WeatherKind.storm => ParticleMode.rain,
      WeatherKind.snow => ParticleMode.snow,
      _ => ParticleMode.bokeh,
    };
