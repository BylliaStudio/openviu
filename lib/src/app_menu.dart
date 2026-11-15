// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'panel_kit.dart';

/// Lo que se puede hacer con una app desde su menú (mantener OK sobre la tarjeta).
enum AppMenuAction { open, favorite, moveLeft, moveRight, hide, info, uninstall }

/// Menú de una app. Devuelve la acción elegida, o null si se cierra con BACK.
///
/// [canMoveLeft]/[canMoveRight]: solo en la fila "Favoritas", donde el orden es tuyo.
Future<AppMenuAction?> showAppMenu(
  BuildContext context, {
  required String title,
  required Color accent,
  required bool isFavorite,
  required bool canMoveLeft,
  required bool canMoveRight,
  String? detail,
}) {
  return showGlassRoute<AppMenuAction>(
    context,
    builder: (context) {
      // El menú se abre manteniendo OK: mientras siga pulsado, el mando manda
      // repeticiones de OK que elegirían "Abrir" sin querer. Se ignoran hasta soltarlo.
      final openedAt = DateTime.now();
      void pick(AppMenuAction a) {
        final fresh = DateTime.now().difference(openedAt) < const Duration(milliseconds: 1500);
        if (_stillFromOpening && fresh) return;
        Navigator.of(context).pop(a);
      }

      return _ReleaseWatcher(
        child: Center(
        child: Material(
          type: MaterialType.transparency,
          child: FocusTraversalGroup(
            child: GlassPanel(
              width: 340,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (detail != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 18, top: 2),
                      child: Text(
                        detail,
                        style: const TextStyle(fontSize: 12.5, color: Colors.white60),
                      ),
                    ),
                  const SizedBox(height: 14),
                  MenuRow(
                    autofocus: true,
                    icon: Icons.play_arrow_rounded,
                    label: 'Abrir',
                    onPressed: () => pick(AppMenuAction.open),
                  ),
                  MenuRow(
                    icon: isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
                    label: isFavorite ? 'Quitar de Favoritas' : 'Añadir a Favoritas',
                    onPressed: () => pick(AppMenuAction.favorite),
                  ),
                  if (canMoveLeft)
                    MenuRow(
                      icon: Icons.arrow_back_rounded,
                      label: 'Mover a la izquierda',
                      onPressed: () => pick(AppMenuAction.moveLeft),
                    ),
                  if (canMoveRight)
                    MenuRow(
                      icon: Icons.arrow_forward_rounded,
                      label: 'Mover a la derecha',
                      onPressed: () => pick(AppMenuAction.moveRight),
                    ),
                  MenuRow(
                    icon: Icons.visibility_off_rounded,
                    label: 'Ocultar del inicio',
                    onPressed: () => pick(AppMenuAction.hide),
                  ),
                  MenuRow(
                    icon: Icons.info_outline_rounded,
                    label: 'Información de la app',
                    onPressed: () => pick(AppMenuAction.info),
                  ),
                  MenuRow(
                    danger: true,
                    icon: Icons.delete_outline_rounded,
                    label: 'Desinstalar',
                    onPressed: () => pick(AppMenuAction.uninstall),
                  ),
                ],
              ),
            ),
          ),
        ),
        ),
      );
    },
  );
}

/// true mientras no se haya soltado el OK con el que se abrió el menú.
bool _stillFromOpening = false;

/// Vigila el teclado mientras el menú está abierto para saber cuándo se suelta OK.
class _ReleaseWatcher extends StatefulWidget {
  const _ReleaseWatcher({required this.child});
  final Widget child;

  @override
  State<_ReleaseWatcher> createState() => _ReleaseWatcherState();
}

class _ReleaseWatcherState extends State<_ReleaseWatcher> {
  @override
  void initState() {
    super.initState();
    _stillFromOpening = HardwareKeyboard.instance.logicalKeysPressed.any(
      (k) => k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter,
    );
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent e) {
    if (e is KeyUpEvent) _stillFromOpening = false;
    return false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
