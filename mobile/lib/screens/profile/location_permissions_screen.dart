import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../services/tracking_service.dart';
import '../family/family_api.dart';
import '../trusted/trusted_widgets.dart';
import 'contact_actions.dart';
import 'settings_widgets.dart';

class LocationPermissionsScreen extends StatefulWidget {
  const LocationPermissionsScreen({super.key});
  @override
  State<LocationPermissionsScreen> createState() => _LocationPermissionsScreenState();
}

class _LocationPermissionsScreenState extends State<LocationPermissionsScreen> with WidgetsBindingObserver {
  bool _serviceOn = true;
  LocationPermission? _perm;
  bool _battOk = false;

  bool _familyLoaded = false;
  bool _busy = false;
  String? _familyId, _familyName, _familyError;
  bool _consent = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
    _loadFamily();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    try {
      final s = await Geolocator.isLocationServiceEnabled();
      final p = await Geolocator.checkPermission();
      bool b = false;
      try { b = await Permission.ignoreBatteryOptimizations.isGranted; } catch (_) {}
      if (mounted) setState(() { _serviceOn = s; _perm = p; _battOk = b; });
    } catch (_) {}
  }

  Future<void> _loadFamily() async {
    try {
      final d = await FamilyApi.mine();
      if (!mounted) return;
      final f = d['family'];
      final members = d['members'] is List ? (d['members'] as List).whereType<Map>().toList() : <Map>[];
      final me = members.where((m) => m['isMe'] == true).toList();
      setState(() {
        _familyId = f is Map ? '${f['id']}' : null;
        _familyName = f is Map ? '${f['name']}' : null;
        _consent = me.isNotEmpty && me.first['shareLocation'] == true;
        _familyLoaded = true;
        _familyError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _familyLoaded = true;
        _familyError = FamilyApi.errorText(e);
      });
    }
  }

  bool get _granted => _perm == LocationPermission.always || _perm == LocationPermission.whileInUse;

  String get _status {
    if (_perm == null) return 'Checking...';
    if (!_serviceOn) return 'Location is turned off on this phone.';
    if (_granted) return 'Location access is allowed.';
    if (_perm == LocationPermission.deniedForever) return 'Location access is blocked. Open app settings to allow it.';
    return 'Location access has not been allowed yet.';
  }

  String get _background {
    if (_perm == LocationPermission.always) return 'Allowed all the time';
    if (_perm == LocationPermission.whileInUse) return 'Only while the app is open';
    if (_perm == null) return 'Checking...';
    return 'Not allowed';
  }

  Future<void> _act() async {
    try {
      if (!_serviceOn) {
        await Geolocator.openLocationSettings();
      } else if (_perm == LocationPermission.deniedForever) {
        await Geolocator.openAppSettings();
      } else {
        await Geolocator.requestPermission();
      }
    } catch (_) {}
    await _check();
  }

  Future<void> _fixBattery() async {
    try { await Permission.ignoreBatteryOptimizations.request(); } catch (_) {}
    await _check();
  }

  Future<void> _fixAlways() async {
    try {
      final r = await Permission.locationAlways.request();
      if (!r.isGranted) await Geolocator.openAppSettings();
    } catch (_) {}
    await _check();
  }

  Future<void> _openAppSettings() async {
    try {
      await Geolocator.openAppSettings();
    } catch (_) {
      if (mounted) showSnack(context, 'Could not open app settings.');
    }
  }

  Future<void> _toggle(bool v) async {
    if (_busy || _familyId == null) return;
    setState(() => _busy = true);
    try {
      if (v && (!_serviceOn || !_granted)) {
        await _act();
        if (!_serviceOn || !_granted) {
          if (mounted) showSnack(context, 'Allow location access first, then turn sharing on.');
          return;
        }
      }
      await FamilyApi.setConsent(_familyId!, v);
      if (!mounted) return;
      setState(() => _consent = v);
      showSnack(context, v ? 'Location sharing is on' : 'Location sharing is off');
    } catch (e) {
      if (mounted) showSnack(context, FamilyApi.errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _sharingNow {
    if (_familyId == null) return 'Not in a family';
    if (!_consent) return 'Not sharing';
    if (!_serviceOn || !_granted) return 'Allowed, but location access is off';
    return 'Sharing with $_familyName';
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final ready = _granted && _serviceOn;
    final label = !_serviceOn
        ? 'Turn on location'
        : (_perm == LocationPermission.deniedForever ? 'Open app settings' : 'Allow Location Access');
    return Scaffold(
      appBar: AppBar(title: const Text('Location Permissions')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            const SizedBox(height: 12),
            Icon(ready ? Icons.location_on : Icons.location_off, size: 72),
            const SizedBox(height: 12),
            Text('Location Access', textAlign: TextAlign.center, style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(_status, textAlign: TextAlign.center, style: tt.bodyMedium),
            const SizedBox(height: 16),
            FilledButton(onPressed: ready ? null : _act, child: Text(ready ? 'Location access is on' : label)),

            SettingsGroup(title: 'Status', children: [
              SettingsTile(icon: Icons.gps_fixed, title: 'GPS', subtitle: _serviceOn ? 'On' : 'Off'),
              SettingsTile(
                icon: Icons.verified_user_outlined,
                title: 'Permission',
                subtitle: _perm == null ? 'Checking...' : (_granted ? 'Allowed' : (_perm == LocationPermission.deniedForever ? 'Blocked' : 'Not allowed')),
              ),
              SettingsTile(
                icon: Icons.autorenew,
                title: 'Background location',
                subtitle: _background,
                onTap: _openAppSettings,
              ),
              SettingsTile(icon: Icons.share_location_outlined, title: 'Currently sharing', subtitle: _sharingNow),
              SettingsTile(
                icon: Icons.my_location,
                title: 'Allow all the time',
                subtitle: _perm == LocationPermission.always ? 'On' : 'Off. Tap to allow so sharing continues in the background',
                onTap: _perm == LocationPermission.always ? null : _fixAlways,
              ),
              SettingsTile(
                icon: Icons.battery_charging_full,
                title: 'Battery: no restrictions',
                subtitle: _battOk ? 'On' : 'Off. Tap to allow so Android does not stop sharing',
                onTap: _battOk ? null : _fixBattery,
              ),
              ValueListenableBuilder<DateTime?>(
                valueListenable: TrackingService.instance.lastUpload,
                builder: (context, t, _) => SettingsTile(
                  icon: Icons.cloud_upload_outlined,
                  title: 'Last location sent to server',
                  subtitle: t == null ? 'Nothing sent since the app opened' : TimeOfDay.fromDateTime(t).format(context),
                ),
              ),
            ]),

            Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
              child: Text('Location sharing', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            ),
            Card(
              color: trustedCard(context),
              child: !_familyLoaded
                  ? const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()))
                  : _familyError != null
                      ? ListTile(
                          leading: Icon(Icons.cloud_off_rounded, color: cs.error),
                          title: Text(_familyError!),
                          trailing: TextButton(onPressed: _loadFamily, child: const Text('Retry')),
                        )
                      : _familyId == null
                          ? const ListTile(
                              leading: Icon(Icons.family_restroom_outlined),
                              title: Text('You are not in a family yet'),
                              subtitle: Text('Create or join a family in the Family tab to share your location.'),
                            )
                          : SwitchListTile(
                              secondary: const Icon(Icons.location_on_outlined),
                              title: Text('Share my location with $_familyName'),
                              subtitle: const Text('Only you can change this. Turn it off at any time.'),
                              value: _consent,
                              onChanged: _busy ? null : _toggle,
                            ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
              child: Text('Why FamSafe needs location', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            ),
            const InfoRow(Icons.my_location, 'Precise location', 'Used to show where you are and to include it in SOS alerts.'),
            const InfoRow(Icons.group_outlined, 'Shared only by choice', 'Your location is shared only when you turn sharing on, start a journey or send an SOS.'),
            const InfoRow(Icons.battery_5_bar, 'Battery', 'While sharing is on, a notification stays visible and GPS runs in the background. Turn sharing off to stop it.'),
            const InfoRow(Icons.phone_android, 'Xiaomi, Redmi, Oppo, Vivo, Samsung', 'Open phone Settings > Apps > FamSafe. Turn on Autostart, set Battery saver to No restrictions, and lock FamSafe in the recent apps list. Without this the phone can stop sharing even though the notification was showing.'),
            const SizedBox(height: 24),
          ]),
        ),
      ),
    );
  }
}