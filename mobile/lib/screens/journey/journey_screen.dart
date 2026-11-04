import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import '../../services/device_location.dart';
import '../family/family_api.dart' show FamilyApi;
import '../trusted/trusted_api.dart';
import '../trusted/trusted_contacts_screen.dart';
import '../trusted/trusted_widgets.dart';
import 'journey_active_view.dart';
import 'journey_api.dart';
import 'journey_controller.dart';
import 'journey_history_screen.dart';
import 'journey_widgets.dart';

const _kRed = Color(0xFFE53935);
const _kAmber = Color(0xFFE0A100);

class JourneyScreen extends StatefulWidget {
  const JourneyScreen({super.key});
  @override
  State<JourneyScreen> createState() => _JourneyScreenState();
}

class _GpsHelp {
  _GpsHelp(this.msg, this.label, this.action);
  final String msg;
  final String? label;
  final Future<void> Function()? action;
}

class _JourneyScreenState extends State<JourneyScreen> {
  final JourneyController c = JourneyController.instance;
  final _title = TextEditingController();
  final _q = TextEditingController();
  final DateFormat _fmt = DateFormat('d MMM, h:mm a');
  Timer? _debounce;

  LocResult? _loc;
  bool _locating = false;
  String? _startName;

  List<Place> _suggestions = [];
  bool _searching = false;
  String? _searchError;
  Place? _dest;

  List<RouteOption> _routes = [];
  int _sel = 0;
  bool _routing = false;
  String? _routeError;

  DateTime? _arrival;
  bool _arrivalEdited = false;

  List<TrustedContact> _contacts = [];
  bool _contactsLoading = true;
  String? _contactsError;
  final Set<String> _picked = {};

  List<JourneyInfo> _history = [];
  bool _starting = false;
  bool _shareFamily = true;
  bool _inFamily = false;
  String? _familyName;
  String? _error;
  JPhase? _lastPhase;

  @override
  void initState() {
    super.initState();
    _lastPhase = c.phase;
    c.addListener(_onC);
    _locate();
    _loadFamily();
    _loadContacts();
    _loadHistory();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    c.removeListener(_onC);
    _title.dispose();
    _q.dispose();
    super.dispose();
  }

  void _onC() {
    if (!mounted) return;
    if (_lastPhase == JPhase.active && c.phase == JPhase.idle) _loadHistory();
    _lastPhase = c.phase;
    setState(() {});
  }

  // ---------- location ----------
  Future<void> _locate() async {
    if (_locating) return;
    setState(() => _locating = true);
    final r = await DeviceLocation.get();
    if (!mounted) return;
    setState(() {
      _loc = r;
      _locating = false;
    });
    final p = r.position;
    if (p != null) {
      _reverse(p);
      if (_dest != null && _routes.isEmpty) _fetchRoute();
    }
  }

  Future<void> _reverse(Position p) async {
    try {
      final n = await JourneyApi.reverse(p.latitude, p.longitude);
      if (mounted) setState(() => _startName = n);
    } catch (_) {}
  }

  _GpsHelp _gpsHelp(LocResult r) {
    switch (r.status) {
      case LocStatus.serviceOff:
        return _GpsHelp('Location is turned off on this phone.', 'Turn on location', () async => Geolocator.openLocationSettings().then((_) {}));
      case LocStatus.deniedForever:
        return _GpsHelp('Location permission is blocked for FamSafe.', 'Open app settings', () async => Geolocator.openAppSettings().then((_) {}));
      case LocStatus.denied:
        return _GpsHelp('FamSafe needs location permission to plan and track a journey.', 'Allow location', _locate);
      case LocStatus.timeout:
        return _GpsHelp('No GPS fix yet. Move near a window or outdoors.', 'Try again', _locate);
      case LocStatus.manifestMissing:
        return _GpsHelp('Location permission is missing from this build. Stop the app and run flutter run again.', null, null);
      default:
        return _GpsHelp('Could not get your location.', 'Try again', _locate);
    }
  }

