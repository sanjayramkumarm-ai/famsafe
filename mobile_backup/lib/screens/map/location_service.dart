import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

class LocationService {
  StreamSubscription<Position>? _sub;

Future<bool> requestPermission(BuildContext context) async {
    // Explain WHY before asking (transparency requirement)
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Location access'),
        content: const Text(
          'FamSafe uses your location to share it with family members YOU choose. '
          'Foreground access keeps the map live while the app is open; background access '
          'lets journeys and safe-place alerts work when the app is closed. '
          'You can pause sharing at any time from the Map screen.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not now')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Continue')),
        ],
      ),
    );
    if (ok != true) return false;

var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      return false; // show permission-denied UI, never bypass
    }
    return true;
  }

Future<Position> getCurrentLocation() => Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high);

Stream<Position> streamLocation() {
    const settings = LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 25);
    final stream = Geolocator.getPositionStream(locationSettings: settings);
    _sub = stream.listen((_) {});
    return stream;
  }

void stop() => _sub?.cancel();
}
