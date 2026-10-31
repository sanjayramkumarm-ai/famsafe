import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'trusted_api.dart';
import 'trusted_widgets.dart';

class OtpVerificationScreen extends StatefulWidget {
  const OtpVerificationScreen({super.key, required this.contact});
  final TrustedContact contact;
  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  final _code = TextEditingController();
  ProviderStatus? _ps;
  String? _loadError;
  bool _sent = false, _busy = false, _done = false;
  String? _error;
  int _cool = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _done = widget.contact.verified;
    _init();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    try {
      final ps = await TrustedApi.providerStatus();
      if (mounted) setState(() => _ps = ps);
    } catch (e) {
      if (mounted) setState(() => _loadError = TrustedApi.err(e));
    }
  }

  void _startCooldown(int secs) {
    _timer?.cancel();
    setState(() => _cool = secs);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _cool = math.max(0, _cool - 1));
      if (_cool <= 0) t.cancel();
    });
  }

  Future<void> _send() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final secs = await TrustedApi.sendOtp(widget.contact.id);
      if (!mounted) return;
      setState(() => _sent = true);
      _startCooldown(secs);
    } catch (e) {
      if (mounted) setState(() => _error = TrustedApi.err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    final code = _code.text.trim();
    if (code.length < 4) {
      setState(() => _error = 'Enter the code from the SMS');
      return;
    }
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await TrustedApi.verifyOtp(widget.contact.id, code);
      if (mounted) setState(() => _done = true);
    } catch (e) {
      if (mounted) setState(() => _error = TrustedApi.err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    Widget body;
    if (_done) {
      body = VerificationSuccess(name: widget.contact.name, onDone: () => Navigator.pop(context, true));
    } else if (_loadError != null) {
      body = TrustedErrorState(message: _loadError!, onRetry: () {
        setState(() => _loadError = null);
        _init();
      });
    } else if (_ps == null) {
      body = const CircularProgressIndicator();
    } else if (!_ps!.otpConfigured) {
      body = const SetupRequiredCard();
    } else {
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Verify ${widget.contact.name}', style: tt.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Text(
          _sent
              ? 'We sent a code by SMS to ${widget.contact.phoneMasked}. Enter it below. It expires in 10 minutes.'
              : 'We will text a one-time code to ${widget.contact.phoneMasked}. Ask them to read it out to you.',
          style: tt.bodyMedium,
        ),
        const SizedBox(height: 20),
        if (_sent) ...[
          TextField(
            controller: _code,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
            style: const TextStyle(fontSize: 26, letterSpacing: 8, fontWeight: FontWeight.bold),
            onSubmitted: (_) => _verify(),
            decoration: const InputDecoration(border: OutlineInputBorder(), hintText: '------'),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy ? null : _verify,
            child: _busy
                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Verify'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: (_busy || _cool > 0) ? null : _send,
            child: Text(_cool > 0 ? 'Resend code in ${_cool}s' : 'Resend code'),
          ),
        ] else
          FilledButton.icon(
            onPressed: _busy ? null : _send,
            icon: _busy
                ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.sms_outlined),
            label: const Text('Send code'),
          ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: cs.error)),
        ],
      ]);
    }
    return Scaffold(
      backgroundColor: trustedBg(context),
      appBar: AppBar(title: const Text('Verify phone number'), backgroundColor: Colors.transparent),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: body),
        ),
      ),
    );
  }
}