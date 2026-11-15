# Colores del mando y cabecera HDMI

En el inicio de Openviu, también desde su modo reposo:

| Botón | Android | Selección |
| --- | --- | --- |
| Azul | 186 / colorF3Blue | PS5 |
| Verde | 184 / colorF1Green | Xbox |
| Rojo | 183 / colorF0Red | Switch |
| Naranja/amarillo | 185 / colorF2Yellow | Otros dispositivos detectados |

La asignación de cada puerto sigue Personalizar → Entradas HDMI y, cuando no hay
asignación manual, el nombre HDMI-CEC. Los puertos no están fijados por número en
el código. Las teclas de consola también permiten abrir el puerto asignado en
reposo; el naranja exige detección y excluye las tres consolas y entradas ocultas.
Si hay varias coincidencias se abre un selector; BACK lo cancela. La repetición
de una tecla mantenida no vuelve a abrir la entrada.

La cabecera muestra solo el color y el nombre de los dispositivos detectados
como conectados. Con un único aparato genérico usa su nombre; con varios muestra
«Otros · N». No quedan comandos de colores en el pie. Android notifica los cambios
por `TvInputCallback` y `SystemBridge.inputChanges`, evitando sondeos y reconstrucciones
cuando la lista no cambia. Los atajos no son globales: las otras aplicaciones
siguen recibiendo su propio mando. Tampoco interrumpen Personalizar ni los diálogos.

## Verificación — 2026-11-11

- Análisis Flutter sin incidencias y APK release compilado e instalado.
- Siete pruebas de selección, detección, prioridad, nombres y visibilidad: correctas.
- Eventos de mando enviados por ADB en la TCL: azul → HDMI 2 (`HDMI200004`),
  verde → HDMI 1 (`HW15`), rojo → HDMI 3 (`HW17`). Las actividades de TV y sus
  URI de entrada se comprobaron en Android.
- Naranja, sin otro aparato conectado: aviso «No hay otro dispositivo HDMI conectado».
- Cabecera final: solo azul / PS5, al estar Xbox y Switch sin señal detectada.
- Siluetas revisadas a 74 × 60 con el acabado de cristal suave solicitado.
- Sin errores Flutter/AndroidRuntime al abrir HDMI y volver al inicio.
- Captura: `build/branding-review/openviu-glass-hdmi-header.png`.

La detección corresponde a lo que anuncia la tele; no se simuló una desconexión
física de cables durante la comprobación.
