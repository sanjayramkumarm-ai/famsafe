import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../trusted/trusted_contacts_screen.dart';
import '../trusted/trusted_widgets.dart';
import 'about_screen.dart';
import 'change_password_screen.dart';
import 'edit_profile_screen.dart';
import 'location_permissions_screen.dart';
import 'notification_settings_screen.dart';
import 'settings_widgets.dart';
import 'profile_photo.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _open(BuildContext c, Widget p) => Navigator.of(c).push(MaterialPageRoute(builder: (_) => p));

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
            SettingsGroup(title: 'Account', children: [
              SettingsTile(icon: Icons.person_outline, title: 'Edit Profile', onTap: () => _open(context, const EditProfileScreen())),
              SettingsTile(icon: Icons.lock_outline, title: 'Change Password', onTap: () => _open(context, const ChangePasswordScreen())),
            ]),
            SettingsGroup(title: 'Location & Safety', children: [
              SettingsTile(icon: Icons.location_searching, title: 'Location Permissions', onTap: () => _open(context, const LocationPermissionsScreen())),
              SettingsTile(icon: Icons.notifications_none, title: 'Notification Settings', onTap: () => _open(context, const NotificationSettingsScreen())),
              SettingsTile(icon: Icons.people_outline, title: 'Trusted Contacts', onTap: () => _open(context, const TrustedContactsScreen())),
            ]),
            SettingsGroup(title: 'App Information', children: [
              SettingsTile(icon: Icons.info_outline, title: 'About FamSafe', onTap: () => _open(context, const AboutScreen())),
            ]),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).popUntil((r) => r.isFirst);
                context.read<AuthProvider>().logout();
              },
              icon: const Icon(Icons.logout),
              label: const Text('Sign out'),
            ),
          ]),
        ),
      ),
    );
  }
}