// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openviu/main.dart';
import 'package:openviu/src/apps_channel.dart';
import 'package:openviu/src/devices.dart';
import 'package:openviu/src/focus_ring.dart';
import 'package:openviu/src/greeting.dart';
import 'package:openviu/src/live_tv.dart';
import 'package:openviu/src/prefs.dart';

void main() {
  const channel = MethodChannel('openviu/apps');
  testWidgets('Todos los bordes se pintan y se liberan al salir del foco', (
    tester,
  ) async {
    for (final style in FocusRingStyle.values) {
      await tester.pumpWidget(
        Center(
          child: SizedBox(
            width: 178,
            height: 108,
            child: FocusRing(style: style, accent: Colors.blue, radius: 12),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 2450));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.binding.transientCallbackCount, 0);
  });
  testWidgets(
    'Conserva las imágenes al volver sin cambios y recarga una nueva revisión',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      var changed = false;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method != 'listApps') return null;
        final known = call.arguments['known'];
        if (known != null) {
          expect(known, {'app': 'es@1'});
          if (!changed) return null;
        }
        return [
          {
            'packageName': 'app',
            'label': 'Canal',
            'accent': 0xFF335566,
            'revision': changed ? 'es@2' : 'es@1',
          },
        ];
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      const bridge = AppsChannel();
      final first = await bridge.listApps();
      expect(await bridge.listApps(known: first), same(first));
      changed = true;
      expect((await bridge.listApps(known: first)).single.revision, 'es@2');
    },
  );

  testWidgets(
    'Buscar canales permite números, espacios y corrección con el mando',
    (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('Inicio'))),
      );
      final result = showNameDialog(
        tester.element(find.text('Inicio')),
        '',
        channelSearch: true,
      );
      await tester.pumpAndSettle();
      for (final key in ['2', '4', 'Espacio', 'H', 'K', 'Borrar']) {
        await tester.tap(find.text(key));
        await tester.pump();
      }
      expect(find.text('24 H'), findsOneWidget);
      await tester.tap(find.text('Buscar'));
      await tester.pumpAndSettle();
      expect(await result, '24 H');
    },
  );

  testWidgets('TV abierta permite reintentar tras un fallo de lectura', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    var attempts = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'liveConfig') attempts++;
      throw PlatformException(code: 'TEST_ERROR');
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(const MaterialApp(home: LiveTvScreen()));
    await tester.pumpAndSettle();
    expect(find.textContaining('reintentar'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(attempts, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Un corte no retira el canal, un fallo sí, y el Reino Unido tiene nombre',
    (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final dir = Directory.systemTemp.createTempSync('openviu-test');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/live.m3u')
        ..writeAsStringSync(
          '#EXTM3U\n'
          '#EXTINF:-1 tvg-id="Uno.uk" group-title="News",Uno\n'
          'https://a.example.com/1.m3u8\n'
          '#EXTINF:-1 tvg-id="Dos.uk" group-title="News",Dos\n'
          'https://a.example.com/2.m3u8\n',
        );
      var answer = 'dropped';
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => switch (call.method) {
          'liveConfig' => {'file': file.path, 'countries': <String, String>{}},
          'getPrefs' => <String, Object?>{},
          'playStream' => answer,
          _ => null,
        },
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(const MaterialApp(home: LiveTvScreen()));
      for (var i = 0; i < 50 && find.text('Dos').evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump();
      }
      expect(find.text('Reino Unido'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Se cortó la señal'), findsOneWidget);
      expect(find.text('Dos'), findsOneWidget);

      answer = 'failed';
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      await tester.pump();
      expect(find.text('Dos'), findsNothing);
      expect(find.text('Uno'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Home vuelve al inicio desde TV abierta', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => switch (call.method) {
        'getPrefs' => {
          'showWeather': false,
          'sounds': 'off',
          'greeting': false,
        },
        'uptime' => 600000,
        'listApps' => <Object?>[],
        _ => null,
      },
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(const OpenviuApp());
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byType(LiveTvScreen), findsOneWidget);
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('home')),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(find.byType(LiveTvScreen), findsNothing);
    expect(find.byType(LiveTvTile), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  });

  for (final size in ['normal', 'large']) {
    testWidgets('Mando y dos filas sin solaparse en la TCL · $size', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final messenger = tester.binding.defaultBinaryMessenger;
      var launches = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'getPrefs':
            return {
              'showWeather': false,
              'tileSize': size,
              'sounds': 'off',
              'greeting': false,
            };
          case 'uptime':
            return 600000;
          case 'listApps':
            return [
              for (var i = 0; i < 10; i++)
                {
                  'packageName': 'tv.app$i',
                  'label': 'App $i',
                  'accent': 0xFF6699DD,
                },
            ];
          case 'listInputs':
            return [
              for (var i = 1; i <= 3; i++)
                {
                  'id': '$i',
                  'portId': '$i',
                  'label': 'HDMI $i',
                  'detected': false,
                },
            ];
          case 'recentApps':
            return ['tv.app0', 'tv.app1'];
          case 'launch':
            launches++;
            throw PlatformException(code: 'NOT_FOUND');
          default:
            return null;
        }
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(const OpenviuApp());
      await tester.pumpAndSettle();
      expect(find.byType(LiveTvTile), findsOneWidget);
      expect(find.byType(FocusRing), findsNothing);
      expect(find.byType(DeviceCard), findsNWidgets(3));
      expect(
        tester.getBottomLeft(find.byType(DeviceCard).first).dy,
        lessThan(tester.getTopLeft(find.text('Explorar')).dy),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 320));
      expect(find.byType(FocusRing), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(FocusRing), findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
      expect(find.text('Mantén OK para ver opciones'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 5));
      expect(launches, 1);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('No se pudo abrir App 0'), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Añadir a Favoritas'), findsOneWidget);
      expect(launches, 1);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(find.text('Buscar'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(find.text('Mantén OK para ver opciones'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
    });
  }
}
