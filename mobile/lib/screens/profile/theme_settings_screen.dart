import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/theme_provider.dart';

class ThemeSettingsScreen extends StatelessWidget {
  const ThemeSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tp = context.watch<ThemeProvider>();
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    Widget option(ThemeMode m, IconData icon, String title, String sub) {
      final selected = tp.mode == m;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => tp.setMode(m),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: selected ? cs.primary.withValues(alpha: 0.14) : cs.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: selected ? cs.primary : Colors.transparent, width: 1.5),
            ),
            child: Row(children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? cs.primary : cs.surfaceContainerHighest,
                ),
                child: Icon(icon, color: selected ? cs.onPrimary : cs.onSurfaceVariant),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(sub, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ]),
              ),
              Icon(selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                  color: selected ? cs.primary : cs.outline),
            ]),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Appearance')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text('Choose how FamSafe looks', style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
                const SizedBox(height: 16),
                option(ThemeMode.light, Icons.light_mode_rounded, 'Light', 'Bright background'),
                option(ThemeMode.dark, Icons.dark_mode_rounded, 'Dark', 'Black background, easier at night'),
                option(ThemeMode.system, Icons.brightness_auto_rounded, 'System default', 'Follow your phone setting'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}