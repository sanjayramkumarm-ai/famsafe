import '../../services/api_service.dart';

String deliveryLabel(String s) {
  switch (s) {
    case 'sandbox':
      return 'Test mode: not sent';
    case 'sent':
      return 'Sent to carrier, delivery not confirmed';
    case 'delivered':
      return 'Delivered (confirmed by provider)';
    case 'failed':
      return 'Failed to send';
    case 'not_configured':
      return 'SMS not set up: not sent';
    case 'queued':
      return 'Queued: not confirmed';
    default:
      return 'Status unknown';
  }
}

class SosRecipient {
  SosRecipient({required this.name, required this.channel, required this.kind, required this.status, this.priority});
  final String name, channel, kind, status;
  final int? priority;
}

class SosAlertInfo {
  SosAlertInfo({
    required this.id, required this.code, required this.status, required this.mode,
    required this.locationAvailable, required this.sharingActive,
    this.createdAt, this.cancelledAt, this.resolvedAt, this.sharingExpiresAt,
    this.recipients = const [],
  });
  final String id, code, status, mode;
  final bool locationAvailable, sharingActive;
  final DateTime? createdAt, cancelledAt, resolvedAt, sharingExpiresAt;
  final List<SosRecipient> recipients;

  bool get isActive => status == 'active';

  static DateTime? _d(dynamic v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();

  static List<SosRecipient> parseRecipients(dynamic l) {
    if (l is! List) return <SosRecipient>[];
    return l.whereType<Map>().map((e) {
      return SosRecipient(
        name: '${e['contactName'] ?? e['name'] ?? 'Contact'}',
        channel: '${e['channel'] ?? 'sms'}',
        kind: '${e['kind'] ?? 'alert'}',
        status: '${e['status'] ?? 'unknown'}',
        priority: (e['priority'] as num?)?.toInt(),
      );
    }).toList();
  }

  factory SosAlertInfo.fromJson(Map<String, dynamic> j, {List<SosRecipient> recipients = const []}) {
    final s = j['sharing'] is Map ? Map<String, dynamic>.from(j['sharing']) : <String, dynamic>{};
    return SosAlertInfo(
      id: '${j['id']}',
      code: '${j['alertCode'] ?? ''}',
      status: '${j['status'] ?? 'active'}',
      mode: '${j['mode'] ?? 'sandbox'}',
      locationAvailable: j['locationAvailable'] == true,
      sharingActive: s['active'] == true,
      createdAt: _d(j['createdAt']),
      cancelledAt: _d(j['cancelledAt']),
      resolvedAt: _d(j['resolvedAt']),
      sharingExpiresAt: _d(s['expiresAt']),
      recipients: recipients,
    );
  }
}

class SosDispatchResult {
  SosDispatchResult({required this.noRecipients, this.info, this.linkIncluded = false});
  final bool noRecipients, linkIncluded;
  final SosAlertInfo? info;
}

class FamilyAlertResult {
  FamilyAlertResult({this.familyId, this.alertId, this.notified = 0, this.noFamily = false});
  final String? familyId, alertId;
  final int notified;
  final bool noFamily;
}

class SosApi {
  static final ApiService _api = ApiService.instance;
  static const _b = '/api/trusted-alerts';

  static Map<String, dynamic> _m(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

  static String err(Object e) {
    if (e is ApiException) {
      return e.statusCode == 0 ? 'No connection to the server.' : e.message;
    }
    return 'Something went wrong. Please try again.';
  }

  static Future<SosDispatchResult> dispatch(double? lat, double? lng, double? acc) async {
    final r = await _api.post(_b, data: {'latitude': lat, 'longitude': lng, 'accuracy': acc});
    if (r['noRecipients'] == true) return SosDispatchResult(noRecipients: true);
    return SosDispatchResult(
      noRecipients: false,
      linkIncluded: r['locationLinkIncluded'] == true,
      info: SosAlertInfo.fromJson(_m(r['alert']), recipients: SosAlertInfo.parseRecipients(r['results'])),
    );
  }

  static Future<SosAlertInfo> detail(String id) async {
    final r = await _api.get('$_b/$id');
    return SosAlertInfo.fromJson(_m(r['alert']), recipients: SosAlertInfo.parseRecipients(r['notifications']));
  }

  static Future<SosAlertInfo?> active() async {
    final r = await _api.get('$_b/active');
    if (r['alert'] is! Map) return null;
    return SosAlertInfo.fromJson(_m(r['alert']), recipients: SosAlertInfo.parseRecipients(r['notifications']));
  }

  static Future<List<SosAlertInfo>> history() async {
    final r = await _api.get(_b);
    final l = r['alerts'];
    if (l is! List) return <SosAlertInfo>[];
    return l.whereType<Map>().map((e) => SosAlertInfo.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  static Future<void> finish(String id, {required bool safe}) async {
    await _api.post('$_b/$id/${safe ? 'resolve' : 'cancel'}', data: <String, dynamic>{});
  }

  static Future<void> stopSharing(String id) async {
    await _api.post('$_b/$id/stop-sharing', data: <String, dynamic>{});
  }

  static Future<void> sendLocation(String id, double lat, double lng, double acc) async {
    await _api.post('$_b/$id/location', data: {'latitude': lat, 'longitude': lng, 'accuracy': acc});
  }

  // Family alert: the existing emergency route.
  static Future<FamilyAlertResult> familyAlert(double? lat, double? lng, double? acc) async {
    final fam = await _api.get('/api/families/mine');
    final f = fam['family'];
    final fid = f is Map ? (f['id'] ?? f['_id'])?.toString() : null;
    if (fid == null) return FamilyAlertResult(noFamily: true);
    final r = await _api.post('/api/emergencies?familyId=$fid',
        data: {'familyId': fid, 'latitude': lat, 'longitude': lng, 'accuracy': acc});
    final a = r['alert'];
    return FamilyAlertResult(
      familyId: fid,
      alertId: a is Map ? (a['_id'] ?? a['id'])?.toString() : null,
      notified: (r['notifiedCount'] as num?)?.toInt() ?? 0,
    );
  }

  static Future<void> resolveFamilyAlert(String familyId, String alertId) async {
    await _api.post('/api/emergencies/$alertId/resolve?familyId=$familyId', data: {'familyId': familyId});
  }
}