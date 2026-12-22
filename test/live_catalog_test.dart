// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'package:flutter_test/flutter_test.dart';
import 'package:openviu/src/live_catalog.dart';

void main() {
  const tv =
      '#EXTINF:-1 tvg-id="Canal.es@HD" tvg-logo="" group-title="News;Public",Canal (1080p)';
  const url = 'https://cdn.example.com/live.m3u8?channel=5';
  const alternate = 'https://backup.example.org/stream.m3u8';

  test('Agrupa calidades y duplicados y conserva la URL de reserva', () {
    final c = parseLiveCatalog([
      '#EXTM3U x-tvg-url="guide.xml"',
      tv,
      url,
      tv,
      url,
      tv.replaceFirst('@HD', '@SD'),
      alternate,
    ]).single;
    expect(c.name, 'Canal');
    expect(c.id, 'Canal.es');
    expect(c.country, 'ES');
    expect(c.group, 'news');
    expect(c.urls, [url, alternate]);
  });
  test(
    'No usa entradas con credenciales, directivas, etiquetas excluidas o redes locales',
    () {
      final channels = parseLiveCatalog([
        '#EXTM3U',
        tv,
        url,
        tv,
        '#EXTVLCOPT:http-referrer=https://example.com',
        alternate,
        '$tv [Geo-blocked]',
        alternate,
        tv.replaceFirst('News', 'Adult'),
        alternate,
        tv,
        'http://example.org/a.m3u8',
        tv,
        'file:///local.m3u8',
        tv,
        'https://local:password@cdn.example.org/new.m3u8',
        tv,
        'https://192.168.1.1/private.m3u8',
        tv,
        'https://host.local/a.m3u8',
        tv,
        'https://[::1]/a.m3u8',
        tv,
        'https://cdn.example.org:8080/a.m3u8',
      ]);
      expect(channels.single.urls, [url]);
    },
  );
  test('Una respuesta vacía, HTML o incompleta no sustituye al catálogo', () {
    for (final data in [
      <String>[],
      ['<html>'],
      ['#EXTM3U', tv],
      [tv, url],
    ]) {
      expect(() => parseLiveCatalog(data), throwsFormatException);
    }
  });
  test('Una baja solo afecta a esa señal y caduca a las 24 horas', () {
    final now = DateTime(2026, 1, 1);
    final failures = LiveFailures('dañado')..hide(url, now);
    final next = LiveFailures(failures.save(now));
    expect(next.blocked(url, now), isTrue);
    expect(next.blocked(alternate, now), isFalse);
    expect(next.blocked(url, now.add(const Duration(hours: 24))), isFalse);
  });
}
