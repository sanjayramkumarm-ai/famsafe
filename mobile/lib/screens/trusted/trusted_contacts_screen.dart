import 'package:flutter/material.dart';
import 'contact_details_screen.dart';
import 'contact_form_screen.dart';
import 'otp_verification_screen.dart';
import 'trusted_api.dart';
import 'trusted_widgets.dart';

class TrustedContactsScreen extends StatefulWidget {
  const TrustedContactsScreen({super.key});
  @override
  State<TrustedContactsScreen> createState() => _TrustedContactsScreenState();
}

class _TrustedContactsScreenState extends State<TrustedContactsScreen> {
  bool _loading = true;
  String? _error;
  List<TrustedContact> _contacts = [];
  bool _shareLocation = false;
  bool _settingBusy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() { _loading = true; _error = null; });
    try {
      final list = await TrustedApi.list();
      bool share = _shareLocation;
      try {
        share = await TrustedApi.getShareSetting();
      } catch (_) {}
      if (mounted) setState(() { _contacts = list; _shareLocation = share; _loading = false; _error = null; });
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = TrustedApi.err(e); });
    }
  }

  Future<void> _add() async {
    final c = await Navigator.push<TrustedContact>(
      context,
      MaterialPageRoute(builder: (_) => ContactFormScreen(suggestedPriority: _contacts.length + 1)),
    );
    if (c == null || !mounted) return;
    await _load(silent: true);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('${c.name} added. Verify their number so they can receive SOS alerts.'),
      behavior: SnackBarBehavior.floating,
      action: SnackBarAction(label: 'Verify now', onPressed: () => _verify(c)),
    ));
  }

  Future<void> _verify(TrustedContact c) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => OtpVerificationScreen(contact: c)));
    if (mounted) await _load(silent: true);
  }

  Future<void> _open(TrustedContact c) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => ContactDetailsScreen(contactId: c.id)));
    if (mounted) await _load(silent: true);
  }

  Future<void> _toggleShare(bool v) async {
    if (_settingBusy) return;
    setState(() => _settingBusy = true);
    try {
      await TrustedApi.setShareSetting(v);
      if (mounted) setState(() => _shareLocation = v);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(TrustedApi.err(e)), backgroundColor: Theme.of(context).colorScheme.error));
      }
    } finally {
      if (mounted) setState(() => _settingBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = TrustedErrorState(message: _error!, onRetry: _load);
    } else if (_contacts.isEmpty) {
      body = TrustedEmptyState(onAdd: _add);
    } else {
      body = _list();
    }
    return Scaffold(
      backgroundColor: trustedBg(context),
      appBar: AppBar(title: const Text('Trusted Contacts'), backgroundColor: Colors.transparent),
      body: SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 960), child: body))),
    );
  }

  Widget _list() {
    final tt = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Text('People who can receive your emergency alerts.', style: tt.bodyMedium),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(onPressed: _add, icon: const Icon(Icons.person_add_alt_1_rounded), label: const Text('Add Contact')),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, box) {
            final cols = box.maxWidth >= 720 ? 2 : 1;
            final w = (box.maxWidth - (cols - 1) * 12) / cols;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final c in _contacts) SizedBox(width: w, child: ContactCard(contact: c, onTap: () => _open(c))),
              ],
            );
          }),
          const SizedBox(height: 16),
          Card(
            color: trustedCard(context),
            child: SwitchListTile(
              secondary: const Icon(Icons.location_on_outlined),
              title: const Text('Include a temporary location link in SOS messages'),
              subtitle: const Text('Off by default. When on, SOS messages carry a link that expires and stops working if you cancel the alert.'),
              value: _shareLocation,
              onChanged: _settingBusy ? null : _toggleShare,
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}