import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../services/api_service.dart';
import '../../services/location_service.dart';

class FamilyLocation {
  final String userId, name;
  final double lat, lng;
  final DateTime recordedAt;
  final bool stale;
  FamilyLocation(this.userId, this.name, this.lat, this.lng, this.recordedAt, this.stale);
}

class MapDashboardScreen extends StatefulWidget {
  const MapDashboardScreen({super.key});
  @override
  State<MapDashboardScreen> createState() => _MapDashboardScreenState();
}

class _MapDashboardScreenState extends State<MapDashboardScreen> {
  final _controller = Completer<GoogleMapController>();
  final _locationService = LocationService();
  List<FamilyLocation> _family = [];
  bool _sharing = false;
  String? _familyId;
  bool _loading = true;

@override
  void initState() {
    super.initState();
    _bootstrap();
  }

Future<void> _bootstrap() async {
    await _locationService.requestPermission(context);
    await _loadFamily();
    await _startSharingIfNeeded();
  }

Future<void> _loadFamily() async {
    try {
      // A user belongs to one family for now; fetch first family
      final res = await ApiService.instance.get('/api/families/mine');
      _familyId = res['family']?['_id'] ?? res['familyId'];
    } catch (_) {}
    await _refreshLocations();
  }

Future<void> _refreshLocations() async {
    if (_familyId == null) { setState(() => _loading = false); return; }
    try {
      final res = await ApiService.instance.get('/api/locations/families/$_familyId/locations');
      final list = (res['locations'] as List).map((l) {
        final loc = l['location'] as Map<String, dynamic>?;
        return FamilyLocation(
          l['userId'], l['name'] ?? 'Member',
          loc?['latitude'] ?? 0, loc?['longitude'] ?? 0,
          DateTime.tryParse(loc?['recordedAt'] ?? '') ?? DateTime.now(),
          loc?['stale'] ?? true,
        );
      }).toList();
      setState(() { _family = list; _loading = false; });
    } on ApiException {
      setState(() => _loading = false);
    }
  }

Future<void> _startSharingIfNeeded() async {
    if (_familyId == null) return;
    try {
      final me = await _locationService.getCurrentLocation();
      await ApiService.instance.post('/api/locations', data: {
        'latitude': me.latitude, 'longitude': me.longitude, 'accuracy': me.accuracy,
      });
      setState(() => _sharing = true);
      // Post periodic updates while this screen is open (foreground sharing)
      _locationService.streamLocation().listen((pos) {
        ApiService.instance.post('/api/locations', data: {
          'latitude': pos.latitude, 'longitude': pos.longitude, 'accuracy': pos.accuracy,
        }).then((_) => _refreshLocations());
      });
    } catch (_) {}
  }

@override
  Widget build(BuildContext context) {
    final markers = <Marker>{
      for (final f in _family)
        Marker(
          markerId: MarkerId(f.userId),
          position: LatLng(f.lat, f.lng),
          infoWindow: InfoWindow(
            title: f.name,
            snippet: '${f.stale ? "Last seen" : "Live"} · '
                '${TimeOfDay.fromDateTime(f.recordedAt).format(context)}',
          ),
        ),
    };

return Scaffold(
      appBar: AppBar(
        title: const Text('FamSafe'),
        actions: [
          IconButton(onPressed: _refreshLocations, icon: const Icon(Icons.refresh)),
          Switch(value: _sharing, onChanged: (v) => _toggleSharing(v)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _familyId == null
              ? _noFamily(context)
              : _family.isEmpty
                  ? const Center(child: Text('No family members are sharing their location yet.'))
                  : GoogleMap(
                      initialCameraPosition: CameraPosition(
                        target: _family.isNotEmpty
                            ? LatLng(_family.first.lat, _family.first.lng)
                            : const LatLng(20.59, 78.96),
                        zoom: 12,
                      ),
                      onMapCreated: (c) => _controller.complete(c),
                      markers: markers,
                      myLocationEnabled: true,
                    ),
    );
  }

Future<void> _toggleSharing(bool value) async {
    try {
      await ApiService.instance.patch('/api/locations/sharing', data: {
        'familyId': _familyId, 'sharingEnabled': value,
      });
      setState(() => _sharing = value);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

Widget _noFamily(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.family_restroom, size: 64),
          const SizedBox(height: 16),
          const Text('Create or join a family to start sharing locations.',
              textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(onPressed: () => Navigator.pushNamed(context, '/family/create'),
              child: const Text('Create Family')),
          TextButton(onPressed: () => Navigator.pushNamed(context, '/family/join'),
              child: const Text('Join with invite code')),
        ],
      ),
    ),
  );
}
