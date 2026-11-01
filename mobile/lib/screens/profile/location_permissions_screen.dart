import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'settings_widgets.dart';

class LocationPermissionsScreen extends StatefulWidget {
  const LocationPermissionsScreen({super.key});
  @override
  State<LocationPermissionsScreen> createState() => _LocationPermissionsScreenState();
}

class _LocationPermissionsScreenState extends State<LocationPermissionsScreen> with WidgetsBindingObserver {
  bool _serviceOn = true;
  LocationPermission? _perm;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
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
      if (mounted) setState(() { _serviceOn = s; _perm = p; });
    } catch (_) {}
  }

  bool get _granted => _perm == LocationPermission.always || _perm == LocationPermission.whileInUse;

  String get _status {
    if (_perm == null) return 'Checking...';
    if (!_serviceOn) return 'Location is turned off on this phone.';
    if (_granted) return 'Location access is allowed.';
    if (_perm == LocationPermission.deniedForever) return 'Location access is blocked. Open app settings to allow it.';
    return 'Location access has not been allowed yet.';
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

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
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
            Icon(_granted ? Icons.location_on : Icons.location_off, size: 72),
            const SizedBox(height: 12),
            Text('Location Access', textAlign: TextAlign.center, style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(_status, textAlign: TextAlign.center, style: tt.bodyMedium),
            const SizedBox(height: 20),
            const InfoRow(Icons.my_location, 'Precise location', 'Used to show where you are and to include it in SOS alerts.'),
            const InfoRow(Icons.group_outlined, 'Shared only by choice', 'Your location is shared only when you turn sharing on or send an SOS.'),
            const InfoRow(Icons.battery_5_bar, 'Battery', 'Live tracking runs only during an active journey or SOS.'),
            const SizedBox(height: 16),
            FilledButton(onPressed: _granted && _serviceOn ? null : _act, child: Text(_granted && _serviceOn ? 'Location access is on' : label)),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Back')),
          ]),
        ),
      ),
    );
  }
}