import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../../services/api_service.dart';
import '../../services/location_service.dart';

class SosScreen extends StatefulWidget {
  const SosScreen({super.key});
  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  double _holdProgress = 0;
  Timer? _timer;
  String? _status;
  String? _alertId;
  bool _sending = false;

void _startHold() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 50), (t) {
      setState(() => _holdProgress += 0.02);
      if (_holdProgress >= 1) { t.cancel(); _trigger(); }
    });
  }

void _cancelHold() {
    _timer?.cancel();
    setState(() => _holdProgress = 0);
  }

Future<void> _trigger() async {
    if (_sending) return;
    setState(() { _sending = true; _status = 'Getting your location…'; });
    double? lat, lng; double? acc;
    try {
      final pos = await LocationService().getCurrentLocation();
      lat = pos.latitude; lng = pos.longitude; acc = pos.accuracy;
    } catch (_) {
      _status = 'Location unavailable — alert will use your last shared location.';
    }
    try {
      final fam = await ApiService.instance.get('/api/families/mine');
      final familyId = fam['family']?['_id'];
      if (familyId == null) { _fail('You must be in a family first.'); return; }
      final res = await ApiService.instance.post('/api/emergencies',
          data: {'latitude': lat, 'longitude': lng, 'accuracy': acc});
      // Backend tells us honestly what was delivered — never assume success
      setState(() {
        _alertId = res['alert']?['_id'];
        _status = res['pushConfigured'] == true
            ? 'Emergency alert sent to ${res['notifiedCount']} members.'
            : 'Alert created in-app for ${res['notifiedCount']} members. '
              'Push delivery not configured — recipients see it in the Alerts tab.';
      });
    } on ApiException catch (e) { _fail(e.message); }
    finally { setState(() => _sending = false); }
  }

void _fail(String msg) => setState(() => _status = msg);

Future<void> _cancelAlert() async {
    final ok = await showDialog<bool>(context: context,
        builder: (c) => AlertDialog(
          title: const Text('Cancel this alert?'),
          content: const Text('This will mark the emergency as cancelled. '
              'Only do this if it was triggered by mistake.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep it')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Cancel alert')),
          ]));
    if (ok != true || _alertId == null) return;
    try {
      await ApiService.instance.post('/api/emergencies/$_alertId/resolve');
      setState(() { _status = 'Alert cancelled.'; _alertId = null; });
    } on ApiException catch (e) { _fail(e.message); }
  }

@override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Emergency SOS')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            GestureDetector(
              onLongPressStart: (_) => _startHold(),
              onLongPressEnd: (_) => _cancelHold(),
              child: Container(
                width: 200, height: 200,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.red.withValues(alpha: 0.9),
                  boxShadow: [BoxShadow(
                    color: Colors.red.withValues(alpha: 0.4), blurRadius: 30, spreadRadius: 5)]),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(value: _holdProgress.clamp(0, 1),
                      color: Colors.white, strokeWidth: 6),
                    Column(mainAxisAlignment: MainAxisAlignment.center, children: const [
                      Icon(Icons.sos, color: Colors.white, size: 56),
                      Text('HOLD TO SEND SOS',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      Text('3 seconds', style: TextStyle(color: Colors.white70)),
                    ]),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            if (_sending) const CircularProgressIndicator()
            else if (_status != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(children: [
                  Text(_status!, textAlign: TextAlign.center),
                  if (_alertId != null)
                    TextButton(onPressed: _cancelAlert,
                        child: const Text('Was this an accident? Cancel the alert')),
                ])),
          ],
        ),
      ),
    );
  }
}
