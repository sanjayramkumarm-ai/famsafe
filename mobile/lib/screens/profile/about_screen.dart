import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../widgets/app_logo.dart';

// Legal links: leave a value empty ('') and its row is hidden (no fake links).
const _privacyUrl = '';
const _termsUrl = '';
const _dataDeletionUrl = '';
const _supportEmail = 'famsafeteam@gmail.com';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  late final Future<PackageInfo> _info = PackageInfo.fromPlatform();

  Future<void> _open(String url) async {
    final ok = await launchUrl(Uri.parse(url),
        mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Could not open link')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;

    return Scaffold(
      appBar: AppBar(title: const Text('About FamSafe')),
      body: SafeArea(
        child: FutureBuilder<PackageInfo>(
          future: _info,
          builder: (context, snap) {
            final version = snap.data?.version ?? '';
            final build = snap.data?.buildNumber ?? '';
            return ListView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
              children: [
                const SizedBox(height: 16),
                const Center(child: AppLogo(size: 104)),
                const SizedBox(height: 16),
                Text('FamSafe',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('Family Safety, Always',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(color: muted)),
                const SizedBox(height: 8),
                Text('STAY CONNECTED. STAY INFORMED.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall
                        ?.copyWith(color: muted, letterSpacing: 1.6)),

                const _Section('About FamSafe'),
                Text(
                  'FamSafe is a family safety application designed to help people stay connected with their loved ones. It provides tools for family connections, location sharing, journey updates and emergency notifications to trusted contacts.',
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: muted, height: 1.5),
                ),

                const _Section('Our features'),
                const _Feature(Icons.groups_outlined, 'Family Connection',
                    'Connect and manage your family members.'),
                const _Feature(Icons.location_on_outlined,
                    'Live Location Sharing',
                    'Share your location with selected family members.'),
                const _Feature(Icons.route_outlined, 'Journey Tracking',
                    'Keep track of journeys and stay informed.'),
                const _Feature(Icons.sos_outlined, 'Emergency SOS',
                    'Send emergency alerts to your trusted contacts.'),
                const _Feature(Icons.contacts_outlined, 'Trusted Contacts',
                    'Manage people who can receive emergency notifications.'),
                const _Feature(Icons.notifications_none, 'Family Alerts',
                    'View important notifications and updates.'),

                const _Section('Application details'),
                _Surface(children: [
                  const _InfoRow('Application name', 'FamSafe'),
                  _InfoRow('Version', version.isEmpty ? '—' : version),
                  _InfoRow('Build number', build.isEmpty ? '—' : build),
                  const _InfoRow('Developer', 'FamSafe Team'),
                  const _InfoRow('Platform', 'Android', last: true),
                ]),

                const _Section('Privacy and safety'),
                Text(
                  'FamSafe helps users stay connected with their family and share information with people they choose. Location sharing and emergency notifications depend on device permissions and network availability.',
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: muted, height: 1.5),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    border: Border.all(color: scheme.outlineVariant),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, size: 20, color: scheme.onSurface),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'FamSafe does not directly contact police or emergency services on your behalf.',
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),

                const _Section('Legal and support'),
                _Surface(children: [
                  if (_privacyUrl.isNotEmpty)
                    _NavRow(Icons.privacy_tip_outlined, 'Privacy Policy',
                        () => _open(_privacyUrl)),
                  if (_termsUrl.isNotEmpty)
                    _NavRow(Icons.description_outlined, 'Terms of Service',
                        () => _open(_termsUrl)),
                  if (_dataDeletionUrl.isNotEmpty)
                    _NavRow(Icons.delete_outline, 'Data Deletion Policy',
                        () => _open(_dataDeletionUrl)),
                  _NavRow(Icons.mail_outline, 'Contact Support',
                      () => _open('mailto:$_supportEmail?subject=FamSafe%20Support')),
                  _NavRow(
                    Icons.article_outlined,
                    'Open-source licences',
                    () => showLicensePage(
                      context: context,
                      applicationName: 'FamSafe',
                      applicationVersion: version,
                    ),
                    last: true,
                  ),
                ]),

                const SizedBox(height: 32),
                Text('© 2026 FamSafe. All rights reserved.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(color: muted)),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 32, bottom: 12),
        child: Text(text,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w600)),
      );
}

class _Feature extends StatelessWidget {
  const _Feature(this.icon, this.title, this.subtitle);
  final IconData icon;
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 24, color: theme.colorScheme.onSurface),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: theme.textTheme.bodyLarge
                        ?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Surface extends StatelessWidget {
  const _Surface({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(12),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: children),
      );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value, {this.last = false});
  final String label;
  final String value;
  final bool last;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(bottom: BorderSide(color: theme.colorScheme.outlineVariant)),
      ),
      child: Row(
        children: [
          Expanded(
              child: Text(label,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant))),
          Text(value,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _NavRow extends StatelessWidget {
  const _NavRow(this.icon, this.label, this.onTap, {this.last = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool last;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          border: last
              ? null
              : Border(
                  bottom: BorderSide(color: theme.colorScheme.outlineVariant)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 22, color: theme.colorScheme.onSurface),
            const SizedBox(width: 16),
            Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
            Icon(Icons.chevron_right,
                size: 22, color: theme.colorScheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}