// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openviu/src/apps_channel.dart';
import 'package:openviu/src/greeting.dart';
import 'package:openviu/src/live.dart';
import 'package:openviu/src/particles.dart';
import 'package:openviu/src/prefs.dart';
import 'package:openviu/src/search_panel.dart';
import 'package:openviu/src/weather.dart';

TvApp _app(String label) =>
    TvApp(packageName: 'pkg.$label', label: label, accent: const Color(0xFF000000));

WeatherData _weather(WeatherKind kind) => WeatherData(
  city: 'Madrid',
  temp: 20,
  min: 10,
  max: 25,
  kind: kind,
  isDay: true,
  fetchedAt: DateTime(2026),
);

void main() {
  test('El buscador ignora tildes y mayúsculas y prioriza el inicio del nombre', () {
    final apps = [_app('Amazon Music'), _app('YouTube Música'), _app('Museos'), _app('Netflix')];
    expect(searchApps(apps, 'MUS').map((a) => a.label), [
      'Amazon Music',
      'YouTube Música',
      'Museos',
    ]);
    expect(searchApps(apps, 'musica').single.label, 'YouTube Música');
    expect(searchApps(apps, 'flix').single.label, 'Netflix');
    expect(searchApps(apps, '  '), apps);
    expect(searchApps(apps, 'zzz'), isEmpty);
  });

  test('El fondo vivo sigue la hora y se vuelve gris con lluvia', () {
    expect(liveTheme(DateTime(2026, 1, 1, 7), null), BgTheme.dawn);
    expect(liveTheme(DateTime(2026, 1, 1, 12), null), BgTheme.day);
    expect(liveTheme(DateTime(2026, 1, 1, 19), null), BgTheme.sunset);
    expect(liveTheme(DateTime(2026, 1, 1, 23), null), BgTheme.night);
    expect(liveTheme(DateTime(2026, 1, 1, 3), null), BgTheme.night);
    expect(liveTheme(DateTime(2026, 1, 1, 12), _weather(WeatherKind.rain)), BgTheme.graphite);
    expect(liveTheme(DateTime(2026, 1, 1, 12), _weather(WeatherKind.clear)), BgTheme.day);
    expect(liveParticles(_weather(WeatherKind.storm)), ParticleMode.rain);
    expect(liveParticles(_weather(WeatherKind.snow)), ParticleMode.snow);
    expect(liveParticles(_weather(WeatherKind.cloudy)), ParticleMode.bokeh);
    expect(liveParticles(null), ParticleMode.bokeh);
  });

  test('Favoritas y ocultas se guardan y se leen igual', () {
    const p = LauncherPrefs(favorites: ['a.b', 'c.d'], hiddenApps: ['x.y'], liveBg: false);
    final back = LauncherPrefs.fromMap(p.toMap());
    expect(back.favorites, ['a.b', 'c.d']);
    expect(back.hiddenApps, ['x.y']);
    expect(back.liveBg, false);
    expect(const LauncherPrefs().toMap().containsKey('favorites'), false);
  });

  test('El saludo depende de la hora y lleva el nombre solo si lo hay', () {
    expect(greetingText(DateTime(2026, 1, 1, 8), ''), 'Buenos días');
    expect(greetingText(DateTime(2026, 1, 1, 16), 'Luis'), 'Buenas tardes, Luis');
    expect(greetingText(DateTime(2026, 1, 1, 23), '  '), 'Buenas noches');
    expect(greetingText(DateTime(2026, 1, 1, 3), 'Ana'), 'Buenas noches, Ana');
  });
}
