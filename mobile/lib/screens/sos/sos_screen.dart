import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../trusted/trusted_api.dart';
import '../trusted/trusted_contacts_screen.dart';
import 'sos_api.dart';
import 'sos_controller.dart';
import 'sos_quick_actions.dart';

const _kRed = Color(0xFFE53935);
const _kAmber = Color(0xFFE0A100);
const _kGreen = Color(0xFF2E9E6B);

Color _deliveryColor(String s) {
  switch (s) {
    case 'delivered':
      return _kGreen;
    case 'sent':
    case 'queued':
      return _kAmber;
    case 'sandbox':
      return Colors.grey;
    default:
      return _kRed;
  }
}

IconData _deliveryIcon(String s) {
  switch (s) {
    case 'delivered':
      return Icons.check_circle;
    case 'sent':
      return Icons.schedule_send;
    case 'sandbox':
      return Icons.science_outlined;
    case 'queued':
      return Icons.hourglass_top;
    default:
      return Icons.error;
  }
}

class SosScreen extends StatefulWidget {
  const SosScreen({super.key});
  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  final SosController c = SosController.instance;
  final DateFormat _fmt = DateFormat('d MMM, h:mm a');
  Timer? _count;
  int _left = 0;
  GpsState? _gps;
  int? _verified;
  String? _mode;
  List<SosAlertInfo> _history = [];

  bool get _counting => _left > 0;
  String _t(DateTime? d) => d == null ? 'unknown' : _fmt.format(d);

  @override
  void initState() {
    super.initState();
    c.addListener(_onChange);
    _loadIdle();
  }

