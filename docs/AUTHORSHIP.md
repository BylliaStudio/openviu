# Autoría y reutilización de Openviu

**Proyecto original: Openviu. Creado por BylliaStudio.**
Copyright (c) 2026 BylliaStudio.

El 2026-11-11 el titular eligió permitir versiones derivadas con créditos visibles
obligatorios. Las condiciones están en [LICENSE](../LICENSE); los avisos que deben
acompañar las distribuciones, en [NOTICE](../NOTICE).

## Dónde se conserva la atribución

- Cabeceras de los archivos propios de Dart, Kotlin y la herramienta de branding.
- `lib/src/app_identity.dart`: nombre, autor y avisos compilados, independientes
  de las preferencias de personalización.
- Personalizar → Créditos y licencia: autor, estudio (BylliaStudio) y licencia
  completa, disponibles sin conexión y navegables con el mando. Es el único sitio
  de la interfaz donde aparece el nombre del autor (cláusula 4 de LICENSE).
- Licencias de terceros: avisos originales incluidos por Flutter y la licencia
  propia registrada también en `LicenseRegistry`.
- `LICENSE` y `NOTICE`: incluidos como recursos dentro del APK.
- `android/app/src/main/res/values/ownership.xml` y metadatos `openviu.author`,
  `openviu.copyright` y `openviu.license` del manifest Android.

Las versiones modificadas que reutilicen material cubierto deben identificar
sus cambios, mantener los avisos y mostrar el reconocimiento indicado en LICENSE.
No pueden presentarse como oficiales sin autorización. La licencia permite
distribución gratuita o comercial; no obliga a publicar las modificaciones.

## Alcance real

Los avisos no son técnicamente imborrables: quien modifique el código puede
quitarlos. No se añaden bloqueos, llamadas a servidores ni mecanismos que dañen
una copia modificada. La licencia establece las condiciones de autorización;
una infracción y sus consecuencias se valoran según los derechos existentes y
la ley aplicable, no por una afirmación automática dentro de la app.

La legislación española reconoce el derecho de autoría y regula la autorización
para reproducir, modificar y distribuir software original. La OMPI explica que
la protección del software no depende, con carácter general, de un registro.
Estos avisos tampoco registran la marca Openviu ni garantizan exclusividad sobre
el nombre, ideas, materiales de terceros o elementos no protegibles.

Fuentes consultadas el 2026-11-11:

- [BOE: artículo 14, reconocimiento de autoría](https://www.boe.es/buscar/act.php?id=BOE-A-1996-8930#a14).
- [BOE: artículos 96 a 102, programas de ordenador](https://www.boe.es/buscar/act.php?id=BOE-A-1996-8930#a96).
- [OMPI: preguntas frecuentes sobre derecho de autor y software](https://www.wipo.int/en/web/copyright/faq-copyright).

Las licencias de Flutter, Android, bibliotecas y contenidos de terceros conservan
su alcance propio. El logo se creó con asistencia de ImageGen, según
[la documentación de branding](branding.md). La licencia propia solo concede
derechos que correspondan al titular; no sustituye las licencias ajenas.

## Verificación — 2026-11-11

- `flutter analyze --no-pub` y `flutter build apk --release`: correctos.
- `LICENSE` y `NOTICE` extraídos del APK y comparados íntegramente con los
  originales; metadatos de autoría confirmados con `aapt2 dump resources`.
- Instalación con `adb install -r` conservando los datos existentes.
- Revisados en la TCL el crédito del inicio, el nombre completo en el diálogo,
  la lectura y los botones con D-pad, el cierre y las licencias de terceros.
- Sin errores de Flutter/AndroidRuntime en el proceso probado.
- Captura: `build/branding-review/openviu-credits-final.png`.
- APK: `build/app/outputs/flutter-apk/app-release.apk`.
