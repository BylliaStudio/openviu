// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'apps_channel.dart';
import 'panel_kit.dart';

/// Resultado del buscador: abrir una app, o pasar al buscador de Google.
typedef SearchResult = ({String? packageName, bool google});

/// Quita tildes y mayúsculas para comparar ("Música" coincide con "musica").
String normalizeForSearch(String s) {
  const from = 'áàäâãéèëêíìïîóòöôõúùüûñç';
  const to = 'aaaaaeeeeiiiiooooouuuunc';
  final out = StringBuffer();
  for (final ch in s.toLowerCase().characters) {
    final i = from.indexOf(ch);
    out.write(i >= 0 ? to[i] : ch);
  }
  return out.toString();
}

/// Apps cuyo nombre contiene [query]; primero las que empiezan por ella.
List<TvApp> searchApps(List<TvApp> apps, String query) {
  final q = normalizeForSearch(query.trim());
  if (q.isEmpty) return apps;
  final starts = <TvApp>[], contains = <TvApp>[];
  for (final a in apps) {
    final name = normalizeForSearch(a.label);
    if (name.startsWith(q) || name.split(' ').any((w) => w.startsWith(q))) {
      starts.add(a);
    } else if (name.contains(q)) {
      contains.add(a);
    }
  }
  return [...starts, ...contains];
}

/// Buscador propio de apps: teclado en pantalla a la izquierda y resultados a la derecha.
/// Se maneja entero con el mando; los resultados cambian con cada letra.
Future<SearchResult?> showSearchPanel(BuildContext context, {required List<TvApp> apps}) {
  return showGlassRoute<SearchResult>(
    context,
    builder: (context) => Material(
      type: MaterialType.transparency,
      child: _SearchPanel(apps: apps),
    ),
  );
}

class _SearchPanel extends StatefulWidget {
  const _SearchPanel({required this.apps});
  final List<TvApp> apps;

  @override
  State<_SearchPanel> createState() => _SearchPanelState();
}

class _SearchPanelState extends State<_SearchPanel> {
  static const _keys = 'ABCDEFGHIJKLMNÑOPQRSTUVWXYZ0123456789';
  static const _columns = 7;
  String _query = '';

  void _type(String ch) {
    if (_query.length < 24) setState(() => _query += ch);
  }

  void _backspace() {
    if (_query.isNotEmpty) setState(() => _query = _query.substring(0, _query.length - 1));
  }

