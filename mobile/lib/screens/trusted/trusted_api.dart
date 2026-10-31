import '../../services/api_service.dart';

const kRelationships = ['Mother', 'Father', 'Brother', 'Sister', 'Friend', 'Spouse', 'Other'];

class Country {
  const Country(this.iso, this.dial, this.name);
  final String iso, dial, name;
}

const kCountries = [
  Country('IN', '91', 'India'),
  Country('US', '1', 'United States'),
  Country('CA', '1', 'Canada'),
  Country('GB', '44', 'United Kingdom'),
  Country('AE', '971', 'UAE'),
  Country('SG', '65', 'Singapore'),
  Country('AU', '61', 'Australia'),
];

class TrustedContact {
  TrustedContact({
    required this.id, required this.name, required this.relationship, required this.phoneMasked,
    required this.countryIso, required this.email, required this.status, required this.priority,
    required this.receiveSos, this.phoneNumber, this.verifiedAt,
  });
  final String id, name, relationship, phoneMasked, countryIso, email, status;
  final String? phoneNumber; // full number: only present in single-contact responses
  final int priority;
  final bool receiveSos;
  final DateTime? verifiedAt;

  bool get verified => status == 'verified';

  factory TrustedContact.fromJson(Map<String, dynamic> j) => TrustedContact(
        id: '${j['id']}',
        name: '${j['contactName']}',
        relationship: '${j['relationship']}',
        phoneMasked: '${j['phoneMasked'] ?? ''}',
        countryIso: '${j['phoneCountry'] ?? 'IN'}',
        email: '${j['email'] ?? ''}',
        status: '${j['verificationStatus'] ?? 'unverified'}',
        priority: (j['emergencyPriority'] as num?)?.toInt() ?? 1,
        receiveSos: j['receiveSosAlerts'] != false,
        phoneNumber: j['phoneNumber']?.toString(),
        verifiedAt: DateTime.tryParse('${j['verifiedAt']}'),
      );
}

class ProviderStatus {
  ProviderStatus(this.otpConfigured, this.smsConfigured, this.mode);
  final bool otpConfigured, smsConfigured;
  final String mode;
}

class SosResult {
  SosResult(this.name, this.priority, this.status);
  final String name, status;
  final int priority;
}

class SosDispatch {
  SosDispatch({
    required this.alertId, required this.mode, required this.noRecipients,
    required this.linkIncluded, required this.results,
  });
  final String? alertId;
  final String mode;
  final bool noRecipients, linkIncluded;
  final List<SosResult> results;

  factory SosDispatch.fromJson(Map<String, dynamic> j) {
    final a = j['alert'] is Map ? Map<String, dynamic>.from(j['alert']) : <String, dynamic>{};
    final rs = j['results'] is List
        ? (j['results'] as List)
            .whereType<Map>()
            .map((e) => SosResult('${e['name']}', (e['priority'] as num?)?.toInt() ?? 0, '${e['status']}'))
            .toList()
        : <SosResult>[];
    return SosDispatch(
      alertId: a['id']?.toString(),
      mode: '${a['mode'] ?? 'sandbox'}',
      noRecipients: j['noRecipients'] == true,
      linkIncluded: j['locationLinkIncluded'] == true,
      results: rs,
    );
  }
}

class TrustedApi {
  static const _b = '/api/trusted-contacts';
  static final _api = ApiService.instance;

  static String err(Object e) =>
      e is ApiException ? e.message : 'Could not reach the server. Check your connection and try again.';

  static Map<String, dynamic> _m(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

  static Future<List<TrustedContact>> list() async {
    final r = await _api.get(_b);
    final l = r['contacts'];
    if (l is! List) return <TrustedContact>[];
    return l.whereType<Map>().map((e) => TrustedContact.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  static Future<TrustedContact> get(String id) async =>
      TrustedContact.fromJson(_m((await _api.get('$_b/$id'))['contact']));

  static Future<TrustedContact> create(Map<String, dynamic> body) async =>
      TrustedContact.fromJson(_m((await _api.post(_b, data: body))['contact']));

  static Future<TrustedContact> update(String id, Map<String, dynamic> body) async =>
      TrustedContact.fromJson(_m((await _api.patch('$_b/$id', data: body))['contact']));

  static Future<void> remove(String id) async {
    await _api.delete('$_b/$id');
  }

  static Future<ProviderStatus> providerStatus() async {
    final r = await _api.get('$_b/provider-status');
    return ProviderStatus(r['otpConfigured'] == true, r['smsConfigured'] == true, '${r['mode'] ?? 'sandbox'}');
  }

  /// Returns the number of seconds before another code may be requested.
  static Future<int> sendOtp(String id) async {
    final r = await _api.post('$_b/$id/otp/send', data: <String, dynamic>{});
    return (r['resendAfterSeconds'] as num?)?.toInt() ?? 60;
  }

  static Future<TrustedContact> verifyOtp(String id, String code) async =>
      TrustedContact.fromJson(_m((await _api.post('$_b/$id/otp/verify', data: {'code': code}))['contact']));

  static Future<bool> getShareSetting() async =>
      (await _api.get('$_b/settings'))['shareLocationInSos'] == true;

  static Future<void> setShareSetting(bool v) async {
    await _api.put('$_b/settings', data: {'shareLocationInSos': v});
  }

  static Future<SosDispatch> dispatchSos(double? lat, double? lng, double? acc) async {
    final r = await _api.post('/api/trusted-alerts', data: {'latitude': lat, 'longitude': lng, 'accuracy': acc});
    return SosDispatch.fromJson(r);
  }

  static Future<void> cancelAlert(String alertId) async {
    await _api.post('/api/trusted-alerts/$alertId/cancel', data: <String, dynamic>{});
  }
}