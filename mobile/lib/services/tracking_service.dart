import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'api_service.dart';

enum TrackState { off, starting, live, reconnecting, weakGps, gpsOff, permissionLost, sharingOff }

/// One GPS subscription for the whole app, backed by Geolocator's Android foreground service
/// (persistent notification). It does not depend on any screen being open.
class TrackingService with WidgetsBindingObserver {
  TrackingService._();
  static final TrackingService instance = TrackingService._();

  final ValueNotifier<TrackState> stateN = ValueNotifier(TrackState.off);
  final ValueNotifier<Position?> last = ValueNotifier(null);
  final ValueNotifier<DateTime?> lastUpload = ValueNotifier(null);
  TrackState get state => stateN.value;

  String? _familyId;
  StreamSubscription<Position>? _pos;
  StreamSubscription<ServiceStatus>? _svc;
  Timer? _beat, _restart;
  final List<Map<String, dynamic>> _queue = [];
  Position? _lastSent;
  DateTime _lastSentAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _flushing = false, _observing = false;

  String get label {
    switch (state) {
      case TrackState.off: return 'Sharing off';
      case TrackState.starting: return 'Getting GPS fix...';
      case TrackState.live: return 'Sharing live';
      case TrackState.reconnecting: return 'Reconnecting. Updates are queued';
      case TrackState.weakGps: return 'Weak GPS signal';
      case TrackState.gpsOff: return 'Phone location is off';
      case TrackState.permissionLost: return 'Location permission removed';
      case TrackState.sharingOff: return 'Sharing was turned off';
    }
  }

  void _set(TrackState s) {
    if (stateN.value != s) stateN.value = s;
  }

