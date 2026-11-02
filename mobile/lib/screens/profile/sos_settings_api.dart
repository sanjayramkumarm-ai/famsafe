import '../../services/api_service.dart';

class SosServerSettings {
  SosServerSettings(this.shareLocation, this.linkMinutes);
  final bool shareLocation;
  final int linkMinutes;
}

class SosSettingsApi {
  static const _p = '/api/trusted-contacts/settings';

  static SosServerSettings _parse(Map<String, dynamic> r) =>
      SosServerSettings(r['shareLocationInSos'] == true, (r['linkMinutes'] as num?)?.toInt() ?? 60);

  static Future<SosServerSettings> get() async => _parse(await ApiService.instance.get(_p));

  static Future<SosServerSettings> save({bool? share, int? minutes}) async {
    final body = <String, dynamic>{};
    if (share != null) body['shareLocationInSos'] = share;
    if (minutes != null) body['linkMinutes'] = minutes;
    return _parse(await ApiService.instance.put(_p, data: body));
  }
}