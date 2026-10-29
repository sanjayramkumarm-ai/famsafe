import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import 'create_family_screen.dart';
import 'join_family_screen.dart';

class FamilyScreen extends StatefulWidget {
  const FamilyScreen({super.key});
  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> {
  Map<String, dynamic>? _family;
  List _members = [];
  bool _loading = true;
  String? _myUserId;

@override
  void initState() { super.initState(); _load(); }

Future<void> _load() async {
    try {
      final me = await ApiService.instance.get('/api/auth/me');
      _myUserId = me['user']['id'];
      final res = await ApiService.instance.get('/api/families/mine');
      setState(() => _family = res['family']);
      if (_family != null) {
        final m = await ApiService.instance
            .get('/api/families/${_family!['_id']}/members');
        setState(() => _members = m['members']);
      }
    } catch (_) {
      _snack('Could not load family');
    } finally { setState(() => _loading = false); }
  }

void _snack(String msg) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

Future<void> _newInvite() async {
    try {
      final res = await ApiService.instance
          .post('/api/families/${_family!['_id']}/invite');
      _snack('New code: ${res['invitationCode']} (valid 24h)');
    } on ApiException catch (e) { _snack(e.message); }
  }

Future<void> _remove(String userId) async {
    final ok = await showDialog<bool>(context: context,
        builder: (c) => AlertDialog(
          title: const Text('Remove member?'),
          content: const Text('This member will lose access to the family. Continue?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove')),
          ]));
    if (ok != true) return;
    try {
      await ApiService.instance
          .delete('/api/families/${_family!['_id']}/members/$userId');
      _load();
    } on ApiException catch (e) { _snack(e.message); }
  }

@override
  Widget build(BuildContext context) {
    final isManager = _family != null && _myUserId != null
        && _family!['managerId'].toString() == _myUserId;
    return Scaffold(
      appBar: AppBar(
        title: Text(_family?['name'] ?? 'Family'),
        actions: _family != null && isManager
            ? [IconButton(onPressed: _newInvite, icon: const Icon(Icons.person_add_alt)) ]
            : null,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _family == null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.family_restroom, size: 64),
                      const SizedBox(height: 16),
                      const Text('You are not in a family yet.'),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () async {
                          await Navigator.push(context,
                              MaterialPageRoute(builder: (_) => const CreateFamilyScreen()));
                          _load();
                        },
                        child: const Text('Create Family')),
                      TextButton(
                        onPressed: () async {
                          await Navigator.push(context,
                              MaterialPageRoute(builder: (_) => const JoinFamilyScreen()));
                          _load();
                        },
                        child: const Text('Join with invite code')),
                    ],
                  ),
                )
              : ListView.builder(
                  itemCount: _members.length,
                  itemBuilder: (context, i) {
                    final m = _members[i];
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: ListTile(
                        leading: CircleAvatar(
                          child: Text(m['name'].toString().substring(0, 1).toUpperCase())),
                        title: Text(m['name']),
                        subtitle: Text(m['isManager'] == true ? 'Family Manager' : 'Member'),
                        trailing: isManager && m['isManager'] != true
                            ? IconButton(icon: const Icon(Icons.person_remove),
                                onPressed: () => _remove(m['id'].toString()))
                            : null,
                      ),
                    );
                  },
                ),
    );
  }
}
