import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_info.dart';
import '../../widgets/app_logo.dart';
import '../trusted/trusted_widgets.dart';
import 'contact_actions.dart';
import 'settings_widgets.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  Future<void> _website(BuildContext context) async {
    try {
      if (await launchUrl(Uri.parse(AppInfo.website), mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    if (context.mounted) showSnack(context, 'Could not open the website.');
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('About FamSafe')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            const SizedBox(height: 16),
            const AppLogo(size: 120),
            const SizedBox(height: 12),
            Text(AppInfo.appName, textAlign: TextAlign.center, style: tt.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
            Text(AppInfo.tagline, textAlign: TextAlign.center, style: tt.titleMedium),
            const SizedBox(height: 20),
            Card(
              color: trustedCard(context),
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'FamSafe helps you stay connected with your family, share your location with people you choose, '
                  'and alert your trusted contacts if you need help. FamSafe does not contact police or emergency services for you.',
                  style: TextStyle(height: 1.45),
                ),
              ),
            ),
            SettingsGroup(title: 'App details', children: [
              const SettingsTile(icon: Icons.tag, title: 'Version', subtitle: AppInfo.version),
              const SettingsTile(icon: Icons.build_circle_outlined, title: 'Build number', subtitle: AppInfo.build),
              const SettingsTile(icon: Icons.groups_outlined, title: 'Developer', subtitle: AppInfo.developer),
              if (AppInfo.website.isNotEmpty)
                SettingsTile(icon: Icons.public, title: 'Website', subtitle: AppInfo.website, onTap: () => _website(context)),
              SettingsTile(
                icon: Icons.article_outlined,
                title: 'Open-source licences',
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: AppInfo.appName,
                  applicationVersion: '${AppInfo.version} (${AppInfo.build})',
                  applicationIcon: const Padding(padding: EdgeInsets.all(12), child: Icon(Icons.shield_outlined, size: 48)),
                ),
              ),
            ]),
            const SizedBox(height: 20),
            Text(AppInfo.copyright, textAlign: TextAlign.center, style: tt.bodySmall),
            const SizedBox(height: 24),
          ]),
        ),
      ),
    );
  }
}