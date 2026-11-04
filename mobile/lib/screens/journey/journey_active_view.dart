import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import '../sos/sos_api.dart' show deliveryLabel;
import '../trusted/trusted_widgets.dart';
import 'journey_api.dart';
import 'journey_controller.dart';
import 'journey_widgets.dart';

const _kRed = Color(0xFFE53935);
const _kAmber = Color(0xFFE0A100);
const _kGreen = Color(0xFF2E9E6B);

class JourneyActiveView extends StatefulWidget {
  const JourneyActiveView({super.key});
  @override
  State<JourneyActiveView> createState() => _JourneyActiveViewState();
}

class _JourneyActiveViewState extends State<JourneyActiveView> {
  final JourneyController c = JourneyController.instance;
  final DateFormat _t = DateFormat('h:mm a');
  final DateFormat _dt = DateFormat('d MMM, h:mm a');

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating));
  }

  Future<void> _end() async {
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('End this journey?'),
        content: const Text('Tracking stops, sharing ends and contact links are revoked. Contacts who were following get a message.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Keep going')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'cancel'), child: const Text('Cancel journey (mistake)')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'ended'), child: const Text('End without arriving')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'arrived'), child: const Text('I arrived safely')),
        ],
      ),
    );
    if (r == 'arrived') await c.finish(arrived: true);
    if (r == 'ended') await c.finish(arrived: false);
    if (r == 'cancel') await c.cancelJourney();
  }

  Future<void> _extend() async {
    final m = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(padding: EdgeInsets.all(8), child: Text('Extend by', style: TextStyle(fontWeight: FontWeight.bold))),
          for (final v in const [15, 30, 60, 120])
            ListTile(title: Text(v < 60 ? '$v minutes' : '${v ~/ 60} hour${v == 60 ? '' : 's'}'), onTap: () => Navigator.pop(ctx, v)),
        ]),
      ),
    );
    if (m != null) await c.extend(m);
  }

  Future<void> _stopSharing() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Stop sharing?'),
        content: const Text('Your contacts will no longer be able to open their links. Your journey keeps running on this phone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Back')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Stop sharing')),
        ],
      ),
    );
    if (ok == true) await c.stopSharing();
  }

  Future<void> _arrived() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Have you arrived safely?'),
        content: const Text('This ends the journey and tells your contacts you arrived.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not yet')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Yes, end journey')),
        ],
      ),
    );
    if (ok == true) {
      await c.finish(arrived: true);
    } else {
      c.dismissArrival();
    }
  }

  Widget _chip(IconData icon, String label, VoidCallback? onTap, {Color? color}) =>
      ActionChip(avatar: Icon(icon, size: 18, color: color), label: Text(label), onPressed: onTap);

  List<Widget> _banners(JourneyInfo i) {
    final now = DateTime.now();
    final out = <Widget>[];
    if (c.error != null) out.add(InfoBanner(c.error!, _kRed, Icons.error_outline));
    if (c.notice != null) out.add(InfoBanner(c.notice!, _kAmber, Icons.info_outline));
    if (c.offline) {
      out.add(const InfoBanner('No internet connection. Tracking continues on this phone and will send updates when you are back online. Your contacts may see an old position.', _kAmber, Icons.cloud_off));
    }
    if (c.gpsNote != null) {
      out.add(InfoBanner(c.gpsNote!, _kAmber, Icons.gps_off, actions: [TextButton(onPressed: c.fixGps, child: const Text('Fix'))]));
    }
    if (kIsWeb) {
      out.add(const InfoBanner('Web: location updates only continue while this tab is open and awake. If you close it or your device sleeps, sharing stops updating. Use the Android app for background tracking.', Colors.blueGrey, Icons.info_outline));
    }
    if (c.arrivalPrompt) {
      out.add(InfoBanner('You appear to be near ${i.destName}. Have you arrived safely?', _kGreen, Icons.flag_outlined, actions: [
        FilledButton(onPressed: _arrived, child: const Text('Yes, I arrived')),
        TextButton(onPressed: c.dismissArrival, child: const Text('Not yet')),
      ]));
    }
    final active = c.contacts.where((x) => x.status == 'active').length;
    final actions = <Widget>[
      FilledButton(onPressed: c.busy ? null : c.checkIn, child: const Text('I am safe')),
      TextButton(onPressed: c.busy ? null : _extend, child: const Text('Extend')),
      TextButton(onPressed: () => Navigator.pushNamed(context, '/sos'), child: const Text('SOS', style: TextStyle(color: _kRed))),
    ];
    switch (i.timerAt(now)) {
      case JourneyTimer.reminder:
        out.add(InfoBanner('Your expected arrival is in ${formatDuration(i.expectedArrival.difference(now))}. Extend the journey if you need more time.', _kAmber, Icons.alarm,
            actions: [TextButton(onPressed: c.busy ? null : _extend, child: const Text('Extend'))]));
        break;
      case JourneyTimer.grace:
        final at = i.expectedArrival.add(Duration(minutes: i.graceMinutes));
        out.add(InfoBanner(
          'You are past your expected arrival time. Please confirm you are safe.' +
              (active > 0
                  ? ' If you do not respond by ${_t.format(at)}, your contacts will be told you have not confirmed arrival. This is not an emergency alert.'
                  : ' No contacts are following this journey.'),
          _kAmber, Icons.alarm_on, actions: actions));
        break;
      case JourneyTimer.contactsNotified:
        out.add(InfoBanner('Your contacts were told you had not confirmed arrival. Check in to tell them you are safe, or extend the journey.', _kRed, Icons.notifications_active, actions: actions));
        break;
      case JourneyTimer.confirmedLate:
        out.add(InfoBanner('You confirmed you are safe. Extend the journey if you are still travelling.', _kGreen, Icons.verified_user,
            actions: [TextButton(onPressed: c.busy ? null : _extend, child: const Text('Extend'))]));
        break;
      default:
        break;
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final i = c.info;
        if (i == null) return const Center(child: CircularProgressIndicator());
        final tt = Theme.of(context).textTheme;
        final now = DateTime.now();
        final elapsed = now.difference(i.startedAt);
        final me = c.lastPos != null ? LatLng(c.lastPos!.latitude, c.lastPos!.longitude) : i.lastPoint;
        final lastAt = c.lastSent ?? i.lastRecordedAt;
        final acc = c.lastPos?.accuracy ?? i.lastAccuracy;
        final sharing = i.sharingEnabled && c.contacts.any((x) => x.status == 'active');

        String remaining;
        if (c.remainingRouteM != null && c.remainingRouteDur != null) {
          remaining = '${formatDistance(c.remainingRouteM)} by route, about ${formatDuration(c.remainingRouteDur!)} (no live traffic)';
        } else if (c.straightM != null) {
          remaining = '${formatDistance(c.straightM)} in a straight line (route not available)';
        } else {
          remaining = 'Waiting for a GPS fix';
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (c.busy) const LinearProgressIndicator(),
            ..._banners(i),
            Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: kViolet, width: 1.5)),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.route, color: kViolet),
                    const SizedBox(width: 8),
                    Expanded(child: Text(i.displayTitle, style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis)),
                    StatusPill(Icons.circle, statusLabel(i.status).toUpperCase(), i.status == 'missed_checkin' ? _kAmber : _kGreen),
                  ]),
                  const SizedBox(height: 8),
                  Text('Destination: ${i.destName}'),
                  Text('Started ${_dt.format(i.startedAt)}  \u00b7  travelling for ${formatDuration(elapsed)}'),
                  Text('Expected arrival ${_dt.format(i.expectedArrival)}'),
                  Text('Remaining: $remaining'),
                  SelectableText('Journey ID: ${i.code}', style: tt.bodySmall),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            JourneyMap(
              start: i.startPoint,
              me: me,
              dest: i.destPoint,
              routes: c.routePoints.length >= 2 ? [c.routePoints] : const [],
              height: 300,
              fitKey: '${i.id}|${c.routePoints.length >= 2}|${me != null}',
            ),
            const SizedBox(height: 12),
            Card(
              color: trustedCard(context),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Location and sharing', style: tt.titleSmall),
                  if (i.shareWithFamily)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Row(children: [
                        Icon(Icons.family_restroom_rounded, size: 18, color: _kGreen),
                        SizedBox(width: 8),
                        Expanded(child: Text('Your family gets a message when you start, arrive or are late.')),
                      ]),
                    ),
                  const SizedBox(height: 6),
                  Text(lastAt == null ? 'Latest update: none yet' : 'Latest update: ${_t.format(lastAt)}${acc != null ? '  \u00b7  accuracy about ${acc.round()} m' : ''}'),
                  const SizedBox(height: 4),
                  Text(sharing
                      ? 'Sharing with ${c.contacts.where((x) => x.status == 'active').length} contact(s) until ${i.shareUntil == null ? 'the journey ends' : _dt.format(i.shareUntil!)}.'
                      : 'Not shared with anyone (no contacts selected, or sharing was stopped).'),
                  if (sharing)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(onPressed: c.busy ? null : _stopSharing, icon: const Icon(Icons.location_off), label: const Text('Stop sharing')),
                    ),
                ]),
              ),
            ),
            if (c.contacts.isNotEmpty) ...[
              const SizedBox(height: 12),
              Card(
                color: trustedCard(context),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Trusted contacts', style: tt.titleSmall),
                    for (final x in c.contacts)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.person_outline),
                        title: Text(x.name),
                        trailing: Text(x.status == 'active' ? 'Following' : (x.status == 'revoked' ? 'Access revoked' : 'Ended')),
                      ),
                    for (final r in c.startResults)
                      Text('${r.name}: ${deliveryLabel(r.status)}', style: tt.bodySmall),
                    if (c.startResults.any((r) => r.status == 'sandbox'))
                      Text('Test mode: no real messages were sent.', style: tt.bodySmall?.copyWith(color: _kAmber)),
                    if (c.links.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('Links (shown once; the server keeps only a hash)', style: tt.bodySmall),
                      for (final l in c.links)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(l.name),
                          subtitle: Text(l.url ?? 'No link: the server has no public URL configured', maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: l.url == null
                              ? null
                              : IconButton(
                                  tooltip: 'Copy link',
                                  icon: const Icon(Icons.copy),
                                  onPressed: () async {
                                    await Clipboard.setData(ClipboardData(text: l.url!));
                                    _snack('Link copied');
                                  },
                                ),
                        ),
                    ],
                  ]),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: FilledButton.icon(onPressed: c.busy ? null : c.checkIn, icon: const Icon(Icons.check), label: const Text('Check in'))),
              const SizedBox(width: 8),
              Expanded(child: FilledButton.tonalIcon(onPressed: c.busy ? null : _extend, icon: const Icon(Icons.more_time), label: const Text('Extend'))),
            ]),
            const SizedBox(height: 8),
            OutlinedButton.icon(onPressed: c.busy ? null : _end, icon: const Icon(Icons.flag), label: const Text('End Journey')),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: _kRed),
              onPressed: () => Navigator.pushNamed(context, '/sos'),
              icon: const Icon(Icons.sos),
              label: const Text('SOS'),
            ),
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }
}