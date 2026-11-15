// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_identity.dart';
import 'brand.dart';
import 'glass.dart';

Future<void> showOpenviuCredits(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const _CreditsDialog());

class _CreditsDialog extends StatefulWidget {
  const _CreditsDialog();

  @override
  State<_CreditsDialog> createState() => _CreditsDialogState();
}

class _CreditsDialogState extends State<_CreditsDialog> {
  final _scroll = ScrollController();
  final _licenseFocus = FocusNode(debugLabel: 'Openviu license');
  final _thirdPartyFocus = FocusNode(debugLabel: 'Third-party licenses');
  final _closeFocus = FocusNode(debugLabel: 'Close credits');
  late final _license = rootBundle.loadString('LICENSE');

  @override
  void dispose() {
    _scroll.dispose();
    _licenseFocus.dispose();
    _thirdPartyFocus.dispose();
    _closeFocus.dispose();
    super.dispose();
  }

  KeyEventResult _scrollWithRemote(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _thirdPartyFocus.requestFocus();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _closeFocus.requestFocus();
      return KeyEventResult.handled;
    }
    if (!_scroll.hasClients) return KeyEventResult.ignored;
    final delta = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => 100.0,
      LogicalKeyboardKey.arrowUp => -100.0,
      _ => 0.0,
    };
    if (delta == 0) return KeyEventResult.ignored;
    final target = (_scroll.offset + delta).clamp(
      0.0,
      _scroll.position.maxScrollExtent,
    );
    // En los extremos se puede pasar a los botones con el mando.
    if ((target - _scroll.offset).abs() < 1) {
      if (delta > 0) _thirdPartyFocus.requestFocus();
      return KeyEventResult.handled;
    }
    _scroll.animateTo(
      target,
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
    );
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF141820),
      insetPadding: const EdgeInsets.symmetric(horizontal: 48, vertical: 28),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: SizedBox(
        width: 620,
        height: math.min(440, MediaQuery.sizeOf(context).height - 56),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const LauncherBrand(size: 30),
              const SizedBox(height: 16),
              const Row(
                children: [
                  Text(
                    'Créditos y licencia',
                    style: TextStyle(fontSize: 13, color: Colors.white60),
                  ),
                  Spacer(),
                  Text(
                    '↑↓ Leer · ←→ Botones',
                    style: TextStyle(fontSize: 11, color: Colors.white54),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              const Text(
                projectAuthor,
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 5),
              const Text(
                appCopyright,
                style: TextStyle(fontSize: 12, color: Colors.white60),
              ),
              const SizedBox(height: 8),
              const Text(
                'Código y descargas: $projectUrl',
                style: TextStyle(fontSize: 13, color: Colors.white70),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Focus(
                  focusNode: _licenseFocus,
                  autofocus: true,
                  onKeyEvent: _scrollWithRemote,
                  child: Semantics(
                    label:
                        'Licencia de Openviu. Arriba y abajo para leer; izquierda y derecha para los botones.',
                    child: Scrollbar(
                      controller: _scroll,
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        controller: _scroll,
                        padding: const EdgeInsets.only(right: 16),
                        child: FutureBuilder<String>(
                          future: _license,
                          builder: (context, snapshot) => Text(
                            snapshot.data ??
                                (snapshot.hasError
                                    ? 'No se pudo cargar la licencia. Cierra y vuelve a intentarlo.'
                                    : 'Cargando licencia…'),
                            style: const TextStyle(
                              fontSize: 13,
                              height: 1.5,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onKeyEvent: (_, event) {
                  if (event is! KeyUpEvent &&
                      event.logicalKey == LogicalKeyboardKey.arrowUp) {
                    _licenseFocus.requestFocus();
                    return KeyEventResult.handled;
                  }
                  return KeyEventResult.ignored;
                },
                child: Row(
                  children: [
                    GlassPillButton(
                      focusNode: _thirdPartyFocus,
                      icon: Icons.description_outlined,
                      label: 'Licencias de terceros',
                      alwaysShowLabel: true,
                      onPressed: () => showLicensePage(
                        context: context,
                        applicationName: appName,
                        applicationLegalese: appCopyright,
                      ),
                    ),
                    const Spacer(),
                    GlassPillButton(
                      focusNode: _closeFocus,
                      icon: Icons.check_rounded,
                      label: 'Cerrar',
                      alwaysShowLabel: true,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
