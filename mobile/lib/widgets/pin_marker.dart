import 'package:flutter/material.dart';

String timeAgo(DateTime? t) {
  if (t == null) return 'No location yet';
  final d = DateTime.now().difference(t.toLocal());
  if (d.inSeconds < 60) return 'Just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} hr ago';
  return '${d.inDays} d ago';
}

/// Small pin marker: photo with a green ring when live (grey when offline),
/// name + "x min ago" in a small pill on the right. Pin tip = bottom centre.
class PinMarker extends StatelessWidget {
  final String name;
  final Widget avatar;
  final DateTime? lastSeen;
  final bool stale;

  const PinMarker({
    super.key,
    required this.name,
    required this.avatar,
    this.lastSeen,
    this.stale = false,
  });

  static const double pinSize = 44;
  static const double tail = 9;
  static const double labelMax = 74;
  static const double width = pinSize + labelMax * 2 + 8;
  static const double height = pinSize + tail;

  @override
  Widget build(BuildContext context) {
    final ring = stale ? const Color(0xFF9E9E9E) : const Color(0xFF2EBD59);
    final photo = Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: ring, width: 2.5),
      ),
      child: ClipOval(
        child: SizedBox(width: pinSize - 11, height: pinSize - 11, child: avatar),
      ),
    );

    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: width / 2 - pinSize / 2,
            top: 0,
            child: SizedBox(
              width: pinSize,
              height: height,
              child: CustomPaint(
                painter: _PinPainter(),
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: stale ? Opacity(opacity: 0.65, child: photo) : photo,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: width / 2 + pinSize / 2 + 4,
            top: 2,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: labelMax),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: const [BoxShadow(blurRadius: 2, color: Colors.black26)],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.black),
                    ),
                    Text(
                      timeAgo(lastSeen),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: stale ? const Color(0xFF757575) : const Color(0xFF1A73E8),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PinPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final circle = Path()..addOval(Rect.fromCircle(center: Offset(r, r), radius: r));
    final tip = Path()
      ..moveTo(r - 8, r * 2 - 4)
      ..lineTo(r, size.height)
      ..lineTo(r + 8, r * 2 - 4)
      ..close();
    final pin = Path.combine(PathOperation.union, circle, tip);
    canvas.drawShadow(pin, Colors.black54, 3, true);
    canvas.drawPath(pin, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
