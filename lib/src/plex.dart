// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'apps_channel.dart';
import 'system.dart';

/// Un capítulo o película a medias en Plex ("On Deck").
@immutable
class PlexItem {
  const PlexItem({
    required this.ratingKey,
    required this.title,
    required this.caption,
    this.progress,
    this.image,
    this.artPath,
    this.detail,
  });

  final String ratingKey;

  /// Título largo para la cabecera ("Serie · T1·E3 · Capítulo").
  final String title;

  /// Texto corto sobre la carátula.
  final String caption;
  final double? progress;
  final Uint8List? image;

  /// Ruta en el servidor de la imagen de fondo (para pedirla en grande: fondo de cine).
  final String? artPath;

  /// Una línea para la cabecera: "Quedan 23 min · 2019 · sinopsis…".
  final String? detail;
}

/// Código para vincular la cuenta: se escribe en plex.tv/link.
typedef PlexPin = ({int id, String code});

/// Cliente mínimo de Plex: vincular la cuenta con un código (sin teclear contraseñas en
/// la tele), encontrar tu servidor y leer "Seguir viendo".
///
/// Se guarda en las preferencias nativas: token, servidor y un id de cliente aleatorio.
/// Solo se habla con plex.tv y con tu propio servidor.
class PlexService extends ChangeNotifier {
  PlexService(this._channel);

  final AppsChannel _channel;
  static const _product = 'Openviu';

  String? _clientId;
  String? _token;
  String? _serverUri;
  String? _machineId;
  String? serverName;

  List<PlexItem> items = const [];

  bool get linked => _token != null && _serverUri != null;

  Future<void> load() async {
    final p = await _channel.getPrefs();
    _clientId = p['plexClientId'] as String?;
    _token = p['plexToken'] as String?;
    _serverUri = p['plexServerUri'] as String?;
    _machineId = p['plexMachineId'] as String?;
    serverName = p['plexServerName'] as String?;
    if (_clientId == null) {
      final r = math.Random.secure();
      _clientId = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      await _channel.setPref('plexClientId', _clientId);
    }
    notifyListeners();
  }

  Map<String, String> get _headers => {
    'Accept': 'application/json',
    'X-Plex-Product': _product,
    'X-Plex-Client-Identifier': _clientId ?? 'openviu',
    'X-Plex-Device-Name': 'Openviu',
    'X-Plex-Platform': 'Android',
    'X-Plex-Token': ?_token,
  };

  // ───────────────────────────── Vincular ─────────────────────────────

  Future<PlexPin> createPin() async {
    final j = await _json('POST', Uri.https('plex.tv', '/api/v2/pins', {'strong': 'false'}));
    return (id: j['id'] as int, code: j['code'] as String);
  }

  /// true cuando el usuario ya ha escrito el código y hemos encontrado su servidor.
  Future<bool> checkPin(PlexPin pin) async {
    final j = await _json('GET', Uri.https('plex.tv', '/api/v2/pins/${pin.id}'));
    final token = j['authToken'] as String?;
    if (token == null || token.isEmpty) return false;
    _token = token;
    await _channel.setPref('plexToken', token);
    await _discoverServer();
    notifyListeners();
    unawaited(refresh());
    return true;
  }

  Future<void> unlink() async {
    _token = _serverUri = _machineId = serverName = null;
    items = const [];
    for (final k in ['plexToken', 'plexServerUri', 'plexMachineId', 'plexServerName']) {
      await _channel.setPref(k, null);
    }
    notifyListeners();
  }

  /// Elige tu servidor y la conexión que responde: local https (plex.direct), luego local
  /// http y por último la remota.
  Future<void> _discoverServer() async {
    final list = await _jsonList(
      'GET',
      Uri.https('plex.tv', '/api/v2/resources', {'includeHttps': '1', 'includeRelay': '0'}),
    );
    final servers =
        list
            .cast<Map<String, dynamic>>()
            .where((r) => (r['provides'] as String? ?? '').contains('server'))
            .toList()
          ..sort((a, b) => (b['owned'] == true ? 1 : 0) - (a['owned'] == true ? 1 : 0));
    for (final srv in servers) {
      final conns = (srv['connections'] as List? ?? const []).cast<Map<String, dynamic>>()
        ..sort((a, b) => _rank(a) - _rank(b));
      final token = srv['accessToken'] as String? ?? _token;
      for (final c in conns) {
        final uri = c['uri'] as String;
        if (await _reachable(uri, token)) {
          _serverUri = uri;
          _machineId = srv['clientIdentifier'] as String?;
          serverName = srv['name'] as String?;
          if (token != null) _token = token;
          await _channel.setPref('plexServerUri', uri);
          await _channel.setPref('plexMachineId', _machineId);
          await _channel.setPref('plexServerName', serverName);
          await _channel.setPref('plexToken', _token);
          return;
        }
      }
    }
    throw const HttpException('No se encontró ningún servidor Plex accesible');
  }

  static int _rank(Map<String, dynamic> c) =>
      (c['local'] == true ? 0 : 2) + (c['protocol'] == 'https' ? 0 : 1);

