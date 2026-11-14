import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

class LocationService {
  static const _store = FlutterSecureStorage();
  StreamSubscription<Position>? _sub;

  Future<bool> _asked(String k) async {
    try {
      return await _store.read(key: k) == '1';
    } catch (_) {
      return false;
    }
  }

  Future<void> _markAsked(String k) async {
    try {
      await _store.write(key: k, value: '1');
    } catch (_) {}
  }

  Future<bool> _confirm(BuildContext c, String title, String body, String yes) async {
    final r = await showDialog<bool>(
      context: c,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(yes)),
        ],
      ),
    );
    return r == true;
  }

  Future<bool> requestPermission(BuildContext context) async {
    final ok = await _confirm(
      context,
      'Location access',
      'FamSafe uses your location to share it with family members YOU choose. '
          'While sharing is on, a notification stays visible so sharing continues when your screen is locked. '
          'You can stop sharing at any time from the Map screen.',
      'Continue',
    );
    if (!ok) return false;

    if (!await Geolocator.isLocationServiceEnabled()) return false;

    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      return false;
    }

    // Android 13+: without this the sharing notification is hidden.
    try {
      if (!await Permission.notification.isGranted) await Permission.notification.request();
    } catch (_) {}

    if (context.mounted) await _optionalExtras(context);
    return true;
  }

  // Asked once. Sharing works without them, but they make it more reliable.
  Future<void> _optionalExtras(BuildContext context) async {
    try {
      final p = await Geolocator.checkPermission();
      if (p != LocationPermission.always && !await _asked('asked_bg')) {
        await _markAsked('asked_bg');
        if (context.mounted &&
            await _confirm(
              context,
              'Keep sharing after a restart',
              'Sharing keeps working with the screen locked while the notification is showing. '
                  'To resume automatically after Android closes the app, choose "Allow all the time" on the next screen.',
              'Continue',
            )) {
          await Permission.locationAlways.request();
        }
      }
      if (context.mounted && !await _asked('asked_batt')) {
        await _markAsked('asked_batt');
        if (await Permission.ignoreBatteryOptimizations.isDenied &&
            context.mounted &&
            await _confirm(
              context,
              'Allow background running',
              'Some phones (Xiaomi, Oppo, Vivo, Samsung and others) stop apps in the background to save battery. '
                  'Allow FamSafe to run without restrictions so live sharing is not cut off. '
                  'On Xiaomi also turn on Autostart for FamSafe in the phone settings.',
              'Allow',
            )) {
          await Permission.ignoreBatteryOptimizations.request();
        }
      }
    } catch (_) {}
  }

  /// Fast fix for the map: medium accuracy, never waits more than 10 s.
  Future<Position> getQuickLocation() async {
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 10)),
      );
    } on TimeoutException {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) return last;
      rethrow;
    }
  }

  Future<Position> getCurrentLocation() => Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );

  LocationSettings _settings() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 25,
        intervalDuration: const Duration(seconds: 10),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'FamSafe: sharing your location',
          notificationText: 'Your family can see where you are. Turn off sharing on the Map screen to stop.',
          setOngoing: true,
        ),
      );
    }
    return const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 25);
  }

  Stream<Position> streamLocation() {
    final stream = Geolocator.getPositionStream(locationSettings: _settings()).asBroadcastStream();
    _sub?.cancel();
    _sub = stream.listen((_) {});
    return stream;
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
  }
}