import 'package:flutter/material.dart';

/// Temporary screen for Settings items that are not built yet.
/// Each item is replaced by its real screen in a later phase.
class ComingSoonScreen extends StatelessWidget {
  const ComingSoonScreen({
    super.key,
    required this.title,
    required this.icon,
    required this.phase,
    required this.description,
  });
  final String title;
  final IconData icon;
  final int phase;
  final String description;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: cs.primary.withAlpha(36)),
                  child: Icon(icon, size: 48, color: cs.primary),
                ),
                const SizedBox(height: 20),
                Text(title, style: tt.titleLarge?.copyWith(fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text(description, style: tt.bodyMedium, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                Chip(label: Text('Not available yet - planned for Phase $phase')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}