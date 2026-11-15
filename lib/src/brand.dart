// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.

import 'package:flutter/material.dart';

import 'app_identity.dart';

/// Identidad compartida por el inicio, Personalizar y el modo reposo.
class LauncherBrand extends StatelessWidget {
  const LauncherBrand({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: appName,
      image: true,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/branding/openviu-mark.png',
              width: size,
              height: size,
              cacheWidth: 128,
              filterQuality: FilterQuality.medium,
            ),
            SizedBox(width: size * 0.25),
            Text(
              appName,
              style: TextStyle(
                fontSize: size * 0.61,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.6,
                color: const Color(0xFFF5F5F2),
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
