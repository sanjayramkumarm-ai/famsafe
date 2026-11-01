import 'package:flutter/material.dart';
import '../trusted/trusted_widgets.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('About FamSafe')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.all(24), children: [
            const SizedBox(height: 16),
            const Icon(Icons.shield_outlined, size: 96),
            const SizedBox(height: 12),
            Text('FamSafe', textAlign: TextAlign.center, style: tt.headlineLarge?.copyWith(fontWeight: FontWeight.bold)),
            Text('Family Safety, Always', textAlign: TextAlign.center, style: tt.titleMedium),
            const SizedBox(height: 24),
            Card(
              color: trustedCard(context),
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Text('FamSafe helps you stay connected with your family, share your location with people you choose, '
                    'and alert your trusted contacts if you need help. FamSafe does not contact police or emergency services for you.'),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}