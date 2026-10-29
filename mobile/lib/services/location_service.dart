import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

class LocationService {
  StreamSubscription<Position>? _sub;

  Future<bool> requestPermission(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Location access'),
        content: const Text(
          'FamSafe uses your location to share it with family members YOU choose. '
          'You can pause sharing at any time from the Map screen.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not now')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Continue')),
        ],
      ),
    );
    if (ok != true) return false;

    final serviceOn = await Geolocator.isLocationServiceEnabled();
    if (!serviceOn) return false;

    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      return false;
    }
    return true;
  }

  Future<Position> getCurrentLocation() => Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );

  Stream<Position> streamLocation() {
    const settings = LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 25);
    final stream = Geolocator.getPositionStream(locationSettings: settings).asBroadcastStream();
    _sub?.cancel();
    _sub = stream.listen((_) {});
    return stream;
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
  }
}