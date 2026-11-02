import 'package:flutter/material.dart';
import '../../services/app_lock.dart';
import '../../widgets/pin_pad.dart';
import '../trusted/trusted_widgets.dart';
import 'contact_actions.dart';
import 'settings_widgets.dart';

class AppLockScreen extends StatefulWidget {
  const AppLockScreen({super.key});
  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  final AppLock _lock = AppLock.instance;
  String? _bioLabel;
  bool _bioChecked = false;

  static const _timeouts = {0: 'Immediately', 30: '30 seconds', 60: '1 minute', 300: '5 minutes'};

  @override
  void initState() {
    super.initState();
    _lock.biometricLabel().then((l) {
      if (mounted) setState(() {
        _bioLabel = l;
        _bioChecked = true;
      });
    });
  }

  Future<bool?> _push(Widget p) => Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => p));

  Future<void> _toggle(bool on) async {
    if (on) {
      final ok = await _push(const PinSetupScreen());
      if (ok == true && mounted) showSnack(context, 'App lock is on');
    } else {
      final ok = await _push(const PinVerifyScreen(title: 'Enter your PIN to turn off app lock'));
      if (ok == true) {
        await _lock.clearAll();
        if (mounted) showSnack(context, 'App lock is off');
      }
    }
  }

  Future<void> _changePin() async {
    final ok = await _push(const PinVerifyScreen(title: 'Enter your current PIN'));
    if (ok != true || !mounted) return;
    final done = await _push(const PinSetupScreen());
    if (done == true && mounted) showSnack(context, 'PIN changed');
  }

  Future<void> _toggleBio(bool on) async {
    if (!on) {
      await _lock.setBiometric(false);
      return;
    }
    final ok = await _lock.authenticateBiometric('Confirm to turn on biometric unlock');
    if (ok) {
      await _lock.setBiometric(true);
      if (mounted) showSnack(context, '${_bioLabel ?? 'Biometric'} unlock is on');
    } else if (mounted) {
      showSnack(context, 'Could not confirm. Biometric unlock stays off.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('App Lock & Authentication')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListenableBuilder(
            listenable: _lock,
            builder: (context, _) {
              final tt = Theme.of(context).textTheme;
              return ListView(padding: const EdgeInsets.all(16), children: [
                Card(
                  color: trustedCard(context),
                  child: SwitchListTile(
                    secondary: const Icon(Icons.lock_outline),
                    title: const Text('App lock'),
                    subtitle: Text(_lock.enabled ? 'FamSafe asks for your PIN to open' : 'Anyone with your unlocked phone can open FamSafe'),
                    value: _lock.enabled,
                    onChanged: _toggle,
                  ),
                ),
                if (_lock.enabled) ...[
                  SettingsGroup(title: 'PIN', children: [
                    SettingsTile(icon: Icons.pin_outlined, title: 'Change PIN', subtitle: '6 digits', onTap: _changePin),
                  ]),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                    child: Text('Biometrics', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                  ),
                  Card(
                    color: trustedCard(context),
                    child: SwitchListTile(
                      secondary: const Icon(Icons.fingerprint),
                      title: Text(_bioLabel == null ? 'Fingerprint or face unlock' : '$_bioLabel unlock'),
                      subtitle: Text(!_bioChecked
                          ? 'Checking...'
                          : _bioLabel == null
                              ? 'Not available. Add a fingerprint or face in your phone settings.'
                              : 'Unlock with biometrics. Your PIN always works too.'),
                      value: _lock.biometric,
                      onChanged: _bioLabel == null ? null : _toggleBio,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                    child: Text('Lock the app after', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                  ),
                  Card(
                    color: trustedCard(context),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Wrap(spacing: 8, runSpacing: 4, children: [
                        for (final e in _timeouts.entries)
                          ChoiceChip(
                            label: Text(e.value),
                            selected: _lock.timeoutSeconds == e.key,
                            onSelected: (_) => _lock.setTimeout(e.key),
                          ),
                      ]),
                    ),
                  ),
                  SettingsGroup(title: 'Now', children: [
                    SettingsTile(icon: Icons.lock_clock_outlined, title: 'Lock now', onTap: _lock.lockNow),
                  ]),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                  child: Text('How it works', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                ),
                const InfoRow(Icons.key_outlined, 'Your PIN is not stored', 'Only a salted one-way hash is kept in your phone\'s secure storage.'),
                const InfoRow(Icons.timer_outlined, 'Wrong tries are slowed down', 'After 5 wrong PINs you must wait, and the wait grows with each further mistake.'),
                const InfoRow(Icons.help_outline, 'Forgot your PIN?', 'Use Forgot PIN on the lock screen. It signs you out and removes the lock. Your account and data are kept. Sign in again with your password.'),
                const InfoRow(Icons.phone_android_outlined, 'This phone only', 'The lock is stored on this phone and ends when you sign out.'),
                const SizedBox(height: 24),
              ]);
            },
          ),
        ),
      ),
    );
  }
}

class PinSetupScreen extends StatefulWidget {
  const PinSetupScreen({super.key});
  @override
  State<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends State<PinSetupScreen> {
  String? _first;
  String? _error;

  bool _weak(String p) =>
      p.split('').every((c) => c == p[0]) || '0123456789'.contains(p) || '9876543210'.contains(p);

  Future<void> _submit(String pin) async {
    if (_first == null) {
      if (_weak(pin)) {
        setState(() => _error = 'Choose a less obvious PIN.');
        return;
      }
      setState(() {
        _first = pin;
        _error = null;
      });
      return;
    }
    if (pin != _first) {
      setState(() {
        _first = null;
        _error = 'The PINs did not match. Start again.';
      });
      return;
    }
    try {
      await AppLock.instance.setPin(pin);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not save the PIN on this phone.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Set PIN')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_first == null ? 'Choose a 6-digit PIN' : 'Enter it again to confirm',
                style: tt.titleLarge?.copyWith(fontWeight: FontWeight.bold), textAlign: TextAlign.center),
            const SizedBox(height: 20),
            PinPad(onSubmit: _submit, error: _error),
          ]),
        ),
      ),
    );
  }
}

class PinVerifyScreen extends StatefulWidget {
  const PinVerifyScreen({super.key, required this.title});
  final String title;
  @override
  State<PinVerifyScreen> createState() => _PinVerifyScreenState();
}

class _PinVerifyScreenState extends State<PinVerifyScreen> {
  String? _error;

  Future<void> _submit(String pin) async {
    final lock = AppLock.instance;
    final r = await lock.verify(pin);
    if (!mounted) return;
    if (r == PinResult.ok) {
      Navigator.pop(context, true);
    } else if (r == PinResult.lockedOut) {
      setState(() => _error = 'Too many wrong tries. Try again in ${lock.lockoutSecondsLeft} seconds.');
    } else {
      setState(() => _error = 'Incorrect PIN. ${lock.attemptsLeft} tries left before a delay.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Confirm PIN')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(widget.title, style: tt.titleLarge?.copyWith(fontWeight: FontWeight.bold), textAlign: TextAlign.center),
            const SizedBox(height: 20),
            PinPad(onSubmit: _submit, error: _error),
          ]),
        ),
      ),
    );
  }
}