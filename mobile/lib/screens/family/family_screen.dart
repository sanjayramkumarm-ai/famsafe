import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'create_family_screen.dart';
import 'family_api.dart';
import 'invite_code_view.dart';
import 'join_family_screen.dart';

class FamilyScreen extends StatefulWidget {
  const FamilyScreen({super.key});
  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _family;
  String _role = 'member';
  List<Map<String, dynamic>> _members = [];
  List<Map<String, dynamic>> _invitations = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, dynamic>> _list(dynamic v) => v is List
      ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : <Map<String, dynamic>>[];

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final d = await FamilyApi.mine();
      if (!mounted) return;
      final f = d['family'];
      setState(() {
        _family = f is Map ? Map<String, dynamic>.from(f) : null;
        _role = '${d['role'] ?? 'member'}';
        _members = _list(d['members']);
        _invitations = _list(d['invitations']);
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = FamilyApi.errorText(e);
      });
    }
  }

  void _snack(String m, {bool error = false}) {
    final cs = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(m),
      backgroundColor: error ? cs.error : null,
      behavior: SnackBarBehavior.floating,
    ));
  }

  Future<void> _run(Future<void> Function() action, {String? success}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      if (success != null) _snack(success);
      await _load(silent: true);
    } catch (e) {
      if (mounted) _snack(FamilyApi.errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
        ],
      ),
    );
    return r == true;
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (!mounted) return;
    await syncFamilyProvider(context);
    if (!mounted) return;
    await _load(silent: true);
  }

  String get _familyId => '${_family!['id']}';

  // ---------- invitations ----------
  Future<Map<String, int>?> _pickInviteOptions() {
    int hours = 24;
    int uses = 5;
    return showModalBottomSheet<Map<String, int>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) => Padding(
          padding: EdgeInsets.fromLTRB(24, 8, 24, 24 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('New invitation', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 16),
              const Text('Expires after'),
              const SizedBox(height: 8),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 1, label: Text('1 hour')),
                  ButtonSegment(value: 24, label: Text('24 hours')),
                  ButtonSegment(value: 168, label: Text('7 days')),
                ],
                selected: {hours},
                onSelectionChanged: (s) => setM(() => hours = s.first),
              ),
              const SizedBox(height: 16),
              const Text('Can be used by'),
              const SizedBox(height: 8),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 1, label: Text('1 person')),
                  ButtonSegment(value: 5, label: Text('5 people')),
                  ButtonSegment(value: 10, label: Text('10 people')),
                ],
                selected: {uses},
                onSelectionChanged: (s) => setM(() => uses = s.first),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx, {'hours': hours, 'uses': uses}),
                  child: const Text('Generate code'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _newInvitation() async {
    final opt = await _pickInviteOptions();
    if (opt == null || !mounted || _busy) return;
    setState(() => _busy = true);
    try {
      final d = await FamilyApi.createInvitation(_familyId, hours: opt['hours']!, maxUses: opt['uses']!);
      if (!mounted) return;
      final inv = d['invitation'];
      await _load(silent: true);
      if (!mounted) return;
      await showInviteCodeDialog(
        context,
        '${d['invitationCode']}',
        expiresAt: DateTime.tryParse('${d['expiresAt']}'),
        maxUses: inv is Map ? (inv['maxUses'] as num?)?.toInt() : null,
      );
    } catch (e) {
      if (mounted) _snack(FamilyApi.errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke(Map<String, dynamic> inv) async {
    final ok = await _confirm('Revoke invitation?', 'Nobody will be able to join with this code any more.', 'Revoke');
    if (!ok) return;
    await _run(() => FamilyApi.revokeInvitation(_familyId, '${inv['id']}'), success: 'Invitation revoked');
  }

  // ---------- members ----------
  List<PopupMenuEntry<String>> _menuFor(Map<String, dynamic> m) {
    final role = '${m['role']}';
    if (m['isMe'] == true || role == 'owner') return [];
    final items = <PopupMenuEntry<String>>[];
    if (_role == 'owner') {
      items.add(PopupMenuItem(
        value: role == 'admin' ? 'demote' : 'promote',
        child: Text(role == 'admin' ? 'Remove admin role' : 'Make admin'),
      ));
      items.add(const PopupMenuItem(value: 'owner', child: Text('Make owner')));
      items.add(const PopupMenuItem(value: 'remove', child: Text('Remove from family')));
    } else if (_role == 'admin' && role == 'member') {
      items.add(const PopupMenuItem(value: 'remove', child: Text('Remove from family')));
    }
    return items;
  }

  Future<void> _memberAction(String v, Map<String, dynamic> m) async {
    final id = '${m['id']}';
    final name = '${m['name']}';
    switch (v) {
      case 'promote':
        await _run(() => FamilyApi.setRole(_familyId, id, 'admin'), success: '$name is now an admin');
        break;
      case 'demote':
        await _run(() => FamilyApi.setRole(_familyId, id, 'member'), success: '$name is now a member');
        break;
      case 'owner':
        if (await _confirm('Transfer ownership?', '$name will become the family owner and you will become an admin.', 'Transfer')) {
          await _run(() => FamilyApi.transferOwnership(_familyId, id), success: '$name is now the owner');
        }
        break;
      case 'remove':
        if (await _confirm('Remove $name?', '$name will lose access to this family.', 'Remove')) {
          await _run(() => FamilyApi.removeMember(_familyId, id), success: '$name was removed');
        }
        break;
    }
  }

  Future<void> _leave() async {
    final ok = await _confirm('Leave family?', 'You will stop seeing this family and they will stop seeing you.', 'Leave');
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await FamilyApi.leave(_familyId);
      if (!mounted) return;
      await syncFamilyProvider(context);
      if (!mounted) return;
      await _load(silent: true);
    } catch (e) {
      if (mounted) _snack(FamilyApi.errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? _errorView()
                    : _family == null
                        ? _emptyView()
                        : _familyView(),
          ),
        ),
      ),
    );
  }

  Widget _errorView() {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 48, color: cs.error),
            const SizedBox(height: 12),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Try again')),
          ],
        ),
      ),
    );
  }

  Widget _emptyView() {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(shape: BoxShape.circle, color: cs.primary.withAlpha(36)),
                child: Icon(Icons.family_restroom_rounded, size: 64, color: cs.primary),
              ),
            ),
            const SizedBox(height: 24),
            Text('Stay Connected With Your Family', textAlign: TextAlign.center, style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(
              'Create a family or join an existing family to share your location with trusted members.',
              textAlign: TextAlign.center,
              style: tt.bodyMedium,
            ),
            const SizedBox(height: 32),
            FilledButton.icon(
              onPressed: () => _open(const CreateFamilyScreen()),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Create Family'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _open(const JoinFamilyScreen()),
              icon: const Icon(Icons.vpn_key_rounded),
              label: const Text('Join with Invite Code'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _familyView() {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final me = _members.where((m) => m['isMe'] == true).toList();
    final myConsent = me.isNotEmpty && me.first['shareLocation'] == true;
    final max = _family!['maxMembers'];
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (_busy) const LinearProgressIndicator(),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: cs.primary.withAlpha(40),
                    child: Icon(Icons.family_restroom_rounded, color: cs.primary, size: 30),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${_family!['name']}', style: tt.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text('${_members.length}${max != null ? ' of $max' : ''} members · You are ${_roleLabel(_role).toLowerCase()}', style: tt.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: SwitchListTile(
              secondary: const Icon(Icons.location_on_outlined),
              title: const Text('Share my location with this family'),
              subtitle: const Text('Only you can change this. Members see whether you have allowed it.'),
              value: myConsent,
              onChanged: _busy ? null : (v) => _run(() => FamilyApi.setConsent(_familyId, v)),
            ),
          ),
          if (_role == 'owner') ...[
            const SizedBox(height: 12),
            _invitationsCard(),
          ],
          const SizedBox(height: 12),
          _membersCard(),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: cs.error),
            onPressed: _busy ? null : _leave,
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Leave family'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _invitationsCard() {
    final tt = Theme.of(context).textTheme;
    final fmt = DateFormat('d MMM, h:mm a');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('Invitations', style: tt.titleMedium)),
                FilledButton.tonalIcon(
                  onPressed: _busy ? null : _newInvitation,
                  icon: const Icon(Icons.add_link_rounded),
                  label: const Text('New code'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (_invitations.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text('No active invitations. Create one to invite someone.', style: tt.bodySmall),
              )
            else
              ..._invitations.map((i) {
                final exp = DateTime.tryParse('${i['expiresAt']}');
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.vpn_key_outlined),
                  title: Text('Code ending in ${i['codeHint']}'),
                  subtitle: Text('${exp != null ? 'Expires ${fmt.format(exp.toLocal())} · ' : ''}${i['usedCount']}/${i['maxUses']} used'),
                  trailing: TextButton(onPressed: _busy ? null : () => _revoke(i), child: const Text('Revoke')),
                );
              }),
            Text('For security, a code can only be copied or shared when you create it.', style: tt.bodySmall),
          ],
        ),
      ),
    );
  }

  Widget _membersCard() {
    final tt = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text('Members', style: tt.titleMedium),
            ),
            ..._members.map(_memberTile),
          ],
        ),
      ),
    );
  }

  String _roleLabel(String r) => r == 'owner' ? 'Owner' : (r == 'admin' ? 'Admin' : 'Member');

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
  }

  Widget _memberTile(Map<String, dynamic> m) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final name = '${m['name'] ?? 'Member'}';
    final role = '${m['role'] ?? 'member'}';
    final isMe = m['isMe'] == true;
    final share = m['shareLocation'] == true;
    final img = '${m['profileImage'] ?? ''}';
    final hasImg = img.startsWith('http');

    // Status is shown only when the server provides it.
    String? status;
    if (m['online'] == true) {
      status = 'Online';
    } else if (m['lastSeen'] != null) {
      final dt = DateTime.tryParse('${m['lastSeen']}');
      if (dt != null) status = 'Last seen ${DateFormat('d MMM, h:mm a').format(dt.toLocal())}';
    }

    final menu = _menuFor(m);
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: cs.primary.withAlpha(40),
        backgroundImage: hasImg ? NetworkImage(img) : null,
        child: hasImg ? null : Text(_initials(name), style: TextStyle(color: cs.primary, fontWeight: FontWeight.bold)),
      ),
      title: Text(isMe ? '$name (You)' : name),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Chip(
              label: Text(_roleLabel(role)),
              visualDensity: VisualDensity.compact,
              backgroundColor: role == 'member' ? null : cs.primary.withAlpha(40),
            ),
            Chip(
              avatar: Icon(share ? Icons.location_on : Icons.location_off_outlined, size: 16),
              label: Text(share ? 'Sharing location' : 'Not sharing'),
              visualDensity: VisualDensity.compact,
            ),
            if (status != null) Text(status, style: tt.bodySmall),
          ],
        ),
      ),
      trailing: menu.isEmpty
          ? null
          : PopupMenuButton<String>(
              tooltip: 'Manage $name',
              enabled: !_busy,
              onSelected: (v) => _memberAction(v, m),
              itemBuilder: (_) => menu,
            ),
    );
  }
}