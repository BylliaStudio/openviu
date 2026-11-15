# Openviu

Nombre elegido por el usuario el 2026-11-11: **Openviu**, con una `i` entre la `v`
y la `u`. La marca se presenta sin sufijo «TV» ni pastilla de color.
Lema: **Tu tele. Libre y rápida.** La ausencia de publicidad se refiere al launcher,
no al contenido de las aplicaciones que se abren desde él.

Símbolo minimalista casi monocromo: una «O» de contorno cuadrado y esquinas suaves,
abierta a la derecha, con reproducción en negativo. Blanco cálido sobre grafito,
sin efectos de cristal ni acentos multicolor. Los temas de fondo de la interfaz
siguen siendo personalizables. No se ha realizado una comprobación registral.

## Archivos

- `assets/branding/openviu-source.png`: imagen original con transparencia.
- `assets/branding/openviu-mark.png`: versión optimizada a 256 px usada por Flutter.
- `assets/branding/openviu-banner.png`: presentación del símbolo y nombre, 640 × 360.
- `lib/src/brand.dart`: símbolo, nombre tipográfico y lema reutilizados en inicio,
  Personalizar y reposo. El logo es decorativo y no añade paradas al foco del mando.
- `android/app/src/main/res/mipmap-*/ic_launcher.png`: iconos clásicos por densidad.
- `android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml`: icono adaptativo.
- `android/app/src/main/res/drawable-nodpi/openviu_banner.png`: banner 640 × 360.
- `android/app/src/main/res/drawable-xhdpi/openviu_splash.png`: símbolo de arranque.

El identificador de la app es `com.openviu.tv` y el nombre visible, incluido el
cliente Plex, es Openviu.

## Verificación — 2026-11-11

- `flutter analyze --no-pub`: sin incidencias.
- `flutter build apk --release`: APK compilado correctamente.
- Instalado con `adb install -r` y abierto en la TCL.
- Revisados visualmente inicio y Personalizar; mando probado para subir a la barra,
  abrir el panel con OK y cerrarlo con BACK. Sin errores en Flutter/AndroidRuntime.
- Nombre «Openviu», icono y banner confirmados en el APK con `aapt2 dump badging`.
- Capturas: `build/branding-review/openviu-home.png` y `openviu-settings.png`.
- APK: `build/app/outputs/flutter-apk/app-release.apk`.

## Generación de la imagen

Se utilizó la herramienta integrada **ImageGen**, con fondo transparente; no la CLI
ni una clave API. El nombre se compone con texto real para conservar su legibilidad.
`tools/generate_brand_assets.ps1` realiza únicamente recorte de márgenes, escalado
y composición de los tamaños nativos, conservando el alfa del símbolo.

Prompt final utilizado:

> Use case: logo-brand. Asset type: final standalone app logo symbol for Openviu, a personal Android TV launcher. Primary request: an extremely simple, memorable, flat monochrome emblem. Design a single bold connected softly squared O loop that suggests an open television screen. Its central negative space is a crisp rounded right-pointing playback triangle, with a narrow purposeful diagonal opening joining that negative space to the outside on the right. The result should read as one confident O/open-view symbol, with a distinctive silhouette, not several separate objects. Style: precise minimalist Swiss geometric identity, flat vector-like solid fill, balanced optical proportions, gently rounded corners, thick clear silhouette readable at 24 pixels. Color: one solid warm white #F5F5F2 only, full opacity inside the emblem, on true alpha transparency. Composition: one centered front-facing symbol, compact nearly square silhouette, about 70% of the square canvas with even transparent margins. Constraints: no text, no wordmark, no gradients, no colors, no glow, no shadows, no bevels, no glass, no 3D, no texture, no frame behind the emblem, no mockup, no extra dots, no antennae, no additional decorative elements, no watermark. Deliver only the clean white logo mark with a genuinely transparent background.
