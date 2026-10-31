import 'package:flutter/material.dart';
import 'contact_form_screen.dart';
import 'otp_verification_screen.dart';
import 'trusted_api.dart';
import 'trusted_widgets.dart';

class ContactDetailsScreen extends StatefulWidget {
  const ContactDetailsScreen({super.key, required this.contactId});
  final String contactId;
  @override
  State<ContactDetailsScreen> createState() => _ContactDetailsScreenState();
}

class _ContactDetailsScreenState extends State<ContactDetailsScreen> {
  TrustedContact? _c;
  bool _loading = true, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() { _loading = true; _error = null; });
    try {
      final c = await TrustedApi.get(widget.contactId);
      if (mounted) setState(() { _c = c; _loading = false; _error = null; });
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = TrustedApi.err(e); });
    }
  }

  void _snack(String m, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(m),
      backgroundColor: error ? Theme.of(context).colorScheme.error : null,
      behavior: SnackBarBehavior.floating,
    ));
  }

  Future<void> _patch(Map<String, dynamic> body, String ok) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final c = await TrustedApi.update(widget.contactId, body);
      if (mounted) {
        setState(() => _c = c);
        _snack(ok);
      }
    } catch (e) {
      if (mounted) _snack(TrustedApi.err(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => OtpVerificationScreen(contact: _c!)));
    if (mounted) await _load(silent: true);
  }

  Future<void> _edit() async {
    final r = await Navigator.push<TrustedContact>(context, MaterialPageRoute(builder: (_) => ContactFormScreen(existing: _c)));
    if (r != null && mounted) {
      _snack('Contact updated');
      await _load(silent: true);
    }
  }

  Future<void> _delete() async {
    if (!await confirmDeleteContact(context, _c!.name)) return;
    setState(() => _busy = true);
    try {
      await TrustedApi.remove(widget.contactId);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _snack(TrustedApi.err(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: trustedBg(context),
      appBar: AppBar(title: const Text('Contact details'), backgroundColor: Colors.transparent),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? TrustedErrorState(message: _error!, onRetry: _load)
              : _body(),
    );
  }

  Widget _body() {
    final c = _c!;
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (_busy) const LinearProgressIndicator(),
          Card(
            color: trustedCard(context),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: kViolet.withValues(alpha: 0.22),
                  child: Text(initialsOf(c.name), style: const TextStyle(color: kViolet, fontSize: 20, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.name, style: tt.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                    Text(c.relationship, style: tt.bodyMedium),
                    const SizedBox(height: 8),
                    VerificationChip(c.status),
                  ]),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            color: trustedCard(context),
            child: Column(children: [
              ListTile(leading: const Icon(Icons.phone_outlined), title: const Text('Phone'), subtitle: Text(c.phoneNumber ?? c.phoneMasked)),
              ListTile(leading: const Icon(Icons.mail_outline), title: const Text('Email'), subtitle: Text(c.email.isEmpty ? 'Not provided' : c.email)),
              if (c.verified && c.verifiedAt != null)
                ListTile(leading: const Icon(Icons.verified_outlined), title: const Text('Verified on'), subtitle: Text(formatDate(c.verifiedAt!))),
            ]),
          ),
          const SizedBox(height: 12),
          Card(
            color: trustedCard(context),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Emergency priority', style: tt.titleSmall),
                Text('1 is alerted first.', style: tt.bodySmall),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: [for (var i = 1; i <= 5; i++) ButtonSegment(value: i, label: Text('$i'))],
                  selected: {c.priority},
                  onSelectionChanged: _busy ? null : (s) => _patch({'emergencyPriority': s.first}, 'Priority updated'),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Send SOS alerts to this contact'),
                  subtitle: Text(c.verified ? 'Verified contacts only.' : 'Verify this number first. Unverified contacts are never alerted.'),
                  value: c.receiveSos,
                  onChanged: _busy ? null : (v) => _patch({'receiveSosAlerts': v}, v ? 'SOS alerts on' : 'SOS alerts off'),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          if (!c.verified)
            FilledButton.icon(onPressed: _busy ? null : _verify, icon: const Icon(Icons.verified_user_outlined), label: const Text('Verify phone number')),
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: _busy ? null : _edit, icon: const Icon(Icons.edit_outlined), label: const Text('Edit contact')),
          const SizedBox(height: 8),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: cs.error),
            onPressed: _busy ? null : _delete,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete contact'),
          ),
        ]),
      ),
    );
  }
}