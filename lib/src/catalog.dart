// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'apps_channel.dart';

/// Una fila de la pantalla de inicio.
class AppRow {
  const AppRow(this.title, this.apps);
  final String title;
  final List<TvApp> apps;
}

/// App de TV del fabricante (TDT / HDMI). Su tarjeta abre la antena (ver `_openLiveTv`).
const liveTvPackage = 'com.tcl.tv';

/// Paquete de los Ajustes de la tele: va en el botón de la barra superior, no en las filas.
const settingsPackage = 'com.android.tv.settings';

/// Orden fijo de las filas principales (lo que no aparece aquí va a "Apps", por nombre).
const _watch = [
  'com.netflix.ninja',
  'com.google.android.youtube.tv',
  'com.disney.disneyplus',
  'com.wbd.stream', // Max
  'com.amazon.amazonvideo.livingroom', // Prime Video
  'com.movistarplus.androidtv',
  'com.apple.atve.androidtv.appletv',
  'com.skyshowtime.skyshowtime.google',
  'com.plexapp.android',
  'com.crunchyroll.crunchyroid',
  'tv.wuaki.apptv', // Rakuten TV
  'com.iqiyi.i18n.tv',
  'com.google.android.videos', // Google TV
  'com.google.android.youtube.tvmusic',
];

const _live = [
  'com.tcl.tv', // TV en directo / HDMI
  'com.rtve.androidtv',
  'com.antena3.atresplayer.tv',
  'tv.accedo.mitele_xdk',
  'com.tdtchannels.player',
  'com.purple.iptv.smart.player',
  'com.smarterspro.smartersprotv',
  'iptv.smarters.plus',
  'iptv.app',
  'tv.maxplayer.android',
  'streambox.BlueiPTV',
];

/// Utilidades del fabricante: al final, para que no estorben.
const _system = [
  'com.tcl.dashboard',
  'com.tcl.guard',
  'com.tcl.messagebox',
  'com.tcl.ocean.instructions',
  'com.tcl.smartalexa',
  'com.tcl.suspension',
  'com.tcl.t_solo',
  'com.tcl.tv.tclhome_passive',
  'com.tcl.usercenter',
  'com.tcl.exhibit',
  'com.tcl.magiconnectfree',
];

/// Reparte las apps instaladas en filas. Las filas vacías no se muestran.
List<AppRow> buildRows(List<TvApp> installed) {
  final byPkg = {for (final a in installed) a.packageName: a};
  final used = <String>{settingsPackage};

  List<TvApp> pick(List<String> order) => [
        for (final p in order)
          if (byPkg[p] != null && used.add(p)) byPkg[p]!,
      ];

  final watch = pick(_watch);
  final live = pick(_live);
  final system = pick(_system);
  final rest = [
    for (final a in installed)
      if (!used.contains(a.packageName)) a,
  ]..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));

  return [
    AppRow('Para ver', watch),
    AppRow('TV en directo', live),
    AppRow('Apps', rest),
    AppRow('Sistema', system),
  ].where((r) => r.apps.isNotEmpty).toList();
}
