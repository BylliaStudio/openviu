// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_menu.dart';
import 'apps_channel.dart';
import 'backdrop.dart';
import 'brand.dart';
import 'catalog.dart';
import 'control_center.dart';
import 'devices.dart';
import 'focus_ring.dart';
import 'glass.dart';
import 'greeting.dart';
import 'input_shortcuts.dart';
import 'live.dart';
import 'live_tv.dart';
import 'panel_kit.dart';
import 'particles.dart';
import 'plex.dart';
import 'prefs.dart';
import 'search_panel.dart';
import 'settings_panel.dart';
import 'sfx.dart';
import 'system.dart';
import 'weather.dart';

const _tileGap = 16.0;
const _sidePad = 48.0;
const _radius = 12.0;
const _mint = Color(0xFF91E5D6);
const _anim = Duration(milliseconds: 145);

const _favoritesRow = 'Favoritas';

/// Teclas que valen como OK del mando.
final _okKeys = {
  LogicalKeyboardKey.select,
  LogicalKeyboardKey.enter,
  LogicalKeyboardKey.numpadEnter,
  LogicalKeyboardKey.gameButtonA,
};

/// "fila|id" de la tarjeta que debe coger el foco en cuanto se dibuje (tras mover,
/// ocultar o quitar una app desde su menú). La tarjeta lo borra al atenderlo.
final _focusRequest = ValueNotifier<String?>(null);

/// Lo enfocado ahora mismo (para la cabecera y el color del fondo).
typedef _Focused = ({String title, String? detail, bool menu});

/// Una tarjeta cualquiera de las filas: una app o una entrada HDMI.
class _Item {
  const _Item({
    required this.id,
    required this.title,
    required this.accent,
    required this.open,
    this.package,
    this.banner,
    this.icon,
    this.art,
    this.caption,
    this.progress,
    this.detail,
    this.backdrop,
  });

  final String id;
  final String title;
  final Color accent;
  final VoidCallback open;
  final Uint8List? banner;
  final Uint8List? icon;

  /// Contenido propio de la tarjeta (entradas HDMI) en lugar de banner/icono.
  final Widget? art;

  /// Texto y barra de progreso sobre la imagen ("Seguir viendo").
  final String? caption;
  final double? progress;

  /// Paquete, si la tarjeta es una app (las apps tienen menú al mantener OK).
  final String? package;

  /// Línea extra para la cabecera.
  final String? detail;

  /// Imagen grande para el fondo de cine (se pide solo si la tarjeta se queda enfocada).
  final Future<Uint8List?> Function()? backdrop;
}

class _RowData {
  const _RowData(this.title, this.items);
  final String title;
  final List<_Item> items;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _channel = const AppsChannel();
  late final _prefs = PrefsController(_channel);
  final _focused = ValueNotifier<_Focused?>(null);
  final _toolbarNodes = <String, FocusNode>{
    for (final id in [
      'search',
      'inputs',
      'wifi',
      'memory',
      'control',
      'customize',
      'settings',
    ])
      id: FocusNode(debugLabel: id),
  };
  late FocusNode _lastToolbar = _toolbarNodes['search']!;
  FocusNode? _lastTile;
  late final AppLifecycleListener _lifecycle;

  List<TvApp>? _apps;
  List<HdmiInput> _inputs = const [];
  String _inputSignature = '';
  List<String>? _recent; // null = sin permiso de uso
  bool _menuOpen = false;

  /// Fondo de cine: imagen de lo enfocado (null = fondo normal).
  final _backdrop = ValueNotifier<Uint8List?>(null);
  Timer? _backdropTimer;
  int _backdropToken = 0;

  /// Velo oscuro mientras se abre una app.
  final _veil = ValueNotifier<bool>(false);
  Timer? _veilTimer;
  Timer? _liveTimer;
  bool _refreshing = false;
  int _inputGeneration = 0;
  bool _prefsReady = false;
  late final _motion = ValueNotifier(false);
  Timer? _motionTimer;
  Object? _error;
  bool _panelOpen = false;
  WeatherData? _weather;
  Timer? _weatherTimer;
  int? _weatherCity;
  late final _plex = PlexService(_channel);
  String _memLabel = 'Memoria';

  /// Saludo al encender (pantalla completa unos segundos; una tecla lo cierra).
  bool _greeting = false;
  final _greetingKey = GlobalKey<GreetingScreenState>();
  DateTime? _greetPending;
  PhysicalKeyboardKey? _swallowUp;
  bool _shortcutBusy = false;

  /// Momento de la última flecha pulsada: el "tic" solo suena si el foco se movió por ella.
  DateTime _lastArrow = DateTime.fromMillisecondsSinceEpoch(0);
  FocusNode? _lastPrimary;

