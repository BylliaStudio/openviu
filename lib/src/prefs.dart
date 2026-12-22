// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'package:flutter/foundation.dart';

import 'apps_channel.dart';
import 'sfx.dart';

/// Temas del fondo. Los colores de cada uno están en `glass.dart` (`themeBlobs`).
enum BgTheme {
  aurora('Aurora'),
  sunset('Atardecer'),
  ocean('Océano'),
  forest('Bosque'),
  graphite('Grafito'),
  // Los tres siguientes también los usa el "fondo vivo" según la hora (ver live.dart).
  dawn('Amanecer'),
  day('Día'),
  night('Noche');

  const BgTheme(this.label);
  final String label;
}

enum TileSize {
  normal('Normal', 160),
  large('Grande', 212);

  const TileSize(this.label, this.width);
  final String label;
  final double width;
}

/// Estilo del borde animado de la tarjeta enfocada (ver `focus_ring.dart`).
/// Volumen de los sonidos de la interfaz (ver `sfx.dart`).
enum SoundLevel {
  off('Desactivados', 0),
  soft('Suaves', 0.35),
  normal('Normales', 0.75);

  const SoundLevel(this.label, this.volume);
  final String label;
  final double volume;
}

enum FocusRingStyle {
  aurora('Aurora giratoria'),
  pulse('Pulso'),
  neon('Neón'),
  off('Sin animar');

  const FocusRingStyle(this.label);
  final String label;
}

/// Lo que el usuario puede personalizar desde el panel "Personalizar".
@immutable
class LauncherPrefs {
  const LauncherPrefs({
    this.theme = BgTheme.aurora,
    this.animatedBg = false,
    this.tileSize = TileSize.normal,
    this.showRecents = true,
    this.showSystem = true,
    this.showWeather = true,
    this.cityIndex = 0,
    this.inputPresets = const {},
    this.particles = false,
    this.focusRing = FocusRingStyle.aurora,
    this.sounds = SoundLevel.soft,
    this.soundPack = SoundPack.glass,
    this.liveBg = true,
    this.cinemaBg = true,
    this.favorites = const [],
    this.hiddenApps = const [],
    this.userName = '',
    this.greeting = true,
  });

  final BgTheme theme;
  final bool animatedBg;
  final TileSize tileSize;
  final bool showRecents;
  final bool showSystem;
  final bool showWeather;

  /// Índice en `cities` (weather.dart).
  final int cityIndex;

  /// portId de la entrada HDMI → nombre de [DevicePreset] elegido por el usuario.
  final Map<String, String> inputPresets;


  /// Partículas de luz flotando en el fondo.
  final bool particles;
  final FocusRingStyle focusRing;
  final SoundLevel sounds;
  final SoundPack soundPack;

  /// Fondo vivo: el tema cambia solo con la hora y el tiempo (ignora [theme]).
  final bool liveBg;

  /// Fondo de cine: la imagen de la peli/serie enfocada llena el fondo.
  final bool cinemaBg;

  /// Paquetes de la fila "Favoritas", en el orden elegido por el usuario.
  final List<String> favorites;

  /// Paquetes ocultos de las filas (siguen saliendo en el buscador).
  final List<String> hiddenApps;

  /// Nombre para el saludo al encender ("" = solo "Buenos días").
  final String userName;

  /// Saludo a pantalla completa al encender la tele.
  final bool greeting;

  LauncherPrefs copyWith({
    BgTheme? theme,
    bool? animatedBg,
    TileSize? tileSize,
    bool? showRecents,
    bool? showSystem,
    bool? showWeather,
    int? cityIndex,
    Map<String, String>? inputPresets,
    bool? particles,
    FocusRingStyle? focusRing,
    SoundLevel? sounds,
    SoundPack? soundPack,
    bool? liveBg,
    bool? cinemaBg,
    List<String>? favorites,
    List<String>? hiddenApps,
    String? userName,
    bool? greeting,
  }) =>
      LauncherPrefs(
        theme: theme ?? this.theme,
        animatedBg: animatedBg ?? this.animatedBg,
        tileSize: tileSize ?? this.tileSize,
        showRecents: showRecents ?? this.showRecents,
        showSystem: showSystem ?? this.showSystem,
        showWeather: showWeather ?? this.showWeather,
        cityIndex: cityIndex ?? this.cityIndex,
        inputPresets: inputPresets ?? this.inputPresets,
        particles: particles ?? this.particles,
        focusRing: focusRing ?? this.focusRing,
        sounds: sounds ?? this.sounds,
        soundPack: soundPack ?? this.soundPack,
        liveBg: liveBg ?? this.liveBg,
        cinemaBg: cinemaBg ?? this.cinemaBg,
        favorites: favorites ?? this.favorites,
        hiddenApps: hiddenApps ?? this.hiddenApps,
        userName: userName ?? this.userName,
        greeting: greeting ?? this.greeting,
      );