  @override
  void dispose() {
    _count?.cancel();
    c.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  Future<void> _loadIdle() async {
    final g = await SosController.gpsState();
    if (mounted) setState(() => _gps = g);
    try {
      final l = await TrustedApi.list();
      if (mounted) setState(() => _verified = l.where((x) => x.verified && x.receiveSos).length);
    } catch (_) {
      if (mounted) setState(() => _verified = null);
    }
    try {
      final p = await TrustedApi.providerStatus();
      if (mounted) setState(() => _mode = p.mode);
    } catch (_) {}
    try {
      final h = await SosApi.history();
      if (mounted) setState(() => _history = h);
    } catch (_) {}
  }

  // ---------- countdown ----------
  void _startCountdown() {
    if (c.phase != SosPhase.idle || _counting) return;
    setState(() => _left = 5);
    _count = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_left <= 1) {
        _fire();
      } else {
        setState(() => _left--);
      }
    });
  }

  void _cancelCountdown() {
    _count?.cancel();
    setState(() => _left = 0);
  }

  void _fire() {
    _count?.cancel();
    setState(() => _left = 0);
    c.activate();
  }

  // ---------- helpers ----------
  Future<void> _dial() async {
    var ok = false;
    try {
      ok = await launchUrl(Uri(scheme: 'tel', path: '112'));
    } catch (_) {}
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open the dialer. Please dial 112 manually.')));
    }
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Back')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
        ],
      ),
    );
    return r == true;
  }

  Future<void> _end({required bool safe}) async {
    final ok = safe
        ? await _confirm('End the alert?', 'Your contacts will be told you are safe, and your location link will stop working.', 'I am safe')
        : await _confirm('Cancel this alert?', 'Only do this if it was sent by mistake. Your contacts will be told it was cancelled, and the location link will stop working.', 'Cancel alert');
    if (ok) await c.finish(safe: safe);
  }

  Widget _banner(String text, Color color, IconData icon, {Widget? action}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withValues(alpha: 0.5)),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: color),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
            if (action != null) action,
          ]),
        ),
      );

  Widget _line(IconData icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ]),
      );

  Widget _call112() => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _kRed, foregroundColor: Colors.white),
              onPressed: _dial,
              icon: const Icon(Icons.call),
              label: const Text('Emergency call 112'),
            ),
            const SizedBox(height: 8),
            Text(
              'Opens your phone dialer with 112 filled in. You press Call. Calling 112 is separate from notifying your '
              'trusted contacts, and FamSafe does not contact police or emergency services for you.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ]),
        ),
      );

  Widget _testBanner() => _banner(
        'TEST MODE: SOS messages are recorded but NOT sent to anyone. In a real emergency, call 112 yourself.',
        _kAmber,
        Icons.science_outlined,
      );

  // ---------- build ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Emergency SOS'),
        actions: [
          if (c.phase == SosPhase.active) IconButton(tooltip: 'Refresh', onPressed: c.refresh, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: switch (c.phase) {
              SosPhase.loading => const Center(child: CircularProgressIndicator()),
              SosPhase.sending => _sending(),
              SosPhase.active => _active(),
              SosPhase.ended => _ended(),
              SosPhase.noContacts => _noContacts(),
              SosPhase.idle => _idle(),
            },
          ),
        ),
      ),
    );
  }

  // ---------- idle ----------
  Widget _idle() {
    final tt = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: _loadIdle,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (c.error != null)
            _banner(c.error!, _kRed, Icons.error_outline, action: TextButton(onPressed: c.restore, child: const Text('Check again'))),
          if (_mode != null && _mode != 'live') _testBanner(),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _gpsTile()),
            const SizedBox(width: 12),
            Expanded(child: _contactsTile()),
          ]),
          const SizedBox(height: 24),
          Center(child: _counting ? _countdown() : _sosButton()),
          const SizedBox(height: 12),
          Text(
            _counting
                ? 'Tap Send now to skip the countdown, or Cancel if this was a mistake.'
                : 'Tap SOS. A 5-second countdown starts so a stray tap can be cancelled. You can send immediately from the countdown.',
            textAlign: TextAlign.center,
            style: tt.bodySmall,
          ),
          const SizedBox(height: 20),
          _call112(),
          const SizedBox(height: 12),
          const Center(child: SosQuickActions()),
          const SizedBox(height: 12),
          _historyCard(),
          if (kIsWeb) ...[
            const SizedBox(height: 12),
            _banner(
              'Web limitation: browsers only send location updates while this tab is open and the screen is on. '
              'For live tracking that continues in the background, use the Android app.',
              Colors.blueGrey,
              Icons.info_outline,
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _tile(IconData icon, Color color, String title, String sub, VoidCallback? onTap) => Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, color: color),
              const SizedBox(height: 8),
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 2),
              Text(sub, style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
        ),
      );

  Widget _gpsTile() {
    switch (_gps) {
      case GpsState.ready:
        return _tile(Icons.gps_fixed, _kGreen, 'GPS ready', 'Location will be captured', null);
      case GpsState.off:
        return _tile(Icons.gps_off, _kRed, 'Location is off', 'Tap to turn on', () async {
          await SosController.fixGps(_gps);
          _loadIdle();
        });
      case GpsState.denied:
        return _tile(Icons.location_disabled, _kAmber, 'Permission needed', 'Tap to allow', () async {
          await SosController.fixGps(_gps);
          _loadIdle();
        });
      case GpsState.deniedForever:
        return _tile(Icons.location_disabled, _kRed, 'Permission blocked', 'Tap to open settings', () async {
          await SosController.fixGps(_gps);
          _loadIdle();
        });
      case null:
        return _tile(Icons.gps_not_fixed, Colors.grey, 'Checking GPS...', '', null);
    }
  }

  Widget _contactsTile() {
    final n = _verified;
    final ok = n != null && n > 0;
    return _tile(
      ok ? Icons.verified_user : Icons.person_add_alt_1,
      ok ? _kGreen : _kAmber,
      n == null ? 'Contacts unknown' : (ok ? '$n verified contact${n == 1 ? '' : 's'}' : 'No verified contacts'),
      n == null ? 'Could not load' : (ok ? 'Will be alerted' : 'Tap to add or verify'),
      () async {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => const TrustedContactsScreen()));
        _loadIdle();
      },
    );
  }

  Widget _sosButton() => Semantics(
        button: true,
        label: 'Send SOS',
        child: GestureDetector(
          onTap: _startCountdown,
          child: Container(
            width: 200,
            height: 200,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _kRed,
              boxShadow: [BoxShadow(color: _kRed.withValues(alpha: 0.45), blurRadius: 32, spreadRadius: 6)],
            ),
            child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.sos, color: Colors.white, size: 64),
              Text('SOS', style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.bold)),
              Text('Tap to start', style: TextStyle(color: Colors.white70)),
            ]),
          ),
        ),
      );

  Widget _countdown() => Column(children: [
        Container(
          width: 200,
          height: 200,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: _kRed, width: 6)),
          child: Text('$_left', style: const TextStyle(fontSize: 84, fontWeight: FontWeight.bold, color: _kRed)),
        ),
        const SizedBox(height: 12),
        const Text('Sending SOS...', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        SizedBox(
          width: 240,
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _kRed, foregroundColor: Colors.white),
            onPressed: _fire,
            child: const Text('Send now'),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(width: 240, child: OutlinedButton(onPressed: _cancelCountdown, child: const Text('Cancel'))),
      ]);

  Widget _historyCard() => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Recent SOS alerts', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 6),
            if (_history.isEmpty)
              Text('No SOS alerts yet.', style: Theme.of(context).textTheme.bodySmall)
            else
              ..._history.map((h) {
                final color = h.status == 'active' ? _kRed : (h.status == 'resolved' ? _kGreen : Colors.grey);
                final label = h.status == 'active' ? 'Active' : (h.status == 'resolved' ? 'Ended: safe' : 'Cancelled');
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.history, color: color),
                  title: Text(h.code),
                  subtitle: Text('${_t(h.createdAt)}${h.mode != 'live' ? '  \u00b7  test mode' : ''}'),
                  trailing: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
                );
              }),
          ]),
        ),
      );

  // ---------- sending ----------
  Widget _sending() => ListView(padding: const EdgeInsets.all(16), children: [
        const SizedBox(height: 40),
        const Center(child: CircularProgressIndicator(color: _kRed)),
        const SizedBox(height: 16),
        const Text('Sending your SOS...', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text('Getting your location and alerting your trusted contacts.', textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 24),
        _call112(),
      ]);

  // ---------- active ----------
  Widget _active() {
    final i = c.info!;
    final tt = Theme.of(context).textTheme;
    final rows = i.recipients.where((r) => r.kind == 'alert').toList();
    return RefreshIndicator(
      onRefresh: c.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (c.busy) const LinearProgressIndicator(),
          if (c.error != null) _banner(c.error!, _kRed, Icons.error_outline),
          if (c.notice != null) _banner(c.notice!, _kAmber, Icons.info_outline),
          if (c.stale) _banner('Could not refresh. The status below may be out of date.', _kAmber, Icons.cloud_off),
          if (i.mode != 'live') _testBanner(),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: _kRed, width: 1.5)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Row(children: [
                  Icon(Icons.sos, color: _kRed, size: 36),
                  SizedBox(width: 10),
                  Text('SOS ACTIVE', style: TextStyle(color: _kRed, fontSize: 22, fontWeight: FontWeight.bold)),
                ]),
                const SizedBox(height: 8),
                SelectableText('Alert ID: ${i.code}'),
                Text('Activated: ${_t(i.createdAt)}'),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Location', style: tt.titleSmall),
                const SizedBox(height: 6),
                _line(
                  i.locationAvailable ? Icons.gps_fixed : Icons.gps_off,
                  i.locationAvailable
                      ? 'A GPS location was captured when you pressed SOS.'
                      : 'No location could be obtained. ${c.locationNote ?? ''}',
                ),
                if (i.sharingActive) ...[
                  _line(Icons.share_location, 'Sharing live location with your trusted contacts until ${_t(i.sharingExpiresAt)}.'),
                  if (c.lastLocationSent != null) Text('Last update sent ${_t(c.lastLocationSent)}', style: tt.bodySmall),
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    onPressed: c.busy ? null : c.stopSharing,
                    icon: const Icon(Icons.location_off),
                    label: const Text('Stop sharing location'),
                  ),
                ] else
                  _line(
                    Icons.location_off,
                    'Your location is not being shared with trusted contacts. Sharing may be off in Trusted Contacts settings, '
                    'no location was available, you stopped it, or it expired.',
                  ),
                if (kIsWeb)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('Web: updates only continue while this tab stays open.', style: tt.bodySmall),
                  ),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Trusted contacts', style: tt.titleSmall),
                const SizedBox(height: 6),
                if (rows.isEmpty) const Text('No delivery records yet.'),
                ...rows.map((r) {
                  final color = _deliveryColor(r.status);
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      Icon(_deliveryIcon(r.status), size: 18, color: color),
                      const SizedBox(width: 8),
                      Expanded(child: Text(r.name, overflow: TextOverflow.ellipsis)),
                      const SizedBox(width: 8),
                      Flexible(child: Text(deliveryLabel(r.status), textAlign: TextAlign.end, style: TextStyle(fontSize: 12, color: color))),
                    ]),
                  );
                }),
                const SizedBox(height: 6),
                Text(
                  '"Sent" means the carrier accepted the message. Only "Delivered" is confirmed by the provider, and nobody is '
                  'confirmed to have read it. Try calling your contacts too.',
                  style: tt.bodySmall,
                ),
              ]),
            ),
          ),
          if (c.familyNote != null) ...[
            const SizedBox(height: 12),
            Card(child: Padding(padding: const EdgeInsets.all(14), child: Text(c.familyNote!))),
          ],
          const SizedBox(height: 12),
          _call112(),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: c.busy ? null : () => _end(safe: true),
            icon: const Icon(Icons.verified_user_outlined),
            label: const Text('I am safe: end alert'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: c.busy ? null : () => _end(safe: false),
            icon: const Icon(Icons.cancel_outlined),
            label: const Text('Cancel alert (sent by mistake)'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // ---------- ended ----------
  Widget _ended() {
    final i = c.info;
    final safe = i?.status == 'resolved';
    final notices = (i?.recipients ?? []).where((r) => r.kind == 'cancel').toList();
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (c.error != null) _banner(c.error!, _kRed, Icons.error_outline),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(safe ? Icons.verified_user : Icons.cancel_outlined, size: 40, color: safe ? _kGreen : Colors.grey),
            const SizedBox(height: 8),
            Text(safe ? 'Alert ended: you are safe' : 'Alert cancelled', style: Theme.of(context).textTheme.titleLarge),
            if (i != null) ...[
              const SizedBox(height: 6),
              Text('Alert ID: ${i.code}'),
              Text('Activated: ${_t(i.createdAt)}'),
              Text('Ended: ${_t(i.cancelledAt ?? i.resolvedAt)}'),
            ],
            const SizedBox(height: 8),
            const Text('Location sharing has stopped and the link no longer works. The alert is kept in your history.'),
          ]),
        ),
      ),
      if (notices.isNotEmpty) ...[
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Notice sent to contacts', style: Theme.of(context).textTheme.titleSmall),
              ...notices.map((r) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Expanded(child: Text(r.name)),
                      Text(deliveryLabel(r.status), style: TextStyle(fontSize: 12, color: _deliveryColor(r.status))),
                    ]),
                  )),
            ]),
          ),
        ),
      ],
      if (c.familyNote != null) ...[
        const SizedBox(height: 12),
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Text(c.familyNote!))),
      ],
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () {
          c.dismiss();
          _loadIdle();
        },
        child: const Text('Done'),
      ),
    ]);
  }

  // ---------- no verified contacts ----------
  Widget _noContacts() => ListView(padding: const EdgeInsets.all(16), children: [
        _banner(
          'No verified trusted contacts were notified. Nobody received an SOS message from FamSafe.',
          _kRed,
          Icons.warning_amber_rounded,
        ),
        if (c.locationNote != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(c.locationNote!)),
        if (c.familyNote != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(c.familyNote!)),
        _call112(),
        const SizedBox(height: 8),
        FilledButton.tonalIcon(
          onPressed: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const TrustedContactsScreen()));
            _loadIdle();
          },
          icon: const Icon(Icons.person_add_alt_1),
          label: const Text('Add or verify a trusted contact'),
        ),
        if (c.hasFamilyAlert) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: c.busy ? null : c.cancelFamily,
            icon: const Icon(Icons.cancel_outlined),
            label: const Text('Close the family alert'),
          ),
        ],
        const SizedBox(height: 8),
        TextButton(
          onPressed: () {
            c.dismiss();
            _loadIdle();
          },
          child: const Text('Back'),
        ),
      ]);
}