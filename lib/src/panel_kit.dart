// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'package:flutter/material.dart';

import 'glass.dart';

/// Piezas comunes de los paneles que flotan sobre el inicio (menú de una app, centro de
/// control, buscador): la tarjeta de cristal oscuro y la fila que se enfoca con el mando.

/// Tarjeta de cristal oscuro con borde brillante. Opaca casi del todo: sin blur.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.radius = 28,
    this.padding = const EdgeInsets.fromLTRB(24, 22, 24, 20),
    this.width,
    this.opaque = false,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final double? width;

  /// Sin transparencia: para paneles grandes con mucho texto (el buscador).
  final bool opaque;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: GlassRimPainter(radius: radius),
      child: Container(
        width: width,
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: opaque
                ? const [Color(0xFF1C222E), Color(0xFF0C0F15)]
                : const [Color(0xF5202634), Color(0xF50D1017)],
          ),
        ),
        child: child,
      ),
    );
  }
}

/// Fila de un menú: icono, texto y (opcional) valor a la derecha. Blanca al enfocarla.
class MenuRow extends StatefulWidget {
  const MenuRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.value,
    this.autofocus = false,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final String? value;
  final VoidCallback onPressed;
  final bool autofocus;

  /// Acción delicada (desinstalar): icono en rojo.
  final bool danger;

  @override
  State<MenuRow> createState() => _MenuRowState();
}

class _MenuRowState extends State<MenuRow> {
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final fg = _focus ? const Color(0xFF0B0F14) : Colors.white;
    final iconColor = widget.danger
        ? (_focus ? const Color(0xFFC62828) : const Color(0xFFFF6B6B))
        : fg;
    return FocusableActionDetector(
      autofocus: widget.autofocus,
      onFocusChange: (f) => setState(() => _focus = f),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onPressed();
            return null;
          },
        ),
      },
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: _focus
                ? Colors.white.withValues(alpha: 0.95)
                : Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Icon(widget.icon, size: 19, color: iconColor),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: fg),
                ),
              ),
              if (widget.value != null)
                Text(
                  widget.value!,
                  style: TextStyle(fontSize: 14, color: fg.withValues(alpha: 0.75)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Abre [builder] como panel sobre el inicio: fondo oscurecido y entrada con un pequeño
/// zoom (centro) o deslizándose desde la derecha ([side]). BACK lo cierra.
Future<T?> showGlassRoute<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool side = false,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cerrar',
    barrierColor: const Color(0x8C000000),
    transitionDuration: Duration(milliseconds: side ? 300 : 200),
    pageBuilder: (context, _, _) => builder(context),
    transitionBuilder: (context, anim, _, child) {
      final curve = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      if (side) {
        return SlideTransition(
          position: Tween(begin: const Offset(0.35, 0), end: Offset.zero).animate(curve),
          child: child,
        );
      }
      return ScaleTransition(
        scale: Tween(begin: 0.92, end: 1.0).animate(curve),
        child: child,
      );
    },
  );
}
