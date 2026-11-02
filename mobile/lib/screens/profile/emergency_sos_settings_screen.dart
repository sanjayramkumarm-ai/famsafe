import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/app_info.dart';
import '../trusted/trusted_api.dart';
import '../trusted/trusted_widgets.dart';
import 'contact_actions.dart';
import 'settings_widgets.dart';
import 'sos_prefs.dart';
import 'sos_settings_api.dart';

class EmergencySosSettingsScreen extends StatefulWidget {
  const EmergencySosSettingsScreen({super.key});
  @override
  State<EmergencySosSettingsScreen> createState() => _EmergencySosSettingsScreenState();
}

class _EmergencySosSettingsScreenState extends State<EmergencySosSettingsScreen> {
  bool _loading = true, _busy = false;
  String? _error;
  SosServerSettings _server = SosServerSettings(false, 60);
  List<TrustedContact> _contacts = [];
  String _method = SosPrefs.methodConfirm;
  int _countdown = 5;
  bool _sound = true;

  static const _minuteOptions = [15, 30, 60, 120, 360, 720];

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _minutesLabel(int m) => m < 60 ? '$m min' : '${m ~/ 60} h';

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final method = await SosPrefs.method();
    final cd = await SosPrefs.countdown();
    final snd = await SosPrefs.sound();
    try {
      final s = await SosSettingsApi.get();
      final c = await TrustedApi.list();
      if (!mounted) return;
      setState(() {
        _server = s;
        _contacts = c;
        _method = method;
        _countdown = cd;
        _sound = snd;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _method = method;
        _countdown = cd;
        _sound = snd;
        _loading = false;
        _error = TrustedApi.err(e);
      });
    }
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
        ],
      ),
    );
    return r == true;
  }

  Future<void> _saveServer({bool? share, int? minutes}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final s = await SosSettingsApi.save(share: share, minutes: minutes);
      if (!mounted) return;
      setState(() => _server = s);
      showSnack(context, 'SOS settings saved');
    } catch (e) {
      if (mounted) showSnack(context, TrustedApi.err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setShare(bool v) async {
    final ok = await _confirm(
      v ? 'Share location during SOS?' : 'Stop sharing location during SOS?',
      v
          ? 'When you start an SOS, your trusted contacts receive a temporary link to your live location for ${_minutesLabel(_server.linkMinutes)}.'
          : 'Your contacts will still be alerted, but they will not get a link to your location.',
      v ? 'Turn on' : 'Turn off',
    );
    if (ok && mounted) await _saveServer(share: v);
  }

  Future<void> _setMinutes(int m) async {
    if (m == _server.linkMinutes) return;
    final ok = await _confirm('Change link duration?',
        'The location link in an SOS will work for ${_minutesLabel(m)}.', 'Change');
    if (ok && mounted) await _saveServer(minutes: m);
  }

  Future<void> _toggleContact(TrustedContact c, bool v) async {
    if (_busy) return;
    if (!v) {
      final others = _contacts.where((x) => x.id != c.id && x.receiveSos).length;
      if (others == 0) {
        final ok = await _confirm('No one will be alerted',
            'If you turn off ${c.name}, no trusted contact will receive your SOS alerts.', 'Turn off');
        if (!ok || !mounted) return;
      }
    }
    setState(() => _busy = true);
    try {
      final updated = await TrustedApi.update(c.id, {'receiveSosAlerts': v});
      if (!mounted) return;
      setState(() => _contacts = [for (final x in _contacts) x.id == c.id ? updated : x]);
    } catch (e) {
      if (mounted) showSnack(context, TrustedApi.err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setMethod(String v) async {
    if (v == _method) return;
    final ok = await _confirm('Change SOS activation?',
        v == SosPrefs.methodHold ? 'SOS will start by pressing and holding the button.' : 'SOS will start with a tap followed by a countdown.',
        'Change');
    if (!ok) return;
    await SosPrefs.setMethod(v);
    if (mounted) setState(() => _method = v);
  }

  Future<void> _setCountdown(int v) async {
    await SosPrefs.setCountdown(v);
    if (mounted) setState(() => _countdown = v);
  }

  Future<void> _setSound(bool v) async {
    await SosPrefs.setSound(v);
    if (mounted) setState(() => _sound = v);
  }

  void _test() {
    final names = _contacts.where((c) => c.receiveSos).map((c) => c.name).toList();
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _TestDialog(seconds: _countdown, names: names, share: _server.shareLocation, minutes: _minutesLabel(_server.linkMinutes)),
    );
  }

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Text(t, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Emergency SOS Settings')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_busy) const Padding(padding: EdgeInsets.only(bottom: 8), child: LinearProgressIndicator()),
                      if (_error != null)
                        Card(
                          color: trustedCard(context),
                          child: ListTile(
                            leading: Icon(Icons.cloud_off_rounded, color: cs.error),
                            title: Text(_error!),
                            trailing: TextButton(onPressed: _load, child: const Text('Retry')),
                          ),
                        ),
                      Card(
                        color: trustedCard(context),
                        child: ListTile(
                          leading: Icon(Icons.call_outlined, color: cs.error),
                          title: Text('Call ${AppInfo.emergencyNumber}'),
                          subtitle: const Text('Opens your dialer. FamSafe does not call emergency services for you.'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => openEmergencyDialer(context),
                        ),
                      ),

                      _title('What happens when you start SOS'),
                      const InfoRow(Icons.sms_outlined, 'Your contacts are alerted', 'FamSafe sends an alert to the trusted contacts who are switched on below.'),
                      const InfoRow(Icons.share_location_outlined, 'Location link (optional)', 'Only if you allow it below, contacts get a temporary link to your location.'),
                      const InfoRow(Icons.local_police_outlined, 'No police or ambulance', 'FamSafe does not contact emergency services. Call 112 yourself.'),

                      if (_error == null) ...[
                        _title('Location during SOS'),
                        Card(
                          color: trustedCard(context),
                          child: Column(children: [
                            SwitchListTile(
                              secondary: const Icon(Icons.location_on_outlined),
                              title: const Text('Share my location during SOS'),
                              subtitle: const Text('Contacts get a temporary link to your live location.'),
                              value: _server.shareLocation,
                              onChanged: _busy ? null : _setShare,
                            ),
                            if (_server.shareLocation)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('Link works for', style: tt.bodyMedium),
                                  const SizedBox(height: 8),
                                  Wrap(spacing: 8, runSpacing: 4, children: [
                                    for (final m in _minuteOptions)
                                      ChoiceChip(
                                        label: Text(_minutesLabel(m)),
                                        selected: _server.linkMinutes == m,
                                        onSelected: _busy ? null : (_) => _setMinutes(m),
                                      ),
                                  ]),
                                ]),
                              ),
                          ]),
                        ),

                        _title('Who receives SOS alerts'),
                        Card(
                          color: trustedCard(context),
                          clipBehavior: Clip.antiAlias,
                          child: _contacts.isEmpty
                              ? const ListTile(
                                  leading: Icon(Icons.people_outline),
                                  title: Text('No trusted contacts yet'),
                                  subtitle: Text('Add contacts in Settings > Trusted Contacts. Without them, nobody is alerted.'),
                                )
                              : Column(children: [
                                  for (final c in _contacts)
                                    SwitchListTile(
                                      secondary: Icon(c.verified ? Icons.verified_outlined : Icons.person_outline),
                                      title: Text(c.name),
                                      subtitle: Text('${c.relationship} - ${c.phoneMasked} - ${c.verified ? 'Verified' : 'Not verified'}'),
                                      value: c.receiveSos,
                                      onChanged: _busy ? null : (v) => _toggleContact(c, v),
                                    ),
                                ]),
                        ),
                      ],

                      _title('Activation (saved on this phone)'),
                      Card(
                        color: trustedCard(context),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('Start SOS by', style: tt.bodyMedium),
                            const SizedBox(height: 8),
                            SegmentedButton<String>(
                              segments: const [
                                ButtonSegment(value: SosPrefs.methodConfirm, label: Text('Tap + countdown')),
                                ButtonSegment(value: SosPrefs.methodHold, label: Text('Press and hold')),
                              ],
                              selected: {_method},
                              onSelectionChanged: (s) => _setMethod(s.first),
                            ),
                            const SizedBox(height: 16),
                            Text('Countdown before sending', style: tt.bodyMedium),
                            const SizedBox(height: 8),
                            SegmentedButton<int>(
                              segments: const [
                                ButtonSegment(value: 3, label: Text('3 s')),
                                ButtonSegment(value: 5, label: Text('5 s')),
                                ButtonSegment(value: 10, label: Text('10 s')),
                              ],
                              selected: {_countdown},
                              onSelectionChanged: (s) => _setCountdown(s.first),
                            ),
                            const SizedBox(height: 8),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Emergency sound'),
                              subtitle: const Text('Play a sound during the countdown'),
                              value: _sound,
                              onChanged: _setSound,
                            ),
                            Text('These choices are stored on this phone. The SOS button will follow them once it is connected to these settings.', style: tt.bodySmall),
                          ]),
                        ),
                      ),

                      _title('Test'),
                      Card(
                        color: trustedCard(context),
                        child: ListTile(
                          leading: const Icon(Icons.science_outlined),
                          title: const Text('Test SOS'),
                          subtitle: const Text('Practice only. Nothing is sent to anyone.'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: _test,
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

class _TestDialog extends StatefulWidget {
  const _TestDialog({required this.seconds, required this.names, required this.share, required this.minutes});
  final int seconds;
  final List<String> names;
  final bool share;
  final String minutes;
  @override
  State<_TestDialog> createState() => _TestDialogState();
}

class _TestDialogState extends State<_TestDialog> {
  late int _left = widget.seconds;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_left <= 1) {
        t.cancel();
        if (mounted) setState(() => _left = 0);
      } else if (mounted) {
        setState(() => _left--);
      }
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final done = _left == 0;
    return AlertDialog(
      title: const Text('TEST - nothing is sent'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(done ? 'Countdown finished.' : 'Real SOS would send in $_left...'),
        const SizedBox(height: 12),
        Text(widget.names.isEmpty ? 'A real SOS would alert nobody, because no contact is switched on.' : 'A real SOS would alert:'),
        for (final n in widget.names) Text('\u2022 $n'),
        const SizedBox(height: 12),
        Text(widget.share ? 'It would include a location link for ${widget.minutes}.' : 'It would not include your location.'),
        const SizedBox(height: 12),
        const Text('No message was sent and no one was contacted.'),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(done ? 'Done' : 'Cancel test'))],
    );
  }
}