import 'package:flutter/material.dart';
import '../../services/api_service.dart';

class CreateFamilyScreen extends StatefulWidget {
  const CreateFamilyScreen({super.key});
  @override
  State<CreateFamilyScreen> createState() => _CreateFamilyScreenState();
}

class _CreateFamilyScreenState extends State<CreateFamilyScreen> {
  final _name = TextEditingController();
  String? _inviteCode;
  bool _busy = false;

Future<void> _create() async {
    if (_name.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final res = await ApiService.instance
          .post('/api/families', data: {'name': _name.text.trim()});
      setState(() => _inviteCode = res['invitationCode']);
    } on ApiException catch (e) {
      _snack(e.message);
    } finally { setState(() => _busy = false); }
  }

void _snack(String msg) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

@override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Family')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: _inviteCode == null
            ? Column(
                children: [
                  const Text('Name your family group. You will be the Family Manager.',
                      textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  TextField(controller: _name,
                      decoration: const InputDecoration(
                          labelText: 'Family name (e.g. Sharma Family)',
                          border: OutlineInputBorder())),
                  const SizedBox(height: 24),
                  SizedBox(width: double.infinity,
                    child: FilledButton(
                      onPressed: _busy ? null : _create,
                      child: _busy
                          ? const SizedBox(height: 18, width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Create Family'))),
                ],
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.celebration, size: 64),
                  const SizedBox(height: 16),
                  const Text('Family created! Share this invite code:',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: SelectableText(_inviteCode!,
                          style: const TextStyle(fontSize: 28, letterSpacing: 4)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text('This code expires in 24 hours.', style: TextStyle(fontSize: 12)),
                  const SizedBox(height: 24),
                  FilledButton(
                      onPressed: () => Navigator.pop(context), child: const Text('Done')),
                ],
              ),
      ),
    );
  }
}
