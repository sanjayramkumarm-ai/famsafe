import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../widgets/family_widgets.dart';
import '../trusted/trusted_widgets.dart' show trustedCard;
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

  String _roleLabel(String r) => r == 'owner' ? 'Owner' : (r == 'admin' ? 'Admin' : 'Member');

  String? _statusOf(Map<String, dynamic> m) {
    if (m['online'] == true) return 'Online now';
    if (m['lastSeen'] != null) {
      final dt = DateTime.tryParse('${m['lastSeen']}');
      if (dt != null) return 'Last seen ${DateFormat('d MMM, h:mm a').format(dt.toLocal())}';
    }
    return null;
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
    final cs = Theme.of(context).colorScheme;
    final me = _members.where((m) => m['isMe'] == true).toList();
    final myConsent = me.isNotEmpty && me.first['shareLocation'] == true;
    final maxMembers = (_family!['maxMembers'] as num?)?.toInt() ?? _members.length;
    final sharingCount = _members.where((m) => m['shareLocation'] == true).length;
    final isOwner = _role == 'owner';

    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (_busy) const Padding(padding: EdgeInsets.only(bottom: 8), child: LinearProgressIndicator()),
          FamilyHeader(
            name: '${_family!['name']}',
            memberCount: _members.length,
            maxMembers: maxMembers,
            sharingCount: sharingCount,
            activeCodes: _invitations.length,
            roleLabel: _roleLabel(_role),
          ),
          const SizedBox(height: 12),
          Row(children: [
            if (isOwner)
              FamilyAction(icon: Icons.person_add_alt_1_rounded, label: 'Invite', onTap: _busy ? null : _newInvitation),
            FamilyAction(icon: Icons.refresh_rounded, label: 'Refresh', onTap: _busy ? null : () => _load(silent: true)),
            FamilyAction(icon: Icons.logout_rounded, label: 'Leave', color: cs.error, onTap: _busy ? null : _leave),
          ]),
          const SizedBox(height: 8),
          Card(
            color: trustedCard(context),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            child: SwitchListTile(
              secondary: const Icon(Icons.location_on_outlined),
              title: const Text('Share my location with this family'),
              subtitle: const Text('Only you can change this. Members see whether you have allowed it.'),
              value: myConsent,
              onChanged: _busy ? null : (v) => _run(() => FamilyApi.setConsent(_familyId, v)),
            ),
          ),
          if (isOwner) ...[
            const SizedBox(height: 4),
            _invitationsSection(),
          ],
          _membersSection(),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _invitationsSection() {
    final fmt = DateFormat('d MMM, h:mm a');
    return FamilySection(
      title: 'Invitations',
      trailing: FilledButton.tonalIcon(
        onPressed: _busy ? null : _newInvitation,
        icon: const Icon(Icons.add_link_rounded),
        label: const Text('New code'),
      ),
      children: [
        if (_invitations.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('No active invitations. Create one to invite someone.'),
          )
        else
          ..._invitations.map((i) {
            final exp = DateTime.tryParse('${i['expiresAt']}');
            return InviteCard(
              codeEnding: '${i['codeHint']}',
              expires: exp != null ? fmt.format(exp.toLocal()) : 'soon',
              used: (i['usedCount'] as num?)?.toInt() ?? 0,
              max: (i['maxUses'] as num?)?.toInt() ?? 0,
              onRevoke: _busy ? null : () => _revoke(i),
            );
          }),
        const SizedBox(height: 10),
        const Text('For security, a code can only be copied or shared when you create it.',
            style: TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }

  Widget _membersSection() {
    return FamilySection(
      title: 'Members (${_members.length})',
      children: [
        for (var i = 0; i < _members.length; i++) ...[
          if (i > 0) const Divider(height: 1),
          _memberRow(_members[i]),
        ],
      ],
    );
  }

  Widget _memberRow(Map<String, dynamic> m) {
    final name = '${m['name'] ?? 'Member'}';
    final role = '${m['role'] ?? 'member'}';
    final menu = _menuFor(m);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _showMemberSheet(m),
      child: FamilyMemberCard(
        name: name,
        role: _roleLabel(role),
        sharing: m['shareLocation'] == true,
        isYou: m['isMe'] == true,
        online: m['online'] == true,
        lastSeen: _statusOf(m),
        menu: menu.isEmpty
            ? null
            : PopupMenuButton<String>(
                tooltip: 'Manage $name',
                enabled: !_busy,
                onSelected: (v) => _memberAction(v, m),
                itemBuilder: (_) => menu,
              ),
      ),
    );
  }

  void _showMemberSheet(Map<String, dynamic> m) {
    final name = '${m['name'] ?? 'Member'}';
    final role = '${m['role'] ?? 'member'}';
    final sharing = m['shareLocation'] == true;
    final status = _statusOf(m);
    final menu = _menuFor(m);
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(m['isMe'] == true ? '$name (You)' : name, style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 6, children: [
                RoleBadge(_roleLabel(role)),
                SharingChip(sharing: sharing),
              ]),
              const SizedBox(height: 12),
              Text(sharing
                  ? 'This member is sharing their location with the family. See them on the Map tab.'
                  : 'This member is not sharing their location right now.'),
              if (status != null) ...[
                const SizedBox(height: 6),
                Text(status, style: const TextStyle(color: Colors.grey)),
              ],
              if (menu.isNotEmpty) ...[
                const SizedBox(height: 16),
                for (final e in menu)
                  if (e is PopupMenuItem<String>)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(e.value == 'remove' ? Icons.person_remove_outlined : Icons.manage_accounts_outlined),
                      title: e.child,
                      onTap: () {
                        Navigator.pop(ctx);
                        _memberAction(e.value!, m);
                      },
                    ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}