  // ---------- destination search ----------
  void _onQuery(String v) {
    _debounce?.cancel();
    if (_dest != null && v != _dest!.name) {
      setState(() {
        _dest = null;
        _routes = [];
        _routeError = null;
      });
    }
    if (v.trim().length < 3) {
      setState(() {
        _suggestions = [];
        _searchError = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 800), () => _search(v.trim()));
  }

  Future<void> _search(String q) async {
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final r = await JourneyApi.search(q);
      if (mounted) setState(() => _suggestions = r);
    } catch (e) {
      if (mounted) setState(() => _searchError = JourneyApi.err(e));
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _choose(Place p) async {
    setState(() {
      _dest = p;
      _q.text = p.name;
      _suggestions = [];
      _routes = [];
      _routeError = null;
    });
    await _fetchRoute();
  }

  void _clearDest() {
    _q.clear();
    setState(() {
      _dest = null;
      _suggestions = [];
      _routes = [];
      _routeError = null;
      _sel = 0;
    });
  }

  // ---------- route ----------
  Future<void> _fetchRoute() async {
    final p = _loc?.position;
    final d = _dest;
    if (d == null) return;
    if (p == null) {
      setState(() => _routeError = 'Waiting for your GPS location before a route can be calculated.');
      return;
    }
    setState(() {
      _routing = true;
      _routeError = null;
    });
    try {
      final r = await JourneyApi.route(LatLng(p.latitude, p.longitude), d.point);
      if (!mounted) return;
      setState(() {
        _routes = r;
        _sel = 0;
        if (r.isNotEmpty && !_arrivalEdited) _arrival = _defaultArrival(r.first);
        if (r.isEmpty) _routeError = 'No route was found.';
      });
    } catch (e) {
      if (mounted) setState(() => _routeError = JourneyApi.err(e));
    } finally {
      if (mounted) setState(() => _routing = false);
    }
  }

  // Travel time from the router plus a 15 minute buffer, rounded up to 5 minutes.
  DateTime _defaultArrival(RouteOption r) {
    final t = DateTime.now().add(Duration(seconds: r.durationS.round())).add(const Duration(minutes: 15));
    final m = (t.minute / 5).ceil() * 5;
    return DateTime(t.year, t.month, t.day, t.hour).add(Duration(minutes: m));
  }

  Future<void> _pickArrival() async {
    final base = _arrival ?? DateTime.now().add(const Duration(hours: 1));
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(base));
    if (t == null) return;
    final now = DateTime.now();
    var d = DateTime(now.year, now.month, now.day, t.hour, t.minute);
    if (!d.isAfter(now.add(const Duration(minutes: 1)))) d = d.add(const Duration(days: 1));
    setState(() {
      _arrival = d;
      _arrivalEdited = true;
    });
  }

  // ---------- contacts and history ----------
  Future<void> _loadContacts() async {
    setState(() {
      _contactsLoading = true;
      _contactsError = null;
    });
    try {
      final l = await TrustedApi.list();
      if (mounted) setState(() => _contacts = l);
    } catch (e) {
      if (mounted) setState(() => _contactsError = TrustedApi.err(e));
    } finally {
      if (mounted) setState(() => _contactsLoading = false);
    }
  }

  Future<void> _loadHistory() async {
    try {
      final h = await JourneyApi.history();
      if (mounted) setState(() => _history = h);
    } catch (_) {}
  }

  // ---------- start ----------
  String? _validate() {
    if (_loc?.position == null) return 'Your GPS location is not available yet. Fix the location notice above first.';
    if (_dest == null) return 'Choose a destination first.';
    final a = _arrival;
    if (a == null) return 'Set your expected arrival time.';
    if (!a.isAfter(DateTime.now().add(const Duration(minutes: 1)))) return 'Expected arrival must be in the future.';
    return null;
  }

  Future<bool> _consent() async {
    var agreed = false;
    final names = _contacts.where((x) => _picked.contains(x.id)).map((x) => x.name).toList();
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Share this journey?'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('FamSafe will use your phone GPS while this journey is active and keep your latest position on the server.'),
              const SizedBox(height: 8),
              Text(names.isEmpty
                  ? (_inFamily && _shareFamily ? 'No trusted contacts are selected.' : 'No trusted contacts are selected, so nobody else will see this journey.')
                  : 'These contacts get a text message and a temporary link showing your destination, start, latest location, expected arrival and status: ${names.join(', ')}.'),
              const SizedBox(height: 8),
              const Text('Sharing stops and links stop working when you end or cancel the journey. You can stop sharing at any time.'),
              const SizedBox(height: 8),
              if (_inFamily && _shareFamily) ...[
                Text('Your family ($_familyName) will get a message when you start, arrive or are late. They cannot see your position on the map.'),
                const SizedBox(height: 8),
              ],
              const Text('On Android a notification stays visible while tracking. On the web, tracking only works while this tab stays open.'),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: agreed,
                onChanged: (v) => setD(() => agreed = v ?? false),
                title: const Text('I agree to share this journey'),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
            FilledButton(onPressed: agreed ? () => Navigator.pop(ctx, true) : null, child: const Text('Start journey')),
          ],
        ),
      ),
    );
    return r == true;
  }

  Future<void> _start() async {
    final v = _validate();
    if (v != null) {
      setState(() => _error = v);
      return;
    }
    if (!await _consent()) return;
    setState(() {
      _starting = true;
      _error = null;
    });
    final p = _loc!.position!;
    final d = _dest!;
    final route = _routes.isNotEmpty ? _routes[_sel] : null;
    final err = await c.start({
      'title': _title.text.trim(),
      'startName': _startName ?? '',
      'start': {'latitude': p.latitude, 'longitude': p.longitude, 'accuracy': p.accuracy},
      'destinationName': d.name,
      'destination': {'latitude': d.lat, 'longitude': d.lng},
      'expectedArrival': _arrival!.toUtc().toIso8601String(),
      'contactIds': _picked.toList(),
      'consent': true,
      'shareWithFamily': _inFamily && _shareFamily,
      'routeDistanceM': route?.distanceM,
      'routeDurationS': route?.durationS,
    }, route: route?.points ?? const []);
    if (!mounted) return;
    setState(() {
      _starting = false;
      _error = err;
    });
  }

  // ---------- build ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Journey'),
        actions: [
          IconButton(
            tooltip: 'Journey history',
            icon: const Icon(Icons.history),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const JourneyHistoryScreen())),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: switch (c.phase) {
              JPhase.loading => const Center(child: CircularProgressIndicator()),
              JPhase.active => const JourneyActiveView(),
              _ => _planner(),
            },
          ),
        ),
      ),
    );
  }

  Future<void> _loadFamily() async {
    try {
      final d = await FamilyApi.mine();
      final f = d['family'];
      if (!mounted) return;
      setState(() {
        _inFamily = f is Map;
        _familyName = f is Map ? '${f['name']}' : null;
      });
    } catch (_) {}
  }

  Widget _section(IconData icon, String title, Widget child, {Widget? trailing}) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Card(
      color: trustedCard(context),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 19, color: cs.primary),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: tt.titleSmall?.copyWith(fontWeight: FontWeight.bold))),
            if (trailing != null) trailing,
          ]),
          const SizedBox(height: 12),
          child,
        ]),
      ),
    );
  }

  Widget _stat(IconData icon, String label, String value) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: cs.primary),
          const SizedBox(height: 6),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
    );
  }

  Widget _planner() {
    final p = _loc?.position;
    final me = p == null ? null : LatLng(p.latitude, p.longitude);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final busy = _starting || c.phase == JPhase.starting;
    final famOn = _inFamily && _shareFamily;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (c.endedSummary != null)
          InfoBanner(c.endedSummary!, const Color(0xFF2E9E6B), Icons.check_circle_outline,
              actions: [TextButton(onPressed: c.clearEnded, child: const Text('Dismiss'))]),
        if (c.error != null) InfoBanner(c.error!, _kRed, Icons.error_outline),
        if (_error != null) InfoBanner(_error!, _kRed, Icons.error_outline),
        Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [cs.primary.withValues(alpha: 0.35), cs.secondary.withValues(alpha: 0.2)],
            ),
            border: Border.all(color: cs.primary.withValues(alpha: 0.35)),
          ),
          child: Row(children: [
            Icon(Icons.alt_route_rounded, size: 38, color: cs.primary),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Plan a safe journey', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                Text('Your family gets a message when you start and arrive, and is told if you do not arrive.', style: tt.bodySmall),
              ]),
            ),
          ]),
        ),
        _section(Icons.my_location_rounded, 'Starting point', _locationBody(p),
            trailing: IconButton(visualDensity: VisualDensity.compact, tooltip: 'Refresh location', onPressed: _locate, icon: const Icon(Icons.refresh_rounded))),
        _section(Icons.flag_rounded, 'Destination', _destinationBody(tt)),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: JourneyMap(
            me: me,
            dest: _dest?.point,
            routes: _routes.map((r) => r.points).toList(),
            selected: _sel,
            height: 240,
            fitKey: '${_dest?.id}|$_sel|${_routes.length}|${me != null}',
          ),
        ),
        _section(Icons.route_rounded, 'Route', _routeBody(tt)),
        _section(Icons.schedule_rounded, 'Expected arrival', _arrivalBody(tt)),
        _section(Icons.groups_rounded, 'Who can follow you', _shareBody(cs, tt)),
        _section(
          Icons.edit_note_rounded,
          'Journey name (optional)',
          TextField(
            controller: _title,
            maxLength: 60,
            decoration: const InputDecoration(hintText: 'e.g. Going to college', border: OutlineInputBorder(), prefixIcon: Icon(Icons.label_outline)),
          ),
        ),
        FilledButton.icon(
          onPressed: busy ? null : _start,
          icon: busy
              ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.play_arrow_rounded),
          label: const Text('Start journey'),
        ),
        const SizedBox(height: 8),
        Text(
          famOn
              ? 'Your family gets a message when you start and end. You confirm sharing before anything starts.'
              : 'You confirm sharing before anything starts. If you do not confirm arrival, the people you chose are told after a grace period. That is not an emergency alert.',
          textAlign: TextAlign.center,
          style: tt.bodySmall,
        ),
        const SizedBox(height: 16),
        _section(Icons.history_rounded, 'Previous journeys', _historyBody(tt),
            trailing: TextButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const JourneyHistoryScreen())),
              child: const Text('View all'),
            )),
      ],
    );
  }

  Widget _locationBody(Position? p) {
    final r = _loc;
    if (_locating && p == null) {
      return const Row(children: [
        SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
        SizedBox(width: 12),
        Text('Finding your location...'),
      ]);
    }
    if (p == null && r != null) {
      final h = _gpsHelp(r);
      return Row(children: [
        const Icon(Icons.gps_off, color: _kRed),
        const SizedBox(width: 10),
        Expanded(child: Text(h.msg)),
        if (h.label != null) TextButton(onPressed: h.action, child: Text(h.label!)),
      ]);
    }
    if (p != null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_startName ?? '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}', maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text('GPS accuracy about ${p.accuracy.round()} m${p.accuracy > 100 ? ' (low: move outdoors for a better fix)' : ''}',
            style: Theme.of(context).textTheme.bodySmall),
      ]);
    }
    return const Text('Location not checked yet.');
  }

  Widget _destinationBody(TextTheme tt) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(
        controller: _q,
        onChanged: _onQuery,
        decoration: InputDecoration(
          hintText: 'Search a place or address',
          border: const OutlineInputBorder(),
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _searching
              ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
              : (_q.text.isNotEmpty ? IconButton(tooltip: 'Change destination', icon: const Icon(Icons.close), onPressed: _clearDest) : null),
        ),
      ),
      if (_searchError != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: InfoBanner(_searchError!, _kRed, Icons.cloud_off,
              actions: [TextButton(onPressed: () => _search(_q.text.trim()), child: const Text('Try again'))]),
        ),
      if (_suggestions.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(children: [
            for (final s in _suggestions)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.place_outlined),
                title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(s.address, maxLines: 2, overflow: TextOverflow.ellipsis),
                onTap: () => _choose(s),
              ),
          ]),
        )
      else if (!_searching && _searchError == null && _dest == null && _q.text.trim().length >= 3)
        Padding(padding: const EdgeInsets.only(top: 8), child: Text('No places found yet. Try a fuller name or address.', style: tt.bodySmall)),
      if (_dest != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.check_circle, size: 18, color: Color(0xFF2E9E6B)),
            const SizedBox(width: 8),
            Expanded(child: Text(_dest!.address.isNotEmpty ? _dest!.address : _dest!.name, style: tt.bodySmall)),
          ]),
        ),
    ]);
  }

  Widget _routeBody(TextTheme tt) {
    if (_dest == null) return Text('Choose a destination to see the route, distance and travel time.', style: tt.bodySmall);
    if (_routing) {
      return const Row(children: [
        SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
        SizedBox(width: 12),
        Text('Calculating route...'),
      ]);
    }
    if (_routeError != null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_routeError!, style: const TextStyle(color: _kRed)),
        const SizedBox(height: 4),
        Text('You can still start without a route. Distance and travel time will then show as unavailable.', style: tt.bodySmall),
        TextButton(onPressed: _fetchRoute, child: const Text('Try again')),
      ]);
    }
    if (_routes.isEmpty) return TextButton(onPressed: _fetchRoute, child: const Text('Calculate route'));
    final r = _routes[_sel];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        _stat(Icons.straighten_rounded, 'Distance', formatDistance(r.distanceM)),
        const SizedBox(width: 10),
        _stat(Icons.timer_outlined, 'Travel time', formatDuration(Duration(seconds: r.durationS.round()))),
      ]),
      if (_routes.length > 1) ...[
        const SizedBox(height: 10),
        Wrap(spacing: 8, children: [
          for (var i = 0; i < _routes.length; i++)
            ChoiceChip(
              label: Text('Route ${i + 1}'),
              selected: _sel == i,
              onSelected: (_) => setState(() {
                _sel = i;
                if (!_arrivalEdited) _arrival = _defaultArrival(_routes[i]);
              }),
            ),
        ]),
      ],
      const SizedBox(height: 8),
      Text('Estimates do not include live traffic.', style: tt.bodySmall),
    ]);
  }

  Widget _arrivalBody(TextTheme tt) => Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_arrival == null ? 'Not set' : _fmt.format(_arrival!), style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            if (_routes.isNotEmpty && !_arrivalEdited && _arrival != null) Text('Route time plus a 15 minute buffer', style: tt.bodySmall),
          ]),
        ),
        FilledButton.tonal(onPressed: _pickArrival, child: const Text('Set time')),
      ]);

  Widget _shareBody(ColorScheme cs, TextTheme tt) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (_inFamily)
        Container(
          decoration: BoxDecoration(
            color: cs.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: cs.primary.withValues(alpha: 0.3)),
          ),
          child: SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            secondary: Icon(Icons.family_restroom_rounded, color: cs.primary),
            title: Text('Share with ${_familyName ?? 'my family'}'),
            subtitle: const Text('Family members get a message when you start, arrive or are late'),
            value: _shareFamily,
            onChanged: (v) => setState(() => _shareFamily = v),
          ),
        )
      else
        Text('Join or create a family so family members can follow your journey live.', style: tt.bodySmall),
      const SizedBox(height: 14),
      Text('Trusted contacts (text message with a temporary link)', style: tt.labelLarge),
      const SizedBox(height: 6),
      _contactsBody(),
    ]);
  }

  Widget _contactsBody() {
    if (_contactsLoading) return const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator()));
    if (_contactsError != null) {
      return Column(children: [
        Text(_contactsError!, style: const TextStyle(color: _kRed)),
        TextButton(onPressed: _loadContacts, child: const Text('Try again')),
      ]);
    }
    if (_contacts.isEmpty) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('You have no trusted contacts yet.'),
        const SizedBox(height: 8),
        FilledButton.tonal(
          onPressed: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const TrustedContactsScreen()));
            _loadContacts();
          },
          child: const Text('Add a trusted contact'),
        ),
      ]);
    }
    return Column(children: [
      for (final t in _contacts)
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _picked.contains(t.id),
          onChanged: t.verified
              ? (v) => setState(() {
                    if (v == true) {
                      _picked.add(t.id);
                    } else {
                      _picked.remove(t.id);
                    }
                  })
              : null,
          title: Text(t.name),
          subtitle: Text(t.verified ? '${t.relationship}  \u00b7  ${t.phoneMasked}' : 'Not verified: verify this number first'),
        ),
    ]);
  }

  Widget _historyBody(TextTheme tt) {
    if (_history.isEmpty) return Text('No journeys yet.', style: tt.bodySmall);
    return Column(children: [
      for (final h in _history.take(3))
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(h.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(_fmt.format(h.startedAt)),
          trailing: Text(statusLabel(h.status)),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => JourneyDetailScreen(journeyId: h.id))),
        ),
    ]);
  }
}