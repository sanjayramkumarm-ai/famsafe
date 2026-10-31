import 'package:flutter/material.dart';
import 'family_api.dart';
import 'invite_code_view.dart';

class CreateFamilyScreen extends StatefulWidget {
  const CreateFamilyScreen({super.key});
  @override
  State<CreateFamilyScreen> createState() => _CreateFamilyScreenState();
}

class _CreateFamilyScreenState extends State<CreateFamilyScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _code;
  DateTime? _expires;
  int? _maxUses;
  String _familyName = '';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = await FamilyApi.create(_name.text.trim());
      if (!mounted) return;
      final code = d['invitationCode']?.toString();
      if (code == null || code.isEmpty) {
        setState(() => _error = 'Family created, but no code was returned. Open the Family screen to create one.');
        return;
      }
      final inv = d['invitation'];
      setState(() {
        _code = code;
        _familyName = _name.text.trim();
        _expires = inv is Map ? DateTime.tryParse('${inv['expiresAt']}') : null;
        _maxUses = inv is Map ? (inv['maxUses'] as num?)?.toInt() : null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = FamilyApi.errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final created = _code != null;
    return Scaffold(
      appBar: AppBar(title: Text(created ? 'Family created' : 'Create a family')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: created ? _success(cs, tt) : _formView(cs, tt),
          ),
        ),
      ),
    );
  }

  Widget _formView(ColorScheme cs, TextTheme tt) {
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Name your family', style: tt.titleLarge),
          const SizedBox(height: 8),
          Text('You will be the family owner. You can invite members with a private code afterwards.', style: tt.bodyMedium),
          const SizedBox(height: 24),
          TextFormField(
            controller: _name,
            enabled: !_busy,
            maxLength: 60,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _busy ? null : _create(),
            decoration: const InputDecoration(
              labelText: 'Family name',
              hintText: 'e.g. The Sharmas',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.family_restroom),
            ),
            validator: (v) {
              final t = (v ?? '').trim();
              if (t.length < 2) return 'Enter at least 2 characters';
              return null;
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: cs.error)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _create,
            child: _busy
                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Create family'),
          ),
        ],
      ),
    );
  }

  Widget _success(ColorScheme cs, TextTheme tt) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(Icons.check_circle_rounded, size: 56, color: cs.primary),
        const SizedBox(height: 12),
        Text('$_familyName is ready', textAlign: TextAlign.center, style: tt.titleLarge),
        const SizedBox(height: 8),
        Text('Share this code with people you trust so they can join.', textAlign: TextAlign.center, style: tt.bodyMedium),
        const SizedBox(height: 16),
        InviteCodeCard(code: _code!, expiresAt: _expires, maxUses: _maxUses),
        const SizedBox(height: 8),
        Text(
          'This code is shown only once. You can create or revoke invitations any time from the Family screen.',
          textAlign: TextAlign.center,
          style: tt.bodySmall,
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Done')),
      ],
    );
  }
}