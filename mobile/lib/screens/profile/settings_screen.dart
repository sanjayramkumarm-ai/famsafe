import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../trusted/trusted_contacts_screen.dart';
import '../trusted/trusted_widgets.dart';
import 'about_screen.dart';
import 'account_settings_screen.dart';
import 'coming_soon_screen.dart';
import 'data_deletion_screen.dart';
import 'help_support_screen.dart';
import 'legal_content.dart';
import 'legal_screen.dart';
import 'share_screen.dart';
import 'user_guide_screen.dart';
import 'edit_profile_screen.dart';
import 'location_permissions_screen.dart';
import 'notification_settings_screen.dart';
import 'settings_widgets.dart';
import 'profile_photo.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _open(BuildContext c, Widget p) => Navigator.of(c).push(MaterialPageRoute(builder: (_) => p));

  void _soon(BuildContext c, String title, IconData icon, int phase, String description) =>
      _open(c, ComingSoonScreen(title: title, icon: icon, phase: phase, description: description));

  Future<void> _signOut(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out'),
        content: const Text('Are you sure you want to sign out?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sign Out')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final auth = context.read<AuthProvider>();
    Navigator.of(context).popUntil((r) => r.isFirst);
    auth.logout();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Card(
              color: trustedCard(context),
              child: ListTile(
                leading: PhotoAvatar(
                  backgroundColor: kViolet.withValues(alpha: 0.3),
                  child: Text(initialsOf(user?.name ?? '')),
                ),
                title: Text(user?.name ?? ''),
                subtitle: Text(user?.email ?? ''),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(context, const EditProfileScreen()),
              ),
            ),

            SettingsGroup(title: 'ACCOUNT & PREFERENCES', children: [
              SettingsTile(
                icon: Icons.person_outline,
                title: 'Account Settings',
                subtitle: 'Personal information and account details',
                onTap: () => _open(context, const AccountSettingsScreen()),
              ),
              SettingsTile(
                icon: Icons.notifications_none,
                title: 'Notification Preferences',
                subtitle: 'SOS, journey and safety notifications',
                onTap: () => _open(context, const NotificationSettingsScreen()),
              ),
              SettingsTile(
                icon: Icons.location_searching,
                title: 'Location Permissions',
                subtitle: 'GPS and location-sharing controls',
                onTap: () => _open(context, const LocationPermissionsScreen()),
              ),
              SettingsTile(
                icon: Icons.shield_outlined,
                title: 'Privacy & Security',
                subtitle: 'Control your personal information',
                onTap: () => _soon(context, 'Privacy & Security', Icons.shield_outlined, 4,
                    'Privacy controls, login sessions and data management will appear here.'),
              ),
            ]),

            SettingsGroup(title: 'SAFETY SETTINGS', children: [
              SettingsTile(
                icon: Icons.people_outline,
                title: 'Trusted Contacts',
                subtitle: 'Who receives your SOS alerts',
                onTap: () => _open(context, const TrustedContactsScreen()),
              ),
              SettingsTile(
                icon: Icons.sos_outlined,
                title: 'Emergency SOS Settings',
                subtitle: 'Activation, countdown and test mode',
                onTap: () => _soon(context, 'Emergency SOS Settings', Icons.sos_outlined, 5,
                    'SOS activation, countdown, recipients and a safe test mode will appear here.'),
              ),
              SettingsTile(
                icon: Icons.route_outlined,
                title: 'Journey Tracking Settings',
                subtitle: 'Safety timer, check-ins and arrival alerts',
                onTap: () => _soon(context, 'Journey Tracking Settings', Icons.route_outlined, 6,
                    'Journey defaults, safety timer, check-in reminders and history options will appear here.'),
              ),
              SettingsTile(
                icon: Icons.fingerprint,
                title: 'App Lock & Authentication',
                subtitle: 'PIN, fingerprint and auto-lock',
                onTap: () => _soon(context, 'App Lock & Authentication', Icons.fingerprint, 6,
                    'PIN protection, biometric unlock and auto-lock timing will appear here.'),
              ),
            ]),

            SettingsGroup(title: 'HELP & INFORMATION', children: [
              SettingsTile(
                icon: Icons.privacy_tip_outlined,
                title: 'Privacy Policy',
                onTap: () => _open(context, const LegalScreen(title: 'Privacy Policy', icon: Icons.privacy_tip_outlined, sections: privacySections)),
              ),
              SettingsTile(
                icon: Icons.description_outlined,
                title: 'Terms & Conditions',
                onTap: () => _open(context, const LegalScreen(title: 'Terms & Conditions', icon: Icons.description_outlined, sections: termsSections)),
              ),
              SettingsTile(
                icon: Icons.delete_outline,
                title: 'Data Deletion Policy',
                onTap: () => _open(context, const DataDeletionScreen()),
              ),
              SettingsTile(
                icon: Icons.help_outline,
                title: 'Help & Support',
                onTap: () => _open(context, const HelpSupportScreen()),
              ),
              SettingsTile(
                icon: Icons.menu_book_outlined,
                title: 'User Guide',
                onTap: () => _open(context, const UserGuideScreen()),
              ),
              SettingsTile(
                icon: Icons.info_outline,
                title: 'About FamSafe',
                onTap: () => _open(context, const AboutScreen()),
              ),
              SettingsTile(
                icon: Icons.share_outlined,
                title: 'Share FamSafe',
                onTap: () => _open(context, const ShareScreen()),
              ),
            ]),

            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => _signOut(context),
              icon: const Icon(Icons.logout),
              label: const Text('Sign Out'),
            ),
            const SizedBox(height: 24),
          ]),
        ),
      ),
    );
  }
}