  Map<String, Object> toMap() => {
        'theme': theme.name,
        'animatedBg': animatedBg,
        'tileSize': tileSize.name,
        'showRecents': showRecents,
        'showSystem': showSystem,
        'showWeather': showWeather,
        'cityIndex': cityIndex,
        'particles': particles,
        'focusRing': focusRing.name,
        'sounds': sounds.name,
        'soundPack': soundPack.name,
        'liveBg': liveBg,
        'cinemaBg': cinemaBg,
        // Listas como texto separado por comas (un paquete no lleva comas).
        if (favorites.isNotEmpty) 'favorites': favorites.join(','),
        if (hiddenApps.isNotEmpty) 'hiddenApps': hiddenApps.join(','),
        if (userName.isNotEmpty) 'userName': userName,
        'greeting': greeting,
        for (final e in inputPresets.entries) '$_inputKey${e.key}': e.value,
      };

  static const _inputKey = 'input:';

  factory LauncherPrefs.fromMap(Map<String, Object?> m) {
    T byName<T extends Enum>(List<T> values, Object? name, T fallback) =>
        values.where((v) => v.name == name).firstOrNull ?? fallback;
    List<String> list(Object? v) =>
        v is String && v.isNotEmpty
            ? v.split(',').where((s) => s.isNotEmpty).toSet().toList()
            : const [];
    const d = LauncherPrefs();
    return LauncherPrefs(
      theme: byName(BgTheme.values, m['theme'], d.theme),
      animatedBg: m['animatedBg'] as bool? ?? d.animatedBg,
      tileSize: byName(TileSize.values, m['tileSize'], d.tileSize),
      showRecents: m['showRecents'] as bool? ?? d.showRecents,
      showSystem: m['showSystem'] as bool? ?? d.showSystem,
      showWeather: m['showWeather'] as bool? ?? d.showWeather,
      cityIndex: m['cityIndex'] as int? ?? d.cityIndex,
      particles: m['particles'] as bool? ?? d.particles,
      focusRing: byName(FocusRingStyle.values, m['focusRing'], d.focusRing),
      sounds: byName(SoundLevel.values, m['sounds'], d.sounds),
      soundPack: byName(SoundPack.values, m['soundPack'], d.soundPack),
      liveBg: m['liveBg'] as bool? ?? d.liveBg,
      cinemaBg: m['cinemaBg'] as bool? ?? d.cinemaBg,
      favorites: list(m['favorites']),
      hiddenApps: list(m['hiddenApps']),
      userName: m['userName'] as String? ?? d.userName,
      greeting: m['greeting'] as bool? ?? d.greeting,
      inputPresets: {
        for (final e in m.entries)
          if (e.key.startsWith(_inputKey) && e.value is String)
            e.key.substring(_inputKey.length): e.value! as String,
      },
    );
  }
}

/// Guarda las preferencias en el lado nativo (SharedPreferences) al cambiarlas.
class PrefsController extends ValueNotifier<LauncherPrefs> {
  PrefsController(this._channel) : super(const LauncherPrefs());

  final AppsChannel _channel;

  Future<void> load() async {
    try {
      value = LauncherPrefs.fromMap(await _channel.getPrefs());
    } catch (_) {
      // Sin preferencias guardadas: se quedan los valores por defecto.
    }
  }

  void update(LauncherPrefs next) {
    final before = value.toMap();
    value = next;
    final after = next.toMap();
    after.forEach((k, v) {
      if (before[k] != v) _channel.setPref(k, v);
    });
    for (final k in before.keys) {
      if (!after.containsKey(k)) _channel.setPref(k, null);
    }
  }
}
