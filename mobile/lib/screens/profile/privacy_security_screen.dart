import 'package:flutter/material.dart';
import '../trusted/trusted_widgets.dart';
import 'account_api.dart';
import 'change_password_screen.dart';
import 'app_lock_screen.dart';
import 'contact_actions.dart';
import 'data_deletion_screen.dart';
import 'help_support_screen.dart';
import 'legal_content.dart';
import 'legal_screen.dart';
import 'location_permissions_screen.dart';
import 'security_api.dart';
import 'settings_widgets.dart';

class PrivacySecurityScreen extends StatefulWidget {
  const PrivacySecurityScreen({super.key});
  @override
  State<PrivacySecurityScreen> createState() => _PrivacySecurityScreenState();
}

class _PrivacySecurityScreenState extends State<PrivacySecurityScreen> {
  bool _busy = false;

  void _open(Widget p) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => p));

  Future<void> _review() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final p = await AccountApi.profile();
      if (!mounted) return;
      final phone = '${p['phoneNumber'] ?? ''}'.trim();
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Data we hold about you'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Name: ${p['name'] ?? ''}'),
              const SizedBox(height: 4),
              Text('Email: ${p['email'] ?? ''}'),
              const SizedBox(height: 4),
              Text('Phone: ${phone.isEmpty ? 'Not added' : phone}'),
              const SizedBox(height: 12),
              const Text('FamSafe also stores your family memberships, trusted contacts, journeys, SOS alerts '
                  'and the location you share. See the Privacy Policy for details, or request deletion from the Data Deletion page.'),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
        ),
      );
    } catch (e) {
      if (mounted) showSnack(context, AccountApi.err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOutOthers() async {
    if (_busy) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out other devices?'),
        content: const Text('Other phones or browsers signed in to your account will be signed out. '
            'This phone stays signed in. An old session may keep working for a few minutes before it stops.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sign out others')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await SecurityApi.signOutOtherDevices();
      if (mounted) showSnack(context, 'Other devices will be signed out');
    } catch (e) {
      if (mounted) showSnack(context, AccountApi.err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy & Security')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            if (_busy) const Padding(padding: EdgeInsets.only(bottom: 8), child: LinearProgressIndicator()),
            SettingsGroup(title: 'Your data', children: [
              SettingsTile(icon: Icons.visibility_outlined, title: 'Review my data', subtitle: 'See what your profile contains', onTap: _review),
              SettingsTile(icon: Icons.location_searching, title: 'Location permissions', subtitle: 'Permission and sharing controls', onTap: () => _open(const LocationPermissionsScreen())),
              SettingsTile(
                icon: Icons.privacy_tip_outlined,
                title: 'Privacy Policy',
                onTap: () => _open(const LegalScreen(title: 'Privacy Policy', icon: Icons.privacy_tip_outlined, sections: privacySections)),
              ),
              SettingsTile(icon: Icons.delete_outline, title: 'Data deletion', subtitle: 'Request account deletion', onTap: () => _open(const DataDeletionScreen())),
            ]),
            SettingsGroup(title: 'Sign-in & security', children: [
              SettingsTile(icon: Icons.lock_outline, title: 'Change password', onTap: () => _open(const ChangePasswordScreen())),
              SettingsTile(
                icon: Icons.fingerprint,
                title: 'App lock & biometrics',
                subtitle: 'PIN, fingerprint and auto-lock',
                onTap: () => _open(const AppLockScreen()),
              ),
              SettingsTile(
                icon: Icons.devices_other_outlined,
                title: 'Sign out other devices',
                subtitle: 'Keep this phone signed in, end other sessions',
                onTap: _busy ? null : _signOutOthers,
              ),
              SettingsTile(
                icon: Icons.help_outline,
                title: 'Account recovery',
                subtitle: 'Password reset by email is not available yet. Contact support if you are locked out.',
                onTap: () => _open(const HelpSupportScreen()),
              ),
            ]),
            const Padding(padding: EdgeInsets.fromLTRB(4, 16, 4, 8), child: Text('Security information', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
            const InfoRow(Icons.password_outlined, 'Passwords', 'Your password is stored as a one-way hash. FamSafe cannot read it.'),
            const InfoRow(Icons.key_outlined, 'Sign-in tokens', 'Kept in your phone\'s secure storage and cleared when you sign out.'),
            const InfoRow(Icons.group_outlined, 'Location', 'Shared only with the family members and contacts you choose.'),
            const SizedBox(height: 24),
          ]),
        ),
      ),
    );
  }
}