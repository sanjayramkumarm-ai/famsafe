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
  String? _busy; // check-in being sent
  String? _sent; // check-in just sent (shows a tick)

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating));
  }

  Future<void> _info(String title, String body) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
      ),
    );
  }

  Future<String?> _familyId() async {
    final fam = await ApiService.instance.get('/api/families/mine');
    final f = fam['family'];
    return f is Map ? (f['id'] ?? f['_id'])?.toString() : null;
  }

  Future<void> _checkIn(String status, String label) async {
    if (_busy != null) return;
    if (status == 'need_help') {
      final r = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Tell your family you need help?'),
          content: const Text('This sends a message to your family. In a real emergency, use SOS so your trusted contacts are alerted too.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(ctx, 'sos'), child: const Text('Open SOS')),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'send'), child: const Text('Send')),
          ],
        ),
      );
      if (!mounted) return;
      if (r == 'sos') {
        Navigator.pushNamed(context, '/sos');
        return;
      }
      if (r != 'send') return;
    }
    setState(() {
      _busy = status;
      _sent = null;
    });
    try {
      final fid = await _familyId();
      if (fid == null) {
        await _info('Join or create a family first', 'Check-ins are shared with your family. Open the Family tab to create or join one.');
        return;
      }
      final r = await ApiService.instance.post('/api/notifications/$fid/check-in', data: {'status': status});
      final n = (r['notified'] as num?)?.toInt() ?? 0;
      if (!mounted) return;
      setState(() => _sent = status);
      _snack(n > 0
          ? '"$label" sent to $n family member${n == 1 ? '' : 's'}.'
          : 'Saved. You are the only member of your family so far.');
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted && _sent == status) setState(() => _sent = null);
      });
    } catch (e) {
      await _info('Could not send your status', e is ApiException ? e.message : 'Please check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  void _open(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  Widget _chk(IconData icon, Color color, String label, String status) {
    final busy = _busy == status;
    final sent = _sent == status;
    return Expanded(
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
        onPressed: _busy != null ? null : () => _checkIn(status, label),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (busy)
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
          else
            Icon(sent ? Icons.check_circle : icon, color: sent ? Colors.green : color, size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(sent ? 'Sent' : label, overflow: TextOverflow.ellipsis)),
        ]),
      ),
    );
  }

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
                      const SizedBox(height: 4),
                      Text('Tap to tell your family how you are. They see it in their Alerts tab.', style: tt.bodySmall),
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