  /// Con un teclado de verdad (o el del móvil) también se puede escribir.
  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.backspace) {
      _backspace();
      return KeyEventResult.handled;
    }
    final ch = e.character;
    if (ch != null && ch.length == 1 && RegExp(r'[a-zA-Z0-9ñÑ]').hasMatch(ch)) {
      _type(ch.toUpperCase());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final results = searchApps(widget.apps, _query);
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(40, 28, 40, 24),
        child: GlassPanel(
          opaque: true,
          padding: const EdgeInsets.fromLTRB(26, 22, 26, 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Izquierda: lo escrito y el teclado.
              SizedBox(
                width: 330,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.search_rounded, color: Colors.white70, size: 24),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _query.isEmpty ? 'Buscar apps' : _query,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              letterSpacing: _query.isEmpty ? 0 : 1.5,
                              color: _query.isEmpty ? Colors.white38 : Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Container(height: 2, color: Colors.white24),
                    const SizedBox(height: 14),
                    FocusTraversalGroup(
                      child: Column(
                        children: [
                          for (var r = 0; r * _columns < _keys.length; r++)
                            Row(
                              children: [
                                for (var c = 0; c < _columns; c++)
                                  if (r * _columns + c < _keys.length)
                                    KeyCap(
                                      label: _keys[r * _columns + c],
                                      autofocus: r == 0 && c == 0,
                                      onPressed: () => _type(_keys[r * _columns + c]),
                                    )
                                  else
                                    const SizedBox(width: 46, height: 44),
                              ],
                            ),
                          Row(
                            children: [
                              KeyCap(
                                wide: 2,
                                icon: Icons.space_bar_rounded,
                                label: 'Espacio',
                                onPressed: () => _type(' '),
                              ),
                              KeyCap(
                                wide: 2,
                                icon: Icons.backspace_outlined,
                                label: 'Borrar',
                                onPressed: _backspace,
                              ),
                              KeyCap(
                                wide: 3,
                                icon: Icons.travel_explore_rounded,
                                label: 'Google',
                                onPressed: () => Navigator.of(context).pop((
                                  packageName: null,
                                  google: true,
                                )),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    const Text(
                      'Elige letras con el mando · BACK cierra',
                      style: TextStyle(fontSize: 12, color: Colors.white38),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 26),
              // Derecha: resultados.
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _query.isEmpty
                          ? 'TODAS LAS APPS · ${results.length}'
                          : 'RESULTADOS · ${results.length}',
                      style: const TextStyle(
                        fontSize: 11,
                        letterSpacing: 1.6,
                        fontWeight: FontWeight.w700,
                        color: Colors.white54,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: results.isEmpty
                          ? const Center(
                              child: Text(
                                'Ninguna app se llama así.\nPrueba con «Google» para buscar fuera.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 15, color: Colors.white54, height: 1.5),
                              ),
                            )
                          : FocusTraversalGroup(
                              child: GridView.builder(
                                clipBehavior: Clip.hardEdge,
                                padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
                                gridDelegate:
                                    const SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 3,
                                      mainAxisSpacing: 14,
                                      crossAxisSpacing: 14,
                                      childAspectRatio: 16 / 9,
                                    ),
                                itemCount: results.length,
                                itemBuilder: (context, i) => _ResultTile(
                                  key: ValueKey(results[i].packageName),
                                  app: results[i],
                                  onPressed: () => Navigator.of(context).pop((
                                    packageName: results[i].packageName,
                                    google: false,
                                  )),
                                ),
                              ),
                            ),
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

/// Tecla del teclado en pantalla (también la usa el nombre del saludo).
class KeyCap extends StatefulWidget {
  const KeyCap({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.wide = 1,
    this.autofocus = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback onPressed;

  /// Ancho en teclas (las de abajo ocupan varias).
  final int wide;
  final bool autofocus;

  @override
  State<KeyCap> createState() => KeyCapState();
}

class KeyCapState extends State<KeyCap> {
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final fg = _focus ? const Color(0xFF0B0F14) : Colors.white;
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
        child: Container(
          width: 46.0 * widget.wide + (widget.wide > 2 ? 2 : 0),
          height: 44,
          padding: const EdgeInsets.all(3),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _focus
                  ? Colors.white.withValues(alpha: 0.95)
                  : Colors.white.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(11),
            ),
            child: widget.icon == null
                ? Text(
                    widget.label,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: fg),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(widget.icon, size: 16, color: fg),
                      const SizedBox(width: 5),
                      Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(
                        widget.label,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg),
                      ))),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// Tarjeta de una app en los resultados.
class _ResultTile extends StatefulWidget {
  const _ResultTile({super.key, required this.app, required this.onPressed});
  final TvApp app;
  final VoidCallback onPressed;

  @override
  State<_ResultTile> createState() => _ResultTileState();
}

class _ResultTileState extends State<_ResultTile> {
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final a = widget.app;
    return FocusableActionDetector(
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
        child: AnimatedScale(
          scale: _focus ? 1.07 : 1,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: a.banner == null ? Colors.white.withValues(alpha: 0.08) : const Color(0xFF1A2029),
              border: Border.all(
                color: _focus ? Colors.white : Colors.white.withValues(alpha: 0.10),
                width: _focus ? 2.5 : 1,
              ),
              image: a.banner == null
                  ? null
                  : DecorationImage(
                      image: ResizeImage(MemoryImage(a.banner!), width: 424),
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.low,
                    ),
              boxShadow: _focus
                  ? [BoxShadow(color: a.accent.withValues(alpha: 0.5), blurRadius: 18)]
                  : null,
            ),
            child: a.banner != null
                ? null
                : Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (a.icon != null)
                          Image.memory(
                            a.icon!,
                            width: 34,
                            height: 34,
                            cacheWidth: 96,
                            gaplessPlayback: true,
                            filterQuality: FilterQuality.low,
                          ),
                        const SizedBox(height: 5),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            a.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
