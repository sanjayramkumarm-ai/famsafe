import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../trusted/trusted_widgets.dart';

class _Pref {
  const _Pref(this.key, this.title, this.subtitle, this.icon, this.defaultValue);
  final String key, title, subtitle;
  final IconData icon;
  final bool defaultValue;
}

const _alerts = <_Pref>[
  _Pref('sos', 'SOS notifications', 'When you or a family member starts an SOS', Icons.warning_amber_rounded, true),
  _Pref('journey', 'Journey notifications', 'Journey start, check-ins and arrival', Icons.route_outlined, true),
  _Pref('safety', 'Safety alerts', 'Important safety messages', Icons.notifications_none, true),
  _Pref('family', 'Family activity', 'Members joining, leaving or sharing location', Icons.people_outline, true),
  _Pref('reminders', 'Emergency reminders', 'Reminders to review contacts and settings', Icons.alarm_outlined, true),
];

const _style = <_Pref>[
  _Pref('sound', 'Sound', 'Play a sound for notifications', Icons.volume_up_outlined, true),
  _Pref('vibrate', 'Vibration', 'Vibrate for notifications', Icons.vibration, true),
];

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});
  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> {
  static const _s = FlutterSecureStorage();
  final Map<String, bool> _v = {};
  bool _loading = true;

  List<_Pref> get _all => [..._alerts, ..._style];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    for (final p in _all) {
      String? raw;
      try {
        raw = await _s.read(key: 'pref_${p.key}');
      } catch (_) {}
      _v[p.key] = raw == null ? p.defaultValue : raw == '1';
    }
    if (mounted) setState(() => _loading = false);
  }

  void _snack(String m) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 2)));
  }

  Future<void> _write(String k, bool val) async {
    setState(() => _v[k] = val);
    try {
      await _s.write(key: 'pref_$k', value: val ? '1' : '0');
    } catch (_) {
      if (mounted) _snack('Could not save this setting on your phone.');
    }
  }

  Future<void> _set(_Pref p, bool val) async {
    if (p.key == 'sos' && !val) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Turn off SOS notifications?'),
          content: const Text('You may miss an alert if a family member or contact needs help. Keep this on unless you are sure.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep on')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Turn off')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    await _write(p.key, val);
  }

  Future<void> _reset() async {
    for (final p in _all) {
      await _write(p.key, p.defaultValue);
    }
    if (mounted) _snack('Preferences reset to defaults');
  }

  Widget _group(String title, List<_Pref> prefs) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
      ),
      Card(
        color: trustedCard(context),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (final p in prefs)
            SwitchListTile(
              secondary: Icon(p.icon),
              title: Text(p.title),
              subtitle: Text(p.subtitle),
              value: _v[p.key] ?? p.defaultValue,
              onChanged: (x) => _set(p, x),
            ),
        ]),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notification Preferences')),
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
                  _group('Alert types', _alerts),
                  _group('Sound and vibration', _style),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: _reset,
                    icon: const Icon(Icons.restore),
                    label: const Text('Reset to defaults'),
                  ),
                  const SizedBox(height: 24),
                ]),
              ),
            ),
    );
  }
}