import 'package:flutter/material.dart';

/// Top part of the FamSafe logo (the family figures), sized for headers.
class AppLogoMark extends StatelessWidget {
  const AppLogoMark({super.key, this.height = 32});
  final double height;
  static const double _crop = 0.66;

  @override
  Widget build(BuildContext context) => ClipRect(
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: _crop,
          child: Image.asset(
            'assets/logo/logo_white.png',
            height: height / _crop,
            fit: BoxFit.contain,
            color: Theme.of(context).colorScheme.onSurface,
            colorBlendMode: BlendMode.srcIn,
            filterQuality: FilterQuality.high,
            errorBuilder: (_, __, ___) => Icon(Icons.shield_outlined, size: height),
          ),
        ),
      );
}