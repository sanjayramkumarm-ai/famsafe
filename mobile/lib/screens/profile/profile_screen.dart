import '../../widgets/app_logo_mark.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../trusted/trusted_contacts_screen.dart';
import '../trusted/trusted_widgets.dart';
import 'about_screen.dart';
import 'location_permissions_screen.dart';
import 'notification_settings_screen.dart';
import 'settings_screen.dart';
import 'settings_widgets.dart';
import 'profile_photo.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _sharing = false;
  bool _loadingSharing = true;

  @override
  void initState() {
    super.initState();
    _loadSharing();
  }

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating));
  }

  Future<String?> _familyId() async {
    final fam = await ApiService.instance.get('/api/families/mine');
    final f = fam['family'];
    return f is Map ? (f['id'] ?? f['_id'])?.toString() : null;
  }

  Future<void> _loadSharing() async {
    try {
      final res = await ApiService.instance.get('/api/locations/sharing');
      if (mounted) setState(() => _sharing = res['share']?['sharingEnabled'] == true);
    } catch (_) {}
    if (mounted) setState(() => _loadingSharing = false);
  }

  Future<void> _toggleSharing(bool value) async {
    try {
      final fid = await _familyId();
      if (fid == null) {
        _snack('Join or create a family first.');
        return;
      }
      await ApiService.instance.patch('/api/locations/sharing', data: {'familyId': fid, 'sharingEnabled': value});
      if (mounted) setState(() => _sharing = value);
    } catch (e) {
      _snack(e is ApiException ? e.message : 'Could not update sharing.');
    }
  }

  Future<void> _checkIn(String status) async {
    try {
      final fid = await _familyId();
      if (fid == null) {
        _snack('Join or create a family first.');
        return;
      }
      await ApiService.instance.post('/api/notifications/$fid/check-in', data: {'status': status});
      _snack('Status shared with your family.');
    } catch (e) {
      _snack(e is ApiException ? e.message : 'Could not share your status.');
    }
  }

  void _open(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  Widget _chk(IconData icon, Color color, String label, String status) => Expanded(
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
          onPressed: () => _checkIn(status),
          icon: Icon(icon, color: color, size: 20),
          label: Text(label),
        ),
      );

  Widget _navRow(IconData icon, Color? color, String label, VoidCallback onTap) => OutlinedButton(
        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16)),
        onPressed: onTap,
        child: Row(children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: TextStyle(color: color, fontSize: 16))),
          const Icon(Icons.chevron_right),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final tt = Theme.of(context).textTheme;
    final name = user?.name ?? '';
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Row(children: [
                  const AppLogoMark(height: 36),
                  const SizedBox(width: 8),
                  Text('FamSafe', style: tt.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                ]),
                const SizedBox(height: 20),
                Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Profile', style: tt.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
                      Text('Manage your account and preferences', style: tt.bodySmall),
                    ]),
                  ),
                  PhotoAvatar(
                    radius: 40,
                    backgroundColor: kViolet.withValues(alpha: 0.3),
                    child: Text(initialsOf(name), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
                  ),
                ]),
                const SizedBox(height: 12),
                Center(child: Text(name, style: tt.titleLarge?.copyWith(fontWeight: FontWeight.bold))),
                Center(child: Text(user?.email ?? '', style: tt.bodyMedium?.copyWith(color: Colors.grey))),
                const SizedBox(height: 16),
                Card(
                  color: trustedCard(context),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        const Icon(Icons.bolt),
                        const SizedBox(width: 8),
                        Text('Quick Check-in', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                      ]),
                      const SizedBox(height: 12),
                      Row(children: [
                        _chk(Icons.verified_user, Colors.green, 'I am safe', 'safe'),
                        const SizedBox(width: 10),
                        _chk(Icons.flag, Colors.blue, 'Reached', 'reached'),
                      ]),
                      const SizedBox(height: 10),
                      Row(children: [
                        _chk(Icons.directions_car, Colors.orange, 'Travelling', 'travelling'),
                        const SizedBox(width: 10),
                        _chk(Icons.error, Colors.red, 'I need help', 'need_help'),
                      ]),
                    ]),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  color: trustedCard(context),
                  child: SwitchListTile(
                    secondary: const Icon(Icons.location_on_outlined),
                    title: const Text('Share my live location'),
                    subtitle: const Text('Only members you authorize can see it.'),
                    value: _loadingSharing ? false : _sharing,
                    onChanged: _loadingSharing ? null : _toggleSharing,
                  ),
                ),
                const SizedBox(height: 12),
                _navRow(Icons.sos, Colors.red, 'Emergency SOS', () => Navigator.pushNamed(context, '/sos')),
                const SizedBox(height: 10),
                _navRow(Icons.contact_emergency_rounded, null, 'Trusted Contacts', () => _open(const TrustedContactsScreen())),
                SettingsGroup(title: 'Settings', children: [
                  SettingsTile(icon: Icons.person_outline, title: 'Account Settings', onTap: () => _open(const SettingsScreen())),
                  SettingsTile(icon: Icons.location_searching, title: 'Location Permissions', onTap: () => _open(const LocationPermissionsScreen())),
                  SettingsTile(icon: Icons.notifications_none, title: 'Notifications', onTap: () => _open(const NotificationSettingsScreen())),
                  SettingsTile(icon: Icons.info_outline, title: 'About FamSafe', onTap: () => _open(const AboutScreen())),
                ]),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () => context.read<AuthProvider>().logout(),
                  icon: const Icon(Icons.logout),
                  label: const Text('Sign out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}