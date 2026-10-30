import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../../services/api_service.dart';
import '../../services/location_service.dart';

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
  LatLng? _me;
  bool _sharing = false;
  String? _familyId;

  // Built once, so rebuilds never touch the map's camera or gestures.
  late final MapOptions _options = MapOptions(
    initialCenter: const LatLng(20.59, 78.96),
    initialZoom: 4,
    minZoom: 2,
    maxZoom: 19,
    interactionOptions: const InteractionOptions(
      flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
    ),
    onMapReady: _onMapReady,
  );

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

  // Opens directly on the user's own location.
  void _onMapReady() {
    _locateMe(silent: true);
  }

  Future<bool> _locateMe({bool silent = false}) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (!silent) _snack('Turn on location services.');
        return false;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        if (!silent) _snack('Location permission is needed to show where you are.');
        return false;
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      if (!mounted) return false;
      final pt = LatLng(p.latitude, p.longitude);
      setState(() => _me = pt);
      _map.move(pt, 16);
      return true;
    } catch (_) {
      if (!silent) _snack('Could not get your location.');
      return false;
    }
  }

  Future<void> _loadFamily() async {
    try {
      final res = await ApiService.instance.get('/api/families/mine');
      _familyId = (res['family']?['_id'] ?? res['familyId'])?.toString();
    } catch (_) {
      _familyId = null;
    }
    if (mounted) setState(() {});
    await _refreshLocations();
  }

  Future<void> _refreshLocations() async {
    if (_familyId == null) {
      if (mounted) setState(() => _family = []);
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
      if (mounted) setState(() => _family = list);
    } catch (_) {}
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
    if (mounted) setState(() => _me = LatLng(me.latitude, me.longitude));
    await _sendLocation(me.latitude, me.longitude, me.accuracy);
    await _posSub?.cancel();
    _posSub = _locationService.streamLocation().listen((pos) async {
      if (mounted) setState(() => _me = LatLng(pos.latitude, pos.longitude));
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
    final points = <LatLng>[
      for (final f in _family) f.point,
      if (_me != null) _me!,
    ];
    if (points.isEmpty) return;
    if (points.length == 1) {
      _map.move(points.first, 15);
      return;
    }
    _map.fitCamera(CameraFit.bounds(
      bounds: LatLngBounds.fromPoints(points),
      padding: const EdgeInsets.all(64),
    ));
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is PointerScaleEvent) {
      final cam = _map.camera;
      final change = math.log(event.scale) / math.ln2 * 2;
      _map.move(cam.center, (cam.zoom + change).clamp(2.0, 19.0));
    }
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

  Widget _meMarker() => Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.blue,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black45)],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('FamSafe'),
        actions: [
          IconButton(onPressed: _loadFamily, icon: const Icon(Icons.refresh)),
          Tooltip(
            message: _familyId == null
                ? 'Join a family to share'
                : (_sharing ? 'Sharing your location' : 'Not sharing'),
            child: Switch(
              value: _sharing,
              onChanged: _familyId == null ? null : _toggleSharing,
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          Listener(onPointerSignal: _onPointerSignal, child: FlutterMap(
            mapController: _map,
            options: _options,
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.famsafe.famsafe',
                maxNativeZoom: 19,
              ),
              MarkerLayer(
                markers: [
                  for (final f in _family)
                    Marker(point: f.point, width: 48, height: 48, child: _marker(f)),
                ],
              ),
              if (_me != null)
                MarkerLayer(
                  markers: [
                    Marker(point: _me!, width: 22, height: 22, child: _meMarker()),
                  ],
                ),
              const SimpleAttributionWidget(
                source: Text('OpenStreetMap contributors'),
              ),
            ],
          )),
          Positioned(
            right: 12, bottom: 24,
            child: Column(
              children: [
                FloatingActionButton.small(
                  heroTag: 'me',
                  tooltip: 'My location',
                  onPressed: () => _locateMe(),
                  child: const Icon(Icons.my_location),
                ),
                const SizedBox(height: 8),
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
}