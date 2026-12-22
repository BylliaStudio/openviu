// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

/// Una entrada por canal. Las señales alternativas se prueban en orden.
class LiveChannel {
  LiveChannel(this.id, this.name, this.country, this.group);
  final String id;
  final String name;
  final String country;
  final String group;
  final List<String> urls = [];
}

final _channelId = RegExp(r'\btvg-id="([^"@]+\.([a-zA-Z]{2}))(?:@[^"]*)?"');
final _group = RegExp(r'\bgroup-title="([^"]*)"');
final _suffix = RegExp(r'\s*(?:\(\d+p\)|\[[^\]]+\])\s*$');
final _domain = RegExp(r'^(?:[a-z0-9-]+\.)+[a-z]{2,}$');

bool isLiveUrl(String url) {
  if (url.length > 2048 || !url.startsWith('https://')) return false;
  final uri = Uri.tryParse(url);
  return uri != null &&
      uri.userInfo.isEmpty &&
      uri.port == 443 &&
      uri.path.toLowerCase().endsWith('.m3u8') &&
      _domain.hasMatch(uri.host) &&
      !uri.host.endsWith('.local') &&
      !uri.host.endsWith('.localhost');
}

List<LiveChannel> parseLiveCatalog(Iterable<String> lines) {
  final channels = <String, LiveChannel>{};
  final seen = <String>{};
  String? info;
  var header = false;
  for (final raw in lines) {
    final s = raw.trim();
    if (s.isEmpty) continue;
    if (!header) {
      if (!s.startsWith('#EXTM3U')) {
        throw const FormatException('Lista inválida');
      }
      header = true;
      continue;
    }
    if (s.startsWith('#EXTINF:')) {
      info = s;
      continue;
    }
    // Ignorar entradas que exigen cabeceras, credenciales u opciones especiales.
    if (s.startsWith('#')) {
      if (s.startsWith('#EXTVLCOPT') || s.startsWith('#KODIPROP')) info = null;
      continue;
    }
    final meta = info;
    info = null;
    if (meta == null || !isLiveUrl(s)) continue;
    final id = _channelId.firstMatch(meta);
    final group = _group.firstMatch(meta);
    if (id == null || group == null || meta.contains('[Geo-blocked]')) continue;
    final tags = group[1]!.toLowerCase().split(';');
    if (tags.contains('xxx') ||
        tags.contains('adult') ||
        tags.contains('nsfw')) {
      continue;
    }
    final comma = meta.indexOf(',', group.end);
    if (comma < 0) continue;
    final name = meta
        .substring(comma + 1)
        .replaceFirst(_suffix, '')
        .replaceFirst(_suffix, '')
        .trim();
    if (name.isEmpty || name.length > 110 || !seen.add(s)) continue;
    final key = id[1]!;
    final item = channels.putIfAbsent(
      key,
      () => LiveChannel(key, name, id[2]!.toUpperCase(), tags.first),
    );
    if (item.urls.length < 3) item.urls.add(s);
  }
  final result = channels.values.toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  if (result.isEmpty) throw const FormatException('Lista sin canales');
  return result;
}

/// La descarga se valida antes de reemplazar la copia local. No bloquea el mando.
class LiveCatalog {
  const LiveCatalog(this.path);
  final String path;
  static final uri = Uri.https('iptv-org.github.io', '/iptv/index.m3u');
  static const _max = 8 * 1024 * 1024;

  Future<List<LiveChannel>> read() => Isolate.run(() => _parse(File(path)));

  static List<LiveChannel> _parse(File f) {
    if (f.lengthSync() > _max) {
      throw const FormatException('Lista demasiado grande');
    }
    return parseLiveCatalog(const LineSplitter().convert(f.readAsStringSync()));
  }

  Future<List<LiveChannel>> download() => Isolate.run(() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    final temp = File('$path.${DateTime.now().microsecondsSinceEpoch}.part');
    try {
      final req = await client.getUrl(uri);
      req.followRedirects = false;
      final res = await req.close().timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
      var size = 0;
      final sink = temp.openWrite();
      try {
        await for (final chunk in res.timeout(const Duration(seconds: 8))) {
          size += chunk.length;
          if (size > _max) {
            throw const FormatException('Lista demasiado grande');
          }
          sink.add(chunk);
        }
      } finally {
        await sink.close();
      }
      final channels = _parse(temp);
      if (channels.length < 100) {
        throw const FormatException('Catálogo incompleto');
      }
      await temp.rename(path);
      return channels;
    } finally {
      client.close(force: true);
      if (temp.existsSync()) temp.deleteSync();
    }
  });
}

/// Una baja se aplica a la URL, no al canal. Una señal nueva entra inmediatamente.
class LiveFailures {
  LiveFailures([String? saved]) {
    if (saved == null) return;
    try {
      _until.addAll((jsonDecode(saved) as Map).cast<String, int>());
    } catch (_) {
      _until.clear();
    }
  }
  final _until = <String, int>{};

  bool blocked(String url, DateTime now) =>
      (_until[url] ?? 0) > now.millisecondsSinceEpoch;

  void hide(String url, DateTime now) {
    _until[url] = now.add(const Duration(hours: 24)).millisecondsSinceEpoch;
    while (_until.length > 256) {
      _until.remove(_until.keys.first);
    }
  }

  String save(DateTime now) {
    _until.removeWhere((_, expiry) => expiry <= now.millisecondsSinceEpoch);
    return jsonEncode(_until);
  }
}