  @override
  void initState() {
    super.initState();
    // Al volver de una app, recargar por si se instaló algo y para actualizar Recientes.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _veil.value = false;
        if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
        _startMotion();
        _refresh();
        _refreshWeather();
        _plex.refresh();
        _maybeGreet();
      },
      onHide: () => _motion.value = false,
    );
    // Fondo vivo: revisar cada pocos minutos si toca cambiar de tema por la hora.
    _liveTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      if (mounted && _prefs.value.liveBg) {
        setState(() {});
      }
    });
    SystemBridge.instance.init();
    SystemBridge.instance.inputChanges.addListener(_onInputsChanged);
    _plex.addListener(_onPlex);
    _plex
        .load()
        .then((_) {
          if (mounted) _plex.refresh();
        })
        .catchError((_) {});
    HardwareKeyboard.instance.addHandler(_onKey);
    FocusManager.instance.addListener(_onFocusMoved);
    _prefs.addListener(_syncSounds);
    SystemBridge.instance.screenOn.addListener(_onScreenOn);
    SystemBridge.instance.home.addListener(_onHome);
    // Si cambia la ciudad (o se activa el tiempo) en Personalizar, pedir el tiempo nuevo.
    _prefs.addListener(_refreshWeather);
    _prefs.load().then((_) async {
      if (!mounted) return;
      _prefsReady = true;
      _startMotion();
      _maybeGreet();
      try {
        final ms = await SystemBridge.instance.uptimeMs();
        if (mounted && ms < 4 * 60 * 1000) _onScreenOn();
      } catch (_) {}
    });
    _refresh();
    _weatherTimer = Timer.periodic(
      const Duration(minutes: 30),
      (_) => _refreshWeather(force: true),
    );
  }

  // Solo las capas decorativas se duermen. El reloj y el mando siguen activos.
  void _startMotion() {
    _motionTimer?.cancel();
    _motion.value = true;
    _motionTimer = Timer(
      const Duration(seconds: 5),
      () => _motion.value = false,
    );
  }

  Future<void> _refreshWeather({bool force = false}) async {
    final p = _prefs.value;
    if (!p.showWeather) return;
    final w = _weather;
    final fresh =
        w != null &&
        _weatherCity == p.cityIndex &&
        DateTime.now().difference(w.fetchedAt) < const Duration(minutes: 20);
    if ((fresh && !force) ||
        (_weatherCity == p.cityIndex && w == null && !force)) {
      return;
    }
    _weatherCity = p.cityIndex;
    try {
      final data = await fetchWeather(p.cityIndex);
      if (mounted && _prefs.value.cityIndex == p.cityIndex) {
        setState(() => _weather = data);
      }
    } catch (_) {
      // Sin red o API caída: se queda el último dato (o no se muestra).
      _weatherCity = null;
    }
  }

  void _onPlex() {
    if (mounted) setState(() {});
  }

  void _onInputsChanged() {
    if (mounted) unawaited(_refreshInputs());
  }

  void _syncSounds() {
    Sfx.volume = _prefs.value.sounds.volume;
    Sfx.pack = _prefs.value.soundPack;
  }

  static final _arrows = {
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
  };

  /// "Tic" al cambiar de elemento con el mando (no al llegar a un borde sin moverse).
  void _onFocusMoved() {
    final now = FocusManager.instance.primaryFocus;
    if (identical(now, _lastPrimary)) return;
    _lastPrimary = now;
    if (DateTime.now().difference(_lastArrow) <
        const Duration(milliseconds: 300)) {
      Sfx.play(UiSound.move);
    }
  }

  /// Los colores cambian de HDMI incluso desde reposo; las demás teclas solo lo cierran.
  bool _onKey(KeyEvent e) {
    if (e is! KeyUpEvent && (ModalRoute.of(context)?.isCurrent ?? false)) {
      _startMotion();
    }
    if (!_greeting && e is! KeyUpEvent) {
      if (_arrows.contains(e.logicalKey)) _lastArrow = DateTime.now();
      // OK suena al pulsar (no al repetir); en el panel cambia una opción.
      if (e is KeyDownEvent && _okKeys.contains(e.logicalKey)) {
        Sfx.play(UiSound.select);
      }
    }
    final shortcut = hdmiShortcutForKey(e.logicalKey);
    if (shortcut != null) {
      if (e is KeyDownEvent &&
          !e.synthesized &&
          !_panelOpen &&
          (ModalRoute.of(context)?.isCurrent ?? false)) {
        if (_greeting) _greetingKey.currentState?.dismiss();
        unawaited(_activateInputShortcut(shortcut));
      }
      // Consumir también la repetición y la liberación: una pulsación, una apertura.
      return true;
    }
    // Con el saludo delante, la primera tecla solo lo cierra.
    if (_greeting) {
      if (e is KeyDownEvent) {
        _swallowUp = e.physicalKey;
        _greetingKey.currentState?.dismiss();
      }
      return true;
    }
    if (e is KeyUpEvent && e.physicalKey == _swallowUp) {
      _swallowUp = null;
      return true;
    }
    return false;
  }

  /// Botón Home: volver al inicio desde TV abierta, el buscador o cualquier diálogo.
  void _onHome() {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    if (_panelOpen) _closePanel();
  }

  /// La tele se ha encendido: saludar en cuanto el inicio esté delante (si está activado).
  void _onScreenOn() {
    if (!_prefs.value.greeting) return;
    _greetPending = DateTime.now();
    _maybeGreet();
  }

  void _maybeGreet() {
    final at = _greetPending;
    if (at == null || !mounted || !_prefsReady || _greeting) return;
    if (!_prefs.value.greeting) {
      _greetPending = null;
      return;
    }
    if (DateTime.now().difference(at) > const Duration(seconds: 20)) {
      _greetPending = null;
      return;
    }
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        _panelOpen ||
        !(ModalRoute.of(context)?.isCurrent ?? false)) {
      return;
    }
    _greetPending = null;
    setState(() => _greeting = true);
  }

  Future<void> _activateInputShortcut(HdmiShortcut shortcut) async {
    if (_shortcutBusy) return;
    _shortcutBusy = true;
    try {
      // Consultar de nuevo: el botón naranja necesita el estado de conexión actual.
      final generation = ++_inputGeneration;
      final inputs = await _channel.listInputs();
      if (generation != _inputGeneration) return;
      inputs.sort((a, b) => a.label.compareTo(b.label));
      if (!mounted ||
          _panelOpen ||
          !(ModalRoute.of(context)?.isCurrent ?? false) ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      _acceptInputs(inputs);
      final prefs = _prefs.value;
      final matches = inputsForShortcut(inputs, prefs, shortcut);
      if (matches.isEmpty) {
        _toast(
          shortcut == HdmiShortcut.other
              ? 'No hay otro dispositivo HDMI conectado'
              : 'No hay una entrada asignada a ${shortcut.label}. Elígela en Personalizar.',
        );
        return;
      }
      final input = matches.length == 1
          ? matches.single
          : await showHdmiShortcutPicker(context, shortcut, matches, prefs);
      if (!mounted || input == null) return;
      await _run(_channel.openInput(input.id), input.label);
    } catch (_) {
      _toast('No se pudieron consultar las entradas HDMI');
    } finally {
      _shortcutBusy = false;
    }
  }

  Future<void> _updateMemLabel() async {
    try {
      final (used, total) = await SystemBridge.instance.memory();
      final pct = total > 0 ? (used * 100 / total).round() : 0;
      if (mounted) {
        setState(() => _memLabel = 'Memoria $pct% · Liberar');
        if (_toolbarNodes['memory']!.hasFocus) {
          _focused.value = (title: _memLabel, detail: null, menu: false);
        }
      }
    } catch (_) {}
  }

  Future<void> _freeMemory() async {
    setState(() => _memLabel = 'Liberando…');
    try {
      final freed = await SystemBridge.instance.freeMemory();
      final mb = (freed / (1024 * 1024)).round();
      _toast(
        mb > 0 ? 'Memoria liberada: $mb MB' : 'La memoria ya estaba libre',
      );
    } catch (_) {
      _toast('No se pudo liberar memoria');
    }
    await _updateMemLabel();
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          width: 420,
          backgroundColor: const Color(0xF0202634),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          content: Text(
            text,
            style: const TextStyle(color: Colors.white, fontSize: 15),
          ),
        ),
      );
  }

  @override
  void dispose() {
    SystemBridge.instance.inputChanges.removeListener(_onInputsChanged);
    HardwareKeyboard.instance.removeHandler(_onKey);
    FocusManager.instance.removeListener(_onFocusMoved);
    _prefs.removeListener(_syncSounds);
    SystemBridge.instance.screenOn.removeListener(_onScreenOn);
    SystemBridge.instance.home.removeListener(_onHome);
    _plex.removeListener(_onPlex);
    _plex.dispose();
    _lifecycle.dispose();
    _weatherTimer?.cancel();
    _liveTimer?.cancel();
    _motionTimer?.cancel();
    _motion.dispose();
    _veilTimer?.cancel();
    _backdropTimer?.cancel();
    _backdrop.dispose();
    _veil.dispose();
    _prefs.removeListener(_refreshWeather);
    _focused.dispose();
    _prefs.dispose();
    for (final n in _toolbarNodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    unawaited(_refreshRecent());
    unawaited(_refreshInputs());
    try {
      final apps = await _channel.listApps(known: _apps);
      if (!mounted || identical(apps, _apps)) return;
      setState(() {
        _apps = apps;
        _error = null;
      });
    } catch (e) {
      if (mounted && _apps == null) setState(() => _error = e);
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _refreshRecent() async {
    try {
      final r = await _channel.recentApps();
      if (!mounted) return;
      if (!_sameList(r, _recent)) setState(() => _recent = r);
    } catch (_) {
      // "Recientes" es opcional: si falla, no se muestra.
    }
  }

  Future<void> _refreshInputs() async {
    final generation = ++_inputGeneration;
    try {
      final inputs = await _channel.listInputs();
      if (generation != _inputGeneration) return;
      // Ordenadas por número de puerto ("HDMI 1", "HDMI 2"…).
      inputs.sort((a, b) => a.label.compareTo(b.label));
      _acceptInputs(inputs);
    } catch (_) {
      // Sin entradas (p. ej. no es una tele): no se muestra la fila.
    }
  }

  void _acceptInputs(List<HdmiInput> inputs) {
    final signature = inputs
        .map((i) => '${i.id}|${i.portId}|${i.label}|${i.device}|${i.detected}')
        .join('\n');
    if (!mounted || signature == _inputSignature) return;
    setState(() {
      _inputSignature = signature;
      _inputs = inputs;
    });
  }

  static bool _sameList(List<String>? a, List<String>? b) =>
      a == b ||
      (a != null && b != null && a.length == b.length && a.join() == b.join());

  Future<void> _run(Future<bool> action, String label) async {
    try {
      if (await action) return;
    } catch (_) {}
    _toast('No se pudo abrir $label');
  }

  Future<void> _launch(Future<bool> Function() action, String label) async {
    if (_veil.value || !mounted) return;
    _veil.value = true;
    _veilTimer?.cancel();
    _veilTimer = Timer(const Duration(seconds: 3), () => _veil.value = false);
    try {
      if (await action()) return;
    } catch (_) {}
    if (!mounted) return;
    _veil.value = false;
    _toast('No se pudo abrir $label');
  }

  Future<void> _openLiveChannels() async {
    Sfx.play(UiSound.open);
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const LiveTvScreen()));
    if (mounted) _startMotion();
  }

  /// Fondo de cine: [load] trae la imagen de lo enfocado (null = volver al fondo normal).
  /// Espera a que el foco se quede quieto: navegando rápido no carga ni parpadea nada.
  void _setBackdrop(Future<Uint8List?> Function()? load) {
    _backdropTimer?.cancel();
    final token = ++_backdropToken;
    if (load == null || !_prefs.value.cinemaBg) {
      if (_backdrop.value == null) return;
      _backdropTimer = Timer(
        const Duration(milliseconds: 240),
        () => _backdrop.value = null,
      );
      return;
    }
    _backdropTimer = Timer(const Duration(milliseconds: 380), () async {
      final bytes = await load();
      if (mounted && token == _backdropToken) _backdrop.value = bytes;
    });
  }

  Future<void> _openSearch() async {
    final apps = _apps;
    if (apps == null) return;
    Sfx.play(UiSound.open);
    final r = await showSearchPanel(context, apps: apps);
    if (!mounted) return;
    if (r == null) {
      Sfx.play(UiSound.close);
    } else if (r.google) {
      await _run(_channel.openAction(SystemAction.search), 'Buscar');
    } else {
      final app = apps.where((a) => a.packageName == r.packageName).firstOrNull;
      if (app != null) {
        await _launch(() => _channel.launch(app.packageName), app.label);
      }
    }
  }

  Future<void> _openControl() async {
    Sfx.play(UiSound.open);
    final action = await showControlCenter(context, prefs: _prefs);
    if (!mounted) return;
    switch (action) {
      case null:
        Sfx.play(UiSound.close);
      case ControlAction.inputs:
        await _run(_channel.openAction(SystemAction.inputs), 'Entradas');
      case ControlAction.customize:
        _openPanel();
      case ControlAction.wifi:
        await _run(_channel.openAction(SystemAction.wifi), 'Wi-Fi');
      case ControlAction.tvSettings:
        await _run(_channel.openAction(SystemAction.settings), 'Ajustes');
    }
  }

  /// Menú de una app (mantener OK): favorita, mover, ocultar, información, desinstalar.
  Future<void> _openAppMenu(_Item item, String rowTitle) async {
    final pkg = item.package;
    if (pkg == null || _menuOpen) return;
    _menuOpen = true;
    Sfx.play(UiSound.open);
    final installed = {for (final a in _apps ?? const <TvApp>[]) a.packageName};
    List<String> cleanFavs(LauncherPrefs p) => [
      for (final f in p.favorites)
        if (installed.contains(f) && !p.hiddenApps.contains(f)) f,
    ];
    final before = cleanFavs(_prefs.value);
    final at = before.indexOf(pkg);
    final inFavRow = rowTitle == _favoritesRow;
    final action = await showAppMenu(
      context,
      title: item.title,
      accent: item.accent,
      detail: item.detail,
      isFavorite: at >= 0,
      canMoveLeft: inFavRow && at > 0,
      canMoveRight: inFavRow && at >= 0 && at < before.length - 1,
    );
    _menuOpen = false;
    if (!mounted) return;
    if (action == null) {
      Sfx.play(UiSound.close);
      return;
    }
    final p = _prefs.value;
    final favs = cleanFavs(p);
    // Posición de la tarjeta en su fila, para dejar el foco en la vecina si desaparece.
    final oldRow = _rows(p).where((r) => r.title == rowTitle).firstOrNull;
    final oldIndex = oldRow?.items.indexWhere((it) => it.id == item.id) ?? 0;
    void focusAfterRemoval() {
      final rows = _rows(_prefs.value);
      if (rows.isEmpty) return;
      final row =
          rows.where((r) => r.title == rowTitle).firstOrNull ?? rows.first;
      final target = row.items[oldIndex.clamp(0, row.items.length - 1)];
      _focusRequest.value = '${row.title}|${target.id}';
    }

    switch (action) {
      case AppMenuAction.open:
        item.open();
      case AppMenuAction.favorite:
        if (favs.remove(pkg)) {
          _prefs.update(p.copyWith(favorites: favs));
          if (inFavRow) focusAfterRemoval();
          _toast('${item.title} ya no está en Favoritas');
        } else {
          _prefs.update(p.copyWith(favorites: [...favs, pkg]));
          _toast('${item.title} añadida a Favoritas');
        }
      case AppMenuAction.moveLeft || AppMenuAction.moveRight:
        final i = favs.indexOf(pkg);
        final j = i + (action == AppMenuAction.moveLeft ? -1 : 1);
        if (i < 0 || j < 0 || j >= favs.length) return;
        favs[i] = favs[j];
        favs[j] = pkg;
        _focusRequest.value = '$_favoritesRow|$pkg';
        _prefs.update(p.copyWith(favorites: favs));
      case AppMenuAction.hide:
        _prefs.update(
          p.copyWith(
            favorites: favs..remove(pkg),
            hiddenApps: [...p.hiddenApps, pkg],
          ),
        );
        focusAfterRemoval();
        _toast('${item.title} oculta. Se recupera en Personalizar.');
      case AppMenuAction.info:
        await _run(_channel.appInfo(pkg), 'la información de ${item.title}');
      case AppMenuAction.uninstall:
        await _run(_channel.uninstall(pkg), 'el desinstalador');
    }
  }

  /// Tarjeta "TV": la app de TCL sola abre la última entrada usada (a menudo un HDMI).
  /// Aquí se abre la antena; sin canales de antena, TCL Channel (canales por internet);
  /// y si tampoco hay eso, se avisa y se ofrece buscar canales.
  Future<void> _openLiveTv(String label) async {
    ({int channels, bool internet, bool canSetup})? tv;
    try {
      tv = await _channel.liveTv();
    } catch (_) {}
    if (!mounted) return;
    if (tv == null) {
      // Sin sintonizador (p. ej. un aparato externo): la app tal cual.
      await _launch(() => _channel.launch(liveTvPackage), label);
      return;
    }
    // Con canales de antena, el primero; sin ellos, los canales por internet de TCL.
    if (tv.channels > 0 || tv.internet) {
      await _launch(_channel.openLiveTv, label);
      return;
    }
    final canSetup = tv.canSetup;
    Sfx.play(UiSound.open);
    final scan = await showGlassRoute<bool>(
      context,
      builder: (context) => Center(
        child: Material(
          type: MaterialType.transparency,
          child: FocusTraversalGroup(
            child: GlassPanel(
              width: 460,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons
                            .signal_cellular_connected_no_internet_0_bar_rounded,
                        color: Colors.amberAccent,
                        size: 26,
                      ),
                      SizedBox(width: 12),
                      Text(
                        'No hay canales de TV',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'La tele no tiene ningún canal guardado. Puede que la antena no esté '
                    'conectada o que no llegue señal. Conecta el cable de la antena y busca '
                    'los canales.',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.white70,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (canSetup)
                    MenuRow(
                      autofocus: true,
                      icon: Icons.manage_search_rounded,
                      label: 'Buscar canales',
                      onPressed: () => Navigator.of(context).pop(true),
                    ),
                  MenuRow(
                    autofocus: !canSetup,
                    icon: Icons.close_rounded,
                    label: 'Cerrar',
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (scan == true) {
      await _run(_channel.setupLiveTv(), 'la búsqueda de canales');
    } else {
      Sfx.play(UiSound.close);
    }
  }

  List<_RowData> _rows(LauncherPrefs p) {
    final all = _apps ?? const <TvApp>[];
    final hidden = p.hiddenApps.toSet();
    final apps = hidden.isEmpty
        ? all
        : [
            for (final a in all)
              if (!hidden.contains(a.packageName)) a,
          ];
    final byPkg = {for (final a in apps) a.packageName: a};
    final favSet = p.favorites.toSet();
    final recent = [
      for (final pkg in _recent ?? const <String>[])
        if (pkg != settingsPackage && byPkg[pkg] != null) byPkg[pkg]!,
    ].take(10).toList();
    _Item app(TvApp a) => _Item(
      id: a.packageName,
      package: a.packageName,
      title: a.label,
      accent: a.accent,
      banner: a.banner,
      icon: a.icon,
      detail: favSet.contains(a.packageName) ? '★ Favorita' : null,
      open: a.packageName == liveTvPackage
          ? () => _openLiveTv(a.label)
          : () => _launch(() => _channel.launch(a.packageName), a.label),
    );

    final channels = _Item(
      id: 'openviu:live',
      title: 'TV abierta',
      accent: const Color(0xFF66E2DC),
      detail: 'Canales gratuitos de todo el mundo',
      open: _openLiveChannels,
      art: const LiveTvTile(),
    );
    final favorites = [
      for (final pkg in p.favorites)
        if (byPkg[pkg] != null) byPkg[pkg]!,
    ];
    final inputs = [
      for (final (i, input) in _inputs.indexed)
        if (presetFor(p, input) != DevicePreset.hidden) _inputItem(p, input, i),
    ];
    final hasRecent = p.showRecents && recent.isNotEmpty;
    final catalog = buildRows(apps);
    final watch = catalog.where((r) => r.title == 'Para ver').firstOrNull;
    return [
      if (favorites.isNotEmpty)
        _RowData(_favoritesRow, favorites.map(app).toList()),
      if (_plex.linked && _plex.items.isNotEmpty)
        _RowData('Seguir viendo en Plex', [
          for (final it in _plex.items)
            _Item(
              id: 'plex:${it.ratingKey}',
              title: it.title,
              caption: it.caption,
              progress: it.progress,
              banner: it.image,
              accent: const Color(0xFFE5A00D),
              detail: it.detail,
              backdrop: it.artPath == null ? null : () => _plex.backdrop(it),
              open: () => _launch(() => _plex.open(it), it.caption),
            ),
        ]),
      _RowData(hasRecent ? 'Acceso rápido' : 'Para ver', [
        channels,
        if (hasRecent)
          ...recent.map(app)
        else if (watch != null)
          ...watch.apps.map(app),
      ]),
      if (inputs.isNotEmpty) _RowData('Entradas', inputs),
      for (final r in catalog)
        if ((hasRecent || r != watch) && (p.showSystem || r.title != 'Sistema'))
          _RowData(r.title, r.apps.map(app).toList()),
    ];
  }

  _Item _inputItem(LauncherPrefs p, HdmiInput input, int index) {
    final preset = presetFor(p, input);
    // Nombre: el del aparato elegido; si es HDMI genérico, el que anuncia por CEC.
    final title = preset == DevicePreset.hdmi
        ? (input.device ?? input.label)
        : preset.label;
    return _Item(
      id: 'input:${input.portId}',
      title: title,
      accent: preset.from,
      detail: !input.detected
          ? 'Sin señal'
          : (input.device != null && input.device != title
                ? input.device
                : 'Conectado'),
      open: () => _launch(() => _channel.openInput(input.id), title),
      art: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_radius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(
                const Color(0xFF222D3D),
                preset.from,
                input.detected ? .44 : .07,
              )!,
              const Color(0xFF151D2A),
            ],
          ),
        ),
        child: DeviceCard(
          preset: preset,
          title: title,
          port: title == input.label
              ? (input.detected ? 'Conectado' : 'Sin señal')
              : '${input.label} · ${input.detected ? 'Conectado' : 'Sin señal'}',
          live: input.detected,
        ),
      ),
    );
  }

  /// Fondo vivo: el tema lo deciden la hora y el tiempo; si no, el elegido.
  BgTheme _themeOf(LauncherPrefs p) => p.liveBg
      ? liveTheme(DateTime.now(), p.showWeather ? _weather : null)
      : p.theme;

  ParticleMode _particlesOf(LauncherPrefs p) => p.liveBg
      ? liveParticles(p.showWeather ? _weather : null)
      : ParticleMode.bokeh;

  void _focusLastTile() {
    final t = _lastTile;
    if (t != null && t.context != null) {
      t.requestFocus();
    } else {
      // La tarjeta ya no existe (se ocultó o desinstaló): la más cercana hacia abajo.
      FocusManager.instance.primaryFocus?.focusInDirection(
        TraversalDirection.down,
      );
    }
  }

  void _openPanel() {
    Sfx.play(UiSound.open);
    setState(() => _panelOpen = true);
  }

  void _closePanel() {
    Sfx.play(UiSound.close);
    setState(() => _panelOpen = false);
    // Esperar a que la barra vuelva a aceptar foco (ExcludeFocus) antes de pedirlo.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _toolbarNodes['customize']!.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.paddingOf(
      context,
    ).deflateSize(MediaQuery.sizeOf(context));

    return PopScope(
      canPop: false, // somos la pantalla de inicio: BACK no debe cerrarnos
      onPopInvokedWithResult: (didPop, _) {
        if (_panelOpen) _closePanel();
      },
      child: Scaffold(
        // Transparente: el fondo opaco ya lo pinta AuroraBackground (una pasada menos).
        backgroundColor: Colors.transparent,
        body: ValueListenableBuilder<LauncherPrefs>(
          valueListenable: _prefs,
          builder: (context, prefs, _) {
            final count = prefs.tileSize == TileSize.large ? 4 : 5;
            final tileWidth =
                ((size.width - 2 * _sidePad + _tileGap) / count - _tileGap)
                    .clamp(128.0, 252.0);
            final heroHeight =
                (size.height - 62 - 50 - 2 * (tileWidth * 9 / 16 + 58)).clamp(
                  82.0,
                  230.0,
                );
            return Stack(
              fit: StackFit.expand,
              children: [
                AuroraBackground(
                  theme: _themeOf(prefs),
                  animated: prefs.animatedBg,
                  motion: _motion,
                ),
                if (prefs.particles)
                  ValueListenableBuilder<bool>(
                    valueListenable: _motion,
                    builder: (_, enabled, child) =>
                        TickerMode(enabled: enabled, child: child!),
                    child: ParticleField(
                      key: ValueKey((_themeOf(prefs), _particlesOf(prefs))),
                      colors: themeParticleColors(_themeOf(prefs)),
                      mode: _particlesOf(prefs),
                      opacity: .24,
                      count: 18,
                    ),
                  ),
                if (prefs.cinemaBg) CinemaBackdrop(image: _backdrop),
                RepaintBoundary(
                  child: ExcludeFocus(
                    excluding: _panelOpen,
                    child: SafeArea(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          RepaintBoundary(
                            child: ValueListenableBuilder<NetworkStatus?>(
                              valueListenable: SystemBridge.instance.network,
                              builder: (context, net, _) => _TopBar(
                                hdmiHints: availableHdmiHints(_inputs, prefs),
                                buttons: [
                                  (
                                    'search',
                                    Icons.search_rounded,
                                    'Buscar',
                                    _openSearch,
                                  ),
                                  (
                                    'inputs',
                                    Icons.settings_input_hdmi_rounded,
                                    'Entradas',
                                    () => _run(
                                      _channel.openAction(SystemAction.inputs),
                                      'Entradas',
                                    ),
                                  ),
                                  (
                                    'wifi',
                                    net?.icon ?? Icons.wifi_rounded,
                                    net?.label ?? 'Wi-Fi',
                                    () => _run(
                                      _channel.openAction(SystemAction.wifi),
                                      'Wi-Fi',
                                    ),
                                  ),
                                  (
                                    'memory',
                                    Icons.memory_rounded,
                                    _memLabel,
                                    _freeMemory,
                                  ),
                                  (
                                    'control',
                                    Icons.tune_rounded,
                                    'Centro de control',
                                    _openControl,
                                  ),
                                  (
                                    'customize',
                                    Icons.palette_rounded,
                                    'Personalizar',
                                    _openPanel,
                                  ),
                                  (
                                    'settings',
                                    Icons.settings_rounded,
                                    'Ajustes',
                                    () => _run(
                                      _channel.openAction(
                                        SystemAction.settings,
                                      ),
                                      'Ajustes',
                                    ),
                                  ),
                                ],
                                nodes: _toolbarNodes,
                                onFocused: (node, label) {
                                  _lastToolbar = node;
                                  if (node == _toolbarNodes['memory']) {
                                    _updateMemLabel();
                                  }
                                  _setBackdrop(null);
                                  _focused.value = (
                                    title: label,
                                    menu: false,
                                    detail: null,
                                  );
                                },
                                onDown: _focusLastTile,
                              ),
                            ),
                          ),
                          // Cabecera: a la izquierda lo enfocado, a la derecha la información.
                          SizedBox(
                            height: heroHeight,
                            child: Row(
                              children: [
                                Expanded(
                                  child: RepaintBoundary(
                                    child: _Hero(focused: _focused),
                                  ),
                                ),
                                RepaintBoundary(
                                  child: ValueListenableBuilder<bool>(
                                    valueListenable: _motion,
                                    builder: (_, enabled, child) => TickerMode(
                                      enabled: enabled,
                                      child: child!,
                                    ),
                                    child: _InfoBlock(
                                      weather: prefs.showWeather
                                          ? _weather
                                          : null,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: _apps != null
                                ? ValueListenableBuilder<NowPlaying?>(
                                    valueListenable:
                                        SystemBridge.instance.nowPlaying,
                                    builder: (context, np, _) => _Rows(
                                      header: np == null
                                          ? null
                                          : _NowPlayingCard(
                                              np: np,
                                              onFocused: () {
                                                _lastTile = FocusManager
                                                    .instance
                                                    .primaryFocus;
                                                final art = np.art;
                                                _setBackdrop(
                                                  art == null
                                                      ? null
                                                      : () async => art,
                                                );
                                                _focused.value = (
                                                  title: np.title,
                                                  menu: false,
                                                  detail: np.subtitle,
                                                );
                                              },
                                            ),
                                      rows: _rows(prefs),
                                      tileW: tileWidth,
                                      motion: _motion,
                                      ringStyle: prefs.focusRing,
                                      onTileFocused: (item) {
                                        _lastTile =
                                            FocusManager.instance.primaryFocus;
                                        _setBackdrop(item.backdrop);
                                        _focused.value = (
                                          title: item.title,
                                          menu: item.package != null,
                                          detail: item.detail,
                                        );
                                      },
                                      onTileMenu: _openAppMenu,
                                      onUpFromTop: () =>
                                          _lastToolbar.requestFocus(),
                                    ),
                                  )
                                : _Status(error: _error, retry: _refresh),
                          ),
                          _RemoteHint(focused: _focused),
                        ],
                      ),
                    ),
                  ),
                ),
                // Velo al abrir una app (un color liso con alfa: sin capas intermedias).
                ValueListenableBuilder<bool>(
                  valueListenable: _veil,
                  builder: (context, on, _) => IgnorePointer(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: on ? 0.72 : 0.0),
                      duration: Duration(milliseconds: on ? 200 : 320),
                      builder: (context, v, _) => v < 0.004
                          ? const SizedBox.shrink()
                          : ColoredBox(
                              color: Colors.black.withValues(alpha: v),
                            ),
                    ),
                  ),
                ),
                if (_greeting)
                  GreetingScreen(
                    key: _greetingKey,
                    name: prefs.userName,
                    theme: _themeOf(prefs),
                    weather: prefs.showWeather ? _weather : null,
                    continueWatching: _plex.linked && _plex.items.isNotEmpty
                        ? _plex.items.first.caption
                        : null,
                    onDone: () {
                      if (mounted) setState(() => _greeting = false);
                    },
                  ),
                if (_panelOpen)
                  SettingsPanel(
                    prefs: prefs,
                    inputs: _inputs,
                    plex: _plex,
                    mediaAvailable: SystemBridge.instance.mediaAvailable.value,
                    recentsAvailable: _recent != null,
                    onChanged: _prefs.update,
                    onClose: _closePanel,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ───────────────────────────── Barra superior ─────────────────────────────

typedef _ButtonSpec = (
  String id,
  IconData icon,
  String label,
  VoidCallback onPressed,
);

/// Ayuda de los botones de colores junto a la barra superior.
class _HdmiHeaderHints extends StatelessWidget {
  const _HdmiHeaderHints({required this.hints});
  final List<HdmiShortcutHint> hints;

  @override
  Widget build(BuildContext context) {
    if (hints.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            for (final hint in hints)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, size: 7, color: hint.shortcut.color),
                  const SizedBox(width: 6),
                  Text(hint.label, style: const TextStyle(fontSize: 13)),
                  const SizedBox(width: 10),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Pie reservado: no oculta ninguna entrada ni tarjeta.
class _RemoteHint extends StatelessWidget {
  const _RemoteHint({required this.focused});
  final ValueNotifier<_Focused?> focused;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 50,
      margin: const EdgeInsets.symmetric(horizontal: _sidePad),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Colors.white12)),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(
          fontSize: 12,
          color: Color(0xFFBBC3CE),
          fontWeight: FontWeight.w500,
        ),
        child: ValueListenableBuilder<_Focused?>(
          valueListenable: focused,
          builder: (context, f, _) => Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: Colors.white54),
                ),
                child: const Text(
                  'OK',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 8),
              const Text('Seleccionar'),
              if (f?.menu == true) ...[
                const SizedBox(width: 22),
                const Icon(
                  Icons.more_horiz_rounded,
                  size: 18,
                  color: Colors.white70,
                ),
                const SizedBox(width: 6),
                const Text('Mantén OK para ver opciones'),
              ],
              const Spacer(),
              const Icon(
                Icons.open_with_rounded,
                size: 16,
                color: Colors.white70,
              ),
              const SizedBox(width: 8),
              const Text('Explorar'),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.hdmiHints,
    required this.buttons,
    required this.nodes,
    required this.onFocused,
    required this.onDown,
  });

  final List<HdmiShortcutHint> hdmiHints;
  final List<_ButtonSpec> buttons;
  final Map<String, FocusNode> nodes;
  final void Function(FocusNode node, String label) onFocused;
  final VoidCallback onDown;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(_sidePad, 22, _sidePad - 10, 0),
      child: Row(
        children: [
          const LauncherBrand(size: 32),
          Expanded(child: _HdmiHeaderHints(hints: hdmiHints)),
          // Iconos con posiciones fijas, el nombre se muestra en la cabecera.
          Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: (node, e) {
              if (e is! KeyUpEvent &&
                  e.logicalKey == LogicalKeyboardKey.arrowDown) {
                onDown();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: FocusTraversalGroup(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (id, icon, label, onPressed) in buttons) ...[
                    if (id == 'control')
                      Container(
                        width: 1,
                        height: 16,
                        color: Colors.white24,
                        margin: const EdgeInsets.symmetric(horizontal: 9),
                      ),
                    GlassPillButton(
                      iconOnly: true,
                      icon: icon,
                      label: label,
                      focusNode: nodes[id]!,
                      onPressed: onPressed,
                      onFocused: () => onFocused(nodes[id]!, label),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Hora, fecha y tiempo, alineados a la derecha bajo los botones. Es solo información:
/// tipografía limpia y nada que parezca un botón.
class _InfoBlock extends StatefulWidget {
  const _InfoBlock({required this.weather});
  final WeatherData? weather;

  @override
  State<_InfoBlock> createState() => _InfoBlockState();
}

class _InfoBlockState extends State<_InfoBlock> {
  static const _days = [
    'lunes',
    'martes',
    'miércoles',
    'jueves',
    'viernes',
    'sábado',
    'domingo',
  ];
  static const _months = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];
  late Timer _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _scheduleMinute();
  }

  void _scheduleMinute() {
    _timer = Timer(
      Duration(milliseconds: 60000 - _now.second * 1000 - _now.millisecond),
      () {
        setState(() => _now = DateTime.now());
        _scheduleMinute();
      },
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hh = _now.hour.toString().padLeft(2, '0');
    final mm = _now.minute.toString().padLeft(2, '0');
    final w = widget.weather;
    return Padding(
      padding: const EdgeInsets.only(right: _sidePad),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (w != null) ...[
                  WeatherIcon(kind: w.kind, isDay: w.isDay, size: 32),
                  const SizedBox(width: 5),
                  Text(
                    '${w.temp.round()}°',
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 23,
                    color: Colors.white38,
                    margin: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                ],
                Text(
                  '$hh:$mm',
                  style: const TextStyle(
                    fontSize: 36,
                    height: 1.1,
                    letterSpacing: -.7,
                    fontWeight: FontWeight.w400,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            Text(
              '${_days[_now.weekday - 1]}, ${_now.day} de ${_months[_now.month - 1]}',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Colors.white,
              ),
            ),
            if (w != null)
              Text(
                '${weatherLabels[w.kind]} en ${w.city} · ${w.max.round()}° / ${w.min.round()}°',
                style: const TextStyle(fontSize: 12, color: Color(0xFFCED3DE)),
              ),
          ],
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.focused});
  final ValueNotifier<_Focused?> focused;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: _sidePad, right: 42),
      child: ValueListenableBuilder<_Focused?>(
        valueListenable: focused,
        builder: (context, f, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                f?.title ?? 'Inicio',
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 44,
                  height: 1.15,
                  letterSpacing: -1.1,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
            if (f?.detail != null) ...[
              const SizedBox(height: 4),
              Text(
                f!.detail!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  color: Color(0xFFD4DCE9),
                  height: 1.25,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ───────────────────────────── Filas ─────────────────────────────

class _Rows extends StatelessWidget {
  const _Rows({
    required this.header,
    required this.rows,
    required this.tileW,
    required this.motion,
    required this.ringStyle,
    required this.onTileFocused,
    required this.onTileMenu,
    required this.onUpFromTop,
  });

  /// Bloque opcional encima de las filas ("Reproduciendo ahora").
  final Widget? header;
  final List<_RowData> rows;
  final double tileW;
  final FocusRingStyle ringStyle;
  final ValueNotifier<bool> motion;
  final ValueChanged<_Item> onTileFocused;
  final void Function(_Item item, String row) onTileMenu;
  final VoidCallback onUpFromTop;

  @override
  Widget build(BuildContext context) {
    final offset = header == null ? 0 : 1;
    // Recortar en vertical: si no, las filas que suben se montan sobre la cabecera.
    return ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: rows.length + offset,
      // Si aparece o desaparece una fila (Favoritas, Plex…), las demás conservan su
      // estado y el foco en vez de reconstruirse.
      findChildIndexCallback: (key) {
        if (key is! ValueKey<String>) return null;
        if (key.value == 'e:header') return header == null ? null : 0;
        final i = rows.indexWhere((r) => 'e:${r.title}' == key.value);
        return i < 0 ? null : i + offset;
      },
      itemBuilder: (context, index) {
        final i = index - offset;
        final row = i < 0
            ? header!
            : _Row(
                key: ValueKey(rows[i].title),
                row: rows[i],
                tileW: tileW,
                motion: motion,
                ringStyle: ringStyle,
                autofocusFirst: i == 0,
                onTileFocused: onTileFocused,
                onTileMenu: onTileMenu,
              );
        final title = i < 0 ? 'header' : rows[i].title;
        // Flutter no sale solo de la lista hacia arriba: desde la 1.ª fila, ↑ = barra.
        // (Todas las filas llevan el mismo envoltorio para poder cambiar de posición.)
        return Focus(
          key: ValueKey('e:$title'),
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: index != 0
              ? null
              : (node, e) {
                  if (e is! KeyUpEvent &&
                      e.logicalKey == LogicalKeyboardKey.arrowUp) {
                    onUpFromTop();
                    return KeyEventResult.handled;
                  }
                  return KeyEventResult.ignored;
                },
          child: row,
        );
      },
    );
  }
}

class _Row extends StatefulWidget {
  const _Row({
    super.key,
    required this.row,
    required this.tileW,
    required this.motion,
    required this.ringStyle,
    required this.autofocusFirst,
    required this.onTileFocused,
    required this.onTileMenu,
  });

  final _RowData row;
  final double tileW;
  final FocusRingStyle ringStyle;
  final ValueNotifier<bool> motion;
  final bool autofocusFirst;
  final ValueChanged<_Item> onTileFocused;
  final void Function(_Item item, String row) onTileMenu;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  final _scroll = ScrollController();

  IconData get _icon => switch (widget.row.title) {
    _favoritesRow => Icons.star_rounded,
    'Acceso rápido' => Icons.bolt_rounded,
    'Entradas' => Icons.settings_input_hdmi_rounded,
    'Para ver' => Icons.play_circle_outline_rounded,
    'TV en directo' => Icons.live_tv_rounded,
    'Sistema' => Icons.tune_rounded,
    'Seguir viendo en Plex' => Icons.play_circle_outline_rounded,
    _ => Icons.apps_rounded,
  };

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Al enfocar una tarjeta: subir esta fila arriba del todo y dejarla en 2.º lugar.
  void _onTileFocused(int index) {
    widget.onTileFocused(widget.row.items[index]);
    Scrollable.ensureVisible(
      context,
      duration: _anim,
      curve: Curves.easeOutCubic,
    );
    if (_scroll.hasClients) {
      final target = ((index - 1) * (widget.tileW + _tileGap)).clamp(
        0.0,
        _scroll.position.maxScrollExtent,
      );
      if ((_scroll.offset - target).abs() > 0.5) {
        _scroll.animateTo(target, duration: _anim, curve: Curves.easeOutCubic);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final apps = widget.row.items;
    final tileH = widget.tileW * 9 / 16;
    return FocusTraversalGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(_sidePad, 8, _sidePad, 6),
            child: SizedBox(
              height: 20,
              child: Row(
                children: [
                  Icon(_icon, size: 17, color: _mint),
                  const SizedBox(width: 8),
                  Text(
                    widget.row.title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFEEF2F8),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Text(
                    '${apps.length}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFFA0AAB9),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            height: tileH + 24,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _sidePad - 12),
              child: ListView.separated(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(12),
                itemCount: apps.length,
                // Al mover una favorita, su tarjeta conserva el estado (y el foco).
                findItemIndexCallback: (key) {
                  final i = apps.indexWhere((a) => ValueKey(a.id) == key);
                  return i < 0 ? null : i;
                },
                separatorBuilder: (_, _) => const SizedBox(width: _tileGap),
                itemBuilder: (context, i) => _Tile(
                  key: ValueKey(apps[i].id),
                  item: apps[i],
                  rowTitle: widget.row.title,
                  onMenu: apps[i].package == null
                      ? null
                      : () => widget.onTileMenu(apps[i], widget.row.title),
                  width: widget.tileW,
                  motion: widget.motion,
                  ringStyle: widget.ringStyle,
                  height: tileH,
                  autofocus: widget.autofocusFirst && i == 0,
                  onFocused: () => _onTileFocused(i),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatefulWidget {
  const _Tile({
    super.key,
    required this.item,
    required this.rowTitle,
    required this.width,
    required this.height,
    required this.motion,
    required this.ringStyle,
    required this.onFocused,
    this.onMenu,
    this.autofocus = false,
  });

  final _Item item;
  final String rowTitle;
  final double width;
  final double height;
  final FocusRingStyle ringStyle;
  final ValueNotifier<bool> motion;
  final VoidCallback onFocused;

  /// Mantener OK (o la tecla Menú): opciones de la app. null = sin menú.
  final VoidCallback? onMenu;
  final bool autofocus;

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  final _node = FocusNode();
  bool _focus = false;
  bool _pressed = false;

  /// Cuenta atrás de "mantener OK": si se suelta antes, es una pulsación normal.
  Timer? _hold;

  @override
  void initState() {
    super.initState();
    _checkRequest();
  }

  @override
  void didUpdateWidget(_Tile old) {
    super.didUpdateWidget(old);
    _checkRequest();
  }

  @override
  void dispose() {
    _hold?.cancel();
    _node.dispose();
    super.dispose();
  }

  /// El inicio pide el foco para esta tarjeta (tras mover, ocultar o quitar otra).
  void _checkRequest() {
    if (_focusRequest.value != '${widget.rowTitle}|${widget.item.id}') return;
    _focusRequest.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _node.requestFocus();
      widget.onFocused();
    });
  }

  void _open() {
    if (_pressed) return;
    setState(() => _pressed = true);
    widget.item.open();
    Future.delayed(const Duration(milliseconds: 210), () {
      if (mounted) setState(() => _pressed = false);
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    final menu = widget.onMenu;
    if (e.logicalKey == LogicalKeyboardKey.contextMenu && menu != null) {
      if (e is KeyDownEvent) menu();
      return KeyEventResult.handled;
    }
    if (!_okKeys.contains(e.logicalKey)) return KeyEventResult.ignored;
    if (e is KeyDownEvent) {
      _hold?.cancel();
      if (menu == null) {
        _open();
      } else {
        // Pulsación corta = abrir (al soltar); mantener = menú de opciones.
        _hold = Timer(const Duration(milliseconds: 550), () {
          if (mounted && _focus) menu();
        });
      }
    } else if (e is KeyUpEvent) {
      final short = _hold?.isActive ?? false;
      _hold?.cancel();
      _hold = null;
      if (short) _open();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.item;
    final r = BorderRadius.circular(_radius);
    return Focus(
      focusNode: _node,
      autofocus: widget.autofocus,
      onFocusChange: (f) {
        if (!f) _hold?.cancel();
        setState(() => _focus = f);
        if (f) widget.onFocused();
      },
      onKeyEvent: _onKey,
      child: GestureDetector(
        onTap: _open,
        onLongPress: widget.onMenu,
        child: AnimatedScale(
          scale: _pressed ? .98 : (_focus ? 1.045 : 1),
          duration: _anim,
          curve: Curves.easeOutCubic,
          child: Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              borderRadius: r,
              color: a.banner == null ? null : const Color(0xFF1A2029),
              gradient: a.banner == null && a.art == null
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.white.withValues(alpha: 0.18),
                        Colors.white.withValues(alpha: 0.05),
                      ],
                    )
                  : null,
              image: a.banner == null
                  ? null
                  : DecorationImage(
                      image: MemoryImage(a.banner!),
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.low,
                    ),
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: r,
              border: Border.all(color: const Color(0x20FFFFFF)),
            ),
            child: Stack(
              fit: StackFit.expand,
              // El borde animado se dibuja un poco por fuera de la tarjeta.
              clipBehavior: Clip.none,
              children: [
                if (a.art != null)
                  a.art!
                else if (a.banner == null)
                  _IconCard(title: a.title, icon: a.icon),
                if (a.caption != null)
                  _Caption(text: a.caption!, progress: a.progress, radius: r),
                if (_focus)
                  Positioned.fill(
                    left: -4,
                    top: -4,
                    right: -4,
                    bottom: -4,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(_radius + 4),
                        border: Border.all(color: Colors.white, width: 2.2),
                      ),
                    ),
                  ),
                if (_focus && widget.ringStyle != FocusRingStyle.off)
                  Positioned.fill(
                    left: -9,
                    top: -9,
                    right: -9,
                    bottom: -9,
                    child: ValueListenableBuilder<bool>(
                      valueListenable: widget.motion,
                      builder: (_, enabled, child) =>
                          enabled ? child! : const SizedBox.shrink(),
                      child: FocusRing(
                        style: widget.ringStyle,
                        accent: a.accent,
                        radius: _radius,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tarjeta para apps sin banner de TV: icono y nombre sobre el cristal.
class _IconCard extends StatelessWidget {
  const _IconCard({required this.title, this.icon});
  final String title;
  final Uint8List? icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null)
            Image.memory(
              icon!,
              width: 40,
              height: 40,
              cacheWidth: 96,
              gaplessPlayback: true,
              filterQuality: FilterQuality.low,
            ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────────── Carga / error ─────────────────────────────

class _Status extends StatelessWidget {
  const _Status({required this.error, required this.retry});
  final Object? error;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: error == null
          ? const Text(
              'Cargando apps…',
              style: TextStyle(fontSize: 16, color: Colors.white70),
            )
          : GlassPillButton(
              autofocus: true,
              alwaysShowLabel: true,
              icon: Icons.refresh_rounded,
              label: 'Volver a cargar las apps',
              onPressed: retry,
            ),
    );
  }
}

/// Título y barra de progreso sobre la carátula de "Seguir viendo".
class _Caption extends StatelessWidget {
  const _Caption({required this.text, required this.radius, this.progress});
  final String text;
  final BorderRadius radius;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Color(0xD9000000)],
          stops: [0.4, 1],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            if (progress != null) ...[
              const SizedBox(height: 5),
              Container(
                height: 3,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: progress,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFE5A00D),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// "Reproduciendo ahora": carátula, título y controles ⏮ ⏯ ⏭ en una tarjeta de cristal.
class _NowPlayingCard extends StatelessWidget {
  const _NowPlayingCard({required this.np, required this.onFocused});
  final NowPlaying np;
  final VoidCallback onFocused;

  @override
  Widget build(BuildContext context) {
    final bridge = SystemBridge.instance;
    return FocusTraversalGroup(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(_sidePad, 14, _sidePad, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Text(
                'Reproduciendo ahora',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white70,
                ),
              ),
            ),
            Glass(
              radius: 22,
              tint: 0.10,
              padding: const EdgeInsets.all(10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: Colors.white12,
                      image: np.art == null
                          ? null
                          : DecorationImage(
                              image: MemoryImage(np.art!),
                              fit: BoxFit.cover,
                            ),
                    ),
                    child: np.art == null
                        ? const Icon(
                            Icons.music_note_rounded,
                            color: Colors.white70,
                          )
                        : null,
                  ),
                  const SizedBox(width: 14),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 320),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              np.playing
                                  ? Icons.graphic_eq_rounded
                                  : Icons.pause_rounded,
                              size: 14,
                              color: const Color(0xFF4CFF8F),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              np.appLabel.toUpperCase(),
                              style: const TextStyle(
                                fontSize: 11,
                                letterSpacing: 1.4,
                                color: Colors.white60,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          np.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        if (np.subtitle != null)
                          Text(
                            np.subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              color: Colors.white70,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 18),
                  GlassPillButton(
                    icon: Icons.skip_previous_rounded,
                    label: 'Anterior',
                    onFocused: onFocused,
                    onPressed: () => bridge.mediaControl('previous'),
                  ),
                  GlassPillButton(
                    icon: np.playing
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    label: np.playing ? 'Pausa' : 'Reproducir',
                    onFocused: onFocused,
                    onPressed: () => bridge.mediaControl('play_pause'),
                  ),
                  GlassPillButton(
                    icon: Icons.skip_next_rounded,
                    label: 'Siguiente',
                    onFocused: onFocused,
                    onPressed: () => bridge.mediaControl('next'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
