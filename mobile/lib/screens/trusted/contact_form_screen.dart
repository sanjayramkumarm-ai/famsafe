import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'trusted_api.dart';
import 'trusted_widgets.dart';

class ContactFormScreen extends StatefulWidget {
  const ContactFormScreen({super.key, this.existing, this.suggestedPriority = 1});
  final TrustedContact? existing;
  final int suggestedPriority;
  @override
  State<ContactFormScreen> createState() => _ContactFormScreenState();
}

class _ContactFormScreenState extends State<ContactFormScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name, _phone, _email;
  late String _relationship;
  late Country _country;
  late int _priority;
  late bool _sos;
  String _origPhoneKey = '';
  bool _busy = false;
  String? _error;

  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final c = widget.existing;
    _name = TextEditingController(text: c?.name ?? '');
    _email = TextEditingController(text: c?.email ?? '');
    _relationship = kRelationships.contains(c?.relationship) ? c!.relationship : kRelationships.first;
    _country = kCountries.firstWhere((k) => k.iso == (c?.countryIso ?? 'IN'), orElse: () => kCountries.first);
    var national = '';
    final e164 = c?.phoneNumber;
    if (e164 != null && e164.startsWith('+${_country.dial}')) national = e164.substring(_country.dial.length + 1);
    _phone = TextEditingController(text: national);
    _origPhoneKey = '${_country.iso}:$national';
    _priority = c?.priority ?? widget.suggestedPriority.clamp(1, 5);
    _sos = c?.receiveSos ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  String _national() {
    var d = _phone.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (_country.iso == 'IN') {
      if (d.length == 12 && d.startsWith('91')) {
        d = d.substring(2);
      } else if (d.length == 11 && d.startsWith('0')) {
        d = d.substring(1);
      }
    }
    return d;
  }

  String? _validatePhone(String? v) {
    final d = _national();
    if (d.isEmpty) return 'Enter a phone number';
    if (_country.iso == 'IN') {
      if (!RegExp(r'^[6-9]\d{9}$').hasMatch(d)) return 'Enter a valid 10-digit Indian mobile number';
      return null;
    }
    if (d.length < 6 || d.length > 14) return 'Enter a valid phone number';
    return null;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate() || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final body = <String, dynamic>{
        'contactName': _name.text.trim(),
        'relationship': _relationship,
        'email': _email.text.trim(),
        'emergencyPriority': _priority,
        'receiveSosAlerts': _sos,
      };
      final key = '${_country.iso}:${_national()}';
      if (!_editing || key != _origPhoneKey) {
        body['countryCode'] = _country.iso;
        body['phoneNumber'] = _national();
      }
      final saved = _editing ? await TrustedApi.update(widget.existing!.id, body) : await TrustedApi.create(body);
      if (!mounted) return;
      Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) setState(() => _error = TrustedApi.err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final phoneChanged = _editing && '${_country.iso}:${_national()}' != _origPhoneKey;
    return Scaffold(
      backgroundColor: trustedBg(context),
      appBar: AppBar(title: Text(_editing ? 'Edit contact' : 'Add trusted contact'), backgroundColor: Colors.transparent),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _form,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                TextFormField(
                  controller: _name,
                  enabled: !_busy,
                  maxLength: 60,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Contact name', border: OutlineInputBorder(), prefixIcon: Icon(Icons.person_outline)),
                  validator: (v) => (v ?? '').trim().length < 2 ? 'Enter at least 2 characters' : null,
                ),
                const SizedBox(height: 8),
                LabeledDropdown<String>(
                  label: 'Relationship',
                  icon: Icons.diversity_1_outlined,
                  value: _relationship,
                  items: kRelationships.map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
                  onChanged: _busy ? null : (v) => setState(() => _relationship = v ?? _relationship),
                ),
                const SizedBox(height: 16),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: 150,
                    child: LabeledDropdown<String>(
                      label: 'Code',
                      value: _country.iso,
                      items: kCountries.map((k) => DropdownMenuItem(value: k.iso, child: Text('${k.iso} +${k.dial}'))).toList(),
                      onChanged: _busy ? null : (v) => setState(() => _country = kCountries.firstWhere((k) => k.iso == v, orElse: () => _country)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _phone,
                      enabled: !_busy,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9 +\-]')), LengthLimitingTextInputFormatter(20)],
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(labelText: 'Phone number', border: OutlineInputBorder(), prefixIcon: Icon(Icons.phone_outlined)),
                      validator: _validatePhone,
                    ),
                  ),
                ]),
                if (phoneChanged && widget.existing!.verified)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('Changing the number means it must be verified again.', style: tt.bodySmall?.copyWith(color: const Color(0xFFE0A100))),
                  ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _email,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email (optional)', border: OutlineInputBorder(), prefixIcon: Icon(Icons.mail_outline)),
                  validator: (v) {
                    final t = (v ?? '').trim();
                    if (t.isEmpty) return null;
                    return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(t) ? null : 'Enter a valid email address';
                  },
                ),
                const SizedBox(height: 20),
                Text('Emergency priority', style: tt.titleSmall),
                const SizedBox(height: 4),
                Text('1 is alerted first.', style: tt.bodySmall),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: [for (var i = 1; i <= 5; i++) ButtonSegment(value: i, label: Text('$i'))],
                  selected: {_priority},
                  onSelectionChanged: _busy ? null : (s) => setState(() => _priority = s.first),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Send SOS alerts to this contact'),
                  subtitle: const Text('Only verified contacts are ever alerted.'),
                  value: _sos,
                  onChanged: _busy ? null : (v) => setState(() => _sos = v),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!, style: TextStyle(color: cs.error)),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy ? null : _save,
                  child: _busy
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(_editing ? 'Save changes' : 'Add contact'),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}