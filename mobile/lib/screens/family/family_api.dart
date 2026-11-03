import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import '../../providers/family_provider.dart';
import '../../services/api_service.dart';

/// Thin wrapper over the existing ApiService for the family endpoints.
class FamilyApi {
  static Map<String, dynamic> _map(dynamic r) {
    dynamic d = r;
    if (d is! Map) {
      try {
        d = (r as dynamic).data;
      } catch (_) {}
    }
    if (d is Map) return Map<String, dynamic>.from(d);
    return <String, dynamic>{};
  }

  static String errorText(Object e) {
    if (e is ApiException) return '${e.message}';
    return 'Could not reach the server. Check your connection and try again.';
  }

  static Future<Map<String, dynamic>> mine() async =>
      _map(await ApiService.instance.get('/api/families/mine'));

  static Future<Map<String, dynamic>> create(String name) async =>
      _map(await ApiService.instance.post('/api/families', data: {'name': name}));

  static Future<Map<String, dynamic>> join(String code) async =>
      _map(await ApiService.instance.post('/api/families/join', data: {'code': code}));

  static Future<Map<String, dynamic>> createInvitation(String familyId, {required int hours, required int maxUses}) async =>
      _map(await ApiService.instance.post('/api/families/$familyId/invitations',
          data: {'expiresInHours': hours, 'maxUses': maxUses}));

  static Future<void> revokeInvitation(String familyId, String invitationId) async {
    await ApiService.instance.post('/api/families/$familyId/invitations/$invitationId/revoke', data: <String, dynamic>{});
  }

  static Future<void> removeMember(String familyId, String userId) async {
    await ApiService.instance.post('/api/families/$familyId/members/$userId/remove', data: <String, dynamic>{});
  }

  static Future<void> setRole(String familyId, String userId, String role) async {
    await ApiService.instance.post('/api/families/$familyId/members/$userId/role', data: {'role': role});
  }

  static Future<void> transferOwnership(String familyId, String userId) async {
    await ApiService.instance.post('/api/families/$familyId/manager', data: {'newManagerId': userId});
  }

  static Future<void> setConsent(String familyId, bool value) async {
    await ApiService.instance.post('/api/families/$familyId/consent', data: {'shareLocation': value});
  }

  static Future<void> setCapacity(String familyId, int maxMembers) async {
    await ApiService.instance.post('/api/families/$familyId/capacity', data: {'maxMembers': maxMembers});
  }

  static Future<void> regenerateCode(String familyId) async {
    await ApiService.instance.post('/api/families/$familyId/code/regenerate', data: <String, dynamic>{});
  }

  static Future<void> leave(String familyId) async {
    await ApiService.instance.post('/api/families/$familyId/leave', data: <String, dynamic>{});
  }
}

/// Asks the existing FamilyProvider to refresh itself after create/join/leave,
/// so the Map and other screens see the change. Tries the common method names.
Future<void> syncFamilyProvider(BuildContext context) async {
  try {
    final p = Provider.of<FamilyProvider>(context, listen: false) as dynamic;
    final calls = <Future<dynamic> Function()>[
      () async => p.load(),
      () async => p.refresh(),
      () async => p.loadFamily(),
      () async => p.fetch(),
    ];
    for (final call in calls) {
      try {
        await call();
        return;
      } on NoSuchMethodError {
        continue;
      }
    }
  } catch (_) {}
}