  LocationSettings _settings() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 0,
        intervalDuration: const Duration(seconds: 5),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'FamSafe - Sharing your live location',
          notificationText: 'Your family can see your live location. Open FamSafe and switch Sharing off to stop.',
          notificationChannelName: 'Location sharing',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }
    return const LocationSettings(accuracy: LocationAccuracy.best, distanceFilter: 5);
  }

  /// Starts (or keeps) tracking. Returns false when GPS or permission is not available.
  Future<bool> start({required String familyId}) async {
    if (_pos != null && _familyId == familyId) return true;
    _teardown();
    _familyId = familyId;
    _set(TrackState.starting);
    if (!await Geolocator.isLocationServiceEnabled()) {
      _familyId = null;
      _set(TrackState.gpsOff);
      return false;
    }
    final perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever ||
        perm == LocationPermission.unableToDetermine) {
      _familyId = null;
      _set(TrackState.permissionLost);
      return false;
    }
    _begin();
    return true;
  }

  void stop() {
    _teardown();
    _queue.clear();
    _set(TrackState.off);
  }

  void _begin() {
    if (state != TrackState.live) _set(TrackState.starting);
    _pos?.cancel();
    _pos = Geolocator.getPositionStream(locationSettings: _settings()).listen(
      (p) => _onPos(p),
      onError: _onError,
    );
    _svc ??= Geolocator.getServiceStatusStream().listen(_onService);
    _beat ??= Timer.periodic(const Duration(seconds: 30), (_) => _heartbeat());
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    unawaited(_firstFix());
  }

  void _teardown() {
    _pos?.cancel();
    _pos = null;
    _svc?.cancel();
    _svc = null;
    _beat?.cancel();
    _beat = null;
    _restart?.cancel();
    _restart = null;
    if (_observing) {
      WidgetsBinding.instance.removeObserver(this);
      _observing = false;
    }
    _familyId = null;
    _lastSent = null;
    _lastSentAt = DateTime.fromMillisecondsSinceEpoch(0);
  }

  Future<void> _firstFix() async {
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, timeLimit: Duration(seconds: 15)),
      );
      await _onPos(p, force: true);
    } catch (_) {
      if (state == TrackState.starting) _set(TrackState.weakGps);
    }
  }

  bool _valid(Position p) =>
      p.latitude.isFinite && p.longitude.isFinite &&
      p.latitude >= -90 && p.latitude <= 90 && p.longitude >= -180 && p.longitude <= 180 &&
      !(p.latitude == 0 && p.longitude == 0) && p.accuracy.isFinite && p.accuracy >= 0;

  Future<void> _onPos(Position p, {bool force = false}) async {
    if (_familyId == null || !_valid(p)) return;
    final now = DateTime.now();
    if (now.difference(p.timestamp).inSeconds > 30) return; // an old cached fix is never sent as live
    last.value = p;
    if (p.accuracy > 150) { // keep the previous good position, tell the user
      if (state != TrackState.reconnecting) _set(TrackState.weakGps);
      return;
    }
    if (!force) {
      final gap = now.difference(_lastSentAt);
      if (gap < const Duration(seconds: 3)) return;
      final moved = _lastSent == null
          ? double.infinity
          : Geolocator.distanceBetween(_lastSent!.latitude, _lastSent!.longitude, p.latitude, p.longitude);
      if (moved < 8 && gap < const Duration(seconds: 60)) return; // stationary: slow down
    }
    _lastSent = p;
    _lastSentAt = now;
    _queue.add({
      'latitude': p.latitude,
      'longitude': p.longitude,
      'accuracy': p.accuracy,
      'altitude': p.altitude.isFinite ? p.altitude : null,
      'speed': p.speed.isFinite && p.speed >= 0 ? p.speed : null,
      'heading': p.heading.isFinite && p.heading >= 0 ? p.heading : null,
      'capturedAt': p.timestamp.toUtc().toIso8601String(),
    });
    if (_queue.length > 100) _queue.removeAt(0);
    await _flush();
  }

  Future<void> _flush() async {
    if (_flushing) return;
    _flushing = true;
    try {
      while (_queue.isNotEmpty && _familyId != null) {
        final batch = _queue.take(50).toList();
        try {
          if (batch.length == 1) {
            await ApiService.instance.post('/api/locations', data: batch.first);
          } else {
            await ApiService.instance.post('/api/locations/batch', data: {'points': batch});
          }
          _queue.removeRange(0, batch.length.clamp(0, _queue.length));
          lastUpload.value = DateTime.now();
          if (_familyId != null) _set(TrackState.live);
        } on ApiException catch (e) {
          if (e.statusCode == 403) { // sharing switched off elsewhere, or no longer a member
            stop();
            _set(TrackState.sharingOff);
            return;
          }
          if (e.statusCode == 400) { // server says these points are invalid: drop them
            _queue.removeRange(0, batch.length.clamp(0, _queue.length));
            continue;
          }
          _set(TrackState.reconnecting); // offline, cold start, 401, 429, 5xx: keep and retry
          break;
        } catch (_) {
          _set(TrackState.reconnecting);
          break;
        }
      }
    } finally {
      _flushing = false;
    }
  }

  // A stationary phone emits no GPS events, so ask for a real fix about once a minute.
  Future<void> _heartbeat() async {
    if (_familyId == null) return;
    if (_queue.isNotEmpty) unawaited(_flush());
    if (_flushing || DateTime.now().difference(_lastSentAt) < const Duration(seconds: 60)) return;
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, timeLimit: Duration(seconds: 10)),
      );
      await _onPos(p, force: true);
    } catch (_) {
      if (state == TrackState.live) _set(TrackState.weakGps);
    }
  }

  Future<void> _onError(Object e) async {
    final perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      _teardown();
      _queue.clear();
      _set(TrackState.permissionLost);
      return;
    }
    if (!await Geolocator.isLocationServiceEnabled()) {
      _set(TrackState.gpsOff);
      return;
    }
    _set(TrackState.weakGps);
    _pos?.cancel();
    _pos = null;
    _restart?.cancel();
    _restart = Timer(const Duration(seconds: 5), () {
      if (_familyId != null && _pos == null) _begin();
    });
  }

  void _onService(ServiceStatus s) {
    if (_familyId == null) return;
    if (s == ServiceStatus.disabled) {
      _pos?.cancel();
      _pos = null;
      _set(TrackState.gpsOff);
    } else if (_pos == null) {
      _begin();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _recheck();
  }

  Future<void> _recheck() async {
    if (_familyId == null) return;
    final perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      _teardown();
      _queue.clear();
      _set(TrackState.permissionLost);
      return;
    }
    if (!await Geolocator.isLocationServiceEnabled()) {
      _set(TrackState.gpsOff);
      return;
    }
    if (_pos == null) _begin();
    if (_queue.isNotEmpty) unawaited(_flush());
  }
}