import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../../services/api_service.dart';
import 'journey_api.dart';

enum JPhase { loading, idle, starting, active }

/// Holds the journey for the whole app run, so tracking survives switching tabs.
class JourneyController extends ChangeNotifier {
  JourneyController._();
  static final JourneyController instance = JourneyController._();

  JPhase phase = JPhase.loading;
  JourneyInfo? info;
  List<JourneyContactInfo> contacts = [];
  List<StartLink> links = [];
  List<StartRow> startResults = [];
  List<LatLng> routePoints = [];
  String? error, notice, gpsNote, endedSummary;
  bool offline = false, busy = false, arrivalPrompt = false;
  DateTime? lastSent;
  Position? lastPos;
  double? straightM, remainingRouteM;
  Duration? remainingRouteDur;

  StreamSubscription<Position>? _sub;
  Timer? _ticker;
  int _tick = 0;
  DateTime _lastPost = DateTime.fromMillisecondsSinceEpoch(0);
  bool _sending = false;
  int _inside = 0;
  DateTime? _snoozeUntil;

  bool get isActive => phase == JPhase.active;

  // ---------- restore after an app restart ----------
  Future<void> restore() async {
    _stopAll();
    phase = JPhase.loading;
    error = null;
    notice = null;
    notifyListeners();
    try {
      final d = await JourneyApi.active();
      if (d != null) {
        _adopt(d.journey, d.contacts);
      } else {
        phase = JPhase.idle;
      }
    } catch (e) {
      phase = JPhase.idle;
      error = 'Could not check for an active journey: ${JourneyApi.err(e)}';
    }
    notifyListeners();
  }

  void _adopt(JourneyInfo j, List<JourneyContactInfo> c) {
    info = j;
    contacts = c;
    phase = JPhase.active;
    notice = null;
    endedSummary = null;
    _startTracking();
    _startTicker();
    loadRoute();
  }

