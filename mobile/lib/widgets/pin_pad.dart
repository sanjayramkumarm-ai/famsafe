import 'package:flutter/material.dart';

/// Six-dot PIN entry with its own keypad. Clears itself after each submit.
class PinPad extends StatefulWidget {
  const PinPad({super.key, required this.onSubmit, this.length = 6, this.enabled = true, this.error});
  final Future<void> Function(String pin) onSubmit;
  final int length;
  final bool enabled;
  final String? error;
  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String _pin = '';
  bool _busy = false;

  Future<void> _add(String d) async {
    if (!widget.enabled || _busy || _pin.length >= widget.length) return;
    setState(() => _pin += d);
    if (_pin.length == widget.length) {
      _busy = true;
      final p = _pin;
      try {
        await widget.onSubmit(p);
      } finally {
        if (mounted) {
          setState(() {
            _pin = '';
            _busy = false;
          });
        }
      }
    }
  }

  void _back() {
    if (_busy || _pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  Widget _key(String label) => SizedBox(
        width: 76,
        height: 64,
        child: TextButton(
          onPressed: widget.enabled ? () => _add(label) : null,
          style: TextButton.styleFrom(shape: const CircleBorder()),
          child: Text(label, style: const TextStyle(fontSize: 26)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < widget.length; i++)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 7),
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < _pin.length ? cs.primary : Colors.transparent,
                border: Border.all(color: cs.primary, width: 2),
              ),
            ),
        ]),
        SizedBox(
          height: 44,
          child: Center(
            child: widget.error == null
                ? null
                : Text(widget.error!, textAlign: TextAlign.center, style: TextStyle(color: cs.error)),
          ),
        ),
        for (final row in const [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9']])
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (final k in row) _key(k)]),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const SizedBox(width: 76, height: 64),
          _key('0'),
          SizedBox(
            width: 76,
            height: 64,
            child: IconButton(onPressed: widget.enabled ? _back : null, icon: const Icon(Icons.backspace_outlined)),
          ),
        ]),
      ]),
    );
  }
}