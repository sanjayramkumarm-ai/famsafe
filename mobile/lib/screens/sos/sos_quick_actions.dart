import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/location_service.dart';
import '../trusted/trusted_api.dart';
import '../trusted/trusted_contacts_screen.dart';

/// Call / message your trusted contacts using THIS phone's dialer and SMS app.
/// Nothing is sent silently: the dialer or message app opens ready to go, and you press Call / Send.
class SosQuickActions extends StatefulWidget {
  const SosQuickActions({super.key});
  @override
  State<SosQuickActions> createState() => _SosQuickActionsState();
}

class _SosQuickActionsState extends State<SosQuickActions> {
  bool _loading = true;
  String? _error;
  List<TrustedContact> _people = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final list = (await TrustedApi.list()).where((c) => c.receiveSos).toList()
        ..sort((a, b) => a.priority.compareTo(b.priority));
      // The list only has masked numbers; fetch each contact's full number.
      final full = await Future.wait(list.map((c) => TrustedApi.get(c.id)));
      if (mounted) setState(() { _people = full; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = TrustedApi.err(e); });
    }
  }

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating));
  }

  Future<void> _call(TrustedContact c) async {
    final n = c.phoneNumber;
    if (n == null || n.isEmpty) return;
    bool ok = false;
    try { ok = await launchUrl(Uri.parse('tel:$n')); } catch (_) {}
    if (!ok) _snack('Could not open the phone dialer on this device.');
  }

  Future<String> _body() async {
    var loc = '';
    try {
      final p = await LocationService().getCurrentLocation().timeout(const Duration(seconds: 8));
      loc = ' My location: https://maps.google.com/?q=${p.latitude},${p.longitude}';
    } catch (_) {}
    return 'EMERGENCY: I need help.$loc (sent from FamSafe)';
  }

  Future<void> _sms(List<TrustedContact> who) async {
    final nums = who.map((c) => c.phoneNumber).whereType<String>().where((n) => n.isNotEmpty).toList();
    if (nums.isEmpty) return;
    final body = await _body();
    bool ok = false;
    try { ok = await launchUrl(Uri.parse('sms:${nums.join(',')}?body=${Uri.encodeComponent(body)}')); } catch (_) {}
    if (!ok) _snack('Could not open the messages app on this device.');
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    Widget body;
    if (_loading) {
      body = const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()));
    } else if (_error != null) {
      body = Column(children: [
        Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        TextButton(onPressed: _load, child: const Text('Try again')),
      ]);
    } else if (_people.isEmpty) {
      body = Column(children: [
        const Text('No trusted contacts with SOS alerts turned on yet.', textAlign: TextAlign.center),
        const SizedBox(height: 8),
        FilledButton.tonal(
          onPressed: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const TrustedContactsScreen()));
            if (mounted) _load();
          },
          child: const Text('Add a trusted contact'),
        ),
      ]);
    } else {
      final first = _people.first;
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
          onPressed: () => _call(first),
          icon: const Icon(Icons.call),
          label: Text('Call ${first.name}'),
        ),
        const SizedBox(height: 8),
        FilledButton.tonalIcon(
          onPressed: () => _sms(_people),
          icon: const Icon(Icons.sms),
          label: Text(_people.length == 1 ? 'Message ${first.name}' : 'Message everyone (${_people.length})'),
        ),
        const SizedBox(height: 8),
        ..._people.map((c) => ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(c.name),
              subtitle: Text('${c.relationship}  \u00b7  priority ${c.priority}'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(tooltip: 'Call ${c.name}', onPressed: () => _call(c), icon: const Icon(Icons.call)),
                IconButton(tooltip: 'Message ${c.name}', onPressed: () => _sms([c]), icon: const Icon(Icons.sms_outlined)),
              ]),
            )),
        Text('Opens your phone\'s dialer or messages app. You press Call or Send.', textAlign: TextAlign.center, style: tt.bodySmall),
      ]);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Card(child: Padding(padding: const EdgeInsets.all(14), child: body)),
      ),
    );
  }
}