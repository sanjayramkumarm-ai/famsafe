import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../trusted/trusted_contacts_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _sharing = false;
  bool _loadingSharing = true;

@override
  void initState() { super.initState(); _loadSharing(); }

Future<void> _loadSharing() async {
    try {
      final res = await ApiService.instance.get('/api/locations/sharing');
      setState(() => _sharing = res['share']?['sharingEnabled'] ?? false);
    } catch (_) {} finally { setState(() => _loadingSharing = false); }
  }

Future<void> _toggleSharing(bool value) async {
    final fam = await ApiService.instance.get('/api/families/mine');
    await ApiService.instance.patch('/api/locations/sharing',
        data: {'familyId': fam['family']?['_id'], 'sharingEnabled': value});
    setState(() => _sharing = value);
  }

Future<void> _checkIn(String status) async {
    final fam = await ApiService.instance.get('/api/families/mine');
    await ApiService.instance.post('/api/notifications/${fam['family']['_id']}/check-in',
        data: {'status': status});
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Status shared with family ✔')));
    }
  }

@override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user;
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          CircleAvatar(radius: 40, child: Text(user?.name.substring(0, 1).toUpperCase() ?? '?')),
          const SizedBox(height: 12),
          Text(user?.name ?? '', style: Theme.of(context).textTheme.titleLarge),
          Text(user?.email ?? '', style: const TextStyle(color: Colors.grey)),
          const SizedBox(height: 24),
          const Text('Quick check-in', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8, runSpacing: 8,
            children: [
              ActionChip(avatar: const Icon(Icons.check_circle, color: Colors.green),
                  label: const Text('I am safe'), onPressed: () => _checkIn('safe')),
              ActionChip(avatar: const Icon(Icons.flag, color: Colors.blue),
                  label: const Text('Reached'), onPressed: () => _checkIn('reached')),
              ActionChip(avatar: const Icon(Icons.directions_car, color: Colors.orange),
                  label: const Text('Travelling'), onPressed: () => _checkIn('travelling')),
              ActionChip(avatar: const Icon(Icons.help, color: Colors.red),
                  label: const Text('I need help'), onPressed: () => _checkIn('need_help')),
            ],
          ),
          const SizedBox(height: 24),
          Card(
            child: SwitchListTile(
              title: const Text('Share my live location'),
              subtitle: const Text('Only members you authorize can see it.'),
              value: _loadingSharing ? false : _sharing,
              onChanged: _loadingSharing ? null : _toggleSharing,
            ),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: () => Navigator.pushNamed(context, '/sos'),
            icon: const Icon(Icons.sos, color: Colors.red),
            label: const Text('Emergency SOS', style: TextStyle(color: Colors.red))),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TrustedContactsScreen())),
            icon: const Icon(Icons.contact_emergency_rounded),
            label: const Text('Trusted Contacts')),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => auth.logout(),
            icon: const Icon(Icons.logout),
            label: const Text('Sign out')),
        ],
      ),
    );
  }
}
