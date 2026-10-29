import 'package:flutter/material.dart';
import '../../services/api_service.dart';

class JourneyScreen extends StatefulWidget {
  const JourneyScreen({super.key});
  @override
  State<JourneyScreen> createState() => _JourneyScreenState();
}

class _JourneyScreenState extends State<JourneyScreen> {
  final _destName = TextEditingController();
  DateTime _eta = DateTime.now().add(const Duration(minutes: 45));
  Map<String, dynamic>? _journey;
  bool _busy = false;

@override
  void initState() { super.initState(); _loadActive(); }

Future<void> _loadActive() async {
    try {
      final fam = await ApiService.instance.get('/api/families/mine');
      final familyId = fam['family']?['_id'];
      if (familyId == null) return;
      // fetch family check-ins screen pattern; here we keep a simple local state:
      setState(() => _journeyId ??= null);
      _familyId = familyId;
    } catch (_) {}
  }

String? _familyId;
  String? _journeyId;

Future<void> _start() async {
    if (_destName.text.trim().isEmpty) {
      _snack('Enter a destination'); return;
    }
    setState(() => _busy = true);
    try {
      final res = await ApiService.instance.post('/api/journeys/$_familyId', data: {
        'destinationName': _destName.text.trim(),
        'destination': {'latitude': 0, 'longitude': 0}, // set from map picker in polish pass
        'expectedArrival': _eta.toIso8601String(),
        'selectedContactIds': [],
      });
      setState(() => _journey = res['journey']);
      _journeyId = res['journey']['_id'];
    } on ApiException catch (e) { _snack(e.message); }
    finally { setState(() => _busy = false); }
  }

Future<void> _action(String suffix) async {
    if (_journeyId == null) return;
    setState(() => _busy = true);
    try {
      await ApiService.instance.post('/api/journeys/$_journeyId/$suffix');
      setState(() { _journey = null; _journeyId = null; _destName.clear(); });
      _snack(suffix == 'complete' ? 'Journey completed ✔' : 'Checked in ✔');
    } on ApiException catch (e) { _snack(e.message); }
    finally { setState(() => _busy = false); }
  }

void _snack(String msg) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

Future<void> _pickEta() async {
    final d = await showDatePicker(context: context,
        initialDate: _eta, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 1)));
    if (d == null) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_eta));
    if (t == null) return;
    setState(() => _eta = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

@override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Journey Safety')),
      body: _busy && _journeyId == null
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(24),
              child: _journey == null
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.route, size: 64),
                        const SizedBox(height: 8),
                        const Text('Let your family know when to expect you.',
                            textAlign: TextAlign.center),
                        const SizedBox(height: 24),
                        TextField(controller: _destName,
                            decoration: const InputDecoration(
                                labelText: 'Where are you going?',
                                border: OutlineInputBorder())),
                        const SizedBox(height: 16),
                        OutlinedButton(
                          onPressed: _pickEta,
                          child: Text('Arrival time: '
                              '${_eta.hour.toString().padLeft(2, '0')}:${_eta.minute.toString().padLeft(2, '0')}')),
                        const SizedBox(height: 24),
                        SizedBox(width: double.infinity,
                          child: FilledButton(
                            onPressed: _busy ? null : _start,
                            child: _busy
                                ? const SizedBox(height: 18, width: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2))
                                : const Text('Start Journey'))),
                        const SizedBox(height: 8),
                        const Text(
                          'If you do not check in after your arrival time, '
                          'your trusted contacts get a "missed check-in" notice.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12)),
                      ],
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.travel_explore, size: 64, color: Colors.teal),
                        const SizedBox(height: 8),
                        Text('To ${_journey!['destinationName']}',
                            style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 24),
                        SizedBox(width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _busy ? null : () => _action('check-in'),
                            icon: const Icon(Icons.check),
                            label: const Text('I have arrived — check in'))),
                        const SizedBox(height: 12),
                        SizedBox(width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _busy ? null : () => _action('complete'),
                            icon: const Icon(Icons.flag),
                            label: const Text('End journey'))),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: () => Navigator.pushNamed(context, '/sos'),
                          icon: const Icon(Icons.sos, color: Colors.red),
                          label: const Text('Trigger SOS', style: TextStyle(color: Colors.red))),
                      ],
                    ),
            ),
    );
  }
}
