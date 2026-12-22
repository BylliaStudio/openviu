// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'apps_channel.dart';
import 'greeting.dart';
import 'live_catalog.dart';
import 'search_panel.dart' show normalizeForSearch;
import 'system.dart';

const _mint = Color(0xFF91E5D6);
const _ink = Color(0xFF0B111C);
const _muted = Color(0xFFABB8C9);

class LiveTvTile extends StatelessWidget {
  const LiveTvTile({super.key});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFAAF4D9), Color(0xFF62DADB), Color(0xFF52A6D8)],
        ),
      ),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.sensors_rounded, size: 33, color: _ink),
          Text(
            'TV abierta',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 17,
              letterSpacing: -.4,
              color: _ink,
            ),
          ),
        ],
      ),
    );
  }
}

class LiveTvScreen extends StatefulWidget {
  const LiveTvScreen({super.key});

  @override
  State<LiveTvScreen> createState() => _LiveTvScreenState();
}

enum _Area { countries, grid, search, update }

class _LiveTvScreenState extends State<LiveTvScreen> {
  static const _bridge = MethodChannel('openviu/apps');
  static const _prefs = AppsChannel();
  static const _columns = 3, _pageSize = 12, _sidebar = 8;
  static const _all = '*', _favorites = '+';
  static const _categories = {
    'news': 'Noticias',
    'kids': 'Infantil',
    'movies': 'Cine',
    'sports': 'Deportes',
    'music': 'Música',
    'documentary': 'Documentales',
    'entertainment': 'Entretenimiento',
    'animation': 'Animación',
    'culture': 'Cultura',
    'education': 'Educación',
    'business': 'Economía',
    'comedy': 'Comedia',
    'series': 'Series',
    'travel': 'Viajes',
    'weather': 'Tiempo',
    'public': 'Pública',
    'science': 'Ciencia',
    'general': 'General',
    'classic': 'Clásicos',
  };
  // IPTV-org usa UK y XK, que no están en la lista ISO de Android.
  final _names = <String, String>{
    _all: 'Todos',
    _favorites: 'Favoritos',
    'UK': 'Reino Unido',
    'XK': 'Kosovo',
  };
  final _saved = <String>{};
  final _checked = <String>{};
  LiveFailures _failures = LiveFailures();
  LiveCatalog? _catalog;
  List<LiveChannel> _allChannels = [];
  List<LiveChannel> _items = [];
  Map<String, List<LiveChannel>> _groups = {};
  List<String> _countries = [];
  String _country = 'ES', _query = '';
  int _index = 0, _checkId = 0;
  _Area _area = _Area.grid;
  bool _busy = false, _playing = false, _checking = false;
  String? _message;
  Timer? _notice, _nextCheck, _daily, _hold;

  int get _page => _index ~/ _pageSize;
  bool get _offline => SystemBridge.instance.network.value?.internet == false;

  @override
  void initState() {
    super.initState();
    _load();
    _daily = Timer.periodic(const Duration(hours: 1), (_) {
      if (_active && !_playing) _load();
    });
  }

  bool get _active =>
      mounted &&
      (ModalRoute.of(context)?.isCurrent ?? false) &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  // El diálogo nativo tiene el foco y Flutter está "inactive" hasta que Android
  // devuelve el foco. En ese intervalo también se puede cambiar de canal.
  bool get _canContinuePlayback =>
      mounted &&
      (ModalRoute.of(context)?.isCurrent ?? false) &&
      (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed ||
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.inactive);

  @override
  void dispose() {
    _notice?.cancel();
    _daily?.cancel();
    _hold?.cancel();
    _nextCheck?.cancel();
    super.dispose();
  }

  void _tell(String text) {
    if (!mounted) return;
    _notice?.cancel();
    setState(() => _message = text);
    _notice = Timer(
      const Duration(seconds: 4),
      () => setState(() => _message = null),
    );
  }

