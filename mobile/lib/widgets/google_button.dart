import 'dart:math' as math;
import 'package:flutter/material.dart';

/// "Continue with Google" button in Google's light/dark button style.
class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({super.key, required this.onPressed, this.busy = false, this.label = 'Continue with Google'});
  final VoidCallback? onPressed;
  final bool busy;
  final String label;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? const Color(0xFF131314) : Colors.white;
    final fg = dark ? const Color(0xFFE3E3E3) : const Color(0xFF1F1F1F);
    final border = dark ? const Color(0xFF8E918F) : const Color(0xFF747775);
    return SizedBox(
      height: 52,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          disabledBackgroundColor: bg,
          disabledForegroundColor: fg.withValues(alpha: 0.6),
          side: BorderSide(color: border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: busy
            ? SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: fg))
            : Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
                const SizedBox(height: 22, width: 22, child: CustomPaint(painter: _GoogleGPainter())),
                const SizedBox(width: 12),
                Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              ]),
      ),
    );
  }
}

class OrDivider extends StatelessWidget {
  const OrDivider({super.key});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(children: [
      Expanded(child: Divider(color: cs.outlineVariant)),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Text('or', style: TextStyle(color: cs.onSurfaceVariant)),
      ),
      Expanded(child: Divider(color: cs.outlineVariant)),
    ]);
  }
}

class _GoogleGPainter extends CustomPainter {
  const _GoogleGPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    const c = Offset(12, 12);
    final rect = Rect.fromCircle(center: c, radius: 7.9);
    Paint stroke(Color col) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.2
      ..color = col;
    double rad(double d) => d * math.pi / 180;
    canvas.drawArc(rect, rad(190), rad(125), false, stroke(const Color(0xFFEA4335)));
    canvas.drawArc(rect, rad(135), rad(55), false, stroke(const Color(0xFFFBBC05)));
    canvas.drawArc(rect, rad(45), rad(90), false, stroke(const Color(0xFF34A853)));
    canvas.drawArc(rect, rad(0), rad(45), false, stroke(const Color(0xFF4285F4)));
    canvas.drawRect(const Rect.fromLTRB(12, 9.9, 22.1, 14.1), Paint()..color = const Color(0xFF4285F4));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}