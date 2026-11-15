<p align="center">
  <img src="assets/branding/openviu-banner.png" alt="Openviu" width="520">
</p>

<p align="center">
  <b>Tu tele. Libre y rápida.</b><br>
  Un lanzador (pantalla de inicio) para Android TV y Google TV, sin anuncios, con diseño propio.
</p>

<p align="center">
  <a href="../../releases/latest"><b>⬇ Descargar la última versión</b></a> ·
  <a href="#instalarlo">Instalarlo</a> ·
  <a href="#seguridad-y-privacidad">Seguridad</a> ·
  <a href="#compilar-desde-el-código">Compilar</a>
</p>

![Inicio de Openviu](docs/capturas/inicio.png)

## Qué es

Openviu sustituye la pantalla de inicio de Google TV por una propia: tus apps ordenadas en
filas, tus consolas por HDMI, el tiempo y lo que tienes a medias, todo con un estilo de
cristal oscuro y sin publicidad ni recomendaciones que no has pedido.

**Lo que trae**

- **Filas como el lanzador oficial**: Favoritas, Seguir viendo (Plex), Recientes, Entradas
  HDMI, Para ver, TV en directo y el resto de apps.
- **Entradas HDMI con tus aparatos**: PS5, Xbox o Switch con su icono; al abrirlas, la tele
  cambia de entrada y, por HDMI-CEC, puede encender la consola. Los botones de colores del
  mando saltan directos a cada una.
- **Menú de cada app** (mantener OK): añadir a Favoritas, ordenarlas, ocultar, ver
  información o desinstalar.
- **Buscador propio** con teclado en pantalla: dos letras y aparece la app.
- **Centro de control**: memoria, red, sonidos, entradas y ajustes a un toque.
- **Saludo al encender** («Buenos días, Ana») con el tiempo y lo último que veías.
- **Fondo vivo** que cambia con la hora y el clima (lluvia o nieve de verdad en pantalla) y
  **fondo de cine** con la imagen de lo que tienes enfocado en Plex.
- **Reproduciendo ahora** con controles, **tiempo** de tu ciudad, iconos de **Wi-Fi** y
  **memoria**, partículas de luz, bordes animados y **sonidos** de navegación.
- **Tarjeta TV** que abre la antena (TDT) o, si no hay canales, los canales por internet del
  fabricante, en vez de la última entrada HDMI.

| Menú de una app | Buscador | Saludo al encender |
|---|---|---|
| ![Menú](docs/capturas/menu-app.png) | ![Buscador](docs/capturas/buscador.png) | ![Saludo](docs/capturas/saludo.png) |

## Teles compatibles

- ✅ **Google TV y Android TV** (Android 9 o superior). Probado en una TCL con Google TV
  (Android 12).
- ❌ **No funciona** en Hisense VIDAA, Samsung Tizen, LG webOS ni Amazon Fire TV: no son
  Android o no permiten cambiar la pantalla de inicio. En esas teles puedes usar un
  Chromecast con Google TV, un Google TV Streamer o un TV Box con Android TV.

## Instalarlo

### Con el instalador para Windows (recomendado)

| | |
|---|---|
| ![Elegir la tele](docs/capturas/instalador-elegir.png) | ![Instalado](docs/capturas/instalador-listo.png) |

1. **En la tele**: Ajustes → Sistema → Información → pulsa 7 veces «Compilación del SO».
   Después, Ajustes → Sistema → Opciones de desarrollador → activa **Depuración USB**.
2. **En el PC**: descarga `Openviu-Instalador.zip` de
   [Releases](../../releases/latest), descomprímelo entero y abre **Instalar Openviu.exe**.
3. Escribe la IP de la tele (o pulsa **Buscar tele**), deja marcado **Usar como pantalla de
   inicio** y pulsa **Instalar Openviu**.
4. La primera vez, **acepta en la tele** el aviso «¿Permitir depuración USB?».

