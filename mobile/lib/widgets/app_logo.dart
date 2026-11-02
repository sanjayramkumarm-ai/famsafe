import 'package:flutter/material.dart';

/// The FamSafe logo. Falls back to a shield icon if the image is missing.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 96});
  final double size;

  @override
  Widget build(BuildContext context) => Center(
        child: Image.asset(
          'assets/logo/logo.png',
          height: size,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
          errorBuilder: (_, __, ___) => Icon(Icons.shield_outlined, size: size),
        ),
      );
}