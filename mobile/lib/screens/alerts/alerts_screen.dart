import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/api_service.dart';

class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});
  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;
  final DateFormat _fmt = DateFormat('d MMM, h:mm a');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await ApiService.instance.get('/api/notifications');
      final l = res['notifications'];
      if (!mounted) return;
      setState(() {
        _items = l is List ? l.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is ApiException ? e.message : 'Could not load alerts.';
      });
    }
  }

  IconData _icon(String type) => switch (type) {
        'sos' => Icons.sos,
        'sos_ack' => Icons.verified_user,
        'journey_started' => Icons.route,
        'journey_completed' => Icons.flag,
        'missed_checkin' => Icons.schedule,
        'place_arrival' => Icons.home,
        'place_departure' => Icons.outbond,
        'invitation' => Icons.mail,
        'checkin' => Icons.check_circle_outline,
        _ => Icons.notifications,
      };

  Color _color(Map<String, dynamic> n) {
    final t = '${n['type']}';
    if (t == 'sos' || '${n['title']}'.contains('needs help')) return Colors.red;
    if (t == 'missed_checkin') return Colors.orange;
    if (t == 'journey_started' || t == 'journey_completed') return const Color(0xFF9E9E9E);
    return Colors.green;
  }

  Future<void> _read(Map<String, dynamic> n) async {
    if (n['readAt'] != null) return;
    try {
      await ApiService.instance.post('/api/notifications/${n['_id']}/read');
      if (mounted) setState(() => n['readAt'] = DateTime.now().toIso8601String());
    } catch (_) {}
  }

  // Deletes on the server first. The card only disappears if the server confirms.
  Future<bool> _delete(Map<String, dynamic> n) async {
    try {
      await ApiService.instance.post('/api/notifications/${n['_id']}/delete');
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text(e is ApiException ? e.message : 'Could not delete this alert. Try again.'),
            behavior: SnackBarBehavior.floating,
          ));
      }
      return false;
    }
  }

  Widget _swipeBg(Alignment align) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 24),
      alignment: align,
      decoration: BoxDecoration(color: Colors.red.shade700, borderRadius: BorderRadius.circular(12)),
      child: const Icon(Icons.delete_outline, color: Colors.white),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Alerts'), actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh))]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_error!),
                  const SizedBox(height: 8),
                  FilledButton(onPressed: _load, child: const Text('Try again')),
                ]))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _items.isEmpty
                      ? ListView(children: const [SizedBox(height: 160), Center(child: Text('No notifications yet.'))])
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                          itemCount: _items.length,
                          itemBuilder: (context, i) {
                            final n = _items[i];
                            final unread = n['readAt'] == null;
                            final color = _color(n);
                            final at = DateTime.tryParse('${n['createdAt']}')?.toLocal();
                            return Dismissible(
                              key: ValueKey('${n['_id']}'),
                              direction: DismissDirection.horizontal,
                              background: _swipeBg(Alignment.centerLeft),
                              secondaryBackground: _swipeBg(Alignment.centerRight),
                              confirmDismiss: (_) => _delete(n),
                              onDismissed: (_) {
                                setState(() => _items.removeWhere((e) => '${e['_id']}' == '${n['_id']}'));
                              },
                              child: Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: ListTile(
                                  leading: Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(color: color.withValues(alpha: 0.16), shape: BoxShape.circle),
                                    child: Icon(_icon('${n['type']}'), color: color),
                                  ),
                                  title: Text('${n['title'] ?? ''}', style: TextStyle(fontWeight: unread ? FontWeight.bold : FontWeight.w500)),
                                  subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text('${n['message'] ?? ''}'),
                                    if (at != null) Text(_fmt.format(at), style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                                  ]),
                                  trailing: unread ? Icon(Icons.circle, size: 10, color: cs.primary) : null,
                                  onTap: () => _read(n),
                                ),
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}