  Future<void> _load({bool force = false}) async {
    if (_busy || _playing) return;
    setState(() => _busy = true);
    try {
      if (_catalog == null) {
        final cfg = (await _bridge.invokeMapMethod<String, dynamic>(
          'liveConfig',
        ))!;
        final settings = await _prefs.getPrefs();
        if (!mounted) return;
        _names.addAll(Map<String, String>.from(cfg['countries'] as Map));
        _saved.addAll(
          (settings['tvFavorites'] as String? ?? '')
              .split(',')
              .where((id) => id.isNotEmpty),
        );
        _failures = LiveFailures(settings['tvFailures'] as String?);
        _catalog = LiveCatalog(cfg['file'] as String);
      }
      final catalog = _catalog!;
      final file = File(catalog.path);
      if (!force && await file.exists()) {
        try {
          if (_allChannels.isEmpty) _apply(await catalog.read());
          final age = DateTime.now().difference(await file.lastModified());
          if (!age.isNegative && age < const Duration(hours: 24)) return;
        } catch (_) {
          // Una caché dañada se sustituye con una descarga validada.
        }
      }
      if (!mounted) return;
      final fresh = await catalog.download();
      if (!mounted) return;
      _apply(fresh);
      if (force) {
        _tell('Lista actualizada · ${_groups[_all]?.length ?? 0} canales');
      }
    } catch (_) {
      if (_allChannels.isNotEmpty) {
        _tell('Sin actualización. Se mantiene la última lista.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _apply(List<LiveChannel> channels) {
    if (!mounted) return;
    _allChannels = channels;
    _rebuildGroups();
    _scheduleCheck();
  }

  void _rebuildGroups() {
    final current = _items.isEmpty ? null : _items[_index].id;
    final now = DateTime.now();
    final groups = <String, List<LiveChannel>>{_favorites: [], _all: []};
    for (final c in _allChannels) {
      if (c.urls.every((u) => _failures.blocked(u, now))) continue;
      (groups[c.country] ??= []).add(c);
      groups[_all]!.add(c);
      if (_saved.contains(c.id)) groups[_favorites]!.add(c);
    }
    final countries =
        groups.keys
            .where((s) => s != _all && s != _favorites && s != 'ES')
            .toList()
          ..sort((a, b) => (_names[a] ?? a).compareTo(_names[b] ?? b));
    _countries = [
      if (groups.containsKey('ES')) 'ES',
      _favorites,
      _all,
      ...countries,
    ];
    _groups = groups;
    if (!groups.containsKey(_country)) _country = _all;
    _filter();
    if (current != null) {
      final i = _items.indexWhere((c) => c.id == current);
      if (i >= 0) _index = i;
    }
    setState(() {});
  }

  void _filter() {
    final q = normalizeForSearch(_query);
    _items = q.isEmpty
        ? (_groups[_country] ?? [])
        : [
            for (final c in _groups[_all] ?? const <LiveChannel>[])
              if (normalizeForSearch(
                '${c.name} ${_names[c.country] ?? c.country}',
              ).contains(q))
                c,
          ];
    _index = _index.clamp(0, math.max(0, _items.length - 1));
  }

  void _selectCountry(String country) {
    _country = country;
    _index = 0;
    _query = '';
    _filter();
    _area = _Area.countries;
    _scheduleCheck();
    setState(() {});
  }

  void _saveFailures() {
    _prefs.setPref('tvFailures', _failures.save(DateTime.now())).ignore();
    _rebuildGroups();
  }

  // Revisar solo la página visible, de una en una. No recorrer miles de servidores
  // con la tele en reposo. Se retiran bajas explícitas (404/410), no timeouts.
  void _scheduleCheck() {
    final id = ++_checkId;
    _nextCheck?.cancel();
    _nextCheck = Timer(const Duration(seconds: 2), () async {
      if (!_active || _offline || _playing || _checking) return;
      _checking = true;
      final page = _items.skip(_page * _pageSize).take(_pageSize).toList();
      try {
        for (final channel in page) {
          if (!_active || _playing || _offline || id != _checkId) return;
          final url = channel.urls
              .where((u) => !_failures.blocked(u, DateTime.now()))
              .firstOrNull;
          if (url == null || !_checked.add(url)) continue;
          final code = await _bridge.invokeMethod<String>('checkStream', {
            'url': url,
          });
          if (!_active || _playing || _offline || id != _checkId) return;
          if (code == 'gone') {
            _failures.hide(url, DateTime.now());
            _saveFailures();
          }
          await Future<void>.delayed(const Duration(milliseconds: 650));
        }
      } on PlatformException {
        // La reproducción sigue disponible aunque no se pueda validar un enlace.
      } finally {
        _checking = false;
        if (mounted && id != _checkId && !_playing) _scheduleCheck();
      }
    });
  }

  void _favorite() {
    if (_items.isEmpty) return;
    final item = _items[_index];
    final added = _saved.add(item.id);
    if (!added) _saved.remove(item.id);
    _prefs.setPref('tvFavorites', _saved.join(',')).ignore();
    _rebuildGroups();
    _tell(added ? 'Añadido a Favoritos' : 'Quitado de Favoritos');
  }

  Future<void> _play() async {
    if (_playing || _items.isEmpty) return;
    _playing = true;
    ++_checkId;
    try {
      while (_canContinuePlayback && _items.isNotEmpty) {
        final item = _items[_index];
        String? result;
        var failed = false;
        for (final url in item.urls) {
          if (_failures.blocked(url, DateTime.now())) continue;
          result = await _bridge.invokeMethod<String>('playStream', {
            'url': url,
            'title': item.name,
          });
          if (!mounted || result != 'failed') break;
          if (_offline || !_canContinuePlayback) {
            _tell('Comprueba la conexión a internet');
            return;
          }
          _failures.hide(url, DateTime.now());
          failed = true;
        }
        if (!mounted) return;
        if (failed) _saveFailures();
        if (result == 'next' || result == 'previous') {
          if (_items.isEmpty) return;
          setState(
            () =>
                _index = (_index + (result == 'next' ? 1 : -1)) % _items.length,
          );
          continue;
        }
        if (result == 'failed' || result == null) {
          _tell('Señal no disponible. Se volverá a probar en 24 h.');
        }
        if (result == 'dropped') {
          _tell('Se cortó la señal. Pulsa OK para volver a verla.');
        }
        if (result == 'error') _tell('No se pudo iniciar el reproductor');
        return;
      }
    } catch (_) {
      _tell('No se pudo abrir el canal');
    } finally {
      _playing = false;
      if (mounted) _scheduleCheck();
    }
  }

  Future<void> _search() async {
    final text = await showNameDialog(context, _query, channelSearch: true);
    if (!mounted || text == null) return;
    _query = text;
    _country = _all;
    _index = 0;
    _filter();
    _area = _items.isEmpty ? _Area.search : _Area.grid;
    setState(() {});
    _scheduleCheck();
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    final k = e.logicalKey;
    if (_playing) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.select ||
        k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.gameButtonA ||
        k == LogicalKeyboardKey.numpadEnter) {
      if (_area != _Area.grid && _allChannels.isNotEmpty) {
        if (e is KeyDownEvent) {
          switch (_area) {
            case _Area.search:
              _search();
            case _Area.update:
              _load(force: true);
            case _Area.countries:
              if (_items.isNotEmpty) setState(() => _area = _Area.grid);
            case _Area.grid:
              break;
          }
        }
        return KeyEventResult.handled;
      }
      if (e is KeyDownEvent) {
        _hold?.cancel();
        _hold = Timer(const Duration(milliseconds: 550), () {
          if (_area == _Area.grid) _favorite();
        });
      } else if (e is KeyUpEvent && (_hold?.isActive ?? false)) {
        _hold?.cancel();
        if (_allChannels.isEmpty) {
          _load(force: true);
        } else {
          _play();
        }
      }
      return KeyEventResult.handled;
    }
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final up = k == LogicalKeyboardKey.arrowUp;
    final down = k == LogicalKeyboardKey.arrowDown;
    final left = k == LogicalKeyboardKey.arrowLeft;
    final right = k == LogicalKeyboardKey.arrowRight;
    if (k == LogicalKeyboardKey.contextMenu && _area == _Area.grid) {
      if (e is KeyDownEvent) _favorite();
      return KeyEventResult.handled;
    }
    if (!up && !down && !left && !right) return KeyEventResult.ignored;
    _hold?.cancel();
    if (_countries.isEmpty) return KeyEventResult.handled;
    final oldPage = _page;
    switch (_area) {
      case _Area.search || _Area.update:
        if (right) _area = _Area.update;
        if (left) _area = _Area.search;
        if (down) {
          if (_items.isEmpty && _query.isNotEmpty) _selectCountry(_country);
          _area = _items.isEmpty ? _Area.countries : _Area.grid;
        }
      case _Area.countries:
        final i = _countries.indexOf(_country);
        if (up && i == 0) {
          _area = _Area.search;
        } else if (up || down) {
          _selectCountry(
            _countries[(i + (up ? -1 : 1)).clamp(0, _countries.length - 1)],
          );
        } else if (right && _items.isNotEmpty) {
          _area = _Area.grid;
        }
      case _Area.grid:
        if (up && _index < _columns) {
          _area = _Area.search;
        } else if (left && _index % _columns == 0) {
          _area = _Area.countries;
          if (_query.isNotEmpty) _selectCountry(_country);
        } else if (_items.isNotEmpty) {
          _index =
              (_index +
                      (up
                          ? -_columns
                          : down
                          ? _columns
                          : left
                          ? -1
                          : 1))
                  .clamp(0, _items.length - 1);
        } else {
          _area = _Area.countries;
        }
    }
    if (oldPage != _page) _scheduleCheck();
    setState(() {});
    return KeyEventResult.handled;
  }

  Widget _button(_Area area, IconData icon, String name, VoidCallback action) {
    final focus = _area == area;
    final fg = focus ? _ink : Colors.white;
    return GestureDetector(
      onTap: action,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
        decoration: BoxDecoration(
          color: focus ? _mint : Colors.white10,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: fg),
            const SizedBox(width: 7),
            Text(
              name,
              style: TextStyle(
                color: fg,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final countryIndex = math.max(0, _countries.indexOf(_country));
    final offset = (countryIndex - 3)
        .clamp(0, math.max(0, _countries.length - _sidebar))
        .toInt();
    final total = _groups[_all]?.length ?? 0;
    final status = _query.isEmpty ? _names[_country] ?? _country : '«$_query»';
    final start = _page * _pageSize;
    return Scaffold(
      backgroundColor: _ink,
      body: Focus(
        autofocus: true,
        onKeyEvent: _key,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(42, 24, 42, 18),
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(Icons.sensors_rounded, color: _mint, size: 36),
                    const SizedBox(width: 12),
                    const Text(
                      'TV abierta',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 27,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -.7,
                      ),
                    ),
                    const SizedBox(width: 18),
                    if (total > 0)
                      Expanded(
                        child: Text(
                          '$total canales  ·  ${_countries.length - 2} países',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, color: _muted),
                        ),
                      )
                    else
                      const Spacer(),
                    _button(
                      _Area.search,
                      Icons.search_rounded,
                      'Buscar',
                      _search,
                    ),
                    const SizedBox(width: 10),
                    _button(
                      _Area.update,
                      Icons.refresh_rounded,
                      _busy ? 'Cargando…' : 'Actualizar',
                      () => _load(force: true),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                if (_allChannels.isEmpty)
                  Expanded(
                    child: Center(
                      child: _busy
                          ? const CircularProgressIndicator(color: _mint)
                          : _button(
                              _Area.grid,
                              Icons.refresh_rounded,
                              'Sin catálogo · Pulsa OK para reintentar',
                              () => _load(force: true),
                            ),
                    ),
                  )
                else
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: 194,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const _Title('Países'),
                              for (final code
                                  in _countries.skip(offset).take(_sidebar))
                                Expanded(child: _countryTile(code)),
                              if (_countries.length < _sidebar)
                                Spacer(flex: _sidebar - _countries.length),
                            ],
                          ),
                        ),
                        const VerticalDivider(
                          width: 42,
                          thickness: 1,
                          color: Colors.white12,
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: _Title(
                                      '$status  ·  ${_items.length}',
                                    ),
                                  ),
                                  if (_items.isNotEmpty)
                                    _Title(
                                      '${_page + 1}  /  ${(_items.length / _pageSize).ceil()}',
                                    ),
                                ],
                              ),
                              if (_items.isEmpty)
                                Expanded(
                                  child: Center(
                                    child: Text(
                                      _country == _favorites
                                          ? 'Mantén OK en un canal para guardarlo aquí.'
                                          : 'Sin resultados. Pulsa ↑ para buscar de nuevo.',
                                      style: const TextStyle(color: _muted),
                                    ),
                                  ),
                                )
                              else
                                for (var r = 0; r < _pageSize ~/ _columns; r++)
                                  Expanded(
                                    child: Row(
                                      spacing: 10,
                                      children: [
                                        for (var c = 0; c < _columns; c++)
                                          Expanded(
                                            child: _channelTile(
                                              start + r * _columns + c,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 13),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _message ??
                            'OK  Ver canal     ·     Mantén OK para favoritos     ·     ←  Países     ·     ↑  Buscar',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _message == null ? _muted : _mint,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const Text(
                      'IPTV-org',
                      style: TextStyle(color: _muted, fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _countryTile(String code) {
    final selected = _country == code && _query.isEmpty;
    final focused = _area == _Area.countries && selected;
    final color = focused
        ? _ink
        : selected
        ? _mint
        : Colors.white;
    return GestureDetector(
      onTap: () => _selectCountry(code),
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(9),
          color: focused
              ? _mint
              : selected
              ? const Color(0xFF173236)
              : Colors.transparent,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 32,
              child: code.length == 1
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: Icon(
                        code == _all ? Icons.public : Icons.star_rounded,
                        color: color,
                        size: 17,
                      ),
                    )
                  : Text(
                      code,
                      style: TextStyle(
                        fontSize: 11,
                        color: focused ? _ink : _muted,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
            Expanded(
              child: Text(
                _names[code] ?? code,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Text(
              '${_groups[code]?.length ?? 0}',
              style: TextStyle(color: focused ? _ink : _muted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _channelTile(int i) {
    if (i >= _items.length) return const SizedBox.shrink();
    final channel = _items[i];
    final focus = _area == _Area.grid && _index == i;
    final fg = focus ? _ink : Colors.white;
    final category = _categories[channel.group];
    return GestureDetector(
      onTap: () {
        setState(() {
          _area = _Area.grid;
          _index = i;
        });
        _play();
      },
      onLongPress: () {
        _index = i;
        _favorite();
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: focus ? _mint : const Color(0xFF192333),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    channel.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                ),
                if (_saved.contains(channel.id))
                  Icon(
                    Icons.star_rounded,
                    size: 16,
                    color: focus ? _ink : _mint,
                  ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              [
                _names[channel.country] ?? channel.country,
                ?category,
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: focus ? _ink : _muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: Colors.white,
      ),
    ),
  );
}
