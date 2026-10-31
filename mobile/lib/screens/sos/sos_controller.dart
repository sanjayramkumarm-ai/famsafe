import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../../services/api_service.dart';
import 'sos_api.dart';

enum SosPhase { loading, idle, sending, active, ended, noContacts }
enum GpsState { ready, off, denied, deniedForever }

class _Fix {
  _Fix(this.position, this.note);
  final Position? position;
  final String note;
}

/// Holds the SOS state for the whole app run, so an active alert survives leaving the SOS screen.
class SosController extends ChangeNotifier {
  SosController._();
  static final SosController instance = SosController._();

  SosPhase phase = SosPhase.loading;
  SosAlertInfo? info;
  String? error, notice, locationNote, familyNote;
  bool busy = false;
  bool stale = false;
  DateTime? lastLocationSent;

  String? _familyId, _familyAlertId;
  bool _sending = false;
  StreamSubscription<Position>? _sub;
  Timer? _poll;
  DateTime _lastPost = DateTime.fromMillisecondsSinceEpoch(0);

  bool get isActive => phase == SosPhase.active;
  bool get hasFamilyAlert => _familyAlertId != null;

  // ---------- GPS helpers ----------
  static Future<GpsState> gpsState() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return GpsState.off;
      final p = await Geolocator.checkPermission();
      if (p == LocationPermission.deniedForever) return GpsState.deniedForever;
      if (p == LocationPermission.denied || p == LocationPermission.unableToDetermine) return GpsState.denied;
      return GpsState.ready;
    } catch (_) {
      return GpsState.off;
    }
  }

  static Future<void> fixGps(GpsState? s) async {
    try {
      if (s == GpsState.off) await Geolocator.openLocationSettings();
      if (s == GpsState.denied) await Geolocator.requestPermission();
      if (s == GpsState.deniedForever) await Geolocator.openAppSettings();
    } catch (_) {}
  }

  // Never prompts for permission: an emergency must not wait on a dialog.
  Future<_Fix> _quickFix() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return _Fix(null, 'Location is turned off on this device, so no location was sent.');
      }
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever ||
          perm == LocationPermission.unableToDetermine) {
        return _Fix(null, 'Location permission is not granted, so no location was sent.');
      }
      try {
        final p = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 8)),
        );
        return _Fix(p, 'Location obtained (accuracy about ${p.accuracy.round()} m).');
      } on TimeoutException {
        final last = kIsWeb ? null : await Geolocator.getLastKnownPosition();
        if (last != null) return _Fix(last, 'Using your last known location. It may be out of date.');
        return _Fix(null, 'Could not get a GPS fix in time, so no location was sent.');
      }
    } catch (_) {
      return _Fix(null, 'Location could not be read, so no location was sent.');
    }
  }

  // ---------- restore ----------
  Future<void> restore() async {
    _stopTracking();
    _poll?.cancel();
    _poll = null;
    info = null; error = null; notice = null; familyNote = null; locationNote = null;
    _familyId = null; _familyAlertId = null; stale = false;
    phase = SosPhase.loading;
    notifyListeners();
    try {
      final i = await SosApi.active();
      if (i != null) {
        info = i;
        phase = SosPhase.active;
        _onActive();
      } else {
        phase = SosPhase.idle;
      }
    } catch (e) {
      phase = SosPhase.idle;
      error = 'Could not check for an active SOS alert: ${SosApi.err(e)}';
    }
    notifyListeners();
  }

  void _onActive() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => refresh());
    if (info?.sharingActive == true) _startTracking();
  }

  // ---------- activation ----------
  Future<void> activate() async {
    if (_sending || phase == SosPhase.sending || phase == SosPhase.active) return;
    _sending = true;
    phase = SosPhase.sending;
    error = null; notice = null; familyNote = null; stale = false;
    notifyListeners();

    final fix = await _quickFix();
    locationNote = fix.note;
    final p = fix.position;

    FamilyAlertResult? fam;
    Object? famErr;
    final famF = SosApi.familyAlert(p?.latitude, p?.longitude, p?.accuracy).then<FamilyAlertResult?>((v) => v, onError: (Object e) {
      famErr = e;
      return null;
    });

    SosDispatchResult? d;
    Object? tErr;
    try {
      d = await SosApi.dispatch(p?.latitude, p?.longitude, p?.accuracy);
    } catch (e) {
      tErr = e;
    }
    fam = await famF;

    if (fam != null && !fam.noFamily) {
      _familyId = fam.familyId;
      _familyAlertId = fam.alertId;
      familyNote = 'Family alert created in-app for ${fam.notified} member${fam.notified == 1 ? '' : 's'}. Push delivery is not configured.';
    } else if (fam != null && fam.noFamily) {
      familyNote = 'You are not in a family, so no family alert was created.';
    } else if (famErr != null) {
      familyNote = 'Family alert failed: ${SosApi.err(famErr!)}';
    }

    if (tErr is ApiException && tErr.statusCode == 409) {
      // Already active (double tap, retry, or another device): show the existing alert.
      try {
        final i = await SosApi.active();
        if (i != null) {
          info = i;
          phase = SosPhase.active;
          _onActive();
        } else {
          phase = SosPhase.idle;
        }
      } catch (_) {
        phase = SosPhase.idle;
        error = 'You already have an active SOS alert, but it could not be loaded.';
      }
    } else if (tErr != null) {
      phase = SosPhase.idle;
      error = 'Your trusted contacts could NOT be alerted: ${SosApi.err(tErr)} Call 112 now.';
    } else if (d != null && d.noRecipients) {
      phase = SosPhase.noContacts;
    } else if (d != null && d.info != null) {
      info = d.info;
      phase = SosPhase.active;
      _onActive();
    } else {
      phase = SosPhase.idle;
      error = 'SOS result was not understood. Call 112 now.';
    }
    _sending = false;
    notifyListeners();
  }

  // ---------- live status ----------
  Future<void> refresh() async {
    final i = info;
    if (i == null) return;
    try {
      final fresh = await SosApi.detail(i.id);
      info = fresh;
      stale = false;
      if (!fresh.isActive) {
        _stopTracking();
        _poll?.cancel();
        _poll = null;
        if (phase == SosPhase.active) phase = SosPhase.ended;
      } else if (!fresh.sharingActive) {
        _stopTracking();
      }
    } catch (_) {
      stale = true;
    }
    notifyListeners();
  }

  // ---------- actions ----------
  Future<void> finish({required bool safe}) async {
    final i = info;
    if (i == null || busy) return;
    busy = true; error = null;
    notifyListeners();
    try {
      await SosApi.finish(i.id, safe: safe);
    } on ApiException catch (e) {
      if (e.statusCode != 409) {
        error = 'Could not end the alert: ${SosApi.err(e)} The alert is still active.';
        busy = false;
        notifyListeners();
        return;
      }
    } catch (e) {
      error = 'Could not end the alert: ${SosApi.err(e)} The alert is still active.';
      busy = false;
      notifyListeners();
      return;
    }
    _stopTracking();
    _poll?.cancel();
    _poll = null;
    await _resolveFamily();
    try {
      info = await SosApi.detail(i.id);
    } catch (_) {}
    phase = SosPhase.ended;
    busy = false;
    notifyListeners();
  }

  Future<void> stopSharing() async {
    final i = info;
    if (i == null || busy) return;
    busy = true; error = null;
    notifyListeners();
    try {
      await SosApi.stopSharing(i.id);
      _stopTracking();
      notice = 'Location sharing stopped. The link no longer works.';
      await refresh();
    } catch (e) {
      error = 'Could not stop sharing: ${SosApi.err(e)} Sharing may still be on.';
    }
    busy = false;
    notifyListeners();
  }

  Future<void> cancelFamily() async {
    if (busy) return;
    busy = true;
    notifyListeners();
    await _resolveFamily();
    busy = false;
    notifyListeners();
  }

  Future<void> _resolveFamily() async {
    final f = _familyId;
    final a = _familyAlertId;
    if (f == null || a == null) return;
    try {
      await SosApi.resolveFamilyAlert(f, a);
      _familyAlertId = null;
      familyNote = 'Family alert closed.';
    } catch (e) {
      familyNote = 'Could not close the family alert: ${SosApi.err(e)}';
    }
  }

  void dismiss() {
    phase = SosPhase.idle;
    info = null; error = null; notice = null; familyNote = null; locationNote = null;
    _familyId = null; _familyAlertId = null; stale = false;
    notifyListeners();
  }

  // ---------- location tracking (only while a sharing session is active) ----------
  LocationSettings _settings() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0,
        intervalDuration: const Duration(seconds: 15),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'FamSafe: sharing SOS location',
          notificationText: 'Your trusted contacts can see your location until you stop sharing or the link expires.',
          setOngoing: true,
        ),
      );
    }
    return const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 0);
  }

  Future<void> _startTracking() async {
    if (_sub != null) return;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        notice = 'Location is off, so your position cannot be updated.';
        notifyListeners();
        return;
      }
      final p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever || p == LocationPermission.unableToDetermine) {
        notice = 'Location permission is missing, so live updates are not running.';
        notifyListeners();
        return;
      }
      _sub = Geolocator.getPositionStream(locationSettings: _settings()).listen(
        (pos) => _onPos(pos),
        onError: (Object e) {
          notice = 'Live location updates stopped.';
          _stopTracking();
          notifyListeners();
        },
      );
    } catch (_) {}
  }

  void _stopTracking() {
    _sub?.cancel();
    _sub = null;
  }

  Future<void> _onPos(Position p) async {
    final i = info;
    if (i == null || !i.sharingActive) return;
    final now = DateTime.now();
    if (now.difference(_lastPost) < const Duration(seconds: 10)) return;
    _lastPost = now;
    try {
      await SosApi.sendLocation(i.id, p.latitude, p.longitude, p.accuracy);
      lastLocationSent = now;
      notifyListeners();
    } on ApiException catch (e) {
      if (e.statusCode == 410 || e.statusCode == 404 || e.statusCode == 409) {
        _stopTracking();
        await refresh();
      }
    } catch (_) {
      // offline: the next update will retry
    }
  }
}