import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';

enum LocStatus { ok, serviceOff, denied, deniedForever, timeout, manifestMissing, error }

class LocResult {
  final LocStatus status;
  final Position? position;
  final String? detail;
  const LocResult(this.status, {this.position, this.detail});
}

class DeviceLocation {
  /// Instant but possibly old position. Used only to move the camera early.
  static Future<Position?> lastKnown() async {
    if (kIsWeb) return null;
    try {
      return await Geolocator.getLastKnownPosition();
    } catch (_) {
      return null;
    }
  }

  /// Real device position: checks services and permission, then tries GPS,
  /// then falls back to network location if GPS gives no fix in time.
  static Future<LocResult> get() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const LocResult(LocStatus.serviceOff);
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.deniedForever) {
        return const LocResult(LocStatus.deniedForever);
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.unableToDetermine) {
        return const LocResult(LocStatus.denied);
      }
      try {
        final p = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 20),
          ),
        );
        return LocResult(LocStatus.ok, position: p);
      } on TimeoutException {
        final p = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.low,
            timeLimit: Duration(seconds: 15),
          ),
        );
        return LocResult(LocStatus.ok, position: p);
      }
    } on TimeoutException {
      return const LocResult(LocStatus.timeout);
    } on LocationServiceDisabledException {
      return const LocResult(LocStatus.serviceOff);
    } on PermissionDeniedException {
      return const LocResult(LocStatus.denied);
    } on PermissionDefinitionsNotFoundException {
      return const LocResult(LocStatus.manifestMissing);
    } catch (e) {
      return LocResult(LocStatus.error, detail: e.runtimeType.toString());
    }
  }
}