  // ---------- start ----------
  Future<String?> start(Map<String, dynamic> body, {List<LatLng> route = const []}) async {
    if (phase == JPhase.starting || phase == JPhase.active) return 'A journey is already active.';
    phase = JPhase.starting;
    error = null;
    notifyListeners();
    try {
      await _ensureNotificationPermission();
      final r = await JourneyApi.start(body);
      links = r.links;
      startResults = r.results;
      routePoints = route;
      _adopt(r.journey, r.contacts);
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        await restore();
        return 'You already have an active journey. It has been reopened.';
      }
      phase = JPhase.idle;
      notifyListeners();
      return JourneyApi.err(e);
    } catch (e) {
      phase = JPhase.idle;
      notifyListeners();
      return JourneyApi.err(e);
    }
  }

  Future<void> _ensureNotificationPermission() async {}

  // ---------- GPS tracking (only while a journey is active) ----------
  LocationSettings _settings() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
        intervalDuration: const Duration(seconds: 15),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'FamSafe: journey in progress',
          notificationText: 'Your location is shared with the contacts you chose until the journey ends.',
          setOngoing: true,
        ),
      );
    }
    return const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 10);
  }

  Future<void> _startTracking() async {
    if (_sub != null) return;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        gpsNote = 'Location is turned off, so your position is not being updated.';
        notifyListeners();
        return;
      }
      final p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever || p == LocationPermission.unableToDetermine) {
        gpsNote = 'Location permission is missing, so your position is not being updated.';
        notifyListeners();
        return;
      }
      gpsNote = null;
      _sub = Geolocator.getPositionStream(locationSettings: _settings()).listen(
        _onPos,
        onError: (Object e) {
          gpsNote = 'GPS updates stopped. Tap Fix to try again.';
          _sub?.cancel();
          _sub = null;
          notifyListeners();
        },
      );
    } catch (_) {}
  }

  Future<void> fixGps() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        await Geolocator.openLocationSettings();
      } else {
        final p = await Geolocator.checkPermission();
        if (p == LocationPermission.deniedForever) {
          await Geolocator.openAppSettings();
        } else if (p == LocationPermission.denied) {
          await Geolocator.requestPermission();
        }
      }
    } catch (_) {}
    await _sub?.cancel();
    _sub = null;
    await _startTracking();
  }

  Future<void> _onPos(Position p) async {
    lastPos = p;
    gpsNote = null;
    final i = info;
    if (i == null || !i.open) return;
    final dest = i.destPoint;
    if (dest != null) straightM = Geolocator.distanceBetween(p.latitude, p.longitude, dest.latitude, dest.longitude);
    _checkArrival(p, i);
    if (DateTime.now().difference(_lastPost) < const Duration(seconds: 15) || _sending) {
      notifyListeners();
      return;
    }
    await _post(p);
  }

  // Never ends the journey by itself: two good GPS fixes inside the radius only raise a prompt.
  void _checkArrival(Position p, JourneyInfo i) {
    final d = straightM;
    if (d == null) return;
    if (d <= i.arrivalRadiusMeters && p.accuracy <= i.arrivalRadiusMeters) {
      _inside += 1;
    } else {
      _inside = 0;
    }
    final snoozed = _snoozeUntil != null && DateTime.now().isBefore(_snoozeUntil!);
    if (_inside >= 2 && !snoozed && !arrivalPrompt) arrivalPrompt = true;
  }

  void dismissArrival() {
    arrivalPrompt = false;
    _inside = 0;
    _snoozeUntil = DateTime.now().add(const Duration(minutes: 10));
    notifyListeners();
  }

  Future<void> _post(Position p) async {
    final i = info;
    if (i == null) return;
    _sending = true;
    _lastPost = DateTime.now();
    try {
      await JourneyApi.sendLocation(i.id, p.latitude, p.longitude, p.accuracy);
      offline = false;
      lastSent = DateTime.now();
    } on ApiException catch (e) {
      if (e.statusCode == 0) {
        offline = true; // keep tracking: the next update retries
      } else if (e.statusCode == 401) {
        _signedOut();
        return;
      } else if (e.statusCode == 410 || e.statusCode == 404) {
        _sending = false;
        await refresh();
        return;
      }
    } catch (_) {
      offline = true;
    }
    _sending = false;
    notifyListeners();
  }

  void _signedOut() {
    _stopAll();
    info = null;
    phase = JPhase.idle;
    error = 'You were signed out, so journey tracking stopped.';
    notifyListeners();
  }

  // ---------- timers, refresh, route ----------
  void _startTicker() {
    _ticker?.cancel();
    _tick = 0;
    _ticker = Timer.periodic(const Duration(seconds: 20), (_) => _onTick());
  }

  Future<void> _onTick() async {
    _tick += 1;
    notifyListeners(); // keeps countdowns and the overdue prompt current
    if (_tick % 3 == 0) await refresh();
    if (_tick % 6 == 0) await _heartbeat();
    if (_tick % 15 == 0) await loadRoute();
  }

  // A stationary phone sends no GPS events, so ask for a fresh fix every two minutes.
  Future<void> _heartbeat() async {
    final i = info;
    if (i == null || _sending) return;
    if (lastSent != null && DateTime.now().difference(lastSent!) < const Duration(seconds: 110)) return;
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 10)),
      );
      lastPos = p;
      gpsNote = null;
      await _post(p);
    } catch (_) {
      gpsNote = 'Could not get a GPS fix right now. Your last update is still shared.';
      notifyListeners();
    }
  }

  Future<void> refresh() async {
    final i = info;
    if (i == null) return;
    try {
      final d = await JourneyApi.detail(i.id);
      offline = false;
      if (!d.journey.open) {
        _end('This journey has ended (${statusLabel(d.journey.status).toLowerCase()}).');
        notifyListeners();
        return;
      }
      info = d.journey;
      contacts = d.contacts;
    } on ApiException catch (e) {
      if (e.statusCode == 0) offline = true;
      if (e.statusCode == 401) {
        _signedOut();
        return;
      }
      if (e.statusCode == 404) _end('This journey no longer exists.');
    } catch (_) {}
    notifyListeners();
  }

  Future<void> loadRoute() async {
    final i = info;
    final dest = i?.destPoint;
    if (i == null || dest == null || offline) return;
    final from = lastPos != null ? LatLng(lastPos!.latitude, lastPos!.longitude) : (i.lastPoint ?? i.startPoint);
    if (from == null) return;
    try {
      final r = await JourneyApi.route(from, dest);
      if (r.isNotEmpty) {
        routePoints = r.first.points;
        remainingRouteM = r.first.distanceM;
        remainingRouteDur = Duration(seconds: r.first.durationS.round());
        notifyListeners();
      }
    } catch (_) {
      // keep the previous route; the screen shows only what is known
    }
  }

  // ---------- actions ----------
  Future<String?> _run(Future<void> Function() f, String failMsg) async {
    if (busy) return null;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await f();
      busy = false;
      return null;
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        _signedOut();
        return null;
      }
      busy = false;
      error = '$failMsg ${JourneyApi.err(e)}';
      notifyListeners();
      return error;
    } catch (e) {
      busy = false;
      error = '$failMsg ${JourneyApi.err(e)}';
      notifyListeners();
      return error;
    }
  }

  Future<void> checkIn() async {
    final i = info;
    if (i == null) return;
    final e = await _run(() => JourneyApi.checkIn(i.id), 'Could not check in.');
    if (e == null) {
      notice = 'Checked in. Your contacts are told only if they had already been notified.';
      await refresh();
    }
  }

  Future<void> extend(int minutes) async {
    final i = info;
    if (i == null) return;
    final e = await _run(() => JourneyApi.extend(i.id, minutes), 'Could not extend the journey.');
    if (e == null) {
      notice = 'Journey extended by $minutes minutes.';
      await refresh();
    }
  }

  Future<void> stopSharing() async {
    final i = info;
    if (i == null) return;
    final e = await _run(() => JourneyApi.revokeSharing(i.id), 'Could not stop sharing. Sharing may still be on.');
    if (e == null) {
      notice = 'Sharing stopped. Contact links no longer work. Your journey is still being tracked on this phone.';
      await refresh();
    }
  }

  Future<bool> finish({required bool arrived}) async {
    final i = info;
    if (i == null) return false;
    final e = await _run(() => JourneyApi.finish(i.id, arrived: arrived), 'Could not end the journey. It is still active.');
    if (e != null) return false;
    _end(arrived
        ? 'Journey completed. Tracking stopped, sharing ended and links were revoked.'
        : 'Journey ended. Tracking stopped, sharing ended and links were revoked.');
    notifyListeners();
    return true;
  }

  Future<bool> cancelJourney() async {
    final i = info;
    if (i == null) return false;
    final e = await _run(() => JourneyApi.cancel(i.id), 'Could not cancel the journey. It is still active.');
    if (e != null) return false;
    _end('Journey cancelled. Tracking stopped, sharing ended and links were revoked.');
    notifyListeners();
    return true;
  }

  void clearEnded() {
    endedSummary = null;
    notifyListeners();
  }

  void _end(String summary) {
    _stopAll();
    info = null;
    contacts = [];
    links = [];
    startResults = [];
    routePoints = [];
    remainingRouteM = null;
    remainingRouteDur = null;
    straightM = null;
    lastPos = null;
    lastSent = null;
    notice = null;
    error = null;
    gpsNote = null;
    endedSummary = summary;
    phase = JPhase.idle;
  }

  void _stopAll() {
    _sub?.cancel();
    _sub = null;
    _ticker?.cancel();
    _ticker = null;
    offline = false;
    arrivalPrompt = false;
    busy = false;
    _sending = false;
    _inside = 0;
    _snoozeUntil = null;
  }
}