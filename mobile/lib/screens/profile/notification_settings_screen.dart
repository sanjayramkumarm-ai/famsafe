import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../trusted/trusted_widgets.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});
  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> {
  static const _s = FlutterSecureStorage();
  static const _items = <String, List<Object>>{
    'safety': ['Safety Alerts', Icons.notifications_none, true],
    'sos': ['SOS Notifications', Icons.verified_user_outlined, true],
    'family': ['Family Activity', Icons.people_outline, true],
    'journey': ['Journey Updates', Icons.star_border, false],
    'app': ['App Updates', Icons.info_outline, true],
    'vibrate': ['Vibrate', Icons.vibration, true],
  };
  final Map<String, bool> _v = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    for (final e in _items.entries) {
      String? raw;
      try {
        raw = await _s.read(key: 'pref_${e.key}');
      } catch (_) {}
      _v[e.key] = raw == null ? e.value[2] as bool : raw == '1';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _set(String k, bool val) async {
    setState(() => _v[k] = val);
    try {
      await _s.write(key: 'pref_$k', value: val ? '1' : '0');
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE0A100).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE0A100).withValues(alpha: 0.5)),
                    ),
                    child: const Text('These preferences are saved on this phone only. Push notifications are not set up on the '
                        'server yet, so these switches do not change what you receive. Alerts still appear in the Alerts tab.'),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    color: trustedCard(context),
                    child: Column(children: [
                      for (final e in _items.entries)
                        SwitchListTile(
                          secondary: Icon(e.value[1] as IconData),
                          title: Text(e.value[0] as String),
                          value: _v[e.key] ?? false,
                          onChanged: (x) => _set(e.key, x),
                        ),
                    ]),
                  ),
                ]),
              ),
            ),
    );
  }
}