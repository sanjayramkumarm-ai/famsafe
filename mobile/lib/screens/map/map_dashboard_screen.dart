import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../../services/api_service.dart';
import '../../services/location_service.dart';
import '../../services/tracking_service.dart';
import '../../services/socket_service.dart';
import '../../services/member_photos.dart';
import '../../providers/auth_provider.dart';
import '../profile/profile_photo.dart';
import 'package:provider/provider.dart';
import '../../widgets/map_widgets.dart';
import '../family/create_family_screen.dart';
import '../family/join_family_screen.dart';
import '../../widgets/family_onboarding.dart';


class FamilyLocation {
  final String userId, name;
  final double lat, lng;
  final DateTime recordedAt;
  final bool _staleFlag;
  final double? accuracy;
  FamilyLocation(this.userId, this.name, this.lat, this.lng, this.recordedAt, this._staleFlag, {this.accuracy});
  // Live only while the phone's own GPS timestamp is fresh.
  bool get stale => _staleFlag || DateTime.now().difference(recordedAt) > const Duration(seconds: 150);
  LatLng get point => LatLng(lat, lng);
}

class MapDashboardScreen extends StatefulWidget {
  const MapDashboardScreen({super.key});
  @override
  State<MapDashboardScreen> createState() => _MapDashboardScreenState();
}

