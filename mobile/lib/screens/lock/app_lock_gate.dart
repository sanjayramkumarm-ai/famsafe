import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/app_lock.dart';
import '../../widgets/error_state.dart';
import '../../widgets/pin_pad.dart';

/// Sits above the whole app. Shows the lock screen over it when the app is locked.
class AppLockGate extends StatefulWidget {
  const AppLockGate({super.key, required this.child});
  final Widget child;
  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  final AppLock _lock = AppLock.instance;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lock.addListener(_changed);
    if (!_lock.loaded) _lock.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _lock.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_lock.enabled) return;
    if (state == AppLifecycleState.paused) {
      if (!_lock.authenticating) _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final p = _pausedAt;
      _pausedAt = null;
      if (p != null && !_lock.locked && DateTime.now().difference(p).inSeconds >= _lock.timeoutSeconds) {
        _lock.lockNow();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    // Signed out for good: the lock belongs to that sign-in, so remove it.
    if (!auth.isBootstrapping && !auth.startupOffline && auth.user == null && _lock.loaded && _lock.enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _lock.clearAll());
    }
    final cover = auth.user != null && (!_lock.loaded || (_lock.enabled && _lock.locked));
    return Stack(fit: StackFit.expand, children: [
      widget.child,
      if (auth.startupOffline)
        Positioned.fill(
          child: Scaffold(
            body: SafeArea(
              child: ErrorState(
                title: 'Could not load your account',
                onRetry: () => context.read<AuthProvider>().retryStartup(),
              ),
            ),
          ),
        ),
      if (cover)
        Positioned.fill(
          child: _lock.loaded ? const LockScreen() : const ColoredBox(color: Colors.black),
        ),
    ]);
  }
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final AppLock _lock = AppLock.instance;
  String? _error;
  bool _confirmSignOut = false;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _lock.lockoutSecondsLeft >= 0) setState(() {});
    });
    if (_lock.biometric) WidgetsBinding.instance.addPostFrameCallback((_) => _bio());
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _bio() async {
    if (!_lock.biometric) return;
    if (await _lock.authenticateBiometric('Unlock FamSafe')) _lock.unlock();
  }

  Future<void> _submit(String pin) async {
    final r = await _lock.verify(pin);
    if (!mounted) return;
    switch (r) {
      case PinResult.ok:
        _lock.unlock();
        break;
      case PinResult.wrong:
        setState(() => _error = 'Incorrect PIN. ${_lock.attemptsLeft} tries left before a delay.');
        break;
      case PinResult.lockedOut:
        setState(() => _error = null);
        break;
    }
  }

  Future<void> _signOut() async {
    final auth = context.read<AuthProvider>();
    await auth.logout();
    await _lock.clearAll();
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final wait = _lock.lockoutSecondsLeft;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: _confirmSignOut
                ? Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.logout, size: 48, color: cs.primary),
                    const SizedBox(height: 16),
                    Text('Forgot your PIN?', style: tt.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    const Text(
                      'Signing out removes the PIN lock from this phone. Your account and data are not deleted. '
                      'Sign in again with your password to continue.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    FilledButton(onPressed: _signOut, child: const Text('Sign out')),
                    const SizedBox(height: 8),
                    TextButton(onPressed: () => setState(() => _confirmSignOut = false), child: const Text('Cancel')),
                  ])
                : Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.lock_outline, size: 56, color: cs.primary),
                    const SizedBox(height: 12),
                    Text('FamSafe is locked', style: tt.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(wait > 0 ? 'Too many wrong tries. Try again in $wait s.' : 'Enter your PIN', style: tt.bodyMedium),
                    const SizedBox(height: 20),
                    PinPad(onSubmit: _submit, enabled: wait == 0, error: wait > 0 ? null : _error),
                    if (_lock.biometric) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(onPressed: _bio, icon: const Icon(Icons.fingerprint), label: const Text('Use biometrics')),
                    ],
                    const SizedBox(height: 8),
                    TextButton(onPressed: () => setState(() => _confirmSignOut = true), child: const Text('Forgot PIN?')),
                  ]),
          ),
        ),
      ),
    );
  }
}