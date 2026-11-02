import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'api_service.dart';

/// Profile photos of other family members, fetched from the family-only endpoint and cached.
class MemberPhotos extends ChangeNotifier {
  MemberPhotos._();
  static final MemberPhotos instance = MemberPhotos._();

  final Map<String, Uint8List> _bytes = {};
  final Map<String, DateTime> _at = {};
  final Set<String> _busy = {};

  Uint8List? of(String? userId) => userId == null ? null : _bytes[userId];

  Future<void> ensure(String familyId, String userId) async {
    if (_busy.contains(userId)) return;
    final at = _at[userId];
    if (at != null && DateTime.now().difference(at) < const Duration(minutes: 10)) return;
    _busy.add(userId);
    try {
      final r = await ApiService.instance.dio.get<List<int>>(
        '/api/families/$familyId/members/$userId/photo',
        options: Options(responseType: ResponseType.bytes),
      );
      if (r.statusCode == 200 && r.data != null) {
        _bytes[userId] = Uint8List.fromList(r.data!);
        _at[userId] = DateTime.now();
        notifyListeners();
      } else if (r.statusCode == 404) {
        final had = _bytes.remove(userId) != null;
        _at[userId] = DateTime.now();
        if (had) notifyListeners();
      }
    } catch (_) {
      // offline: initials stay, the next refresh retries
    } finally {
      _busy.remove(userId);
    }
  }

  void clear() {
    _bytes.clear();
    _at.clear();
    notifyListeners();
  }
}