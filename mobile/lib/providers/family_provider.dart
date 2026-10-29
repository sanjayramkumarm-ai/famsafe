import 'package:flutter/foundation.dart';
import '../services/api_service.dart';

class FamilyProvider extends ChangeNotifier {
  Map<String, dynamic>? family;
  List members = [];
  bool loading = false;
  String? error;

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final res = await ApiService.instance.get('/api/families/mine');
      family = res['family'];
      if (family != null) {
        final m = await ApiService.instance
            .get('/api/families/${family!['_id']}/members');
        members = m['members'];
      } else {
        members = [];
      }
    } on ApiException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Could not load family';
    }
    loading = false;
    notifyListeners();
  }

  void clear() {
    family = null;
    members = [];
    notifyListeners();
  }
}