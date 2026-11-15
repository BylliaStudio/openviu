# Siluetas blancas de consolas

El 2026-11-11 se sustituyeron las ilustraciones detalladas por siluetas blancas
planas, a petición del usuario: solo la forma, sin botones, logos, sombras ni
volumen. La PS5 usa como referencia la foto de la PS5 Slim y DualSense aportada
por el usuario; conserva consola a la derecha y mando a la izquierda.

Se utilizó **ImageGen integrado**, con transparencia real. Xbox y Switch usan
la silueta de PS5 como referencia de estilo. Las consolas, nombres y diseños de
los fabricantes pertenecen a sus respectivos titulares.

- Originales: `assets/consoles/source/ps5.png`, `xbox.png` y `switch.png`.
- PNG de referencia: `assets/consoles/ps5.png`, `xbox.png` y `switch.png`, 320 × 256.
- Preparación de las referencias: `tools/generate_console_assets.ps1`, conservando el alfa.
- Contornos finales limpios: `assets/consoles/ps5.svg`, `xbox.svg` y `switch.svg`.
- Interfaz: `lib/src/console_art.dart` dibuja esos contornos con una única tinta,
  sin detalles interiores, texturas ni bordes residuales del PNG. En las tarjetas
  se reducen a 74 × 60 y llevan transparencia suave y un borde de luz fino, según
  la petición posterior de un pequeño toque de cristal líquido. Los PNG son
  referencias del proceso de ImageGen y no se empaquetan en la aplicación.
- Asignación: `presetFor` conserva la preferencia manual y la detección HDMI-CEC.

## Prompts finales

### PS5

Use case: style-transfer. Asset type: flat white silhouette icon for an Android TV HDMI input tile. Image 1 is the exact shape and arrangement reference: PlayStation 5 Slim standing vertically on the right, DualSense controller on the lower left. Convert the photographed objects to a radically simplified solid white pictogram. Preserve the recognizable outer profile, the PS5 console's asymmetric curved upright panels and the DualSense's true rounded two-grip silhouette, and preserve the left-controller/right-console arrangement on a common baseline. Only the overall shapes, not a detailed illustration. Pure flat opaque white #FFFFFF silhouettes with genuine alpha transparency everywhere else. The console and controller must be visually separate with a small clear gap, not overlapping. NO buttons, NO sticks, NO logos, NO ports, NO vents, NO disc-slot, NO panel seams, NO dark internal parts, NO shading, NO gray, NO perspective shading, NO outlines, NO highlights, NO reflections, NO shadows, NO base/floor, NO text, NO border, NO background tile. Keep only the clean natural outside contours; simplify small protrusions. A compact balanced icon composition occupying roughly 75% of a square transparent canvas, readable at 48 px. This must look like a simple single-color system icon made from two filled white shapes, not a product render.

### Xbox

Use case: logo-brand. Asset type: simple white Xbox console silhouette icon for an Android TV HDMI tile. Image 1 is STYLE ONLY: copy its radical simplicity, solid white fill, transparent background, and left-controller/right-console arrangement. The physical subject must be an Xbox Series X rectangular vertical tower on the right with a recognizable Xbox controller outer silhouette on the lower left, both resting on one common baseline. Exactly two separate opaque white #FFFFFF filled silhouettes with a small transparent gap between them. Only the outside contour of each object. The tower is a very simple upright rectangular box, the Xbox controller has its familiar curved shoulders and two downward tapered grips. NO buttons, NO joysticks, NO cross, NO logos, NO X symbol, NO vents, NO top grille, NO ports, NO disc slot, NO outlines, NO gray, NO shading, NO perspective shading, NO highlights, NO shadows, NO floor, NO text, NO background tile. True alpha transparency. Compact balanced composition occupying around 75 percent of a square transparent canvas, readable at 48 px. Match the same visual weight and scale as the supplied silhouette style, but do not draw a PS5.

### Switch

Use case: logo-brand. Asset type: simple white Nintendo Switch silhouette icon for an Android TV HDMI tile. Image 1 is STYLE ONLY: copy its radical simplicity, solid white fill and transparent background; do not copy its PS5 subject. Subject: a Nintendo Switch handheld, front facing in landscape orientation with one rounded Joy-Con attached to each side. Represent it with only THREE pure opaque white #FFFFFF filled silhouettes: a plain central wide rectangular screen slab, a left rounded Joy-Con outer shape and a matching right rounded Joy-Con outer shape, separated by two slim vertical transparent gaps. Recognizable outside silhouette only, no buttons or interior details. NO buttons, NO sticks, NO cross, NO dots, NO logos, NO screen reflections, NO screen border or inner screen cutout, NO colors, NO gray, NO outlines, NO shading, NO 3D, NO highlights, NO shadows, NO floor, NO text, NO background tile. True alpha transparency. The single Switch device centered on a square transparent canvas, about 75 percent canvas width, balanced generous margins. It must read as a minimal flat white system pictogram, not a detailed product drawing.

