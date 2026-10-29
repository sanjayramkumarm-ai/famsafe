import 'package:flutter/material.dart';
import '../../services/api_service.dart';

class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});
  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  List _notifications = [];
  bool _loading = true;

@override
  void initState() { super.initState(); _load(); }

Future<void> _load() async {
    try {
      final res = await ApiService.instance.get('/api/notifications');
      setState(() => _notifications = res['notifications']);
    } catch (_) {} finally { setState(() => _loading = false); }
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
    _ => Icons.notifications,
  };

@override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Alerts'),
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh))]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _notifications.isEmpty
              ? const Center(child: Text('No notifications yet.'))
              : ListView.builder(
                  itemCount: _notifications.length,
                  itemBuilder: (context, i) {
                    final n = _notifications[i];
                    final unread = n['readAt'] == null;
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      color: n['type'] == 'sos' ? Colors.red.shade50 : null,
                      child: ListTile(
                        leading: Icon(_icon(n['type'] ?? ''),
                            color: n['type'] == 'sos' ? Colors.red : null),
                        title: Text(n['title'] ?? '',
                            style: TextStyle(fontWeight: unread ? FontWeight.bold : FontWeight.normal)),
                        subtitle: Text(n['message'] ?? ''),
                        onTap: () async {
                          if (unread) {
                            await ApiService.instance
                                .post('/api/notifications/${n['_id']}/read');
                            _load();
                          }
                        },
                      ),
                    );
                  },
                ),
    );
  }
}
