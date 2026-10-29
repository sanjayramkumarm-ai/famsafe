import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../services/api_service.dart';
import '../../services/location_service.dart';
import '../family/create_family_screen.dart';
import '../family/join_family_screen.dart';

class FamilyLocation {
  final String userId, name;
  final double lat, lng;
  final DateTime recordedAt;
  final bool stale;
  FamilyLocation(this.userId, this.name, this.lat, this.lng, this.recordedAt, this.stale);
  LatLng get point => LatLng(lat, lng);
}

class MapDashboardScreen extends StatefulWidget {
  const MapDashboardScreen({super.key});
  @override
  State<MapDashboardScreen> createState() => _MapDashboardScreenState();
}

class _MapDashboardScreenState extends State<MapDashboardScreen> {
  final _map = MapController();
  final _locationService = LocationService();
  StreamSubscription? _posSub;
  List<FamilyLocation> _family = [];
  bool _sharing = false;
  String? _familyId;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadFamily());
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _locationService.stop();
    _map.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _loadFamily() async {
    try {
      final res = await ApiService.instance.get('/api/families/mine');
      _familyId = (res['family']?['_id'] ?? res['familyId'])?.toString();
    } catch (_) {
      _familyId = null;
    }
    await _refreshLocations();
  }

  Future<void> _refreshLocations() async {
    if (_familyId == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final res = await ApiService.instance
          .get('/api/locations/families/$_familyId/locations');
      final list = <FamilyLocation>[];
      for (final l in (res['locations'] as List)) {
        final loc = l['location'];
        if (loc is! Map) continue;
        final lat = (loc['latitude'] as num?)?.toDouble();
        final lng = (loc['longitude'] as num?)?.toDouble();
        if (lat == null || lng == null) continue;
        final recorded = DateTime.tryParse(loc['recordedAt']?.toString() ?? '');
        list.add(FamilyLocation(
          l['userId'].toString(),
          (l['name'] ?? 'Member').toString(),
          lat,
          lng,
          recorded?.toLocal() ?? DateTime.now(),
          recorded == null || loc['stale'] != false,
        ));
      }
      if (mounted) setState(() { _family = list; _loading = false; });
    } on ApiException {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendLocation(double lat, double lng, double accuracy) async {
    try {
      await ApiService.instance.post('/api/locations', data: {
        'latitude': lat, 'longitude': lng, 'accuracy': accuracy,
      });
    } catch (_) {}
  }

  Future<void> _startStreaming() async {
    final me = await _locationService.getCurrentLocation();
    await _sendLocation(me.latitude, me.longitude, me.accuracy);
    await _posSub?.cancel();
    _posSub = _locationService.streamLocation().listen((pos) async {
      await _sendLocation(pos.latitude, pos.longitude, pos.accuracy);
      _refreshLocations();
    });
  }

  Future<void> _stopStreaming() async {
    await _posSub?.cancel();
    _posSub = null;
    _locationService.stop();
  }

  Future<void> _toggleSharing(bool value) async {
    if (_familyId == null) return;
    if (value) {
      final ok = await _locationService.requestPermission(context);
      if (!ok) {
        _snack('Location permission is needed to share your location.');
        return;
      }
    }
    try {
      await ApiService.instance.patch('/api/locations/sharing', data: {
        'familyId': _familyId, 'sharingEnabled': value,
      });
      if (value) {
        await _startStreaming();
      } else {
        await _stopStreaming();
      }
      if (mounted) setState(() => _sharing = value);
      _refreshLocations();
    } on ApiException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Could not get your location. Check that location is turned on.');
    }
  }

  void _fitAll() {
    if (_family.isEmpty) return;
    if (_family.length == 1) {
      _map.move(_family.first.point, 15);
      return;
    }
    _map.fitCamera(CameraFit.bounds(
      bounds: LatLngBounds.fromPoints(_family.map((f) => f.point).toList()),
      padding: const EdgeInsets.all(64),
    ));
  }

  void _zoomBy(double delta) {
    final cam = _map.camera;
    _map.move(cam.center, (cam.zoom + delta).clamp(2.0, 19.0));
  }

  void _showMember(FamilyLocation f) {
    _map.move(f.point, 16);
    final time = TimeOfDay.fromDateTime(f.recordedAt).format(context);
    showModalBottomSheet(
      context: context,
      builder: (c) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(f.name, style: Theme.of(c).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(f.stale
                ? 'Last seen at $time. This is not a live location.'
                : 'Live. Updated at $time.'),
          ],
        ),
      ),
    );
  }

  Widget _marker(FamilyLocation f) {
    final scheme = Theme.of(context).colorScheme;
    final initial = f.name.isEmpty ? '?' : f.name.substring(0, 1).toUpperCase();
    return GestureDetector(
      onTap: () => _showMember(f),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: f.stale ? Colors.grey : scheme.secondary,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black38)],
        ),
        alignment: Alignment.center,
        child: Text(initial,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('FamSafe'),
        actions: [
          IconButton(onPressed: _refreshLocations, icon: const Icon(Icons.refresh)),
          Tooltip(
            message: _sharing ? 'Sharing your location' : 'Not sharing',
            child: Switch(value: _sharing, onChanged: _toggleSharing),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _familyId == null
              ? _noFamily(context)
              : Stack(
                  children: [
                    FlutterMap(
                      mapController: _map,
                      options: MapOptions(
                        initialCenter: _family.isNotEmpty
                            ? _family.first.point
                            : const LatLng(20.59, 78.96),
                        initialZoom: _family.isNotEmpty ? 14 : 4,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.famsafe.famsafe',
                        ),
                        MarkerLayer(
                          markers: [
                            for (final f in _family)
                              Marker(
                                point: f.point,
                                width: 48,
                                height: 48,
                                child: _marker(f),
                              ),
                          ],
                        ),
                        const SimpleAttributionWidget(
                          source: Text('OpenStreetMap contributors'),
                        ),
                      ],
                    ),
                    if (_family.isEmpty)
                      const Positioned(
                        left: 16, right: 16, top: 16,
                        child: Card(
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                              'No family members are sharing their location yet. '
                              'Use the switch above to share yours.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      right: 12, bottom: 24,
                      child: Column(
                        children: [
                          FloatingActionButton.small(
                            heroTag: 'fit',
                            tooltip: 'Show everyone',
                            onPressed: _fitAll,
                            child: const Icon(Icons.zoom_out_map),
                          ),
                          const SizedBox(height: 8),
                          FloatingActionButton.small(
                            heroTag: 'zin',
                            tooltip: 'Zoom in',
                            onPressed: () => _zoomBy(1),
                            child: const Icon(Icons.add),
                          ),
                          const SizedBox(height: 8),
                          FloatingActionButton.small(
                            heroTag: 'zout',
                            tooltip: 'Zoom out',
                            onPressed: () => _zoomBy(-1),
                            child: const Icon(Icons.remove),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
    );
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
              FilledButton(
                onPressed: () async {
                  await Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const CreateFamilyScreen()));
                  _loadFamily();
                },
                child: const Text('Create Family'),
              ),
              TextButton(
                onPressed: () async {
                  await Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const JoinFamilyScreen()));
                  _loadFamily();
                },
                child: const Text('Join with invite code'),
              ),
            ],
          ),
        ),
      );
}