Al ser un programa nuevo sin firma digital de empresa, Windows puede mostrar «Windows
protegió su PC»: pulsa *Más información → Ejecutar de todas formas*. Más detalles en
[Seguridad y privacidad](#seguridad-y-privacidad).

### Sin Windows (macOS, Linux o a mano)

Con [adb](https://developer.android.com/tools/releases/platform-tools) y el APK de la
página de [Releases](../../releases/latest):

```bash
adb connect IP_DE_LA_TELE:5555
adb install -r Openviu.apk
adb shell appops set com.openviu.tv GET_USAGE_STATS allow
adb shell cmd notification allow_listener com.openviu.tv/com.openviu.tv.MediaListener
```

Para que sea la pantalla de inicio en Google TV hay que desactivar el lanzador de Google y
su asistente (no se borran, se pueden reactivar):

```bash
adb shell pm disable-user --user 0 com.google.android.apps.tv.launcherx
adb shell pm disable-user --user 0 com.google.android.tungsten.setupwraith
adb shell cmd package set-home-activity com.openviu.tv/.MainActivity
```

### Volver al lanzador original

En el instalador, **Volver al launcher original**. A mano:

```bash
adb shell pm enable com.google.android.apps.tv.launcherx
adb shell pm enable com.google.android.tungsten.setupwraith
```

Un restablecimiento de fábrica de la tele también lo deja todo como venía.

## Seguridad y privacidad

- **Sin anuncios, sin cuentas, sin estadísticas de uso.** Openviu no tiene servidor propio
  ni envía datos sobre ti a ningún sitio.
- **Solo se conecta a:**
  - [Open-Meteo](https://open-meteo.com) para el tiempo, enviando únicamente las
    coordenadas de la ciudad que eliges;
  - **Plex** (plex.tv y tu propio servidor), solo si vinculas tu cuenta. El enlace se hace
    con un código en plex.tv/link: Openviu nunca ve tu contraseña.
- **Permisos y para qué sirven:**

  | Permiso | Para qué |
  |---|---|
  | Internet, estado de red y Wi-Fi | El tiempo, Plex y el icono de la señal |
  | Estadísticas de uso (se concede por adb) | La fila Recientes |
  | Acceso a notificaciones (se concede por adb) | Reproduciendo ahora y sus controles |
  | Leer la guía de TV | Saber si la antena tiene canales guardados |
  | Cerrar procesos en segundo plano | El botón Liberar memoria |
  | Solicitar desinstalación | «Desinstalar» del menú (Android siempre pide confirmación) |

  No usa servicios de accesibilidad, ni permisos de micrófono, cámara, ubicación o
  almacenamiento.
- **Los datos se quedan en la tele** (preferencias y, si lo vinculas, el token de Plex), en
  el almacenamiento privado de la app y con las copias de seguridad desactivadas.
- **El APK va firmado** siempre con la misma clave de Openviu; su huella SHA-256 está en
  las notas de cada versión.
- **El instalador de Windows** no pide administrador, no instala nada en el PC y no se
  conecta a internet. Usa `adb` (la herramienta oficial de Google, incluida con su
  licencia) para hablar con la tele que eliges. «Buscar tele» comprueba qué aparatos de tu
  red tienen abierto el puerto de depuración 5555; algún antivirus puede avisarlo como
  «escaneo de red». Puedes comprobar que tu descarga es la original comparando
  `Get-FileHash Openviu-Instalador.zip` con `SHA256SUMS.txt`.
- ¿Has encontrado un fallo de seguridad? Mira [SECURITY.md](SECURITY.md).

> **Consejo:** cuando termines de instalar, puedes volver a desactivar la *Depuración USB*
> en la tele. Openviu sigue funcionando; solo la necesitas para instalar o actualizar.

## Compilar desde el código

Necesitas [Flutter](https://flutter.dev) 3.44 o superior y el SDK de Android.

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm,android-arm64
```

Sin `android/key.properties`, la versión *release* se firma con la clave de depuración, así
que cualquiera puede compilarla e instalarla. El instalador de Windows se compila con
`tools/instalador/build.ps1` (usa el compilador de C# que ya trae Windows).

Estructura: la interfaz está en `lib/src/` (Flutter) y la parte nativa (apps, entradas
HDMI, sesiones multimedia, sonidos) en `android/app/src/main/kotlin/com/openviu/tv/`.

## Licencia y créditos

**Openviu — Creado por BylliaStudio.**
Copyright (c) 2026 BylliaStudio.

Puedes usarlo, estudiarlo, modificarlo y distribuirlo, también con fines comerciales,
conservando los avisos y mostrando los créditos en un apartado visible de la app. Las
condiciones completas están en [LICENSE](LICENSE) y los créditos en [NOTICE](NOTICE)
([cómo se conserva la atribución](docs/AUTHORSHIP.md)).

### Aviso

- Openviu se ofrece **tal cual, sin garantía de ningún tipo** (cláusula 8 de
  [LICENSE](LICENSE)). Usarlo como pantalla de inicio desactiva el lanzador de fábrica; es
  reversible en cualquier momento (ver [Volver al lanzador original](#volver-al-lanzador-original)),
  pero lo haces bajo tu responsabilidad.
- Openviu **no incluye, vende ni enlaza contenidos audiovisuales**: solo muestra y abre las
  apps que ya tienes instaladas en tu tele. Cada usuario es responsable de las apps y
  servicios que utiliza.
- Openviu no está afiliado con Google, TCL, Plex ni los fabricantes de consolas. Los
  nombres, logos y contenidos de las apps y servicios de terceros pertenecen a sus
  titulares.
