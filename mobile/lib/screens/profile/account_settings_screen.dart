import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../trusted/trusted_widgets.dart';
import 'account_api.dart';
import 'change_password_screen.dart';
import 'edit_profile_screen.dart';
import 'profile_photo.dart';
import 'settings_widgets.dart';

class AccountSettingsScreen extends StatefulWidget {
  const AccountSettingsScreen({super.key});
  @override
  State<AccountSettingsScreen> createState() => _AccountSettingsScreenState();
}

class _AccountSettingsScreenState extends State<AccountSettingsScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _profile = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final p = await AccountApi.profile();
      if (!mounted) return;
      setState(() {
        _profile = p;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = AccountApi.err(e);
      });
    }
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final user = context.watch<AuthProvider>().user;
    final name = '${_profile['name'] ?? user?.name ?? ''}';
    final email = '${_profile['email'] ?? user?.email ?? ''}';
    final phone = '${_profile['phoneNumber'] ?? ''}'.trim();

    return Scaffold(
      appBar: AppBar(title: const Text('Account Settings')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_error != null)
                        Card(
                          color: trustedCard(context),
                          child: ListTile(
                            leading: Icon(Icons.cloud_off_rounded, color: cs.error),
                            title: Text(_error!),
                            trailing: TextButton(onPressed: _load, child: const Text('Retry')),
                          ),
                        ),
                      Card(
                        color: trustedCard(context),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(children: [
                            PhotoAvatar(
                              backgroundColor: kViolet.withValues(alpha: 0.3),
                              child: Text(initialsOf(name)),
                            ),
                            const SizedBox(height: 12),
                            Text(name, style: tt.titleLarge?.copyWith(fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                            const SizedBox(height: 4),
                            Text(email, style: tt.bodyMedium, textAlign: TextAlign.center),
                          ]),
                        ),
                      ),
                      SettingsGroup(title: 'Personal information', children: [
                        SettingsTile(icon: Icons.person_outline, title: 'Full name', subtitle: name.isEmpty ? 'Not set' : name),
                        SettingsTile(icon: Icons.phone_outlined, title: 'Phone number', subtitle: phone.isEmpty ? 'Not added' : phone),
                        SettingsTile(icon: Icons.mail_outline, title: 'Email address', subtitle: email.isEmpty ? 'Not set' : email),
                      ]),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                        child: Text('Your email is your sign-in ID and cannot be changed in the app yet.', style: tt.bodySmall),
                      ),
                      SettingsGroup(title: 'Manage', children: [
                        SettingsTile(
                          icon: Icons.edit_outlined,
                          title: 'Edit profile',
                          subtitle: 'Change your name, phone number or photo',
                          onTap: () => _open(const EditProfileScreen()),
                        ),
                        SettingsTile(
                          icon: Icons.lock_outline,
                          title: 'Change password',
                          subtitle: 'Choose a new password',
                          onTap: () => _open(const ChangePasswordScreen()),
                        ),
                      ]),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}