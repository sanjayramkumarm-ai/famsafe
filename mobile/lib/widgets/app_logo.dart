import 'package:flutter/material.dart';

/// The FamSafe logo, drawn in the current text colour so it works in light and dark mode.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 96});
  final double size;

  @override
  Widget build(BuildContext context) => Center(
        child: Image.asset(
          'assets/logo/logo_white.png',
          height: size,
          fit: BoxFit.contain,
          color: Theme.of(context).colorScheme.onSurface,
          colorBlendMode: BlendMode.srcIn,
          filterQuality: FilterQuality.high,
          errorBuilder: (_, __, ___) => Icon(Icons.shield_outlined, size: size),
        ),
      );
}