  Future<bool> _reachable(String base, String? token) async {
    try {
      final res = await _request(
        'GET',
        Uri.parse('$base/identity'),
        token: token,
        timeout: const Duration(seconds: 3),
      );
      await res.drain<void>();
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // ───────────────────────────── Seguir viendo ─────────────────────────────

  Future<void> refresh() async {
    if (!linked) return;
    try {
      final j = await _json(
        'GET',
        Uri.parse('$_serverUri/library/onDeck?X-Plex-Container-Size=12'),
      );
      final md = ((j['MediaContainer'] as Map?)?['Metadata'] as List? ?? const [])
          .cast<Map<String, dynamic>>();
      final next = await Future.wait(md.map(_toItem));
      items = next;
      notifyListeners();
    } catch (e) {
      debugPrint('Plex: no se pudo leer On Deck: $e');
    }
  }

  Future<PlexItem> _toItem(Map<String, dynamic> m) async {
    final isEpisode = m['type'] == 'episode';
    final show = m['grandparentTitle'] as String?;
    final ep = isEpisode ? 'T${m['parentIndex']}·E${m['index']}' : null;
    final title = m['title'] as String? ?? '';
    final offset = (m['viewOffset'] as num?)?.toDouble() ?? 0;
    final dur = (m['duration'] as num?)?.toDouble() ?? 0;
    // Imagen apaisada: el fondo de la serie/película; si no hay, la carátula.
    final art = m['grandparentArt'] ?? m['art'] ?? m['thumb'];
    final left = dur > 0 ? ((dur - offset) / 60000).round() : 0;
    final summary = (m['summary'] as String? ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
    final detail = [
      if (left > 0 && offset > 0) 'Quedan ${_mins(left)}' else if (dur > 0) _mins((dur / 60000).round()),
      if (m['year'] != null) '${m['year']}',
      if (summary.isNotEmpty) summary,
    ].join(' · ');
    return PlexItem(
      artPath: art is String ? art : null,
      detail: detail.isEmpty ? null : detail,
      ratingKey: '${m['ratingKey']}',
      title: [show, ep, title].whereType<String>().join(' · '),
      caption: isEpisode ? '${show ?? title} · $ep' : title,
      progress: dur > 0 && offset > 0 ? (offset / dur).clamp(0.0, 1.0) : null,
      image: art is String ? await _image(art) : null,
    );
  }

  static String _mins(int m) => m >= 60 ? '${m ~/ 60} h ${m % 60} min' : '$m min';

  /// Imagen grande (960×540) para el fondo de cine. Se guardan las últimas en memoria.
  final _backdrops = <String, Uint8List>{};

  Future<Uint8List?> backdrop(PlexItem item) async {
    final path = item.artPath;
    if (path == null) return null;
    final hit = _backdrops.remove(path);
    if (hit != null) return _backdrops[path] = hit; // vuelve al final: más reciente
    final bytes = await _image(path, width: 960, height: 540);
    if (bytes == null) return null;
    _backdrops[path] = bytes;
    if (_backdrops.length > 6) _backdrops.remove(_backdrops.keys.first);
    return bytes;
  }

  Future<Uint8List?> _image(String path, {int width = 424, int height = 238}) async {
    try {
      final uri = Uri.parse('$_serverUri/photo/:/transcode').replace(
        queryParameters: {
          'width': '$width',
          'height': '$height',
          'minSize': '1',
          'upscale': '1',
          'url': path,
        },
      );
      final res = await _request('GET', uri, accept: 'image/jpeg');
      if (res.statusCode != 200) return null;
      return await consolidateHttpClientResponseBytes(res);
    } catch (_) {
      return null;
    }
  }

  Future<bool> open(PlexItem item) {
    final uri =
        'plex://server://$_machineId/com.plexapp.plugins.library/library/metadata/${item.ratingKey}';
    return SystemBridge.instance.openUri(uri, package: 'com.plexapp.android');
  }

  // ───────────────────────────── HTTP ─────────────────────────────

  Future<HttpClientResponse> _request(
    String method,
    Uri uri, {
    String? token,
    String accept = 'application/json',
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    final req = await client.openUrl(method, uri);
    _headers.forEach(req.headers.set);
    req.headers.set('Accept', accept);
    if (token != null) req.headers.set('X-Plex-Token', token);
    final res = await req.close().timeout(timeout);
    client.close();
    return res;
  }

  Future<String> _body(String method, Uri uri) async {
    final res = await _request(method, uri);
    final body = await res.transform(utf8.decoder).join();
    if (res.statusCode >= 300) throw HttpException('Plex ${res.statusCode}', uri: uri);
    return body;
  }

  Future<Map<String, dynamic>> _json(String method, Uri uri) async =>
      jsonDecode(await _body(method, uri)) as Map<String, dynamic>;

  Future<List<dynamic>> _jsonList(String method, Uri uri) async =>
      jsonDecode(await _body(method, uri)) as List<dynamic>;
}
