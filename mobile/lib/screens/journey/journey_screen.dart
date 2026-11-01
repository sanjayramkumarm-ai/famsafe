import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import '../../services/device_location.dart';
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
  String? _error;
  JPhase? _lastPhase;

  @override
  void initState() {
    super.initState();
    _lastPhase = c.phase;
    c.addListener(_onC);
    _locate();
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
                  ? 'No trusted contacts are selected, so nobody else will see this journey.'
                  : 'These contacts get a text message and a temporary link showing your destination, start, latest location, expected arrival and status: ${names.join(', ')}.'),
              const SizedBox(height: 8),
              const Text('Sharing stops and links stop working when you end or cancel the journey. You can stop sharing at any time.'),
              const SizedBox(height: 8),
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

  Widget _planner() {
    final p = _loc?.position;
    final me = p == null ? null : LatLng(p.latitude, p.longitude);
    final tt = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (c.endedSummary != null)
          InfoBanner(c.endedSummary!, const Color(0xFF2E9E6B), Icons.check_circle_outline,
              actions: [TextButton(onPressed: c.clearEnded, child: const Text('Dismiss'))]),
        if (c.error != null) InfoBanner(c.error!, _kRed, Icons.error_outline),
        if (_error != null) InfoBanner(_error!, _kRed, Icons.error_outline),
        TextField(
          controller: _title,
          maxLength: 60,
          decoration: const InputDecoration(labelText: 'Journey title (optional)', border: OutlineInputBorder(), prefixIcon: Icon(Icons.label_outline)),
        ),
        const SizedBox(height: 4),
        _locationCard(p),
        const SizedBox(height: 12),
        TextField(
          controller: _q,
          onChanged: _onQuery,
          decoration: InputDecoration(
            labelText: 'Where are you going?',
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
          Card(
            child: Column(children: [
              for (final s in _suggestions)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.place_outlined),
                  title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(s.address, maxLines: 2, overflow: TextOverflow.ellipsis),
                  onTap: () => _choose(s),
                ),
            ]),
          )
        else if (!_searching && _searchError == null && _dest == null && _q.text.trim().length >= 3)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text('No places found yet. Try a fuller name or address.', style: tt.bodySmall)),
        const SizedBox(height: 12),
        JourneyMap(
          me: me,
          dest: _dest?.point,
          routes: _routes.map((r) => r.points).toList(),
          selected: _sel,
          fitKey: '${_dest?.id}|$_sel|${_routes.length}|${me != null}',
        ),
        const SizedBox(height: 12),
        _routeCard(),
        const SizedBox(height: 12),
        _arrivalCard(),
        const SizedBox(height: 12),
        _contactsCard(),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: (_starting || c.phase == JPhase.starting) ? null : _start,
          icon: (_starting || c.phase == JPhase.starting)
              ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.play_arrow_rounded),
          label: const Text('Start Journey'),
        ),
        const SizedBox(height: 8),
        Text(
          'You will be asked to confirm sharing before anything starts. If you do not confirm arrival, the contacts you choose are '
          'told after a grace period. That is not an emergency alert.',
          textAlign: TextAlign.center,
          style: tt.bodySmall,
        ),
        const SizedBox(height: 20),
        _historyCard(),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _locationCard(Position? p) {
    final r = _loc;
    Widget body;
    if (_locating && p == null) {
      body = const Row(children: [
        SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
        SizedBox(width: 12),
        Text('Finding your location...'),
      ]);
    } else if (p == null && r != null) {
      final h = _gpsHelp(r);
      body = Row(children: [
        const Icon(Icons.gps_off, color: _kRed),
        const SizedBox(width: 10),
        Expanded(child: Text(h.msg)),
        if (h.label != null) TextButton(onPressed: h.action, child: Text(h.label!)),
      ]);
    } else if (p != null) {
      body = Row(children: [
        const Icon(Icons.my_location, color: Colors.blue),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Current location', style: TextStyle(fontWeight: FontWeight.bold)),
            Text(_startName ?? '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}', maxLines: 2, overflow: TextOverflow.ellipsis),
            Text('GPS accuracy about ${p.accuracy.round()} m${p.accuracy > 100 ? ' (low: move outdoors for a better fix)' : ''}',
                style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
        IconButton(tooltip: 'Refresh location', onPressed: _locate, icon: const Icon(Icons.refresh)),
      ]);
    } else {
      body = const Text('Location not checked yet.');
    }
    return Card(color: trustedCard(context), child: Padding(padding: const EdgeInsets.all(14), child: body));
  }

  Widget _routeCard() {
    final tt = Theme.of(context).textTheme;
    Widget body;
    if (_dest == null) {
      body = Text('Choose a destination to see the route, distance and travel time.', style: tt.bodySmall);
    } else if (_routing) {
      body = const Row(children: [
        SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
        SizedBox(width: 12),
        Text('Calculating route...'),
      ]);
    } else if (_routeError != null) {
      body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_routeError!, style: const TextStyle(color: _kRed)),
        const SizedBox(height: 4),
        Text('You can still start without a route. Distance and travel time will then show as unavailable.', style: tt.bodySmall),
        TextButton(onPressed: _fetchRoute, child: const Text('Try again')),
      ]);
    } else if (_routes.isEmpty) {
      body = TextButton(onPressed: _fetchRoute, child: const Text('Calculate route'));
    } else {
      body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, children: [
          for (var i = 0; i < _routes.length; i++)
            ChoiceChip(
              label: Text('Route ${i + 1}: ${formatDistance(_routes[i].distanceM)}, ${formatDuration(Duration(seconds: _routes[i].durationS.round()))}'),
              selected: _sel == i,
              onSelected: (_) => setState(() {
                _sel = i;
                if (!_arrivalEdited) _arrival = _defaultArrival(_routes[i]);
              }),
            ),
        ]),
        const SizedBox(height: 6),
        Text('Distance and travel time come from the routing service. They do not include live traffic.', style: tt.bodySmall),
      ]);
    }
    return Card(color: trustedCard(context), child: Padding(padding: const EdgeInsets.all(14), child: body));
  }

  Widget _arrivalCard() => Card(
        color: trustedCard(context),
        child: ListTile(
          leading: const Icon(Icons.schedule),
          title: const Text('Expected arrival'),
          subtitle: Text(_arrival == null
              ? 'Not set'
              : '${_fmt.format(_arrival!)}${_routes.isNotEmpty && !_arrivalEdited ? '  (route time plus 15 min buffer)' : ''}'),
          trailing: TextButton(onPressed: _pickArrival, child: const Text('Set time')),
        ),
      );

  Widget _contactsCard() {
    Widget body;
    if (_contactsLoading) {
      body = const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator()));
    } else if (_contactsError != null) {
      body = Column(children: [
        Text(_contactsError!, style: const TextStyle(color: _kRed)),
        TextButton(onPressed: _loadContacts, child: const Text('Try again')),
      ]);
    } else if (_contacts.isEmpty) {
      body = Column(children: [
        const Text('You have no trusted contacts yet. Without any, nobody else sees this journey.'),
        const SizedBox(height: 8),
        FilledButton.tonal(
          onPressed: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const TrustedContactsScreen()));
            _loadContacts();
          },
          child: const Text('Add a trusted contact'),
        ),
      ]);
    } else {
      body = Column(children: [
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
    return Card(
      color: trustedCard(context),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Share with trusted contacts', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          body,
        ]),
      ),
    );
  }

  Widget _historyCard() {
    final tt = Theme.of(context).textTheme;
    return Card(
      color: trustedCard(context),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('Previous journeys', style: tt.titleSmall)),
            TextButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const JourneyHistoryScreen())),
              child: const Text('View all'),
            ),
          ]),
          if (_history.isEmpty)
            Text('No journeys yet.', style: tt.bodySmall)
          else
            for (final h in _history.take(3))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(h.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(_fmt.format(h.startedAt)),
                trailing: Text(statusLabel(h.status)),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => JourneyDetailScreen(journeyId: h.id))),
              ),
        ]),
      ),
    );
  }
}