class _MapDashboardScreenState extends State<MapDashboardScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _ac =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  final Map<String, LatLng> _from = {};
  final Map<String, LatLng> _to = {};
  static const List<double> _darkMatrix = <double>[
    0.574, -1.430, -0.144, 0, 255,
    -0.426, -0.430, -0.144, 0, 255,
    -0.426, -1.430, 0.856, 0, 255,
    0, 0, 0, 1, 0,
  ];
  static const _store = FlutterSecureStorage();
  static const _autoKey = 'pref_auto_share';

  final _map = MapController();
  final _locationService = LocationService();
  StreamSubscription? _posSub;
  StreamSubscription<ServiceStatus>? _svcSub;
  Timer? _poll;
  List<FamilyLocation> _family = [];
  bool _sharing = false;
  bool _autoShare = true; // user's choice; false only if they switched sharing off by hand
  bool _busy = false;
  String? _familyId;
  bool _serverConsent = false;   // the saved consent flag on the server
  bool _resumeAfterGps = false;  // sharing paused only because phone location was switched off
  bool _loading = true;
  int _layer = 0; // 0 standard, 1 dark, 2 satellite
  LatLng? _me;
  bool _mapReady = false;
  bool _uploadErrShown = false;
  bool _tileErrShown = false;
  String? _followId;
  String _cacheKey = 'map_cache_';
  String? _lastCache;
  Future<void>? _inflight;

  @override
  void initState() {
    super.initState();
    _ac.addListener(_followMove);
    TrackingService.instance.last.addListener(_onTrackPos);
    TrackingService.instance.stateN.addListener(_onTrackState);
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  @override
  void dispose() {
    _poll?.cancel();
    TrackingService.instance.last.removeListener(_onTrackPos);
    TrackingService.instance.stateN.removeListener(_onTrackState);
    _ac.dispose();
    _offLive();
    _svcSub?.cancel();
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

  Future<void> _init() async {
    String? uid;
    try {
      uid = context.read<AuthProvider>().user?.id;
      ProfilePhotoStore.instance.ensureLoadedFor(uid);
    } catch (_) {}
    _cacheKey = 'map_cache_${uid ?? ''}';
    // GPS starts immediately and runs in parallel with the server calls.
    unawaited(_locateMe());
    // React to the phone's location switch being turned on or off.
    _svcSub = Geolocator.getServiceStatusStream().listen(_onServiceStatus);
    // Cached family + last known positions let the map appear at once.
    await Future.wait([
      _readCache(),
      _store.read(key: _autoKey).then((raw) => _autoShare = raw != '0').catchError((_) => true),
    ]);
    if (_familyId != null) unawaited(_connectLive());
    await _loadFamily();
    unawaited(_connectLive());
    // Keep other members fresh without tapping anything.
    _poll = Timer.periodic(const Duration(seconds: 30), (_) => _refreshLocations());
    if (_familyId != null && _autoShare) await _autoStartSharing();
    if (_me == null) unawaited(_locateMe());
  }

  Future<void> _readCache() async {
    try {
      final raw = await _store.read(key: _cacheKey);
      if (raw == null || raw.isEmpty || !mounted) return;
      final m = jsonDecode(raw);
      if (m is! Map || m['familyId'] == null) return;
      final list = <FamilyLocation>[];
      for (final e in (m['locs'] is List ? m['locs'] as List : const [])) {
        if (e is! Map) continue;
        final lat = (e['lat'] as num?)?.toDouble();
        final lng = (e['lng'] as num?)?.toDouble();
        final at = DateTime.tryParse('${e['at']}');
        if (lat == null || lng == null || at == null) continue;
        // Cached positions always show as "last known" until fresh data arrives.
        list.add(FamilyLocation('${e['id']}', '${e['name']}', lat, lng, at.toLocal(), true,
            accuracy: (e['acc'] as num?)?.toDouble()));
      }
      LatLng? me;
      final mv = m['me'];
      if (mv is List && mv.length == 2 && mv[0] is num && mv[1] is num) {
        me = LatLng((mv[0] as num).toDouble(), (mv[1] as num).toDouble());
      }
      if (_familyId != null) return; // fresh data already arrived
      setState(() {
        _familyId = '${m['familyId']}';
        _serverConsent = m['consent'] == true;
        _family = list;
        _me ??= me;
        _loading = false;
      });
    } catch (_) {}
  }

  Future<void> _writeCache({bool clear = false}) async {
    try {
      if (clear) {
        _lastCache = null;
        await _store.delete(key: _cacheKey);
        return;
      }
      final fid = _familyId;
      if (fid == null) return;
      final s = jsonEncode({
        'familyId': fid,
        'consent': _serverConsent,
        'me': _me == null ? null : [_me!.latitude, _me!.longitude],
        'locs': [
          for (final f in _family)
            {
              'id': f.userId, 'name': f.name, 'lat': f.lat, 'lng': f.lng,
              'at': f.recordedAt.toUtc().toIso8601String(), 'acc': f.accuracy,
            },
        ],
      });
      if (s == _lastCache) return;
      _lastCache = s;
      await _store.write(key: _cacheKey, value: s);
    } catch (_) {}
  }

  // First time on this phone: ask for location permission and switch live sharing on.
  Future<void> _autoStartSharing() async {
    if (!mounted || _familyId == null || _sharing) return;
    String uid = '';
    try { uid = context.read<AuthProvider>().user?.id ?? ''; } catch (_) {}
    final key = 'first_share_$uid';
    bool first = false;
    try { first = await _store.read(key: key) == null; } catch (_) {}
    if (!_serverConsent && !first) return; // the user switched sharing off on purpose
    final perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.unableToDetermine) {
      if (!mounted) return;
      final ok = await _locationService.requestPermission(context);
      if (!ok) return;
    }
    await _applySharing(true, auto: true);
    if (_sharing) {
      try { await _store.write(key: key, value: '1'); } catch (_) {}
    }
  }

  Future<void> _onServiceStatus(ServiceStatus s) async {
    if (_familyId == null) return;
    if (s == ServiceStatus.disabled) {
      if (_sharing) {
        _resumeAfterGps = true;
        await _applySharing(false, auto: true);
        _snack('Phone location is off. Live sharing stopped.');
      }
    } else if (s == ServiceStatus.enabled) {
      _locateMe();
      if (_autoShare && _resumeAfterGps) {
        _resumeAfterGps = false;
        await _applySharing(true, auto: true);
      }
    }
  }
  void _setMe(LatLng p, {bool move = false}) {
    if (!mounted) return;
    final old = _me;
    // Ignore tiny GPS jitter so the whole screen is not rebuilt every few seconds.
    if (!move && old != null && const Distance().as(LengthUnit.Meter, old, p) < 4) return;
    setState(() => _me = p);
    if (move && _mapReady) {
      try {
        _map.move(p, 16);
      } catch (_) {}
    }
  }

  Future<void> _locateMe({bool ask = false}) async {
    try {
      if (ask) {
        final ok = await _locationService.requestPermission(context);
        if (!ok) {
          _snack('Location permission is needed to show where you are.');
          return;
        }
      }
      // 1) Instant (maybe old) fix so the camera moves at once.
      try {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null) _setMe(LatLng(last.latitude, last.longitude), move: true);
      } catch (_) {}
      // 2) Fast fix (medium accuracy, 10 s limit).
      final me = await _locationService.getQuickLocation();
      _setMe(LatLng(me.latitude, me.longitude), move: true);
      unawaited(_writeCache());
      // 3) Precise fix in the background. It never moves the camera or blocks the map.
      unawaited(Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)),
      ).then((p) => _setMe(LatLng(p.latitude, p.longitude)), onError: (Object _) {}));
    } catch (_) {
      if (ask) _snack('Could not get your location. Check that location is turned on.');
    }
  }

  Future<void> _loadFamily() async {
    // With a cached family id, the locations request starts in parallel.
    final cachedId = _familyId;
    final early = cachedId != null ? _refreshLocations() : null;
    try {
      final res = await ApiService.instance.get('/api/families/mine?lite=1');
      _familyId = (res['family']?['_id'] ?? res['familyId'])?.toString();
      final ms = res['members'];
      _serverConsent = ms is List && ms.any((m) => m is Map && m['isMe'] == true && m['shareLocation'] == true);
      if (_familyId == null) unawaited(_writeCache(clear: true));
    } catch (_) {
      // Offline or server waking up: with a cache keep showing the map.
      if (cachedId == null) _familyId = null;
    }
    if (early != null) await early;
    if (early == null || _familyId != cachedId) await _refreshLocations();
  }

  // Never two location requests at the same time.
  Future<void> _refreshLocations() => _inflight ??= _doRefresh().whenComplete(() => _inflight = null);

  Future<void> _doRefresh() async {
    if (_familyId == null) {
      if (mounted && _loading) setState(() => _loading = false);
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
          accuracy: (loc['accuracy'] as num?)?.toDouble(),
        ));
      }
      if (mounted) {
        _retarget(list);
        setState(() { _family = list; _loading = false; });
        unawaited(_writeCache());
        final fidP = _familyId;
        if (fidP != null) {
          for (final f in list) {
            MemberPhotos.instance.ensure(fidP, f.userId);
          }
        }
        _followTick();
      }
    } catch (_) {
      if (mounted && _loading) setState(() => _loading = false);
    }
  }

  void _onTrackPos() {
    final p = TrackingService.instance.last.value;
    if (p != null) _setMe(LatLng(p.latitude, p.longitude)); // never moves the camera
  }

  void _onTrackState() {
    if (!mounted) return;
    final st = TrackingService.instance.state;
    if (st == TrackState.permissionLost && _sharing) {
      _applySharing(false, auto: true);
      _snack('Location permission was removed, so sharing stopped. Allow it again in the phone settings to share.');
    } else if (st == TrackState.sharingOff && _sharing) {
      _sharing = false;
      _snack('Sharing was turned off.');
    }
    setState(() {});
  }

  Future<void> _startStreaming() async {
    final ok = await TrackingService.instance.start(familyId: _familyId!);
    if (!ok) throw StateError('tracking not started');
  }

  Future<void> _stopStreaming() async {
    await _posSub?.cancel();
    _posSub = null;
    TrackingService.instance.stop();
  }
  /// Turns live sharing on or off. [auto] means it was triggered by the phone's
  /// location switch or app start, so it never shows a permission popup.
  Future<void> _applySharing(bool value, {bool auto = false}) async {
    if (_familyId == null || _busy) return;
    _busy = true;
    try {
      if (value) {
        if (!await Geolocator.isLocationServiceEnabled()) {
          if (!auto) _snack('Turn on location on your phone to share it.');
          return;
        }
        if (auto) {
          final perm = await Geolocator.checkPermission();
          if (perm != LocationPermission.always && perm != LocationPermission.whileInUse) return;
        } else {
          final ok = await _locationService.requestPermission(context);
          if (!ok) {
            _snack('Location permission is needed to share your location.');
            return;
          }
        }
      }
      try {
        await ApiService.instance.patch('/api/locations/sharing', data: {
          'familyId': _familyId, 'sharingEnabled': value,
        });
      } catch (_) {
        if (value) rethrow; // when stopping, still stop locally even if offline
      }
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
    } finally {
      _busy = false;
    }
  }

  /// Manual switch from the sharing pill. Remembers the choice.
  Future<void> _toggleSharing(bool value) async {
    _autoShare = value;
    try {
      await _store.write(key: _autoKey, value: value ? '1' : '0');
    } catch (_) {}
    await _applySharing(value);
  }

  void _fitAll() {
    final pts = <LatLng>[
      if (_me != null) _me!,
      for (final f in _family) f.point,
    ];
    if (pts.isEmpty) return;
    if (pts.length == 1) {
      _map.move(pts.first, 15);
      return;
    }
    _map.fitCamera(CameraFit.bounds(
      bounds: LatLngBounds.fromPoints(pts),
      padding: const EdgeInsets.all(64),
    ));
  }

  // ---------- live updates and smooth movement ----------
  LatLng? _posAt(String id) {
    final to = _to[id];
    if (to == null) return null;
    final from = _from[id] ?? to;
    final t = Curves.easeInOut.transform(_ac.value);
    return LatLng(
      from.latitude + (to.latitude - from.latitude) * t,
      from.longitude + (to.longitude - from.longitude) * t,
    );
  }

  LatLng _posOf(FamilyLocation f) => _posAt(f.userId) ?? f.point;

  void _retarget(List<FamilyLocation> list) {
    const dist = Distance();
    final nf = <String, LatLng>{};
    final nt = <String, LatLng>{};
    var moving = false;
    for (final f in list) {
      final prev = _posAt(f.userId);
      if (prev == null || dist.as(LengthUnit.Meter, prev, f.point) > 2000) {
        nf[f.userId] = f.point;
        nt[f.userId] = f.point;
      } else {
        nf[f.userId] = prev;
        nt[f.userId] = f.point;
        if (prev != f.point) moving = true;
      }
    }
    _from
      ..clear()
      ..addAll(nf);
    _to
      ..clear()
      ..addAll(nt);
    if (moving) _ac.forward(from: 0);
  }

  void _followMove() {
    final id = _followId;
    if (id == null || !_mapReady) return;
    final i = _family.indexWhere((f) => f.userId == id);
    if (i < 0) return;
    try {
      _map.move(_posOf(_family[i]), _map.camera.zoom);
    } catch (_) {}
  }

  Future<void> _connectLive() async {
    final id = _familyId;
    if (id == null) return;
    final s = SocketService.instance;
    s.on('family:location', _onLiveLocation);
    s.on('family:sharing', _onLiveSharing);
    s.on('family:removed', _onLiveRemoved);
    s.joinFamily(id);
    await s.connect();
  }

  void _offLive() {
    final s = SocketService.instance;
    s.off('family:location');
    s.off('family:sharing');
    s.off('family:removed');
  }

  void _onLiveLocation(dynamic d) {
    if (!mounted || d is! Map) return;
    final uid = '${d['userId']}';
    String? me;
    try {
      me = context.read<AuthProvider>().user?.id;
    } catch (_) {}
    if (uid == me) return;
    final lat = (d['latitude'] as num?)?.toDouble();
    final lng = (d['longitude'] as num?)?.toDouble();
    if (lat == null || lng == null) return;
    final i = _family.indexWhere((f) => f.userId == uid);
    if (i < 0) {
      _refreshLocations();
      return;
    }
    final rec = DateTime.tryParse('${d['recordedAt']}')?.toLocal() ?? DateTime.now();
    final list = [..._family];
    list[i] = FamilyLocation(uid, _family[i].name, lat, lng, rec, false, accuracy: (d['accuracy'] as num?)?.toDouble());
    _retarget(list);
    setState(() => _family = list);
  }

  void _onLiveSharing(dynamic d) {
    if (!mounted || d is! Map) return;
    final uid = '${d['userId']}';
    if (d['sharing'] == true) {
      _refreshLocations();
      return;
    }
    final list = _family.where((f) => f.userId != uid).toList();
    if (list.length == _family.length) return;
    _retarget(list);
    setState(() => _family = list);
    _followTick();
  }

  void _onLiveRemoved(dynamic d) {
    _loadFamily().then((_) {
      if (!mounted || _familyId != null) return;
      _stopStreaming();
      SocketService.instance.clearFamilies();
      setState(() {
        _sharing = false;
        _family = [];
      });
      _snack('You are no longer in this family. Sharing stopped.');
    });
  }

  void _followTick() {
    final id = _followId;
    if (id == null || !_mapReady) return;
    final i = _family.indexWhere((f) => f.userId == id);
    if (i < 0) {
      setState(() => _followId = null);
      _snack('Stopped following: that member is no longer sharing.');
      return;
    }
    try {
      _map.move(_posOf(_family[i]), _map.camera.zoom);
    } catch (_) {}
  }

  Widget _followBanner() {
    final i = _family.indexWhere((f) => f.userId == _followId);
    final name = i >= 0 ? _family[i].name : 'member';
    final stale = i >= 0 && _family[i].stale;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
          child: Row(children: [
            Icon(stale ? Icons.history : Icons.my_location, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(stale ? 'Following $name (last known location)' : 'Following $name (live)')),
            TextButton(
              onPressed: () {
                setState(() => _followId = null);
                _fitAll();
              },
              child: const Text('All members'),
            ),
          ]),
        ),
      ),
    );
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
                ? 'LAST KNOWN LOCATION. Last seen at $time. This is not a live location.'
                : 'LIVE. Updated at $time.${f.accuracy != null ? ' GPS accuracy about ${f.accuracy!.round()} m. This is an estimate, not an exact position.' : ''}'),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: () {
                Navigator.pop(c);
                setState(() => _followId = f.userId);
                try {
                  _map.move(f.point, 16);
                } catch (_) {}
              },
              icon: const Icon(Icons.my_location),
              label: const Text('Follow member'),
            ),
          ],
        ),
      ),
    );
  }

  List<MapMember> _members() => [
        if (_me != null && _sharing)
          MapMember(name: 'You', isMe: true, online: TrackingService.instance.state == TrackState.live, status: TrackingService.instance.label),
        for (final f in _family)
          MapMember(
            userId: f.userId,
            name: f.name,
            online: !f.stale,
            status: f.stale
                ? 'Last seen at ${TimeOfDay.fromDateTime(f.recordedAt).format(context)}'
                : 'Live, updated ${TimeOfDay.fromDateTime(f.recordedAt).format(context)}${f.accuracy != null ? ', accuracy about ${f.accuracy!.round()} m' : ''}',
          ),
      ];

  void _focusMember(MapMember m) {
    if (m.name == 'You' && _me != null) {
      try {
        _map.move(_me!, 16);
      } catch (_) {}
      return;
    }
    final i = _family.indexWhere((f) => f.name == m.name);
    if (i >= 0) _showMember(_family[i]);
  }

  Future<void> _pickLayer() async {
    final r = await showMapLayerSheet(context, _layer);
    if (r != null && mounted) {
      setState(() {
        _layer = r;
        _tileErrShown = false;
      });
    }
  }

  TileLayer _tile(String url, {bool dark = false, int native = 19}) => TileLayer(
        key: ValueKey('tiles$_layer'),
        urlTemplate: url,
        userAgentPackageName: 'com.famsafe.famsafe',
        maxNativeZoom: native,
        keepBuffer: 4,
        panBuffer: 2,
        tileBuilder: dark
            ? (context, tileWidget, tile) =>
                ColorFiltered(colorFilter: ColorFilter.matrix(_darkMatrix), child: tileWidget)
            : null,
        errorTileCallback: (tile, error, stack) {
          if (_tileErrShown) return;
          _tileErrShown = true;
          final t = error.toString();
          _snack('Map tiles failed to load: ${t.length > 140 ? t.substring(0, 140) : t}');
        },
      );

  Widget _tiles() {
    switch (_layer) {
      case 1:
        return _tile('https://tile.openstreetmap.org/{z}/{x}/{y}.png', dark: true);
      case 2:
        return _tile(
          'https://services.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
          native: 17,
        );
      default:
        return _tile('https://tile.openstreetmap.org/{z}/{x}/{y}.png');
    }
  }

  Color get _bg => _layer == 1
      ? const Color(0xFF1B1B1B)
      : (_layer == 2 ? Colors.black : const Color(0xFFDDDDDD));

  String get _credit =>
      _layer == 2 ? 'Esri, Maxar, Earthstar Geographics' : 'OpenStreetMap contributors';

  Widget _meDot() => Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _sharing ? Colors.blue : Colors.grey,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black54)],
        ),
      );

  Widget _marker(FamilyLocation f) {
    return GestureDetector(
      onTap: () => _showMember(f),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          border: Border.all(color: f.stale ? Colors.grey : Colors.green, width: 3),
          boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black38)],
        ),
        child: ClipOval(child: MemberAvatar(member: MapMember(userId: f.userId, name: f.name), radius: 21)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final members = _members();
    return Scaffold(
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _familyId == null
              ? SafeArea(child: _noFamily(context))
              : Stack(
                  children: [
                    FlutterMap(
                      mapController: _map,
                      options: MapOptions(
                        backgroundColor: _bg,
                        onPositionChanged: (pos, hasGesture) {
                          if (hasGesture && _followId != null) setState(() => _followId = null);
                        },
                        initialCenter: _me ??
                            (_family.isNotEmpty ? _family.first.point : const LatLng(20.59, 78.96)),
                        initialZoom: _me != null ? 16 : (_family.isNotEmpty ? 14 : 4),
                        minZoom: 2,
                        maxZoom: 19,
                        onMapReady: () {
                          _mapReady = true;
                          if (_me != null) {
                            try {
                              _map.move(_me!, 16);
                            } catch (_) {}
                          }
                        },
                      ),
                      children: [
                        _tiles(),
                        AnimatedBuilder(
                          animation: _ac,
                          builder: (context, _) => MarkerLayer(
                          markers: [
                            if (_me != null)
                              Marker(point: _me!, width: 26, height: 26, child: _meDot()),
                            for (final f in _family)
                              Marker(point: _posOf(f), width: 48, height: 48, child: RepaintBoundary(child: _marker(f))),
                          ]),
                        ),
                        SimpleAttributionWidget(source: Text(_credit)),
                      ],
                    ),
                    Positioned(
                      top: 0, left: 0, right: 0,
                      child: SafeArea(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              MapTopBar(
                                sharing: _sharing,
                                onToggleSharing: _toggleSharing,
                                onRefresh: () {
                                  _refreshLocations();
                                  _locateMe();
                                },
                              ),
                              const SizedBox(height: 10),
                              if (_family.isEmpty)
                                Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Text(
                                      _me != null && _sharing
                                          ? 'Your location is live. Other members appear here once they turn on location.'
                                          : 'Turn on your phone location to share it with your family.',
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                )
                              else
                                MemberStrip(members: members, onTap: _focusMember),
                              if (_followId != null) _followBanner(),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 12, bottom: 120,
                      child: Column(
                        children: [
                          MapFab(icon: Icons.my_location, tooltip: 'My location', onTap: () => _locateMe(ask: true)),
                          const SizedBox(height: 10),
                          MapFab(icon: Icons.layers_outlined, tooltip: 'Map style', onTap: _pickLayer),
                          const SizedBox(height: 10),
                          MapFab(icon: Icons.zoom_out_map, tooltip: 'Show everyone', onTap: _fitAll),
                          const SizedBox(height: 10),
                          MapFab(icon: Icons.add, tooltip: 'Zoom in', onTap: () => _zoomBy(1)),
                          const SizedBox(height: 10),
                          MapFab(icon: Icons.remove, tooltip: 'Zoom out', onTap: () => _zoomBy(-1)),
                        ],
                      ),
                    ),
                    FamilyPanel(members: members, onTap: _focusMember),
                  ],
                ),
    );
  }

  Future<void> _afterFamilyChange() async {
    await _loadFamily();
    _connectLive();
    if (_familyId != null && _autoShare) _autoStartSharing();
  }

  Widget _noFamily(BuildContext context) => FamilyOnboarding(
        bottomPadding: 120,
        onCreate: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => const CreateFamilyScreen()));
          await _afterFamilyChange();
        },
        onJoin: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => const JoinFamilyScreen()));
          await _afterFamilyChange();
        },
      );
}