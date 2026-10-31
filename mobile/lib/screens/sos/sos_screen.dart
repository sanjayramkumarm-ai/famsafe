import 'dart:async';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../services/location_service.dart';
import '../trusted/trusted_sos_panel.dart';
import 'sos_quick_actions.dart';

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
  String? _familyId;
  bool _sending = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startHold() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 50), (t) {
      if (!mounted) { t.cancel(); return; }
      setState(() => _holdProgress += 50 / 3000); // 3 seconds
      if (_holdProgress >= 1) {
        t.cancel();
        _trigger();
      }
    });
  }

  void _cancelHold() {
    _timer?.cancel();
    if (mounted) setState(() => _holdProgress = 0);
  }

  Future<void> _trigger() async {
    if (_sending) return;
    setState(() { _sending = true; _status = 'Getting your location...'; });
    double? lat, lng, acc;
    try {
      final pos = await LocationService().getCurrentLocation();
      lat = pos.latitude; lng = pos.longitude; acc = pos.accuracy;
    } catch (_) {}

    // Trusted contacts: runs alongside the family alert (test mode unless the server is in live mode).
    TrustedSos.dispatch(lat: lat, lng: lng, acc: acc);

    try {
      final fam = await ApiService.instance.get('/api/families/mine');
      final familyId = fam['family']?['_id']?.toString();
      if (familyId == null) {
        if (mounted) {
          setState(() => _status = 'You are not in a family, so no family alert was created. '
              'Use the buttons below to call or message your trusted contacts.');
        }
        return;
      }
      _familyId = familyId;
      final res = await ApiService.instance.post('/api/emergencies?familyId=$familyId',
          data: {'familyId': familyId, 'latitude': lat, 'longitude': lng, 'accuracy': acc});
      if (!mounted) return;
      setState(() {
        _alertId = res['alert']?['_id']?.toString();
        _status = res['pushConfigured'] == true
            ? 'Emergency alert sent to ${res['notifiedCount']} family members.'
            : 'Alert created in-app for ${res['notifiedCount']} family members. '
              'Push delivery is not configured, so they see it in the Alerts tab.';
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _status = 'Family alert failed: ${e.message}');
    } catch (_) {
      if (mounted) setState(() => _status = 'Could not reach the server. Use the buttons below to call or message.');
    } finally {
      if (mounted) setState(() { _sending = false; _holdProgress = 0; });
    }
  }

  Future<void> _cancelAlert() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Cancel this alert?'),
        content: const Text('Only do this if it was triggered by mistake.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep it')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Cancel alert')),
        ],
      ),
    );
    if (ok != true || _alertId == null) return;
    try {
      await ApiService.instance.post('/api/emergencies/$_alertId/resolve?familyId=$_familyId',
          data: {'familyId': _familyId});
      final t = TrustedSos.state.value;
      if (t.dispatch?.alertId != null && !t.cancelled) await TrustedSos.cancel();
      if (mounted) setState(() { _status = 'Alert cancelled.'; _alertId = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() => _status = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Emergency SOS')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            children: [
              GestureDetector(
                onLongPressStart: (_) => _startHold(),
                onLongPressEnd: (_) => _cancelHold(),
                child: Container(
                  width: 190, height: 190,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.red.withValues(alpha: 0.9),
                    boxShadow: [BoxShadow(color: Colors.red.withValues(alpha: 0.4), blurRadius: 30, spreadRadius: 5)],
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 190, height: 190,
                        child: CircularProgressIndicator(value: _holdProgress.clamp(0.0, 1.0), color: Colors.white, strokeWidth: 6),
                      ),
                      const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.sos, color: Colors.white, size: 56),
                        Text('HOLD TO SEND SOS', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        Text('3 seconds', style: TextStyle(color: Colors.white70)),
                      ]),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              if (_sending)
                const CircularProgressIndicator()
              else if (_status != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(children: [
                    Text(_status!, textAlign: TextAlign.center),
                    if (_alertId != null)
                      TextButton(onPressed: _cancelAlert, child: const Text('Was this an accident? Cancel the alert')),
                  ]),
                ),
              const SosQuickActions(),
              const TrustedSosPanel(),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}