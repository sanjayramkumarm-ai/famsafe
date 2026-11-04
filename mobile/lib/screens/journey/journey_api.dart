import 'package:latlong2/latlong.dart';
import '../../services/api_service.dart';

enum JourneyTimer { onTime, reminder, grace, contactsNotified, confirmedLate, ended }

DateTime? _d(dynamic v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();
double? _n(dynamic v) => v is num ? v.toDouble() : null;
Map<String, dynamic> _m(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

String formatDistance(double? m) {
  if (m == null) return 'unavailable';
  if (m < 1000) return '${m.round()} m';
  return '${(m / 1000).toStringAsFixed(m < 10000 ? 1 : 0)} km';
}

String formatDuration(Duration d) {
  final mins = d.inMinutes;
  if (mins < 1) return 'less than 1 min';
  if (mins < 60) return '$mins min';
  final h = mins ~/ 60;
  final r = mins % 60;
  return r == 0 ? '$h h' : '$h h $r min';
}

String statusLabel(String s) {
  switch (s) {
    case 'active':
      return 'Active';
    case 'completed':
      return 'Completed';
    case 'cancelled':
      return 'Cancelled';
    case 'missed_checkin':
      return 'Overdue';
    default:
      return s;
  }
}

String notificationLabel(String t) {
  switch (t) {
    case 'journey_started':
      return 'Journey started';
    case 'journey_ended':
      return 'Journey ended';
    case 'journey_cancelled':
      return 'Journey cancelled';
    case 'overdue':
      return 'Not confirmed arrival';
    case 'checked_in_safe':
      return 'Checked in safe';
    case 'journey_extended':
      return 'Journey extended';
    default:
      return t;
  }
}

class Place {
  Place({required this.id, required this.name, required this.address, required this.lat, required this.lng});
  final String id, name, address;
  final double lat, lng;
  LatLng get point => LatLng(lat, lng);

  factory Place.fromJson(Map<String, dynamic> j) => Place(
        id: '${j['id']}',
        name: '${j['name']}',
        address: '${j['address'] ?? ''}',
        lat: _n(j['latitude']) ?? 0,
        lng: _n(j['longitude']) ?? 0,
      );
}

class RouteOption {
  RouteOption({required this.distanceM, required this.durationS, required this.points});
  final double distanceM, durationS;
  final List<LatLng> points;

  factory RouteOption.fromJson(Map<String, dynamic> j) {
    final pts = <LatLng>[];
    if (j['points'] is List) {
      for (final p in j['points'] as List) {
        if (p is List && p.length >= 2 && p[0] is num && p[1] is num) {
          pts.add(LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()));
        }
      }
    }
    return RouteOption(distanceM: _n(j['distanceM']) ?? 0, durationS: _n(j['durationS']) ?? 0, points: pts);
  }
}

class JourneyContactInfo {
  JourneyContactInfo(this.name, this.status);
  final String name, status;
}

class JourneyNote {
  JourneyNote(this.contactName, this.type, this.status, this.at);
  final String contactName, type, status;
  final DateTime? at;
}

class JourneyInfo {
  JourneyInfo({
    required this.id, required this.code, required this.title, required this.status, required this.open,
    required this.startName, required this.destName, required this.startedAt, required this.expectedArrival,
    required this.sharingEnabled, required this.arrivalRadiusMeters, required this.graceMinutes,
    this.startLat, this.startLng, this.destLat, this.destLng, this.endedAt, this.lastCheckInAt,
    this.overdueNotifiedAt, this.shareUntil, this.routeDistanceM, this.routeDurationS,
    this.lastLat, this.lastLng, this.lastAccuracy, this.lastRecordedAt, this.shareWithFamily = false,
  });
  final String id, code, title, status, startName, destName;
  final bool open, sharingEnabled, shareWithFamily;
  final int arrivalRadiusMeters, graceMinutes;
  final DateTime startedAt, expectedArrival;
  final DateTime? endedAt, lastCheckInAt, overdueNotifiedAt, shareUntil, lastRecordedAt;
  final double? startLat, startLng, destLat, destLng, routeDistanceM, routeDurationS, lastLat, lastLng, lastAccuracy;

  LatLng? get startPoint => startLat == null || startLng == null ? null : LatLng(startLat!, startLng!);
  LatLng? get destPoint => destLat == null || destLng == null ? null : LatLng(destLat!, destLng!);
  LatLng? get lastPoint => lastLat == null || lastLng == null ? null : LatLng(lastLat!, lastLng!);
  Duration? get duration => endedAt?.difference(startedAt);
  String get displayTitle => title.isNotEmpty ? title : 'To $destName';

  factory JourneyInfo.fromJson(Map<String, dynamic> j) {
    final s = _m(j['start']);
    final d = _m(j['destination']);
    final l = _m(j['lastLocation']);
    return JourneyInfo(
      id: '${j['id']}',
      code: '${j['journeyCode'] ?? ''}',
      title: '${j['title'] ?? ''}',
      status: '${j['status'] ?? 'active'}',
      open: j['open'] == true,
      startName: '${j['startName'] ?? ''}',
      destName: '${j['destinationName'] ?? ''}',
      startedAt: _d(j['startedAt']) ?? DateTime.now(),
      expectedArrival: _d(j['expectedArrival']) ?? DateTime.now(),
      sharingEnabled: j['sharingEnabled'] == true,
      shareWithFamily: j['shareWithFamily'] == true,
      arrivalRadiusMeters: (j['arrivalRadiusMeters'] as num?)?.toInt() ?? 150,
      graceMinutes: (j['graceMinutes'] as num?)?.toInt() ?? 15,
      startLat: _n(s['latitude']),
      startLng: _n(s['longitude']),
      destLat: _n(d['latitude']),
      destLng: _n(d['longitude']),
      endedAt: _d(j['endedAt']),
      lastCheckInAt: _d(j['lastCheckInAt']),
      overdueNotifiedAt: _d(j['overdueNotifiedAt']),
      shareUntil: _d(j['shareUntil']),
      routeDistanceM: _n(j['routeDistanceM']),
      routeDurationS: _n(j['routeDurationS']),
      lastLat: _n(l['latitude']),
      lastLng: _n(l['longitude']),
      lastAccuracy: _n(l['accuracy']),
      lastRecordedAt: _d(l['recordedAt']),
    );
  }

  /// Where the safety timer stands. Used for reminders and the overdue check-in prompt.
  JourneyTimer timerAt(DateTime now, {int reminderMinutes = 10}) {
    if (!open) return JourneyTimer.ended;
    if (status == 'missed_checkin') return JourneyTimer.contactsNotified;
    if (now.isAfter(expectedArrival)) {
      final c = lastCheckInAt;
      if (c != null && !c.isBefore(expectedArrival)) return JourneyTimer.confirmedLate;
      return JourneyTimer.grace;
    }
    if (expectedArrival.difference(now).inMinutes < reminderMinutes) return JourneyTimer.reminder;
    return JourneyTimer.onTime;
  }
}

class JourneyDetail {
  JourneyDetail(this.journey, this.contacts, this.notes, this.pointCount);
  final JourneyInfo journey;
  final List<JourneyContactInfo> contacts;
  final List<JourneyNote> notes;
  final int pointCount;
}

class StartLink {
  StartLink(this.name, this.url);
  final String name;
  final String? url;
}

class StartRow {
  StartRow(this.name, this.status);
  final String name, status;
}

class StartResult {
  StartResult(this.journey, this.contacts, this.links, this.results);
  final JourneyInfo journey;
  final List<JourneyContactInfo> contacts;
  final List<StartLink> links;
  final List<StartRow> results;
}

class FamilyJourney {
  FamilyJourney({required this.userId, required this.name, required this.info});
  final String userId, name;
  final JourneyInfo info;
}

class LocAck {
  LocAck(this.distanceM, this.within);
  final double? distanceM;
  final bool within;
}

class JourneyApi {
  static const _b = '/api/journeys';
  static final ApiService _api = ApiService.instance;

  static String err(Object e) {
    if (e is ApiException) {
      return e.statusCode == 0 ? 'No connection to the server. Check your internet and try again.' : e.message;
    }
    return 'Something went wrong. Please try again.';
  }

  static List<Map<String, dynamic>> _list(dynamic v) =>
      v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];

  static JourneyDetail _detail(Map<String, dynamic> r) => JourneyDetail(
        JourneyInfo.fromJson(_m(r['journey'])),
        _list(r['contacts']).map((c) => JourneyContactInfo('${c['name']}', '${c['sharingStatus']}')).toList(),
        _list(r['notifications']).map((n) => JourneyNote('${n['contactName']}', '${n['type']}', '${n['status']}', _d(n['at']))).toList(),
        (r['pointCount'] as num?)?.toInt() ?? 0,
      );

  static Future<List<Place>> search(String q) async {
    final r = await _api.get('$_b/search?q=${Uri.encodeQueryComponent(q)}');
    return _list(r['results']).map(Place.fromJson).toList();
  }

  static Future<String?> reverse(double lat, double lng) async {
    final r = await _api.get('$_b/reverse?lat=$lat&lon=$lng');
    final n = r['name'];
    return n is String && n.isNotEmpty ? n : null;
  }

  static Future<List<RouteOption>> route(LatLng from, LatLng to) async {
    final r = await _api.get('$_b/route?fromLat=${from.latitude}&fromLon=${from.longitude}&toLat=${to.latitude}&toLon=${to.longitude}');
    return _list(r['routes']).map(RouteOption.fromJson).where((x) => x.points.length >= 2).toList();
  }

  static Future<StartResult> start(Map<String, dynamic> body) async {
    final r = await _api.post(_b, data: body);
    return StartResult(
      JourneyInfo.fromJson(_m(r['journey'])),
      _list(r['contacts']).map((c) => JourneyContactInfo('${c['name']}', '${c['sharingStatus']}')).toList(),
      _list(r['shareLinks']).map((l) => StartLink('${l['name']}', l['url']?.toString())).toList(),
      _list(r['results']).map((x) => StartRow('${x['name']}', '${x['status']}')).toList(),
    );
  }

  static Future<List<FamilyJourney>> familyActive(String familyId) async {
    final r = await _api.get('$_b/family/$familyId');
    return _list(r['journeys'])
        .map((j) => FamilyJourney(userId: '${j['userId']}', name: '${j['name']}', info: JourneyInfo.fromJson(j)))
        .toList();
  }

  static Future<JourneyDetail?> active() async {
    final r = await _api.get('$_b/active');
    if (r['journey'] is! Map) return null;
    return _detail(r);
  }

  static Future<JourneyDetail> detail(String id) async => _detail(await _api.get('$_b/$id'));

  static Future<List<JourneyInfo>> history() async {
    final r = await _api.get(_b);
    return _list(r['journeys']).map(JourneyInfo.fromJson).toList();
  }

  static Future<LocAck> sendLocation(String id, double lat, double lng, double acc) async {
    final r = await _api.post('$_b/$id/location', data: {'latitude': lat, 'longitude': lng, 'accuracy': acc});
    return LocAck(_n(r['distanceToDestinationM']), r['withinArrivalRadius'] == true);
  }

  static Future<void> checkIn(String id) async {
    await _api.post('$_b/$id/check-in', data: <String, dynamic>{});
  }

  static Future<void> extend(String id, int minutes) async {
    await _api.post('$_b/$id/extend', data: {'minutes': minutes});
  }

  static Future<void> finish(String id, {required bool arrived}) async {
    await _api.post('$_b/$id/complete', data: {'arrived': arrived});
  }

  static Future<void> cancel(String id) async {
    await _api.post('$_b/$id/cancel', data: <String, dynamic>{});
  }

  static Future<void> revokeSharing(String id) async {
    await _api.post('$_b/$id/revoke-sharing', data: <String, dynamic>{});
  }
}