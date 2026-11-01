import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../sos/sos_api.dart' show deliveryLabel;
import '../trusted/trusted_widgets.dart';
import 'journey_api.dart';

class JourneyHistoryScreen extends StatefulWidget {
  const JourneyHistoryScreen({super.key});
  @override
  State<JourneyHistoryScreen> createState() => _JourneyHistoryScreenState();
}

class _JourneyHistoryScreenState extends State<JourneyHistoryScreen> {
  bool _loading = true;
  String? _error;
  List<JourneyInfo> _items = [];
  final DateFormat _fmt = DateFormat('d MMM yyyy, h:mm a');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final h = await JourneyApi.history();
      if (mounted) setState(() => _items = h);
    } catch (e) {
      if (mounted) setState(() => _error = JourneyApi.err(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Color _color(String s) => s == 'completed' ? const Color(0xFF2E9E6B) : (s == 'cancelled' ? Colors.grey : const Color(0xFFE0A100));

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_error!, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: _load, child: const Text('Try again')),
        ]),
      );
    } else if (_items.isEmpty) {
      body = const Center(child: Text('No journeys yet.'));
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final j in _items)
              Card(
                color: trustedCard(context),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => JourneyDetailScreen(journeyId: j.id))),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text(j.displayTitle, style: const TextStyle(fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis)),
                        StatusPill(Icons.circle, statusLabel(j.status), _color(j.status)),
                      ]),
                      const SizedBox(height: 4),
                      Text('From: ${j.startName.isNotEmpty ? j.startName : (j.startLat != null ? '${j.startLat!.toStringAsFixed(4)}, ${j.startLng!.toStringAsFixed(4)}' : 'unknown')}',
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text('To: ${j.destName}', maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text('Started ${_fmt.format(j.startedAt)}'),
                      Text(j.endedAt == null ? 'Not ended' : 'Ended ${_fmt.format(j.endedAt!)}  \u00b7  ${formatDuration(j.duration!)}'),
                    ]),
                  ),
                ),
              ),
          ],
        ),
      );
    }
    return Scaffold(appBar: AppBar(title: const Text('Journey history')), body: body);
  }
}

class JourneyDetailScreen extends StatefulWidget {
  const JourneyDetailScreen({super.key, required this.journeyId});
  final String journeyId;
  @override
  State<JourneyDetailScreen> createState() => _JourneyDetailScreenState();
}

class _JourneyDetailScreenState extends State<JourneyDetailScreen> {
  JourneyDetail? _d;
  bool _loading = true;
  String? _error;
  final DateFormat _fmt = DateFormat('d MMM yyyy, h:mm a');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await JourneyApi.detail(widget.journeyId);
      if (mounted) setState(() => _d = d);
    } catch (e) {
      if (mounted) setState(() => _error = JourneyApi.err(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    final d = _d;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null || d == null) {
      body = Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_error ?? 'Could not load this journey.', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: _load, child: const Text('Try again')),
        ]),
      );
    } else {
      final j = d.journey;
      final tt = Theme.of(context).textTheme;
      body = ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          color: trustedCard(context),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(j.displayTitle, style: tt.titleLarge),
              const SizedBox(height: 8),
              Text('Status: ${statusLabel(j.status)}'),
              if (j.code.isNotEmpty) SelectableText('Journey ID: ${j.code}'),
              const SizedBox(height: 8),
              Text('From: ${j.startName.isNotEmpty ? j.startName : (j.startLat != null ? '${j.startLat!.toStringAsFixed(5)}, ${j.startLng!.toStringAsFixed(5)}' : 'unknown')}'),
              Text('To: ${j.destName}'),
              const SizedBox(height: 8),
              Text('Started: ${_fmt.format(j.startedAt)}'),
              Text('Expected arrival: ${_fmt.format(j.expectedArrival)}'),
              Text(j.endedAt == null ? 'Ended: not ended' : 'Ended: ${_fmt.format(j.endedAt!)}'),
              if (j.duration != null) Text('Duration: ${formatDuration(j.duration!)}'),
              if (j.routeDistanceM != null) Text('Planned route: ${formatDistance(j.routeDistanceM)} (routing service estimate)'),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          color: trustedCard(context),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Shared with', style: tt.titleSmall),
              if (d.contacts.isEmpty) const Text('Nobody.'),
              for (final c in d.contacts) Text('${c.name}: ${c.status == 'active' ? 'following' : (c.status == 'revoked' ? 'access revoked' : 'ended')}'),
              const SizedBox(height: 12),
              Text('Messages to contacts', style: tt.titleSmall),
              if (d.notes.isEmpty) const Text('None.'),
              for (final n in d.notes) Text('${n.contactName}: ${notificationLabel(n.type)} (${deliveryLabel(n.status)})'),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Only you can see this record. ${d.pointCount} route point(s) are kept for a limited time (7 days by default) and are then deleted '
          'automatically. Routes are never shown publicly.',
          style: tt.bodySmall,
        ),
      ]);
    }
    return Scaffold(appBar: AppBar(title: const Text('Journey details')), body: body);
  }
}