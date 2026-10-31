import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'family_api.dart';

class JoinFamilyScreen extends StatefulWidget {
  const JoinFamilyScreen({super.key});
  @override
  State<JoinFamilyScreen> createState() => _JoinFamilyScreenState();
}

class _JoinFamilyScreenState extends State<JoinFamilyScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _joinedName;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final code = _code.text.trim();
    if (code.length < 6) {
      setState(() => _error = 'Enter the invitation code you were given');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = await FamilyApi.join(code);
      if (!mounted) return;
      final f = d['family'];
      setState(() => _joinedName = f is Map ? '${f['name']}' : 'the family');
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
    final joined = _joinedName != null;
    return Scaffold(
      appBar: AppBar(title: Text(joined ? 'Welcome' : 'Join a family')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: joined
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(Icons.check_circle_rounded, size: 56, color: cs.primary),
                      const SizedBox(height: 12),
                      Text('You joined $_joinedName', textAlign: TextAlign.center, style: tt.titleLarge),
                      const SizedBox(height: 8),
                      Text(
                        'Your location is not shared until you turn on location sharing in the Family screen.',
                        textAlign: TextAlign.center,
                        style: tt.bodyMedium,
                      ),
                      const SizedBox(height: 24),
                      FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Done')),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Enter invitation code', style: tt.titleLarge),
                      const SizedBox(height: 8),
                      Text('Ask the family owner for their invitation code.', style: tt.bodyMedium),
                      const SizedBox(height: 24),
                      TextField(
                        controller: _code,
                        enabled: !_busy,
                        textCapitalization: TextCapitalization.characters,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _busy ? null : _join(),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\- ]')),
                          LengthLimitingTextInputFormatter(16),
                        ],
                        style: const TextStyle(letterSpacing: 2, fontWeight: FontWeight.w600),
                        decoration: InputDecoration(
                          labelText: 'Invitation code',
                          border: const OutlineInputBorder(),
                          prefixIcon: const Icon(Icons.vpn_key_rounded),
                          errorText: _error,
                          errorMaxLines: 3,
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _busy ? null : _join,
                        child: _busy
                            ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Join family'),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}